-- Background music: one track at a time, crossfaded, chosen by the screen.
--
--   Music.play("menu")       -- no-op when "menu" is already playing
--   Music.play(nil)          -- fade to silence
--
-- Screens pick a track with a `music` field (GameState.music = "game");
-- main.lua plays it on every Gamestate.switch, so menu screens share one
-- unbroken menu track. Pushed overlays (pause, settings) keep the music.
-- Volume follows Prefs "music" every frame, so the settings sliders act
-- at once. Tracks live in sounds/Music/<name>.ogg.

local Prefs = require 'systems.prefs'

local Music = {}

local TRACKS = {
    menu = { file = "sounds/Music/menu.ogg", loop = true, gain = 0.7 },
    game = { file = "sounds/Music/game.ogg", loop = true, gain = 0.8 },
    victory = { file = "sounds/Music/victory.ogg", loop = false, gain = 0.8 },
    defeat = { file = "sounds/Music/defeat.ogg", loop = false, gain = 0.7 },
}
Music.TRACKS = TRACKS

local FADE_IN, FADE_OUT = 1.2, 0.8

local sources = {}   -- name -> Source (streamed, loaded on first use)
local current        -- { name, src, level }
local fading = {}    -- entries fading out

local function load(name)
    if sources[name] ~= nil then return sources[name] or nil end
    local t = TRACKS[name]
    local src = false
    if t and love.audio and love.filesystem.getInfo(t.file) then
        local ok, s = pcall(love.audio.newSource, t.file, "stream")
        if ok then src = s else print("Music: cannot load " .. t.file .. ": " .. tostring(s)) end
    end
    sources[name] = src
    return src or nil
end

function Music.play(name)
    if current and current.name == name then return end
    if current then table.insert(fading, current) end
    current = nil
    if not name then return end
    -- Coming back to a track that is still fading out: fade it back in
    for i = #fading, 1, -1 do
        if fading[i].name == name then
            current = table.remove(fading, i)
            return
        end
    end
    local src = load(name)
    if not src then return end
    src:stop()
    src:setLooping(TRACKS[name].loop)
    src:setVolume(0)
    local ok = pcall(src.play, src)
    if ok then current = { name = name, src = src, level = 0 } end
end

-- Name of the track playing (or fading in), or nil
function Music.current()
    return current and current.name or nil
end

-- True while the current track is audible (a one-shot ends by itself)
function Music.isPlaying()
    return current ~= nil and current.src:isPlaying()
end

function Music.update(dt)
    dt = math.min(dt or 0, 0.1)
    local vol = Prefs.volume("music")
    if current then
        current.level = math.min(1, current.level + dt / FADE_IN)
        current.src:setVolume(vol * TRACKS[current.name].gain * current.level)
    end
    for i = #fading, 1, -1 do
        local f = fading[i]
        f.level = f.level - dt / FADE_OUT
        if f.level <= 0 then
            f.src:stop()
            table.remove(fading, i)
        else
            f.src:setVolume(vol * TRACKS[f.name].gain * f.level)
        end
    end
end

-- Stop everything at once (quit, tests)
function Music.stopAll()
    if current then current.src:stop() end
    for _, f in ipairs(fading) do f.src:stop() end
    current, fading = nil, {}
end

return Music
