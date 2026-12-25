-- Crowns: the campaign currency, kept in the profile. Battle gold stays in
-- the battle; crowns are what a battle pays out and what the Quartermaster
-- (states/shop.lua) takes.
--
--   Treasury.balance()               crowns in the active profile
--   Treasury.buy(ware)               ok, message
--   Treasury.owns(id) / stock(id)    relic owned / supplies held
--   Treasury.useSupply(id)           takes one supply; true when there was one
--   Treasury.bonuses()               relic bonuses for battle setup
--   Treasury.grant(amount)           pays crowns (deeds); false without a profile
--   Treasury.towerRank(id)           highest rank unlocked for a tower (1-3)
--   Treasury.unlockRank(id)          unlocks the next rank; ok, message
--   Treasury.payBattle(record, result)  pays the battle reward; returns
--                                    { total, lines = { {amount, text} } }
--
-- Profile fields: crowns, crownsEarned, relics = {id = true},
-- supplies = {id = count}, towerUpgrades = {towerId = rank}.

local Save = require 'systems.save'
local Wares = require 'data.wares'
local Tiers = require 'data.tower_tiers'

local Treasury = {}

-- Battle pay (crowns)
Treasury.VICTORY = 60
Treasury.PER_STAR = 20
Treasury.FIRST_CLEAR = 100
Treasury.PER_WAVE_HELD = 8   -- defeat: per wave fully held

local function profile()
    local p = Save.getCurrentProfile()
    if not p then return nil end
    if p.crowns == nil then
        -- Profiles from before the treasury: pay what past victories would
        -- have earned under the same rules, once.
        local back = 0
        for _, r in pairs(p.levelResults or {}) do
            if (r.wins or 0) > 0 then
                back = back + Treasury.VICTORY + Treasury.PER_STAR * (r.stars or 0) + Treasury.FIRST_CLEAR
            end
        end
        p.crowns = back
        p.crownsEarned = back
        p.crownsBackPay = back
    end
    p.relics = p.relics or {}
    p.supplies = p.supplies or {}
    -- Older builds wrote nothing (or a table per tower) here: keep numbers
    p.towerUpgrades = type(p.towerUpgrades) == "table" and p.towerUpgrades or {}
    for k, v in pairs(p.towerUpgrades) do
        if type(v) ~= "number" then p.towerUpgrades[k] = nil end
    end
    return p
end

local function save(p)
    p.timestamp = os.time()
    Save.saveProfile(p, Save.activeSlot())
end

function Treasury.balance()
    local p = profile()
    return p and p.crowns or 0
end

function Treasury.hasProfile()
    return profile() ~= nil
end

function Treasury.owns(id)
    local p = profile()
    return p ~= nil and p.relics[id] == true
end

function Treasury.stock(id)
    local p = profile()
    return p and (p.supplies[id] or 0) or 0
end

function Treasury.buy(ware)
    local p = profile()
    if not p then return false, "No campaign loaded" end
    if ware.kind == "relic" and p.relics[ware.id] then return false, ware.name .. " is already yours" end
    if p.crowns < ware.cost then
        return false, "Need " .. (ware.cost - p.crowns) .. " more crowns"
    end
    p.crowns = p.crowns - ware.cost
    if ware.kind == "relic" then
        p.relics[ware.id] = true
    else
        p.supplies[ware.id] = (p.supplies[ware.id] or 0) + 1
    end
    save(p)
    return true
end

function Treasury.useSupply(id)
    local p = profile()
    if not p or (p.supplies[id] or 0) <= 0 then return false end
    p.supplies[id] = p.supplies[id] - 1
    save(p)
    return true
end

function Treasury.grant(amount)
    local p = profile()
    if not p or (amount or 0) <= 0 then return false end
    p.crowns = p.crowns + amount
    p.crownsEarned = (p.crownsEarned or 0) + amount
    save(p)
    return true
end

function Treasury.towerRank(id)
    local p = profile()
    local rank = p and p.towerUpgrades[id] or 1
    return math.max(1, math.min(Tiers.MAX_RANK, math.floor(rank)))
end

-- Unlocks the next rank of a tower for its crown price.
function Treasury.unlockRank(id)
    local p = profile()
    if not p then return false, "Start a campaign to unlock ranks" end
    local rank = Treasury.towerRank(id)
    local tier = Tiers.next(id, rank)
    if not tier then return false, "Highest rank already unlocked" end
    if p.crowns < tier.crowns then
        return false, "Need " .. (tier.crowns - p.crowns) .. " more crowns"
    end
    p.crowns = p.crowns - tier.crowns
    p.towerUpgrades[id] = rank + 1
    save(p)
    return true, tier
end

function Treasury.bonuses()
    local b = { towerDamage = 0, towerRange = 0, towerRate = 0, heroDamage = 0, heroCooldown = 0, heroSpeed = 0 }
    local p = profile()
    if not p then return b end
    for id in pairs(p.relics) do
        local w = Wares.get(id)
        for k, v in pairs(w and w.bonus or {}) do b[k] = (b[k] or 0) + v end
    end
    return b
end

-- What a battle pays, without paying it (results preview and tests).
function Treasury.reward(record, result)
    local lines = {}
    if record.victory then
        lines[#lines + 1] = { Treasury.VICTORY, "Victory" }
        local stars = result and result.stars or 1
        if stars > 0 then
            lines[#lines + 1] = { Treasury.PER_STAR * stars, stars .. (stars == 1 and " star" or " stars") }
        end
        if result and result.bonus then
            lines[#lines + 1] = { Treasury.PER_STAR + require('data.objectives').CROWNS, "bonus star" }
        end
        if result and result.firstClear then
            lines[#lines + 1] = { Treasury.FIRST_CLEAR, "First clear" }
        end
    else
        local held = math.max(0, (record.wave or 1) - 1)
        if held > 0 then
            lines[#lines + 1] = { Treasury.PER_WAVE_HELD * held, held .. (held == 1 and " wave held" or " waves held") }
        end
    end
    local total = 0
    for _, l in ipairs(lines) do total = total + l[1] end
    -- Prestige IV: battles pay more
    local okP, Prestige = pcall(require, 'systems.prestige')
    local extra = okP and Prestige.bonuses().crownPay or 0
    if extra > 0 and total > 0 then
        local bonus = math.floor(total * extra + 0.5)
        lines[#lines + 1] = { bonus, "Royal Favor" }
        total = total + bonus
    end
    return { total = total, lines = lines }
end

function Treasury.payBattle(record, result)
    local pay = Treasury.reward(record, result)
    local p = profile()
    if not p then
        pay.unsaved = true
        return pay
    end
    p.crowns = p.crowns + pay.total
    p.crownsEarned = (p.crownsEarned or 0) + pay.total
    save(p)
    pay.balance = p.crowns
    return pay
end

return Treasury
