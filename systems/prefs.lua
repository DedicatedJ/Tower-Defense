-- Player preferences: one table, saved to settings.json in the LÖVE save
-- directory. Replaces the broken Save:loadSettings/saveSettings pair.
--
--   Prefs.load()            read from disk (missing keys get defaults)
--   Prefs.get(key)          current value
--   Prefs.set(key, value)   change in memory (call Prefs.save() to persist)
--   Prefs.save()            write to disk
--   Prefs.apply()           push window + audio settings to LÖVE
--   Prefs.snapshot()/restore(t) for Cancel in the settings screen
--   Prefs.resetGroup(name)  restore one settings tab to defaults

local json = require 'utils.json'

local Prefs = {}

local FILE = "settings.json"

-- Groups match the tabs of the settings screen.
Prefs.groups = {
    display = { "windowMode", "resolution", "uiScale", "frameCap", "vsync", "pauseOnFocusLoss" },
    audio = { "masterVolume", "musicVolume", "effectsVolume", "interfaceVolume", "muteInBackground" },
    controls = { "keybinds" },
    accessibility = { "colorVision", "reduceMotion", "showBuildGrid", "holdToSell", "focusOutline" },
    gameplay = { "autoCallWaves", "showTutorial" },
}

Prefs.defaults = {
    -- display
    windowMode = "windowed",      -- windowed | borderless | fullscreen
    resolution = { 1024, 768 },   -- windowed size
    uiScale = 1.5,                -- largest zoom for menus and HUD (they also fit the window)
    frameCap = 144,               -- 60 | 120 | 144 | 0 (off)
    vsync = true,
    pauseOnFocusLoss = true,
    -- audio (0..1)
    masterVolume = 0.8,
    musicVolume = 0.6,
    effectsVolume = 0.75,
    interfaceVolume = 0.5,
    muteInBackground = true,
    -- controls (filled by systems/input.lua defaults when empty)
    keybinds = {},
    -- accessibility
    colorVision = "standard",     -- standard | deutan | protan | tritan
    reduceMotion = false,
    showBuildGrid = false,
    holdToSell = true,
    focusOutline = "keyboard",    -- keyboard (when navigating by keys) | always
    -- gameplay
    autoCallWaves = true,
    showTutorial = true,
    -- bookkeeping
    lastSlot = 1,
    onboarded = false,
}

local values = {}

local function copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = copy(x) end
    return t
end

local function fillDefaults()
    for k, v in pairs(Prefs.defaults) do
        if values[k] == nil then values[k] = copy(v) end
    end
end

function Prefs.load()
    values = {}
    if love.filesystem.getInfo(FILE) then
        local ok, data = pcall(function() return json.decode(love.filesystem.read(FILE)) end)
        if ok and type(data) == "table" then
            for k, v in pairs(data) do
                if Prefs.defaults[k] ~= nil then values[k] = v end
            end
        end
    end
    fillDefaults()
    Prefs.syncLegacy()
    return values
end

function Prefs.save()
    fillDefaults()
    local ok, err = pcall(function()
        love.filesystem.write(FILE, json.encode(values))
    end)
    if not ok then print("Prefs.save failed: " .. tostring(err)) end
    return ok
end

function Prefs.get(key)
    if values[key] == nil and Prefs.defaults[key] ~= nil then values[key] = copy(Prefs.defaults[key]) end
    return values[key]
end

function Prefs.set(key, value)
    values[key] = value
    Prefs.syncLegacy()
end

function Prefs.snapshot()
    fillDefaults()
    return copy(values)
end

function Prefs.restore(snap)
    values = copy(snap)
    fillDefaults()
    Prefs.syncLegacy()
end

function Prefs.resetGroup(name)
    for _, key in ipairs(Prefs.groups[name] or {}) do
        values[key] = copy(Prefs.defaults[key])
    end
    Prefs.syncLegacy()
end

-- Older code reads gameState.settings.{musicVolume,sfxVolume,showTutorial,fullscreen}.
function Prefs.syncLegacy()
    if not gameState then return end
    gameState.settings = gameState.settings or {}
    local s = gameState.settings
    s.musicVolume = (values.musicVolume or 0.6)
    s.sfxVolume = (values.effectsVolume or 0.75)
    s.showTutorial = values.showTutorial ~= false
    s.fullscreen = values.windowMode == "fullscreen"
end

-- Volume a sound should play at: channel = "music" | "effects" | "interface".
function Prefs.volume(channel)
    local master = Prefs.get("masterVolume") or 1
    local key = (channel == "music" and "musicVolume") or (channel == "interface" and "interfaceVolume") or "effectsVolume"
    return master * (Prefs.get(key) or 1)
end

-- Push window mode, size and vsync to LÖVE. Only calls setMode when
-- something actually changed (setMode recreates the window).
function Prefs.applyWindow()
    if not love.window or not love.window.getMode then return end
    local mode = Prefs.get("windowMode")
    local res = Prefs.get("resolution") or { 1024, 768 }
    local w, h, flags = love.window.getMode()
    local want = {
        fullscreen = mode ~= "windowed",
        fullscreentype = "desktop",
        borderless = mode == "borderless",
        vsync = Prefs.get("vsync") and 1 or 0,
        resizable = true,
        minwidth = 800, minheight = 600,
        msaa = flags.msaa,
    }
    local tw, th = w, h
    if mode == "windowed" then tw, th = res[1], res[2] end
    local changed = (flags.fullscreen ~= want.fullscreen) or (flags.borderless ~= want.borderless)
        or ((flags.vsync ~= 0) ~= (want.vsync ~= 0))
        or (mode == "windowed" and (w ~= tw or h ~= th))
    if changed then
        if mode ~= "windowed" then tw, th = 0, 0 end -- 0 = desktop size
        local ok, err = pcall(love.window.setMode, tw, th, want)
        if not ok then print("Prefs.applyWindow failed: " .. tostring(err)) end
    end
end

-- Push volumes to any already-loaded sources in the global `sounds` table.
function Prefs.applyAudio()
    if sounds then
        for _, src in pairs(sounds.music or {}) do pcall(src.setVolume, src, Prefs.volume("music")) end
        for _, src in pairs(sounds.sfx or {}) do pcall(src.setVolume, src, Prefs.volume("effects")) end
    end
end

function Prefs.apply()
    Prefs.applyWindow()
    Prefs.applyAudio()
end

-- Seconds per frame for the frame cap (nil = uncapped).
function Prefs.frameTime()
    local cap = Prefs.get("frameCap")
    if not cap or cap == 0 then return nil end
    return 1 / cap
end

fillDefaults()

return Prefs
