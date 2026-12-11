-- Browser build: make engine errors catchable before anything loads files
require('systems.web').install()

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'

-- Load states
local SplashState = require 'states.splash'
local MenuState = require 'states.menu'
local GameState = require 'states.game'
local PauseState = require 'states.pause'
local SettingsState = require 'states.settings'
local TutorialState = require 'states.tutorial'
local CreditsState = require 'states.credits'
local AchievementState = require 'states.achievement'
local FactionSelectState = require 'states.faction_select'
local HeroSelectState = require 'states.hero_select'
local LoadGameState = require 'states.load_game'

-- Load systems
local Save = require 'systems.save'
local UI = require 'systems.ui'
local Error = require 'utils.error'
local Prefs = require 'systems.prefs'
local Input = require 'systems.input'
local Sfx = require 'systems.sfx'
local Theme = require 'systems.theme'

------------------------------------------------------------------------
-- Screen transitions: every Gamestate.switch crossfades from a snapshot of
-- the old screen (shorter with Reduce motion). Pushed overlays fade
-- themselves.
------------------------------------------------------------------------
local transition = nil -- { canvas, t, dur }
local started = false -- HUMP's current() errors until the first switch
do
    local rawSwitch = Gamestate.switch
    Gamestate.switch = function(to, ...)
        local from = started and Gamestate.current() or nil
        started = true
        if from and from.draw and love.graphics and love.window.isOpen() then
            local w, h = love.graphics.getDimensions()
            local canvas = transition and transition.canvas
            if not canvas or canvas:getWidth() ~= w or canvas:getHeight() ~= h then
                canvas = love.graphics.newCanvas(w, h)
            end
            -- Snapshot the old screen; the graphics state is restored even
            -- when its draw fails
            love.graphics.push("all")
            local ok, err = pcall(function()
                love.graphics.setCanvas({ canvas, stencil = true })
                love.graphics.clear(0, 0, 0, 1)
                love.graphics.origin()
                from:draw()
            end)
            love.graphics.setCanvas()
            love.graphics.pop()
            if ok then
                transition = { canvas = canvas, t = 0, dur = Prefs.get("reduceMotion") and 0.08 or 0.28 }
            else
                print("Transition snapshot failed: " .. tostring(err))
                transition = nil
            end
        end
        return rawSwitch(to, ...)
    end
end

-- Global game state
gameState = {
    resources = 100,
    lives = 3,
    currentWave = 0,
    totalWaves = 10,
    towers = {},
    enemies = {},
    projectiles = {},
    selectedTower = nil,
    hero = nil,
    selectedFaction = nil,
    settings = {
        musicVolume = 1.0,
        sfxVolume = 1.0,
        showTutorial = true,
        fullscreen = false
    }
}

-- Global sounds table
sounds = {
    music = {},
    sfx = {}
}

-- Global fonts
fonts = {
    main = nil,
    title = nil
}

function love.load()
    -- Initialize fonts from the fonts folder
    local success, error = pcall(function()
        fonts.main = love.graphics.newFont("fonts/main.ttf", 14)
        fonts.title = love.graphics.newFont("fonts/title.ttf", 32)
    end)
    
    if not success then
        print("Warning: Could not load custom fonts, using defaults instead. Error: " .. error)
        fonts.main = love.graphics.newFont(14)
        fonts.title = love.graphics.newFont(32)
    end
    
    -- Set default font
    love.graphics.setFont(fonts.main)
    
    -- Initialize random seed
    love.math.setRandomSeed(os.time())
    
    -- Settings first (window mode, volumes, key bindings)
    Prefs.load()
    Prefs.apply()

    -- Initialize sounds
    initSounds()
    Sfx.init()
    
    -- Check for save directory
    love.filesystem.createDirectory("save")
    
    -- Return to the campaign slot played last
    local lastSlot = tonumber(Prefs.get("lastSlot")) or 1
    if love.filesystem.getInfo(string.format("save/profile_%d.json", lastSlot)) then
        Save.setCurrentSlot(lastSlot)
    end
    local lastProfile = Save.getCurrentProfile()
    
    -- Determine which state to show initially
    local initialState
    
    if lastProfile then
        -- Last profile found, go straight to menu to allow loading
        print("Found last played profile: " .. lastProfile.playerName)
        initialState = require('states.menu').new()
    else
        -- No profile found, show load game screen to create a new one
        print("No profiles found, showing load game screen")
        initialState = require('states.load_game').new()
    end
    
    -- Title splash first, then the determined initial screen
    Gamestate.switch(SplashState.new(initialState))
end

-- Initialize all game sounds
function initSounds()
    -- Helper function to safely load a sound or create a placeholder if not found
    local function safeAudioLoad(path, sourceType)
        local success, result = false, "missing"
        if love.filesystem.getInfo(path) then
            success, result = pcall(love.audio.newSource, path, sourceType)
        end
        if success then
            return result
        else
            print("Warning: Could not load sound " .. path .. ", using placeholder instead.")
            -- Create a silent placeholder sound
            local placeholder = love.audio.newSource(love.sound.newSoundData(1024, 44100, 16, 1), "static")
            return placeholder
        end
    end
    
    -- Music
    sounds.music.menu = safeAudioLoad("sounds/Music/menu.mp3", "stream")
    sounds.music.game = safeAudioLoad("sounds/Music/game.mp3", "stream")
    sounds.music.victory = safeAudioLoad("sounds/Music/victory.mp3", "stream")
    sounds.music.defeat = safeAudioLoad("sounds/Music/defeat.mp3", "stream")
    
    -- SFX
    sounds.sfx.buttonClick = safeAudioLoad("sounds/sfx/button_click.wav", "static")
    sounds.sfx.towerPlace = safeAudioLoad("sounds/sfx/tower_place.wav", "static")
    sounds.sfx.towerSell = safeAudioLoad("sounds/sfx/tower_sell.wav", "static")
    sounds.sfx.enemyDeath = safeAudioLoad("sounds/sfx/enemy_death.wav", "static")
    sounds.sfx.playerDamage = safeAudioLoad("sounds/sfx/player_damage.wav", "static")
    sounds.sfx.heroAbility = safeAudioLoad("sounds/sfx/hero_ability.wav", "static")
    sounds.sfx.waveStart = safeAudioLoad("sounds/sfx/wave_start.wav", "static")
    sounds.sfx.purchase = safeAudioLoad("sounds/sfx/purchase.wav", "static")
    sounds.sfx.levelUp = safeAudioLoad("sounds/sfx/level_up.wav", "static")
end

local nextFrame = nil

function love.update(dt)
    if transition then
        transition.t = transition.t + dt
        if transition.t >= transition.dur then transition = nil end
    end
    -- Update current state
    if Gamestate.current() then
        Gamestate.current():update(dt)
    end
    
    -- Update error notifications
    Error.update(dt)
end

function love.draw()
    -- Draw current state
    if Gamestate.current() then
        Gamestate.current():draw()
    end
    
    -- Crossfade from the previous screen
    if transition then
        local a = 1 - transition.t / transition.dur
        love.graphics.push("all")
        love.graphics.origin()
        love.graphics.setColor(1, 1, 1, a * a)
        love.graphics.draw(transition.canvas, 0, 0)
        love.graphics.pop()
    end

    -- Draw error notifications
    Error.draw()

    -- Frame cap (Settings > Display)
    local ft = Prefs.frameTime()
    if ft then
        local now = love.timer.getTime()
        if nextFrame and nextFrame > now then love.timer.sleep(nextFrame - now) end
        nextFrame = math.max((nextFrame or now) + ft, love.timer.getTime())
    else
        nextFrame = nil
    end
end

-- Write prefs to disk, ignoring edits still pending in an open Settings
-- screen (it keeps the last applied values in state.snapshot).
local function savePersistedPrefs()
    local st = started and Gamestate.current()
    if st and st.snapshot and st.apply then
        local pending = Prefs.snapshot()
        Prefs.restore(st.snapshot)
        Prefs.save()
        Prefs.restore(pending)
    else
        Prefs.save()
    end
end

function love.keypressed(key)
    Input.noteKey()
    -- Handle global key presses
    if key == "f11" then
        local mode = Prefs.get("windowMode") == "windowed" and "fullscreen" or "windowed"
        Prefs.set("windowMode", mode)
        Prefs.applyWindow()
        local st = Gamestate.current()
        if st and st.snapshot then st.snapshot.windowMode = mode end
        savePersistedPrefs()
        return
    end
    
    -- Handle state key presses
    if Gamestate.current() and Gamestate.current().keypressed then
        Gamestate.current():keypressed(key)
    end
end

function love.keyreleased(key)
    if Gamestate.current() and Gamestate.current().keyreleased then
        Gamestate.current():keyreleased(key)
    end
end

function love.mousepressed(x, y, button)
    Input.noteMouse()
    if Gamestate.current() and Gamestate.current().mousepressed then
        Gamestate.current():mousepressed(x, y, button)
    end
end

function love.mousereleased(x, y, button)
    if Gamestate.current() and Gamestate.current().mousereleased then
        Gamestate.current():mousereleased(x, y, button)
    end
end

function love.mousemoved(x, y, dx, dy)
    if math.abs(dx) + math.abs(dy) > 0 then Input.noteMouse() end
    if Gamestate.current() and Gamestate.current().mousemoved then
        Gamestate.current():mousemoved(x, y, dx, dy)
    end
end

function love.wheelmoved(x, y)
    if Gamestate.current() and Gamestate.current().wheelmoved then
        Gamestate.current():wheelmoved(x, y)
    end
end

function love.textinput(text)
    if Gamestate.current() and Gamestate.current().textinput then
        Gamestate.current():textinput(text)
    end
end

function love.quit()
    savePersistedPrefs()
end

function love.resize(w, h)
    -- Remember a window the player dragged to a new size, so the next
    -- applyWindow does not snap it back.
    if Prefs.get("windowMode") == "windowed" and not love.window.getFullscreen() then
        Prefs.set("resolution", { w, h })
        local st = started and Gamestate.current()
        if st and st.snapshot then st.snapshot.resolution = { w, h } end
    end
    if Gamestate.current() and Gamestate.current().resize then
        Gamestate.current():resize(w, h)
    end
end

-- Window focus: optional mute, and let the battle pause itself.
function love.focus(focused)
    if Prefs.get("muteInBackground") then
        love.audio.setVolume(focused and 1 or 0)
    end
    local state = Gamestate.current()
    if not focused and Prefs.get("pauseOnFocusLoss") and state and state.focusLost then
        state:focusLost()
    end
end

-- Gamepads drive the same code paths as the keyboard.
function love.gamepadpressed(joystick, button)
    Input.notePad()
    local key = Input.keyForPad(button)
    if key and Gamestate.current() and Gamestate.current().keypressed then
        Gamestate.current():keypressed(key)
    end
end

function love.gamepadreleased(joystick, button)
    local key = Input.keyForPad(button)
    if key and Gamestate.current() and Gamestate.current().keyreleased then
        Gamestate.current():keyreleased(key)
    end
end

-- Global helper functions
function playSound(soundType, soundName)
    -- The old button click file does not exist; use the synthesized one.
    if soundType == 'sfx' and soundName == 'buttonClick' then
        Sfx.play('click')
        return
    end
    if sounds[soundType] and sounds[soundType][soundName] then
        local src = sounds[soundType][soundName]
        src:setVolume(Prefs.volume(soundType == 'music' and 'music' or 'effects'))
        if soundType == 'music' then src:setLooping(true) end
        src:play()
    end
end

function stopSound(soundType, soundName)
    if sounds[soundType] and sounds[soundType][soundName] then
        sounds[soundType][soundName]:stop()
    end
end

function setVolume(soundType, volume)
    Prefs.set(soundType == 'music' and 'musicVolume' or 'effectsVolume', volume)
    Prefs.applyAudio()
end 