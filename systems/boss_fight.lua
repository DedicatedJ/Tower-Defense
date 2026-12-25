-- The boss fight rules (docs/DESIGN.md section 6): a turn-based party fight
-- after the last wave of a boss map. No drawing here: states/boss_fight.lua
-- draws it and tests/boss.lua plays it. Every roll comes from the fight's
-- own seeded generator, so a fight is repeatable and a snapshot resumes
-- exactly.
--
--   BossFight.new(opts)          a fresh fight
--     opts.boss      data/bosses.lua id
--     opts.hero      the lead champion (data/heroes.lua id): party slot 1
--     opts.level     its level (1..10)
--     opts.spent     its stat points (systems/stats.lua); nil means a plain
--                    build for the level (Stats.autoSpend)
--     opts.partner   optional { hero, level, spent }: party slot 2
--     opts.towers    standing towers: { dps, rank, kind, name, rate, sprite } each,
--                    dps the tower's battle damage per second
--                    (BossFight.towerDps), kind "physical" or "magic" (its
--                    shots), rate shots a second
--     opts.towerPick optional index into opts.towers: that tower fights in
--                    the party (the next slot); the rest fill the limit gauge
--     opts.lives     lives left after the last wave (10 shield each, shared
--                    by the party)
--     opts.faction   the player's faction id (limit break flavor)
--     opts.supplies  { repair_kit = n, freeze_potion = n }
--     opts.seed      the generator's seed
--   BossFight.restore(snapshot)  a fight from fight:snapshot()
--   fight.party                  members: { kind = "hero" | "tower", name,
--                                hp, maxHp, down, guard, ... }; party[1] is
--                                the lead (fight.champ, kept for old callers)
--   fight:options(i)             member i's menu: { id, label, ok, reason, turns } ...
--   fight:targets()              what a single-target action can pick:
--                                { index = 0 (boss) or add i, name, hp, maxHp }
--   fight:act(actions)           plays one round. actions: { [i] = action }
--                                per member, or one action for the lead;
--                                members without one act on their own
--                                (fight:autoAction). Every living member and
--                                the boss act once, in Speed order; then the
--                                burns, and the round ends. Returns the events
--                                in the order they happened ({ text, kind,
--                                actor = "boss" or member i, member = i hit, ... })
--     action { kind = "attack", target = i } | { kind = "ability", slot = 1..3,
--            target = i } | { kind = "item", id = ware id } | { kind = "guard" }
--            | { kind = "limit" } (the lead, when the gauge is full)
--   fight.result                 nil, "win" or "loss"
--   fight:snapshot()             plain table for systems/battle_save.lua
--
-- Scale (owner, 2026-12-16): one turn is about 10 seconds of battle. Attack
-- deals 3x the member's strike damage per second (a tower's: its battle
-- damage per second); abilities deal what data/heroes.lua lists; a
-- champion's stats scale both (systems/stats.lua). The boss's Armor and
-- Ward cut physical and magic damage by kind (owner, 2026-12-17). Cooldowns
-- and effect times become turns: seconds / 10, rounded (cooldowns 1 to 5,
-- effects at least 1). Each life left is 10 shield.
--
-- Owner calls (2026-12-17): Repair Kit gives 50 shield (5 lives x 10);
-- Freeze Potion makes the boss lose its next turn, with the stun rule.
--
-- Party (owner, 2026-12-17): the lead, a partner (default by class: a
-- Tank's partner is the faction's Healer or Bard, anyone else's the Tank;
-- the player can pick another) and one standing tower the player picks.
-- A fallen member is out for this fight; the fight is lost when every
-- champion is down. A Tank on Guard covers an ally: the boss's next
-- single-target hit on another member lands on the Tank instead.
--
-- Turn rules (owner, 2026-12-17): every member picks a move and the boss
-- picks one in secret, a weighted roll from its phase's pool
-- (data/bosses.lua) on the fight's generator. Guard and items act first;
-- then the faster acts first, ties to the party, then by slot. A member's
-- Speed is its strikes (a tower's shots) per second, raised by Haste; the
-- boss's is its data speed, cut by a slow. A warned big move is shown a turn
-- ahead and is the boss's next move. A stun that lands before the boss acts
-- cancels this round's move, after it the next one. Then burns, then the
-- round ends.
--
-- Limit break (owner, 2026-12-17: the volley becomes the limit break): the
-- towers that stand outside the party and the damage the party takes fill a
-- gauge; full, the lead can fire the Volley: every such tower's share at
-- once, cut by the boss's Armor or Ward by each tower's kind, with the
-- faction's flavor. Numbers below are first drafts (mine).
--
-- Rules this file sets (approved by the owner, 2026-12-17; the tests tune the numbers):
--   stun or freeze  the boss and its adds skip their next turn; after a
--                   skip the boss shrugs off stuns for its next 2 turns
--   mend            heals every member 8% of its health per life
--   heal            heals the most hurt member (mine)
--   rally           times the party's hits and the Volley, this round and
--                   the next; empower: the caster's own hits
--   Volley flavor   Radiant: the party's hits deal 15% more for 2 rounds;
--                   Shadow: the boss's next hit is 15% weaker; Twilight:
--                   each add also takes a quarter of the Volley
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
BossFight.RADIANT_TURNS = 2
BossFight.SHADOW_WEAKEN = 0.85
BossFight.TWILIGHT_CHAIN = 0.25
-- Limit break: the gauge fills LIMIT_PER_ROUND a round however many towers
-- stand (owner, 2026-12-17: more towers make the Volley stronger, not more
-- frequent; the number is mine); damage taken adds its share of the party's
-- health (mine); the Volley deals LIMIT_TURNS rounds of the old volley at once
BossFight.LIMIT_PER_ROUND = 0.25  -- 1 / LIMIT_TURNS: over a long fight, the old volley a round
BossFight.LIMIT_TURNS = 4
-- A tower in the party (first drafts, mine): health by rank
BossFight.TOWER_HP_BASE, BossFight.TOWER_HP_RANK = 100, 100
-- A hit is a share of the champions' level 5 health; this is what level 5
-- added before stats (8% a level), kept so the bosses' numbers stand
BossFight.MID_HEALTH = 1.32
BossFight.MAX_THRALLS = 4     -- Ossian's thralls standing at once
BossFight.THRALL_BLOCK = 0.5  -- a thrall takes this share of one boss hit, then falls (owner, 2026-12-17)

-- Tower specials (owner, 2026-12-17, DESIGN "Tower specials"): a tower in
-- the party gets a third command from its battle special, keyed by tower
-- type. "Fire" is the tower's Attack (3x its battle damage per second),
-- cut by the boss's Armor or Ward by the tower's kind. turns: the cooldown
-- in rounds, counted like a champion's ability (mine).
BossFight.SPECIALS = {
    archer_tower   = { name = "Arrow Storm", turns = 3, kind = "storm" },
    cannon_tower   = { name = "Breaching Shot", turns = 3, kind = "shot", mult = 2, breach = true },
    holy_guardian  = { name = "Sanctuary", turns = 4, kind = "sanctuary", cut = 0.20 },
    light_bringer  = { name = "Smite", turns = 3, kind = "shot", mult = 2.5, reveal = true },
    magic_tower    = { name = "Arcane Lance", turns = 3, kind = "shot", mult = 2, pen = 0.5 },
    frost_tower    = { name = "Brittle Frost", turns = 4, kind = "shot", mult = 1, brittle = 1.15 },
    soul_harvester = { name = "Soul Siphon", turns = 3, kind = "shot", mult = 1, siphon = 0.5 },
    void_walker    = { name = "Void Rot", turns = 4, kind = "rot", share = 0.5, rounds = 3 },
    crossbow_tower = { name = "Rapid Bolts", turns = 3, kind = "bolts", count = 3, mult = 0.8 },
    bombard_tower  = { name = "Heavy Shell", turns = 3, kind = "shot", mult = 1.5, splash = 0.5 },
    balance_keeper = { name = "Even the Scales", turns = 3, kind = "scales", high = 3, low = 1.5, at = 0.7 },
    harmony_weaver = { name = "Resonance", turns = 4, kind = "resonance", mult = 1.15 },
}
-- "for 2 rounds" and "this round and the next": counted down at each
-- round's end, like Bone Wall's ward
BossFight.SPECIAL_ROUNDS = 2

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

-- Shots a second from a tower instance
function BossFight.towerRate(t)
    local interval = t.attackSpeed or 1
    for _, u in ipairs(t.appliedUpgrades or {}) do
        if u.attackSpeedMod then interval = interval / u.attackSpeedMod end
    end
    if interval <= 0 then return 1 end
    return 1 / interval
end

------------------------------------------------------------------------
-- Setup

local function heroMember(spec)
    local hero = Heroes.get(spec.hero)
    assert(hero, "no hero " .. tostring(spec.hero))
    local level = math.max(1, math.min(HeroLevel.MAX, spec.level or 1))
    local spent = spec.spent or Stats.autoSpend(hero, level)
    local stats = Stats.effects(hero, spent)
    local maxHp = math.floor(hero.health * stats.health + 0.5)
    return {
        kind = "hero", heroId = hero.id, name = hero.name, level = level, spent = spent, stats = stats,
        hp = maxHp, maxHp = maxHp, cooldowns = { 0, 0, 0 }, guard = false, buffs = {}, critAcc = 0.5, blockAcc = 0,
    }
end

local function towerMember(t)
    local rank = t.rank or 1
    local maxHp = BossFight.TOWER_HP_BASE + BossFight.TOWER_HP_RANK * rank
    return {
        kind = "tower", name = t.name or "Tower", dps = t.dps or 0, rank = rank, dmgKind = t.kind or "magic",
        rate = t.rate or 1, sprite = t.sprite, type = t.type, pen = t.pen, hp = maxHp, maxHp = maxHp, guard = false, buffs = {}, cooldowns = {},
    }
end

-- The lead's fields old callers read: champ, stats, level, spent, heroId
local function link(self)
    local lead = self.party[1]
    self.champ = lead
    self.heroId = lead.heroId
    self.level = lead.level
    self.spent = lead.spent
    self.stats = lead.stats
end

function BossFight.new(opts)
    local boss = Bosses.byId[opts.boss]
    assert(boss, "no boss " .. tostring(opts.boss))
    local self = setmetatable({}, BossFight)
    self.bossId = boss.id
    self.party = { heroMember({ hero = opts.hero, level = opts.level, spent = opts.spent }) }
    if opts.partner and opts.partner.hero then
        self.party[#self.party + 1] = heroMember(opts.partner)
    end
    self.towers = {}
    for i, t in ipairs(opts.towers or {}) do
        local entry = { dps = t.dps or 0, rank = t.rank or 1, kind = t.kind or "magic", name = t.name, rate = t.rate,
            sprite = t.sprite, type = t.type, pen = t.pen, volley = t.volley }
        if i == opts.towerPick then
            self.party[#self.party + 1] = towerMember(entry)
        else
            self.towers[#self.towers + 1] = entry
        end
    end
    self.faction = opts.faction or Heroes.get(opts.hero).faction
    self.supplies = {}
    for k, v in pairs(opts.supplies or {}) do self.supplies[k] = v end
    self.rng = math.max(1, math.floor(opts.seed or 1) % 2147483646 + 1)
    self.lives = math.max(0, opts.lives or 0)
    self.shield = self.lives * BossFight.SHIELD_PER_LIFE
    self.buffs = {}
    self.gauge = 0
    self.thralls = 0
    self.boss = {
        hp = boss.health, maxHp = boss.health, phase = 1,
        immune = 0, skip = false, telegraph = nil,
        hex = nil, burn = nil, slow = nil,
    }
    -- a normal hit: hitShare of the champions' level 5 health (their average)
    local sum, n = 0, 0
    for _, m in ipairs(self.party) do
        if m.kind == "hero" then sum = sum + Heroes.get(m.heroId).health; n = n + 1 end
    end
    local mid = sum / math.max(1, n) * BossFight.MID_HEALTH
    self.hit = math.floor(boss.hitShare * mid + 0.5)
    self.addHits = {}
    for id, add in pairs(boss.adds or {}) do
        self.addHits[id] = math.floor((add.hitShare or 0) * mid + 0.5)
    end
    self.adds = {}
    self.round = 1
    self.result = nil
    self.history = {}
    link(self)
    -- what the boss does as it appears, for the screen to play first
    self.intro = {}
    if boss.phases[1].devour then self:devour(self.intro) end
    if boss.phases[1].muster then self:raise(self.intro, boss.phases[1].muster) end
    return self
end

function BossFight:bossDef() return Bosses.byId[self.bossId] end
function BossFight:heroDef(i) return Heroes.get(self.party[i or 1].heroId) end
function BossFight:phaseDef() return self:bossDef().phases[self.boss.phase] end
function BossFight:member(i) return self.party[i or 1] end

local SNAP = { "bossId", "faction", "towers", "supplies", "rng", "lives", "shield", "buffs", "gauge", "hit", "addHits",
    "party", "boss", "adds", "round", "result", "thralls", "chill", "dialog", "said",
    "lastAbility", "exposed" }

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

function BossFight:snapshot()
    local s = {}
    for _, k in ipairs(SNAP) do s[k] = copy(self[k]) end
    -- stats are worked out again on restore
    for _, m in ipairs(s.party) do m.stats = nil end
    return s
end

function BossFight.restore(s)
    local self = setmetatable({}, BossFight)
    for _, k in ipairs(SNAP) do self[k] = copy(s[k]) end
    -- saves from before the party: one champion
    if not self.party then
        local c = copy(s.champ or {})
        c.kind, c.heroId = "hero", s.heroId
        c.name = Heroes.get(s.heroId).name
        c.level = s.level or 1
        c.spent = s.spent
        self.shield = c.shield or 0
        c.shield = nil
        self.party = { c }
        -- the old per-round volley becomes the limit gauge
        self.gauge = 0
        self.buffs = c.buffs and { rally = c.buffs.rally } or {}
    end
    self.adds = self.adds or {}
    self.buffs = self.buffs or {}
    self.gauge = self.gauge or 0
    self.shield = self.shield or 0
    self.thralls = self.thralls or 0
    -- saves from before add types: one Zombie hit
    if not self.addHits then self.addHits = { zombie = s.addHit or 0 } end
    for _, m in ipairs(self.party) do
        m.buffs = m.buffs or {}
        m.cooldowns = m.cooldowns or {}
        if m.kind == "hero" then
            local hero = Heroes.get(m.heroId)
            -- saves from before stats: a plain build for the level
            m.spent = m.spent or Stats.autoSpend(hero, m.level)
            m.stats = Stats.effects(hero, m.spent)
        end
    end
    self.history = {}
    link(self)
    return self
end

------------------------------------------------------------------------
-- Numbers the menu and the tests read

function BossFight:alive(i)
    local m = self.party[i]
    return m ~= nil and not m.down and m.hp > 0
end

-- Hiding (Veil Matron; owner, 2026-12-16 and 2026-12-24): a hidden boss, and
-- adds marked hidden, are out of reach while no detecting tower stands, in
-- the party or outside it. A sapped or scorched one still counts. The same
-- towers detect in battle (systems/tower.lua special.detects; tests/matron.lua
-- holds the two lists together).
BossFight.DETECTS = { light_bringer = "Light Bringer", soul_harvester = "Soul Harvester",
    balance_keeper = "Balance Keeper" }

-- The name of a standing detecting tower, or nil
function BossFight:detector()
    for _, t in ipairs(self.towers) do
        if BossFight.DETECTS[t.type or ""] then return BossFight.DETECTS[t.type] end
    end
    for j, m in ipairs(self.party) do
        if m.kind == "tower" and self:alive(j) and BossFight.DETECTS[m.type or ""] then return BossFight.DETECTS[m.type] end
    end
    return nil
end

-- Can a hit aimed at the boss (0) or at add i reach it now
function BossFight:seen(i)
    if (i or 0) == 0 then return not self.boss.hidden or self:detector() ~= nil end
    local a = self.adds[i]
    local ad = a and (self:bossDef().adds or {})[a.id]
    return not (ad and ad.hidden) or self:detector() ~= nil
end

-- The first standing add a single hit can reach, or nil
function BossFight:firstAdd()
    for i, a in ipairs(self.adds) do
        if a.hp > 0 and self:seen(i) then return i end
    end
    return nil
end

-- Swallowing wards (Riftbreaker; owner, 2026-12-24). Each phase it silences
-- the tower type outside the party that adds most to the Volley, never the
-- one it took last, for at most `swallow.cap` of the whole Volley. It holds
-- one at a time: b.held = { type, name, share }, share being the part of
-- that type's damage that is lost. Flare opens its chest (b.chest: the damage
-- still needed); enough damage before the great move frees the ward, and
-- b.cracked softens that move.
local function wardKey(t) return t.type or t.name or "tower" end

local function volleyWorth(self, t) return t.dps * t.rank * (t.volley or 1) * self:resist(t.kind or "magic", t.pen) end

function BossFight:devour(ev)
    local def, b = self:bossDef(), self.boss
    local worth, name, all = {}, {}, 0
    for _, t in ipairs(self.towers) do
        local k, w = wardKey(t), volleyWorth(self, t)
        worth[k] = (worth[k] or 0) + w
        name[k] = name[k] or t.name or "Tower"
        all = all + w
    end
    local best
    for k, w in pairs(worth) do
        if k ~= b.lastHeld and w > 0 and (not best or w > worth[best] or (w == worth[best] and k < best)) then best = k end
    end
    if not best then return end
    b.held = { type = best, name = name[best], share = math.min(1, def.swallow.cap * all / worth[best]) }
    b.lastHeld = best
    ev[#ev + 1] = { kind = "devour", actor = "swallow", text = name[best] .. " falls silent: the Volley is "
        .. math.floor(100 * worth[best] * b.held.share / all + 0.5) .. "% weaker" }
end

-- The share of the Volley the swallowed ward takes away, 0 to 1
function BossFight:silenced()
    local held = self.boss.held
    if not held then return 0 end
    local all, lost = 0, 0
    for _, t in ipairs(self.towers) do
        local w = volleyWorth(self, t)
        all = all + w
        if wardKey(t) == held.type then lost = lost + w * held.share end
    end
    return all > 0 and lost / all or 0
end

-- How hard the boss's hits land in this phase: hitMult, and the heat of a
-- long last phase
function BossFight:phaseHit()
    local p = self:phaseDef()
    local m = p.hitMult or 1
    if p.heat then m = m * (1 + p.heat.step * math.max(0, (self.boss.heat or 0) + 2 - p.heat.from)) end
    return m
end

-- A member's Speed: strikes (a tower's shots) per second, cut by a Chill
function BossFight:speed(i)
    local m = self.party[i or 1]
    local cold = self.chill and (1 - self.chill.amount) or 1
    if m.kind == "tower" then return (m.rate or 1) * cold end
    local a = Heroes.get(m.heroId).attack
    return cold * m.stats.speed / math.max(0.1, a.interval or 1)
end

-- The boss's Speed: its data speed, cut by a slow
function BossFight:bossSpeed()
    local v = self:bossDef().speed or 1
    if self.boss.slow then v = v * (1 - self.boss.slow.amount) end
    return v
end

-- Who acts first between member i (the lead by default) with this action
-- and the boss: "champion" or "boss"
function BossFight:firstFor(action, i)
    local k = action and action.kind
    if k == "guard" or k == "item" then return "champion" end
    return self:speed(i) >= self:bossSpeed() and "champion" or "boss"
end

local function buffMult(self, m)
    local v = 1
    -- buffs with no damage multiplier (Bone Wall's ward) count as 1
    for _, b in pairs(self.buffs) do v = v * (b.mult or 1) end
    for _, b in pairs(m and m.buffs or {}) do v = v * (b.mult or 1) end
    return v
end

-- Party buffs and the member's own on its hits
function BossFight:damageMult(i)
    return buffMult(self, self.party[i or 1])
end

-- A champion's stats on damage of a kind (Melee Mastery: always close)
function BossFight:kindMult(kind, i)
    local m = self.party[i or 1]
    if m.kind ~= "hero" then return 1 end
    -- Melee and Ranged Mastery both count in a boss fight
    return Stats.dealt(m.stats, kind or "magic") * (1 + (m.stats.close or 0)) * (1 + (m.stats.far or 0))
end

function BossFight:strikeKind(i)
    local m = self.party[i or 1]
    if m.kind == "tower" then return m.dmgKind end
    return Stats.strikeKind(Heroes.get(m.heroId))
end

function BossFight:attackDamage(i)
    local m = self.party[i or 1]
    local base
    if m.kind == "tower" then
        base = BossFight.ATTACK_MULT * m.dps
    else
        local a = Heroes.get(m.heroId).attack
        base = BossFight.ATTACK_MULT * (a.damage / math.max(0.1, a.interval or 1))
    end
    return base * self:damageMult(i) * self:kindMult(self:strikeKind(i), i)
end

-- Share of a hit of `kind` that gets through the boss's Armor or Ward
function BossFight:resist(kind, pen)
    local def = self:bossDef()
    local r = kind == "physical" and (def.armor or 0) or (kind == "magic" and (def.ward or 0) or 0)
    return 1 - r * (1 - math.min(1, pen or 0))
end

local function penOf(m) return m.kind == "hero" and m.stats.pen or m.pen or 0 end

-- Attack by member i on the boss (0) or add index: the phase can blunt it
-- (Airborne), the boss's Armor or Ward cuts it
function BossFight:attackOn(index, i)
    local m = self.party[i or 1]
    local d = self:attackDamage(i)
    if (index or 0) == 0 then
        d = d * (self:phaseDef().attackTaken or 1) * self:resist(self:strikeKind(i), penOf(m))
    end
    return d
end

-- The Attack option's line: what it deals, and less on the boss when a
-- phase or the Shield Wall blunts it
function BossFight:attackText(i)
    local d = self:attackDamage(i)
    local onBoss = self:attackOn(0, i)
    if self:wallUp() and onBoss < (self:bossDef().wallBreak or math.huge) then onBoss = onBoss * 0.5 end
    local text = math.floor(d + 0.5) .. " to one foe"
    if math.floor(onBoss + 0.5) ~= math.floor(d + 0.5) then
        text = text .. ", " .. math.floor(onBoss + 0.5) .. " to the boss"
    end
    if not self:seen(0) and not self:firstAdd() then return "no foe in sight, only a detecting tower finds the boss" end
    return text
end

-- The Shield Wall is up: phase with a wall, and not broken
function BossFight:wallUp()
    return self:phaseDef().wall and (self.boss.wallDown or 0) <= 0 and self.boss.hp > 0
end

-- The Volley (limit break) on the boss: each tower outside the party, its
-- share for LIMIT_TURNS rounds, cut by the boss's Armor or Ward by the
-- tower's kind. kind = "physical" or "magic" for that part only.
function BossFight:volley(kind)
    local v = 0
    local held = self.boss.held
    for _, t in ipairs(self.towers) do
        if not kind or t.kind == kind then
            local w = BossFight.VOLLEY_SHARE * volleyWorth(self, t)
            -- a swallowed ward's towers are silent
            if held and wardKey(t) == held.type then w = w * (1 - held.share) end
            v = v + w
        end
    end
    return v * BossFight.LIMIT_TURNS * buffMult(self)
end

function BossFight:limitReady()
    return self.gauge >= 1 and #self.towers > 0 and self:seen(0)
end

-- Bone Wall's worth, in damage kept off the party (rescored 2026-12-18,
-- shared by Auto and the test bot): the ward covers one member, so it saves
-- that member's share of two rounds of hits; the add stun saves the hit of
-- each add still standing and not already stunned
function BossFight:wardWorth(cut)
    local n = 0
    for j = 1, #self.party do if self:alive(j) then n = n + 1 end end
    return self.hit * cut * 2 / math.max(1, n)
end

function BossFight:addStunWorth()
    local v = 0
    local b = self.boss
    if not b.skip and (b.immune or 0) <= 0 then v = v + self.hit end
    for _, a in ipairs(self.adds) do
        if a.hp > 0 and not a.skip then v = v + (self.addHits[a.id] or 0) end
    end
    return v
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
    if b.first then return b.first end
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

-- True when the boss is hidden and no tower finds it: whatever was aimed at
-- it is lost, said once per action
local function lost(self, ev, what)
    if self:seen(0) then return false end
    local last = ev[#ev]
    if not (last and last.lost == what) then
        event(ev, what .. ": " .. (self:bossDef().hiddenText or "no foe in sight"), "info", { lost = what })
    end
    return true
end

-- Damage to the boss (index 0) or add i; returns what landed
-- kind and pen: a hit on the boss meets its Armor or Ward (the Volley comes
-- in already cut); breach: the hit counts as big enough to break a Shield
-- Wall (Breaching Shot)
function BossFight:hurt(index, amount, ev, source, kind, pen, breach)
    amount = roll(self, amount)
    if index == 0 then
        local b = self.boss
        if b.hp <= 0 then return 0 end
        if kind then amount = amount * self:resist(kind, pen) end
        -- Shield Wall: half damage, unless this hit is big enough to break it
        if self:wallUp() then
            if breach or amount >= (self:bossDef().wallBreak or math.huge) then
                b.wallDown = BossFight.WALL_DOWN
                event(ev, (source or "Hit") .. " breaks the Shield Wall", "phase", { wall = false })
            else
                amount = amount * 0.5
            end
        end
        amount = amount * (self:phaseDef().takenMult or 1)
        if b.warded then amount = amount * (1 - b.warded.cut) end
        if b.hex then amount = amount * b.hex.mult end
        if b.brittle then amount = amount * b.brittle.mult end
        amount = math.max(1, math.floor(amount + 0.5))
        b.hp = math.max(0, b.hp - amount)
        event(ev, (source or "Hit") .. ": " .. amount .. " to " .. self:bossDef().name, "hurt",
            { target = 0, amount = amount })
        if b.chest and b.hp > 0 then
            b.chest = b.chest - amount
            if b.chest <= 0 then
                event(ev, "The chest cracks: " .. b.held.name .. " is free", "freed")
                b.chest, b.held, b.cracked = nil, nil, true
            end
        end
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

-- A member's hit: Crit on every 1/chance-th hit (the share is exact). The
-- count starts half full (owner, 2026-12-17), so a small chance can land
-- in a short fight.
function BossFight:champHit(index, amount, ev, source, kind, i)
    local m = self.party[i or 1]
    if (index or 0) == 0 and self.boss.hp > 0 and lost(self, ev, source or "Hit") then return 0 end
    if m.kind == "hero" then
        m.critAcc = (m.critAcc or 0) + m.stats.crit
        if m.critAcc >= 1 then
            m.critAcc = m.critAcc - 1
            amount = amount * Stats.CRIT_MULT
            source = (source or "Hit") .. " (critical)"
        end
    end
    local e0 = #ev + 1
    local landed = self:hurt(index, amount, ev, source, kind, penOf(m))
    for k = e0, #ev do ev[k].actor = ev[k].actor or (i or 1) end
    return landed
end

-- Damage to member i (the lead by default); a Tank's Block first, the
-- party's shield next, Guard halves the boss's hit, Armor or Ward by kind
-- and Versatility cut the rest
function BossFight:hurtChampion(amount, ev, name, fromBoss, kind, i)
    i = i or 1
    local m = self.party[i]
    if not m or m.down then return end
    local st = m.kind == "hero" and m.stats or nil
    if st and (st.block or 0) > 0 then
        m.blockAcc = (m.blockAcc or 0) + st.block
        if m.blockAcc >= 1 then
            m.blockAcc = m.blockAcc - 1
            event(ev, m.name .. " blocks " .. name, "guard", { blocked = true, member = i })
            return
        end
    end
    amount = roll(self, amount) * (st and Stats.taken(st, kind or "physical") or 1)
    if self.exposed then amount = amount * self.exposed.mult end
    if fromBoss and m.guard then
        amount = amount / 2
        name = name .. " (guarded)"
    end
    if m.buffs and m.buffs.ward then amount = amount * (1 - m.buffs.ward.cut) end
    -- Sanctuary: the whole party, with any ward on top (mine)
    if self.buffs.sanctuary then amount = amount * (1 - self.buffs.sanctuary.cut) end
    amount = math.max(1, math.floor(amount + 0.5))
    local soaked = math.min(self.shield, amount)
    self.shield = self.shield - soaked
    m.hp = math.max(0, m.hp - (amount - soaked))
    -- the limit gauge fills from the damage the party takes
    local total = 0
    for _, x in ipairs(self.party) do total = total + x.maxHp end
    self.gauge = math.min(1, self.gauge + amount / math.max(1, total))
    event(ev, name .. ": " .. amount .. " to " .. m.name .. (soaked > 0 and (" (" .. soaked .. " on the shield)") or ""),
        "struck", { amount = amount, soaked = soaked, member = i })
    if m.hp <= 0 then
        m.down = true
        m.guard = false
        m.burn = nil
        event(ev, m.name .. (m.kind == "tower" and " is destroyed" or " falls"), "down", { member = i })
    end
end

------------------------------------------------------------------------
-- Tower specials

-- Member i's special, or nil (a champion, or a tower from an old save)
function BossFight:special(i)
    local m = self.party[i or 1]
    return m and m.kind == "tower" and BossFight.SPECIALS[m.type or ""] or nil
end

-- mult Fires on the boss, after its Armor or Ward (pen: the share of it
-- ignored); breach: the Shield Wall does not halve it
function BossFight:specialOnBoss(i, mult, pen, breach)
    local d = self:attackDamage(i) * mult * self:resist(self:strikeKind(i), pen)
    if not breach and self:wallUp() and d < (self:bossDef().wallBreak or math.huge) then d = d * 0.5 end
    return d
end

-- One plain line: what member i's special does now
function BossFight:specialText(i)
    local sp = self:special(i)
    if not sp then return "" end
    local fire = self:attackDamage(i)
    local function n(v) return tostring(math.floor(v + 0.5)) end
    local k = sp.kind
    if k == "storm" then
        return n(self:specialOnBoss(i, 1)) .. " to the boss, " .. n(fire) .. " to every add"
    elseif k == "shot" then
        local parts = { n(self:specialOnBoss(i, sp.mult, sp.pen, sp.breach)) .. " to the boss" }
        if sp.pen then parts[#parts + 1] = "ignores half its Ward" end
        if sp.breach then parts[#parts + 1] = "breaks a Shield Wall" end
        if sp.reveal then parts[#parts + 1] = "reveals a hidden boss" end
        if sp.brittle then
            parts[#parts + 1] = "then it takes " .. n((sp.brittle - 1) * 100) .. "% more for "
                .. BossFight.SPECIAL_ROUNDS .. " rounds"
        end
        if sp.siphon then parts[#parts + 1] = "the most hurt member heals half of what lands" end
        if sp.splash then parts[#parts + 1] = n(fire * sp.splash) .. " to every add" end
        return table.concat(parts, "; ")
    elseif k == "sanctuary" then
        return "the party takes " .. n(sp.cut * 100) .. "% less this round and the next"
    elseif k == "rot" then
        return "the boss burns " .. n(fire * sp.share * self:resist(self:strikeKind(i))) .. " a round for "
            .. sp.rounds .. " rounds"
    elseif k == "bolts" then
        return sp.count .. " bolts of " .. n(fire * sp.mult) .. ", adds first"
    elseif k == "scales" then
        return n(self:specialOnBoss(i, self:scalesMult(sp))) .. " to the boss now; "
            .. sp.high .. "x Fire above " .. n(sp.at * 100) .. "% health, else " .. sp.low .. "x"
    elseif k == "resonance" then
        return "the party's hits deal " .. n((sp.mult - 1) * 100) .. "% more this round and the next"
    end
    return ""
end

-- Even the Scales: its multiplier at the boss's health now
function BossFight:scalesMult(sp)
    return self.boss.hp > sp.at * self.boss.maxHp and sp.high or sp.low
end

-- A tower's hit from its special: no crit; on the boss it meets Armor or
-- Ward (pen) and can breach the Shield Wall
local function towerHit(self, index, amount, ev, source, i, pen, breach)
    if index == 0 and self.boss.hp > 0 and lost(self, ev, source) then return 0 end
    local e0 = #ev + 1
    local kind = index == 0 and self:strikeKind(i) or nil
    local landed = self:hurt(index, amount, ev, source, kind, pen, breach)
    for k = e0, #ev do ev[k].actor = ev[k].actor or i end
    return landed
end

local mostHurt, healMember

local function useSpecial(self, ev, i)
    local m = self.party[i]
    local sp = self:special(i)
    local name = sp.name
    local fire = self:attackDamage(i)
    local b = self.boss
    local k = sp.kind
    if k == "storm" then
        towerHit(self, 0, fire, ev, name, i)
        for a, add in ipairs(self.adds) do
            if add.hp > 0 then towerHit(self, a, fire, ev, name, i) end
        end
    elseif k == "shot" then
        local landed = towerHit(self, 0, fire * sp.mult, ev, name, i, sp.pen, sp.breach)
        -- a standing Light Bringer already finds a hidden boss; Smite keeps
        -- it found for the rest of the round, even if the tower then falls
        if sp.reveal and b.hidden then
            b.hidden = nil
            event(ev, name .. ": " .. self:bossDef().name .. " is revealed", "effect")
        end
        if sp.brittle and b.hp > 0 and self:seen(0) then
            b.brittle = { mult = sp.brittle, turns = BossFight.SPECIAL_ROUNDS }
            event(ev, name .. ": " .. self:bossDef().name .. " takes " .. math.floor((sp.brittle - 1) * 100 + 0.5)
                .. "% more for " .. BossFight.SPECIAL_ROUNDS .. " rounds", "effect")
        end
        if sp.siphon and landed > 0 then
            local j = mostHurt(self)
            if j and self.party[j].hp < self.party[j].maxHp then healMember(self, j, landed * sp.siphon, ev, name) end
        end
        if sp.splash then
            for a, add in ipairs(self.adds) do
                if add.hp > 0 then towerHit(self, a, fire * sp.splash, ev, name, i) end
            end
        end
    elseif k == "sanctuary" then
        self.buffs.sanctuary = { cut = sp.cut, turns = BossFight.SPECIAL_ROUNDS }
        event(ev, name .. ": the party takes " .. math.floor(sp.cut * 100 + 0.5) .. "% less this round and the next",
            "effect", { cue = "ward_up" })
    elseif k == "rot" and not lost(self, ev, name) then
        b.rot = { dmg = fire * sp.share * self:resist(self:strikeKind(i)), turns = sp.rounds }
        event(ev, name .. ": " .. self:bossDef().name .. " rots", "effect")
    elseif k == "bolts" then
        -- each bolt at the first standing add, else the boss (mine)
        for _ = 1, sp.count do
            towerHit(self, self:firstAdd() or 0, fire * sp.mult, ev, name, i)
        end
    elseif k == "scales" then
        towerHit(self, 0, fire * self:scalesMult(sp), ev, name, i)
    elseif k == "resonance" then
        self.buffs.resonance = { mult = sp.mult, turns = BossFight.SPECIAL_ROUNDS }
        event(ev, name .. ": the party's hits deal " .. math.floor((sp.mult - 1) * 100 + 0.5)
            .. "% more this round and the next", "effect")
    end
    m.cooldowns[1] = sp.turns + (m.drained and 1 or 0)
    m.drained = nil
end

------------------------------------------------------------------------
-- The menu

function BossFight:abilityTurns(slot, i)
    local m = self.party[i or 1]
    if m.kind ~= "hero" then return 0 end
    local ab = Heroes.get(m.heroId).abilities[slot]
    return ab and turnsOf(ab.cooldown * Stats.cooldownFactor(m.stats), 1, 5) or 0
end

-- One plain line per ability: what it does in this fight
function BossFight:abilityText(slot, i)
    local m = self.party[i or 1]
    if m.kind ~= "hero" then return "" end
    local ab = Heroes.get(m.heroId).abilities[slot]
    if not ab then return "" end
    local st = m.stats
    local parts = {}
    for _, e in ipairs(ab.effects) do
        local dmg = self:kindMult(e.dmg, i)
        if e.kind == "nova" then parts[#parts + 1] = math.floor(e.damage * dmg + 0.5) .. " to the boss and every add"
        elseif e.kind == "smite" then parts[#parts + 1] = math.floor(e.damage * dmg + 0.5) .. " to one foe" .. (e.stun and ", stuns the boss" or "")
        elseif e.kind == "strike" then parts[#parts + 1] = math.floor(e.damage * dmg + 0.5) .. " to the boss and " .. (e.count - 1) .. " adds"
        elseif e.kind == "burn" then parts[#parts + 1] = math.floor(e.dps * 10 * dmg + 0.5) .. " burn a turn for " .. turnsOf(e.time) .. (turnsOf(e.time) == 1 and " turn" or " turns")
        elseif e.kind == "slow" then parts[#parts + 1] = "slows the boss"
        elseif e.kind == "stun" then parts[#parts + 1] = "the boss skips its next turn"
        elseif e.kind == "hex" then parts[#parts + 1] = "boss takes " .. math.floor((Stats.boost(st, e.mult) - 1) * 100 + 0.5) .. "% more"
        elseif e.kind == "rally" then parts[#parts + 1] = "party hits and Volley x" .. string.format("%.2g", Stats.boost(st, e.damage or 1) * Stats.boost(st, e.rate or 1))
        elseif e.kind == "empower" then parts[#parts + 1] = "own hits x" .. string.format("%.2g", (e.damage or 1) * (e.rate or 1))
        elseif e.kind == "mend" then parts[#parts + 1] = "heals the party " .. math.floor(e.lives * BossFight.MEND_PER_LIFE * 100 * st.heal + 0.5) .. "% each"
        elseif e.kind == "heal" then parts[#parts + 1] = "heals the most hurt " .. math.floor(e.fraction * 100 * st.heal + 0.5) .. "%"
        elseif e.kind == "thralls" then
            local n = e.bossCount or e.count
            parts[#parts + 1] = n .. (n == 1 and " thrall: it blocks half of a boss hit" or " thralls: each blocks half of a boss hit")
        elseif e.kind == "ward" then parts[#parts + 1] = "takes " .. math.floor(e.cut * 100 + 0.5) .. "% less this round and the next"
        elseif e.kind == "snare" then
            parts[#parts + 1] = math.floor(e.damage * dmg + 0.5) .. " to the boss and up to " .. (e.count - 1)
                .. " adds, which lose their next turn; the boss is 30% slower next round"
        elseif e.kind == "mark" then parts[#parts + 1] = "boss takes " .. math.floor((Stats.boost(st, e.mult) - 1) * 100 + 0.5) .. "% more"
        end
        if e.kind == "stun" and e.adds then parts[#parts + 1] = "every add loses its next turn" end
        if e.kind == "nova" and e.raise then parts[#parts + 1] = "adds it fells become thralls" end
        if e.kind == "smite" and e.splash then parts[#parts + 1] = math.floor(e.splash * dmg + 0.5) .. " to every other foe" end
    end
    return table.concat(parts, "; ")
end

local function needsTarget(effects)
    for _, e in ipairs(effects) do if e.kind == "smite" then return true end end
    return false
end
BossFight.needsTarget = needsTarget

function BossFight:options(i)
    i = i or 1
    local m = self.party[i]
    local out = {}
    out[#out + 1] = { id = "attack", kind = "attack", label = m.kind == "tower" and "Fire" or "Attack", ok = true,
        target = true, text = self:attackText(i) }
    if m.kind == "hero" then
        local hero = Heroes.get(m.heroId)
        for slot = 1, 3 do
            local ab = hero.abilities[slot]
            if ab then
                local cd = m.cooldowns[slot] or 0
                out[#out + 1] = { id = "ability" .. slot, kind = "ability", slot = slot, label = ab.name,
                    key = ({ "Q", "W", "E" })[slot], ok = cd <= 0, turns = cd,
                    reason = cd > 0 and ("ready in " .. cd .. (cd == 1 and " turn" or " turns")) or nil,
                    target = needsTarget(ab.effects), text = self:abilityText(slot, i),
                    cooldown = self:abilityTurns(slot, i) }
            end
        end
        out[#out + 1] = { id = "item", kind = "item", label = "Item", ok = true, text = "Satchel supplies" }
    end
    local sp = self:special(i)
    if sp then
        local cd = m.cooldowns[1] or 0
        out[#out + 1] = { id = "special", kind = "special", label = sp.name, key = "Q", ok = cd <= 0, turns = cd,
            reason = cd > 0 and ("ready in " .. cd .. (cd == 1 and " turn" or " turns")) or nil,
            text = self:specialText(i), cooldown = sp.turns }
    end
    local tank = m.kind == "hero" and Heroes.get(m.heroId).class == "tank"
    out[#out + 1] = { id = "guard", kind = "guard", label = m.kind == "tower" and "Shield" or "Guard", ok = not m.guard,
        reason = m.guard and "already on guard" or nil,
        text = tank and "halves the boss's next hit, covers an ally" or "halves the boss's next hit" }
    if i == 1 and #self.towers > 0 then
        local ready = self:limitReady()
        out[#out + 1] = { id = "limit", kind = "limit", label = "Volley", ok = ready,
            reason = not ready and (self.gauge >= 1 and "the boss is hidden"
                or ("gauge " .. math.floor(self.gauge * 100) .. "%")) or nil,
            text = "every other tower fires: about " .. math.floor(self:volley() + 0.5) }
    end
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
          ok = (self.supplies.freeze_potion or 0) > 0 and b.immune <= 0 and not b.skip and self:seen(0),
          text = "the boss loses its next turn",
          reason = (self.supplies.freeze_potion or 0) <= 0 and "none in your satchel"
              or (not self:seen(0) and "the boss is hidden")
              or (b.skip and "the boss already loses its next turn")
              or (b.immune > 0 and ("the boss shrugs off frost for " .. b.immune .. (b.immune == 1 and " more turn" or " more turns")))
              or nil },
    }
end

function BossFight:targets()
    local out = {}
    if self:seen(0) then
        out[1] = { index = 0, name = self:bossDef().name, hp = self.boss.hp, maxHp = self.boss.maxHp }
    end
    for i, a in ipairs(self.adds) do
        if a.hp > 0 and self:seen(i) then out[#out + 1] = { index = i, name = a.name, hp = a.hp, maxHp = a.maxHp } end
    end
    return out
end

------------------------------------------------------------------------
-- Members' turns

local addThralls

local function stunBoss(self, ev, what, name)
    local b = self.boss
    if lost(self, ev, name or what) then return end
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

-- The most hurt living member (share of health)
mostHurt = function(self)
    local best, bestF
    for j, m in ipairs(self.party) do
        if self:alive(j) then
            local f = m.hp / m.maxHp
            if not bestF or f < bestF then best, bestF = j, f end
        end
    end
    return best
end

healMember = function(self, j, amount, ev, source)
    local m = self.party[j]
    local before = m.hp
    m.hp = math.min(m.maxHp, m.hp + math.floor(amount + 0.5))
    event(ev, source .. ": " .. m.name .. " heals " .. (m.hp - before), "heal", { amount = m.hp - before, member = j })
end

-- Thralls rise, up to MAX_THRALLS standing at once
addThralls = function(self, n, ev, name, i)
    local before = self.thralls or 0
    self.thralls = math.min(BossFight.MAX_THRALLS, before + n)
    local got = self.thralls - before
    if got > 0 then
        event(ev, name .. ": " .. got .. (got == 1 and " thrall rises" or " thralls rise"), "effect", { thralls = self.thralls })
    end
end

local function applyEffects(self, ab, target, ev, i)
    local name = ab.name
    local m = self.party[i]
    local st = m.stats
    for _, e in ipairs(ab.effects) do
        local kind = e.dmg or "magic"
        local mult = self:damageMult(i) * self:kindMult(kind, i)
        if e.kind == "nova" then
            self:champHit(0, e.damage * mult, ev, name, kind, i)
            for a, add in ipairs(self.adds) do
                local was = add.hp
                self:champHit(a, e.damage * mult, ev, name, kind, i)
                -- Open Graves: an add it fells rises as a thrall
                if e.raise and was > 0 and add.hp <= 0 then addThralls(self, 1, ev, name, i) end
            end
        elseif e.kind == "smite" then
            local t = target or 0
            if t ~= 0 and not self:seen(t) then t = 0 end
            if t == 0 and not self:seen(0) then t = self:firstAdd() or 0 end
            self:champHit(t, e.damage * mult, ev, name, kind, i)
            if e.stun and t == 0 then stunBoss(self, ev, "stun", name) end
            -- Sunfall: the blast around it reaches every other foe
            if e.splash then
                if t ~= 0 then self:champHit(0, e.splash * mult, ev, name, kind, i) end
                for a, add in ipairs(self.adds) do
                    if a ~= t and add.hp > 0 then self:champHit(a, e.splash * mult, ev, name, kind, i) end
                end
            end
        elseif e.kind == "strike" then
            self:champHit(0, e.damage * mult, ev, name, kind, i)
            local left = (e.count or 1) - 1
            for a, add in ipairs(self.adds) do
                if left <= 0 then break end
                if add.hp > 0 then self:champHit(a, e.damage * mult, ev, name, kind, i); left = left - 1 end
            end
        elseif e.kind == "burn" then
            local per = e.dps * 10 * self:kindMult(kind, i) * self:resist(kind, st.pen)
            for _, a in ipairs(self.adds) do if a.hp > 0 then a.burn = { dmg = per, turns = turnsOf(e.time) } end end
            if not lost(self, ev, name) then
                self.boss.burn = { dmg = per, turns = turnsOf(e.time) }
                event(ev, name .. ": " .. self:bossDef().name .. " burns", "effect")
            end
        elseif (e.kind == "slow" or e.kind == "mark" or e.kind == "hex") and lost(self, ev, name) then
            -- the boss is hidden: nothing to slow or mark
            local _ = nil
        elseif e.kind == "slow" then
            self.boss.slow = { amount = math.min(0.9, e.amount * (1 + st.support)), turns = turnsOf(Stats.lengthen(st, e.time)) }
            event(ev, name .. ": " .. self:bossDef().name .. " is slowed", "effect")
        elseif e.kind == "stun" then
            stunBoss(self, ev, "stun", name)
            -- Bone Wall: every add loses its next turn too
            if e.adds then
                local n = 0
                for _, a in ipairs(self.adds) do if a.hp > 0 then a.skip = true; n = n + 1 end end
                if n > 0 then event(ev, name .. ": " .. (n == 1 and "the add loses" or ("all " .. n .. " adds lose")) .. " their next turn", "stun") end
            end
        elseif e.kind == "thralls" then
            addThralls(self, e.bossCount or e.count or 1, ev, name, i)
        elseif e.kind == "ward" then
            -- this round and the next (owner, 2026-12-17; counted down at
            -- each round's end); no damage multiplier
            m.buffs.ward = { cut = e.cut, turns = 2 }
            event(ev, name .. ": " .. m.name .. " takes " .. math.floor(e.cut * 100 + 0.5) .. "% less this round and the next", "effect", { cue = "ward_up" })
        elseif e.kind == "snare" then
            -- the boss and up to count - 1 adds; the adds lose their next
            -- turn, the boss is too big to bind and is slowed next round
            self:champHit(0, e.damage * mult, ev, name, kind, i)
            local left, n = (e.count or 1) - 1, 0
            for a, add in ipairs(self.adds) do
                if left <= 0 then break end
                if add.hp > 0 then
                    self:champHit(a, e.damage * mult, ev, name, kind, i)
                    left = left - 1
                    if add.hp > 0 then add.skip = true; n = n + 1 end
                end
            end
            if n > 0 then event(ev, name .. ": " .. n .. (n == 1 and " add loses its" or " adds lose their") .. " next turn", "stun") end
            if not lost(self, ev, name) then
                if not self.boss.slow or self.boss.slow.amount <= 0.3 then self.boss.slow = { amount = 0.3, turns = 2 } end
                event(ev, name .. ": " .. self:bossDef().name .. " is 30% slower next round", "effect")
            end
        elseif e.kind == "mark" then
            local hx = Stats.boost(st, e.mult)
            self.boss.hex = { mult = hx, turns = turnsOf(Stats.lengthen(st, e.time)) }
            event(ev, name .. ": " .. self:bossDef().name .. " takes " .. math.floor((hx - 1) * 100 + 0.5) .. "% more", "effect")
        elseif e.kind == "hex" then
            local hx = Stats.boost(st, e.mult)
            self.boss.hex = { mult = hx, turns = turnsOf(Stats.lengthen(st, e.time)) }
            event(ev, name .. ": " .. self:bossDef().name .. " takes " .. math.floor((hx - 1) * 100 + 0.5) .. "% more", "effect")
        elseif e.kind == "rally" then
            -- the party, this round and the next (counted down at each round's end);
            -- a Bard's Mastery strengthens it
            local r = Stats.boost(st, e.damage or 1) * Stats.boost(st, e.rate or 1)
            self.buffs.rally = { mult = r, turns = turnsOf(Stats.lengthen(st, e.time)) + 1 }
            event(ev, name .. ": party hits and Volley x" .. string.format("%.2g", r), "effect")
        elseif e.kind == "empower" then
            local r = (e.damage or 1) * (e.rate or 1)
            m.buffs.empower = { mult = r, turns = turnsOf(e.time) + 1 }
            event(ev, name .. ": " .. m.name .. "'s hits x" .. string.format("%.2g", r), "effect")
        elseif e.kind == "mend" then
            for j, x in ipairs(self.party) do
                if self:alive(j) then healMember(self, j, e.lives * BossFight.MEND_PER_LIFE * x.maxHp * st.heal, ev, name) end
            end
        elseif e.kind == "heal" then
            local j = mostHurt(self)
            if j then healMember(self, j, e.fraction * self.party[j].maxHp * st.heal, ev, name) end
        end
    end
end

-- Can member i do this now: true, or false and why (changes nothing)
function BossFight:allowed(action, i)
    i = i or 1
    local m = self.party[i]
    if not self:alive(i) then return false, (m and m.name or "That member") .. " is down" end
    local kind = action and action.kind
    if kind == "attack" then return true end
    if kind == "ability" then
        if m.kind ~= "hero" then return false, "not ready" end
        local ab = Heroes.get(m.heroId).abilities[action.slot or 0]
        if not ab or (m.cooldowns[action.slot] or 0) > 0 then return false, "not ready" end
        return true
    end
    if kind == "special" then
        if not self:special(i) then return false, "no special" end
        if (m.cooldowns[1] or 0) > 0 then return false, "not ready" end
        return true
    end
    if kind == "item" then
        if m.kind ~= "hero" then return false, "towers carry no satchel" end
        for _, it in ipairs(self:items()) do
            if it.id == action.id then return it.ok, it.reason end
        end
        return false, "no such supply"
    end
    if kind == "guard" then
        if m.guard then return false, "already on guard" end
        return true
    end
    if kind == "limit" then
        if i ~= 1 then return false, "only the lead calls the Volley" end
        if #self.towers == 0 then return false, "no other tower stands" end
        if self.gauge < 1 then return false, "the gauge is not full" end
        if not self:seen(0) then return false, "the boss is hidden" end
        return true
    end
    return false, "unknown action"
end

local function fireLimit(self, ev)
    local v = self:volley()
    self.gauge = 0
    event(ev, "Volley! Every tower fires", "limit")
    self:hurt(0, v, ev, "Volley")
    local def = self:bossDef()
    if self.faction == "radiant" then
        self.buffs.aura = { mult = BossFight.RADIANT_AURA, turns = BossFight.RADIANT_TURNS }
        event(ev, "Radiant light: the party's hits deal " .. math.floor((BossFight.RADIANT_AURA - 1) * 100 + 0.5)
            .. "% more for " .. BossFight.RADIANT_TURNS .. " rounds", "effect")
    elseif self.faction == "shadow" and self.boss.hp > 0 then
        self.boss.weakened = BossFight.SHADOW_WEAKEN
        event(ev, "The Volley weakens " .. def.name .. "'s next hit", "effect", { weaken = true })
    elseif self.faction == "twilight" then
        for a, add in ipairs(self.adds) do
            if add.hp > 0 then self:hurt(a, v * BossFight.TWILIGHT_CHAIN, ev, "Chain") end
        end
    end
end

function BossFight:championTurn(action, ev, i)
    i = i or 1
    local m = self.party[i]
    local e0 = #ev + 1
    local kind = action.kind
    if kind == "attack" then
        local t = action.target or 0
        if t ~= 0 and not (self.adds[t] and self.adds[t].hp > 0 and self:seen(t)) then t = 0 end
        if t == 0 and not self:seen(0) then t = self:firstAdd() or 0 end
        -- attackOn already holds the boss's Armor or Ward
        self:champHit(t, self:attackOn(t, i), ev, m.name .. (m.kind == "tower" and " fires" or " attacks"), nil, i)
    elseif kind == "ability" then
        local ab = Heroes.get(m.heroId).abilities[action.slot or 0]
        applyEffects(self, ab, action.target, ev, i)
        m.cooldowns[action.slot] = self:abilityTurns(action.slot, i) + (m.drained and 1 or 0)
        m.drained = nil
        if i == 1 then
            -- what an Echo copies; another ability breaks a repeat
            self.lastAbility = action.slot
            if self.boss.echoed ~= action.slot then self.boss.echoed = nil end
        end
    elseif kind == "item" then
        local item
        for _, it in ipairs(self:items()) do if it.id == action.id then item = it end end
        if not item or not item.ok then return false, item and item.reason or "no such supply" end
        self.supplies[item.id] = item.stock - 1
        self.used = self.used or {}
        self.used[item.id] = (self.used[item.id] or 0) + 1
        if item.id == "repair_kit" then
            self.shield = self.shield + BossFight.REPAIR_SHIELD
            event(ev, "Repair Kit: +" .. BossFight.REPAIR_SHIELD .. " shield", "heal", { cue = "ward_up" })
        else
            event(ev, "Freeze Potion: frost grips " .. self:bossDef().name, "effect")
            stunBoss(self, ev, "frost")
        end
    elseif kind == "guard" then
        m.guard = true
        event(ev, m.name .. " raises a guard", "guard")
    elseif kind == "limit" then
        fireLimit(self, ev)
    elseif kind == "special" then
        useSpecial(self, ev, i)
    end
    -- act (and slot): what the member did, for the figure's pose and effects
    for k = e0, #ev do ev[k].actor, ev[k].act, ev[k].slot = ev[k].actor or i, kind, action.slot end
    return true
end

-- What a member does when the player leaves it to itself: guard a warned
-- big move (a Tank), mend or heal a hurt party, else its strongest ready
-- ability, else Attack on the boss
function BossFight:autoAction(i)
    local m = self.party[i]
    if not self:alive(i) then return nil end
    if m.kind == "tower" then
        -- its special when ready; Sanctuary waits for a warned big move (mine)
        local sp = self:special(i)
        -- the boss out of sight: a special that needs no target, an add it
        -- can reach, else its shield
        if not self:seen(0) and not (sp and sp.kind == "resonance") then
            if sp and sp.kind == "sanctuary" and (m.cooldowns[1] or 0) <= 0 then return { kind = "special" } end
            local a = self:firstAdd()
            if a then return { kind = "attack", target = a } end
            return m.guard and { kind = "attack", target = 0 } or { kind = "guard" }
        end
        if sp and (m.cooldowns[1] or 0) <= 0 and (sp.kind ~= "sanctuary" or self.boss.telegraph) then
            return { kind = "special" }
        end
        return { kind = "attack", target = 0 }
    end
    local hero = Heroes.get(m.heroId)
    if self.boss.telegraph and hero.class == "tank" and not m.guard then return { kind = "guard" } end
    local hurt = false
    for j, x in ipairs(self.party) do
        if self:alive(j) and x.hp < x.maxHp * 0.6 then hurt = true end
    end
    -- out of sight: nothing it does reaches the boss
    local blind = not self:seen(0)
    local best, bestV = nil, blind and 0 or self:attackOn(0, i)
    for slot = 1, 3 do
        local ab = hero.abilities[slot]
        if ab and (m.cooldowns[slot] or 0) <= 0 then
            local v = 0
            for _, e in ipairs(ab.effects) do
                local d = blind and 0 or self:damageMult(i) * self:kindMult(e.dmg, i)
                if e.kind == "nova" or e.kind == "smite" or e.kind == "strike" then v = v + e.damage * d
                elseif e.kind == "burn" then v = v + e.dps * 10 * d * turnsOf(e.time)
                elseif (e.kind == "mend" or e.kind == "heal") and hurt then v = v + 1e6
                elseif (e.kind == "hex" and not blind) or e.kind == "rally" then v = v + self:attackOn(0, i) * 1.2
                elseif e.kind == "thralls" then
                    v = v + self.hit * BossFight.THRALL_BLOCK
                        * math.max(0, math.min(e.bossCount or e.count or 1, BossFight.MAX_THRALLS - (self.thralls or 0)))
                elseif e.kind == "ward" and not (m.buffs or {}).ward then v = v + self:wardWorth(e.cut)
                elseif e.kind == "stun" and e.adds then v = v + self:addStunWorth()
                elseif e.kind == "snare" then v = v + e.damage * d * math.min(e.count or 1, 1 + self:aliveAdds())
                elseif e.kind == "mark" and not blind then v = v + self:attackOn(0, i) * 1.2
                end
            end
            if v > bestV then best, bestV = slot, v end
        end
    end
    if best then return { kind = "ability", slot = best, target = 0 } end
    if blind and not m.guard and not self:firstAdd() then return { kind = "guard" } end
    return { kind = "attack", target = 0 }
end

------------------------------------------------------------------------
-- Between turns

function BossFight:checkPhase(ev)
    local def = self:bossDef()
    local b = self.boss
    while def.phases[b.phase + 1] and b.hp > 0 and b.hp < def.phases[b.phase + 1].below * b.maxHp do
        b.phase = b.phase + 1
        local p = def.phases[b.phase]
        -- it swallows in its old look, then changes
        if p.devour then self:devour(ev) end
        event(ev, def.name .. " " .. (p.enter or "changes"), "phase", { phase = b.phase, cue = p.cue })
        if (p.muster or p.alone) and self:aliveAdds() > 0 then
            for _, a in ipairs(self.adds) do a.hp = 0 end
            event(ev, "The servants of " .. def.name .. " fade", "effect")
        end
        if p.muster then self:raise(ev, p.muster) end
        b.first = p.first
    end
end

function BossFight:checkEnd(ev)
    if self.result then return true end
    if self.boss.hp <= 0 then
        self.result = "win"
        for _, a in ipairs(self.adds) do a.hp = 0 end
        event(ev, self:bossDef().name .. " falls", "win", { cue = "boss_fall" })
        return true
    end
    local standing = false
    for j, m in ipairs(self.party) do
        if m.kind == "hero" and self:alive(j) then standing = true end
    end
    if not standing then
        self.result = "loss"
        event(ev, #self.party > 1 and "The party falls" or (self.party[1].name .. " falls"), "loss")
        return true
    end
    return false
end

local function tickEffects(self, ev)
    local b = self.boss
    for j, m in ipairs(self.party) do
        if m.burn and self:alive(j) then
            self:hurtChampion(m.burn.dmg, ev, "Burning", false, "magic", j)
            if m.burn then
                m.burn.turns = m.burn.turns - 1
                if m.burn.turns <= 0 then m.burn = nil end
            end
        end
    end
    if b.burn then
        self:hurt(0, b.burn.dmg, ev, "Burn")
        b.burn.turns = b.burn.turns - 1
        if b.burn.turns <= 0 then b.burn = nil end
    end
    -- Void Rot: its own burn, so a champion's burn does not replace it (mine)
    if b.rot and b.hp > 0 then
        self:hurt(0, b.rot.dmg, ev, "Void Rot")
        b.rot.turns = b.rot.turns - 1
        if b.rot.turns <= 0 then b.rot = nil end
    end
    for i, a in ipairs(self.adds) do
        if a.burn and a.hp > 0 then
            self:hurt(i, a.burn.dmg, ev, "Burn")
            a.burn.turns = a.burn.turns - 1
            if a.burn.turns <= 0 then a.burn = nil end
        end
    end
end

local function countDown(list)
    for k, buff in pairs(list) do
        buff.turns = buff.turns - 1
        if buff.turns <= 0 then list[k] = nil end
    end
end

-- Round end: effects run down, the towers outside the party fill the gauge
local function endRound(self)
    local b = self.boss
    for _, k in ipairs({ "hex", "slow", "brittle" }) do
        if b[k] then
            b[k].turns = b[k].turns - 1
            if b[k].turns <= 0 then b[k] = nil end
        end
    end
    countDown(self.buffs)
    for _, k in ipairs({ "rage", "warded" }) do
        if b[k] then
            b[k].turns = b[k].turns - 1
            if b[k].turns <= 0 then b[k] = nil end
        end
    end
    if self.exposed then
        self.exposed.turns = self.exposed.turns - 1
        if self.exposed.turns <= 0 then self.exposed = nil end
    end
    if self:phaseDef().heat then b.heat = (b.heat or 0) + 1 end
    -- a boss that vanished this round is hidden for the whole next one
    b.hidden, b.vanish = b.vanish, nil
    if self.chill then
        self.chill.turns = self.chill.turns - 1
        if self.chill.turns <= 0 then self.chill = nil end
    end
    for _, m in ipairs(self.party) do
        countDown(m.buffs)
        for s = 1, 3 do
            if (m.cooldowns[s] or 0) > 0 then m.cooldowns[s] = m.cooldowns[s] - 1 end
        end
    end
    if #self.towers > 0 then self.gauge = math.min(1, self.gauge + BossFight.LIMIT_PER_ROUND) end
    -- fallen adds leave the field
    local keep = {}
    for _, a in ipairs(self.adds) do if a.hp > 0 then keep[#keep + 1] = a end end
    self.adds = keep
    self.round = self.round + 1
end

------------------------------------------------------------------------
-- Boss turn

local function living(self)
    local out = {}
    for j in ipairs(self.party) do if self:alive(j) then out[#out + 1] = j end end
    return out
end

-- Who a single-target boss hit lands on: a living member at random; a Tank
-- on Guard covers the others
function BossFight:bossTarget(ev, name)
    local list = living(self)
    if #list == 0 then return nil end
    local j = list[math.min(#list, math.floor(nextRoll(self) * #list) + 1)]
    for t, m in ipairs(self.party) do
        if t ~= j and self:alive(t) and m.guard and m.kind == "hero" and Heroes.get(m.heroId).class == "tank" then
            event(ev, m.name .. " covers " .. self.party[j].name .. " from " .. name, "guard", { cover = true, member = t })
            return t
        end
    end
    return j
end

-- A boss hit on one member (a Tank on Guard covers) or, target "all", on
-- every living member; returns the members hit
local function strike(self, ev, amount, name, kind, target)
    local hit = {}
    if target == "all" then
        for _, j in ipairs(living(self)) do
            self:hurtChampion(amount, ev, name, true, kind, j)
            hit[#hit + 1] = j
        end
        return hit
    end
    -- a thrall blocks half of the hit, then falls (owner, 2026-12-17)
    if (self.thralls or 0) > 0 then
        self.thralls = self.thralls - 1
        amount = amount * (1 - BossFight.THRALL_BLOCK)
        event(ev, "A thrall blocks half of " .. name .. " and falls", "guard", { thrall = true, thralls = self.thralls })
    end
    local j = self:bossTarget(ev, name)
    if j then
        self:hurtChampion(amount, ev, name, true, kind, j)
        hit[1] = j
    end
    return hit
end

-- A raise move's adds join, up to its cap; returns how many did
function BossFight:raise(ev, id)
    local def = self:bossDef()
    local move = def.moves[id]
    local add = def.adds[move.add]
    local n = math.max(0, math.min(move.count, (move.cap or 99) - self:aliveAdds()))
    for _ = 1, n do
        self.adds[#self.adds + 1] = { id = move.add, name = add.name, hp = add.health, maxHp = add.health }
    end
    if n > 0 then
        local verb = move.verb or "rise"
        if n == 1 and not verb:find("^%a+s%f[%A]") then verb = verb:gsub("^%a+", "%0s") end
        event(ev, move.name .. ": " .. n .. " " .. add.name .. (n == 1 and "" or "s") .. " " .. verb, "raise",
            { count = n, actor = "boss", bossMove = "raise" })
    end
    return n
end

-- Hollow Touch: the next ability or special of the members hit takes one
-- turn more to come back
function BossFight:drain(list, ev)
    for _, j in ipairs(list) do
        local m = self.party[j]
        if self:alive(j) and not m.drained and (m.kind == "hero" or self:special(j)) then
            m.drained = true
            event(ev, m.name .. " is drained: the next " .. (m.kind == "hero" and "ability" or "special")
                .. " takes a turn longer to come back", "effect", { member = j })
        end
    end
end

-- Echo (owner, 2026-12-24): the lead's last ability turned on the party, by
-- the boss's `echo` numbers; twice as hard when the lead has used no other
-- ability since the last Echo. With nothing to copy, or no blow in what it
-- copies, a Hollow Touch lands.
function BossFight:echo(ev, hit, move)
    local def, b = self:bossDef(), self.boss
    local k, slot, touch = def.echo, self.lastAbility, def.moves[move.hit]
    local function plain(mult)
        self:drain(strike(self, ev, hit * mult, touch.name, touch.dmg), ev)
    end
    if not slot then return plain(1) end
    local ab = self:heroDef().abilities[slot]
    local again = b.echoed == slot
    local mult = again and k.again or 1
    b.echoed = slot
    event(ev, def.name .. " echoes " .. ab.name .. (again and ", twice as hard" or ""), "echo")
    local name, blow = "Hollow " .. ab.name, false
    for _, e in ipairs(ab.effects) do
        local kind = e.kind
        if kind == "nova" or kind == "strike" or kind == "snare" then
            blow = true
            strike(self, ev, hit * k.all * mult, name, move.dmg, "all")
        elseif kind == "smite" then
            blow = true
            strike(self, ev, hit * k.one * mult, name, move.dmg)
        elseif kind == "burn" then
            for _, j in ipairs(living(self)) do
                local m = self.party[j]
                m.burn = { dmg = math.floor(self.hit * k.burn * mult + 0.5), turns = 2 }
                event(ev, m.name .. " is burning", "burning", { member = j })
            end
        elseif kind == "hex" or kind == "mark" then
            self.exposed = { mult = k.exposed, turns = 2 }
            event(ev, "The party takes " .. math.floor((k.exposed - 1) * 100 + 0.5) .. "% more through the next round", "effect")
        elseif kind == "rally" or kind == "empower" then
            if not b.rage then hit = hit * k.rage end
            b.rage = { mult = k.rage, turns = 2 }
            event(ev, def.name .. "'s hits deal " .. math.floor((k.rage - 1) * 100 + 0.5) .. "% more through the next round", "effect")
        elseif kind == "mend" or kind == "heal" then
            local before = b.hp
            b.hp = math.min(b.maxHp, b.hp + math.floor(k.mend * mult * b.maxHp + 0.5))
            event(ev, name .. ": +" .. (b.hp - before) .. " to " .. def.name, "heal", { amount = b.hp - before, boss = true })
        elseif kind == "ward" then
            b.warded = { cut = k.ward, turns = 2 }
            event(ev, def.name .. " takes " .. math.floor(k.ward * 100 + 0.5) .. "% less through the next round", "effect", { cue = "ward_up" })
        elseif kind == "thralls" then
            -- the thralls that stand answer him instead
            local add, n = def.adds[k.thrall], math.max(1, self.thralls or 0)
            self.thralls = 0
            for _ = 1, n do self.adds[#self.adds + 1] = { id = k.thrall, name = add.name, hp = add.health, maxHp = add.health } end
            event(ev, name .. ": " .. n .. " " .. add.name .. (n == 1 and " rises" or "s rise") .. " for " .. def.name, "raise",
                { count = n, thralls = 0 })
        end
        if kind == "slow" or kind == "snare" then
            self.chill = { amount = k.slow, turns = 2 }
            event(ev, "The party is " .. math.floor(k.slow * 100 + 0.5) .. "% slower next round", "effect", { chill = true })
        elseif kind == "stun" or e.stun then
            self:drain(living(self), ev)
        end
    end
    if not blow then plain(mult) end
end

function BossFight:bossTurn(ev, id)
    local def = self:bossDef()
    local b = self.boss
    local e0 = #ev + 1
    -- a broken Shield Wall comes back after its turns are up
    if (b.wallDown or 0) > 0 then
        b.wallDown = b.wallDown - 1
        if b.wallDown <= 0 and self:wallUp() then
            event(ev, def.name .. " raises the Shield Wall again", "phase", { wall = true, cue = "ward_up" })
        end
    end
    local moveKind
    local function done()
        for _, m in ipairs(self.party) do m.guard = false end
        -- bossMove: the move's kind on every event of the turn, for the
        -- screen's boss poses
        for k = e0, #ev do
            ev[k].actor = ev[k].actor or "boss"
            ev[k].bossMove = ev[k].bossMove or moveKind
        end
    end
    if b.skip then
        b.skip = false
        b.immune = BossFight.STUN_IMMUNE
        -- the adds act on the boss's turn: they lose this one with it
        for _, a in ipairs(self.adds) do a.skip = nil end
        event(ev, def.name .. " loses its turn", "stun")
        return done()
    end
    if b.immune > 0 then b.immune = b.immune - 1 end
    local p = self:phaseDef()
    local hit = self.hit * self:phaseHit() * (b.rage and b.rage.mult or 1)
    -- a Shadow Volley weakened this hit
    if b.weakened then
        hit = hit * b.weakened
        b.weakened = nil
    end
    -- the move picked at the round's start (a phase change since keeps it)
    if not def.moves[id or ""] then id = self:chooseMove() end
    local move = def.moves[id]
    if b.first == id then b.first = nil end
    moveKind = move.kind
    local kind = move.dmg or "physical"
    if move.kind == "hit" then
        local list = strike(self, ev, hit * (move.mult or 1), move.name, kind, move.target)
        if move.drain then self:drain(list, ev) end
    elseif move.kind == "echo" then
        self:echo(ev, hit, move)
    elseif move.kind == "double" then
        strike(self, ev, hit, move.name, kind, move.target)
        strike(self, ev, hit, move.name, kind, move.target)
    elseif move.kind == "warn" then
        if not move.noHit then strike(self, ev, hit, move.name, kind, move.target) end
        b.telegraph = move.big
        if move.hide then b.vanish = true end
        -- its chest opens while it holds a ward
        if move.open and b.held then b.chest = math.floor(def.swallow.chest * b.maxHp + 0.5) end
        if move.chill then
            self.chill = { amount = move.chill.amount, turns = move.chill.turns }
            event(ev, "The party is chilled: " .. math.floor(move.chill.amount * 100 + 0.5) .. "% slower next round",
                "effect", { chill = true })
        end
        local big = def.moves[move.big]
        event(ev, def.name .. " " .. (move.warnText or "gathers itself") .. ": " .. big.name .. " next turn"
            .. (big.target == "all" and ", on the whole party" or "") .. ". Guard!", "warn", { move = move.big })
    elseif move.kind == "big" then
        b.telegraph, b.chest = nil, nil
        if b.cracked then hit, b.cracked = hit * def.swallow.cracked, nil end
        local list = strike(self, ev, hit * (move.mult or def.bigMult), move.name, kind, move.target)
        if move.empties then
            if (self.thralls or 0) > 0 then
                self.thralls = 0
                event(ev, "The party's thralls fade", "effect", { thralls = 0 })
            end
            if self.gauge > 0 then
                self.gauge = self.gauge * (1 - move.empties)
                event(ev, "The Limit gauge fades to " .. math.floor(self.gauge * 100 + 0.5) .. "%", "effect")
            end
        end
        if move.burn then
            for _, j in ipairs(list) do
                local m = self.party[j]
                if self:alive(j) then
                    m.burn = { dmg = math.floor(self.hit * move.burn.share + 0.5), turns = move.burn.turns }
                    -- not "struck": no damage yet, so no number to show
                    event(ev, m.name .. " is burning", "burning", { member = j })
                end
            end
        end
    elseif move.kind == "raise" then
        local n = self:raise(ev, id)
        -- a raise that also attacks, or one with no room left, strikes instead
        if move.alsoHit or n <= 0 then
            local other = def.moves[move.hit or "slam"]
            local list = strike(self, ev, hit, other and other.name or move.name, other and other.dmg or "physical")
            if other and other.drain then self:drain(list, ev) end
        end
    end
    -- cue: the sound of the move (data/bosses.lua), on the turn's first event
    -- without one of its own (a raised Shield Wall has one). lands: the cue is
    -- of a blow, so the plain blow sound stays out
    for k = e0, #ev do
        if move.cue and not ev[k].cue then
            ev[k].cue, ev[k].lands = move.cue, (move.kind ~= "warn" or move.blowCue) or nil
            break
        end
    end
    -- the adds strike too, each at a member; healers mend the boss
    local a0 = #ev + 1
    for _, a in ipairs(self.adds) do
        local ad = def.adds[a.id] or {}
        local lost = a.skip and a.hp > 0
        a.skip = nil
        if lost then
            event(ev, "The " .. a.name .. " loses its turn", "stun")
        elseif a.hp > 0 and (self.addHits[a.id] or 0) > 0 then
            local list = living(self)
            if #list > 0 then
                local j = list[math.min(#list, math.floor(nextRoll(self) * #list) + 1)]
                self:hurtChampion(self.addHits[a.id], ev, a.name, false, ad.dmg or "physical", j)
            end
        end
        if not lost and a.hp > 0 and ad.heal and b.hp > 0 and b.hp < b.maxHp then
            local before = b.hp
            b.hp = math.min(b.maxHp, b.hp + math.floor(ad.heal * b.maxHp + 0.5))
            event(ev, "The " .. a.name .. " mends " .. def.name .. ": +" .. (b.hp - before), "heal",
                { amount = b.hp - before, boss = true })
        end
    end
    for k = a0, #ev do ev[k].add = true end
    if p.reassemble and self:aliveAdds() > 0 and b.hp > 0 then
        local before = b.hp
        b.hp = math.min(b.maxHp, b.hp + math.floor(p.reassemble * b.maxHp + 0.5))
        event(ev, def.name .. " reassembles: +" .. (b.hp - before), "heal",
            { amount = b.hp - before, boss = true, mend = true })
    end
    done()
end

------------------------------------------------------------------------
-- A round: every living member's action and the boss's move in Speed
-- order (Guard and items first), then burns

local PRIORITY = { guard = true, item = true }

function BossFight:act(actions)
    local ev = {}
    if self.result then return ev end
    -- one action: the lead's
    if actions and actions.kind then actions = { [1] = actions } end
    actions = actions or {}
    for i in ipairs(self.party) do
        local a = actions[i]
        if a and self:alive(i) then
            local ok, why = self:allowed(a, i)
            if not ok then
                event(ev, why or "cannot do that", "refused", { member = i })
                return ev, false
            end
        end
    end
    self.history[#self.history + 1] = actions[1]
    -- the boss picks in secret before anyone moves
    local move = self:chooseMove()
    local queue = {}
    for i in ipairs(self.party) do
        if self:alive(i) then
            local a = actions[i] or self:autoAction(i)
            queue[#queue + 1] = { who = i, action = a, first = PRIORITY[a.kind] and 1 or 0, speed = self:speed(i), slot = i }
        end
    end
    queue[#queue + 1] = { who = "boss", first = 0, speed = self:bossSpeed(), slot = 99 }
    table.sort(queue, function(x, y)
        if x.first ~= y.first then return x.first > y.first end
        if x.speed ~= y.speed then return x.speed > y.speed end
        return x.slot < y.slot
    end)
    -- the order this round played, for the screen and the tests
    self.order = {}
    for _, q in ipairs(queue) do self.order[#self.order + 1] = q.who end
    if queue[1].who == "boss" then
        event(ev, self:bossDef().name .. " is fastest and moves first", "order", { first = "boss" })
    end
    for _, q in ipairs(queue) do
        if q.who == "boss" then
            self:bossTurn(ev, move)
        elseif self:alive(q.who) then
            -- an action no longer possible (a potion used up) falls back
            local a = q.action
            if not self:allowed(a, q.who) then a = self:autoAction(q.who) end
            self:championTurn(a, ev, q.who)
        end
        self:checkPhase(ev)
        if self:checkEnd(ev) then return ev, true end
    end
    tickEffects(self, ev)
    self:checkPhase(ev)
    self:checkEnd(ev)
    endRound(self)
    return ev, true
end

return BossFight
