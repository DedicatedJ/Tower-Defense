-- Upgrade tiers for the towers battles build (systems/tower.lua HUMAN, ELF,
-- DWARF sets). Rank I is the tower as built; ranks II and III are listed
-- here with their full stats at that rank (before relic bonuses).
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
        { rank = 2, name = "Black Powder", damage = 40, range = 130, attackSpeed = 2.3, crowns = 200, gold = 140,
          aoeRadius = 70 },
        { rank = 3, name = "Earthshaker", damage = 60, range = 140, attackSpeed = 2.1, crowns = 400, gold = 230,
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
