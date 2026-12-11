-- Faction and hero select: three faction cards side by side, each with its
-- towers and hero portraits. Picking a faction and a hero, then "March to
-- War", saves both and goes to the hub (this screen replaces the old
-- faction carousel + hero carousel pair).

local FactionSelectState = {}
FactionSelectState.__index = FactionSelectState

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'
local Factions = require 'data.factions'
local FactionArt = require 'data.faction_art'
local Error = require 'utils.error'
local Theme = require 'systems.theme'

-- Layout is designed at 1024 x 768 and scaled to fit the window.
local DESIGN_W, DESIGN_H = 1024, 768
local CARD = { top = 0, width = 280, gap = 28, pad = 18, portraitW = 116, portraitH = 92, nameH = 26 }

function FactionSelectState.new()
    local self = setmetatable({}, FactionSelectState)
    self.timer = Timer.new()
    self.factions = {}
    self.selectedIndex = 1
    self.heroIndex = {}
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
    local profile = gameState
    if profile and profile.selectedFaction then
        for i, f in ipairs(self.factions) do
            if f.id == profile.selectedFaction then
                self.selectedIndex = i
                for h, hero in ipairs(f.heroes) do
                    if hero.id == profile.selectedHero then self.heroIndex[i] = h end
                end
            end
        end
    end
    self:layout()
end

function FactionSelectState:update(dt)
    self.timer:update(dt)
    Error.update(dt)
end

------------------------------------------------------------------------
-- Layout (design coordinates)
------------------------------------------------------------------------

local function towerLine(faction)
    local parts = {}
    for _, t in ipairs(faction.towers) do
        parts[#parts + 1] = t.name .. " " .. tostring(t.cost)
    end
    return table.concat(parts, " · ")
end

function FactionSelectState:layout()
    local inner = CARD.width - CARD.pad * 2
    local blurbFont, towerFont = Theme.font("italic", 15), Theme.font("body", 14)

    -- Equal card heights: size to the longest blurb and tower list
    local blurbLines, towerLines = 1, 1
    for _, f in ipairs(self.factions) do
        f.blurbLines = Theme.wrap(f.art.blurb, blurbFont, inner)
        f.towerText = towerLine(f)
        f.towerLines = Theme.wrap(f.towerText, towerFont, inner)
        blurbLines = math.max(blurbLines, #f.blurbLines)
        towerLines = math.max(towerLines, #f.towerLines)
    end
    self.blurbLH, self.towerLH = 20, 18
    local cardH = 20 + 46 + 8 + 24 + 4 + blurbLines * self.blurbLH + 10 + towerLines * self.towerLH
        + 16 + CARD.portraitH + CARD.nameH + 18

    local totalW = #self.factions * CARD.width + (#self.factions - 1) * CARD.gap
    local x0 = (DESIGN_W - totalW) / 2
    local headerBottom, footerTop = 112, 634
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
    local btnW = Theme.trackedWidth("MARCH TO WAR", btnFont, 1.8) + 68 + 28
    self.marchRect = { x = (DESIGN_W - btnW) / 2, y = 682, width = btnW, height = 52 }
end

-- Window <-> design transform
function FactionSelectState:transform()
    local w, h = love.graphics.getDimensions()
    local s = math.min(1, w / DESIGN_W, h / DESIGN_H)
    return s, (w - DESIGN_W * s) / 2, (h - DESIGN_H * s) / 2
end

function FactionSelectState:toDesign(x, y)
    local s, ox, oy = self:transform()
    return (x - ox) / s, (y - oy) / s
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

-- Arch-topped portrait frame as a polygon (semicircle top, rounded bottom).
local function archPoints(x, y, w, h, rBottom)
    local pts = {}
    local r = w / 2
    local cx, cy = x + r, y + r
    for i = 0, 24 do
        local a = math.pi + i * math.pi / 24
        pts[#pts + 1] = cx + math.cos(a) * r
        pts[#pts + 1] = cy + math.sin(a) * r
    end
    for i = 0, 6 do -- bottom-right corner
        local a = i * (math.pi / 2) / 6
        pts[#pts + 1] = x + w - rBottom + math.cos(a) * rBottom
        pts[#pts + 1] = y + h - rBottom + math.sin(a) * rBottom
    end
    for i = 0, 6 do -- bottom-left corner
        local a = math.pi / 2 + i * (math.pi / 2) / 6
        pts[#pts + 1] = x + rBottom + math.cos(a) * rBottom
        pts[#pts + 1] = y + h - rBottom + math.sin(a) * rBottom
    end
    return pts
end

function FactionSelectState:drawHero(f, h, rect, cardSelected, hover)
    local hero = f.heroes[h]
    local accent = Theme.factionColors[f.id] or Theme.colors.goldLight
    local on = cardSelected and self.heroIndex[self.selectedIndex] == h
    local pts = archPoints(rect.x, rect.y, rect.width, rect.height, 12)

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

    for h, hr in ipairs(f.heroRects) do
        self:drawHero(f, h, hr, selected, Theme.hit(hr, hoverX, hoverY))
    end

    -- Dim the cards that are not chosen
    if not selected then
        Theme.solid(r.x, r.y, r.width, r.height, 20, { 0.05, 0.03, 0.02, cardHover and 0.12 or 0.3 })
    end
end

local function drawSwords(cx, cy, color)
    Theme.setColor(color)
    love.graphics.setLineWidth(2)
    love.graphics.setLineStyle("smooth")
    -- two crossed blades with guards
    love.graphics.line(cx - 7, cy - 7, cx + 6, cy + 6)
    love.graphics.line(cx + 7, cy - 7, cx - 6, cy + 6)
    love.graphics.line(cx + 2, cy + 7, cx + 7, cy + 2)
    love.graphics.line(cx - 2, cy + 7, cx - 7, cy + 2)
    love.graphics.line(cx + 6, cy + 6, cx + 9, cy + 9)
    love.graphics.line(cx - 6, cy + 6, cx - 9, cy + 9)
    love.graphics.setLineWidth(1)
end

function FactionSelectState:draw()
    Theme.background(self.background, {
        stops = { { 0.055, 0.04, 0.03, 0.74 }, { 0.055, 0.04, 0.03, 0.86 } },
    })

    local s, ox, oy = self:transform()
    local mx, my = self:toDesign(love.mouse.getPosition())
    love.graphics.push()
    love.graphics.translate(ox, oy)
    love.graphics.scale(s, s)

    -- Back
    local back = self.backRect
    local backHover = Theme.hit(back, mx, my)
    Theme.ghostButton(back, "", { hover = backHover })
    local backFont = Theme.font("capsSemi", 12)
    Theme.setColor(backHover and Theme.colors.goldPale or Theme.colors.text)
    love.graphics.setLineWidth(2.2)
    love.graphics.line(back.x + 26, back.y + 16, back.x + 20, back.y + 22, back.x + 26, back.y + 28)
    love.graphics.setLineWidth(1)
    Theme.printTracked("MENU", back.x + 36, back.y + (back.height - backFont:getHeight()) / 2, backFont, 1, "left")

    -- Header
    local cx = DESIGN_W / 2
    Theme.setColor(Theme.colors.gold)
    Theme.printTracked("NEW CAMPAIGN", cx, 32, Theme.font("caps", 11), 3.3, "center")
    Theme.printShadowed("Choose Your Allegiance", cx, 48, Theme.font("display", 30), Theme.colors.textBright, "center")
    Theme.divider(cx, 100, 100)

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
        Theme.print(lead, x, 648, leadFont)
        Theme.setColor(Theme.colors.textBright)
        Theme.print(name, x + leadFont:getWidth(lead), 650, nameFont)
    end

    -- March to War, with ornament lines on both sides
    local m = self.marchRect
    local marchHover = Theme.hit(m, mx, my)
    Theme.giltButton(m, "", { hover = marchHover })
    local font = Theme.font("caps", 15)
    local textW = Theme.trackedWidth("MARCH TO WAR", font, 1.8)
    local groupX = m.x + (m.width - (textW + 28)) / 2
    drawSwords(groupX + 9, m.y + m.height / 2, Theme.colors.inkButton)
    Theme.setColor(Theme.colors.inkButton)
    Theme.printTracked("MARCH TO WAR", groupX + 28, m.y + (m.height - font:getHeight()) / 2, font, 1.8, "left")

    local midY = m.y + m.height / 2
    Theme.setColor(Theme.colors.gold)
    love.graphics.line(m.x - 128, midY, m.x - 32, midY)
    love.graphics.line(m.x + m.width + 32, midY, m.x + m.width + 128, midY)
    Theme.diamond(m.x - 24, midY, 6, Theme.colors.gold)
    Theme.diamond(m.x + m.width + 24, midY, 6, Theme.colors.gold)

    love.graphics.pop()
    Error.draw()
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function FactionSelectState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local mx, my = self:toDesign(x, y)

    if Theme.hit(self.backRect, mx, my) then
        playSound('sfx', 'buttonClick')
        self:goBack()
        return
    end
    if Theme.hit(self.marchRect, mx, my) then
        playSound('sfx', 'buttonClick')
        self:confirm()
        return
    end
    for i, f in ipairs(self.factions) do
        for h, hr in ipairs(f.heroRects) do
            if Theme.hit(hr, mx, my) then
                playSound('sfx', 'buttonClick')
                self.selectedIndex = i
                self.heroIndex[i] = h
                return
            end
        end
        if Theme.hit(f.rect, mx, my) then
            if self.selectedIndex ~= i then playSound('sfx', 'buttonClick') end
            self.selectedIndex = i
            return
        end
    end
end

function FactionSelectState:keypressed(key)
    local n = #self.factions
    if key == "escape" then
        self:goBack()
    elseif key == "left" then
        self.selectedIndex = (self.selectedIndex - 2) % n + 1
    elseif key == "right" then
        self.selectedIndex = self.selectedIndex % n + 1
    elseif key == "up" or key == "down" or key == "tab" then
        local f = self.factions[self.selectedIndex]
        local count = #f.heroes
        if count > 1 then
            self.heroIndex[self.selectedIndex] = self.heroIndex[self.selectedIndex] % count + 1
        end
    elseif key == "return" or key == "kpenter" or key == "space" then
        self:confirm()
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

    local Save = require('systems.save')
    Save.updateFactionSelection(f.id)
    Save.updateHeroSelection(hero.id or hero.name)

    local faction = { id = f.id, name = f.name, description = f.description, color = f.color, heroes = f.heroes }
    local hubState = require('states.hub').new()
    hubState:setup(faction, hero)
    Gamestate.switch(hubState)
end

function FactionSelectState:goBack()
    Gamestate.switch(require('states.menu').new())
end

return FactionSelectState
