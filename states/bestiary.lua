-- Bestiary, opened from the camp (hub, or B): every foe of the campaign by
-- the host it belongs to. A foe not met yet is a dark shape without a name.
-- Left: the foes. Right: the chosen one walking, its entry (data/story.lua,
-- approved text), its numbers and its powers (Enemy.powers, from the code).
-- Laid out at 1280 x 720.

local Gamestate = require 'libs.hump.gamestate'
local Story = require 'data.story'
local Theme = require 'systems.theme'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'
local Enemy = require 'systems.enemy'
local Bestiary = require 'systems.bestiary'

local BestiaryState = {}
BestiaryState.__index = BestiaryState

local LEFT = { x = 84, y = 118, width = 680, height = 556 }
local RIGHT = { x = 784, y = 118, width = 412, height = 556 }
local LABEL_W, CELL_W, CELL_H, COLS = 150, 100, 102, 5
local BODY = Theme.hex("#D6C4A4")

function BestiaryState.new()
    local self = setmetatable({}, BestiaryState)
    self.backRect = { x = 40, y = 30, width = 104, height = 44 }
    self.focus = Focus.new()
    self.hoverTick = Sfx.hoverTracker()
    self.age = 0
    return self
end

function BestiaryState:setup(faction, hero)
    local Selection = require('utils.selection')
    self.selectedFaction = Selection.resolveFaction(faction)
    self.selectedHero = Selection.resolveHero(self.selectedFaction, hero)
    self.background = Theme.image("assets/backgrounds/hub_background.png")
        or Theme.image("sprites/ui/backgrounds/menu.jpg")
    Enemy.init()
    Bestiary.sync()
    self.count, self.total = Bestiary.count()

    self.cells, self.labels = {}, {}
    local items, y = {}, LEFT.y + 18
    for _, g in ipairs(Bestiary.GROUPS) do
        local rows = math.ceil(#g.foes / COLS)
        self.labels[#self.labels + 1] = { group = g, y = y, height = rows * (CELL_H + 4) - 4 }
        for i, t in ipairs(g.foes) do
            local c = { id = t, group = g, met = Bestiary.met(t),
                x = LEFT.x + LABEL_W + ((i - 1) % COLS) * (CELL_W + 4),
                y = y + math.floor((i - 1) / COLS) * (CELL_H + 4), width = CELL_W, height = CELL_H }
            self.cells[#self.cells + 1] = c
            items[#items + 1] = { id = t, x = c.x, y = c.y, width = c.width, height = c.height,
                activate = function() self:choose(c, true) end }
        end
        y = y + rows * (CELL_H + 4)
    end
    items[#items + 1] = { id = "back", x = self.backRect.x, y = self.backRect.y, width = self.backRect.width,
        height = self.backRect.height, activate = function() self:goBack() end }
    self.focus:setItems(items)

    -- Open on a foe the player knows, their own invaders first
    local own = self.selectedFaction and self.selectedFaction.id
    local first
    for _, c in ipairs(self.cells) do
        if c.met and (not first or (c.group.id == own and first.group.id ~= own)) then first = c end
    end
    self:choose(first or self.cells[1])
    self.focus:setById(self.chosen.id)
end

function BestiaryState:init()
    if not self.cells then self:setup() end
end

function BestiaryState:choose(cell, sound)
    if sound and cell ~= self.chosen then Sfx.play("select") end
    if cell ~= self.chosen then self.age = 0 end
    self.chosen = cell
end

function BestiaryState:goBack()
    Sfx.play("back")
    local hub = require('states.hub').new()
    hub:setup(self.selectedFaction, self.selectedHero)
    Gamestate.switch(hub)
end

function BestiaryState:update(dt)
    self.age = self.age + dt
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

-- A foe at (x, footY) on the design canvas, `h` px tall; dark when not met.
-- t: seconds of walking (nil stands still)
local function figure(typeId, x, footY, h, t, dark)
    local sheet = Enemy.sheets[typeId]
    if not sheet then return end
    local meta, col = sheet.meta, 2
    if t and not Theme.reduceMotion() then
        local pace = Enemy.types[typeId].speed / Enemy.ANIM_BASE_SPEED
        col = Enemy.WALK_CYCLE[math.floor(t * math.min(1.6, math.max(0.7, pace)) / Enemy.FRAME_TIME) % 4 + 1]
    end
    local s = h / meta.figureH
    if not dark then
        love.graphics.setColor(0, 0, 0, 0.35)
        love.graphics.ellipse("fill", x, footY, h * 0.3, h * 0.08)
    end
    -- flyers and wisps are pinned by their middle: lift them by half
    local y = meta.anchor == "mass" and footY - h * 0.55 or footY
    if dark then love.graphics.setColor(0.02, 0.015, 0.01, 0.75) else love.graphics.setColor(1, 1, 1, 1) end
    love.graphics.draw(sheet.image, sheet.quads[1][col], x, y, 0, s, s, meta.footX, meta.footY)
    love.graphics.setColor(1, 1, 1, 1)
end

-- How tall a foe stands next to the others, as on the battlefield
local function heightIn(typeId, tallest)
    local h = Enemy.DRAW_HEIGHT[typeId] or Enemy.DRAW_HEIGHT.default
    return tallest * (0.45 + 0.55 * h / 56)
end

function BestiaryState:drawFoes(mx, my)
    Theme.glass(LEFT.x, LEFT.y, LEFT.width, LEFT.height, 20, { fill = { 30 / 255, 22 / 255, 16 / 255, 0.84 } })
    local head = Theme.font("caps", 13)
    for i, l in ipairs(self.labels) do
        if i > 1 then
            love.graphics.setColor(0.94, 0.82, 0.48, 0.18)
            love.graphics.line(LEFT.x + 18, l.y - 2, LEFT.x + LEFT.width - 18, l.y - 2)
        end
        local accent = Theme.factionColors[l.group.id] or Theme.colors.goldLight
        Theme.setColor(accent)
        local y = l.y + 14
        for _, line in ipairs(Theme.wrap(l.group.name, head, LABEL_W - 34)) do
            Theme.print(line, LEFT.x + 20, y, head)
            y = y + Theme.pitch(18, 13)
        end
        local met = 0
        for _, t in ipairs(l.group.foes) do if Bestiary.met(t) then met = met + 1 end end
        Theme.setColor(Theme.colors.textMuted)
        Theme.print(met .. " of " .. #l.group.foes .. " met", LEFT.x + 20, y + 4, Theme.font("italic", 14))
    end
    local nameFont = Theme.font("italic", 13)
    for _, c in ipairs(self.cells) do
        local on, over = c == self.chosen, Theme.hit(c, mx, my)
        Theme.solid(c.x, c.y, c.width, c.height, 12, { 0, 0, 0, on and 0.42 or 0.24 })
        if on then Theme.outline(c.x, c.y, c.width, c.height, 12, Theme.colors.goldLight, 1.5)
        elseif over then Theme.outline(c.x, c.y, c.width, c.height, 12, { 0.94, 0.82, 0.48, 0.45 }, 1) end
        figure(c.id, c.x + c.width / 2, c.y + 66, heightIn(c.id, 58), nil, not c.met)
        Theme.setColor(c.met and Theme.colors.textBright or Theme.colors.textMuted)
        local lines = Theme.wrap(c.met and Enemy.types[c.id].name or "Not met yet", nameFont, c.width - 6)
        local pitch = Theme.pitch(13, 13)
        local y = c.y + 84 - (math.min(2, #lines) - 1) * pitch / 2 - nameFont:getHeight() / 2
        for i = 1, math.min(2, #lines) do
            Theme.print(lines[i], c.x + c.width / 2, y + (i - 1) * pitch, nameFont, "center")
        end
    end
end

function BestiaryState:drawEntry()
    local r, c = RIGHT, self.chosen
    Theme.glass(r.x, r.y, r.width, r.height, 20, { fill = { 30 / 255, 22 / 255, 16 / 255, 0.84 } })
    local t = Enemy.types[c.id]
    local cx = r.x + r.width / 2
    local accent = Theme.factionColors[c.group.id] or Theme.colors.goldLight
    Theme.setColor(accent)
    Theme.printTracked(c.group.name:upper(), cx, r.y + 18, Theme.font("caps", 11), 2.4, "center")
    Theme.setColor(Theme.colors.textBright)
    Theme.print(c.met and t.name or "Not met yet", cx, r.y + 34, Theme.font("caps", 22), "center")
    figure(c.id, r.x + 88, r.y + 216, heightIn(c.id, 132), c.met and self.age or nil, not c.met)

    -- The entry beside the figure
    local font = Theme.font("italic", 15)
    local text = c.met and Story.bestiary[c.id] or (c.group.raids .. " Its page fills in the first time you face it.")
    local lines = Theme.wrap(text, font, r.width - 176 - 20)
    Theme.setColor(BODY)
    local pitch = Theme.pitch(19, 15)
    local y = r.y + 78 + math.max(0, (142 - #lines * pitch) / 2)
    for i, line in ipairs(lines) do Theme.print(line, r.x + 176, y + (i - 1) * pitch, font) end
    self.entryBottom = y + #lines * pitch
    y = math.max(r.y + 236, self.entryBottom + 8)
    if not c.met then self.pageBottom = y; return end

    -- Numbers
    local stats = { { tostring(t.health), "HEALTH" }, { tostring(t.speed), "SPEED" },
        { tostring(t.damage), "LIVES LOST" }, { tostring(t.value), "GOLD" } }
    love.graphics.setColor(0.94, 0.82, 0.48, 0.2)
    love.graphics.line(r.x + 20, y, r.x + r.width - 20, y)
    local w = (r.width - 24) / #stats
    for i, st in ipairs(stats) do
        local x = r.x + 12 + w * (i - 0.5)
        Theme.setColor(Theme.colors.textBright)
        Theme.print(st[1], x, y + 8, Theme.font("caps", 19), "center")
        Theme.setColor(Theme.colors.textMuted)
        Theme.printTracked(st[2], x, y + 36, Theme.font("capsSemi", 10), 1.4, "center")
    end
    y = y + 58
    love.graphics.setColor(0.94, 0.82, 0.48, 0.2)
    love.graphics.line(r.x + 20, y, r.x + r.width - 20, y)
    y = y + 8

    -- Its blow, then its powers
    local rows = {}
    if t.strike then
        rows[1] = { name = "Strike", text = ("Hits a champion holding it for %d %s damage every %ss")
            :format(t.strike.damage, t.strike.kind or "physical", ("%.1f"):format(t.strike.interval)) }
    else
        rows[1] = { name = "Strike", text = "None: champions cannot hold it" }
    end
    for _, p in ipairs(Enemy.powers(c.id)) do rows[#rows + 1] = p end
    local nameFont, textFont = Theme.font("caps", 12), Theme.font("italic", 14)
    local tp = Theme.pitch(16, 14)
    for _, p in ipairs(rows) do
        Theme.setColor(Theme.colors.goldLight)
        Theme.printTracked(p.name:upper(), r.x + 20, y, nameFont, 1)
        y = y + Theme.pitch(16, 12)
        Theme.setColor(BODY)
        for _, line in ipairs(Theme.wrap(p.text, textFont, r.width - 40)) do
            Theme.print(line, r.x + 20, y, textFont)
            y = y + tp
        end
        y = y + 5
    end
    self.pageBottom = y
    love.graphics.setColor(1, 1, 1, 1)
end

-- The page may run this far down (tests/screens.lua)
function BestiaryState.pageLimit()
    return RIGHT.y + RIGHT.height - 6
end

function BestiaryState:draw()
    Theme.background(self.background, {
        stops = { { 0.055, 0.04, 0.03, 0.62 }, { 0.055, 0.04, 0.03, 0.84 } },
    })
    local mx, my = Theme.toDesign(love.mouse.getPosition())
    Theme.pushDesign()
    Theme.backButton(self.backRect, "Camp", Theme.hit(self.backRect, mx, my))
    Theme.header(Theme.DESIGN_W / 2, self.count .. " of " .. self.total .. " foes met", "Bestiary")
    self:drawFoes(mx, my)
    self:drawEntry()
    self.focus:draw()
    Theme.setColor(Theme.colors.textMuted)
    Theme.print("Arrows choose  ·  Esc  camp", Theme.DESIGN_W / 2, 686, Theme.font("italic", 15), "center")
    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function BestiaryState:cellAt(x, y)
    local mx, my = Theme.toDesign(x, y)
    for _, c in ipairs(self.cells) do if Theme.hit(c, mx, my) then return c end end
    return nil, Theme.hit(self.backRect, mx, my)
end

function BestiaryState:mousemoved(x, y)
    local c, back = self:cellAt(x, y)
    self.hoverTick(c and c.id or (back and "back") or nil)
end

function BestiaryState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local c, back = self:cellAt(x, y)
    if c then
        self.focus:setById(c.id)
        self:choose(c, true)
    elseif back then
        self:goBack()
    end
end

function BestiaryState:keypressed(key)
    if key == "escape" or key == "b" then return self:goBack() end
    if self.focus:keypressed(key) then
        local cur = self.focus:current()
        for _, c in ipairs(self.cells) do
            if cur and c.id == cur.id then self:choose(c, true) end
        end
    end
end

return BestiaryState
