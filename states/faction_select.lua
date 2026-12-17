-- Faction select: three faction cards side by side, each about the
-- faction itself: a painted scene, the crest, the lore line, the darkness
-- its land faces, its road out, its towers by damage type and what that
-- means against Armored and Warded foes. "Choose Champion" opens
-- states/hero_select.lua, where the champion is picked (owner, 2026-12-17).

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
local CARD = { width = 340, gap = 32, pad = 20, sceneH = 138, radius = 20 }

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
    self.focus:setById("faction:" .. self.selectedIndex)
end

function FactionSelectState:update(dt)
    self.timer:update(dt)
end

------------------------------------------------------------------------
-- Layout (design coordinates)
------------------------------------------------------------------------

-- The towers this faction builds in battle (systems/tower.lua), cheapest
-- first, split by the damage they deal (systems/enemy.lua damageKind)
local function towerKinds(faction)
    local ok, set = pcall(function() return require('states.game').towersFor(faction.id) end)
    local Enemy = require 'systems.enemy'
    local list = {}
    for id, t in pairs(ok and set or {}) do
        list[#list + 1] = { id = id, name = (t.name or id):gsub("%s+Tower$", ""), cost = t.cost or 0,
            kind = Enemy.damageKind(t.projectileType) or "magic" }
    end
    table.sort(list, function(a, b)
        if a.cost ~= b.cost then return a.cost < b.cost end
        return a.id < b.id
    end)
    local physical, magic = {}, {}
    for _, t in ipairs(list) do
        if t.kind == "physical" then physical[#physical + 1] = t.name else magic[#magic + 1] = t.name end
    end
    return physical, magic
end
FactionSelectState.towerKinds = towerKinds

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
-- The line every card shows: the all-magic trait, or the mixed one
local function strengthLine(faction)
    return traitLine(faction) or "Physical and magic: no foe resists them all"
end
FactionSelectState.strengthLine = strengthLine
FactionSelectState.traitLine = traitLine

local FACT_LH, LORE_LH = 19, 20

local LABEL_W = 92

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

-- One fact row: a small caps label beside its wrapped value
local function factRows(label, value, font, width)
    value = value:gsub("^%l", string.upper)
    return { label = label, lines = Theme.wrap(value, font, width - LABEL_W) }
end

function FactionSelectState:layout()
    local inner = CARD.width - CARD.pad * 2
    local loreFont, factFont = Theme.font("italic", 15), Theme.font("body", 14)
    local Story = require 'data.story'

    -- Equal card heights: size to the longest card
    local tallest = 0
    for _, f in ipairs(self.factions) do
        local lore = Story.factions and Story.factions[f.id] and Story.factions[f.id].select or ""
        f.loreLines = Theme.wrap(lore, loreFont, inner)
        local physical, magic = towerKinds(f)
        f.facts = {}
        f.facts[#f.facts + 1] = factRows("FACES", f.art.faces or "", factFont, inner)
        f.facts[#f.facts + 1] = factRows("ROAD OUT", f.art.road or "", factFont, inner)
        if #physical > 0 then f.facts[#f.facts + 1] = { label = "PHYSICAL", lines = wrapNames(physical, factFont, inner - LABEL_W) } end
        if #magic > 0 then f.facts[#f.facts + 1] = { label = "MAGIC", lines = wrapNames(magic, factFont, inner - LABEL_W) } end
        f.strengthLines = Theme.wrap(strengthLine(f), Theme.font("italic", 14), inner)
        f.bodyH = 0
        for _, row in ipairs(f.facts) do f.bodyH = f.bodyH + #row.lines * FACT_LH + 5 end
        f.contentH = CARD.sceneH + 26 + 26 + #f.loreLines * LORE_LH + 14 + f.bodyH + 4 + #f.strengthLines * FACT_LH + 18
        tallest = math.max(tallest, f.contentH)
    end
    local cardH = tallest

    local totalW = #self.factions * CARD.width + (#self.factions - 1) * CARD.gap
    local x0 = (DESIGN_W - totalW) / 2
    local headerBottom, footerTop = 112, 600
    local top = headerBottom + math.max(0, (footerTop - headerBottom - cardH) / 2)

    for i, f in ipairs(self.factions) do
        f.rect = { x = x0 + (i - 1) * (CARD.width + CARD.gap), y = top, width = CARD.width, height = cardH }
    end

    self.backRect = { x = 40, y = 30, width = 104, height = 44 }

    local btnFont = Theme.font("caps", 15)
    local btnW = Theme.trackedWidth("CHOOSE CHAMPION", btnFont, 1.8) + 68
    self.marchRect = { x = (DESIGN_W - btnW) / 2, y = 644, width = btnW, height = 52 }

    -- Keyboard / pad focus: every faction card (moving onto one picks it),
    -- Choose Champion and Back.
    local items = {}
    for i, f in ipairs(self.factions) do
        local r = f.rect
        items[#items + 1] = { id = "faction:" .. i, faction = i, radius = CARD.radius,
            x = r.x, y = r.y, width = r.width, height = r.height,
            activate = function()
                self:pickFaction(i)
                self.focus:setById("march")
            end }
    end
    local m, b = self.marchRect, self.backRect
    items[#items + 1] = { id = "march", x = m.x, y = m.y, width = m.width, height = m.height,
        activate = function() Sfx.play("click"); self:confirm() end }
    items[#items + 1] = { id = "back", x = b.x, y = b.y, width = b.width, height = b.height,
        activate = function() Sfx.play("back"); self:goBack() end }
    self.focus:setItems(items)
end

function FactionSelectState:pickFaction(i)
    if self.selectedIndex ~= i then Sfx.play("select") end
    self.selectedIndex = i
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

function FactionSelectState:drawCard(i, f, hoverX, hoverY)
    local r = f.rect
    local selected = i == self.selectedIndex
    local accent = Theme.factionColors[f.id] or Theme.colors.goldLight
    local cardHover = Theme.hit(r, hoverX, hoverY)

    if selected then
        Theme.shadow(r.x, r.y, r.width, r.height, CARD.radius, { alpha = 0.5, spread = 18, offsetY = 12 })
        love.graphics.setColor(accent[1], accent[2], accent[3], 0.13)
        love.graphics.setLineWidth(5)
        love.graphics.rectangle("line", r.x - 2.5, r.y - 2.5, r.width + 5, r.height + 5, 22, 22, 32)
        love.graphics.setLineWidth(1)
    else
        Theme.shadow(r.x, r.y, r.width, r.height, CARD.radius, { alpha = 0.35, spread = 14, offsetY = 10 })
    end
    Theme.solid(r.x, r.y, r.width, r.height, CARD.radius, { 30 / 255, 22 / 255, 16 / 255, 0.86 })

    -- Painted scene across the top, faded into the card
    local scene = f.art.scene and Theme.image(f.art.scene)
    if scene then
        Theme.withMask(function() love.graphics.rectangle("fill", r.x, r.y, r.width, r.height, CARD.radius, CARD.radius, 24) end,
            function()
                Theme.drawCover(scene, r.x, r.y, r.width, CARD.sceneH, 0.5, 0.45)
                local steps = 12
                for k = 0, steps - 1 do
                    love.graphics.setColor(30 / 255, 22 / 255, 16 / 255, 0.86 * (k + 1) / steps)
                    love.graphics.rectangle("fill", r.x, r.y + CARD.sceneH - 36 + k * 3, r.width, 3)
                end
                love.graphics.rectangle("fill", r.x, r.y + CARD.sceneH, r.width, 2)
            end)
    end
    if selected then
        Theme.outline(r.x, r.y, r.width, r.height, CARD.radius, accent, 1.5)
    else
        Theme.outline(r.x, r.y, r.width, r.height, CARD.radius, { 0.83, 0.67, 0.31, 0.28 }, 1)
    end

    local cx = r.x + r.width / 2
    local x = r.x + CARD.pad
    local y = r.y + CARD.sceneH - 18
    Theme.shield(cx, y, 40, f.art.sigil, accent)
    y = y + 26 + 6

    Theme.setColor(accent)
    Theme.printTracked(f.art.title:upper(), cx, y, Theme.font("caps", 17), 1, "center")
    y = y + 26

    local loreFont = Theme.font("italic", 15)
    Theme.setColor(Theme.hex("#D6C4A4"))
    for _, line in ipairs(f.loreLines) do
        Theme.print(line, cx, y, loreFont, "center")
        y = y + LORE_LH
    end
    y = y + 14

    local labelFont, factFont = Theme.font("capsSemi", 11), Theme.font("body", 14)
    for _, row in ipairs(f.facts) do
        Theme.setColor(Theme.colors.gold)
        Theme.printTracked(row.label, x, y + (factFont:getHeight() - labelFont:getHeight()) / 2 + 1, labelFont, 1, "left")
        Theme.setColor(Theme.hex("#E6D8BC"))
        for _, line in ipairs(row.lines) do
            Theme.print(line, x + LABEL_W, y, factFont)
            y = y + FACT_LH
        end
        y = y + 5
    end
    y = y + 4
    Theme.setColor(accent)
    for _, line in ipairs(f.strengthLines) do
        Theme.print(line, x, y, Theme.font("italic", 14))
        y = y + FACT_LH
    end

    -- Dim the cards that are not chosen
    if not selected then
        Theme.solid(r.x, r.y, r.width, r.height, CARD.radius, { 0.05, 0.03, 0.02, cardHover and 0.12 or 0.3 })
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

    -- Allegiance line
    local f = self.factions[self.selectedIndex]
    if f then
        local lead, name = "Your allegiance: ", f.art.title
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
        if Theme.hit(f.rect, mx, my) then
            self:pickFaction(i)
            self.focus:setById("faction:" .. i)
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
    -- Moving the focus onto a card picks that faction
    local cur = self.focus:current()
    if cur and cur.faction and key ~= "return" and key ~= "kpenter" then
        self:pickFaction(cur.faction)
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

    -- The champion is picked on the champion screen; it starts on the one
    -- chosen before for this faction, else the first
    local state = require('states.hero_select').new()
    state:setup(f.id, hero.id, "new")
    Gamestate.switch(state)
end

function FactionSelectState:goBack()
    Gamestate.switch(require('states.menu').new())
end

return FactionSelectState
