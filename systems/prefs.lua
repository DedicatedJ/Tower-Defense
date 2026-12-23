-- Player preferences: one table, saved to settings.json in the LÖVE save
-- directory. Replaces the old settings code that lived in save.lua.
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
    audio = { "masterVolume", "musicVolume", "effectsVolume", "interfaceVolume", "vintageSound", "muteInBackground" },
    controls = { "keybinds" },
    accessibility = { "textSize", "colorVision", "reduceMotion", "showBuildGrid", "holdToSell", "focusOutline" },
    gameplay = { "autoCallWaves", "showTutorial" },
}

Prefs.defaults = {
    -- display
    windowMode = "windowed",      -- windowed | borderless | fullscreen
    resolution = { 1280, 720 },   -- windowed size
    uiScale = 1.5,                -- largest zoom for menus and HUD (they also fit the window)
    frameCap = 144,               -- 60 | 120 | 144 | 0 (off)
    vsync = true,
    pauseOnFocusLoss = true,
    -- audio (0..1)
    masterVolume = 0.8,
    musicVolume = 0.6,
    effectsVolume = 0.75,
    interfaceVolume = 0.5,
    vintageSound = false,         -- true: the music and effects from before 2026-12-23
    muteInBackground = true,
    -- controls (filled by systems/input.lua defaults when empty)
    keybinds = {},
    -- accessibility
    textSize = "standard",        -- standard | large | largest (Theme.font grows small text)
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
end

function Prefs.snapshot()
    fillDefaults()
    return copy(values)
end

function Prefs.restore(snap)
    values = copy(snap)
    fillDefaults()
end

function Prefs.resetGroup(name)
    for _, key in ipairs(Prefs.groups[name] or {}) do
        values[key] = copy(Prefs.defaults[key])
    end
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
    -- Browser: the page frames the game at 16:9, so the saved window size,
    -- mode and VSync do not apply (owner, 2026-12-16)
    if require('systems.web').isBrowser() then
        local w, h, flags = love.window.getMode()
        if math.abs(w / h - 16 / 9) > 0.02 or flags.fullscreen then
            local ok, err = pcall(love.window.setMode, 1280, 720, { resizable = true, msaa = flags.msaa })
            if not ok then print("Prefs.applyWindow failed: " .. tostring(err)) end
        end
        return
    end
    local mode = Prefs.get("windowMode")
    local res = Prefs.get("resolution") or { 1280, 720 }
    local w, h, flags = love.window.getMode()
    local want = {
        fullscreen = mode ~= "windowed",
        fullscreentype = "desktop",
        borderless = mode == "borderless",
        vsync = Prefs.get("vsync") and 1 or 0,
        resizable = true,
        minwidth = 960, minheight = 540,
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

-- Volumes are read when a cue plays (systems/sfx.lua) and every frame for
-- music (systems/music.lua), so there is nothing to push here.
function Prefs.applyAudio()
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
