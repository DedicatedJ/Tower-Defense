-- World map (docs/DESIGN.md section 1, "Flow between screens"): maps 7 to 15
-- on the painted map, the three homelands on its south edge, each faction's
-- road (maps 4 to 6) as the path from its homeland to map 7. Opens from the
-- Hub once map 6 is won. The player's own homeland opens Choose a
-- Battlefield; a world map is chosen and marched to as on that screen, whose
-- panel, saved battle and start it shares.
-- Results are kept per faction (Save.resultKey).
-- Laid out at 1280 x 720.
--
--   local wm = require('states.world_map').new()
--   wm:setup(faction, hero)      -- ids or tables
--   Gamestate.switch(wm)

local LevelSelect = require 'states.level_select'

local WorldMap = setmetatable({}, { __index = LevelSelect })
WorldMap.__index = WorldMap
WorldMap.music = "world_map" -- systems/music.lua

local Gamestate = require 'libs.hump.gamestate'
local Theme = require 'systems.theme'
local Save = require 'systems.save'
local Sfx = require 'systems.sfx'
local FactionArt = require 'data.faction_art'
local Levels = require 'data.levels'
local Story = require 'data.story'
local Plate = require 'systems.plate'

-- The painting (1600 x 900) at half size, the homelands under its south
-- edge, the details panel where Choose a Battlefield has it
local MAP = { x = 40, y = 92, width = 800, height = 450 }
local HOME = { y = 562, width = 256, height = 130, gap = 16 }
local PANEL = { x = 860, y = 92, width = 380, height = 600 }
local NODE_R = 18

-- Where each map sits, in the painting's px: the calm band between the
-- painted landmarks, west to east as the path runs to the Rift
WorldMap.NODES = {
    [7] = { 150, 290 }, [8] = { 310, 520 }, [9] = { 470, 285 },
    [10] = { 632, 520 }, [11] = { 795, 285 }, [12] = { 955, 520 },
    [13] = { 1118, 285 }, [14] = { 1280, 520 }, [15] = { 1440, 285 },
}
-- Homelands, west to east (docs/DESIGN.md "World layout"), and the points
-- each road bends by on its way from the south edge to map 7
WorldMap.HOMES = {
    { id = "radiant", road = { { 256, 900 }, { 200, 760 }, { 80, 640 }, { 110, 450 }, { 150, 290 } } },
    { id = "twilight", road = { { 800, 900 }, { 720, 720 }, { 300, 860 }, { 60, 640 }, { 150, 290 } } },
    { id = "shadow", road = { { 1344, 900 }, { 1200, 560 }, { 600, 840 }, { 40, 700 }, { 150, 290 } } },
}
WorldMap.BIOMES = { frostmarch = "The Frostmarch", emberwaste = "The Emberwaste", mirefen = "The Mirefen" }

local function toScreen(p)
    return MAP.x + p[1] * 0.5, MAP.y + p[2] * 0.5
end

------------------------------------------------------------------------
-- What leads here
------------------------------------------------------------------------

-- The map before the world: the last of the faction's own (map 6)
local function gateLevel(faction)
    local list = Levels.list(faction)
    return list and list[#list] or nil
end

-- True once the faction's map 6 is won
function WorldMap.isOpen(faction)
    local f = require('utils.selection').resolveFaction(faction)
    if not f or not FactionArt.factions[f.id] then return false end
    local gate = gateLevel(f.id)
    return gate ~= nil and Save.isLevelCompleted(gate.id)
end

-- Whether a battle on this level leads back to the World map: maps 7 and
-- later always, map 6 after a win
function WorldMap.leadsToWorld(levelId, faction, won)
    if Levels.isWorld(levelId) then return true end
    if not won or not WorldMap.isOpen(faction) then return false end
    return gateLevel(require('utils.selection').resolveFaction(faction).id).id == levelId
end

-- The screen after a battle on this level (Abandon, Defeat, Victory with
-- `won`), set up: the World map or Choose a Battlefield
function WorldMap.screenFor(levelId, faction, hero, won)
    local st = (WorldMap.leadsToWorld(levelId, faction, won) and WorldMap or LevelSelect).new()
    st:setup(faction, hero)
    return st
end

------------------------------------------------------------------------
-- Setup
------------------------------------------------------------------------

function WorldMap.new()
    return setmetatable(LevelSelect.new(), WorldMap)
end

function WorldMap:setup(faction, hero)
    self.painting = Theme.image("sprites/ui/backgrounds/world_map.jpg")
    LevelSelect.setup(self, faction, hero)
end

-- All nine maps, copied so the screen can annotate them. A map without
-- waves yet has only its place, name and painting.
function WorldMap:loadLevels()
    for n = 7, 15 do
        local level = {}
        for k, v in pairs(Levels.WORLD[n]) do level[k] = v end
        level.index, level.map = n, n
        level.name = level.name or Story.world.maps[n].name
        level.built = Levels.get(level.id) ~= nil
        level.thumbnail = Plate.thumbnail(level.id)
        self.levels[#self.levels + 1] = level
    end
end

-- Map 7 opens with map 6, each later map with the one before it
function WorldMap:refreshProgress()
    self.starsEarned, self.starsMax = 0, 0
    local gate = gateLevel(self.selectedFaction)
    for i, level in ipairs(self.levels) do
        local prev = self.levels[i - 1] or gate
        level.completed = Save.isLevelCompleted(level.id)
        level.unlocked = level.built and prev ~= nil and Save.isLevelCompleted(prev.id)
        level.lockReason = not level.built and "Not built yet"
            or (not level.unlocked and prev) and ("Win " .. prev.name .. " first") or nil
        level.result = Save.getLevelResult(level.id)
        level.stars = level.result and level.result.stars or 0
        level.bonus = level.result and level.result.bonus or false
        level.isNew = level.unlocked and not level.completed
        if level.built then
            self.starsEarned = self.starsEarned + Save.starsOf(level.result)
            self.starsMax = self.starsMax + Save.starsMax(level.id)
        end
    end
end

function WorldMap:createUI()
    self.backRect = { x = 40, y = 24, width = 104, height = 44 }
    self.marchRect = { x = PANEL.x + 18, y = PANEL.y + PANEL.height - 18 - 54, width = PANEL.width - 36, height = 54 }
    self.levelCards = {}
    for i, level in ipairs(self.levels) do
        local cx, cy = toScreen(WorldMap.NODES[level.map])
        self.levelCards[i] = { id = "map" .. level.map, level = level, index = i, cx = cx, cy = cy, yOffset = 0,
            x = cx - NODE_R - 4, y = cy - NODE_R - 4, width = 2 * NODE_R + 8, height = 2 * NODE_R + 8 }
    end
    self.homes = {}
    for i, h in ipairs(WorldMap.HOMES) do
        local own = h.id == self:factionId()
        local won, stars, most, list = 0, 0, 0, Levels.list(h.id)
        local pips = {}
        for n, level in ipairs(list) do
            local r = own and Save.getLevelResult(level.id) or nil
            local done = r ~= nil and (r.wins or 0) > 0
            if done then won = won + 1 end
            stars, most = stars + Save.starsOf(r), most + Save.starsMax(level.id)
            if n >= 4 then pips[#pips + 1] = done end
        end
        local flat = {}
        for _, p in ipairs(h.road) do
            local x, y = toScreen(p)
            flat[#flat + 1] = x
            flat[#flat + 1] = y
        end
        local curve = love.math.newBezierCurve(flat)
        self.homes[i] = { id = h.id, own = own, won = won, stars = stars, starsMax = most, maps = #list, pips = pips,
            curve = curve, line = curve:render(4),
            rect = { x = MAP.x + (i - 1) * (HOME.width + HOME.gap), y = HOME.y, width = HOME.width, height = HOME.height } }
    end
    self:setFocusItems()
end

function WorldMap:setFocusItems()
    LevelSelect.setFocusItems(self)
    local items = self.focus.items
    for _, h in ipairs(self.homes or {}) do
        if h.own then
            local r = h.rect
            items[#items + 1] = { id = "home", x = r.x, y = r.y, width = r.width, height = r.height, radius = 16,
                activate = function() self:goHome() end }
        end
    end
    self.focus:setItems(items)
end

function WorldMap:enter()
    LevelSelect.enter(self)
    self.timer:clear()
    for _, card in ipairs(self.levelCards) do card.yOffset = 0 end -- the maps stay on the painting
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

-- The homeland: Choose a Battlefield, maps 1 to 6
function WorldMap:goHome()
    Sfx.play("click")
    local ls = LevelSelect.new()
    ls:setup(self.selectedFaction, self.selectedHero)
    Gamestate.switch(ls)
end

-- The battle's eyebrow names the land it is fought in
function WorldMap:areaName()
    local level = self.selectedLevel
    return level and WorldMap.BIOMES[level.biome] or nil
end

function WorldMap:itemAt(x, y)
    local id, card = LevelSelect.itemAt(self, x, y)
    if id then return id, card end
    local mx, my = Theme.toDesign(x, y)
    for _, h in ipairs(self.homes) do
        if h.own and Theme.hit(h.rect, mx, my) then return "home" end
    end
end

function WorldMap:mousepressed(x, y, button)
    if button == 1 and self:itemAt(x, y) == "home" then
        self:goHome()
        return
    end
    LevelSelect.mousepressed(self, x, y, button)
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

function WorldMap:drawHeader(mx, my)
    Theme.backButton(self.backRect, "Camp", Theme.hit(self.backRect, mx, my))
    local x = self.backRect.x + self.backRect.width + 18
    local title = FactionArt.title(self.selectedFaction)
    Theme.setColor(Theme.colors.gold)
    local P = require('systems.prestige')
    local plevel = P.level()
    local tail = plevel > 0 and (" · Prestige " .. Theme.roman(plevel) .. ", foes +"
        .. math.floor((P.healthMult(plevel) - 1) * 100 + 0.5) .. "% health") or ""
    Theme.printTracked((title .. tail):upper(), x, 24, Theme.font("caps", 11), 3.3, "left")
    Theme.printShadowed("World Map", x, 40, Theme.font("caps", 28), Theme.hex("#FBE7A6"))
    self:drawStarsPill()
end

-- Dashes along a polyline, each drawn over a dark edge
local function dashes(pts, color, width, dash, gap)
    local function stroke(w, c)
        love.graphics.setColor(c[1], c[2], c[3], c[4] or 1)
        love.graphics.setLineWidth(w)
        local on, left = true, dash
        for i = 1, #pts - 3, 2 do
            local x1, y1, x2, y2 = pts[i], pts[i + 1], pts[i + 2], pts[i + 3]
            local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
            local at = 0
            while at < len do
                local run = math.min(left, len - at)
                if on then
                    local a, b = at / len, (at + run) / len
                    love.graphics.line(x1 + (x2 - x1) * a, y1 + (y2 - y1) * a, x1 + (x2 - x1) * b, y1 + (y2 - y1) * b)
                end
                at, left = at + run, left - run
                if left <= 0.001 then on = not on; left = on and dash or gap end
            end
        end
    end
    stroke(width + 2.5, { 0.06, 0.04, 0.03, 0.6 * (color[4] or 1) })
    stroke(width, color)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

function WorldMap:drawRoads()
    -- The other factions' roads first, faint; the player's own on top
    for pass = 1, 2 do
        for _, h in ipairs(self.homes) do
            if h.own == (pass == 2) then
                local c = Theme.factionColors[h.id]
                dashes(h.line, { c[1], c[2], c[3], h.own and 1 or 0.45 }, h.own and 3 or 2, 7, 6)
                if h.own then
                    for i, done in ipairs(h.pips) do
                        local x, y = h.curve:evaluate(0.12 + (i - 1) * 0.24)
                        Theme.circle(x, y, 10, { Theme.hex("#2A1F16"), Theme.hex("#1A120C") })
                        love.graphics.setColor(c[1], c[2], c[3], 1)
                        love.graphics.circle("line", x, y, 10, 28)
                        if done then
                            Theme.checkMark(x, y, 0.95, c, 2.2)
                        else
                            Theme.setColor(Theme.colors.text)
                            local f = Theme.font("caps", 10, { fixed = true })
                            Theme.print(Theme.roman(i + 3), x, y - f:getHeight() / 2, f, "center")
                        end
                    end
                end
            end
        end
    end
    -- The one path through the world: gold as far as it is open
    for i = 2, #self.levelCards do
        local a, b = self.levelCards[i - 1], self.levelCards[i]
        local open = b.level.unlocked
        dashes({ a.cx, a.cy, b.cx, b.cy }, open and { 0.98, 0.86, 0.52, 1 } or { 0.9, 0.84, 0.72, 0.5 }, open and 3 or 2, 6, 6)
    end
end

function WorldMap:drawNode(card, hover)
    local level, cx, cy = card.level, card.cx, card.cy
    local selected = level == self.selectedLevel
    local accent = Theme.factionColors[self:factionId()] or Theme.colors.goldLight
    if level.isNew then
        local t = Theme.reduceMotion() and 0.5 or (love.timer.getTime() * 0.7) % 1
        love.graphics.setColor(0.98, 0.86, 0.52, 0.7 * (1 - t))
        love.graphics.setLineWidth(3)
        love.graphics.circle("line", cx, cy, NODE_R + 3 + 14 * t, 40)
        love.graphics.setLineWidth(1)
    end
    love.graphics.setColor(0, 0, 0, 0.45)
    love.graphics.circle("fill", cx, cy + 3, NODE_R + 3, 40)
    if level.unlocked then
        Theme.circle(cx, cy, NODE_R, { Theme.hex("#FBE7A6"), Theme.hex("#B08532") })
        local f = Theme.font("caps", 14, { fixed = true })
        Theme.setColor(Theme.colors.inkButton)
        Theme.print(Theme.roman(level.map), cx, cy - f:getHeight() / 2, f, "center")
    else
        Theme.circle(cx, cy, NODE_R, { Theme.hex("#4A3C2E"), Theme.hex("#241A12") })
        Theme.padlock(cx, cy - 2, 14, Theme.hex("#D9C9A6"))
    end
    love.graphics.setLineWidth(2)
    if hover and not selected then
        Theme.setColor(Theme.colors.goldLight)
    else
        love.graphics.setColor(0.16, 0.11, 0.07, 1)
    end
    love.graphics.circle("line", cx, cy, NODE_R + 1, 40)
    if selected then
        love.graphics.setLineWidth(3)
        Theme.setColor(accent)
        love.graphics.circle("line", cx, cy, NODE_R + 5, 40)
    end
    love.graphics.setLineWidth(1)

    -- The name below, on a dark plate so it reads on snow and lava alike;
    -- the stars of a won map under it
    local font = Theme.font("caps", 12, { fixed = true })
    local lines = Theme.wrap(level.name, font, 104)
    local lh = font:getHeight() - 1
    local w = 0
    for _, l in ipairs(lines) do w = math.max(w, font:getWidth(l)) end
    local y = cy + NODE_R + 8
    local h = #lines * lh + 5 + (level.completed and 15 or 0)
    card.label = { x = cx - w / 2 - 8, y = y - 2, width = w + 16, height = h }
    Theme.solid(cx - w / 2 - 8, y - 2, w + 16, h, 7, { 0.07, 0.05, 0.035, selected and 0.9 or 0.68 })
    if selected then Theme.outline(cx - w / 2 - 8, y - 2, w + 16, h, 7, accent, 1) end
    Theme.setColor(level.unlocked and Theme.colors.textBright or Theme.colors.textMuted)
    for i, l in ipairs(lines) do Theme.print(l, cx, y + (i - 1) * lh, font, "center") end
    if level.completed then
        local n = Save.starsMax(level.id)
        for i = 1, n do
            Theme.star(cx + (i - (n + 1) / 2) * 14, y + #lines * lh + 7, 5, Theme.colors.goldLight,
                i <= level.stars or i == 4 and level.bonus == true)
        end
    end
    if self.saved and self.saved.levelId == level.id then
        local text = "SAVED · WAVE " .. (self.saved.wave or 0)
        local tw = Theme.trackedWidth(text, Theme.font("caps", 11), 1.5) + 20
        Theme.giltTag(text, cx - tw / 2, cy - NODE_R - 28)
    elseif level.isNew then
        local tw = Theme.trackedWidth("NEW", Theme.font("caps", 11), 1.5) + 20
        Theme.giltTag("NEW", cx - tw / 2, cy - NODE_R - 28)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function WorldMap:drawHome(h, hover)
    local r = h.rect
    local accent = Theme.factionColors[h.id]
    local art = FactionArt.factions[h.id]
    Theme.glass(r.x, r.y, r.width, r.height, 16, { fill = { 30 / 255, 22 / 255, 16 / 255, 0.88 } })
    if h.own then Theme.outline(r.x, r.y, r.width, r.height, 16, { accent[1], accent[2], accent[3], hover and 1 or 0.6 }, hover and 2 or 1.5) end
    Theme.shield(r.x + 36, r.y + 42, 40, art.sigil, accent)
    local tx, w = r.x + 68, r.width - 82
    local nameFont = LevelSelect.nameFont(art.title, w, 15, 12)
    Theme.setColor(accent)
    Theme.print(art.title, tx, r.y + 16, nameFont)
    Theme.setColor(Theme.colors.textMuted)
    Theme.print("Homeland", tx, r.y + 37, Theme.font("italic", 15))
    local y = r.y + 78
    if h.own then
        local font = Theme.font("body", 15)
        Theme.setColor(Theme.colors.text)
        Theme.print(h.won .. " of " .. h.maps .. " maps won", r.x + 18, y, font)
        local stars = h.stars .. " / " .. h.starsMax
        Theme.print(stars, r.x + r.width - 18, y, font, "right")
        Theme.star(r.x + r.width - 18 - font:getWidth(stars) - 13, y + font:getHeight() / 2, 7, Theme.hex("#D9B158"), true)
        Theme.setColor(hover and Theme.colors.goldLight or Theme.colors.gold)
        local f = Theme.font("capsSemi", 11)
        Theme.printTracked("CHOOSE A BATTLEFIELD", r.x + r.width / 2, r.y + r.height - 10 - f:getHeight(), f, 1.4, "center")
    else
        Theme.setColor(Theme.colors.textMuted)
        local f = Theme.font("italic", 15)
        for size = 14, 10, -1 do
            if f:getWidth("Road through " .. art.road) <= r.width - 36 then break end
            f = Theme.font("italic", size)
        end
        Theme.print("Road through " .. art.road, r.x + 18, y, f)
        Theme.solid(r.x, r.y, r.width, r.height, 16, { 0.05, 0.03, 0.02, 0.3 })
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- A map without waves yet: its painting and name, and that it is not built
function WorldMap:drawPanel(mx, my)
    local level = self.selectedLevel
    if not level or level.built then return LevelSelect.drawPanel(self, mx, my) end
    local p, x, w = PANEL, PANEL.x + 18, PANEL.width - 36
    Theme.parchment(p.x, p.y, p.width, p.height, 20)
    local y, th = p.y + 18, w * 9 / 16
    self:drawThumb(level, x, y, w, th, 12)
    love.graphics.setColor(20 / 255, 14 / 255, 8 / 255, 0.55)
    love.graphics.rectangle("fill", x, y, w, th, 12, 12)
    Theme.padlock(x + w / 2, y + th / 2 - 4, 30, Theme.hex("#E9DCC0"))
    Theme.outline(x, y, w, th, 12, { 0.24, 0.16, 0.08, 0.4 }, 1)
    y = y + th + 14
    Theme.setColor(Theme.colors.ink)
    Theme.print(level.name, x, y, LevelSelect.nameFont(level.name, w, 22, 18))
    Theme.setColor(Theme.colors.inkMuted)
    Theme.printTracked(("Map " .. Theme.roman(level.map) .. " · " .. WorldMap.BIOMES[level.biome]):upper(), x, y + 33,
        Theme.font("capsSemi", 10), 1.8, "left")
    Theme.setColor(Theme.hex("#4A3420"))
    Theme.print("This map is not built yet.", x, y + 58, Theme.font("italic", 16))
    Theme.giltButton(self.marchRect, "March to War", { disabled = true, sub = level.lockReason, size = 15 })
    self.panelBottom, self.panelNoHints, self.panelCut = y + 58 + Theme.pitch(21, 16), false, 0
end

function WorldMap:draw()
    Theme.background(self.background, {
        stops = { { 0.03, 0.025, 0.015, 0.72 }, { 0.03, 0.025, 0.015, 0.92 } },
        mode = "radial", center = { 0.6, 0.4 },
    })
    local mx, my = Theme.toDesign(love.mouse.getPosition())
    Theme.pushDesign()
    self:drawHeader(mx, my)

    Theme.shadow(MAP.x, MAP.y, MAP.width, MAP.height, 12, { alpha = 0.5, spread = 16, offsetY = 10 })
    if self.painting then
        Theme.withMask(function()
            love.graphics.rectangle("fill", MAP.x, MAP.y, MAP.width, MAP.height, 12, 12, 24)
        end, function() Theme.drawCover(self.painting, MAP.x, MAP.y, MAP.width, MAP.height) end)
    else
        Theme.fill(MAP.x, MAP.y, MAP.width, MAP.height, 12, Theme.stops.parchment)
    end
    self:drawRoads()
    Theme.outline(MAP.x, MAP.y, MAP.width, MAP.height, 12, { 0.94, 0.82, 0.48, 0.5 }, 1.5)

    local over = self:itemAt(love.mouse.getPosition())
    for _, h in ipairs(self.homes) do self:drawHome(h, h.own and over == "home") end
    for _, card in ipairs(self.levelCards) do
        if card.level ~= self.selectedLevel then self:drawNode(card, over == card.id) end
    end
    for _, card in ipairs(self.levelCards) do
        if card.level == self.selectedLevel then self:drawNode(card, over == card.id) end
    end
    self:drawPanel(mx, my)
    self.focus:draw()
    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

return WorldMap
