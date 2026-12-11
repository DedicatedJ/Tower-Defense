-- Battlefield select (v2): a card per level of the faction's territory on
-- the left, the chosen battlefield's details and the March button on the
-- right. Unlocks come from campaign progress: level 1 is always open, level
-- N opens when level N-1 has been won (Save.isLevelCompleted).
-- Laid out at 1024 x 768 (Theme.pushDesign scales it to the window).
--
--   local ls = require('states.level_select').new()
--   ls:setup(faction, hero)      -- ids or tables
--   Gamestate.switch(ls)

local LevelSelectState = {}
LevelSelectState.__index = LevelSelectState

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'
local Error = require 'utils.error'
local Theme = require 'systems.theme'
local Save = require 'systems.save'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'
local FactionArt = require 'data.faction_art'
local Levels = require 'data.levels'
local Plate = require 'systems.plate'

-- Design-space layout
local GRID = { x = 28, y = 86, width = 568, height = 658, gap = 14 }
local PANEL = { x = 616, y = 86, width = 380, height = 658 }
local CARD_TEXT_H = 54
-- Where each card's picture looks on the campaign map when the level has
-- no thumbnail of its own (fx, fy focus)
local MAP_FOCUS = { { 0.2, 0.45 }, { 0.5, 0.28 }, { 0.8, 0.2 }, { 0.3, 0.7 }, { 0.65, 0.6 }, { 0.85, 0.75 } }
local DIFFICULTY_WORDS = { "Gentle", "Hardened", "Deadly" }

-- Waves, gold, lives and foe health come from data/levels.lua. The foe
-- mix comes from GameState:generateWaveEnemies, the same on every field.
local FOES = {
    { name = "Zombies", color = { Theme.hex("#B8C79A"), Theme.hex("#5E6E3A") } },
    { name = "Skeletons", color = { Theme.hex("#FFFDF2"), Theme.hex("#BDB59C") } },
    { name = "Orcs", color = { Theme.hex("#A8C060"), Theme.hex("#5E7A28") } },
}
local LATE_FOES = {
    { name = "Necromancers", note = "wave 5+", color = { Theme.hex("#C79AE8"), Theme.hex("#5A2A80") } },
    { name = "Dragon", note = "wave 8+", color = { Theme.hex("#F08A6A"), Theme.hex("#8A2219") } },
}

local BODY_DARK = Theme.hex("#D6C4A4")
local INK_SOFT = Theme.hex("#4A3420")

function LevelSelectState.new()
    local self = setmetatable({}, LevelSelectState)
    self.selectedFaction = nil
    self.selectedHero = nil
    self.levels = {}
    self.levelCards = {}
    self.selectedLevel = nil
    self.timer = Timer.new()
    self.focus = Focus.new()
    self.hoverTick = Sfx.hoverTracker()
    return self
end

-- HUMP calls init() with no arguments the first time a state is switched to.
-- Callers that have real data call setup(...) before switching; init() only
-- fills in defaults when that didn't happen.
function LevelSelectState:init()
    if not self.isSetUp then
        self:setup()
    end
end

function LevelSelectState:setup(faction, hero)
    self.isSetUp = true
    -- Saved profiles pass ids, the selection screens pass tables
    local Selection = require("utils.selection")
    self.selectedFaction = Selection.resolveFaction(faction)
    self.selectedHero = Selection.resolveHero(self.selectedFaction, hero)

    self.background = Theme.image("assets/backgrounds/level_select.png")
        or Theme.image("sprites/ui/backgrounds/faction_select.jpg")

    self.levels = {}
    self:loadLevels()
    self:refreshProgress()
    self:createUI()
    self:selectLevel(self:defaultLevel(), true)
end

------------------------------------------------------------------------
-- Data
------------------------------------------------------------------------

-- Fresh list of the territory's levels for a faction id (copies of
-- data/levels.lua entries, so the screen can annotate them).
local function presetsFor(factionId)
    local list = {}
    for i, level in ipairs(Levels.list(factionId)) do
        local copy = {}
        for k, v in pairs(level) do copy[k] = v end
        copy.index = i
        list[i] = copy
    end
    return list
end

-- Level list without building the screen (the main menu reads it).
function LevelSelectState.levelsFor(factionId)
    return presetsFor(factionId)
end

function LevelSelectState:loadLevels()
    -- First verify we have faction data
    if not self.selectedFaction then
        -- Create a default faction if none exists
        self.selectedFaction = {
            id = "default",
            name = "Default Faction",
            description = "Default faction for players"
        }
        Error.handle(Error.TYPES.GAME, "DEFAULT_FACTION", "Using default faction")
    end

    -- Check if faction has an id
    if not self.selectedFaction.id then
        if self.selectedFaction.name then
            self.selectedFaction.id = string.lower(self.selectedFaction.name)
        else
            self.selectedFaction.id = "default"
        end
    end

    local mapPresets = presetsFor(self.selectedFaction.id)

    -- Thumbnails: the level's ground plate in small (systems/plate.lua), so
    -- the card shows the real road; a painted thumbnail only when no plate
    -- can be made; else a corner of the campaign map
    for i, level in ipairs(mapPresets) do
        level.index = i
        level.thumbnail = Plate.thumbnail(level.id)
            or Theme.image(level.image)
            or Theme.image("sprites/levels/" .. level.id .. ".jpg")
            or Theme.image("sprites/levels/" .. level.id .. ".png")
        table.insert(self.levels, level)
    end

    if #self.levels == 0 then
        Error.handle(Error.TYPES.GAME, "NO_LEVELS", "No levels found for faction: " .. tostring(self.selectedFaction.id))
    end
end

-- Unlocks, stars and best results from the active profile.
function LevelSelectState:refreshProgress()
    self.starsEarned, self.starsMax = 0, 0
    for i, level in ipairs(self.levels) do
        local prev = self.levels[i - 1]
        level.completed = Save.isLevelCompleted(level.id)
        level.unlocked = i == 1 or (prev and Save.isLevelCompleted(prev.id)) or false
        level.lockReason = (not level.unlocked and prev) and ("Win " .. prev.name .. " first") or nil
        level.result = Save.getLevelResult(level.id)
        level.stars = level.result and level.result.stars or 0
        level.isNew = level.unlocked and not level.completed
        self.starsEarned = self.starsEarned + level.stars
        self.starsMax = self.starsMax + 3
    end
end

-- First unlocked level not yet won; the last open one when all are won.
function LevelSelectState:defaultLevel()
    local lastOpen
    for _, level in ipairs(self.levels) do
        if level.unlocked then
            lastOpen = level
            if not level.completed then return level end
        end
    end
    return lastOpen or self.levels[1]
end

local function formatTime(seconds)
    seconds = math.floor(tonumber(seconds) or 0)
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

function LevelSelectState:cardSubline(level)
    if not level.unlocked then return level.lockReason or "Locked" end
    local r = level.result
    if level.completed then
        if r and r.lives then return "Cleared · " .. r.lives .. " lives best" end
        return "Cleared"
    end
    return "Not yet won · " .. (level.waves or 10) .. " waves"
end

------------------------------------------------------------------------
-- Layout
------------------------------------------------------------------------

function LevelSelectState:createUI()
    self.backRect = { x = 28, y = 24, width = 104, height = 44 }
    self.marchRect = { x = PANEL.x + 18, y = PANEL.y + PANEL.height - 18 - 54, width = PANEL.width - 36, height = 54 }

    self.levelCards = {}
    local n = #self.levels
    local cols = n <= 3 and 1 or 2
    local rows = math.max(1, math.ceil(n / cols))
    local cw = (GRID.width - (cols - 1) * GRID.gap) / cols
    local ch = math.min(240, (GRID.height - (rows - 1) * GRID.gap) / rows)
    for i, level in ipairs(self.levels) do
        local col = (i - 1) % cols
        local row = math.floor((i - 1) / cols)
        table.insert(self.levelCards, {
            id = "card" .. i,
            level = level,
            index = i,
            x = GRID.x + col * (cw + GRID.gap),
            y = GRID.y + row * (ch + GRID.gap),
            width = cw,
            height = ch,
            yOffset = 0,
            radius = 16,
        })
    end
    self:setFocusItems()
end

function LevelSelectState:setFocusItems()
    local items = {}
    for _, card in ipairs(self.levelCards) do
        items[#items + 1] = {
            id = card.id, x = card.x, y = card.y, width = card.width, height = card.height, radius = 16,
            card = card,
            activate = function() self:selectLevel(card.level); self:tryStart() end,
        }
    end
    items[#items + 1] = { id = "back", x = self.backRect.x, y = self.backRect.y, width = self.backRect.width,
        height = self.backRect.height, activate = function() Sfx.play("back"); self:goBack() end }
    local m = self.marchRect
    items[#items + 1] = { id = "march", x = m.x, y = m.y, width = m.width, height = m.height,
        activate = function() self:tryStart() end }
    self.focus:setItems(items)
end

function LevelSelectState:cardRect(card)
    return { x = card.x, y = card.y + (card.yOffset or 0), width = card.width, height = card.height }
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

function LevelSelectState:goBack()
    local hubState = require('states.hub').new()
    hubState:setup(self.selectedFaction, self.selectedHero)
    Gamestate.switch(hubState)
end

function LevelSelectState:areaName()
    return FactionArt.title(self.selectedFaction)
end

-- The saved battle (systems/battle_save.lua) when it is on one of these fields
function LevelSelectState:savedBattle()
    local snap = require('systems.battle_save').read()
    if not snap then return nil end
    for _, card in ipairs(self.levelCards or {}) do
        if card.level.id == snap.levelId then return snap end
    end
    return nil
end

function LevelSelectState:startLevel()
    local level = self.selectedLevel
    if not level or not level.unlocked then return false end

    local BattleSave = require('systems.battle_save')
    local saved = self.saved
    if saved and saved.levelId == level.id then
        local g = BattleSave.resume()
        if g then
            Gamestate.switch(g)
            return true
        end
    elseif saved then
        -- Another field: starting it discards the saved battle, so ask
        Gamestate.push(require('states.confirm').new({
            eyebrow = "Saved battle",
            title = "Start " .. level.name .. "?",
            body = "Your saved battle is discarded when a new one begins.",
            facts = {
                { text = BattleSave.describe(saved) .. " is discarded", kind = "loss" },
                { text = "Stars and best results are kept", kind = "keep" },
            },
            safe = "Keep It", risky = "Start Fresh",
            onConfirm = function()
                self.saved = nil
                self:startLevel()
            end,
        }))
        return false
    end

    local gameState = require('states.game').new()
    gameState:setup(self.selectedFaction, self.selectedHero, level.id, {
        name = level.name, areaName = self:areaName(), index = level.index,
    })
    Gamestate.switch(gameState)
    return true
end

function LevelSelectState:tryStart()
    if self:canBegin() then
        Sfx.play("click")
        self:startLevel()
    else
        Sfx.play("error")
    end
end

function LevelSelectState:selectLevel(level, quiet)
    if not level then return end
    if level ~= self.selectedLevel and not quiet then Sfx.play("select") end
    self.selectedLevel = level
    local font = Theme.font("italic", 16)
    self.descLines = Theme.wrap(level.description or "", font, PANEL.width - 36)
    for _, card in ipairs(self.levelCards) do
        if card.level == level then self.focus:setById(card.id) end
    end
end

function LevelSelectState:enter()
    self:refreshProgress()
    -- A saved battle here: start on its field
    self.saved = self:savedBattle()
    if self.saved then
        for _, card in ipairs(self.levelCards) do
            if card.level.id == self.saved.levelId then self:selectLevel(card.level, true) end
        end
    end
    self.timer:clear()
    if not Theme.reduceMotion() then
        for i, card in ipairs(self.levelCards) do
            card.yOffset = 24
            self.timer:tween(0.3 + i * 0.06, card, { yOffset = 0 }, 'out-quad')
        end
    end
    if self.selectedLevel then self:selectLevel(self.selectedLevel, true) end
end

function LevelSelectState:resize()
    self:setFocusItems()
end

function LevelSelectState:update(dt)
    self.timer:update(dt)
end

function LevelSelectState:factionId()
    local f = self.selectedFaction
    return f and f.id and f.id:lower() or nil
end

function LevelSelectState:canBegin()
    return self.selectedLevel ~= nil and self.selectedLevel.unlocked == true
end

------------------------------------------------------------------------
-- Drawing helpers
------------------------------------------------------------------------

-- Five-pointed star (fan of triangles so the concave shape fills right).
local function star(cx, cy, r, color, filled)
    local pts = {}
    for i = 0, 9 do
        local a = -math.pi / 2 + i * math.pi / 5
        local rr = (i % 2 == 0) and r or r * 0.45
        pts[#pts + 1] = cx + math.cos(a) * rr
        pts[#pts + 1] = cy + math.sin(a) * rr
    end
    Theme.setColor(color)
    if filled then
        for i = 1, 10 do
            local j = i % 10 + 1
            love.graphics.polygon("fill", cx, cy, pts[i * 2 - 1], pts[i * 2], pts[j * 2 - 1], pts[j * 2])
        end
    else
        love.graphics.setLineWidth(1.2)
        love.graphics.setLineJoin("bevel")
        love.graphics.polygon("line", pts)
        love.graphics.setLineJoin("miter")
        love.graphics.setLineWidth(1)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Row of three stars ending at x (right aligned). Returns its width.
local function starRow(rightX, cy, r, earned, onColor, offColor)
    local step = r * 2 + 4
    local x0 = rightX - step * 3 + step / 2
    for i = 1, 3 do
        star(x0 + (i - 1) * step, cy, r, i <= earned and onColor or offColor, i <= earned)
    end
    return step * 3
end

-- Red wax seal with a check mark (completed level).
local function checkSeal(cx, cy, r)
    Theme.seal(cx, cy, r)
    Theme.setColor(Theme.colors.wax)
    love.graphics.setLineWidth(3)
    love.graphics.setLineJoin("bevel")
    love.graphics.line(cx - r * 0.42, cy, cx - r * 0.1, cy + r * 0.32, cx + r * 0.45, cy - r * 0.3)
    love.graphics.setLineJoin("miter")
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Small gilt tag ("NEW", "SUGGESTED").
local function giltTag(text, x, y)
    local font = Theme.font("caps", 11)
    local w = Theme.trackedWidth(text, font, 1.5) + 20
    local h = 20
    Theme.shadow(x, y, w, h, h / 2, { alpha = 0.3, spread = 4, offsetY = 2 })
    Theme.fill(x, y, w, h, h / 2, Theme.stops.gilt)
    Theme.outline(x, y, w, h, h / 2, Theme.colors.goldEdge, 1)
    Theme.setColor(Theme.colors.inkButton)
    Theme.printTracked(text, x + w / 2, y + (h - font:getHeight()) / 2, font, 1.5, "center")
    love.graphics.setColor(1, 1, 1, 1)
    return w
end

local function foeDot(cx, cy, colors)
    Theme.circle(cx, cy, 9, { colors[1], colors[2] })
    love.graphics.setColor(0.29, 0.27, 0.2, 0.7)
    love.graphics.circle("line", cx, cy, 9, 24)
    love.graphics.setColor(1, 1, 1, 1)
end

function LevelSelectState:drawThumb(level, x, y, w, h, r, zoom)
    Theme.withMask(function()
        love.graphics.rectangle("fill", x, y, w, h, r, r, 24)
    end, function()
        if level.thumbnail then
            Theme.drawCover(level.thumbnail, x, y, w, h)
        elseif self.background then
            local focus = MAP_FOCUS[level.index] or { 0.5, 0.5 }
            Theme.drawCover(self.background, x, y, w, h, focus[1], focus[2], 1, zoom or 2.4)
        else
            Theme.fill(x, y, w, h, 0, Theme.stops.parchment)
        end
    end)
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

function LevelSelectState:drawCard(card, hover)
    local r = self:cardRect(card)
    local level = card.level
    local selected = level == self.selectedLevel
    local accent = Theme.factionColors[self:factionId()] or Theme.colors.goldLight
    local R = 16

    if selected then
        Theme.shadow(r.x, r.y, r.width, r.height, R, { alpha = 0.5, spread = 16, offsetY = 10 })
        love.graphics.setColor(accent[1], accent[2], accent[3], 0.25)
        love.graphics.setLineWidth(5)
        love.graphics.rectangle("line", r.x - 4.5, r.y - 4.5, r.width + 9, r.height + 9, R + 4, R + 4, 32)
        love.graphics.setLineWidth(1)
    else
        Theme.shadow(r.x, r.y, r.width, r.height, R, { alpha = 0.35, spread = 12, offsetY = 8 })
    end
    Theme.solid(r.x, r.y, r.width, r.height, R, { 40 / 255, 30 / 255, 22 / 255, 0.9 })

    -- Picture across the top, text strip below
    local th = r.height - CARD_TEXT_H
    Theme.withMask(function()
        love.graphics.rectangle("fill", r.x, r.y, r.width, r.height, R, R, 32)
    end, function()
        self:drawThumb(level, r.x, r.y, r.width, th, 0, card.width > 400 and 2.0 or 2.6)
        Theme.fill(r.x, r.y + th * 0.55, r.width, th * 0.45, 0, { { 0.08, 0.05, 0.03, 0 }, { 0.08, 0.05, 0.03, 0.45 } })
        love.graphics.setColor(0.94, 0.82, 0.48, 0.3)
        love.graphics.line(r.x, r.y + th + 0.5, r.x + r.width, r.y + th + 0.5)
        if not level.unlocked then
            love.graphics.setColor(20 / 255, 14 / 255, 8 / 255, 0.6)
            love.graphics.rectangle("fill", r.x, r.y, r.width, th)
        end
    end)
    if not level.unlocked then
        Theme.padlock(r.x + r.width / 2, r.y + th / 2 - 4, 30, Theme.hex("#E9DCC0"))
    end
    if level.completed then
        checkSeal(r.x + r.width - 27, r.y + 27, 17)
    end
    if self.saved and self.saved.levelId == level.id then
        giltTag("SAVED · WAVE " .. (self.saved.wave or 0), r.x + 10, r.y + 10)
    elseif level.isNew then
        giltTag("NEW", r.x + 10, r.y + 10)
    end

    -- Roman numeral + name, stars on the right
    local tx = r.x + 14
    local nameY = r.y + th + 8
    local numFont = Theme.font("caps", 13)
    Theme.setColor(Theme.colors.gold, level.unlocked and 1 or 0.6)
    local nw = Theme.print(Theme.roman(level.index) .. ".", tx, nameY + 2, numFont)
    Theme.setColor(level.unlocked and Theme.colors.text or Theme.colors.textMuted)
    Theme.print(level.name or "?", tx + nw + 6, nameY, Theme.font("caps", 16))
    if level.unlocked then
        starRow(r.x + r.width - 14, nameY + 10, 7, level.stars, Theme.colors.goldLight, { 0.94, 0.82, 0.48, 0.55 })
    end
    Theme.setColor(Theme.colors.textMuted)
    Theme.print(self:cardSubline(level), tx, nameY + 22, Theme.font("italic", 15))

    -- Outline on top of the picture
    if selected then
        Theme.outline(r.x, r.y, r.width, r.height, R, accent, 2)
    else
        Theme.outline(r.x, r.y, r.width, r.height, R, { 0.94, 0.82, 0.48, hover and 0.65 or 0.3 }, 1)
    end
    if not selected and not hover then
        Theme.solid(r.x, r.y, r.width, r.height, R, { 0.05, 0.03, 0.02, level.unlocked and 0.12 or 0.25 })
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function LevelSelectState:drawHeader(mx, my)
    Theme.backButton(self.backRect, "Camp", Theme.hit(self.backRect, mx, my))

    local x = self.backRect.x + self.backRect.width + 18
    local title = FactionArt.title(self.selectedFaction)
    Theme.setColor(Theme.colors.gold)
    -- After a prestige the eyebrow says how much tougher foes are
    local P = require('systems.prestige')
    local plevel = P.level()
    local tail = plevel > 0 and (" · Prestige " .. Theme.roman(plevel) .. ", foes +"
        .. math.floor((P.healthMult(plevel) - 1) * 100 + 0.5) .. "% health") or ""
    Theme.printTracked(((title and (title .. " · ") or "") .. "Territories" .. tail):upper(), x, 24, Theme.font("caps", 11), 3.3, "left")
    Theme.printShadowed("Choose a Battlefield", x, 40, Theme.font("caps", 28), Theme.hex("#FBE7A6"))

    -- Stars pill: this faction's stars / possible
    local numFont, wordFont = Theme.font("caps", 15), Theme.font("italic", 15)
    local num = self.starsEarned .. " / " .. self.starsMax
    local w = 16 + 18 + 8 + numFont:getWidth(num) + 8 + wordFont:getWidth("stars") + 16
    local px, py, ph = PANEL.x + PANEL.width - w, 24, 44
    Theme.glass(px, py, w, ph, ph / 2, { fill = { 40 / 255, 30 / 255, 22 / 255, 0.82 } })
    star(px + 16 + 9, py + ph / 2, 9, Theme.hex("#D9B158"), true)
    Theme.setColor(Theme.colors.text)
    Theme.print(num, px + 16 + 18 + 8, py + (ph - numFont:getHeight()) / 2, numFont)
    Theme.setColor(Theme.colors.textMuted)
    Theme.print("stars", px + 16 + 18 + 8 + numFont:getWidth(num) + 8, py + (ph - wordFont:getHeight()) / 2, wordFont)
end

function LevelSelectState:drawPanel(mx, my)
    local p = PANEL
    local level = self.selectedLevel
    Theme.parchment(p.x, p.y, p.width, p.height, 20)
    if not level then return end

    local x, w = p.x + 18, p.width - 36
    local y = p.y + 18

    -- Picture
    local th = 150
    self:drawThumb(level, x, y, w, th, 12, 2.0)
    if not level.unlocked then
        love.graphics.setColor(20 / 255, 14 / 255, 8 / 255, 0.55)
        love.graphics.rectangle("fill", x, y, w, th, 12, 12)
        Theme.padlock(x + w / 2, y + th / 2 - 4, 30, Theme.hex("#E9DCC0"))
    end
    Theme.outline(x, y, w, th, 12, { 0.24, 0.16, 0.08, 0.4 }, 1)
    y = y + th + 12

    -- Name, difficulty pips
    local nameFont = Theme.font("caps", 22)
    Theme.setColor(Theme.colors.ink)
    Theme.print(level.name or "?", x, y, nameFont)
    local d = level.difficulty or 1
    for i = 1, 3 do
        local dx = x + w - 8 - (3 - i) * 17
        if i <= d then
            Theme.diamond(dx, y + 15, 6.5, Theme.hex("#8A2219"))
        else
            love.graphics.setLineWidth(1.5)
            Theme.diamond(dx, y + 15, 5.8, Theme.hex("#8A6A32"), "line")
            love.graphics.setLineWidth(1)
        end
    end
    Theme.setColor(Theme.colors.inkMuted)
    Theme.printTracked(("Difficulty · " .. (DIFFICULTY_WORDS[d] or d)):upper(), x, y + 31, Theme.font("capsSemi", 10), 1.8, "left")
    y = y + 52

    -- Description
    local descFont = Theme.font("italic", 16)
    Theme.setColor(INK_SOFT)
    for i = 1, math.min(3, #(self.descLines or {})) do
        Theme.print(self.descLines[i], x, y, descFont)
        y = y + 21
    end
    y = y + 10

    -- Waves / start gold / lives / foe health
    -- Prestige boons and tougher foes apply here, as they do in battle
    local P = require('systems.prestige')
    local plevel = P.level()
    local pb = P.bonuses(plevel)
    local tiles = {
        { level.waves or 10, "Waves" },
        { math.floor((level.startGold or 200) * (1 + pb.startGold) + 0.5), "Start gold" },
        { (level.lives or 20) + pb.lives, "Lives" },
        { math.floor((level.hpScale or 1) * P.healthMult(plevel) * 100 + 0.5) .. "%", "Foe health" },
    }
    local tw = (w - 6 * (#tiles - 1)) / #tiles
    for i, t in ipairs(tiles) do
        local tx = x + (i - 1) * (tw + 6)
        Theme.solid(tx, y, tw, 48, 10, { 0.54, 0.42, 0.2, 0.13 })
        Theme.setColor(Theme.colors.ink)
        Theme.print(tostring(t[1]), tx + tw / 2, y + 5, Theme.font("caps", 16), "center")
        Theme.setColor(Theme.colors.inkMuted)
        Theme.print(t[2], tx + tw / 2, y + 26, Theme.font("body", 14), "center")
    end
    y = y + 48 + 14

    -- Foes (wrapping row of dots and names)
    local foeFont, noteFont = Theme.font("body", 15), Theme.font("italic", 14)
    Theme.setColor(Theme.colors.inkMuted)
    Theme.print("Foes:", x, y, foeFont)
    local indent = x + 50
    local fx, fy = indent, y
    for _, list in ipairs({ FOES, LATE_FOES }) do
        for _, f in ipairs(list) do
            local iw = 22 + foeFont:getWidth(f.name) + (f.note and noteFont:getWidth(" (" .. f.note .. ")") or 0)
            if fx > indent and fx + iw > x + w then fx, fy = indent, fy + 25 end
            foeDot(fx + 9, fy + 10, f.color)
            Theme.setColor(Theme.colors.ink)
            local tx = fx + 22 + Theme.print(f.name, fx + 22, fy, foeFont)
            if f.note then
                Theme.setColor(Theme.colors.inkMuted)
                Theme.print(" (" .. f.note .. ")", tx, fy + 1, noteFont)
            end
            fx = fx + iw + 14
        end
    end
    y = fy + 25

    -- What each foe can do (systems/enemy.lua powers), one wrapped line
    local Enemy = require('systems.enemy')
    if not self.powerParts then
        local parts = {}
        for _, id in ipairs({ "zombie", "skeleton", "orc", "necromancer", "dragon" }) do
            local names = {}
            for _, pw in ipairs(Enemy.powers(id)) do names[#names + 1] = pw.name:lower() end
            if #names > 0 then parts[#parts + 1] = Enemy.types[id].name .. ": " .. table.concat(names, ", ") end
        end
        self.powerParts = parts
    end
    -- whole entries per line, so no foe's powers split across lines
    local lines, cur = {}, nil
    for _, part in ipairs(self.powerParts) do
        local try = cur and (cur .. "  ·  " .. part) or part
        if cur and noteFont:getWidth(try) > x + w - indent then
            lines[#lines + 1] = cur
            cur = part
        else
            cur = try
        end
    end
    if cur then lines[#lines + 1] = cur end
    Theme.setColor(Theme.colors.inkMuted)
    for _, line in ipairs(lines) do
        Theme.print(line, indent, y, noteFont)
        y = y + 18
    end
    y = y + 14

    -- Best result, or why it is locked
    local bh = 40
    Theme.outline(x, y, w, bh, 12, { 0.54, 0.42, 0.2, 0.45 }, 1)
    local label = Theme.font("body", 15)
    local ty = y + (bh - label:getHeight()) / 2
    local r = level.result
    if not level.unlocked then
        Theme.padlock(x + 20, y + bh / 2 - 2, 16, Theme.hex("#8A6A32"))
        Theme.setColor(Theme.colors.ink)
        Theme.print(level.lockReason or "Locked", x + 38, ty, label)
    elseif level.completed and r then
        Theme.setColor(Theme.colors.inkMuted)
        Theme.print("Best", x + 12, ty, label)
        starRow(x + 64 + 3 * 18, y + bh / 2, 7.5, r.stars or 0, Theme.hex("#B08532"), Theme.hex("#B08532"))
        local parts = {}
        if r.lives then parts[#parts + 1] = r.lives .. " lives" end
        if r.time then parts[#parts + 1] = formatTime(r.time) end
        Theme.setColor(Theme.colors.ink)
        Theme.print(table.concat(parts, " · "), x + w - 12, ty, label, "right")
    else
        Theme.setColor(Theme.colors.inkMuted)
        Theme.print("Best", x + 12, ty, label)
        Theme.setColor(Theme.colors.ink)
        local attempts = r and r.attempts or 0
        local text = "Not yet won"
        if attempts > 0 then text = text .. " · " .. attempts .. (attempts == 1 and " attempt" or " attempts") end
        Theme.print(text, x + w - 12, ty, Theme.font("italic", 15), "right")
    end

    -- Key hints
    local m = self.marchRect
    local hf = Theme.font("italic", 14)
    local hy = m.y - 30
    local parts = { { "ARROWS", "choose" }, { "ENTER", "marches" }, { "ESC", "camp" } }
    local total = 0
    for _, part in ipairs(parts) do
        part.kw = Theme.keycapWidth(part[1])
        total = total + part.kw + 5 + hf:getWidth(part[2]) + 14
    end
    local hx = x + (w - (total - 14)) / 2
    for _, part in ipairs(parts) do
        Theme.keycap(part[1], hx, hy + 1, { light = true })
        Theme.setColor(Theme.colors.inkMuted)
        Theme.print(part[2], hx + part.kw + 5, hy, hf)
        hx = hx + part.kw + 5 + hf:getWidth(part[2]) + 14
    end

    -- March
    local enabled = self:canBegin()
    local sub
    if enabled then
        local hero = self.selectedHero and self.selectedHero.name
        local fac = FactionArt.title(self.selectedFaction)
        sub = hero and ("with " .. hero .. ", " .. fac) or fac
    else
        sub = level.lockReason or "Locked"
    end
    local label = "March to War"
    if enabled and self.saved and self.saved.levelId == level.id then
        label = "Resume Battle"
        local d = require('systems.battle_save').describe(self.saved)
        sub = "Saved at " .. (d:match("· (.+)$") or d)
    end
    Theme.giltButton(m, label, { hover = enabled and Theme.hit(m, mx, my), disabled = not enabled, sub = sub, size = 15 })
end

function LevelSelectState:draw()
    Theme.background(self.background, {
        stops = { { 0.03, 0.025, 0.015, 0.6 }, { 0.03, 0.025, 0.015, 0.9 } },
        mode = "radial", center = { 0.6, 0.4 },
    })

    local mx, my = Theme.toDesign(love.mouse.getPosition())
    Theme.pushDesign()

    self:drawHeader(mx, my)
    for _, card in ipairs(self.levelCards) do
        self:drawCard(card, Theme.hit(self:cardRect(card), mx, my))
    end
    self:drawPanel(mx, my)
    self.focus:draw()

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function LevelSelectState:itemAt(x, y)
    local mx, my = Theme.toDesign(x, y)
    if Theme.hit(self.backRect, mx, my) then return "back" end
    if Theme.hit(self.marchRect, mx, my) then return "march" end
    for _, card in ipairs(self.levelCards) do
        if Theme.hit(self:cardRect(card), mx, my) then return card.id, card end
    end
end

function LevelSelectState:mousemoved(x, y, dx, dy)
    if dx == 0 and dy == 0 then return end -- synthetic move: keep the keyboard focus
    local id = self:itemAt(x, y)
    if id == "march" and not self:canBegin() then id = nil end
    self.hoverTick(id)
    if id then self.focus:hover(id) end
end

function LevelSelectState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local id, card = self:itemAt(x, y)
    if id == "back" then
        Sfx.play("back")
        self:goBack()
    elseif id == "march" then
        self:tryStart()
    elseif card then
        self:selectLevel(card.level)
    end
end

function LevelSelectState:keypressed(key)
    if key == "escape" then
        Sfx.play("back")
        self:goBack()
        return
    end
    if key == "space" then
        self:tryStart()
        return
    end
    if self.focus:keypressed(key) then
        local cur = self.focus:current()
        if cur and cur.card then self:selectLevel(cur.card.level, true) end
    end
end

return LevelSelectState
