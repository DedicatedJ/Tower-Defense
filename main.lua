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
local Music = require 'systems.music'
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
        -- Each screen names its track (`music`); menus share "menu"
        if type(to) == "table" then Music.play(to.music or "menu") end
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

    -- Sound cues (music loads per track on first play, see systems/music.lua)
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


local nextFrame = nil

function love.update(dt)
    Music.update(dt)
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

function love.mousepressed(x, y, button, istouch)
    if istouch then Input.noteTouch() else Input.noteMouse() end
    if Gamestate.current() and Gamestate.current().mousepressed then
        Gamestate.current():mousepressed(x, y, button, istouch)
    end
end

-- Fingers also arrive as mouse presses; this only records the device
function love.touchpressed()
    Input.noteTouch()
end

function love.mousereleased(x, y, button)
    if Gamestate.current() and Gamestate.current().mousereleased then
        Gamestate.current():mousereleased(x, y, button)
    end
end

function love.mousemoved(x, y, dx, dy, istouch)
    if istouch then Input.noteTouch() elseif math.abs(dx) + math.abs(dy) > 0 then Input.noteMouse() end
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
-- A screen with its own gamepad handling (the battle) gets the button first.
function love.gamepadpressed(joystick, button)
    Input.notePad()
    local state = Gamestate.current()
    if state and state.gamepadpressed and state:gamepadpressed(button) then return end
    local key = Input.keyForPad(button)
    if key and state and state.keypressed then
        state:keypressed(key)
    end
end

function love.gamepadreleased(joystick, button)
    local state = Gamestate.current()
    if state and state.gamepadreleased and state:gamepadreleased(button) then return end
    local key = Input.keyForPad(button)
    if key and Gamestate.current() and Gamestate.current().keyreleased then
        Gamestate.current():keyreleased(key)
    end
end

-- Global helpers kept for older callers: music goes to systems/music.lua,
-- effects to the matching Sfx cue.
local OLD_SFX = { buttonClick = "click", towerPlace = "build", towerSell = "sell",
    waveStart = "horn", purchase = "coin", levelUp = "fanfare", prestige = "fanfare",
    heroAbility = "cast", enemyDeath = "kill", playerDamage = "bell" }
function playSound(soundType, soundName)
    if soundType == 'music' then
        Music.play(soundName)
    else
        Sfx.play(OLD_SFX[soundName] or soundName)
    end
end

function stopSound(soundType, soundName)
    if soundType == 'music' and Music.current() == soundName then Music.play(nil) end
end

function setVolume(soundType, volume)
    Prefs.set(soundType == 'music' and 'musicVolume' or 'effectsVolume', volume)
    Prefs.applyAudio()
end 