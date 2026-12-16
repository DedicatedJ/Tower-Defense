-- Prestige: once every battlefield of the faction's territory is won, the
-- campaign can be restarted one prestige level higher. Each level grants a
-- lasting boon and makes foes tougher.
--
--   Prestige.level()            prestige level of the active profile (0-5)
--   Prestige.fields(faction)    the battlefields prestige asks for (maps 1 to 3)
--   Prestige.progress()         won, total, missing = { level, ... }
--   Prestige.canAscend()        ok, reason
--   Prestige.ascend()           ok, info = { level, boon, grant } or reason
--   Prestige.bonuses(level)     boons for battle setup (cumulative)
--   Prestige.healthMult(level)  foe health factor
--   Prestige.getBonus(i)        boon i: { level, name, description }
--
-- Restarts: battlefield results and stars (profile.levelResults,
-- completedLevels, currentLevel). Kept: crowns, relics, supplies, tower
-- ranks and deeds. Profile field: prestigeLevel.

local Save = require 'systems.save'
local Levels = require 'data.levels'

local Prestige = {}

Prestige.HEALTH_STEP = 0.15   -- foes +15% health per prestige level
Prestige.GRANT = 250          -- crowns paid on ascending, times the new level

-- Boons, earned in order and kept for good
local BOONS = {
    { level = 1, name = "War Chest", description = "+10% starting gold", startGold = 0.10 },
    { level = 2, name = "Guild Rates", description = "Towers cost 5% less", towerCost = 0.05 },
    { level = 3, name = "Quickened Will", description = "Champion abilities recharge 10% faster", heroCooldown = 0.10 },
    { level = 4, name = "Royal Favor", description = "Battles pay 15% more crowns", crownPay = 0.15 },
    { level = 5, name = "Bastion", description = "The keep holds 3 more lives", lives = 3 },
}

Prestige.MAX_LEVEL = #BOONS

function Prestige.getBonus(level)
    return BOONS[level]
end

local function profile()
    local ok, p = pcall(Save.getCurrentProfile)
    return ok and type(p) == "table" and p or nil
end

function Prestige.level(p)
    p = p or profile()
    return math.max(0, math.min(Prestige.MAX_LEVEL, tonumber(p and p.prestigeLevel) or 0))
end

-- Prestige asks for the faction's maps 1 to 3 (owner, 2026-12-16), so new
-- maps do not change it until the rule for maps 4 to 15 is decided.
Prestige.FIELDS = 3

function Prestige.fields(faction)
    local out = {}
    for i, level in ipairs(Levels.list(faction) or {}) do
        if i > Prestige.FIELDS then break end
        out[i] = level
    end
    return out
end

-- Battlefields of the profile's territory won since the last prestige
function Prestige.progress(p)
    p = p or profile()
    local list = p and Prestige.fields(p.selectedFaction) or nil
    local won, missing = 0, {}
    for _, level in ipairs(list or {}) do
        local r = p.levelResults and p.levelResults[level.id]
        if r and (r.wins or 0) > 0 then won = won + 1 else missing[#missing + 1] = level end
    end
    return won, #(list or {}), missing
end

function Prestige.canAscend(p)
    p = p or profile()
    if not p then return false, "Start a campaign first" end
    if Prestige.level(p) >= Prestige.MAX_LEVEL then return false, "Highest prestige reached" end
    local won, total, missing = Prestige.progress(p)
    if total == 0 then return false, "No battlefields for this faction" end
    if won < total then
        local names = {}
        for _, l in ipairs(missing) do names[#names + 1] = l.name end
        local list = #names == 1 and names[1]
            or (table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names])
        return false, "Win " .. list .. " first"
    end
    return true
end

-- Restart the campaign one level higher. Pays Prestige.GRANT x new level.
function Prestige.ascend()
    -- Let the treasury settle an older profile's crowns first
    pcall(function() require('systems.treasury').balance() end)
    local p = profile()
    local ok, why = Prestige.canAscend(p)
    if not ok then return false, why end
    local level = Prestige.level(p) + 1
    local grant = Prestige.GRANT * level
    p.prestigeLevel = level
    p.levelResults = {}
    p.completedLevels = {}
    p.currentLevel = 1
    p.lastPlayedLevel = nil
    p.crowns = (tonumber(p.crowns) or 0) + grant
    p.crownsEarned = (tonumber(p.crownsEarned) or 0) + grant
    p.prestigedAt = p.prestigedAt or {}
    p.prestigedAt[level] = os.time()
    p.timestamp = os.time()
    Save.saveProfile(p, Save.activeSlot())
    return true, { level = level, boon = BOONS[level], grant = grant }
end

-- Every boon up to `level`, summed: { startGold, towerCost, heroCooldown,
-- crownPay, lives }
function Prestige.bonuses(level)
    level = level or Prestige.level()
    local b = { startGold = 0, towerCost = 0, heroCooldown = 0, crownPay = 0, lives = 0 }
    for i = 1, math.min(level, Prestige.MAX_LEVEL) do
        for k in pairs(b) do b[k] = b[k] + (BOONS[i][k] or 0) end
    end
    return b
end

function Prestige.healthMult(level)
    level = level or Prestige.level()
    return 1 + Prestige.HEALTH_STEP * level
end

return Prestige
