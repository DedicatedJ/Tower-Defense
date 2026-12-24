-- Story card: the short card before a battle (docs/DESIGN.md section 7).
-- Shown by Choose a Battlefield and the World map on a map's first attempt only, when
-- data/story.lua has a card for it; replays and Continue go straight to the
-- battle. March and Skip both start the battle (Enter marches, Esc skips).
--
--   Gamestate.switch(StoryCard.new(level, info, start))
--     level   data/levels.lua entry
--     info    { areaName = ... } (optional eyebrow)
--     start   function() that sets up and switches to the battle

local Gamestate = require 'libs.hump.gamestate'
local Theme = require 'systems.theme'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'
local Save = require 'systems.save'
local Story = require 'data.story'

local StoryCard = {}
StoryCard.__index = StoryCard

local W = 620

-- The card text for a level id, or nil (no card)
function StoryCard.textFor(levelId)
    local t = Story.levels[levelId]
    return t and t.before or nil
end

-- True when Choose a Battlefield should show the card before this battle
function StoryCard.due(levelId)
    return StoryCard.textFor(levelId) ~= nil and not Save.storySeen(levelId)
end

function StoryCard.new(level, info, start)
    local self = setmetatable({}, StoryCard)
    self.level = level
    self.info = info or {}
    self.start = start
    self.focus = Focus.new()
    self.t = 0
    return self
end

function StoryCard:enter()
    -- Seen as soon as it shows: leaving the battle early is still an attempt
    Save.markStorySeen(self.level.id)
    local ok, Plate = pcall(require, 'systems.plate')
    if ok then
        local okImg, img = pcall(Plate.get, self.level.id)
        if okImg then self.backdrop = img end
    end
    self:layout()
    self.focus:setById("march")
end

function StoryCard:layout()
    local inner = W - 96
    self.textFont = Theme.font("italic", 21)
    self.textLines = Theme.wrap(StoryCard.textFor(self.level.id) or "", self.textFont, inner)
    self.textPitch = Theme.pitch(30, 21)
    local h = 48 + 18 + 44 + 26 + #self.textLines * self.textPitch + 30 + 50 + 18 + 22 + 24
    self.h = h
    self.x = (Theme.DESIGN_W - W) / 2
    self.y = math.floor((Theme.DESIGN_H - h) / 2)
    local by = self.y + h - 24 - 22 - 18 - 50
    self.buttons = {
        { id = "skip", x = self.x + 48, y = by, width = 150, height = 50,
          activate = function() self:go(false) end },
        { id = "march", x = self.x + W - 48 - 220, y = by, width = 220, height = 50,
          activate = function() self:go(true) end },
    }
    self.focus:setItems(self.buttons)
end

function StoryCard:go(march)
    if self.leaving then return end
    self.leaving = true
    Sfx.play(march and "click" or "back")
    if self.start then self.start() end
end

function StoryCard:update(dt)
    self.t = self.t + dt
end

function StoryCard:resize() self:layout() end

function StoryCard:draw()
    local b
    Theme.pushDesign()
    b = Theme.designBounds()
    love.graphics.setColor(0.06, 0.05, 0.04, 1)
    love.graphics.rectangle("fill", b.left, b.top, b.right - b.left, b.bottom - b.top)
    if self.backdrop then
        Theme.drawCover(self.backdrop, b.left, b.top, b.right - b.left, b.bottom - b.top, 0.5, 0.5, 1)
    end
    love.graphics.setColor(0.055, 0.04, 0.025, 0.62)
    love.graphics.rectangle("fill", b.left, b.top, b.right - b.left, b.bottom - b.top)

    local x, y, h = self.x, self.y, self.h
    local cx = x + W / 2
    Theme.shadow(x, y, W, h, 26, { alpha = 0.6, spread = 24, offsetY = 16 })
    Theme.parchment(x, y, W, h, 26)

    local ty = y + 48
    Theme.setColor(Theme.colors.inkMuted)
    local eyebrow = self.info.areaName and self.info.areaName:upper() or "BEFORE THE BATTLE"
    Theme.printTracked(eyebrow, cx, ty, Theme.font("caps", 11), 3, "center")
    ty = ty + 18
    Theme.setColor(Theme.colors.ink)
    Theme.print(self.level.name or "", cx, ty, Theme.font("caps", 30), "center")
    ty = ty + 44
    Theme.divider(cx, ty, 90, Theme.colors.goldDeep)
    ty = ty + 26
    Theme.setColor(Theme.colors.ink)
    for _, line in ipairs(self.textLines) do
        Theme.print(line, cx, ty, self.textFont, "center")
        ty = ty + self.textPitch
    end

    local mx, my = Theme.toDesign(love.mouse.getPosition())
    local skip, march = self.buttons[1], self.buttons[2]
    Theme.ghostButton(skip, "Skip", { hover = Theme.hit(skip, mx, my), onLight = true, size = 14 })
    Theme.giltButton(march, "March", { hover = Theme.hit(march, mx, my), size = 15 })
    self.focus:draw(true)

    Theme.keyHints({ { "ENTER", "marches" }, { "ESC", "skips" } }, cx, skip.y + 50 + 18 - 1,
        { font = Theme.font("body", 14), color = Theme.colors.inkMuted, light = true })

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

function StoryCard:keypressed(key)
    if key == "escape" then self:go(false); return end
    if key == "left" or key == "right" then
        self.focus:setById(self.focus:current().id == "march" and "skip" or "march")
        Sfx.play("hover")
        return
    end
    self.focus:keypressed(key)
end

function StoryCard:mousemoved(x, y)
    local mx, my = Theme.toDesign(x, y)
    for _, b in ipairs(self.buttons) do
        if Theme.hit(b, mx, my) then
            if self.focus:current() ~= b then Sfx.play("hover") end
            self.focus:setById(b.id)
        end
    end
end

function StoryCard:mousepressed(x, y, button)
    if button ~= 1 then return end
    local mx, my = Theme.toDesign(x, y)
    for _, b in ipairs(self.buttons) do
        if Theme.hit(b, mx, my) then b.activate(); return end
    end
end

return StoryCard
