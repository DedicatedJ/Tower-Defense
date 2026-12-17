-- Champion stats (docs/DESIGN.md section 11, approved by the owner
-- 2026-12-17): a class sets the level 1 sheet, each level up gives
-- POINTS_PER_LEVEL points the player places, respec is free outside a
-- battle. Points are kept per champion in the profile (heroStats).
--
--   Stats.class(hero)            class table for a hero data table
--   Stats.sheet(hero, spent)     full sheet: class base + points spent
--   Stats.effects(hero, spent)   what the sheet does (multipliers, chances)
--   Stats.points(level)          points a level grants in all
--   Stats.unspent(hero, level, spent)
--   Stats.canAdd(hero, level, spent, stat)  nil, or why not
--   Stats.spent(heroId) / Stats.save(heroId, spent)   profile storage
--   Stats.autoSpend(hero, level) a plain build (tests, the balance bot)
--
-- Main stats count above the class base, so a level 1 champion hits as
-- hard as before stats; the class's Armor, Ward and secondaries are its
-- strengths from the start.

local Stats = {}

Stats.POINTS_PER_LEVEL = 5
Stats.SECONDARY_CAP = 20       -- points one secondary can take
Stats.CRIT_MULT = 1.5
Stats.DEFENSE_CAP = 0.6        -- Armor and Ward never cut more than this
Stats.HASTE_CAP = 0.5          -- cooldowns never shrink past half
Stats.HOLD_AT = 25             -- Tank Mastery: holds one more foe at this

Stats.order = { "str", "agi", "int", "sta", "crit", "haste", "mastery", "vers", "armor", "ward", "pen" }

Stats.info = {
    str = { name = "Strength", short = "STR", kind = "main", text = "+1% physical damage" },
    agi = { name = "Agility", short = "AGI", kind = "main", text = "+1% physical damage, +0.2% Crit chance" },
    int = { name = "Intellect", short = "INT", kind = "main", text = "+1% magic damage and +1% healing" },
    sta = { name = "Stamina", short = "STA", kind = "health", text = "+2% max health" },
    crit = { name = "Crit", short = "CRIT", kind = "secondary", text = "+1% chance a hit deals 1.5x" },
    haste = { name = "Haste", short = "HASTE", kind = "secondary", text = "+1% strike speed, 1% shorter cooldowns" },
    mastery = { name = "Mastery", short = "MAST", kind = "secondary", text = "+1% of the class bonus" },
    vers = { name = "Versatility", short = "VERS", kind = "secondary", text = "+1% damage dealt, 0.5% less taken" },
    armor = { name = "Armor", short = "ARM", kind = "defense", text = "-1% physical damage taken" },
    ward = { name = "Ward", short = "WARD", kind = "defense", text = "-1% magic damage taken" },
    pen = { name = "Penetration", short = "PEN", kind = "secondary", text = "ignores 1% of Armor and Ward" },
}

-- Classes (owner, 2026-12-17). base: the level 1 sheet; main: the stat a
-- champion of this class grows from (Melee and Ranged DPS name it per hero).
Stats.classes = {
    tank = { name = "Tank", main = "str",
        mastery = "Block: chance to take no damage from a hit; holds 1 more foe at 25 Mastery",
        base = { str = 10, sta = 10, armor = 20, ward = 5 } },
    healer = { name = "Healer", main = "int",
        mastery = "Healing and mending +1% each",
        base = { int = 10, sta = 10, armor = 5, ward = 20 } },
    bard = { name = "Bard", main = "int",
        mastery = "+1% to tower buffs and foe weakening: strength and length",
        base = { int = 10, sta = 10, armor = 5, ward = 15 } },
    melee = { name = "Melee DPS", main = "agi",
        mastery = "+1% damage to foes within 100 of the champion",
        base = { sta = 10, armor = 10, ward = 5, crit = 5, haste = 5 } },
    ranged = { name = "Ranged DPS", main = "agi",
        mastery = "+1% range",
        base = { sta = 10, armor = 5, ward = 10, crit = 5 } },
}

local SECONDARY = { crit = true, haste = true, mastery = true, vers = true, pen = true }
Stats.isSecondary = function(stat) return SECONDARY[stat] == true end

function Stats.class(hero)
    return Stats.classes[hero and hero.class or "tank"] or Stats.classes.tank
end

-- The stat this champion grows from
function Stats.main(hero)
    return hero and hero.main or Stats.class(hero).main
end

-- Physical for STR and AGI champions, magic for INT (their strike)
function Stats.strikeKind(hero)
    if hero and hero.attack and hero.attack.kind then return hero.attack.kind end
    return Stats.main(hero) == "int" and "magic" or "physical"
end

function Stats.base(hero)
    local c = Stats.class(hero)
    local out = {}
    for _, k in ipairs(Stats.order) do out[k] = c.base[k] or 0 end
    local main = Stats.main(hero)
    if out[main] == 0 then out[main] = 10 end
    return out
end

function Stats.sheet(hero, spent)
    local out = Stats.base(hero)
    for _, k in ipairs(Stats.order) do out[k] = out[k] + math.max(0, math.floor(tonumber(spent and spent[k]) or 0)) end
    return out
end

function Stats.points(level)
    return Stats.POINTS_PER_LEVEL * math.max(0, (level or 1) - 1)
end

local function total(spent)
    local n = 0
    for _, k in ipairs(Stats.order) do n = n + math.max(0, math.floor(tonumber(spent and spent[k]) or 0)) end
    return n
end
Stats.total = total

function Stats.unspent(hero, level, spent)
    return Stats.points(level) - total(spent)
end

function Stats.canAdd(hero, level, spent, stat)
    if not Stats.info[stat] then return "No such stat" end
    if Stats.unspent(hero, level, spent) <= 0 then return "No points left" end
    if SECONDARY[stat] and (tonumber(spent and spent[stat]) or 0) >= Stats.SECONDARY_CAP then
        return Stats.info[stat].name .. " is capped at " .. Stats.SECONDARY_CAP .. " points"
    end
    return nil
end

-- A sheet's effects. Every multiplier is 1 and every chance 0 at a bare
-- level 1 sheet, apart from the class strengths.
function Stats.effects(hero, spent)
    local s = Stats.sheet(hero, spent)
    local b = Stats.base(hero)
    local function above(k) return math.max(0, s[k] - b[k]) end
    local e = {}
    e.sheet = s
    e.class = hero and hero.class or "tank"
    e.physical = 1 + 0.01 * above("str") + 0.01 * above("agi")
    e.magic = 1 + 0.01 * above("int")
    e.heal = 1 + 0.01 * above("int")
    e.health = 1 + 0.02 * above("sta")
    e.crit = 0.01 * s.crit + 0.002 * above("agi")
    e.haste = 0.01 * s.haste
    e.mastery = 0.01 * s.mastery
    e.vers = 0.01 * s.vers
    e.armor = math.min(Stats.DEFENSE_CAP, 0.01 * s.armor)
    e.ward = math.min(Stats.DEFENSE_CAP, 0.01 * s.ward)
    e.pen = math.min(1, 0.01 * s.pen)
    -- Class Mastery
    e.block = e.class == "tank" and e.mastery or 0
    e.extraHold = (e.class == "tank" and s.mastery >= Stats.HOLD_AT) and 1 or 0
    if e.class == "healer" then e.heal = e.heal * (1 + e.mastery) end
    e.support = e.class == "bard" and e.mastery or 0
    e.close = e.class == "melee" and e.mastery or 0
    e.range = 1 + (e.class == "ranged" and e.mastery or 0)
    return e
end

-- Damage dealt by kind, before crits and Mastery
function Stats.dealt(e, kind)
    return (kind == "physical" and e.physical or e.magic) * (1 + e.vers)
end

-- Share of a hit that gets through: Armor or Ward by kind, then Versatility
function Stats.taken(e, kind)
    local cut = kind == "magic" and e.ward or (kind == "physical" and e.armor or 0)
    return (1 - cut) * (1 - e.vers * 0.5)
end

-- Strike interval and cooldown factors
function Stats.strikeFactor(e) return 1 / (1 + e.haste) end
function Stats.cooldownFactor(e) return math.max(Stats.HASTE_CAP, 1 - e.haste) end

-- Bard Mastery on a buff or a weakening: strength above 1, and length
function Stats.boost(e, mult) return 1 + (mult - 1) * (1 + (e.support or 0)) end
function Stats.lengthen(e, t) return t * (1 + (e.support or 0)) end

------------------------------------------------------------------------
-- Profile storage: heroStats = { heroId = { str = n, ... } }
------------------------------------------------------------------------

function Stats.spent(heroId)
    local ok, Save = pcall(require, 'systems.save')
    local p = ok and Save.getCurrentProfile and Save.getCurrentProfile()
    if not p or type(p.heroStats) ~= "table" or type(p.heroStats[heroId]) ~= "table" then return {} end
    local out = {}
    for _, k in ipairs(Stats.order) do
        local v = math.floor(tonumber(p.heroStats[heroId][k]) or 0)
        if v > 0 then out[k] = v end
    end
    return out
end

function Stats.save(heroId, spent)
    local ok, Save = pcall(require, 'systems.save')
    local p = ok and Save.getCurrentProfile and Save.getCurrentProfile()
    if not p then return false end
    if type(p.heroStats) ~= "table" then p.heroStats = {} end
    local clean = {}
    for _, k in ipairs(Stats.order) do
        local v = math.floor(tonumber(spent and spent[k]) or 0)
        if v > 0 then clean[k] = v end
    end
    p.heroStats[heroId] = clean
    p.timestamp = os.time()
    Save.saveProfile(p, Save.activeSlot())
    return true
end

-- A plain build: main stat and Stamina, then the class's Mastery. Used by
-- tests and the balance bot to stand in for a player who spends points.
function Stats.autoSpend(hero, level)
    local spent = {}
    local main = Stats.main(hero)
    local order = { main, main, "sta", "mastery", "crit" }
    local n = Stats.points(level)
    local i = 0
    while n > 0 do
        i = i % #order + 1
        local k = order[i]
        if not (SECONDARY[k] and (spent[k] or 0) >= Stats.SECONDARY_CAP) then
            spent[k] = (spent[k] or 0) + 1
            n = n - 1
        elseif k == "crit" or k == "mastery" then
            spent[main] = (spent[main] or 0) + 1
            n = n - 1
        end
    end
    return spent
end

return Stats
