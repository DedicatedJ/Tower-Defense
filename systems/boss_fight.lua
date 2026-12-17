-- The boss fight rules (docs/DESIGN.md section 6): a turn-based fight after
-- the last wave of a boss map. No drawing here: states/boss_fight.lua draws
-- it and tests/boss.lua plays it. Every roll comes from the fight's own
-- seeded generator, so a fight is repeatable and a snapshot resumes exactly.
--
--   BossFight.new(opts)          a fresh fight
--     opts.boss      data/bosses.lua id
--     opts.hero      data/heroes.lua id
--     opts.level     champion level (1..10)
--     opts.spent     the champion's stat points (systems/stats.lua); nil
--                    means a plain build for the level (Stats.autoSpend)
--     opts.lives     lives left after the last wave (10 shield each)
--     opts.towers    standing towers: { dps, rank, kind } each, dps the
--                    tower's battle damage per second (BossFight.towerDps),
--                    kind "physical" or "magic" (its shots)
--     opts.faction   the player's faction id (volley flavor)
--     opts.supplies  { repair_kit = n, freeze_potion = n }
--     opts.seed      the generator's seed
--   BossFight.restore(snapshot)  a fight from fight:snapshot()
--   fight:options()              the menu: { id, label, ok, reason, turns } ...
--   fight:targets()              what a single-target action can pick:
--                                { index = 0 (boss) or add i, name, hp, maxHp }
--   fight:act(action)            plays one round: the champion's action and
--                                the boss's move in Speed order, then the
--                                volley and burns; returns the events in the
--                                order they happened (a list of { text, kind, ... })
--     action { kind = "attack", target = i } | { kind = "ability", slot = 1..3,
--            target = i } | { kind = "item", id = ware id } | { kind = "guard" }
--   fight.result                 nil, "win" or "loss"
--   fight:snapshot()             plain table for systems/battle_save.lua
--
-- Scale (owner, 2026-12-16): one turn is about 10 seconds of battle. Attack
-- deals 3x the champion's strike damage per second; abilities deal what
-- data/heroes.lua lists; the champion's stats scale both (systems/stats.lua:
-- main stat by damage kind, Versatility, Crit, Haste, Mastery, and Armor,
-- Ward and Block against the boss's hits). The boss's Armor and Ward cut
-- physical and magic damage, the volley's included (owner, 2026-12-17).
-- Cooldowns and effect times become turns: seconds / 10, rounded (cooldowns
-- 1 to 5, effects at least 1). Each life left is 10 shield. Each standing
-- tower adds 10% of its battle damage per second, times its rank, every
-- turn (the volley).
--
-- Owner calls (2026-12-17): Repair Kit gives 50 shield (5 lives x 10);
-- Freeze Potion makes the boss lose its next turn, with the stun rule.
--
-- Turn rules A (owner, 2026-12-17): the player picks a move and the boss
-- picks one in secret, a weighted roll from its phase's pool (data/bosses.lua)
-- on the fight's generator. The faster side acts first, ties to the
-- champion: the champion's Speed is its strikes per second (Haste raises
-- it), the boss's is its data speed, cut by a slow. Guard and items always
-- act first. Then the volley and burns, then the round ends. A warned big
-- move is shown a turn ahead and is the boss's next move. A stun that lands
-- before the boss acts cancels this round's move, after it the next one.
--
-- Rules this file sets (approved by the owner, 2026-12-17; the tests tune the numbers):
--   stun or freeze  the boss and its adds skip their next turn; after a
--                   skip the boss shrugs off stuns for its next 2 turns
--   mend            heals 8% of the champion's health per life
--   rally, empower  times the champion's hits and the volley, this round
--                   and the next
--   faction volley  Radiant: the champion's hits deal 15% more while any
--                   tower stands; Shadow: the volley also weakens the boss's
--                   next hit by 15%; Twilight: the volley also hits each add
--                   for a quarter of its damage
--   damage rolls    90% to 110%

local Heroes = require 'data.heroes'
local Bosses = require 'data.bosses'
local HeroLevel = require 'systems.hero_level'
local Stats = require 'systems.stats'

local BossFight = {}
BossFight.__index = BossFight

BossFight.SHIELD_PER_LIFE = 10
BossFight.VOLLEY_SHARE = 0.10
BossFight.ATTACK_MULT = 3
BossFight.REPAIR_SHIELD = 50
BossFight.MEND_PER_LIFE = 0.08
BossFight.STUN_IMMUNE = 2
BossFight.WALL_DOWN = 2
BossFight.RADIANT_AURA = 1.15
BossFight.SHADOW_WEAKEN = 0.85   -- the boss's next hit, after a Shadow volley
BossFight.TWILIGHT_CHAIN = 0.25
-- A hit is a share of the champion's level 5 health; this is what level 5
-- added before stats (8% a level), kept so the bosses' numbers stand
BossFight.MID_HEALTH = 1.32

------------------------------------------------------------------------
-- Generator: Park-Miller, exact in doubles (LuaJIT and Lua 5.1 alike)

local function nextRoll(self)
    self.rng = (self.rng * 16807) % 2147483647
    return self.rng / 2147483647
end

local function turnsOf(seconds, lo, hi)
    local t = math.floor((seconds or 0) / 10 + 0.5)
    return math.max(lo or 1, math.min(hi or 99, t))
end
BossFight.turnsOf = turnsOf

-- A tower's battle damage per second from its instance (upgrades applied,
-- buffs not): systems/tower.lua divides the interval by attackSpeedMod
function BossFight.towerDps(t)
    local dmg, interval = t.damage or 0, t.attackSpeed or 1
    for _, u in ipairs(t.appliedUpgrades or {}) do
        if u.damageMod then dmg = dmg * u.damageMod end
        if u.attackSpeedMod then interval = interval / u.attackSpeedMod end
    end
    if interval <= 0 then return 0 end
    return dmg / interval
end

------------------------------------------------------------------------
-- Setup

function BossFight.new(opts)
    local boss = Bosses.byId[opts.boss]
    local hero = Heroes.get(opts.hero)
    assert(boss, "no boss " .. tostring(opts.boss))
    assert(hero, "no hero " .. tostring(opts.hero))
    local self = setmetatable({}, BossFight)
    self.bossId, self.heroId = boss.id, hero.id
    self.level = math.max(1, math.min(HeroLevel.MAX, opts.level or 1))
    self.faction = opts.faction or hero.faction
    self.towers = {}
    for _, t in ipairs(opts.towers or {}) do
        self.towers[#self.towers + 1] = { dps = t.dps or 0, rank = t.rank or 1, kind = t.kind or "magic" }
    end
    self.supplies = {}
    for k, v in pairs(opts.supplies or {}) do self.supplies[k] = v end
    self.rng = math.max(1, math.floor(opts.seed or 1) % 2147483646 + 1)
    self.lives = math.max(0, opts.lives or 0)

    self.spent = opts.spent or Stats.autoSpend(hero, self.level)
    self.stats = Stats.effects(hero, self.spent)
    local maxHp = math.floor(hero.health * self.stats.health + 0.5)
    self.champ = {
        hp = maxHp, maxHp = maxHp, shield = self.lives * BossFight.SHIELD_PER_LIFE,
        cooldowns = { 0, 0, 0 }, guard = false, buffs = {}, critAcc = 0, blockAcc = 0,
    }
    self.boss = {
        hp = boss.health, maxHp = boss.health, phase = 1,
        immune = 0, skip = false, telegraph = nil,
        hex = nil, burn = nil, slow = nil,
    }
    -- a normal hit: hitShare of this champion's health at level 5
    local mid = hero.health * BossFight.MID_HEALTH
    self.hit = math.floor(boss.hitShare * mid + 0.5)
    self.addHits = {}
    for id, add in pairs(boss.adds or {}) do
        self.addHits[id] = math.floor((add.hitShare or 0) * mid + 0.5)
    end
    self.adds = {}
    self.round = 1
    self.result = nil
    self.history = {}
    return self
end

function BossFight:bossDef() return Bosses.byId[self.bossId] end
function BossFight:heroDef() return Heroes.get(self.heroId) end
function BossFight:phaseDef() return self:bossDef().phases[self.boss.phase] end

local SNAP = { "bossId", "heroId", "level", "spent", "faction", "towers", "supplies", "rng", "lives", "hit", "addHits",
    "champ", "boss", "adds", "round", "result" }

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

function BossFight:snapshot()
    local s = {}
    for _, k in ipairs(SNAP) do s[k] = copy(self[k]) end
    return s
end

function BossFight.restore(s)
    local self = setmetatable({}, BossFight)
    for _, k in ipairs(SNAP) do self[k] = copy(s[k]) end
    self.adds = self.adds or {}
    self.champ.buffs = self.champ.buffs or {}
    -- saves from before add types: one Zombie hit
    if not self.addHits then self.addHits = { zombie = s.addHit or 0 } end
    -- saves from before stats: a plain build for the level
    local hero = Heroes.get(self.heroId)
    self.spent = self.spent or Stats.autoSpend(hero, self.level)
    self.stats = Stats.effects(hero, self.spent)
    self.history = {}
    return self
end

------------------------------------------------------------------------
-- Numbers the menu and the tests read

function BossFight:speed()
    local a = self:heroDef().attack
    return self.stats.speed / math.max(0.1, a.interval or 1)
end

-- The boss's Speed: its data speed, cut by a slow
function BossFight:bossSpeed()
    local v = self:bossDef().speed or 1
    if self.boss.slow then v = v * (1 - self.boss.slow.amount) end
    return v
end

-- Who acts first this round with this action: "champion" or "boss"
function BossFight:firstFor(action)
    local k = action and action.kind
    if k == "guard" or k == "item" then return "champion" end
    return self:speed() >= self:bossSpeed() and "champion" or "boss"
end

local function buffMult(self)
    local m = 1
    for _, b in pairs(self.champ.buffs) do m = m * b.mult end
    return m
end

function BossFight:damageMult()
    local m = buffMult(self)
    if self.faction == "radiant" and #self.towers > 0 then m = m * BossFight.RADIANT_AURA end
    return m
end

-- The champion's stats on damage of a kind (Melee Mastery: always close)
function BossFight:kindMult(kind)
    return Stats.dealt(self.stats, kind or "magic") * (1 + (self.stats.close or 0))
end

function BossFight:strikeKind() return Stats.strikeKind(self:heroDef()) end

function BossFight:attackDamage()
    local a = self:heroDef().attack
    return BossFight.ATTACK_MULT * (a.damage / math.max(0.1, a.interval or 1)) * self:damageMult()
        * self:kindMult(self:strikeKind())
end

-- Share of a hit of `kind` that gets through the boss's Armor or Ward
function BossFight:resist(kind, pen)
    local def = self:bossDef()
    local r = kind == "physical" and (def.armor or 0) or (kind == "magic" and (def.ward or 0) or 0)
    return 1 - r * (1 - math.min(1, pen or 0))
end

-- Attack on the boss (0) or add i: the phase can blunt it (Airborne)
function BossFight:attackOn(index)
    local d = self:attackDamage()
    if (index or 0) == 0 then
        d = d * (self:phaseDef().attackTaken or 1) * self:resist(self:strikeKind(), self.stats.pen)
    end
    return d
end

-- The Attack option's line: what it deals, and less on the boss when a
-- phase or the Shield Wall blunts it
function BossFight:attackText()
    local d = self:attackDamage()
    local onBoss = self:attackOn(0)
    if self:wallUp() and onBoss < (self:bossDef().wallBreak or math.huge) then onBoss = onBoss * 0.5 end
    local text = math.floor(d + 0.5) .. " to one foe"
    if math.floor(onBoss + 0.5) ~= math.floor(d + 0.5) then
        text = text .. ", " .. math.floor(onBoss + 0.5) .. " to the boss"
    end
    return text
end

-- The Shield Wall is up: phase with a wall, and not broken
function BossFight:wallUp()
    return self:phaseDef().wall and (self.boss.wallDown or 0) <= 0 and self.boss.hp > 0
end

-- The volley on the boss: each tower's share, cut by the boss's Armor or
-- Ward by the tower's kind. kind = "physical" or "magic" for that part only.
function BossFight:volley(kind)
    local v = 0
    for _, t in ipairs(self.towers) do
        if not kind or t.kind == kind then
            v = v + BossFight.VOLLEY_SHARE * t.dps * t.rank * self:resist(t.kind or "magic")
        end
    end
    return v * buffMult(self)
end

function BossFight:aliveAdds()
    local n = 0
    for _, a in ipairs(self.adds) do if a.hp > 0 then n = n + 1 end end
    return n
end

-- The boss's next move when it is known ahead (a warned big move), else nil:
-- other moves are picked in secret when the round is played
function BossFight:nextMove()
    return self.boss.telegraph
end

-- The boss's move for this round: the warned big move, else a weighted roll
-- from the phase's pool (a move listed twice is twice as likely). boss.force
-- (tests) picks the move once.
function BossFight:chooseMove()
    local b = self.boss
    if b.telegraph then return b.telegraph end
    if b.force then
        local id = b.force
        b.force = nil
        return id
    end
    local pool = self:phaseDef().pool
    return pool[math.min(#pool, math.floor(nextRoll(self) * #pool) + 1)]
end

------------------------------------------------------------------------
-- Damage

local function roll(self, amount)
    return amount * (0.9 + 0.2 * nextRoll(self))
end

local function event(list, text, kind, extra)
    local e = extra or {}
    e.text, e.kind = text, kind or "info"
    list[#list + 1] = e
    return e
end

-- Damage to the boss (index 0) or add i; returns what landed
-- kind and pen: a champion's hit on the boss meets its Armor or Ward
-- (the volley comes in already cut)
function BossFight:hurt(index, amount, ev, source, kind, pen)
    amount = roll(self, amount)
    if index == 0 then
        local b = self.boss
        if b.hp <= 0 then return 0 end
        if kind then amount = amount * self:resist(kind, pen) end
        -- Shield Wall: half damage, unless this hit is big enough to break it
        if self:wallUp() then
            if amount >= (self:bossDef().wallBreak or math.huge) then
                b.wallDown = BossFight.WALL_DOWN
                event(ev, (source or "Hit") .. " breaks the Shield Wall", "phase", { wall = false })
            else
                amount = amount * 0.5
            end
        end
        amount = amount * (self:phaseDef().takenMult or 1)
        if b.hex then amount = amount * b.hex.mult end
        amount = math.max(1, math.floor(amount + 0.5))
        b.hp = math.max(0, b.hp - amount)
        event(ev, (source or "Hit") .. ": " .. amount .. " to " .. self:bossDef().name, "hurt",
            { target = 0, amount = amount })
    else
        local a = self.adds[index]
        if not a or a.hp <= 0 then return 0 end
        amount = math.max(1, math.floor(amount + 0.5))
        a.hp = math.max(0, a.hp - amount)
        event(ev, (source or "Hit") .. ": " .. amount .. " to the " .. a.name, "hurt",
            { target = index, amount = amount })
        if a.hp <= 0 then event(ev, "The " .. a.name .. " falls", "fall", { target = index }) end
    end
    return amount
end

-- A champion's hit: Crit on every 1/chance-th hit (the share is exact)
function BossFight:champHit(index, amount, ev, source, kind)
    local c = self.champ
    c.critAcc = (c.critAcc or 0) + self.stats.crit
    if c.critAcc >= 1 then
        c.critAcc = c.critAcc - 1
        amount = amount * Stats.CRIT_MULT
        source = (source or "Hit") .. " (critical)"
    end
    return self:hurt(index, amount, ev, source, kind, self.stats.pen)
end

-- Damage to the champion; a Tank's Block first, shield next, Guard halves
-- the boss's next hit, Armor or Ward by kind and Versatility cut the rest
function BossFight:hurtChampion(amount, ev, name, fromBoss, kind)
    local c = self.champ
    if (self.stats.block or 0) > 0 then
        c.blockAcc = (c.blockAcc or 0) + self.stats.block
        if c.blockAcc >= 1 then
            c.blockAcc = c.blockAcc - 1
            event(ev, self:heroDef().name .. " blocks " .. name, "guard", { blocked = true })
            if fromBoss then c.guard = false end
            return
        end
    end
    amount = roll(self, amount) * Stats.taken(self.stats, kind or "physical")
    if fromBoss and c.guard then
        amount = amount / 2
        c.guard = false
        name = name .. " (guarded)"
    end
    amount = math.max(1, math.floor(amount + 0.5))
    local soaked = math.min(c.shield, amount)
    c.shield = c.shield - soaked
    c.hp = math.max(0, c.hp - (amount - soaked))
    local hero = self:heroDef().name
    event(ev, name .. ": " .. amount .. " to " .. hero .. (soaked > 0 and (" (" .. soaked .. " on the shield)") or ""),
        "struck", { amount = amount, soaked = soaked })
end

------------------------------------------------------------------------
-- The menu

function BossFight:abilityTurns(slot)
    local ab = self:heroDef().abilities[slot]
    return ab and turnsOf(ab.cooldown * Stats.cooldownFactor(self.stats), 1, 5) or 0
end

-- One plain line per ability: what it does in this fight
function BossFight:abilityText(slot)
    local ab = self:heroDef().abilities[slot]
    if not ab then return "" end
    local parts = {}
    for _, e in ipairs(ab.effects) do
        local dmg = self:kindMult(e.dmg)
        if e.kind == "nova" then parts[#parts + 1] = math.floor(e.damage * dmg + 0.5) .. " to the boss and every add"
        elseif e.kind == "smite" then parts[#parts + 1] = math.floor(e.damage * dmg + 0.5) .. " to one foe" .. (e.stun and ", stuns the boss" or "")
        elseif e.kind == "strike" then parts[#parts + 1] = math.floor(e.damage * dmg + 0.5) .. " to the boss and " .. (e.count - 1) .. " adds"
        elseif e.kind == "burn" then parts[#parts + 1] = math.floor(e.dps * 10 * dmg + 0.5) .. " burn a turn for " .. turnsOf(e.time) .. (turnsOf(e.time) == 1 and " turn" or " turns")
        elseif e.kind == "slow" then parts[#parts + 1] = "slows the boss"
        elseif e.kind == "stun" then parts[#parts + 1] = "the boss skips its next turn"
        elseif e.kind == "hex" then parts[#parts + 1] = "boss takes " .. math.floor((Stats.boost(self.stats, e.mult) - 1) * 100 + 0.5) .. "% more"
        elseif e.kind == "rally" then parts[#parts + 1] = "hits and volley x" .. string.format("%.2g", Stats.boost(self.stats, e.damage or 1) * Stats.boost(self.stats, e.rate or 1))
        elseif e.kind == "empower" then parts[#parts + 1] = "hits and volley x" .. string.format("%.2g", (e.damage or 1) * (e.rate or 1))
        elseif e.kind == "mend" then parts[#parts + 1] = "heals " .. math.floor(e.lives * BossFight.MEND_PER_LIFE * self.champ.maxHp * self.stats.heal + 0.5)
        elseif e.kind == "heal" then parts[#parts + 1] = "heals " .. math.floor(e.fraction * self.champ.maxHp * self.stats.heal + 0.5)
        end
    end
    return table.concat(parts, "; ")
end

local function needsTarget(effects)
    for _, e in ipairs(effects) do if e.kind == "smite" then return true end end
    return false
end
BossFight.needsTarget = needsTarget

function BossFight:options()
    local hero = self:heroDef()
    local out = {}
    out[#out + 1] = { id = "attack", kind = "attack", label = "Attack", ok = true, target = true,
        text = self:attackText() }
    for slot = 1, 3 do
        local ab = hero.abilities[slot]
        if ab then
            local cd = self.champ.cooldowns[slot] or 0
            out[#out + 1] = { id = "ability" .. slot, kind = "ability", slot = slot, label = ab.name,
                key = ({ "Q", "W", "E" })[slot], ok = cd <= 0, turns = cd,
                reason = cd > 0 and ("ready in " .. cd .. (cd == 1 and " turn" or " turns")) or nil,
                target = needsTarget(ab.effects), text = self:abilityText(slot),
                cooldown = self:abilityTurns(slot) }
        end
    end
    out[#out + 1] = { id = "item", kind = "item", label = "Item", ok = true, text = "Satchel supplies" }
    out[#out + 1] = { id = "guard", kind = "guard", label = "Guard", ok = not self.champ.guard,
        reason = self.champ.guard and "already on guard" or nil, text = "halves the boss's next hit" }
    return out
end

-- Satchel choices: { id, name, stock, ok, reason, text }
function BossFight:items()
    local b = self.boss
    return {
        { id = "repair_kit", name = "Repair Kit", stock = self.supplies.repair_kit or 0,
          ok = (self.supplies.repair_kit or 0) > 0, text = "+" .. BossFight.REPAIR_SHIELD .. " shield",
          reason = (self.supplies.repair_kit or 0) <= 0 and "none in your satchel" or nil },
        { id = "freeze_potion", name = "Freeze Potion", stock = self.supplies.freeze_potion or 0,
          ok = (self.supplies.freeze_potion or 0) > 0 and b.immune <= 0 and not b.skip,
          text = "the boss loses its next turn",
          reason = (self.supplies.freeze_potion or 0) <= 0 and "none in your satchel"
              or (b.skip and "the boss already loses its next turn")
              or (b.immune > 0 and ("the boss shrugs off frost for " .. b.immune .. (b.immune == 1 and " more turn" or " more turns")))
              or nil },
    }
end

function BossFight:targets()
    local out = { { index = 0, name = self:bossDef().name, hp = self.boss.hp, maxHp = self.boss.maxHp } }
    for i, a in ipairs(self.adds) do
        if a.hp > 0 then out[#out + 1] = { index = i, name = a.name, hp = a.hp, maxHp = a.maxHp } end
    end
    return out
end

------------------------------------------------------------------------
-- Champion turn

local function stunBoss(self, ev, what)
    local b = self.boss
    -- any stun breaks a Shield Wall, also one the boss shrugs off
    if self:wallUp() then
        b.wallDown = BossFight.WALL_DOWN
        event(ev, "The " .. what .. " breaks the Shield Wall", "phase", { wall = false })
    end
    if b.skip then return end
    if b.immune > 0 then
        event(ev, self:bossDef().name .. " shrugs off the " .. what, "info")
        return
    end
    b.skip = true
    event(ev, self:bossDef().name .. " will lose its next turn", "stun")
end

local function applyEffects(self, ab, target, ev)
    local name = ab.name
    local st = self.stats
    for _, e in ipairs(ab.effects) do
        local kind = e.dmg or "magic"
        local m = self:damageMult() * self:kindMult(kind)
        if e.kind == "nova" then
            self:champHit(0, e.damage * m, ev, name, kind)
            for i in ipairs(self.adds) do self:champHit(i, e.damage * m, ev, name, kind) end
        elseif e.kind == "smite" then
            self:champHit(target or 0, e.damage * m, ev, name, kind)
            if e.stun and (target or 0) == 0 then stunBoss(self, ev, "stun") end
        elseif e.kind == "strike" then
            self:champHit(0, e.damage * m, ev, name, kind)
            local left = (e.count or 1) - 1
            for i, a in ipairs(self.adds) do
                if left <= 0 then break end
                if a.hp > 0 then self:champHit(i, e.damage * m, ev, name, kind); left = left - 1 end
            end
        elseif e.kind == "burn" then
            local per = e.dps * 10 * self:kindMult(kind) * self:resist(kind, st.pen)
            self.boss.burn = { dmg = per, turns = turnsOf(e.time) }
            for _, a in ipairs(self.adds) do if a.hp > 0 then a.burn = { dmg = per, turns = turnsOf(e.time) } end end
            event(ev, name .. ": " .. self:bossDef().name .. " burns", "effect")
        elseif e.kind == "slow" then
            self.boss.slow = { amount = math.min(0.9, e.amount * (1 + st.support)), turns = turnsOf(Stats.lengthen(st, e.time)) }
            event(ev, name .. ": " .. self:bossDef().name .. " is slowed", "effect")
        elseif e.kind == "stun" then
            stunBoss(self, ev, "stun")
        elseif e.kind == "hex" then
            local mult = Stats.boost(st, e.mult)
            self.boss.hex = { mult = mult, turns = turnsOf(Stats.lengthen(st, e.time)) }
            event(ev, name .. ": " .. self:bossDef().name .. " takes " .. math.floor((mult - 1) * 100 + 0.5) .. "% more", "effect")
        elseif e.kind == "rally" or e.kind == "empower" then
            -- this round and the next (counted down at each round's end)
            -- a Bard's Mastery strengthens a rally (not the champion's own empower)
            local mult = (e.damage or 1) * (e.rate or 1)
            if e.kind == "rally" then mult = Stats.boost(st, e.damage or 1) * Stats.boost(st, e.rate or 1) end
            local t = e.kind == "rally" and Stats.lengthen(st, e.time) or e.time
            self.champ.buffs[e.kind] = { mult = mult, turns = turnsOf(t) + 1 }
            event(ev, name .. ": hits and volley x" .. string.format("%.2g", mult), "effect")
        elseif e.kind == "mend" or e.kind == "heal" then
            local c = self.champ
            local amount = (e.kind == "mend" and e.lives * BossFight.MEND_PER_LIFE * c.maxHp or e.fraction * c.maxHp) * st.heal
            local before = c.hp
            c.hp = math.min(c.maxHp, c.hp + math.floor(amount + 0.5))
            event(ev, name .. ": " .. self:heroDef().name .. " heals " .. (c.hp - before), "heal", { amount = c.hp - before })
        end
    end
end

-- Can the champion do this now: true, or false and why (changes nothing)
function BossFight:allowed(action)
    local c = self.champ
    local kind = action and action.kind
    if kind == "attack" then return true end
    if kind == "ability" then
        local ab = self:heroDef().abilities[action.slot or 0]
        if not ab or (c.cooldowns[action.slot] or 0) > 0 then return false, "not ready" end
        return true
    end
    if kind == "item" then
        for _, it in ipairs(self:items()) do
            if it.id == action.id then return it.ok, it.reason end
        end
        return false, "no such supply"
    end
    if kind == "guard" then
        if c.guard then return false, "already on guard" end
        return true
    end
    return false, "unknown action"
end

function BossFight:championTurn(action, ev)
    local c = self.champ
    local kind = action.kind
    if kind == "attack" then
        local t = action.target or 0
        if t ~= 0 and not (self.adds[t] and self.adds[t].hp > 0) then t = 0 end
        -- attackOn already holds the boss's Armor or Ward
        self:champHit(t, self:attackOn(t), ev, "Attack", nil)
    elseif kind == "ability" then
        local ab = self:heroDef().abilities[action.slot or 0]
        if not ab or (c.cooldowns[action.slot] or 0) > 0 then return false, "not ready" end
        applyEffects(self, ab, action.target, ev)
        c.cooldowns[action.slot] = self:abilityTurns(action.slot)
    elseif kind == "item" then
        local item
        for _, it in ipairs(self:items()) do if it.id == action.id then item = it end end
        if not item or not item.ok then return false, item and item.reason or "no such supply" end
        self.supplies[item.id] = item.stock - 1
        self.used = self.used or {}
        self.used[item.id] = (self.used[item.id] or 0) + 1
        if item.id == "repair_kit" then
            c.shield = c.shield + BossFight.REPAIR_SHIELD
            event(ev, "Repair Kit: +" .. BossFight.REPAIR_SHIELD .. " shield", "heal")
        else
            event(ev, "Freeze Potion: frost grips " .. self:bossDef().name, "effect")
            stunBoss(self, ev, "frost")
        end
    elseif kind == "guard" then
        if c.guard then return false, "already on guard" end
        c.guard = true
        event(ev, self:heroDef().name .. " raises a guard", "guard")
    else
        return false, "unknown action"
    end
    return true
end

------------------------------------------------------------------------
-- Between turns

function BossFight:checkPhase(ev)
    local def = self:bossDef()
    local b = self.boss
    while def.phases[b.phase + 1] and b.hp > 0 and b.hp < def.phases[b.phase + 1].below * b.maxHp do
        b.phase = b.phase + 1
        local p = def.phases[b.phase]
        event(ev, def.name .. " " .. (p.enter or "changes"), "phase", { phase = b.phase })
    end
end

function BossFight:checkEnd(ev)
    if self.result then return true end
    if self.boss.hp <= 0 then
        self.result = "win"
        for _, a in ipairs(self.adds) do a.hp = 0 end
        event(ev, self:bossDef().name .. " falls", "win")
        return true
    end
    if self.champ.hp <= 0 then
        self.result = "loss"
        event(ev, self:heroDef().name .. " falls", "loss")
        return true
    end
    return false
end

local function volleyPhase(self, ev)
    if #self.towers == 0 then return end
    local v = self:volley()
    if v <= 0 then return end
    self:hurt(0, v, ev, "Tower volley")
    if self.faction == "shadow" and self.boss.hp > 0 then
        self.boss.weakened = BossFight.SHADOW_WEAKEN
        event(ev, "The volley weakens " .. self:bossDef().name .. "'s next hit", "effect", { weaken = true })
    end
    if self.faction == "twilight" then
        for i, a in ipairs(self.adds) do
            if a.hp > 0 then self:hurt(i, v * BossFight.TWILIGHT_CHAIN, ev, "Chain") end
        end
    end
end

local function tickEffects(self, ev)
    local b = self.boss
    local c = self.champ
    if c.burn and c.hp > 0 then
        self:hurtChampion(c.burn.dmg, ev, "Burning", false, "magic")
        c.burn.turns = c.burn.turns - 1
        if c.burn.turns <= 0 then c.burn = nil end
    end
    if b.burn then
        self:hurt(0, b.burn.dmg, ev, "Burn")
        b.burn.turns = b.burn.turns - 1
        if b.burn.turns <= 0 then b.burn = nil end
    end
    for i, a in ipairs(self.adds) do
        if a.burn and a.hp > 0 then
            self:hurt(i, a.burn.dmg, ev, "Burn")
            a.burn.turns = a.burn.turns - 1
            if a.burn.turns <= 0 then a.burn = nil end
        end
    end
end

-- Round end: effects run down
local function endRound(self)
    local b = self.boss
    for _, k in ipairs({ "hex", "slow" }) do
        if b[k] then
            b[k].turns = b[k].turns - 1
            if b[k].turns <= 0 then b[k] = nil end
        end
    end
    for k, buff in pairs(self.champ.buffs) do
        buff.turns = buff.turns - 1
        if buff.turns <= 0 then self.champ.buffs[k] = nil end
    end
    for i = 1, 3 do
        if (self.champ.cooldowns[i] or 0) > 0 then self.champ.cooldowns[i] = self.champ.cooldowns[i] - 1 end
    end
    -- fallen adds leave the field
    local keep = {}
    for _, a in ipairs(self.adds) do if a.hp > 0 then keep[#keep + 1] = a end end
    self.adds = keep
    self.round = self.round + 1
end

------------------------------------------------------------------------
-- Boss turn

function BossFight:bossTurn(ev, id)
    local def = self:bossDef()
    local b = self.boss
    local c = self.champ
    -- a broken Shield Wall comes back after its turns are up
    if (b.wallDown or 0) > 0 then
        b.wallDown = b.wallDown - 1
        if b.wallDown <= 0 and self:wallUp() then
            event(ev, def.name .. " raises the Shield Wall again", "phase", { wall = true })
        end
    end
    if b.skip then
        b.skip = false
        b.immune = BossFight.STUN_IMMUNE
        event(ev, def.name .. " loses its turn", "stun")
        c.guard = false
        return
    end
    if b.immune > 0 then b.immune = b.immune - 1 end
    local p = self:phaseDef()
    local hit = self.hit * (p.hitMult or 1)
    -- a Shadow volley weakened this hit
    if b.weakened then
        hit = hit * b.weakened
        b.weakened = nil
    end
    -- the move picked at the round's start (a phase change since keeps it)
    if not def.moves[id or ""] then id = self:chooseMove() end
    local move = def.moves[id]
    local kind = move.dmg or "physical"
    if move.kind == "hit" then
        self:hurtChampion(hit * (move.mult or 1), ev, move.name, true, kind)
    elseif move.kind == "double" then
        self:hurtChampion(hit, ev, move.name, true, kind)
        if c.hp > 0 then self:hurtChampion(hit, ev, move.name, true, kind) end
    elseif move.kind == "warn" then
        if not move.noHit then self:hurtChampion(hit, ev, move.name, true, kind) end
        b.telegraph = move.big
        local big = def.moves[move.big].name
        event(ev, def.name .. " " .. (move.warnText or "gathers itself") .. ": " .. big .. " next turn. Guard!", "warn",
            { move = move.big })
    elseif move.kind == "big" then
        b.telegraph = nil
        self:hurtChampion(hit * (move.mult or def.bigMult), ev, move.name, true, kind)
        if move.burn and c.hp > 0 then
            c.burn = { dmg = math.floor(self.hit * move.burn.share + 0.5), turns = move.burn.turns }
            event(ev, self:heroDef().name .. " is burning", "struck", { burn = true })
        end
    elseif move.kind == "raise" then
        local add = def.adds[move.add]
        local n = math.min(move.count, (move.cap or 99) - self:aliveAdds())
        for _ = 1, n do
            self.adds[#self.adds + 1] = { id = move.add, name = add.name, hp = add.health, maxHp = add.health }
        end
        if n > 0 then
            event(ev, move.name .. ": " .. n .. " " .. add.name .. (n == 1 and "" or "s") .. " " .. (move.verb or "rise"),
                "raise", { count = n })
        end
        -- a raise that also attacks, or one with no room left, strikes instead
        if move.alsoHit or n <= 0 then
            local other = def.moves[move.hit or "slam"]
            self:hurtChampion(hit, ev, other and other.name or move.name, true, other and other.dmg or "physical")
        end
    end
    c.guard = false
    -- the adds strike too; healers mend the boss
    for _, a in ipairs(self.adds) do
        local ad = def.adds[a.id] or {}
        if a.hp > 0 and c.hp > 0 and (self.addHits[a.id] or 0) > 0 then
            self:hurtChampion(self.addHits[a.id], ev, a.name, false, ad.dmg or "physical")
        end
        if a.hp > 0 and ad.heal and b.hp > 0 and b.hp < b.maxHp then
            local before = b.hp
            b.hp = math.min(b.maxHp, b.hp + math.floor(ad.heal * b.maxHp + 0.5))
            event(ev, "The " .. a.name .. " mends " .. def.name .. ": +" .. (b.hp - before), "heal",
                { amount = b.hp - before, boss = true })
        end
    end
    if p.reassemble and self:aliveAdds() > 0 and b.hp > 0 then
        local before = b.hp
        b.hp = math.min(b.maxHp, b.hp + math.floor(p.reassemble * b.maxHp + 0.5))
        event(ev, def.name .. " reassembles: +" .. (b.hp - before), "heal", { amount = b.hp - before, boss = true })
    end
end

------------------------------------------------------------------------
-- A round: the champion's action and the boss's move in Speed order, then
-- the volley and burns

function BossFight:act(action)
    local ev = {}
    if self.result then return ev end
    local ok, why = self:allowed(action)
    if not ok then
        event(ev, why or "cannot do that", "refused")
        return ev, false
    end
    self.history[#self.history + 1] = action
    -- the boss picks in secret before either side moves
    local move = self:chooseMove()
    local order = { "champion", "boss" }
    if self:firstFor(action) == "boss" then
        order = { "boss", "champion" }
        event(ev, self:bossDef().name .. " is faster and moves first", "order", { first = "boss" })
    end
    for _, side in ipairs(order) do
        if side == "boss" then self:bossTurn(ev, move) else self:championTurn(action, ev) end
        self:checkPhase(ev)
        if self:checkEnd(ev) then return ev, true end
    end
    volleyPhase(self, ev)
    tickEffects(self, ev)
    self:checkPhase(ev)
    self:checkEnd(ev)
    endRound(self)
    return ev, true
end

return BossFight
