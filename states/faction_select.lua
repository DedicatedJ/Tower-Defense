-- Faction select: three faction cards side by side, each with its towers
-- and hero portraits. Picking a faction (and a portrait to start on), then
-- "Choose Champion", opens states/hero_select.lua, which shows the heroes
-- in full and saves the choice.

local FactionSelectState = {}
FactionSelectState.__index = FactionSelectState

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'
local Factions = require 'data.factions'
local FactionArt = require 'data.faction_art'
local Error = require 'utils.error'
local Theme = require 'systems.theme'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'

-- Layout is designed at 1280 x 720 and scaled to the window by
-- Theme.pushDesign / Theme.toDesign (grows on big windows too).
local DESIGN_W = Theme.DESIGN_W
-- Bottom corner radius of the arched hero portraits (drawing and focus ring)
local PORTRAIT_ARCH = 12
local CARD = { top = 0, width = 340, gap = 32, pad = 20, portraitW = 136, portraitH = 108, nameH = 26 }

function FactionSelectState.new()
    local self = setmetatable({}, FactionSelectState)
    self.timer = Timer.new()
    self.factions = {}
    self.selectedIndex = 1
    self.heroIndex = {}
    self.focus = Focus.new()
    self.hoverTick = Sfx.hoverTracker()
    return self
end

function FactionSelectState:init()
    self.background = Theme.image("sprites/ui/backgrounds/faction_select.jpg")

    self.factions = {}
    for _, id in ipairs(FactionArt.order) do
        local data = Factions[id]
        if data then
            table.insert(self.factions, {
                id = id,
                name = data.name,
                description = data.description,
                color = data.color,
                heroes = data.heroes or {},
                towers = data.towers or {},
                art = FactionArt.factions[id],
            })
        end
    end
    for i = 1, #self.factions do self.heroIndex[i] = 1 end
end

function FactionSelectState:enter()
    -- Start on the saved choice when there is one
    -- (or on what the champion screen passed back)
    local profile = self.preset and { selectedFaction = self.preset.faction, selectedHero = self.preset.hero } or require('systems.save').getCurrentProfile()
    if profile and profile.selectedFaction then
        for i, f in ipairs(self.factions) do
            if f.id == profile.selectedFaction then
                self.selectedIndex = i
                for h, hero in ipairs(f.heroes) do
                    if hero.id == (require("data.heroes").legacy[profile.selectedHero] or profile.selectedHero) then self.heroIndex[i] = h end
                end
            end
        end
    end
    self:layout()
    self.focus:setById("hero:" .. self.selectedIndex .. ":" .. (self.heroIndex[self.selectedIndex] or 1))
end

function FactionSelectState:update(dt)
    self.timer:update(dt)
end

------------------------------------------------------------------------
-- Layout (design coordinates)
------------------------------------------------------------------------

-- The towers this faction builds in battle (systems/tower.lua), cheapest first
local function towerLine(faction)
    local ok, set = pcall(function() return require('states.game').towersFor(faction.id) end)
    local list = {}
    for id, t in pairs(ok and set or {}) do list[#list + 1] = { id = id, name = t.name or id, cost = t.cost or 0 } end
    table.sort(list, function(a, b)
        if a.cost ~= b.cost then return a.cost < b.cost end
        return a.id < b.id
    end)
    local parts = {}
    for _, t in ipairs(list) do parts[#parts + 1] = (t.name:gsub("%s+Tower$", "")) end
    return parts
end

-- Damage trait, from the towers' real shots (docs/DESIGN.md, damage types):
-- a faction whose every tower deals magic damage is labelled, since Warded
-- foes resist all of it and Armored foes none. Nil for a mixed faction.
local function traitLine(faction)
    local ok, set = pcall(function() return require('states.game').towersFor(faction.id) end)
    local Enemy = require 'systems.enemy'
    local n = 0
    for _, t in pairs(ok and set or {}) do
        if Enemy.damageKind(t.projectileType) ~= "magic" then return nil end
        n = n + 1
    end
    if n == 0 then return nil end
    return "All magic: easy on Armored foes, hard on Warded"
end
FactionSelectState.traitLine = traitLine

-- Wrap whole names only, so "Holy Guardian" never splits across lines
local function wrapNames(names, font, width)
    local lines, cur = {}, nil
    for _, n in ipairs(names) do
        local try = cur and (cur .. " · " .. n) or n
        if cur and font:getWidth(try) > width then
            lines[#lines + 1] = cur
            cur = n
        else
            cur = try
        end
    end
    if cur then lines[#lines + 1] = cur end
    return lines
end

function FactionSelectState:layout()
    local inner = CARD.width - CARD.pad * 2
    local blurbFont, towerFont = Theme.font("italic", 15), Theme.font("body", 14)

    -- Equal card heights: size to the longest blurb and tower list
    local blurbLines, towerLines, traitLines = 1, 1, 0
    local traitFont = Theme.font("italic", 14)
    for _, f in ipairs(self.factions) do
        f.blurbLines = Theme.wrap(f.art.blurb, blurbFont, inner)
        f.towerLines = wrapNames(towerLine(f), towerFont, inner)
        local trait = traitLine(f)
        f.traitLines = trait and Theme.wrap(trait, traitFont, inner) or {}
        blurbLines = math.max(blurbLines, #f.blurbLines)
        towerLines = math.max(towerLines, #f.towerLines)
        traitLines = math.max(traitLines, #f.traitLines)
    end
    self.blurbLH, self.towerLH = 20, 18
    local cardH = 20 + 46 + 8 + 24 + 4 + blurbLines * self.blurbLH + 10 + towerLines * self.towerLH
        + (traitLines > 0 and 4 + traitLines * self.towerLH or 0)
        + 16 + CARD.portraitH + CARD.nameH + 18

    local totalW = #self.factions * CARD.width + (#self.factions - 1) * CARD.gap
    local x0 = (DESIGN_W - totalW) / 2
    local headerBottom, footerTop = 112, 596
    local top = headerBottom + (footerTop - headerBottom - cardH) / 2

    for i, f in ipairs(self.factions) do
        f.rect = { x = x0 + (i - 1) * (CARD.width + CARD.gap), y = top, width = CARD.width, height = cardH }
        -- hero portraits, centered as a group at the card bottom
        local n = math.max(1, #f.heroes)
        local gap = 12
        local groupW = n * CARD.portraitW + (n - 1) * gap
        local px = f.rect.x + (CARD.width - groupW) / 2
        local py = f.rect.y + cardH - 18 - CARD.portraitH - CARD.nameH
        f.heroRects = {}
        for h = 1, #f.heroes do
            f.heroRects[h] = { x = px + (h - 1) * (CARD.portraitW + gap), y = py,
                width = CARD.portraitW, height = CARD.portraitH + CARD.nameH }
        end
    end

    self.backRect = { x = 40, y = 30, width = 104, height = 44 }

    local btnFont = Theme.font("caps", 15)
    local btnW = Theme.trackedWidth("CHOOSE CHAMPION", btnFont, 1.8) + 68
    self.marchRect = { x = (DESIGN_W - btnW) / 2, y = 644, width = btnW, height = 52 }

    -- Keyboard / pad focus: every hero portrait (moving onto one picks it),
    -- March to War and Back.
    local items = {}
    for i, f in ipairs(self.factions) do
        for h, hr in ipairs(f.heroRects) do
            items[#items + 1] = { id = "hero:" .. i .. ":" .. h, faction = i, hero = h, arch = PORTRAIT_ARCH,
                x = hr.x, y = hr.y, width = hr.width, height = hr.height,
                activate = function()
                    self:pickHero(i, h)
                    self.focus:setById("march")
                end }
        end
    end
    local m, b = self.marchRect, self.backRect
    items[#items + 1] = { id = "march", x = m.x, y = m.y, width = m.width, height = m.height,
        activate = function() Sfx.play("click"); self:confirm() end }
    items[#items + 1] = { id = "back", x = b.x, y = b.y, width = b.width, height = b.height,
        activate = function() Sfx.play("back"); self:goBack() end }
    self.focus:setItems(items)
end

function FactionSelectState:pickHero(i, h)
    if self.selectedIndex ~= i or self.heroIndex[i] ~= h then Sfx.play("select") end
    self.selectedIndex = i
    self.heroIndex[i] = h
end

function FactionSelectState:resize()
    self:layout()
end

function FactionSelectState:toDesign(x, y)
    return Theme.toDesign(x, y)
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

local archPoints = Theme.archPoints

function FactionSelectState:drawHero(f, h, rect, cardSelected, hover)
    local hero = f.heroes[h]
    local accent = Theme.factionColors[f.id] or Theme.colors.goldLight
    local on = cardSelected and self.heroIndex[self.selectedIndex] == h
    local pts = archPoints(rect.x, rect.y, rect.width, rect.height, PORTRAIT_ARCH)

    if on then
        love.graphics.setColor(accent[1], accent[2], accent[3], 0.35)
        love.graphics.setLineWidth(8)
        love.graphics.polygon("line", pts)
    end

    Theme.withMask(function() love.graphics.polygon("fill", pts) end, function()
        love.graphics.setColor(0, 0, 0, 0.35)
        love.graphics.rectangle("fill", rect.x, rect.y, rect.width, rect.height)
        local img = Theme.image(FactionArt.portrait(hero))
        if img then
            Theme.drawCover(img, rect.x, rect.y, rect.width, CARD.portraitH, 0.5, 0.12)
        else
            Theme.shield(rect.x + rect.width / 2, rect.y + CARD.portraitH / 2 + 6, 46, f.art.sigil, accent)
        end
        love.graphics.setColor(0.08, 0.05, 0.03, 0.85)
        love.graphics.rectangle("fill", rect.x, rect.y + CARD.portraitH, rect.width, CARD.nameH)
        if hover and not on then
            love.graphics.setColor(1, 0.95, 0.8, 0.08)
            love.graphics.rectangle("fill", rect.x, rect.y, rect.width, rect.height)
        end
    end)

    if on then
        Theme.setColor(accent)
        love.graphics.setLineWidth(2)
    else
        love.graphics.setColor(0.83, 0.67, 0.31, 0.35)
        love.graphics.setLineWidth(1)
    end
    love.graphics.polygon("line", pts)
    love.graphics.setLineWidth(1)

    local font = Theme.font("capsSemi", 12)
    Theme.setColor(Theme.colors.textBright)
    Theme.printTracked(hero.name:upper(), rect.x + rect.width / 2,
        rect.y + CARD.portraitH + (CARD.nameH - font:getHeight()) / 2, font, 0.5, "center")
end

function FactionSelectState:drawCard(i, f, hoverX, hoverY)
    local r = f.rect
    local selected = i == self.selectedIndex
    local accent = Theme.factionColors[f.id] or Theme.colors.goldLight
    local cardHover = Theme.hit(r, hoverX, hoverY)

    if selected then
        Theme.shadow(r.x, r.y, r.width, r.height, 20, { alpha = 0.5, spread = 18, offsetY = 12 })
        love.graphics.setColor(accent[1], accent[2], accent[3], 0.13)
        love.graphics.setLineWidth(5)
        love.graphics.rectangle("line", r.x - 2.5, r.y - 2.5, r.width + 5, r.height + 5, 22, 22, 32)
        love.graphics.setLineWidth(1)
    else
        Theme.shadow(r.x, r.y, r.width, r.height, 20, { alpha = 0.35, spread = 14, offsetY = 10 })
    end
    Theme.solid(r.x, r.y, r.width, r.height, 20, { 30 / 255, 22 / 255, 16 / 255, 0.8 })
    if selected then
        Theme.outline(r.x, r.y, r.width, r.height, 20, accent, 1.5)
    else
        Theme.outline(r.x, r.y, r.width, r.height, 20, { 0.83, 0.67, 0.31, 0.28 }, 1)
    end

    local cx = r.x + r.width / 2
    local y = r.y + 20
    Theme.shield(cx, y + 23, 40, f.art.sigil, accent)
    y = y + 46 + 8

    Theme.setColor(accent)
    Theme.printTracked(f.art.title:upper(), cx, y, Theme.font("caps", 17), 1, "center")
    y = y + 24 + 4

    local blurbFont = Theme.font("italic", 15)
    Theme.setColor(Theme.hex("#D6C4A4"))
    for _, line in ipairs(f.blurbLines) do
        Theme.print(line, cx, y, blurbFont, "center")
        y = y + self.blurbLH
    end
    y = y + 10

    local towerFont = Theme.font("body", 14)
    Theme.setColor(Theme.hex("#BBA888"))
    for _, line in ipairs(f.towerLines) do
        Theme.print(line, cx, y, towerFont, "center")
        y = y + self.towerLH
    end
    if #f.traitLines > 0 then
        y = y + 4
        Theme.setColor(accent)
        for _, line in ipairs(f.traitLines) do
            Theme.print(line, cx, y, Theme.font("italic", 14), "center")
            y = y + self.towerLH
        end
    end

    for h, hr in ipairs(f.heroRects) do
        self:drawHero(f, h, hr, selected, Theme.hit(hr, hoverX, hoverY))
    end

    -- Dim the cards that are not chosen
    if not selected then
        Theme.solid(r.x, r.y, r.width, r.height, 20, { 0.05, 0.03, 0.02, cardHover and 0.12 or 0.3 })
    end
end

function FactionSelectState:draw()
    Theme.background(self.background, {
        stops = { { 0.055, 0.04, 0.03, 0.74 }, { 0.055, 0.04, 0.03, 0.86 } },
    })

    local mx, my = self:toDesign(love.mouse.getPosition())
    Theme.pushDesign()

    -- Back
    Theme.backButton(self.backRect, "Menu", Theme.hit(self.backRect, mx, my))

    -- Header
    local cx = DESIGN_W / 2
    Theme.header(cx, "New Campaign", "Choose Your Allegiance")

    -- Cards
    for i, f in ipairs(self.factions) do
        self:drawCard(i, f, mx, my)
    end

    -- Champion line
    local f = self.factions[self.selectedIndex]
    local hero = f and f.heroes[self.heroIndex[self.selectedIndex]]
    if hero then
        local lead, name = "Your champion: ", hero.name .. " of the " .. f.art.title
        local leadFont, nameFont = Theme.font("italic", 16), Theme.font("capsSemi", 15)
        local w = leadFont:getWidth(lead) + nameFont:getWidth(name)
        local x = cx - w / 2
        Theme.setColor(Theme.hex("#D6C4A4"))
        Theme.print(lead, x, 610, leadFont)
        Theme.setColor(Theme.colors.textBright)
        Theme.print(name, x + leadFont:getWidth(lead), 612, nameFont)
    end

    -- March to War, with ornament lines on both sides
    local m = self.marchRect
    local marchHover = Theme.hit(m, mx, my)
    Theme.giltButton(m, "", { hover = marchHover })
    local font = Theme.font("caps", 15)
    Theme.setColor(Theme.colors.inkButton)
    Theme.printTracked("CHOOSE CHAMPION", m.x + m.width / 2, m.y + (m.height - font:getHeight()) / 2, font, 1.8, "center")

    local midY = m.y + m.height / 2
    Theme.setColor(Theme.colors.gold)
    love.graphics.line(m.x - 128, midY, m.x - 32, midY)
    love.graphics.line(m.x + m.width + 32, midY, m.x + m.width + 128, midY)
    Theme.diamond(m.x - 24, midY, 6, Theme.colors.gold)
    Theme.diamond(m.x + m.width + 24, midY, 6, Theme.colors.gold)

    self.focus:draw()

    love.graphics.pop()
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function FactionSelectState:mousemoved(x, y)
    local mx, my = self:toDesign(x, y)
    local id
    for _, it in ipairs(self.focus.items) do
        if Theme.hit(it, mx, my) then id = it.id end
    end
    self.hoverTick(id)
    if id then self.focus:hover(id) end
end

function FactionSelectState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local mx, my = self:toDesign(x, y)

    if Theme.hit(self.backRect, mx, my) then
        Sfx.play("back")
        self:goBack()
        return
    end
    if Theme.hit(self.marchRect, mx, my) then
        Sfx.play("click")
        self:confirm()
        return
    end
    for i, f in ipairs(self.factions) do
        for h, hr in ipairs(f.heroRects) do
            if Theme.hit(hr, mx, my) then
                self:pickHero(i, h)
                return
            end
        end
        if Theme.hit(f.rect, mx, my) then
            if self.selectedIndex ~= i then Sfx.play("select") end
            self.selectedIndex = i
            self.focus:setById("hero:" .. i .. ":" .. (self.heroIndex[i] or 1))
            return
        end
    end
end

function FactionSelectState:keypressed(key)
    if key == "escape" then
        Sfx.play("back")
        self:goBack()
        return
    end
    if key == "space" then
        Sfx.play("click")
        self:confirm()
        return
    end
    self.focus:keypressed(key)
    -- Moving the focus onto a portrait picks that faction and hero
    local cur = self.focus:current()
    if cur and cur.faction and key ~= "return" and key ~= "kpenter" then
        self:pickHero(cur.faction, cur.hero)
    end
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

function FactionSelectState:confirm()
    local f = self.factions[self.selectedIndex]
    if not f then return end
    local hero = f.heroes[self.heroIndex[self.selectedIndex]]
    if not hero then
        Error.show("This faction has no heroes yet")
        return
    end

    -- Full details and the final pick on the champion screen
    local state = require('states.hero_select').new()
    state:setup(f.id, hero.id, "new")
    Gamestate.switch(state)
end

function FactionSelectState:goBack()
    Gamestate.switch(require('states.menu').new())
end

return FactionSelectState
