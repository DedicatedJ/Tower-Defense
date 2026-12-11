-- Splash: the game title over the menu painting. Fades in from black,
-- waits, fades out and switches to the main menu; any key or click skips.
-- Shown at launch by main.lua love.load, which passes the screen to open next.
-- Laid out at 1024 x 768 (Theme.designTransform scales it to the window).

local SplashState = {}
SplashState.__index = SplashState

local Timer = require 'libs.hump.timer'
local Gamestate = require 'libs.hump.gamestate'
local Theme = require 'systems.theme'
local Sfx = require 'systems.sfx'

-- nextState (optional): a state, or a function returning one, to switch to
-- when the splash ends. Defaults to a new main menu, as before.
function SplashState.new(nextState)
    local self = setmetatable({}, SplashState)

    self.duration = 3  -- Duration in seconds to display splash
    self.fadeInTime = 0.6
    self.fadeOutTime = 0.5
    self.alpha = 0
    self.logo = nil
    self.logoScale = 1
    self.clock = 0
    self.done = false
    self.nextState = nextState
    self.timer = Timer.new() -- Create a timer instance for this state

    return self
end

function SplashState:init()
    self:loadResources()
end

-- The painted splash.jpg has a different title ("Fantasy Towers") baked in,
-- so the menu painting is used and the title is drawn as text.
function SplashState:loadResources()
    self.logo = Theme.image("sprites/ui/backgrounds/menu.jpg")
end

function SplashState:enter()
    self.alpha = 0
    self.logoScale = 0.96
    self.clock = 0
    self.done = false
    self.timer:clear()

    -- Fade in
    self.timer:tween(self.fadeInTime, self, { alpha = 1 }, 'linear')
    self.timer:tween(self.fadeInTime * 2, self, { logoScale = 1 }, 'out-quad')

    -- Then fade out and move on
    self.timer:after(self.duration, function()
        self.timer:tween(self.fadeOutTime, self, { alpha = 0 }, 'linear', function()
            self:finish()
        end)
    end)

end

function SplashState:finish()
    if self.done then return end
    self.done = true
    self.timer:clear()
    local nextState = self.nextState
    if type(nextState) == "function" then nextState = nextState() end
    Gamestate.switch(nextState or require('states.menu').new())
end

function SplashState:update(dt)
    self.clock = self.clock + dt
    self.timer:update(dt)
end

function SplashState:draw()
    love.graphics.clear(0, 0, 0)
    local W, H = love.graphics.getDimensions()

    Theme.background(self.logo, {
        stops = { { 0.055, 0.04, 0.03, 0.35 }, { 0.055, 0.04, 0.03, 0.55 }, { 0.055, 0.04, 0.03, 0.88 } },
    })

    Theme.pushDesign()
    local cx = Theme.DESIGN_W / 2
    local cy = 330

    -- Soft dark band so the title reads over the tower (full window width)
    local b = Theme.designBounds()
    Theme.fill(b.left, cy - 150, b.right - b.left, 300, 0,
        { { 0.05, 0.04, 0.03, 0 }, { 0.05, 0.04, 0.03, 0.55 }, { 0.05, 0.04, 0.03, 0 } })

    love.graphics.push()
    love.graphics.translate(cx, cy)
    love.graphics.scale(self.logoScale, self.logoScale)
    love.graphics.translate(-cx, -cy)

    Theme.setColor(Theme.colors.gold)
    Theme.printTracked("THREE FACTIONS · ONE KEEP", cx, cy - 92, Theme.font("caps", 14), 4.2, "center")
    local titleFont = Theme.font("display", 76)
    Theme.printShadowed("Tower Defense", cx, cy - 62, titleFont, Theme.colors.textBright, "center")
    Theme.divider(cx, cy + 50, 170)
    love.graphics.pop()

    -- "Press any key", gently pulsing once the title is in
    local pulse = 0.8 + 0.2 * math.sin(self.clock * 2.6)
    Theme.printShadowed("Press any key", cx, 600, Theme.font("italic", 24),
        { Theme.colors.text[1], Theme.colors.text[2], Theme.colors.text[3], pulse }, "center")
    love.graphics.pop()

    -- Fade from / to black
    love.graphics.setColor(0, 0, 0, 1 - self.alpha)
    love.graphics.rectangle("fill", 0, 0, W, H)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Any key, pad button or click skips straight to the next screen
function SplashState:keypressed(key)
    if not self.done then Sfx.play("click") end
    self:finish()
end

function SplashState:mousepressed(x, y, button)
    if not self.done then Sfx.play("click") end
    self:finish()
end

return SplashState
