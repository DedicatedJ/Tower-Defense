-- Main menu: a red banner hanging from a gold rod over the tower painting,
-- with the prestige card in the bottom-right corner.

local MenuState = {}
MenuState.__index = MenuState

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'
local Error = require 'utils.error'
local Save = require 'systems.save'
local Theme = require 'systems.theme'
local FactionArt = require 'data.faction_art'
local Selection = require 'utils.selection'
local Prestige = require 'systems.prestige'

local VERSION = "v0.1.0"

-- Banner geometry in design pixels (the layout is drawn at 1024 x 768 and
-- scaled down when the window is shorter).
local DESIGN_H = 768
local BANNER = { x = 72, y = 26, w = 336, h = 690, notch = 50 }

function MenuState.new()
    local self = setmetatable({}, MenuState)
    self.title = "Tower Defense"
    self.background = nil
    self.timer = Timer.new()
    self.items = {}
    return self
end

function MenuState:init()
    self.background = Theme.image("sprites/ui/backgrounds/menu.jpg")
        or Theme.image("sprites/ui/menu_background.png")
end

function MenuState:enter()
    -- Read the profile once; reading it every frame re-reports a missing save
    self.profile = Save.getCurrentProfile()
    self:layout()
    playSound('music', 'menu')
end

function MenuState:leave()
    stopSound('music', 'menu')
end

function MenuState:update(dt)
    self.timer:update(dt)
end

------------------------------------------------------------------------
-- Layout
------------------------------------------------------------------------

-- Short description of the saved campaign for the Continue button.
local function continueSubtitle(profile)
    local faction = Selection.resolveFaction(profile.selectedFaction)
    if not faction then return "Resume your campaign" end
    local parts = { FactionArt.title(faction) }
    local hero = Selection.resolveHero(faction, profile.selectedHero)
    if hero and hero.name then parts[#parts + 1] = hero.name end
    if profile.currentLevel then parts[#parts + 1] = "Level " .. profile.currentLevel end
    return table.concat(parts, " · ")
end

-- Builds the clickable items in design coordinates.
function MenuState:layout()
    local profile = self.profile
    local hasSave = profile ~= nil and profile.selectedFaction ~= nil
    local cx = BANNER.x + BANNER.w / 2
    local bx, bw = BANNER.x + 44, BANNER.w - 88
    local y = 252

    local items = {}
    if hasSave then
        items[#items + 1] = { id = "continue", label = "Continue", style = "gilt",
            sub = continueSubtitle(profile), x = bx, y = y, width = bw, height = 62,
            action = function() self:continueGame() end }
        y = y + 72
        items[#items + 1] = { id = "new", label = "New Game", style = "ghost",
            x = bx, y = y, width = bw, height = 46, action = function() self:startNewGame() end }
        y = y + 56
    else
        items[#items + 1] = { id = "new", label = "New Game", style = "gilt",
            x = bx, y = y, width = bw, height = 62, action = function() self:startNewGame() end }
        y = y + 72
    end
    items[#items + 1] = { id = "load", label = "Load Game", style = "ghost",
        x = bx, y = y, width = bw, height = 46, action = function() self:loadGame() end }
    y = y + 60

    -- Settings ◆ Tutorial / Achievements ◆ Credits (two rows fit the banner)
    local font = Theme.font("caps", 13)
    local rows = {
        {
            { label = "Settings", action = function() self:openSettings() end },
            { label = "Tutorial", action = function() self:openTutorial() end },
        },
        {
            { label = "Achievements", action = function() self:openAchievements() end },
            { label = "Credits", action = function() self:openCredits() end },
        },
    }
    local gap = 26
    self.separators = {}
    for _, links in ipairs(rows) do
        local total = -gap
        for _, l in ipairs(links) do
            l.textW = Theme.trackedWidth(l.label:upper(), font, 1)
            total = total + l.textW + gap
        end
        local lx = cx - total / 2
        for i, l in ipairs(links) do
            items[#items + 1] = { id = l.label, label = l.label, style = "link",
                x = lx - 6, y = y, width = l.textW + 12, height = 40, action = l.action }
            lx = lx + l.textW + gap
            if i < #links then
                self.separators[#self.separators + 1] = { x = lx - gap / 2, y = y + 20 }
            end
        end
        y = y + 40
    end

    -- Quit, at the foot of the banner
    local quitW = Theme.trackedWidth("QUIT", font, 2) + 32
    items[#items + 1] = { id = "quit", label = "Quit", style = "quit",
        x = cx - quitW / 2, y = 562, width = quitW, height = 44,
        action = function() self:quitGame() end }

    self.items = items
    return items
end

-- Window -> design coordinates for the banner area.
function MenuState:designScale()
    return math.min(1, love.graphics.getHeight() / DESIGN_H)
end

function MenuState:itemAt(x, y)
    local s = self:designScale()
    local dx, dy = x / s, y / s
    for _, item in ipairs(self.items) do
        if Theme.hit(item, dx, dy) then return item end
    end
    return nil
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

local function bannerOutline()
    local b = BANNER
    return {
        b.x, b.y,
        b.x + b.w, b.y,
        b.x + b.w, b.y + b.h,
        b.x + b.w / 2, b.y + b.h - b.notch,
        b.x, b.y + b.h,
    }
end

local function drawTassel(x, y)
    love.graphics.setColor(0.79, 0.64, 0.29, 1)
    love.graphics.setLineWidth(2)
    love.graphics.line(x, y, x, y + 8)
    Theme.circle(x, y + 13, 6, Theme.stops.goldKnob)
    Theme.setColor(Theme.colors.gold)
    love.graphics.polygon("fill", x - 6, y + 19, x + 6, y + 19, x + 9, y + 25, x - 9, y + 25)
    love.graphics.setColor(0.85, 0.69, 0.35, 1)
    love.graphics.setLineWidth(1.6)
    love.graphics.setLineStyle("smooth")
    local strands = { { -7, -10, 24 }, { -4, -5, 26 }, { -1, -1, 27 }, { 2, 3, 26 }, { 5, 7, 25 }, { 8, 11, 23 } }
    for _, s in ipairs(strands) do
        love.graphics.line(x + s[1], y + 25, x + s[2], y + 25 + s[3])
    end
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Dashed polyline (embroidery stitch).
local function dashedLine(points, dash, gap)
    for i = 1, #points - 3, 2 do
        local x1, y1, x2, y2 = points[i], points[i + 1], points[i + 2], points[i + 3]
        local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
        local dx, dy = (x2 - x1) / len, (y2 - y1) / len
        local d = 0
        while d < len do
            local e = math.min(d + dash, len)
            love.graphics.line(x1 + dx * d, y1 + dy * d, x1 + dx * e, y1 + dy * e)
            d = d + dash + gap
        end
    end
end

function MenuState:drawBanner()
    local b = BANNER
    local outline = bannerOutline()

    -- Fabric: lighter in the middle, darker toward the edges
    Theme.withMask(function()
        love.graphics.polygon("fill", outline)
    end, function()
        Theme.fill(b.x, b.y, b.w, b.h, 0,
            { Theme.hex("#6A2429"), Theme.hex("#5C1E23"), Theme.hex("#3E1216") }, { mode = "horizontal" })
        -- Embroidered diamond columns along both sides
        love.graphics.setColor(0.83, 0.67, 0.31, 0.75)
        for y = b.y + 2, b.y + b.h - 16, 14 do
            for _, cx in ipairs({ b.x + 8, b.x + b.w - 8 }) do
                love.graphics.polygon("fill", cx, y, cx + 4, y + 5, cx, y + 10, cx - 4, y + 5)
            end
        end
    end)

    -- Gold edge, inner trim and stitching
    love.graphics.setLineJoin("bevel")
    Theme.setColor(Theme.colors.gold)
    love.graphics.setLineWidth(3)
    love.graphics.polygon("line", outline)
    love.graphics.setLineWidth(1.5)
    love.graphics.line(b.x + 16, b.y, b.x + 16, b.y + 668, b.x + b.w / 2, b.y + 624,
        b.x + b.w - 16, b.y + 668, b.x + b.w - 16, b.y)
    love.graphics.setColor(0.94, 0.82, 0.48, 0.45)
    love.graphics.setLineWidth(1)
    dashedLine({ b.x + 24, b.y, b.x + 24, b.y + 656, b.x + b.w / 2, b.y + 614,
        b.x + b.w - 24, b.y + 656, b.x + b.w - 24, b.y }, 4, 4)
    love.graphics.setLineJoin("miter")

    -- Tassels at the two corners and the notch
    drawTassel(b.x, b.y + b.h)
    drawTassel(b.x + b.w, b.y + b.h)
    drawTassel(b.x + b.w / 2, b.y + b.h - b.notch)

    -- Hanging cord, ring and rod
    love.graphics.setColor(0.72, 0.6, 0.35, 1)
    love.graphics.setLineWidth(2)
    love.graphics.line(78, 28, 240, 4, 402, 28)
    Theme.setColor(Theme.colors.goldLight)
    love.graphics.setLineWidth(3)
    love.graphics.circle("line", 240, 5, 5, 24)
    love.graphics.setLineWidth(1)
    Theme.rod(52, 28.5, 376)
end

function MenuState:drawBannerContent()
    local cx = BANNER.x + BANNER.w / 2
    local mx, my = love.mouse.getPosition()
    local hovered = self:itemAt(mx, my)

    local eyebrow = Theme.font("caps", 11)
    Theme.setColor(Theme.colors.goldLight)
    Theme.printTracked("THREE FACTIONS · ONE KEEP", cx, 72, eyebrow, 3.3, "center")

    local display = Theme.font("display", 44)
    Theme.printShadowed("Tower", cx, 98, display, Theme.colors.textBright, "center")
    Theme.printShadowed("Defense", cx, 146, display, Theme.colors.textBright, "center")

    Theme.divider(cx, 224, 100)

    local linkFont = Theme.font("caps", 13)
    for _, item in ipairs(self.items) do
        local hover = hovered == item
        if item.style == "gilt" then
            Theme.giltButton(item, item.label, { hover = hover, size = 17, sub = item.sub })
        elseif item.style == "ghost" then
            Theme.ghostButton(item, item.label, { hover = hover, size = 15, semi = true })
        elseif item.style == "link" then
            Theme.setColor(hover and Theme.colors.goldPale or Theme.colors.text)
            Theme.printTracked(item.label:upper(), item.x + item.width / 2,
                item.y + (item.height - linkFont:getHeight()) / 2, linkFont, 1, "center")
        elseif item.style == "quit" then
            Theme.setColor(hover and Theme.colors.goldPale or Theme.hex("#E2C6AE"))
            Theme.printTracked("QUIT", item.x + item.width / 2,
                item.y + (item.height - linkFont:getHeight()) / 2, linkFont, 2, "center")
        end
    end
    for _, sep in ipairs(self.separators or {}) do
        Theme.diamond(sep.x, sep.y, 3.5, Theme.colors.gold)
    end

    Theme.setColor(Theme.hex("#CBAE98"))
    Theme.print(VERSION, cx, 606, Theme.font("italic", 13), "center")
end

function MenuState:drawPrestige()
    local w, h = 338, 95
    local x = love.graphics.getWidth() - 36 - w
    local y = love.graphics.getHeight() - 38 - h

    local profile = self.profile or gameState
    local level = (profile and profile.prestigeLevel) or 0
    local current = Prestige.getBonus(level)
    local nextBonus = Prestige.getBonus(level + 1)

    local main, sub
    if current then
        main = current.description:gsub("^%l", string.upper)
        sub = nextBonus and ("Next boon: " .. nextBonus.description) or "Every boon earned"
    else
        main = "Not yet earned"
        sub = nextBonus and ("First boon: " .. nextBonus.description) or ""
    end

    Theme.parchment(x, y, w, h, h / 2)
    Theme.seal(x + 13 + 32, y + h / 2, 32, level > 0 and Theme.roman(level) or "–", Theme.font("display", 21))

    local capsFont = Theme.font("caps", 11)
    local mainFont = Theme.font("medium", 18)
    local subFont = Theme.font("italic", 14)
    local tx = x + 95
    local blockH = capsFont:getHeight() + mainFont:getHeight() + subFont:getHeight() - 4
    local ty = y + (h - blockH) / 2

    Theme.setColor(Theme.colors.inkMuted)
    Theme.printTracked("PRESTIGE", tx, ty, capsFont, 2.6, "left")
    Theme.setColor(Theme.colors.ink)
    Theme.print(main, tx, ty + capsFont:getHeight() - 1, mainFont)
    Theme.setColor(Theme.colors.inkMuted)
    Theme.print(sub, tx, ty + capsFont:getHeight() + mainFont:getHeight() - 4, subFont)
    love.graphics.setColor(1, 1, 1, 1)
end

function MenuState:draw()
    Theme.background(self.background, {
        mode = "radial", center = { 0.7, 0.4 },
        stops = { { 0.03, 0.04, 0.07, 0 }, { 0.03, 0.04, 0.07, 0.5 }, { 0.03, 0.04, 0.07, 0.88 } },
    })

    local s = self:designScale()
    love.graphics.push()
    love.graphics.scale(s, s)
    self:drawBanner()
    self:drawBannerContent()
    love.graphics.pop()

    self:drawPrestige()
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function MenuState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local item = self:itemAt(x, y)
    if item then
        playSound('sfx', 'buttonClick')
        item.action()
    end
end

function MenuState:keypressed(key)
    if key == "escape" then
        love.event.quit()
    elseif key == "return" or key == "kpenter" then
        if self.items[1] then self.items[1].action() end
    end
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

function MenuState:continueGame()
    local currentProfile = Save.getCurrentProfile()
    if not currentProfile then
        Error.handle(Error.TYPES.GAME, "NO_SAVE_FOUND", "No save game found to continue")
        return
    end

    if currentProfile.selectedFaction and currentProfile.selectedHero then
        local hubState = require('states.hub').new()
        hubState:setup(currentProfile.selectedFaction, currentProfile.selectedHero)
        Gamestate.switch(hubState)
    else
        Gamestate.switch(require('states.faction_select').new())
    end
end

function MenuState:startNewGame()
    Gamestate.switch(require('states.load_game').new())
end

function MenuState:loadGame()
    Gamestate.switch(require('states.load_game').new())
end

function MenuState:openSettings()
    Gamestate.push(require('states.settings').new())
end

function MenuState:openTutorial()
    Gamestate.push(require('states.tutorial').new())
end

function MenuState:openAchievements()
    Gamestate.push(require('states.achievement').new())
end

function MenuState:openCredits()
    Gamestate.push(require('states.credits').new())
end

function MenuState:quitGame()
    love.event.quit()
end

return MenuState
