-- Settings: a parchment scroll pushed over the main menu or the pause scroll.
-- The state underneath is drawn (not updated) and dimmed, like pause.lua.
-- Volume and fullscreen apply while you change them; Save keeps them and
-- returns, Cancel (or Esc) puts the old values back and returns.
-- Laid out at 1024 x 768 (Theme.designTransform scales it to the window).

local SettingsState = {}
SettingsState.__index = SettingsState

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'
local Save = require 'systems.save'
local Theme = require 'systems.theme'

local SHEET_W, SHEET_H = 440, 520
local SHEET_X = (Theme.DESIGN_W - SHEET_W) / 2
local SHEET_TOP = (Theme.DESIGN_H - SHEET_H) / 2
local PAD = 46
local INK_TITLE = Theme.hex("#7A5412")

function SettingsState.new()
    local self = setmetatable({}, SettingsState)
    self.title = "Settings"
    self.settings = {}
    self.sliders = {}
    self.toggles = {}
    self.buttons = {}
    self.timer = Timer.new()
    self:createUI()
    return self
end

function SettingsState:init()
    self:createUI()
end

-- Builds the controls in design coordinates from the current settings.
function SettingsState:createUI()
    local s = gameState.settings
    self.settings = {
        musicVolume = s.musicVolume,
        sfxVolume = s.sfxVolume,
        showTutorial = s.showTutorial,
        fullscreen = s.fullscreen,
    }

    local x, w = SHEET_X + PAD, SHEET_W - PAD * 2
    local top = SHEET_TOP

    self.sliders.music = {
        label = "Music", x = x, y = top + 168, width = w, height = 8,
        value = self.settings.musicVolume or 1, min = 0, max = 1, dragging = false,
    }
    self.sliders.sfx = {
        label = "Sound Effects", x = x, y = top + 236, width = w, height = 8,
        value = self.settings.sfxVolume or 1, min = 0, max = 1, dragging = false,
    }
    self.sliderOrder = { self.sliders.music, self.sliders.sfx }

    local tw, th = 54, 28
    self.toggles.tutorial = {
        label = "Show Tutorial", x = x + w - tw, y = top + 284, width = tw, height = th,
        value = self.settings.showTutorial and true or false,
    }
    self.toggles.fullscreen = {
        label = "Fullscreen", x = x + w - tw, y = top + 328, width = tw, height = th,
        value = self.settings.fullscreen and true or false,
    }
    self.toggleOrder = { self.toggles.tutorial, self.toggles.fullscreen }

    local bw, bh, gap = 150, 48, 16
    local by = top + 382
    self.buttons.save = {
        text = "Save", primary = true,
        x = Theme.DESIGN_W / 2 - bw - gap / 2, y = by, width = bw, height = bh,
    }
    self.buttons.cancel = {
        text = "Cancel",
        x = Theme.DESIGN_W / 2 + gap / 2, y = by, width = bw, height = bh,
    }
end

-- HUMP passes the state we were pushed over.
function SettingsState:enter(previous)
    self.previousState = previous
    self:createUI()
    -- Values to restore on Cancel (setVolume overwrites gameState.settings
    -- while a slider moves)
    self.original = {
        musicVolume = gameState.settings.musicVolume,
        sfxVolume = gameState.settings.sfxVolume,
        fullscreen = gameState.settings.fullscreen,
    }
end

function SettingsState:update(dt)
    self.timer:update(dt)
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

local function sliderHit(slider, x, y)
    return x >= slider.x - 12 and x <= slider.x + slider.width + 12
        and y >= slider.y - 14 and y <= slider.y + slider.height + 14
end

local function drawSlider(slider, hover)
    local x, y, w, h = slider.x, slider.y, slider.width, slider.height
    local t = (slider.value - slider.min) / (slider.max - slider.min)

    -- Label and value
    Theme.setColor(Theme.colors.ink)
    Theme.printTracked(slider.label:upper(), x, y - 32, Theme.font("caps", 13), 1.6, "left")
    Theme.setColor(Theme.colors.inkMuted)
    Theme.print(math.floor(slider.value * 100 + 0.5) .. "%", x + w, y - 35, Theme.font("medium", 17), "right")

    -- Track, gilt fill, knob
    Theme.solid(x, y, w, h, h / 2, { 0.29, 0.2, 0.1, 0.22 })
    Theme.outline(x, y, w, h, h / 2, { 0.42, 0.31, 0.2, 0.35 }, 1)
    local fw = math.max(h, w * t)
    if t > 0 then
        Theme.fill(x, y, fw, h, h / 2, Theme.stops.gilt, { mode = "vertical" })
        Theme.outline(x, y, fw, h, h / 2, { Theme.colors.goldEdge[1], Theme.colors.goldEdge[2], Theme.colors.goldEdge[3], 0.6 }, 1)
    end

    local kx, ky = x + w * t, y + h / 2
    if hover or slider.dragging then
        love.graphics.setColor(0.83, 0.67, 0.31, 0.3)
        love.graphics.circle("fill", kx, ky, 17, 40)
    end
    love.graphics.setColor(0.16, 0.1, 0.04, 0.35)
    love.graphics.circle("fill", kx, ky + 2, 11, 32)
    Theme.circle(kx, ky, 11, Theme.stops.goldKnob)
    love.graphics.setColor(0.48, 0.34, 0.09, 0.9)
    love.graphics.setLineWidth(1)
    love.graphics.circle("line", kx, ky, 11, 32)
    love.graphics.setColor(1, 1, 1, 1)
end

local function drawToggle(toggle, hover)
    local x, y, w, h = toggle.x, toggle.y, toggle.width, toggle.height
    local r = h / 2

    Theme.setColor(Theme.colors.ink)
    Theme.printTracked(toggle.label:upper(), SHEET_X + PAD, y + (h - Theme.font("caps", 13):getHeight()) / 2,
        Theme.font("caps", 13), 1.6, "left")

    if hover then
        love.graphics.setColor(0.83, 0.67, 0.31, 0.25)
        love.graphics.setLineWidth(4)
        love.graphics.rectangle("line", x - 3, y - 3, w + 6, h + 6, r + 3, r + 3, 32)
        love.graphics.setLineWidth(1)
    end
    if toggle.value then
        Theme.fill(x, y, w, h, r, hover and Theme.stops.giltHover or Theme.stops.gilt)
        Theme.outline(x, y, w, h, r, Theme.colors.goldEdge, 1)
    else
        Theme.solid(x, y, w, h, r, { 0.29, 0.2, 0.1, 0.2 })
        Theme.outline(x, y, w, h, r, { 0.42, 0.31, 0.2, 0.6 }, 1.2)
    end

    local kr = r - 4
    local kx = toggle.value and (x + w - r) or (x + r)
    local ky = y + r
    love.graphics.setColor(0.16, 0.1, 0.04, 0.3)
    love.graphics.circle("fill", kx, ky + 1.5, kr, 32)
    Theme.circle(kx, ky, kr, toggle.value and Theme.stops.stone or Theme.stops.goldKnob)
    love.graphics.setColor(0.48, 0.34, 0.09, 0.8)
    love.graphics.circle("line", kx, ky, kr, 32)

    -- On / off word just left of the switch
    Theme.setColor(Theme.colors.inkMuted)
    Theme.printTracked(toggle.value and "ON" or "OFF", x - 12, y + (h - Theme.font("capsSemi", 11):getHeight()) / 2,
        Theme.font("capsSemi", 11), 1.5, "right")
    love.graphics.setColor(1, 1, 1, 1)
end

function SettingsState:drawSheet()
    local cx, top = Theme.DESIGN_W / 2, SHEET_TOP
    local sx = SHEET_X

    -- Paper between two rolls (same scroll as the pause screen)
    Theme.shadow(sx, top, SHEET_W, SHEET_H, 4, { alpha = 0.5, spread = 18, offsetY = 12 })
    Theme.fill(sx, top, SHEET_W, SHEET_H, 4, Theme.stops.parchment, {
        mode = "radial", center = { 0.5, 0.45 },
        edgeColor = { 0.47, 0.31, 0.12, 0.35 }, edgeSize = 20,
    })
    Theme.fill(sx, top, 22, SHEET_H, 0, { { 0.4, 0.27, 0.1, 0.18 }, { 0.4, 0.27, 0.1, 0 } }, { mode = "horizontal" })
    Theme.fill(sx + SHEET_W - 22, top, 22, SHEET_H, 0, { { 0.4, 0.27, 0.1, 0 }, { 0.4, 0.27, 0.1, 0.18 } }, { mode = "horizontal" })
    Theme.scrollRoll(cx, top, SHEET_W + 90)
    Theme.scrollRoll(cx, top + SHEET_H, SHEET_W + 90)

    Theme.setColor(Theme.colors.inkMuted)
    Theme.printTracked("TUNE THE REALM", cx, top + 36, Theme.font("caps", 12), 3, "center")
    Theme.setColor(INK_TITLE)
    Theme.print(self.title, cx, top + 52, Theme.font("display", 42), "center")
    Theme.divider(cx, top + 116, 120, Theme.colors.goldDeep)
end

function SettingsState:draw()
    if self.previousState and self.previousState.draw then
        self.previousState:draw()
    end

    local W, H = love.graphics.getDimensions()
    love.graphics.setColor(0.06, 0.04, 0.03, 0.7)
    love.graphics.rectangle("fill", 0, 0, W, H)

    Theme.pushDesign()
    local mx, my = Theme.toDesign(love.mouse.getPosition())
    local anyDragging = self.sliders.music.dragging or self.sliders.sfx.dragging

    self:drawSheet()

    for _, slider in ipairs(self.sliderOrder) do
        drawSlider(slider, not anyDragging and sliderHit(slider, mx, my))
    end

    -- Hairline between the sliders and the switches
    love.graphics.setColor(0.48, 0.34, 0.09, 0.3)
    love.graphics.line(SHEET_X + PAD, SHEET_TOP + 266, SHEET_X + SHEET_W - PAD, SHEET_TOP + 266)

    for _, toggle in ipairs(self.toggleOrder) do
        drawToggle(toggle, not anyDragging and self:toggleHit(toggle, mx, my))
    end

    local save, cancel = self.buttons.save, self.buttons.cancel
    Theme.giltButton(save, save.text, { hover = Theme.hit(save, mx, my), size = 15 })
    Theme.ghostButton(cancel, cancel.text, { hover = Theme.hit(cancel, mx, my), size = 14, onLight = true })

    Theme.setColor(Theme.colors.inkMuted)
    Theme.print("Enter to save · Esc to cancel", Theme.DESIGN_W / 2, save.y + save.height + 12,
        Theme.font("italic", 15), "center")

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

-- The whole row (label to switch) toggles.
function SettingsState:toggleHit(toggle, x, y)
    return x >= SHEET_X + PAD - 6 and x <= toggle.x + toggle.width + 6
        and y >= toggle.y - 6 and y <= toggle.y + toggle.height + 6
end

function SettingsState:setSliderFromX(slider, x)
    local value = (x - slider.x) / slider.width
    slider.value = math.max(slider.min, math.min(slider.max, value))
end

function SettingsState:mousepressed(x, y, button)
    if button ~= 1 then return end
    x, y = Theme.toDesign(x, y)

    for _, slider in ipairs(self.sliderOrder) do
        if sliderHit(slider, x, y) then
            slider.dragging = true
            self:setSliderFromX(slider, x)

            -- Play test sound for volume sliders
            if slider == self.sliders.music then
                setVolume('music', slider.value)
                playSound('music', 'menu')
            elseif slider == self.sliders.sfx then
                setVolume('sfx', slider.value)
                playSound('sfx', 'buttonClick')
            end
            return
        end
    end

    for _, toggle in ipairs(self.toggleOrder) do
        if self:toggleHit(toggle, x, y) then
            toggle.value = not toggle.value

            -- Apply fullscreen toggle immediately
            if toggle == self.toggles.fullscreen then
                love.window.setFullscreen(toggle.value)
            end

            playSound('sfx', 'buttonClick')
            return
        end
    end

    for name, b in pairs(self.buttons) do
        if Theme.hit(b, x, y) then
            playSound('sfx', 'buttonClick')
            if name == "save" then
                self:saveSettings()
            elseif name == "cancel" then
                self:cancel()
            end
            return
        end
    end
end

function SettingsState:mousereleased(x, y, button)
    if button == 1 then
        for _, slider in pairs(self.sliders) do
            slider.dragging = false
        end
    end
end

function SettingsState:mousemoved(x, y, dx, dy)
    x, y = Theme.toDesign(x, y)
    for _, slider in pairs(self.sliders) do
        if slider.dragging then
            self:setSliderFromX(slider, x)

            -- Update volume while dragging
            if slider == self.sliders.music then
                setVolume('music', slider.value)
            elseif slider == self.sliders.sfx then
                setVolume('sfx', slider.value)
            end
        end
    end
end

function SettingsState:isPointInRect(x, y, rx, ry, rw, rh)
    return x >= rx and x <= rx + rw and y >= ry and y <= ry + rh
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

function SettingsState:saveSettings()
    gameState.settings.musicVolume = self.sliders.music.value
    gameState.settings.sfxVolume = self.sliders.sfx.value
    gameState.settings.showTutorial = self.toggles.tutorial.value
    gameState.settings.fullscreen = self.toggles.fullscreen.value

    -- Save settings to disk
    Save:saveSettings()

    -- Return to previous state
    Gamestate.pop()
end

function SettingsState:cancel()
    -- Put back what was there when the scroll opened
    local o = self.original or gameState.settings
    setVolume('music', o.musicVolume)
    setVolume('sfx', o.sfxVolume)
    gameState.settings.fullscreen = o.fullscreen
    if love.window.getFullscreen() ~= (o.fullscreen and true or false) then
        love.window.setFullscreen(o.fullscreen and true or false)
    end

    -- Return to previous state without saving
    Gamestate.pop()
end

function SettingsState:keypressed(key)
    if key == "escape" then
        playSound('sfx', 'buttonClick')
        self:cancel()
    elseif key == "return" or key == "kpenter" then
        playSound('sfx', 'buttonClick')
        self:saveSettings()
    end
end

return SettingsState
