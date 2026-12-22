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
--   Stats.autoSpend(hero, level) a plain build (tests, the balance bot, Auto)
--   Stats.isAuto(heroId) / Stats.setAuto(heroId, on)   Auto, kept per champion
--   Stats.build(hero, level)     the points a champion fights with: Auto's
--                                build, or the ones the player placed
--
-- Layers (owner, 2026-12-17): champion (data/heroes.lua) -> class base ->
-- points spent. The champion's health, damage, strike speed and cooldowns
-- in data/heroes.lua are its level 1 values: the class base's main stat,
-- Stamina, Crit and Haste are counted inside them (the champion's own
-- base is those values divided by what the class base gives), so a level 1
-- champion plays as it does without stats. The class's Mastery, Armor and
-- Ward are its strengths from level 1. Faction bonuses are on hold.

local Stats = {}

Stats.POINTS_PER_LEVEL = 10     -- owner, 2026-12-18 (was 5)
Stats.SECONDARY_CAP = 20       -- points one secondary can take
Stats.CRIT_MULT = 2            -- owner, 2026-12-17
Stats.DEFENSE_CAP = 0.6        -- Armor and Ward never cut more than this
Stats.ARMOR_K = 80             -- cut = points / (points + 80): 20 points cut 20%
Stats.HASTE_CAP = 0.5          -- cooldowns never shrink past half
Stats.HOLD_AT = 25             -- Tank Mastery: holds one more foe at this

Stats.order = { "str", "agi", "int", "sta", "crit", "haste", "mastery", "vers", "armor", "ward", "pen" }

Stats.info = {
    str = { name = "Strength", short = "STR", kind = "main", text = "+1% damage (main stat)" },
    agi = { name = "Agility", short = "AGI", kind = "main", text = "+1% damage (main stat)" },
    int = { name = "Intellect", short = "INT", kind = "main", text = "+1% damage (main stat), +1% healing" },
    sta = { name = "Stamina", short = "STA", kind = "health", text = "+1% max health" },
    crit = { name = "Crit", short = "CRIT", kind = "secondary", text = "+1% chance a hit deals double" },
    haste = { name = "Haste", short = "HASTE", kind = "secondary", text = "+1% strike speed, 1% shorter cooldowns" },
    mastery = { name = "Mastery", short = "MAST", kind = "secondary", text = "+1% of the class bonus" },
    vers = { name = "Versatility", short = "VERS", kind = "secondary", text = "+1% damage dealt, 0.5% less taken" },
    armor = { name = "Armor", short = "ARM", kind = "defense", text = "cuts physical damage taken: 20 points cut 20%" },
    ward = { name = "Ward", short = "WARD", kind = "defense", text = "cuts magic damage taken: 20 points cut 20%" },
    pen = { name = "Penetration", short = "PEN", kind = "secondary", text = "ignores 2% of Armor and Ward" },
}

-- Classes (owner, 2026-12-17). base: the level 1 sheet, 20 points of
-- main / Stamina / Crit / Haste / Mastery each, then Armor and Ward. main:
-- the stat a champion of this class grows from (Melee and Ranged DPS name
-- it per hero). The main stat raises all of the champion's damage. each:
-- what one Mastery point does, for the Stats tab (systems/stat_panel.lua).
Stats.classes = {
    tank = { name = "Tank", main = "str",
        mastery = "Block: chance to take no damage from a hit; holds 1 more foe at 25 Mastery",
        each = "+1% chance to block a hit; at 25, holds one more foe",
        base = { main = 5, sta = 10, crit = 0, haste = 0, mastery = 5, armor = 20, ward = 5 } },
    healer = { name = "Healer", main = "int",
        mastery = "Healing and mending +2% each",
        each = "+2% healing and mending",
        base = { main = 8, sta = 4, crit = 0, haste = 4, mastery = 4, armor = 5, ward = 20 } },
    bard = { name = "Bard", main = "int",
        mastery = "+1% to tower buffs and foe weakening: strength and length",
        each = "+1% strength and length of buffs and hexes",
        base = { main = 6, sta = 4, crit = 0, haste = 4, mastery = 6, armor = 5, ward = 15 } },
    melee = { name = "Melee DPS", main = "agi",
        mastery = "+1% damage to foes within 100 of the champion",
        each = "+1% damage to foes within 3 tiles",
        base = { main = 8, sta = 4, crit = 4, haste = 4, mastery = 0, armor = 10, ward = 5 } },
    ranged = { name = "Ranged DPS", main = "agi",
        mastery = "+1% damage to foes beyond 100 of the champion, +0.5% range",
        each = "+1% damage to foes past 3 tiles, +0.5% reach",
        base = { main = 10, sta = 2, crit = 8, haste = 0, mastery = 0, armor = 5, ward = 10 } },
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

-- Does a point in this stat do anything for this champion? Strength and
-- Agility only count as the main stat; Intellect also adds healing, for
-- champions with an ability that mends.
function Stats.helps(hero, stat)
    if Stats.info[stat].kind ~= "main" or stat == Stats.main(hero) then return true end
    if stat ~= "int" then return false end
    for _, a in ipairs(hero and hero.abilities or {}) do
        for _, e in ipairs(a.effects or {}) do
            if e.kind == "mend" or e.kind == "heal" then return true end
        end
    end
    return false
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
    out[Stats.main(hero)] = c.base.main or 0
    return out
end

-- Where a stat's level 1 value comes from, for the sheet: { { "Tank", 10 } }
function Stats.sources(hero, spent, stat)
    local c = Stats.class(hero)
    local out = {}
    local b = Stats.base(hero)[stat] or 0
    if b > 0 then out[#out + 1] = { c.name, b } end
    local n = math.max(0, math.floor(tonumber(spent and spent[stat]) or 0))
    if n > 0 then out[#out + 1] = { "Points", n } end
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

-- Per point. Stat weights (owner, 2026-12-17): one point gives about 1%
-- of the one thing its stat drives.
Stats.MAIN_PER = 0.01      -- damage
Stats.INT_HEAL = 0.01      -- healing, Intellect
Stats.STA_PER = 0.01       -- max health
Stats.CRIT_PER = 0.01      -- chance
Stats.PEN_PER = 0.02       -- share of the target's Armor and Ward ignored
Stats.HEALER_MASTERY = 2   -- Healer: healing and mending per Mastery point, in %
Stats.RANGED_RANGE = 0.5   -- Ranged: range per Mastery point, in % (damage is 1%)

local function critChance(sheet) return Stats.CRIT_PER * sheet.crit end

-- Armor and Ward points to a cut: every point is the same +1.25% effective
-- health against that kind, at any total
function Stats.cut(points)
    points = math.max(0, points or 0)
    return math.min(Stats.DEFENSE_CAP, points / (points + Stats.ARMOR_K))
end

-- A sheet's effects. Damage, health, healing, strike speed and cooldowns
-- are relative to the class base (see the header): 1 at a bare level 1
-- sheet. Chances (Crit, Block) and Armor and Ward are the sheet's own.
function Stats.effects(hero, spent)
    local s = Stats.sheet(hero, spent)
    local b = Stats.base(hero)
    local m = Stats.main(hero)
    local e = {}
    e.sheet = s
    e.class = hero and hero.class or "tank"
    e.crit = critChance(s)
    -- the level 1 damage already holds the base crits on average
    local baseCrit = 1 + critChance(b) * (Stats.CRIT_MULT - 1)
    e.damage = (1 + Stats.MAIN_PER * s[m]) / (1 + Stats.MAIN_PER * b[m]) / baseCrit
    e.physical, e.magic = e.damage, e.damage
    e.heal = (1 + Stats.INT_HEAL * s.int) / (1 + Stats.INT_HEAL * b.int)
    e.health = (1 + Stats.STA_PER * s.sta) / (1 + Stats.STA_PER * b.sta)
    e.haste = 0.01 * s.haste
    e.speed = (1 + e.haste) / (1 + 0.01 * b.haste)
    e.cooldown = math.max(Stats.HASTE_CAP, 1 - e.haste) / (1 - 0.01 * b.haste)
    e.mastery = 0.01 * s.mastery
    e.vers = 0.01 * s.vers
    e.armor = Stats.cut(s.armor)
    e.ward = Stats.cut(s.ward)
    e.pen = math.min(1, Stats.PEN_PER * s.pen)
    -- Class Mastery
    e.block = e.class == "tank" and e.mastery or 0
    e.extraHold = (e.class == "tank" and s.mastery >= Stats.HOLD_AT) and 1 or 0
    if e.class == "healer" then e.heal = e.heal * (1 + Stats.HEALER_MASTERY * e.mastery) end
    e.support = e.class == "bard" and e.mastery or 0
    e.close = e.class == "melee" and e.mastery or 0
    e.far = e.class == "ranged" and e.mastery or 0
    e.range = 1 + (e.class == "ranged" and Stats.RANGED_RANGE * e.mastery or 0)
    return e
end

-- Damage dealt, before crits and Mastery. The main stat raises every
-- kind; the kind only picks the target's Armor or Ward.
function Stats.dealt(e, kind)
    return e.damage * (1 + e.vers)
end

-- Share of a hit that gets through: Armor or Ward by kind, then Versatility
function Stats.taken(e, kind)
    local cut = kind == "magic" and e.ward or (kind == "physical" and e.armor or 0)
    return (1 - cut) * (1 - e.vers * 0.5)
end

-- Strike interval and cooldown factors
function Stats.strikeFactor(e) return 1 / e.speed end
function Stats.cooldownFactor(e) return e.cooldown end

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

-- Has the player ever kept a build of their own for this champion?
function Stats.hasBuild(heroId)
    local ok, Save = pcall(require, 'systems.save')
    local p = ok and Save.getCurrentProfile and Save.getCurrentProfile()
    return p ~= nil and type(p.heroStats) == "table" and type(p.heroStats[heroId]) == "table"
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

-- Auto (owner, 2026-12-17: "have an auto option if the player doesn't want
-- to manage them"): a champion on Auto fights with Stats.autoSpend for its
-- level instead of placed points. Kept per champion in the profile
-- (heroAuto); unset means Auto. Used in every battle and boss fight
-- (owner, 2026-12-22), see Stats.build.
function Stats.isAuto(heroId)
    local ok, Save = pcall(require, 'systems.save')
    local p = ok and Save.getCurrentProfile and Save.getCurrentProfile()
    if not p or type(p.heroAuto) ~= "table" or p.heroAuto[heroId] == nil then return true end
    return p.heroAuto[heroId] == true
end

function Stats.setAuto(heroId, on)
    local ok, Save = pcall(require, 'systems.save')
    local p = ok and Save.getCurrentProfile and Save.getCurrentProfile()
    if not p then return false end
    if type(p.heroAuto) ~= "table" then p.heroAuto = {} end
    p.heroAuto[heroId] = on and true or false
    p.timestamp = os.time()
    Save.saveProfile(p, Save.activeSlot())
    return true
end

-- A plain build, the stats placed in turn: the champion's own list
-- (data/heroes.lua auto), else main stat, main stat, Stamina, Mastery,
-- Crit. A capped secondary's point goes to the list's first stat that is
-- not a secondary (Stamina for Haste and Stamina, else the main stat).
-- Used by Auto, tests and the balance bot.
function Stats.autoSpend(hero, level)
    local spent = {}
    local main = Stats.main(hero)
    local order = (hero and hero.auto) or { main, main, "sta", "mastery", "crit" }
    local spare = main
    for _, k in ipairs(order) do if not SECONDARY[k] then spare = k; break end end
    local n = Stats.points(level)
    local i = 0
    while n > 0 do
        i = i % #order + 1
        local k = order[i]
        if SECONDARY[k] and (spent[k] or 0) >= Stats.SECONDARY_CAP then k = spare end
        spent[k] = (spent[k] or 0) + 1
        n = n - 1
    end
    return spent
end

-- The points a champion of this level fights with. More placed than the
-- level grants (a damaged or edited save) falls back to Auto's build.
function Stats.build(hero, level)
    if not Stats.isAuto(hero.id) then
        local spent = Stats.spent(hero.id)
        if total(spent) <= Stats.points(level) then return spent end
    end
    return Stats.autoSpend(hero, level)
end

-- Points a level changed from 5 to 10 (owner, 2026-12-18). A profile whose
-- champions levelled before then gets a one-time line on the champion
-- screen; a profile with no champion past level 1 is marked quietly.
function Stats.rateNotice()
    local ok, Save = pcall(require, 'systems.save')
    local p = ok and Save.getCurrentProfile and Save.getCurrentProfile()
    if not p or p.pointsRate == Stats.POINTS_PER_LEVEL then return nil end
    local HeroLevel = require 'systems.hero_level'
    local levelled = false
    for _, xp in pairs(type(p.heroXp) == "table" and p.heroXp or {}) do
        if HeroLevel.fromXp(tonumber(xp) or 0) > 1 then levelled = true end
    end
    p.pointsRate = Stats.POINTS_PER_LEVEL
    Save.saveProfile(p, Save.activeSlot())
    if not levelled then return nil end
    return "Champions now earn " .. Stats.POINTS_PER_LEVEL .. " stat points a level; the new points are unspent."
end

return Stats
