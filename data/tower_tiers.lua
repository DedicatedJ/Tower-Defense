-- Upgrade tiers for the towers battles build (systems/tower.lua HUMAN, ELF,
-- DWARF sets). Rank I is the tower as built; ranks II and III are listed
-- here with their full stats at that rank (before relic bonuses).
--
-- A rank is unlocked once in the Workshop (states/tower_upgrade.lua) for
-- `crowns`, then raised on each built tower in battle for `gold`.
-- Unlocked ranks live in profile.towerUpgrades = { [towerId] = rank }.
--
-- Optional per tier: slowAmount, slowDuration (frost), aoeRadius (bombard).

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
}

-- Tiers of a tower id (empty list for unknown towers)
function Tiers.get(id)
    return Tiers.list[id] or {}
end

-- The tier that takes a tower from `rank` to rank + 1, or nil at the top
function Tiers.next(id, rank)
    return Tiers.get(id)[(rank or 1)]
end

-- Short line for the tier's special change, or nil
function Tiers.special(tier)
    if tier.slowAmount then
        return "Slows " .. math.floor(tier.slowAmount * 100 + 0.5) .. "% for " .. tier.slowDuration .. "s"
    end
    if tier.aoeRadius then
        return "Splash " .. tier.aoeRadius
    end
end

-- Stats a tower reaches at `rank`: copies `base` and applies every tier up
-- to that rank. Fields not in a tier stay as they were.
local STAT_FIELDS = { "damage", "range", "attackSpeed", "slowAmount", "slowDuration", "aoeRadius" }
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

return Tiers
