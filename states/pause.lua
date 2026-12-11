-- Pause: a small scroll over the dimmed battlefield. The battle is frozen
-- while this state is on top (the game state is drawn, not updated).

local PauseState = {}
PauseState.__index = PauseState

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'
local Error = require 'utils.error'
local Save = require 'systems.save'
local Theme = require 'systems.theme'

local SHEET_W, SHEET_H = 360, 440

function PauseState.new(previousState)
    local self = setmetatable({}, PauseState)
    self.buttons = {}
    self.previousState = previousState
    self.timer = Timer.new()
    self:init()
    return self
end

function PauseState:init()
    self:createButtons()
end

function PauseState:sheetTop()
    return math.floor(love.graphics.getHeight() / 2 - SHEET_H / 2)
end

function PauseState:createButtons()
    local cx, top = love.graphics.getWidth() / 2, self:sheetTop()
    local options = {
        { text = "Resume", primary = true, action = function() self:resumeGame() end },
        { text = "Save Game", action = function() self:saveGame() end },
        { text = "Settings", action = function() self:openSettings() end },
        { text = "Main Menu", action = function() self:returnToMenu() end },
    }
    self.buttons = {}
    local y = top + 144
    for i, option in ipairs(options) do
        local h = option.primary and 50 or 44
        self.buttons[i] = {
            text = option.text,
            primary = option.primary,
            x = cx - 120,
            y = y,
            width = 240,
            height = h,
            action = option.action,
        }
        y = y + h + 12
    end
end

function PauseState:enter(previous)
    self.previousState = previous
    self:createButtons()
    playSound('sfx', 'buttonClick')
end

function PauseState:resize()
    self:createButtons()
end

function PauseState:update(dt)
    self.timer:update(dt)
    if self.notice then
        self.notice.timer = self.notice.timer - dt
        if self.notice.timer <= 0 then self.notice = nil end
    end
end

function PauseState:draw()
    if self.previousState and self.previousState.draw then
        self.previousState:draw()
    end

    local W, H = love.graphics.getDimensions()
    love.graphics.setColor(0.06, 0.04, 0.03, 0.7)
    love.graphics.rectangle("fill", 0, 0, W, H)

    local cx, top = W / 2, self:sheetTop()
    local sx = cx - SHEET_W / 2

    -- Paper between two rolls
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
    Theme.printTracked("THE BATTLE WAITS", cx, top + 36, Theme.font("caps", 12), 3, "center")
    Theme.setColor(Theme.hex("#7A5412"))
    Theme.print("Paused", cx, top + 52, Theme.font("display", 44), "center")
    Theme.divider(cx, top + 122, 110, Theme.colors.goldDeep)

    local mx, my = love.mouse.getPosition()
    for _, b in ipairs(self.buttons) do
        local hover = self:isPointInButton(mx, my, b)
        if b.primary then
            Theme.giltButton(b, b.text, { hover = hover, size = 15 })
        else
            Theme.ghostButton(b, b.text, { hover = hover, size = 14, onLight = true })
        end
    end

    local last = self.buttons[#self.buttons]
    if self.notice then
        Theme.setColor(Theme.colors.goldDeep, math.min(1, self.notice.timer))
        Theme.print(self.notice.text, cx, last.y + last.height + 10, Theme.font("medium", 15), "center")
    else
        Theme.setColor(Theme.colors.inkMuted)
        Theme.print("Esc to resume", cx, last.y + last.height + 10, Theme.font("italic", 15), "center")
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function PauseState:mousepressed(x, y, button)
    if button ~= 1 then return end
    for _, b in ipairs(self.buttons) do
        if self:isPointInButton(x, y, b) then
            playSound('sfx', 'buttonClick')
            b.action()
            return
        end
    end
end

function PauseState:isPointInButton(x, y, button)
    return x >= button.x and x <= button.x + button.width and
           y >= button.y and y <= button.y + button.height
end

-- Button actions
function PauseState:resumeGame()
    Gamestate.pop()
end

-- Saves the campaign profile (faction, hero, level progress). The battle in
-- progress is not saved: the save system has no battle state yet
-- (Save.saveGame is a stub).
function PauseState:saveGame()
    local success, result = Error.pcall(function()
        local profile = Save.getCurrentProfile()
        if not profile then
            error("no profile loaded")
        end
        Save.saveProfile(profile)
    end)

    if success then
        self.notice = { text = "Campaign progress saved", timer = 2.5 }
    else
        Error.handle(Error.TYPES.SAVE, "SAVE_FAILED", tostring(result))
    end
end

function PauseState:openSettings()
    local settingsState = require('states.settings').new()
    Gamestate.push(settingsState)
end

-- Pop back to the battle first, then replace it: switching from the pushed
-- pause state would leave the abandoned battle on the state stack.
function PauseState:returnToMenu()
    Gamestate.pop()
    Gamestate.switch(require('states.menu').new())
end

function PauseState:keypressed(key)
    if key == "escape" or key == "p" then
        self:resumeGame()
    end
end

return PauseState
