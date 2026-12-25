-- Upgrade tiers for the towers battles build (systems/tower.lua HUMAN, ELF,
-- DWARF sets). Rank I is the tower as built; ranks II and III are listed
-- here with their full stats at that rank (before relic bonuses). Rank III is
-- one of two paths (Tiers.PATHS); its tier here is what a battle saved before
-- the fork keeps.
--
-- A rank is unlocked once in the Workshop (states/tower_upgrade.lua) for
-- `crowns`, then raised on each built tower in battle for `gold`.
-- Unlocked ranks live in profile.towerUpgrades = { [towerId] = rank }.
--
-- Optional per tier: slowAmount, slowDuration (frost, void walker),
-- aoeRadius (bombard), aura (holy guardian), smiteMult (light bringer),
-- soulBounty (soul harvester), dotDamage (void walker), healthyMult
-- (balance keeper), chain and chainFalloff (harmony weaver).

local Tiers = {}

Tiers.MAX_RANK = 3

Tiers.list = {
    archer_tower = {
        { rank = 2, name = "Barbed Volleys", damage = 24, range = 165, attackSpeed = 0.9, crowns = 150, gold = 90 },
        { rank = 3, name = "Marksmen", damage = 36, range = 185, attackSpeed = 0.8, crowns = 300, gold = 160 },
    },
    cannon_tower = {
        { rank = 2, name = "Heavy Shot", damage = 65, range = 130, attackSpeed = 1.85, crowns = 180, gold = 120 },
        { rank = 3, name = "Siege Bore", damage = 100, range = 145, attackSpeed = 1.7, crowns = 360, gold = 200 },
    },
    magic_tower = {
        { rank = 2, name = "Runed Focus", damage = 32, range = 195, attackSpeed = 1.1, crowns = 160, gold = 100 },
        { rank = 3, name = "Archmage Spire", damage = 48, range = 215, attackSpeed = 1.0, crowns = 320, gold = 180 },
    },
    frost_tower = {
        { rank = 2, name = "Hoarfrost", damage = 16, range = 160, attackSpeed = 0.95, crowns = 170, gold = 110,
          slowAmount = 0.55, slowDuration = 3.5 },
        { rank = 3, name = "Winter's Heart", damage = 24, range = 175, attackSpeed = 0.9, crowns = 340, gold = 190,
          slowAmount = 0.6, slowDuration = 4.0 },
    },
    crossbow_tower = {
        { rank = 2, name = "Repeaters", damage = 12, range = 140, attackSpeed = 0.45, crowns = 160, gold = 100 },
        { rank = 3, name = "Thunder Bolts", damage = 18, range = 155, attackSpeed = 0.4, crowns = 320, gold = 180 },
    },
    bombard_tower = {
        { rank = 2, name = "Black Powder", damage = 55, range = 130, attackSpeed = 2.3, crowns = 200, gold = 140,
          aoeRadius = 70 },
        { rank = 3, name = "Earthshaker", damage = 85, range = 140, attackSpeed = 2.1, crowns = 400, gold = 230,
          aoeRadius = 80 },
    },

    -- Faction towers
    holy_guardian = {
        { rank = 2, name = "Sanctified Ward", damage = 20, range = 140, attackSpeed = 1.0, crowns = 170, gold = 110,
          aura = 0.20 },
        { rank = 3, name = "Cathedral Light", damage = 28, range = 150, attackSpeed = 0.9, crowns = 340, gold = 190,
          aura = 0.25 },
    },
    light_bringer = {
        { rank = 2, name = "Dawn Lens", damage = 26, range = 225, attackSpeed = 1.0, crowns = 170, gold = 110,
          smiteMult = 3 },
        { rank = 3, name = "Sunspear", damage = 38, range = 240, attackSpeed = 0.9, crowns = 340, gold = 200,
          smiteMult = 3.5 },
    },
    soul_harvester = {
        { rank = 2, name = "Grave Lantern", damage = 18, range = 150, attackSpeed = 0.85, crowns = 160, gold = 100,
          soulBounty = 3 },
        { rank = 3, name = "Reaper's Toll", damage = 26, range = 165, attackSpeed = 0.8, crowns = 320, gold = 180,
          soulBounty = 4 },
    },
    void_walker = {
        { rank = 2, name = "Hollow Step", damage = 20, range = 170, attackSpeed = 1.1, crowns = 190, gold = 130,
          dotDamage = 9 },
        { rank = 3, name = "Abyss Gate", damage = 30, range = 185, attackSpeed = 1.0, crowns = 380, gold = 220,
          dotDamage = 13, slowAmount = 0.35 },
    },
    balance_keeper = {
        { rank = 2, name = "True Scales", damage = 26, range = 160, attackSpeed = 0.95, crowns = 180, gold = 120,
          healthyMult = 2.25 },
        { rank = 3, name = "Even Hand", damage = 38, range = 175, attackSpeed = 0.9, crowns = 360, gold = 200,
          healthyMult = 2.5 },
    },
    harmony_weaver = {
        { rank = 2, name = "Resonant Loom", damage = 20, range = 170, attackSpeed = 1.05, crowns = 200, gold = 130,
          chain = 3 },
        { rank = 3, name = "Choir of Arcs", damage = 28, range = 180, attackSpeed = 1.0, crowns = 400, gold = 230,
          chain = 4, chainFalloff = 0.8 },
    },
}

-- The rank III fork (docs/DESIGN.md section 8; drafts approved by the owner,
-- 2026-12-25, three damages changed after measuring): raising a tower to rank III in battle picks one of two paths,
-- final until it is sold. A path sets damage, range and attackSpeed (all
-- three, so relic bonuses apply once) and its own fields, read by
-- systems/tower.lua and states/game.lua:
--   aim                    its first target (the player can change it)
--   volley                 arrows a shot, each at a different foe
--   cone                   degrees: hits every foe in reach inside it at once
--   rend, rendTime         share of Armor the foes it hits lose, seconds
--   auraSlow               foes inside auraRange walk this much slower
--   ward                   towers inside auraRange (and it) cannot be sapped or silenced
--   pierce                 its shot (Light Bringer: the smite) hits every foe on its line, px long
--   detectRange            sees hidden foes this far
--   rangeAura              towers inside auraRange reach this much further
--   pen                    share of Armor or Ward it ignores
--   frail, frailTime       foes it hits take this much more damage, seconds
--   freezeChance, freezeTime, freezeRest   seconds, and seconds before the foe can freeze again
--   field                  ground it leaves on the road: { kind, radius, time, slow or dps }
--   execute                kills foes it leaves under this share of health
--   interest, interestMax  share of the gold on hand paid each wave, one tower pays
--   plague, plagueRange    a blighted foe's death passes the blight on to this many
--   throwChance, throwBack, throwRest      sends a foe back, px, once in this many seconds
--   stun, stunRest         seconds, and seconds before the foe can be stunned again
--   shieldMult             damage against shieldbearers
--   volleyMult             its share of the Volley in a boss fight
--   limp, limpAt, limpTime foes it hits under this share of health walk slower
Tiers.PATHS = {
    archer_tower = {
        { id = "a", name = "Marksmen", text = "90 damage every 1.4 s at long range. Shoots the strongest foe first.",
          damage = 90, range = 230, attackSpeed = 1.4, aim = "strong" },
        { id = "b", name = "Ranger Volley", text = "3 arrows of 18 damage every 0.8 s, each at a different foe.",
          damage = 18, range = 165, attackSpeed = 0.8, volley = 3 },
    },
    cannon_tower = {
        { id = "a", name = "Siege Mortar", text = "90 damage every 2.6 s at long range, half to foes around the hit.",
          damage = 90, range = 230, attackSpeed = 2.6, aoeRadius = 80, aoeDamageMultiplier = 0.5 },
        { id = "b", name = "Grapeshot", text = "70 damage every 1.5 s to every foe before it, close by. Cuts their Armor by a fifth for 4 s.",
          damage = 70, range = 100, attackSpeed = 1.5, cone = 60, rend = 0.2, rendTime = 4 },
    },
    holy_guardian = {
        { id = "a", name = "Sanctuary", text = "Blesses nearby towers +25%. Foes near it walk 20% slower.",
          damage = 28, range = 150, attackSpeed = 0.9, aura = 0.25, auraSlow = 0.2 },
        { id = "b", name = "Bastion", text = "Blesses nearby towers +25%. They cannot be sapped or silenced.",
          damage = 28, range = 150, attackSpeed = 0.9, aura = 0.25, ward = true },
    },
    light_bringer = {
        { id = "a", name = "Sunspear", text = "Every 4th shot smites for x3.5 and pierces every foe on its line.",
          damage = 38, range = 240, attackSpeed = 0.9, smiteMult = 3.5, pierce = 240 },
        { id = "b", name = "Beacon", text = "Sees hidden foes twice as far. Nearby towers reach 15% further. Smites for x2.5.",
          damage = 38, range = 240, attackSpeed = 0.9, smiteMult = 2.5, detectRange = 480, rangeAura = 0.15, auraRange = 120 },
    },
    magic_tower = {
        { id = "a", name = "Arcane Lance", text = "150 damage every 2.6 s to one foe. Ignores Ward.",
          damage = 150, range = 215, attackSpeed = 2.6, pen = 1 },
        { id = "b", name = "Hex Orb", text = "40 damage every 1 s. Foes it hits take 25% more damage for 3 s.",
          damage = 40, range = 215, attackSpeed = 1.0, frail = 0.25, frailTime = 3 },
    },
    frost_tower = {
        { id = "a", name = "Glacier", text = "Slows 60%. 15% of its shots freeze the foe for 1.5 s.",
          damage = 24, range = 175, attackSpeed = 0.9, freezeChance = 0.15, freezeTime = 1.5, freezeRest = 3 },
        { id = "b", name = "Blizzard", text = "Slows 60%, and leaves ice on the road for 4 s that slows all who cross it by 45%.",
          damage = 24, range = 175, attackSpeed = 0.9, field = { kind = "ice", radius = 30, time = 4, slow = 0.45 } },
    },
    soul_harvester = {
        { id = "a", name = "Reaper", text = "Kills any foe it leaves under 12% health. Foes slain in reach pay +4 gold.",
          damage = 26, range = 165, attackSpeed = 0.8, soulBounty = 4, execute = 0.12 },
        { id = "b", name = "Soul Bank", text = "Foes slain in reach pay +8 gold. Each wave pays 5% of your gold, 60 at most.",
          damage = 26, range = 165, attackSpeed = 0.8, soulBounty = 8, interest = 0.05, interestMax = 60 },
    },
    void_walker = {
        { id = "a", name = "Plague", text = "When a blighted foe dies, its blight jumps to 2 foes near it.",
          damage = 30, range = 185, attackSpeed = 1.0, plague = 2, plagueRange = 70 },
        { id = "b", name = "Rift", text = "10% of its shots send the foe back along the road. Not flyers.",
          damage = 30, range = 185, attackSpeed = 1.0, throwChance = 0.1, throwBack = 96, throwRest = 6 },
    },
    crossbow_tower = {
        { id = "a", name = "Repeater", text = "12 damage every 0.2 s to one foe.",
          damage = 12, range = 155, attackSpeed = 0.2 },
        { id = "b", name = "Ballista", text = "45 damage every 0.9 s to every foe on the bolt's line.",
          damage = 45, range = 155, attackSpeed = 0.9, pierce = 155 },
    },
    bombard_tower = {
        { id = "a", name = "Firestorm", text = "60 damage every 2.1 s with splash. The ground burns for 3 s, 15 damage a second.",
          damage = 60, range = 140, attackSpeed = 2.1, field = { kind = "fire", radius = 40, time = 3, dps = 15 } },
        { id = "b", name = "Concussion", text = "75 damage every 2.3 s with splash. Stuns all it hits for 0.6 s.",
          damage = 75, range = 140, attackSpeed = 2.3, stun = 0.6, stunRest = 2 },
    },
    balance_keeper = {
        { id = "a", name = "Equalizer", text = "x3 damage to shieldbearers, x2 to foes above 70% health. Half again as strong in a boss fight's Volley.",
          damage = 38, range = 175, attackSpeed = 0.9, healthyMult = 2, shieldMult = 3, volleyMult = 1.5 },
        { id = "b", name = "Tipping Point", text = "x2.5 damage to foes above 70% health. Foes under half health walk 30% slower.",
          damage = 38, range = 175, attackSpeed = 0.9, healthyMult = 2.5, limp = 0.3, limpAt = 0.5, limpTime = 2 },
    },
    harmony_weaver = {
        { id = "a", name = "Resonance", text = "Shots chain to 6 more foes and lose less with each.",
          damage = 28, range = 180, attackSpeed = 1.0, chain = 6, chainFalloff = 0.85 },
        { id = "b", name = "Discord", text = "Shots chain to 3 more foes. All they hit take 20% more damage for 3 s.",
          damage = 28, range = 180, attackSpeed = 1.0, chain = 3, chainFalloff = 0.8, frail = 0.2, frailTime = 3 },
    },
}

-- The two paths of a tower's rank III, or nil
function Tiers.paths(id)
    return Tiers.PATHS[id]
end

function Tiers.path(id, which)
    for _, p in ipairs(Tiers.PATHS[id] or {}) do if p.id == which then return p end end
end

-- A tier's name to show: rank III goes by its two paths
function Tiers.title(id, tier)
    local p = tier.rank == 3 and Tiers.PATHS[id]
    return p and p[1].name .. " or " .. p[2].name or tier.name
end

-- Put a rank III tower on a path. target.path is what a save keeps.
local PATH_WORDS = { id = true, name = true, text = true }
function Tiers.applyPath(target, id, which)
    local p = Tiers.path(id, which)
    if not p then return target end
    for k, v in pairs(p) do if not PATH_WORDS[k] then target[k] = v end end
    target.path, target.pathName, target.pathText = p.id, p.name, p.text
    return target
end

-- Tiers of a tower id (empty list for unknown towers)
function Tiers.get(id)
    return Tiers.list[id] or {}
end

-- The tier that takes a tower from `rank` to rank + 1, or nil at the top
function Tiers.next(id, rank)
    return Tiers.get(id)[(rank or 1)]
end

local function num(v)
    if v == math.floor(v) then return tostring(v) end
    return (string.format("%.2f", v):gsub("0+$", ""))
end

-- Short line for the tier's special change, or nil
function Tiers.special(tier)
    if tier.aura then return "Blesses +" .. math.floor(tier.aura * 100 + 0.5) .. "%" end
    if tier.smiteMult then return "Smite x" .. num(tier.smiteMult) end
    if tier.soulBounty then return "Bounty +" .. tier.soulBounty .. " gold" end
    if tier.dotDamage then return "Blight " .. tier.dotDamage .. "/s" end
    if tier.healthyMult then return "x" .. num(tier.healthyMult) .. " vs healthy" end
    if tier.chain then return "Chains to " .. tier.chain end
    if tier.slowAmount then
        return "Slows " .. math.floor(tier.slowAmount * 100 + 0.5) .. "% for " .. tier.slowDuration .. "s"
    end
    if tier.aoeRadius then
        return "Splash " .. tier.aoeRadius
    end
end

-- Stats a tower reaches at `rank`: copies `base` and applies every tier up
-- to that rank. Fields not in a tier stay as they were.
local STAT_FIELDS = { "damage", "range", "attackSpeed", "slowAmount", "slowDuration", "aoeRadius",
    "aura", "smiteMult", "soulBounty", "dotDamage", "healthyMult", "chain", "chainFalloff" }
function Tiers.apply(target, id, fromRank, toRank)
    local tiers = Tiers.get(id)
    for r = (fromRank or 1), (toRank or 1) - 1 do
        local tier = tiers[r]
        if tier then
            for _, k in ipairs(STAT_FIELDS) do
                if tier[k] ~= nil then target[k] = tier[k] end
            end
        end
    end
    return target
end

-- The headline special stat of a tower (flattened fields or its `special`
-- table) for stat panels: { label, value, prefix, suffix, field, scale } or
-- nil. `value` is the number shown (percentages already scaled).
local SPECIALS = {
    { field = "aura", label = "BLESS", prefix = "+", suffix = "%", scale = 100 },
    { field = "smiteMult", label = "SMITE", prefix = "x" },
    { field = "soulBounty", label = "BOUNTY", prefix = "+" },
    { field = "dotDamage", label = "BLIGHT", suffix = "/s" },
    { field = "healthyMult", label = "VS HEALTHY", prefix = "x" },
    { field = "chain", label = "CHAIN" },
    { field = "slowAmount", label = "SLOWS", suffix = "%", scale = 100 },
    { field = "aoeRadius", label = "SPLASH" },
}
function Tiers.specialStat(t)
    local special = type(t.special) == "table" and t.special or {}
    for _, d in ipairs(SPECIALS) do
        local v = t[d.field]
        if v == nil then v = special[d.field] end
        if type(v) == "number" then
            if d.scale then v = math.floor(v * d.scale + 0.5) end
            return { label = d.label, value = v, prefix = d.prefix or "", suffix = d.suffix or "",
                field = d.field, scale = d.scale }
        end
    end
end

-- The same stat's value in a tier, scaled like specialStat, or nil
function Tiers.specialValue(st, tier)
    local v = tier and tier[st.field]
    if type(v) ~= "number" then return nil end
    return st.scale and math.floor(v * st.scale + 0.5) or v
end

-- Display text for a specialStat value
function Tiers.specialText(st, value)
    return st.prefix .. num(value or st.value) .. st.suffix
end

return Tiers
