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
--
-- Vintage sounds (Prefs "vintageSound"; owner, 2026-12-23): a track with an
-- `old` field plays that track instead, so the game sounds as it did before
-- the new audio. The switch acts at once, also in the middle of a track.

local Prefs = require 'systems.prefs'

local Music = {}

local TRACKS = {
    menu = { file = "sounds/Music/menu.ogg", loop = true, gain = 0.85, old = "old_menu" },
    game = { file = "sounds/Music/game.ogg", loop = true, gain = 0.6, old = "old_game" },
    boss_home = { file = "sounds/Music/boss_home.ogg", loop = true, gain = 0.7, old = "old_game" },
    victory = { file = "sounds/Music/victory.ogg", loop = false, gain = 0.85, old = "old_victory" },
    defeat = { file = "sounds/Music/defeat.ogg", loop = false, gain = 0.85, old = "old_defeat" },
    world_map = { file = "sounds/Music/world_map.ogg", loop = true, gain = 0.85, old = "old_menu" },
    boss_world = { file = "sounds/Music/boss_world.ogg", loop = true, gain = 0.7, old = "old_game" },
    boss_king = { file = "sounds/Music/boss_king.ogg", loop = true, gain = 0.7, old = "old_game" },
    map_frost = { file = "sounds/Music/map_frost.ogg", loop = true, gain = 0.6, old = "old_game" },
    map_ember = { file = "sounds/Music/map_ember.ogg", loop = true, gain = 0.6, old = "old_game" },
    map_mire = { file = "sounds/Music/map_mire.ogg", loop = true, gain = 0.6, old = "old_game" },
    -- the originals, for vintage sounds
    old_menu = { file = "sounds/vintage/Music/menu.ogg", loop = true, gain = 0.7 },
    old_game = { file = "sounds/vintage/Music/game.ogg", loop = true, gain = 0.8 },
    old_victory = { file = "sounds/vintage/Music/victory.ogg", loop = false, gain = 0.8 },
    old_defeat = { file = "sounds/vintage/Music/defeat.ogg", loop = false, gain = 0.7 },
}
Music.TRACKS = TRACKS

-- The battle track of a world map, by its biome (data/levels.lua)
Music.BIOMES = { frostmarch = "map_frost", emberwaste = "map_ember", mirefen = "map_mire" }

local FADE_IN, FADE_OUT = 1.2, 0.8

local sources = {}   -- name -> Source (streamed, loaded on first use)
local current        -- { name, src, level }
local wanted         -- the track the screen asked for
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

-- The track that sounds when a screen asks for `name`
local function resolve(name)
    local t = TRACKS[name]
    return t and t.old and Prefs.get("vintageSound") and t.old or name
end

function Music.play(name)
    wanted = name
    name = resolve(name)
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

-- The screen's track that is playing (or fading in), or nil; second value:
-- the track that really sounds (they differ with vintage sounds on)
function Music.current()
    if not current then return nil end
    return wanted, current.name
end

-- True while the current track is audible (a one-shot ends by itself)
function Music.isPlaying()
    return current ~= nil and current.src:isPlaying()
end

function Music.update(dt)
    dt = math.min(dt or 0, 0.1)
    local vol = Prefs.volume("music")
    -- vintage sounds switched: change over to the other version
    if current and resolve(wanted) ~= current.name then Music.play(wanted) end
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
    current, wanted, fading = nil, nil, {}
end

return Music
