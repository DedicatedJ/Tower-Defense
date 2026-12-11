-- The Quartermaster's wares, bought with crowns (systems/treasury.lua).
--
-- kind = "relic"  bought once, works in every battle from then on
-- kind = "supply" stacks; each one is used up in a battle
--
-- bonus: what a relic adds (read by Treasury.bonuses)
--   towerDamage, towerRange, towerRate   fractions (0.1 = +10%)
--   heroDamage, heroCooldown, heroSpeed  fractions (heroCooldown shortens)
-- use: what a supply does (states/game.lua useSupply)
--   gold   battle gold at the start of a battle (used automatically)
--   lives  lives restored (used with its key or the Satchel button)
--   freeze seconds every foe on the field stands still (key or button)

local Wares = {
    -- Towers
    {
        id = "power_core", name = "Power Core", category = "Towers", kind = "relic", cost = 350,
        description = "All towers deal 10% more damage.",
        effect = "damage_boost", bonus = { towerDamage = 0.10 },
    },
    {
        id = "tower_crystal", name = "Focus Crystal", category = "Towers", kind = "relic", cost = 260,
        description = "All towers reach 8% farther.",
        effect = "range_boost", bonus = { towerRange = 0.08 },
    },
    {
        id = "agility_shard", name = "Agility Shard", category = "Towers", kind = "relic", cost = 320,
        description = "All towers fire 10% faster.",
        effect = "speed_boost", bonus = { towerRate = 0.10 },
    },

    -- Supplies
    {
        id = "gold_potion", name = "Gold Potion", category = "Consumables", kind = "supply", cost = 70,
        description = "100 extra gold when a battle begins. Used automatically.",
        effect = "bonus_resources", use = { gold = 100 },
    },
    {
        id = "repair_kit", name = "Repair Kit", category = "Consumables", kind = "supply", cost = 90,
        description = "Restores 5 lives in battle, up to the level's start.",
        effect = "restore_lives", use = { lives = 5 }, action = "supply1",
    },
    {
        id = "freeze_potion", name = "Freeze Potion", category = "Consumables", kind = "supply", cost = 110,
        description = "Every foe on the field stands still for 3 seconds.",
        effect = "freeze_enemies", use = { freeze = 3 }, action = "supply2",
    },

    -- Hero gear (every champion)
    {
        id = "heroic_sword", name = "Heroic Sword", category = "Heroes", kind = "relic", cost = 220,
        description = "Your champion's strikes and abilities deal 15% more damage.",
        effect = "damage_boost", bonus = { heroDamage = 0.15 },
    },
    {
        id = "sage_amulet", name = "Sage's Amulet", category = "Heroes", kind = "relic", cost = 280,
        description = "Your champion's abilities recharge 15% faster.",
        effect = "cooldown_boost", bonus = { heroCooldown = 0.15 },
    },
    {
        id = "swiftness_boots", name = "Swiftness Boots", category = "Heroes", kind = "relic", cost = 160,
        description = "Your champion walks 25% faster.",
        effect = "speed_boost", bonus = { heroSpeed = 0.25 },
    },
}

local byId = {}
for _, w in ipairs(Wares) do byId[w.id] = w end

local M = { list = Wares }

function M.get(id) return byId[id] end

-- Supplies used in battle, in Satchel order
function M.satchel()
    local out = {}
    for _, w in ipairs(Wares) do
        if w.kind == "supply" and w.action then out[#out + 1] = w end
    end
    return out
end

return M
