-- The hero creator: the player's own champion (owner, 2026-12-25). Name,
-- class, male or female, one of three looks, hair length and shade, and one
-- ability for each key. The choices are data/hero_creator.lua, the hero is
-- kept by systems/custom_hero.lua.
--
-- Ways in:
--   the Victory scroll, once, after the faction's map 3 is won
--     (systems/battle_results.lua); Later goes on where the button led
--   the camp's champion screen, whenever the player likes: the last card, or
--     Remake with their own champion selected (states/hero_select.lua)
-- Saving opens the champion screen on the new hero.
-- Laid out at 1280 x 720.

local CreatorState = {}
CreatorState.__index = CreatorState

local Gamestate = require 'libs.hump.gamestate'
local Theme = require 'systems.theme'
local FactionArt = require 'data.faction_art'
local Creator = require 'data.hero_creator'
local Custom = require 'systems.custom_hero'
local Hero = require 'systems.hero'
local Stats = require 'systems.stats'
local Focus = require 'systems.focus'
local Input = require 'systems.input'
local Sfx = require 'systems.sfx'

local LEFT = { x = 40, y = 116, width = 340, height = 504 }
local RIGHT = { x = 396, y = 116, width = 844, height = 504 }
local IN = RIGHT.x + 24                 -- content left edge and width
local INNER = RIGHT.width - 48
local GLASS = { 30 / 255, 22 / 255, 16 / 255, 0.84 }
local BODY = Theme.hex("#D6C4A4")
local COLS = 3
local COL_W = (INNER - 16 * (COLS - 1)) / COLS
local OPTION_H, OPTION_GAP = 34, 6

-- opts: faction (id), later (function: where Later leads; without it the
-- screen came from the camp and Back returns to the champion screen)
function CreatorState.new(opts)
    local self = setmetatable({}, CreatorState)
    self.opts = opts or {}
    self.faction = self.opts.faction or "radiant"
    self.focus = Focus.new()
    self.hoverTick = Sfx.hoverTracker()
    self.t = 0
    self.error = nil
    return self
end

function CreatorState:init()
    self.background = Theme.image("sprites/ui/backgrounds/faction_select.jpg")
        or Theme.image("assets/backgrounds/hub_background.png")
    local p = require('systems.save').getCurrentProfile()
    local old = p and p.customHero
    if Custom.build(old) and old.faction == self.faction then
        self.remake = true
        self.spec = {
            name = old.name, faction = old.faction, class = old.class, sex = old.sex, look = old.look,
            hair = old.hair, shade = old.shade, abilities = { old.abilities[1], old.abilities[2], old.abilities[3] },
        }
    else
        local class
        for _, c in ipairs(Creator.classes) do
            if not class and Custom.looks(self.faction, c) then class = c end
        end
        self.spec = { faction = self.faction, class = class or "tank", sex = "m", look = 1, hair = "med", shade = "medium",
            abilities = {} }
        self.spec.name = self:suggestName()
        self:firstAbilities()
    end
    self:layout()
    self.focus:setById("name")
end

function CreatorState:enter()
    Custom.seen()
    self.keyRepeat = love.keyboard.hasKeyRepeat()
    love.keyboard.setKeyRepeat(true)
    if love.keyboard.setTextInput then love.keyboard.setTextInput(true) end
end

function CreatorState:leave()
    love.keyboard.setKeyRepeat(self.keyRepeat or false)
end

function CreatorState:update(dt)
    self.t = self.t + dt
end

function CreatorState:resize() self:layout() end

function CreatorState:firstAbilities()
    for slot = 1, 3 do
        local o = Custom.options(self.spec.class, slot)[1]
        self.spec.abilities[slot] = o and o.id
    end
end

function CreatorState:suggestName()
    local list = Creator.names[self.spec.sex]
    local pick
    for _ = 1, 8 do
        pick = list[love.math.random(#list)]
        if pick ~= self.spec.name then break end
    end
    self.suggested = pick
    return pick
end

------------------------------------------------------------------------
-- Layout
------------------------------------------------------------------------

-- A row of equal chips from x, `width` wide; each { value, name }
function CreatorState:chipRow(kind, list, x, y, width, h)
    local gap = 6
    local w = (width - gap * (#list - 1)) / #list
    for i, c in ipairs(list) do
        self.chips[#self.chips + 1] = {
            id = kind .. ":" .. tostring(c.value), kind = kind, value = c.value, name = c.name, disabled = c.disabled,
            x = x + (i - 1) * (w + gap), y = y, width = w, height = h, radius = 12,
            activate = function() self:choose(kind, c.value) end,
        }
    end
end

local function named(list)
    local out = {}
    for i, c in ipairs(list) do out[i] = { value = c.id, name = c.name } end
    return out
end

function CreatorState:layout()
    local spec, y = self.spec, RIGHT.y
    self.chips, self.labels = {}, {}
    local function label(text, x, ly) self.labels[#self.labels + 1] = { text, x, ly } end

    self.field = { id = "name", x = IN, y = y + 36, width = 256, height = 40, radius = 12,
        activate = function() self.focus:setById("class:" .. spec.class) end }
    self.dice = { id = "dice", x = IN + 262, y = y + 36, width = 40, height = 40, radius = 12,
        activate = function() self:rollName() end }
    label("Name", IN, y + 16)

    local cx = IN + 326
    local classes, ready = {}, {}
    for i, c in ipairs(Creator.classes) do
        local open = Custom.looks(self.faction, c) ~= nil
        classes[i] = { value = c, name = Stats.classes[c].name, disabled = not open }
        if open then ready[#ready + 1] = Stats.classes[c].name end
    end
    label("Class", cx, y + 16)
    self.classNote = #ready < #classes and ("Only " .. table.concat(ready, " and ") .. " is ready so far.") or nil
    self:chipRow("class", classes, cx, y + 36, IN + INNER - cx, 40)

    label("Male or female", IN, y + 88)
    self:chipRow("sex", named(Creator.sexes), IN, y + 106, 196, 34)
    local looks = {}
    for i, name in ipairs(Custom.looks(self.faction, spec.class) or {}) do looks[i] = { value = i, name = name } end
    label("Look", IN + 220, y + 88)
    self:chipRow("look", looks, IN + 220, y + 106, INNER - 220, 34)
    local half = (INNER - 24) / 2
    label("Hair length", IN, y + 152)
    self:chipRow("hair", named(Creator.hair), IN, y + 170, half, 34)
    label("Hair shade", IN + half + 24, y + 152)
    self:chipRow("shade", named(Creator.shades), IN + half + 24, y + 170, half, 34)

    -- Abilities: a column for each key, one pick in each
    self.columns, self.options = {}, {}
    local top = y + 244
    for slot = 1, COLS do
        local col = { x = IN + (slot - 1) * (COL_W + 16), y = top, width = COL_W, options = {} }
        for i, a in ipairs(Custom.options(spec.class, slot, spec.sex)) do
            local o = { id = "ability:" .. slot .. ":" .. a.id, slot = slot, ability = a,
                x = col.x, y = top + (i - 1) * (OPTION_H + OPTION_GAP), width = COL_W, height = OPTION_H, radius = 10,
                activate = function() self:choose("ability", a.id, slot) end }
            col.options[i] = o
            self.options[#self.options + 1] = o
        end
        col.textY = top + #col.options * (OPTION_H + OPTION_GAP) + 5
        self.columns[slot] = col
    end

    self.goRect = { id = "save", x = (Theme.DESIGN_W - 440) / 2, y = 634, width = 440, height = 52,
        activate = function() self:save() end }
    self.backRect = { id = "back", x = 40, y = 30, width = self.opts.later and 104 or 136, height = 44,
        activate = function() self:goBack() end }

    local items = { self.field, self.dice }
    for _, c in ipairs(self.chips) do items[#items + 1] = c end
    for _, o in ipairs(self.options) do items[#items + 1] = o end
    items[#items + 1] = self.goRect
    items[#items + 1] = self.backRect
    self.focus:setItems(items)
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

function CreatorState:chosen(kind, value, slot)
    if kind == "ability" then return self.spec.abilities[slot] == value end
    return self.spec[kind] == value
end

function CreatorState:choose(kind, value, slot)
    if self:chosen(kind, value, slot) then return end
    Sfx.play("select")
    if kind == "ability" then
        self.spec.abilities[slot] = value
        return
    end
    self.spec[kind] = value
    if kind == "class" then
        self.spec.look = 1
        self:firstAbilities()
    elseif kind == "sex" and self.spec.name == self.suggested then
        self.spec.name = self:suggestName()   -- a suggested name follows; a typed one stays
    end
    if kind == "class" or kind == "sex" then self:layout() end
end

function CreatorState:rollName()
    Sfx.play("select")
    self.spec.name = self:suggestName()
    self.error = nil
end

-- Back to the champion screen, on this champion
local function championScreen(self, hero)
    local hs = require('states.hero_select').new()
    local p = require('systems.save').getCurrentProfile()
    hs:setup(self.faction, hero or (p and p.selectedHero), "change")
    Gamestate.switch(hs)
end

function CreatorState:save()
    if Custom.cleanName(self.spec.name) == "" then
        Sfx.play("error")
        self.error = "Your champion needs a name."
        self.focus:setById("name")
        return
    end
    if not Custom.save(self.spec) then
        Sfx.play("error")
        self.error = "Your champion could not be saved."
        return
    end
    Sfx.play("click")
    championScreen(self, Custom.ID)
end

function CreatorState:goBack()
    Sfx.play("back")
    if self.opts.later then return self.opts.later() end
    championScreen(self, self.remake and Custom.ID or nil)
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

function CreatorState:accent()
    return Theme.factionColors[self.faction] or Theme.colors.goldLight
end

local function dice(cx, cy, color)
    Theme.setColor(color)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", cx - 8, cy - 8, 16, 16, 3, 3)
    love.graphics.setLineWidth(1)
    for _, p in ipairs({ { -3.5, -3.5 }, { 3.5, 3.5 }, { 3.5, -3.5 }, { -3.5, 3.5 } }) do
        love.graphics.circle("fill", cx + p[1], cy + p[2], 1.4, 10)
    end
end

-- The largest of the sizes that lets the text fit the width
local function fit(face, text, width, size, least)
    while size > least and Theme.font(face, size):getWidth(text) > width do size = size - 1 end
    return Theme.font(face, size)
end

-- The hero as it stands on the map (walking, turning) and in a boss fight
-- (swinging), from the game's own sheets with the chosen hair shade
function CreatorState:drawFigures(x, y, w, h)
    local still = Theme.reduceMotion()
    local t = still and 0 or self.t
    local spec = { figure = Custom.figure(self.spec), shade = self.spec.shade }
    Theme.solid(x, y, w, h, 14, { 0.36, 0.42, 0.24, 0.55 })
    Theme.outline(x, y, w, h, 14, { 0.94, 0.82, 0.48, 0.25 }, 1)
    local function figure(sheet, row, col, cx, height)
        if not sheet then return end
        local s = height / sheet.meta.figureH
        love.graphics.setColor(0, 0, 0, 0.3)
        love.graphics.ellipse("fill", cx + 2, y + h - 12, height * 0.3, height * 0.09, 24)
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(sheet.image, sheet.quads[row][col], cx, y + h - 12, 0, s, s, sheet.meta.footX, sheet.meta.footY)
    end
    local order = { 1, 2, 4, 3 }      -- down, right, up, left
    local row = order[math.floor(t / 1.7) % 4 + 1]
    local step = Hero.WALK_CYCLE[math.floor(t / Hero.FRAME_TIME) % #Hero.WALK_CYCLE + 1]
    figure(Hero.sheet(spec), row, still and 2 or step, x + w * 0.25, h - 46)
    local swing = Hero.attackSheet(spec, true)
    local beat = t % 2.4
    local col = beat < 1.4 and 0 or beat < 1.75 and 1 or beat < 1.95 and 2 or 3
    if col == 0 or not swing then
        figure(Hero.sheet(spec, true), 1, 2, x + w * 0.66, h - 24)
    else
        figure(swing, 1, col, x + w * 0.66, h - 24)
    end
end

function CreatorState:drawHero()
    local r, accent = LEFT, self:accent()
    Theme.glass(r.x, r.y, r.width, r.height, 20, { fill = GLASS })
    local x, y, w, h = r.x + 16, r.y + 16, r.width - 32, 262
    local pts = Theme.archPoints(x, y, w, h, 14)
    Theme.withMask(function() love.graphics.polygon("fill", pts) end, function()
        love.graphics.setColor(0, 0, 0, 0.4)
        love.graphics.rectangle("fill", x, y, w, h)
        local img = Theme.image(Custom.portrait(self.spec))
        if img then Theme.drawCover(img, x, y, w, h, 0.5, 0.12) end
    end)
    Theme.setColor(accent)
    love.graphics.setLineWidth(1.5)
    love.graphics.polygon("line", pts)
    love.graphics.setLineWidth(1)

    local cx = r.x + r.width / 2
    local name = Custom.cleanName(self.spec.name)
    if name ~= "" then
        Theme.printShadowed(name, cx, r.y + 283, fit("caps", name, w, 22, 14), Theme.hex("#FBE7A6"), "center")
    end
    Theme.setColor(Theme.colors.textMuted)
    Theme.print(Custom.looks(self.faction, self.spec.class)[self.spec.look] .. " · " .. Stats.classes[self.spec.class].name,
        cx, r.y + 311, Theme.font("italic", 15), "center")
    self:drawFigures(x, r.y + 338, w, 150)
end

function CreatorState:drawChip(c, mx, my, accent)
    local on, hover = self:chosen(c.kind, c.value), Theme.hit(c, mx, my) and not c.disabled
    if c.disabled then
        Theme.solid(c.x, c.y, c.width, c.height, c.radius, { 0.08, 0.055, 0.035, 0.3 })
        Theme.outline(c.x, c.y, c.width, c.height, c.radius, { 0.83, 0.67, 0.31, 0.16 }, 1)
    else
        Theme.solid(c.x, c.y, c.width, c.height, c.radius, on and { accent[1], accent[2], accent[3], 0.24 } or { 0.08, 0.055, 0.035, 0.5 })
        Theme.outline(c.x, c.y, c.width, c.height, c.radius, on and accent or { 0.83, 0.67, 0.31, hover and 0.7 or 0.35 }, on and 1.8 or 1)
    end
    local font = fit("body", c.name, c.width - 12, 16, 11)
    Theme.setColor((on or hover) and Theme.colors.textBright or Theme.colors.textMuted, c.disabled and 0.55 or 1)
    Theme.print(c.name, c.x + c.width / 2, c.y + (c.height - font:getHeight()) / 2, font, "center")
end

function CreatorState:drawName(mx, my)
    local f = self.field
    local focused = self.focus:current() == f
    Theme.solid(f.x, f.y, f.width, f.height, 12, Theme.hex("#FFFBF0"))
    Theme.outline(f.x, f.y, f.width, f.height, 12, Theme.hex("#8A6A32"), 1.5)
    local font = Theme.font("body", 18)
    local ty = f.y + (f.height - font:getHeight()) / 2
    if self.spec.name == "" then
        Theme.setColor(Theme.colors.inkMuted, 0.7)
        Theme.print("Your champion's name", f.x + 14, ty, Theme.font("italic", 18))
    end
    Theme.setColor(Theme.colors.ink)
    local tw = Theme.print(self.spec.name, f.x + 14, ty, font)
    if focused and (Theme.reduceMotion() or (self.t % 1) < 0.6) then
        love.graphics.setColor(0.16, 0.12, 0.07, 1)
        love.graphics.rectangle("fill", f.x + 15 + tw, f.y + 10, 1.5, f.height - 20)
    end
    Theme.setColor(Theme.colors.inkMuted, 0.8)
    Theme.print(#self.spec.name .. " / " .. Creator.MAX_NAME, f.x + f.width - 12, ty + 3, Theme.font("body", 13), "right")

    local d = self.dice
    local hover = Theme.hit(d, mx, my)
    Theme.solid(d.x, d.y, d.width, d.height, 12, { 0.08, 0.055, 0.035, 0.5 })
    Theme.outline(d.x, d.y, d.width, d.height, 12, { 0.83, 0.67, 0.31, hover and 0.8 or 0.45 }, 1)
    dice(d.x + d.width / 2, d.y + d.height / 2, hover and Theme.colors.textBright or Theme.colors.goldLight)
end

-- The option whose text a column shows: the one under the mouse, else the one
-- the keys are on, else the pick
function CreatorState:shown(col, mx, my)
    local cur, pick = self.focus:current(), nil
    for _, o in ipairs(col.options) do
        if Theme.hit(o, mx, my) then return o end
        if self:chosen("ability", o.ability.id, o.slot) then pick = o end
    end
    if Input.lastDevice ~= "mouse" then
        for _, o in ipairs(col.options) do if o == cur then return o end end
    end
    return pick or col.options[1]
end

function CreatorState:drawAbilities(mx, my, accent)
    local font, small = Theme.font("body", 15), Theme.font("italic", 13)
    for slot, col in ipairs(self.columns) do
        Theme.keycap(Input.label("ability" .. slot), col.x, col.y - 27, { size = 11, height = 20, minWidth = 20 })
        Theme.setColor(Theme.colors.gold)
        Theme.printTracked("CHOOSE ONE", col.x + 30, col.y - 24, Theme.font("caps", 11), 1.8)
        for _, o in ipairs(col.options) do
            local on, hover = self:chosen("ability", o.ability.id, slot), Theme.hit(o, mx, my)
            Theme.solid(o.x, o.y, o.width, o.height, 10, on and { accent[1], accent[2], accent[3], 0.24 } or { 0.08, 0.055, 0.035, 0.5 })
            Theme.outline(o.x, o.y, o.width, o.height, 10, on and accent or { 0.83, 0.67, 0.31, hover and 0.7 or 0.3 }, on and 1.8 or 1)
            Theme.setColor((on or hover) and Theme.colors.textBright or Theme.colors.textMuted)
            Theme.print(o.ability.name, o.x + 12, o.y + (o.height - font:getHeight()) / 2, font)
            Theme.setColor(Theme.colors.textMuted)
            Theme.print(o.ability.cooldown .. "s", o.x + o.width - 12, o.y + (o.height - small:getHeight()) / 2, small, "right")
        end
        local a = self:shown(col, mx, my)
        if a then
            Theme.setColor(BODY)
            local lines = Theme.wrap(a.ability.description, Theme.font("italic", 14), col.width)
            Theme.printLines(lines, col.x, col.textY, Theme.font("italic", 14),
                { size = 14, pitch = 17, maxLines = 5, room = RIGHT.y + RIGHT.height - 12 - col.textY, width = col.width })
        end
    end
end

function CreatorState:draw()
    Theme.background(self.background, {
        stops = { { 0.055, 0.04, 0.03, 0.8 }, { 0.055, 0.04, 0.03, 0.9 } },
    })
    local mx, my = Theme.toDesign(love.mouse.getPosition())
    Theme.pushDesign()
    local accent = self:accent()

    Theme.backButton(self.backRect, self.opts.later and "Later" or "Champions", Theme.hit(self.backRect, mx, my))
    local title = FactionArt.title(require('utils.selection').resolveFaction(self.faction))
    Theme.header(Theme.DESIGN_W / 2, (title and (title .. " · ") or "") .. "Your Own Champion",
        self.remake and "Remake Your Champion" or "Create Your Champion")

    self:drawHero()
    Theme.glass(RIGHT.x, RIGHT.y, RIGHT.width, RIGHT.height, 20, { fill = GLASS })
    for _, l in ipairs(self.labels) do
        Theme.setColor(Theme.colors.gold)
        Theme.printTracked(l[1]:upper(), l[2], l[3], Theme.font("caps", 11), 1.8)
    end
    if self.classNote then
        Theme.setColor(Theme.colors.textMuted)
        Theme.print(self.classNote, IN + INNER, RIGHT.y + 12, Theme.font("italic", 14), "right")
    end
    self:drawName(mx, my)
    for _, c in ipairs(self.chips) do self:drawChip(c, mx, my, accent) end
    self:drawAbilities(mx, my, accent)

    Theme.giltButton(self.goRect, self.remake and "Save Champion" or "Create Champion",
        { size = 16, hover = Theme.hit(self.goRect, mx, my) })
    if self.focus:current() == self.field then
        Theme.focusRing(self.field, 12)
    else
        self.focus:draw()
    end

    local note = self.error or (self.opts.later and "You can also do this later: the camp's champion screen."
        or "On the map and in boss fights every hero wears medium hair; the portrait shows the length.")
    Theme.setColor(self.error and Theme.hex("#FF9E8E") or Theme.colors.textMuted)
    Theme.print(note, Theme.DESIGN_W / 2, 696, Theme.font("italic", 14), "center")

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input. The name takes letters only while the keys are on it.
------------------------------------------------------------------------

function CreatorState:textinput(text)
    if self.focus:current() ~= self.field then return end
    for ch in text:gmatch(".") do
        local name = self.spec.name
        if #name < Creator.MAX_NAME and ch:match("^[%a%d '%-]$")
            and not (ch == " " and (name == "" or name:sub(-1) == " ")) then
            self.spec.name = name .. ch
            self.error = nil
        end
    end
end

function CreatorState:itemAt(x, y)
    local mx, my = Theme.toDesign(x, y)
    for _, it in ipairs(self.focus.items) do
        if not it.disabled and Theme.hit(it, mx, my) then return it end
    end
end

function CreatorState:mousemoved(x, y, dx, dy)
    if dx == 0 and dy == 0 then return end
    local it = self:itemAt(x, y)
    self.hoverTick(it and it.id ~= "name" and it.id or nil)
end

function CreatorState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local it = self:itemAt(x, y)
    if not it then return end
    self.focus:setById(it.id)
    if it ~= self.field then it.activate() end
end

function CreatorState:keypressed(key)
    if key == "escape" then return self:goBack() end
    if key == "backspace" and self.focus:current() == self.field then
        self.spec.name = self.spec.name:sub(1, -2)
        self.error = nil
        return
    end
    self.focus:keypressed(key)
end

return CreatorState
