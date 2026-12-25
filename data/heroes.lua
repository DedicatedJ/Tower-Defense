-- The champions of each faction (portraits in assets/heroes/; champions
-- built before their art are listed in data/faction_art.lua artPending).
-- This is the only hero roster; data/factions.lua lists each faction's
-- heroes from here, and systems/hero.lua runs them in
-- battle.
--
-- Units are battle units: distances in map pixels (one grid cell is 32),
-- times in game seconds (they run faster at 2x and 3x speed).
--
-- class     tank, healer, bard, melee or ranged (systems/stats.lua); main
--           names the main stat for Melee and Ranged DPS (agi or int)
-- auto      the stats Auto places points in, in turn (Stats.autoSpend);
--           unset: main, main, Stamina, Mastery, Crit. Lyra and Rowan gain
--           little from their main stat in a boss fight, so theirs is
--           Haste and Stamina (owner, 2026-12-18; Morgana went back to the
--           plain build, which suits her better)
-- health    hit points at level 1 (Stamina adds more, systems/stats.lua)
-- hold      how many ground foes the hero stops at once when they walk into
--           it; held foes fight the hero instead of walking on
-- attack    the hero's own strike at the nearest foe in range
--           { damage, range, interval [, slow, slowTime] }; physical for
--           STR and AGI champions, magic for INT (Stats.strikeKind)
-- strike    how that strike looks (Fx.strike): slash, thrust, bolt, arrow, toll
-- Ability damage is magic unless an effect says dmg = "physical".
-- abilities three, on Q / W / E. Each has a cooldown and a list of
--           effects applied around the hero when cast:
--   nova     { damage, radius }             hit every foe in the radius
--   smite    { damage, range [, stun] }      the toughest foe in range
--   strike   { damage, radius, count [, gold] }  the nearest `count` foes;
--                                            gold per foe hit
--   slow     { amount, time, radius }       amount 0..1 of speed removed
--   stun     { time, radius [, count] }     foes stop walking
--   burn     { dps, time, radius }          damage over time
--   hex      { mult, time, radius }         foes take `mult` times damage
--   rally    { radius | all, damage, rate, time }  towers hit harder
--                                            (damage x) and fire faster (rate x)
--   empower  { damage, rate, time [, bounty] }  the hero's own strike;
--                                            bounty multiplies kill gold
--   mend     { lives }                      restore lives (up to the level's start)
--   thralls  { count, time, hold, dps }     raised dead beside the hero hold
--                                            foes and strike (boss fight: a
--                                            thrall takes one boss hit)
--   ward     { cut, time }                  the hero takes `cut` less damage
--   reveal   { radius, time }               stealthed foes are seen for `time`
-- nova raise = { time, max }: foes it fells rise as thralls; smite splash,
-- splashRadius: damage to foes around the struck one; stun adds = true:
-- in a boss fight every add also loses its next turn.
--   snare    { count, bind, damage, track, time, radius }  a trap on the
--                                            road at the hero's feet: the first
--                                            `count` ground foes to cross it are
--                                            bound and struck; stealthed ones
--                                            stay seen `track` s; gone after `time`
--   mark     { mult, time, range }          the toughest foe in range takes
--                                            `mult` times damage (one foe)
-- thralls bossCount: thralls raised in a boss fight (default count).
-- sense     stealthed foes this close to the standing hero are seen

local Heroes = {}

Heroes.list = {
    -- Radiant Order
    {
        id = "galahad",
        class = "tank",
        faction = "radiant",
        name = "Sir Galahad",
        role = "Guardian knight",
        description = "A knight of the dawn who fights at the front and steadies every tower around him.",
        health = 480, hold = 3,
        attack = { damage = 24, range = 80, interval = 0.8 },
        color = { 1.0, 0.86, 0.45 },
        strike = "slash",
        abilities = {
            {
                id = "holy_light", name = "Holy Light", cooldown = 18,
                description = "Burst of light: 45 damage to nearby foes and 1 life restored.",
                effects = { { kind = "nova", damage = 45, radius = 110 }, { kind = "mend", lives = 1 } },
            },
            {
                id = "aegis_of_dawn", name = "Aegis of Dawn", cooldown = 26,
                description = "Towers near him fire 40% faster for 8 seconds.",
                effects = { { kind = "rally", radius = 160, rate = 1.4, time = 8 } },
            },
            {
                id = "judgment", name = "Judgment", cooldown = 45,
                description = "Strikes the toughest foe in reach for 320 damage and stuns it.",
                effects = { { kind = "smite", damage = 320, range = 260, stun = 2, dmg = "physical" } },
            },
        },
    },
    {
        id = "celestia",
        class = "healer",
        faction = "radiant",
        name = "Lady Celestia",
        role = "Healer and light mage",
        description = "A priestess of the sun who burns the dead and keeps the keep standing.",
        health = 300, hold = 1,
        attack = { damage = 14, range = 150, interval = 0.7 },
        color = { 1.0, 0.95, 0.7 },
        strike = "bolt",
        abilities = {
            {
                id = "radiant_burst", name = "Radiant Burst", cooldown = 14,
                description = "40 damage to every foe close to her.",
                effects = { { kind = "nova", damage = 40, radius = 120 } },
            },
            {
                id = "purifying_flame", name = "Purifying Flame", cooldown = 22,
                description = "Sets nearby foes ablaze: 20 damage a second for 5 seconds.",
                effects = { { kind = "burn", dps = 20, time = 5, radius = 130 } },
            },
            {
                id = "lights_blessing", name = "Light's Blessing", cooldown = 50,
                description = "Restores 3 lives; nearby towers deal 30% more damage for 10 seconds.",
                effects = { { kind = "mend", lives = 3 }, { kind = "rally", radius = 180, damage = 1.3, time = 10 } },
            },
        },
    },
    {
        -- approved by the owner, 2026-12-17 (docs/DESIGN.md section 2).
        -- Portrait and walk sheet 2026-12-19.
        id = "seraphiel",
        class = "melee", main = "agi",
        faction = "radiant",
        name = "Seraphiel",
        role = "Winged lancer",
        description = "A lancer of the dawn host who falls on the enemy from above.",
        health = 340, hold = 0,
        attack = { damage = 20, range = 70, interval = 0.6 },
        color = { 1.0, 0.9, 0.62 },
        strike = "thrust",
        abilities = {
            {
                id = "lance_charge", name = "Lance Charge", cooldown = 14,
                description = "55 damage to up to 4 foes in front of her.",
                effects = { { kind = "strike", damage = 55, radius = 150, count = 4 } },
            },
            {
                id = "wings_of_dawn", name = "Wings of Dawn", cooldown = 22,
                description = "Her strikes hit 50% harder and 50% faster for 6 seconds.",
                effects = { { kind = "empower", damage = 1.5, rate = 1.5, time = 6 } },
            },
            {
                id = "sunfall", name = "Sunfall", cooldown = 45,
                description = "260 damage to the toughest foe in reach and 60 around it; reveals stealthed foes near her for 6 seconds.",
                effects = { { kind = "smite", damage = 260, range = 260, splash = 60, splashRadius = 100 },
                    { kind = "reveal", radius = 200, time = 6 } },
            },
        },
    },
    {
        -- the fourth champions of Radiant and Twilight (owner, 2026-12-24)
        id = "cassia",
        class = "ranged", main = "agi",
        faction = "radiant",
        name = "Cassia",
        role = "Dawnshot",
        description = "A master archer of the dawn order who makes one arrow do the work of ten.",
        health = 300, hold = 0,
        attack = { damage = 36, range = 200, interval = 1.1 },
        color = { 1.0, 0.88, 0.5 },
        strike = "arrow",
        abilities = {
            {
                id = "sunpiercer", name = "Sunpiercer", cooldown = 16,
                description = "60 damage to the 3 nearest foes in reach.",
                effects = { { kind = "strike", damage = 60, radius = 200, count = 3 } },
            },
            {
                id = "beacon_arrow", name = "Beacon Arrow", cooldown = 24,
                description = "Burns foes near her for 12 a second over 4 seconds; reveals stealthed foes for 8 seconds.",
                effects = { { kind = "reveal", radius = 220, time = 8 }, { kind = "burn", dps = 12, time = 4, radius = 140 } },
            },
            {
                id = "high_noon", name = "High Noon", cooldown = 45,
                description = "The toughest foe in reach takes 30% more damage for 8 seconds, then a 240 damage shot.",
                effects = { { kind = "mark", mult = 1.3, time = 8, range = 300 }, { kind = "smite", damage = 240, range = 300 } },
            },
        },
    },

    -- Shadow Covenant
    {
        id = "malachi",
        class = "ranged", main = "int",
        faction = "shadow",
        name = "Malachi",
        role = "Soul reaper",
        description = "A necromancer who rots the living where they stand and turns their souls to gold.",
        health = 320, hold = 1,
        attack = { damage = 12, range = 140, interval = 0.6 },
        color = { 0.62, 0.95, 0.55 },
        strike = "bolt",
        abilities = {
            {
                id = "necrotic_aura", name = "Necrotic Aura", cooldown = 16,
                description = "Rot spreads around him: 12 damage a second and 25% slower for 6 seconds.",
                effects = { { kind = "burn", dps = 12, time = 6, radius = 120 }, { kind = "slow", amount = 0.25, time = 6, radius = 120 } },
            },
            {
                id = "soul_harvest", name = "Soul Harvest", cooldown = 24,
                description = "Rips 45 damage from up to 6 nearby foes and 3 gold from each.",
                effects = { { kind = "strike", damage = 45, radius = 170, count = 6, gold = 3 } },
            },
            {
                id = "dark_ritual", name = "Dark Ritual", cooldown = 45,
                description = "For 8 seconds his strikes hit twice as hard, twice as fast, and kills pay double.",
                -- damage 3 to 2 (owner, 2026-12-18, Malachi A): his boss fights ran
                -- 3.9 rounds at the arrival level, Shadow's others 6 to 8
                effects = { { kind = "empower", damage = 2, rate = 2, time = 8, bounty = 2 } },
            },
        },
    },
    {
        id = "morgana",
        class = "ranged", main = "int",
        faction = "shadow",
        name = "Morgana",
        role = "Hexer and binder",
        description = "A witch of the covenant whose curses hold the enemy in place for the towers.",
        health = 300, hold = 1,
        attack = { damage = 10, range = 150, interval = 0.8, slow = 0.2, slowTime = 1.2 },
        color = { 0.8, 0.55, 1.0 },
        strike = "bolt",
        abilities = {
            {
                id = "veil_of_despair", name = "Veil of Despair", cooldown = 15,
                description = "Foes near her walk 45% slower for 4 seconds.",
                effects = { { kind = "slow", amount = 0.45, time = 4, radius = 140 } },
            },
            {
                id = "dark_binding", name = "Dark Binding", cooldown = 24,
                -- 30 to 60 (owner, 2026-12-18, Shadow arrival balance)
                description = "Binds up to 5 foes in place for 2.5 seconds and deals 60 damage.",
                effects = { { kind = "stun", time = 2.5, radius = 150, count = 5 }, { kind = "strike", damage = 60, radius = 150, count = 5 } },
            },
            {
                id = "soul_shackles", name = "Soul Shackles", cooldown = 45,
                description = "Chains every foe in reach for 2 seconds; they take 50% more damage for 6.",
                effects = { { kind = "stun", time = 2, radius = 220 }, { kind = "hex", mult = 1.5, time = 6, radius = 220 } },
            },
        },
    },
    {
        -- approved by the owner, 2026-12-17 (docs/DESIGN.md section 11).
        -- Portrait 2026-12-18, walk sheet 2026-12-19.
        id = "vesper",
        class = "bard",
        faction = "shadow",
        name = "Vesper",
        role = "Dirge-singer",
        description = "A singer of last rites whose dirges steady the living and weigh down the foe.",
        health = 290, hold = 0,
        attack = { damage = 10, range = 150, interval = 0.8 },
        color = { 0.62, 0.74, 0.96 },
        strike = "toll",
        abilities = {
            {
                id = "lament", name = "Lament", cooldown = 18,
                description = "Foes near her take 30% more damage and walk 20% slower for 6 seconds.",
                effects = { { kind = "hex", mult = 1.3, time = 6, radius = 150 }, { kind = "slow", amount = 0.2, time = 6, radius = 150 } },
            },
            {
                id = "wake_song", name = "Wake Song", cooldown = 24,
                description = "Towers near her fire 35% faster for 8 seconds.",
                effects = { { kind = "rally", radius = 170, rate = 1.35, time = 8 } },
            },
            {
                id = "last_rites", name = "Last Rites", cooldown = 50,
                description = "Restores 2 lives; every foe in reach takes 25% more damage for 6 seconds.",
                effects = { { kind = "mend", lives = 2 }, { kind = "hex", mult = 1.25, time = 6, radius = 220 } },
            },
        },
    },

    {
        -- approved by the owner, 2026-12-17, E renamed Open Graves
        -- (docs/DESIGN.md section 2). Portrait and walk sheet 2026-12-19.
        id = "ossian",
        class = "tank",
        faction = "shadow",
        name = "Ossian",
        role = "Gravecaller",
        description = "A gravedigger of the covenant who calls the buried back for one more night of work.",
        health = 460, hold = 3,
        attack = { damage = 22, range = 80, interval = 0.9 },
        sense = 120,   -- Grave Sense: stealthed foes this close to him are seen
        color = { 0.7, 0.88, 0.72 },
        strike = "slash",
        abilities = {
            {
                id = "raise_thralls", name = "Raise Thralls", cooldown = 22,
                description = "Two thralls rise beside him for 10 seconds; each holds a foe and strikes for 8 a second.",
                -- boss fight: 1 thrall (owner, 2026-12-17)
                effects = { { kind = "thralls", count = 2, time = 10, hold = 1, dps = 8, bossCount = 1 } },
            },
            {
                id = "bone_wall", name = "Bone Wall", cooldown = 26,
                description = "Binds up to 6 foes near him for 2.5 seconds; he takes 30% less damage for 6 seconds.",
                effects = { { kind = "stun", time = 2.5, radius = 140, count = 6, adds = true },
                    { kind = "ward", cut = 0.3, time = 6 } },
            },
            {
                id = "open_graves", name = "Open Graves", cooldown = 45,
                description = "60 damage to foes near him; each foe it fells rises as a thrall for 8 seconds.",
                effects = { { kind = "nova", damage = 60, radius = 130, raise = { time = 8, max = 4 } } },
            },
        },
    },

    -- Twilight Balance
    {
        id = "zephyr",
        class = "tank",
        faction = "twilight",
        name = "Zephyr",
        role = "Storm duelist",
        description = "A wanderer of dusk who switches between fire and frost faster than foes can follow.",
        health = 400, hold = 2,
        -- 15 every 0.5 s, 30 a second, level with Galahad (owner, 2026-12-17)
        attack = { damage = 15, range = 110, interval = 0.5 },
        color = { 0.55, 0.85, 1.0 },
        strike = "slash",
        abilities = {
            {
                id = "dusk_shift", name = "Dusk Shift", cooldown = 14,
                description = "Strikes twice as fast and 50% harder for 6 seconds.",
                effects = { { kind = "empower", damage = 1.5, rate = 2, time = 6 } },
            },
            {
                id = "elemental_burst", name = "Elemental Burst", cooldown = 20,
                description = "Fire and frost: 50 damage nearby and foes slowed by half for 2 seconds.",
                effects = { { kind = "nova", damage = 50, radius = 120 }, { kind = "slow", amount = 0.5, time = 2, radius = 120 } },
            },
            {
                id = "primal_storm", name = "Primal Storm", cooldown = 45,
                description = "A storm of 120 damage across a wide area that stuns for 1.5 seconds.",
                effects = { { kind = "nova", damage = 120, radius = 200 }, { kind = "stun", time = 1.5, radius = 200 } },
            },
        },
    },
    {
        id = "lyra",
        class = "bard", auto = { "haste", "sta" },
        faction = "twilight",
        name = "Lyra",
        role = "Harmony weaver",
        description = "A singer of the balance whose songs make towers sharper and enemies frail.",
        health = 280, hold = 1,
        attack = { damage = 10, range = 160, interval = 0.8 },
        color = { 1.0, 0.7, 0.95 },
        strike = "bolt",
        abilities = {
            {
                id = "equilibrium_wave", name = "Equilibrium Wave", cooldown = 18,
                description = "Towers near her deal 30% more damage and fire 30% faster for 8 seconds.",
                effects = { { kind = "rally", radius = 180, damage = 1.3, rate = 1.3, time = 8 } },
            },
            {
                id = "discord", name = "Discord", cooldown = 22,
                description = "Foes near her take 40% more damage from everything for 6 seconds.",
                effects = { { kind = "hex", mult = 1.4, time = 6, radius = 150 } },
            },
            {
                id = "perfect_harmony", name = "Perfect Harmony", cooldown = 50,
                description = "Every tower on the field fires 50% faster for 10 seconds; restores 1 life.",
                effects = { { kind = "rally", all = true, rate = 1.5, time = 10 }, { kind = "mend", lives = 1 } },
            },
        },
    },
    {
        -- approved by the owner, 2026-12-17, strike 20 every 0.6 s; Snare 60
        -- and Hunter's Mark 15 s (owner, 2026-12-18, draft A)
        -- (docs/DESIGN.md section 2). Portrait and walk sheet 2026-12-19;
        -- painted as a woman (owner, 2026-12-19).
        id = "rowan",
        class = "ranged", main = "agi", auto = { "haste", "sta" },
        faction = "twilight",
        name = "Rowan",
        role = "Wildwarden",
        description = "A ranger of the borderwood who reads the ground and sets it against the enemy.",
        health = 300, hold = 0,
        attack = { damage = 20, range = 190, interval = 0.6 },
        color = { 0.62, 0.9, 0.5 },
        strike = "arrow",
        abilities = {
            {
                id = "snare", name = "Snare", cooldown = 16,
                description = "Sets a snare on the road: the first 3 foes to cross it are bound 2 seconds and take 60.",
                -- Tracker: stealthed foes caught stay revealed for 4 s
                effects = { { kind = "snare", count = 3, bind = 2, damage = 60, track = 4, time = 20, radius = 24 } },
            },
            {
                id = "hunters_mark", name = "Hunter's Mark", cooldown = 22,
                description = "The toughest foe in reach takes 40% more damage for 15 seconds.",
                effects = { { kind = "mark", mult = 1.4, time = 15, range = 260 } },
            },
            {
                id = "wild_hunt", name = "Wild Hunt", cooldown = 45,
                description = "Her strikes hit 50% harder and twice as fast for 8 seconds.",
                effects = { { kind = "empower", damage = 1.5, rate = 2, time = 8 } },
            },
        },
    },
    {
        id = "torren",
        class = "melee", main = "str",
        faction = "twilight",
        name = "Torren",
        role = "Thornblade",
        description = "A greatsword fighter sworn to the old wood, who lets the enemy come close and regret it.",
        health = 360, hold = 1,
        attack = { damage = 34, range = 110, interval = 1.0 },
        color = { 0.72, 0.6, 0.95 },
        strike = "slash",
        abilities = {
            {
                id = "rending_arc", name = "Rending Arc", cooldown = 14,
                description = "A full swing: 50 damage to every foe close to him, slowed 40% for 3 seconds.",
                effects = { { kind = "nova", damage = 50, radius = 140 }, { kind = "slow", amount = 0.4, time = 3, radius = 140 } },
            },
            {
                id = "thornblood", name = "Thornblood", cooldown = 22,
                description = "His strikes hit 80% harder and 20% faster for 6 seconds.",
                effects = { { kind = "empower", damage = 1.8, rate = 1.2, time = 6 } },
            },
            {
                id = "duskfall", name = "Duskfall", cooldown = 45,
                description = "240 damage to the toughest foe in reach and stuns it for 1 second.",
                effects = { { kind = "smite", damage = 240, range = 180, stun = 1 } },
            },
        },
    },
}

-- Ids saved by earlier versions (one hero per faction) map to the hero that
-- shares their portrait.
Heroes.legacy = {
    paladin = "galahad",
    necromancer = "malachi",
    balance_mage = "lyra",
    dream_walker = "zephyr",
}

Heroes.byId = {}
for _, h in ipairs(Heroes.list) do Heroes.byId[h.id] = h end

-- Both include the champion the player made in this campaign, id "custom",
-- after the faction's own (systems/custom_hero.lua). Heroes.list, byId and
-- data/factions.lua are the painted roster only.
function Heroes.get(id)
    if type(id) ~= "string" then return nil end
    if id == "custom" then return require('systems.custom_hero').get() end
    return Heroes.byId[id] or Heroes.byId[Heroes.legacy[id] or ""]
end

function Heroes.forFaction(factionId)
    local out = {}
    for _, h in ipairs(Heroes.list) do
        if h.faction == factionId then out[#out + 1] = h end
    end
    local mine = require('systems.custom_hero').get()
    if mine and mine.faction == factionId then out[#out + 1] = mine end
    return out
end

return Heroes
