-- Browser build: make engine errors catchable before anything loads files
local Web = require('systems.web')
Web.install()

local Gamestate = require 'libs.hump.gamestate'
-- Screens load on demand (each requires the ones it opens)
local SplashState = require 'states.splash'

local Save = require 'systems.save'
local Error = require 'utils.error'
local Prefs = require 'systems.prefs'
local Input = require 'systems.input'
local Sfx = require 'systems.sfx'
local Music = require 'systems.music'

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

function love.load()
    -- Default font for anything drawn before a screen picks its own
    local okFont, font = pcall(love.graphics.newFont, "fonts/main.ttf", 14)
    love.graphics.setFont(okFont and font or love.graphics.newFont(14))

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
    if key == "f11" and not Web.isBrowser() then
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

-- Fingers also arrive as mouse presses (the first finger); the touch
-- events go to states that read several fingers (battle pinch zoom)
function love.touchpressed(id, x, y)
    Input.noteTouch()
    local st = Gamestate.current()
    if st and st.touchpressed then st:touchpressed(id, x, y) end
end

function love.touchmoved(id, x, y)
    local st = Gamestate.current()
    if st and st.touchmoved then st:touchmoved(id, x, y) end
end

function love.touchreleased(id, x, y)
    local st = Gamestate.current()
    if st and st.touchreleased then st:touchreleased(id, x, y) end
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
    if Prefs.get("windowMode") == "windowed" and not love.window.getFullscreen() and not Web.isBrowser() then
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

-- Checks: love . --test [suite ...] (tests/run.lua; not in the browser build)
do
    local Run = nil
    for _, a in ipairs(arg or {}) do
        if a == "--test" then Run = require('tests.run') end
    end
    if Run then Run.install(arg) end
end
