-- Credits: a parchment roll of names over the darkened menu painting. The
-- list scrolls gently by itself; the mouse wheel or arrow keys take over.
-- Pushed from the menu (Gamestate.push), so going back pops to it.
-- Laid out at 1024 x 768 (Theme.designTransform scales it to the window).

local CreditsState = {}
CreditsState.__index = CreditsState

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'
local Theme = require 'systems.theme'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'

local CARD = { x = 222, y = 132, width = 580, height = 536 }
local LIST_PAD = 34      -- list area inset from the card's top/bottom
local AUTO_SPEED = 22    -- px per second
local AUTO_RESUME = 3    -- seconds after manual scrolling before auto-scroll resumes

function CreditsState.new()
    local self = setmetatable({}, CreditsState)

    self.title = "Credits"
    -- Entries are { name, by } or a plain string. Role headings without
    -- names are as the project shipped them (no names were ever filled in).
    self.credits = {
        { category = "Development", items = {
            "Lead Developer",
            "Game Designer",
            "UI Designer",
            "Level Designer"
        }},
        { category = "Art", items = {
            "Character Artist",
            "Environment Artist",
            "UI Artist",
            "Animation"
        }},
        { category = "Sound", items = {
            "Music Composer",
            "Sound Effects",
            "Voice Acting"
        }},
        { category = "Libraries", items = {
            "LÖVE Framework",
            "HUMP (Helper Utilities for Massive Progression)",
            "STI (Simple Tiled Implementation)",
            "Bump.lua",
            "Jumper"
        }},
        { category = "Fonts", items = {
            { "Cinzel and Cinzel Decorative", "by Natanael Gama" },
            { "EB Garamond", "by Georg Duffner and Octavio Pardo" },
        }, note = "Licensed under the SIL Open Font License 1.1 (see fonts/licenses)" },
        { category = "Special Thanks", items = {
            "The LÖVE Community",
            "Beta Testers",
            "Family and Friends"
        }}
    }
    self.scrollY = 0
    self.maxScroll = 0
    self.autoPause = 0
    self.timer = Timer.new()
    self.background = nil
    self.backRect = { x = 40, y = 30, width = 104, height = 44 }
    self.focus = Focus.new()
    self.hoverTick = Sfx.hoverTracker()
    local b = self.backRect
    self.focus:setItems({ { id = "back", x = b.x, y = b.y, width = b.width, height = b.height,
        activate = function() self:goBack() end } })

    return self
end

function CreditsState:init()
    self.background = Theme.image("sprites/ui/backgrounds/menu.jpg")
    self:createUI()
end

function CreditsState:enter(previous)
    self.previousState = previous
    self.scrollY = 0
    self.autoPause = 2.5 -- hold the top of the list for a moment
    self:createUI()
    Sfx.play("select")
end

-- Lays the list out once: each row is { kind, text, sub, y, h }.
function CreditsState:createUI()
    local rows = {}
    local y = 26 -- top margin so the first heading sits clear of the fade
    local width = CARD.width - 90
    local headFont = Theme.font("caps", 15)
    local nameFont = Theme.font("medium", 19)
    local subFont = Theme.font("italic", 16)
    local noteFont = Theme.font("italic", 15)
    for i, section in ipairs(self.credits) do
        if i > 1 then y = y + 26 end
        rows[#rows + 1] = { kind = "heading", text = (section.category or section.title or ""):upper(), y = y }
        y = y + headFont:getHeight() + 22
        for _, item in ipairs(section.items or section.names or {}) do
            local name, by = item, nil
            if type(item) == "table" then name, by = item[1], item[2] end
            for _, line in ipairs(Theme.wrap(name, nameFont, width)) do
                rows[#rows + 1] = { kind = "name", text = line, y = y }
                y = y + 26
            end
            if by then
                rows[#rows + 1] = { kind = "sub", text = by, y = y - 2 }
                y = y + 24
            end
            y = y + 4
        end
        if section.note then
            for _, line in ipairs(Theme.wrap(section.note, noteFont, width)) do
                rows[#rows + 1] = { kind = "note", text = line, y = y + 2 }
                y = y + 20
            end
        end
    end
    self.rows = rows
    self.contentHeight = y
    local viewH = CARD.height - LIST_PAD * 2
    self.maxScroll = math.max(0, y - viewH + 20)
end

function CreditsState:update(dt)
    self.timer:update(dt)
    if self.autoPause > 0 then
        self.autoPause = self.autoPause - dt
        if self.autoPause <= 0 and self.wrapPending then
            -- Rested at the end: start over from the top
            self.wrapPending = false
            self.scrollY = 0
            self.autoPause = 1.2
        end
        return
    end
    if self.maxScroll <= 0 then return end
    self.scrollY = self.scrollY + AUTO_SPEED * dt
    if self.scrollY >= self.maxScroll then
        self.scrollY = self.maxScroll
        self.autoPause = 4
        self.wrapPending = true
    end
end

function CreditsState:draw()
    Theme.background(self.background, {
        stops = { { 0.055, 0.04, 0.03, 0.76 }, { 0.055, 0.04, 0.03, 0.92 } },
    })

    local mx, my = Theme.toDesign(love.mouse.getPosition())
    Theme.pushDesign()

    Theme.backButton(self.backRect, "Menu", Theme.hit(self.backRect, mx, my))
    Theme.header(Theme.DESIGN_W / 2, "With Thanks", "Credits")

    local c = CARD
    Theme.parchment(c.x, c.y, c.width, c.height, 18)

    -- Scrolling list, clipped to the card and faded near its edges
    local viewTop, viewBottom = c.y + LIST_PAD, c.y + c.height - LIST_PAD
    local cx = c.x + c.width / 2
    local fade = 36
    local headFont = Theme.font("caps", 15)
    local fonts = {
        name = Theme.font("medium", 19),
        sub = Theme.font("italic", 16),
        note = Theme.font("italic", 15),
    }
    Theme.withMask(function()
        love.graphics.rectangle("fill", c.x + 8, viewTop - 10, c.width - 16, viewBottom - viewTop + 20)
    end, function()
        for _, row in ipairs(self.rows) do
            local y = viewTop + row.y - math.floor(self.scrollY)
            if y > viewTop - 40 and y < viewBottom + 10 then
                local a = math.min(1, (y - viewTop + 14) / fade, (viewBottom - y - 10) / fade)
                a = math.max(0, a)
                if row.kind == "heading" then
                    Theme.setColor(Theme.hex("#7A5412"), a)
                    Theme.printTracked(row.text, cx, y, headFont, 3, "center")
                    local w = Theme.trackedWidth(row.text, headFont, 3)
                    local ly = y + headFont:getHeight() + 6
                    local gc = Theme.colors.goldDeep
                    Theme.diamond(cx, ly, 3.5, { gc[1], gc[2], gc[3], a })
                    love.graphics.setColor(gc[1], gc[2], gc[3], 0.6 * a)
                    love.graphics.line(cx - w / 2, ly, cx - 9, ly)
                    love.graphics.line(cx + 9, ly, cx + w / 2, ly)
                elseif row.kind == "name" then
                    Theme.setColor(Theme.colors.ink, a)
                    Theme.print(row.text, cx, y, fonts.name, "center")
                elseif row.kind == "sub" then
                    Theme.setColor(Theme.colors.inkMuted, a)
                    Theme.print(row.text, cx, y, fonts.sub, "center")
                else
                    Theme.setColor(Theme.colors.inkMuted, a)
                    Theme.print(row.text, cx, y, fonts.note, "center")
                end
            end
        end
    end)

    -- Scroll position marker on the right edge of the card
    if self.maxScroll > 0 then
        local trackX, trackTop, trackH = c.x + c.width - 18, viewTop, viewBottom - viewTop
        love.graphics.setColor(0.42, 0.31, 0.2, 0.18)
        love.graphics.setLineWidth(2)
        love.graphics.line(trackX, trackTop, trackX, trackTop + trackH)
        love.graphics.setLineWidth(1)
        local t = self.scrollY / self.maxScroll
        Theme.diamond(trackX, trackTop + t * trackH, 5, Theme.colors.goldDeep)
    end

    self.focus:draw()

    Theme.setColor(Theme.colors.textMuted)
    Theme.print("Up / Down or the wheel scroll   ·   Esc returns to the menu",
        Theme.DESIGN_W / 2, 700, Theme.font("italic", 15), "center")

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function CreditsState:goBack()
    Sfx.play("back")
    if not pcall(Gamestate.pop) then
        Gamestate.switch(require('states.menu').new())
    end
end

function CreditsState:scrollBy(dy)
    self.scrollY = math.max(0, math.min(self.maxScroll, self.scrollY + dy))
    self.autoPause = AUTO_RESUME
    self.wrapPending = false
end

function CreditsState:mousemoved(x, y)
    local mx, my = Theme.toDesign(x, y)
    self.hoverTick(Theme.hit(self.backRect, mx, my) and "back" or nil)
end

function CreditsState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local mx, my = Theme.toDesign(x, y)
    if Theme.hit(self.backRect, mx, my) then
        self:goBack()
    end
end

function CreditsState:wheelmoved(x, y)
    self:scrollBy(-y * 40)
end

function CreditsState:keypressed(key)
    if key == "escape" or key == "backspace" then
        self:goBack()
    elseif key == "down" then
        self:scrollBy(40)
    elseif key == "up" then
        self:scrollBy(-40)
    else
        self.focus:keypressed(key)
    end
end

return CreditsState
