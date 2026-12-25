-- Campaign profiles: one JSON file per slot (save/profile_<slot>.json).
-- Module functions only. The active slot's profile is cached; reading
-- another slot (Save.readProfile) never changes the active one.
--   Save.readProfile(slot)        pure read, nil when empty or unreadable
--   Save.setActiveProfile(slot)   make a slot active and load it
--   Save.getCurrentProfile()      the active profile (cached)
--   Save.saveProfile(profile, slot)
local Save = {}

local Error = require 'utils.error'
local json = require 'utils.json'

local SAVE_SLOTS = {
    {id = 1, name = "Slot 1"},
    {id = 2, name = "Slot 2"},
    {id = 3, name = "Slot 3"},
    {id = 4, name = "Slot 4"},
    {id = 5, name = "Slot 5"}
}

local currentSlot = 1
local active = nil -- cached profile of currentSlot (nil until read)

local function profilePath(slot)
    return string.format("save/profile_%d.json", slot)
end

-- Slot definitions ({ id, name }), in order
function Save.slots()
    return SAVE_SLOTS
end

function Save.setCurrentSlot(slot)
    if type(slot) ~= "number" then
        print("Error: Invalid slot type, expected number but got " .. type(slot))
        return false
    end
    if slot < 1 or slot > #SAVE_SLOTS then
        print("Error: Slot " .. slot .. " is out of range (1-" .. #SAVE_SLOTS .. ")")
        return false
    end
    if slot ~= currentSlot then active = nil end -- next getCurrentProfile reads the new slot
    currentSlot = slot
    local ok, Prefs = pcall(require, 'systems.prefs')
    if ok then Prefs.set("lastSlot", slot); Prefs.save() end
    return true
end

-- Writes a profile to its slot (the active slot when none is given).
-- One toast when it fails; returns true on success.
function Save.saveProfile(profile, slot)
    slot = slot or currentSlot
    if type(profile) ~= "table" then return false end
    love.filesystem.createDirectory("save")
    local okEncode, data = pcall(json.encode, profile)
    local written, err = false, data
    if okEncode then written, err = love.filesystem.write(profilePath(slot), data) end
    if not written then
        Error.handle(Error.TYPES.SAVE, "PROFILE_SAVE_FAILED", tostring(err))
        return false
    end
    return true
end

-- Reads a slot's profile from disk. Pure: the active profile is untouched.
-- Nil (without a toast) when the slot is empty; a toast when the file is
-- there but cannot be read, unless `quiet` (slot lists show it themselves).
function Save.readProfile(slot, quiet)
    slot = slot or currentSlot
    local filePath = profilePath(slot)
    if not love.filesystem.getInfo(filePath) then return nil end
    local content = love.filesystem.read(filePath)
    local ok, profile = pcall(json.decode, content or "")
    if not content or not ok or type(profile) ~= "table" then
        if not quiet then Error.handle(Error.TYPES.LOAD, "PROFILE_LOAD_FAILED", slot) end
        return nil
    end
    return profile
end

-- Makes the slot active and loads its profile into the cache.
-- Returns the profile (nil when the slot is empty).
function Save.setActiveProfile(slot)
    if not Save.setCurrentSlot(slot) then return nil end
    active = Save.readProfile(slot)
    return active
end

-- Every stored profile, each tagged with its slot (profile selection)
function Save.getAllProfiles()
    local profiles = {}
    for i = 1, #SAVE_SLOTS do
        local profile = Save.readProfile(i)
        if profile then
            profile.slot = i
            table.insert(profiles, profile)
        end
    end
    return profiles
end

-- The active slot's profile (nil when that slot is empty)
function Save.getCurrentProfile()
    if not active then active = Save.readProfile(currentSlot) end
    return active
end

-- The active profile, or a fresh one for the active slot
local function activeOrNew()
    return Save.getCurrentProfile() or {
        playerName = "Player" .. currentSlot,
        currentLevel = 1,
        completedLevels = {},
        levelResults = {},
        towerUpgrades = {},
        timestamp = os.time()
    }
end

function Save.updateFactionSelection(factionId)
    active = activeOrNew()
    active.selectedFaction = factionId
    return Save.saveProfile(active, currentSlot)
end

function Save.updateHeroSelection(heroId)
    active = activeOrNew()
    active.selectedHero = heroId
    return Save.saveProfile(active, currentSlot)
end

------------------------------------------------------------------------
-- Campaign progress (per level best results, stars, unlocks)
------------------------------------------------------------------------

-- Active slot number (module API).
function Save.activeSlot()
    return currentSlot
end

-- Star rules shown on the results scroll.
Save.STAR_RULES = {
    { id = "victory", text = "Victory" },
    { id = "lives", text = "15+ lives left" },
    { id = "nosell", text = "No tower sold" },
}

-- The key a level's result and story card are kept under: its id, and on the
-- shared world maps (7 to 15) the faction with it, so clearing one with one
-- faction does not clear it for the others (docs/DESIGN.md section 1).
function Save.resultKey(levelId)
    levelId = tostring(levelId)
    if not require('data.levels').isWorld(levelId) then return levelId end
    local profile = Save.getCurrentProfile()
    return levelId .. "@" .. tostring(profile and profile.selectedFaction or "none")
end

-- The bonus star of a map with a role objective (data/objectives.lua) is kept
-- apart from the three rules' stars: once earned it stays (best.bonus).
function Save.hasBonus(levelId)
    return require('data.objectives').get(levelId) ~= nil
end

-- Stars a level can give, and those a stored result holds
function Save.starsMax(levelId)
    return #Save.STAR_RULES + (Save.hasBonus(levelId) and 1 or 0)
end

function Save.starsOf(result)
    return result and (tonumber(result.stars) or 0) + (result.bonus and 1 or 0) or 0
end

-- result = { victory, lives, maxLives, time, kills, bounty, soldTower, wave, totalWaves, bonus }
-- Returns { stars, earned = {victory=bool, lives=bool, nosell=bool}, bonus,
--           firstClear, newBest, best = stored best }
function Save.recordLevelResult(levelId, result)
    local profile = Save.getCurrentProfile()
    if not profile or not levelId then return nil end
    levelId = Save.resultKey(levelId)
    local earned = {
        victory = result.victory == true,
        lives = result.victory == true and (result.lives or 0) >= 15,
        nosell = result.victory == true and not result.soldTower,
    }
    local stars = (earned.victory and 1 or 0) + (earned.lives and 1 or 0) + (earned.nosell and 1 or 0)

    profile.levelResults = profile.levelResults or {}
    local prev = profile.levelResults[levelId]
    local best = prev and {
        stars = prev.stars or 0, lives = prev.lives, time = prev.time, kills = prev.kills,
        wins = prev.wins or 0, attempts = prev.attempts or 0, bonus = prev.bonus,
    } or { stars = 0, wins = 0, attempts = 0 }
    best.attempts = best.attempts + 1

    local firstClear = result.victory and best.wins == 0
    local newBest = false
    local bonus = result.victory == true and result.bonus == true
    if result.victory then
        if bonus and not best.bonus then
            best.bonus = true
            newBest = best.wins > 0
        end
        best.wins = best.wins + 1
        if stars > best.stars or (stars == best.stars and (result.lives or 0) > (best.lives or -1)) then
            newBest = newBest or (prev ~= nil and prev.wins and prev.wins > 0)
            best.stars, best.lives = stars, result.lives
        end
        if not best.time or (result.time and result.time < best.time) then best.time = result.time end
        if not best.kills or (result.kills or 0) > best.kills then best.kills = result.kills end

        profile.completedLevels = profile.completedLevels or {}
        local seen = false
        for _, id in ipairs(profile.completedLevels) do if tostring(id) == levelId then seen = true end end
        if not seen then table.insert(profile.completedLevels, levelId) end
        profile.currentLevel = math.max(profile.currentLevel or 1, #profile.completedLevels + 1)
    end
    profile.levelResults[levelId] = best
    profile.lastPlayedLevel = levelId
    profile.timestamp = os.time()
    Save.saveProfile(profile, currentSlot)
    return { stars = stars, earned = earned, bonus = bonus, firstClear = firstClear, newBest = newBest, best = best }
end

function Save.getLevelResult(levelId)
    local profile = Save.getCurrentProfile()
    if not profile or not profile.levelResults or not levelId then return nil end
    return profile.levelResults[Save.resultKey(levelId)]
end

function Save.isLevelCompleted(levelId)
    local r = Save.getLevelResult(levelId)
    return r ~= nil and (r.wins or 0) > 0
end

-- Story cards (data/story.lua) show once per map: the first attempt only.
-- Kept through a prestige (systems/prestige.lua resets results, not this).
function Save.storySeen(levelId)
    local profile = Save.getCurrentProfile()
    return profile ~= nil and profile.storySeen ~= nil and profile.storySeen[Save.resultKey(levelId)] == true
end

function Save.markStorySeen(levelId)
    local profile = Save.getCurrentProfile()
    if not profile or not levelId then return end
    profile.storySeen = profile.storySeen or {}
    profile.storySeen[Save.resultKey(levelId)] = true
    Save.saveProfile(profile, currentSlot)
end

function Save.totalStars()
    local profile = Save.getCurrentProfile()
    local n = 0
    for _, r in pairs(profile and profile.levelResults or {}) do n = n + Save.starsOf(r) end
    return n
end

function Save.setPlayerName(name, slot)
    local profile = Save.getCurrentProfile()
    if not profile then return false end
    profile.playerName = name
    profile.timestamp = os.time()
    return Save.saveProfile(profile, slot or currentSlot)
end

-- Delete a campaign slot. If it is the active slot, the cached profile is dropped.
function Save.deleteProfile(slot)
    local path = profilePath(slot)
    if love.filesystem.getInfo(path) then love.filesystem.remove(path) end
    require('systems.battle_save').clear(slot)
    if slot == currentSlot then active = nil end
    return true
end

-- Starts a new campaign in a slot: replaces whatever was there (profile and
-- saved battle), writes the fresh profile and makes the slot active.
function Save.startProfile(slot, profile)
    Save.deleteProfile(slot)
    if not Save.saveProfile(profile, slot) then return false end
    return Save.setActiveProfile(slot) ~= nil
end

return Save 