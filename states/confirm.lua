-- Shared confirm dialog, pushed over any screen:
--
--   Gamestate.push(ConfirmState.new({
--       eyebrow = "Wave 6 of 10 in progress",
--       title = "Abandon this battle?",
--       body = "You return to the hub. ...",
--       facts = { { text = "Lose 180 gold from this fight", kind = "loss" },
--                 { text = "Hero level is kept", kind = "keep" } },   -- kind: loss | keep | info
--       safe = "Keep Fighting", risky = "Abandon",
--       onConfirm = function() ... end,   -- called after the dialog closes
--       onCancel = function() ... end,    -- optional
--   }))
--
-- The safe choice is focused by default: Enter picks the focused button,
-- Esc always takes the safe choice. Draws the screen below, dimmed.

local Gamestate = require 'libs.hump.gamestate'
local Theme = require 'systems.theme'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'
local Input = require 'systems.input'

local ConfirmState = {}
ConfirmState.__index = ConfirmState

local W = 460

function ConfirmState.new(opts)
    local self = setmetatable({}, ConfirmState)
    self.opts = opts or {}
    self.focus = Focus.new()
    self.t = 0
    return self
end

function ConfirmState:enter(previous)
    self.previous = previous
    self:layout()
    self.focus:setById("safe")
    Sfx.play("select")
end

function ConfirmState:layout()
    local o = self.opts
    local bodyFont = Theme.font("body", 18)
    local factFont = Theme.font("body", 16)
    local inner = W - 80
    self.bodyLines = o.body and Theme.wrap(o.body, bodyFont, inner) or {}
    self.factLines = {}
    for _, f in ipairs(o.facts or {}) do
        self.factLines[#self.factLines + 1] = { kind = f.kind, lines = Theme.wrap(f.text, factFont, inner - 48) }
    end
    local titleLines = Theme.wrap(o.title or "Are you sure?", Theme.font("caps", 26), inner)
    self.titleLines = titleLines

    local h = 44 + 16 + #titleLines * 32 + 22 + #self.bodyLines * 25
    if #self.factLines > 0 then
        h = h + 14 + 20
        for _, f in ipairs(self.factLines) do h = h + #f.lines * 22 + 4 end
    end
    h = h + 20 + 50 + 16 + 22 + 26
    self.h = h
    self.x = (Theme.DESIGN_W - W) / 2
    self.y = math.floor((Theme.DESIGN_H - h) / 2) + 10

    local by = self.y + h - 26 - 22 - 16 - 50
    local riskyFont = Theme.font("capsSemi", 13)
    local riskyW = math.max(120, riskyFont:getWidth((o.risky or "Confirm"):upper()) + 50)
    self.buttons = {
        { id = "safe", x = self.x + 40, y = by, width = W - 80 - riskyW - 10, height = 50,
          activate = function() self:choose(false) end },
        { id = "risky", x = self.x + W - 40 - riskyW, y = by, width = riskyW, height = 50,
          activate = function() self:choose(true) end },
    }
    self.focus:setItems(self.buttons)
end

function ConfirmState:choose(confirmed)
    Sfx.play(confirmed and "click" or "back")
    local o = self.opts
    Gamestate.pop()
    if confirmed then
        if o.onConfirm then o.onConfirm() end
    elseif o.onCancel then
        o.onCancel()
    end
end

function ConfirmState:update(dt)
    self.t = self.t + dt
end

function ConfirmState:resize() self:layout() end

local FACT_COLORS = {
    loss = Theme.hex("#8A2219"), keep = Theme.hex("#2E6A2A"), info = Theme.hex("#8A6A32"),
}

function ConfirmState:draw()
    if self.previous and self.previous.draw then self.previous:draw() end
    local sw, sh = love.graphics.getDimensions()
    local fade = Theme.reduceMotion() and 1 or math.min(1, self.t / 0.15)
    love.graphics.setColor(0.055, 0.04, 0.025, 0.72 * fade)
    love.graphics.rectangle("fill", 0, 0, sw, sh)

    Theme.pushDesign()
    local o = self.opts
    local x, y, h = self.x, self.y, self.h
    local cx = x + W / 2

    Theme.shadow(x, y, W, h, 26, { alpha = 0.6, spread = 24, offsetY = 16 })
    Theme.parchment(x, y, W, h, 26)

    -- wax seal with a warning mark
    Theme.seal(cx, y, 28)
    love.graphics.setColor(0.96, 0.87, 0.7, 1)
    love.graphics.setLineWidth(2.4)
    love.graphics.polygon("line", cx, y - 11, cx + 11, y + 9, cx - 11, y + 9)
    love.graphics.line(cx, y - 3, cx, y + 2)
    love.graphics.circle("fill", cx, y + 5.5, 1.4)
    love.graphics.setLineWidth(1)

    local ty = y + 44
    if o.eyebrow then
        Theme.setColor(Theme.colors.inkMuted)
        Theme.printTracked(o.eyebrow:upper(), cx, ty, Theme.font("caps", 11), 3, "center")
    end
    ty = ty + 16
    Theme.setColor(Theme.colors.ink)
    for _, line in ipairs(self.titleLines) do
        Theme.print(line, cx, ty, Theme.font("caps", 26), "center")
        ty = ty + 32
    end
    Theme.divider(cx, ty + 8, 80, Theme.colors.goldDeep)
    ty = ty + 22
    Theme.setColor(Theme.colors.ink)
    for _, line in ipairs(self.bodyLines) do
        Theme.print(line, cx, ty, Theme.font("body", 18), "center")
        ty = ty + 25
    end

    if #self.factLines > 0 then
        ty = ty + 14
        local fh = 20 - 4
        for _, f in ipairs(self.factLines) do fh = fh + #f.lines * 22 + 4 end
        Theme.solid(x + 40, ty, W - 80, fh, 14, { 0.54, 0.42, 0.2, 0.13 })
        local fy = ty + 10
        for _, f in ipairs(self.factLines) do
            Theme.diamond(x + 62, fy + 11, 5, FACT_COLORS[f.kind] or FACT_COLORS.info)
            Theme.setColor(Theme.colors.ink)
            for _, line in ipairs(f.lines) do
                Theme.print(line, x + 78, fy, Theme.font("body", 16), "left")
                fy = fy + 22
            end
            fy = fy + 4
        end
        ty = ty + fh
    end

    local mx, my = Theme.toDesign(love.mouse.getPosition())
    local safe, risky = self.buttons[1], self.buttons[2]
    Theme.giltButton(safe, o.safe or "Cancel", { hover = Theme.hit(safe, mx, my), size = 14 })
    -- risky: wine-red outline on parchment
    local rh = Theme.hit(risky, mx, my)
    if rh then Theme.solid(risky.x, risky.y, risky.width, risky.height, 25, { 0.54, 0.13, 0.1, 0.1 }) end
    Theme.outline(risky.x, risky.y, risky.width, risky.height, 25, { 0.54, 0.13, 0.1, 0.75 }, 1.5)
    local rf = Theme.font("capsSemi", 13)
    Theme.setColor(Theme.hex("#8A2219"))
    Theme.printTracked((o.risky or "Confirm"):upper(), risky.x + risky.width / 2, risky.y + (50 - rf:getHeight()) / 2, rf, 1, "center")

    self.focus:draw(true)

    -- key hints
    local hy = safe.y + 50 + 16
    local hint1, hint2 = "chooses the highlighted", (o.escHint or "cancels")
    local f = Theme.font("body", 14)
    local w1 = Theme.font("caps", 10):getWidth("ENTER") + 10 + 6 + f:getWidth(hint1)
    local w2 = Theme.font("caps", 10):getWidth("ESC") + 10 + 6 + f:getWidth(hint2)
    local hx = cx - (w1 + 18 + w2) / 2
    hx = hx + Theme.keycap("ENTER", hx, hy, { light = true }) + 6
    Theme.setColor(Theme.colors.inkMuted)
    Theme.print(hint1, hx, hy, f, "left")
    hx = hx + f:getWidth(hint1) + 18
    hx = hx + Theme.keycap("ESC", hx, hy, { light = true }) + 6
    Theme.setColor(Theme.colors.inkMuted)
    Theme.print(hint2, hx, hy, f, "left")

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

function ConfirmState:keypressed(key)
    if key == "escape" then self:choose(false); return end
    if key == "left" or key == "right" then
        self.focus:setById(self.focus:current().id == "safe" and "risky" or "safe")
        Sfx.play("hover")
        return
    end
    self.focus:keypressed(key)
end

function ConfirmState:mousemoved(x, y)
    local mx, my = Theme.toDesign(x, y)
    for _, b in ipairs(self.buttons) do
        if Theme.hit(b, mx, my) then
            if self.focus:current() ~= b then Sfx.play("hover") end
            self.focus:setById(b.id)
        end
    end
end

function ConfirmState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local mx, my = Theme.toDesign(x, y)
    for _, b in ipairs(self.buttons) do
        if Theme.hit(b, mx, my) then b.activate(); return end
    end
end

return ConfirmState
