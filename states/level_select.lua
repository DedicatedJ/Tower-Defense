-- Battlefield select (v2): a card per level of the faction's territory on
-- the left, the chosen battlefield's details and the March button on the
-- right. Unlocks come from campaign progress: level 1 is always open, level
-- N opens when level N-1 has been won (Save.isLevelCompleted). The World map
-- (states/world_map.lua) builds on this screen.
-- Laid out at 1280 x 720 (Theme.pushDesign scales it to the window).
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
local GRID = { x = 40, y = 92, width = 800, height = 600, gap = 16 }
local PANEL = { x = 860, y = 92, width = 380, height = 600 }
local CARD_TEXT_H = 54
local BEST_H = 40 -- the panel's best result box
-- Where each card's picture looks on the campaign map when the level has
-- no thumbnail of its own (fx, fy focus)
local MAP_FOCUS = { { 0.2, 0.45 }, { 0.5, 0.28 }, { 0.8, 0.2 }, { 0.3, 0.7 }, { 0.65, 0.6 }, { 0.85, 0.75 } }
local DIFFICULTY_WORDS = { "Gentle", "Hardened", "Deadly", "Merciless" }

-- Waves, gold, lives and foe health come from data/levels.lua. The foe
-- mix comes from GameState:generateWaveEnemies, the same on every field.
-- Foe dots on the level card: plural name and dot colors per foe type.
-- Which foes come, and from which wave, is read from data/waves.lua.
local FOE_STYLE = {
    zombie = { name = "Zombies", color = { Theme.hex("#B8C79A"), Theme.hex("#5E6E3A") } },
    skeleton = { name = "Skeletons", color = { Theme.hex("#FFFDF2"), Theme.hex("#BDB59C") } },
    orc = { name = "Orcs", color = { Theme.hex("#E0907A"), Theme.hex("#8A3A28") } },
    necromancer = { name = "Necromancers", color = { Theme.hex("#C79AE8"), Theme.hex("#5A2A80") } },
    dragon = { name = "Dragons", color = { Theme.hex("#F08A6A"), Theme.hex("#8A2219") } },
    banshee = { name = "Banshees", color = { Theme.hex("#E6F0F8"), Theme.hex("#8A9CB0") } },
    goblin = { name = "Goblins", color = { Theme.hex("#E8CC6A"), Theme.hex("#8A6A18") } },
    shaman = { name = "Shamans", color = { Theme.hex("#7FD8CC"), Theme.hex("#2A6A64") } },
    troll = { name = "Trolls", color = { Theme.hex("#AEB8C8"), Theme.hex("#4A5468") } },
    wisp = { name = "Wisps", color = { Theme.hex("#DDF5A0"), Theme.hex("#6A8A2A") } },
    golem = { name = "Stone Golems", color = { Theme.hex("#B8B4A4"), Theme.hex("#5A5648") } },
    harpy = { name = "Harpies", color = { Theme.hex("#D89A6A"), Theme.hex("#7A3E1E") } },
    -- The Unbound
    wraith = { name = "Wraiths", color = { Theme.hex("#C9D6E6"), Theme.hex("#4A5A78") } },
    rift_sapper = { name = "Rift Sappers", color = { Theme.hex("#B08AE0"), Theme.hex("#3E2468") } },
    husk = { name = "Husks", color = { Theme.hex("#C4BCB0"), Theme.hex("#5C544A") } },
    rift_hound = { name = "Rift Hounds", color = { Theme.hex("#A0B4F0"), Theme.hex("#343E86") } },
    voidplate = { name = "Voidplates", color = { Theme.hex("#8A90A0"), Theme.hex("#23262E") } },
    shardwing = { name = "Shardwings", color = { Theme.hex("#A8F0F0"), Theme.hex("#2E7A8A") } },
    brood_mother = { name = "Brood Mothers", color = { Theme.hex("#E09AB8"), Theme.hex("#6E2446") } },
    hollow_priest = { name = "Hollow Priests", color = { Theme.hex("#F0E2B0"), Theme.hex("#7A6430") } },
}
LevelSelectState.FOE_STYLE = FOE_STYLE
LevelSelectState.DIFFICULTY_WORDS = DIFFICULTY_WORDS

local function levelFoes(level)
    local list = {}
    for _, r in ipairs(require('data.waves').roster(level.id, level.waves)) do
        local st = FOE_STYLE[r.type] or { name = r.type, color = { Theme.hex("#CCCCCC"), Theme.hex("#666666") } }
        list[#list + 1] = { type = r.type, name = st.name, color = st.color,
            note = r.first > 1 and ("wave " .. r.first .. "+") or nil }
    end
    return list
end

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
        level.bonus = level.result and level.result.bonus or false
        level.isNew = level.unlocked and not level.completed
        self.starsEarned = self.starsEarned + Save.starsOf(level.result)
        self.starsMax = self.starsMax + Save.starsMax(level.id)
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
    self.backRect = { x = 40, y = 24, width = 104, height = 44 }
    self.marchRect = { x = PANEL.x + 18, y = PANEL.y + PANEL.height - 18 - 54, width = PANEL.width - 36, height = 54 }

    self.levelCards = {}
    local n = #self.levels
    -- Two columns, three from 5 maps up (roadmap step 8); a card's map
    -- picture keeps the battlefield's 16:9 shape. An odd last card sits
    -- centered under the others.
    local cols = n <= 1 and 1 or (n <= 4 and 2 or 3)
    local rows = math.max(1, math.ceil(n / cols))
    local cw = (GRID.width - (cols - 1) * GRID.gap) / cols
    local ch = math.min(cw * 9 / 16 + CARD_TEXT_H, (GRID.height - (rows - 1) * GRID.gap) / rows)
    for i, level in ipairs(self.levels) do
        local col = (i - 1) % cols
        local row = math.floor((i - 1) / cols)
        local lone = cols > 1 and i == n and col == 0
        table.insert(self.levelCards, {
            id = "card" .. i,
            level = level,
            index = i,
            x = lone and (GRID.x + (GRID.width - cw) / 2) or (GRID.x + col * (cw + GRID.gap)),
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

-- The saved battle (systems/battle_save.lua), also one on another screen's
-- maps: starting any battle discards it, so startLevel asks first
function LevelSelectState:savedBattle()
    return require('systems.battle_save').read()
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

    local info = { name = level.name, areaName = self:areaName(), index = level.index }
    local faction, hero = self.selectedFaction, self.selectedHero
    local function begin()
        local gameState = require('states.game').new()
        gameState:setup(faction, hero, level.id, info)
        Gamestate.switch(gameState)
    end
    -- The story card comes first on a map's first attempt (states/story_card.lua)
    local StoryCard = require('states.story_card')
    if StoryCard.due(level.id) then
        Gamestate.switch(StoryCard.new(level, info, begin))
    else
        begin()
    end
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

-- Row of the level's stars ending at x (right aligned): the three rules',
-- then the bonus objective's where there is one. Returns its width.
local function starRow(rightX, cy, r, level, onColor, offColor)
    local step, n = r * 2 + 4, Save.starsMax(level.id)
    local x0 = rightX - step * n + step / 2
    for i = 1, n do
        local on = i <= level.stars or i == 4 and level.bonus == true
        Theme.star(x0 + (i - 1) * step, cy, r, on and onColor or offColor, on)
    end
    return step * n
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

-- The font for a map name: `size`, or the first smaller one down to `least`
-- that shows the whole name in `room` pixels
function LevelSelectState.nameFont(name, room, size, least)
    for s = size, least, -1 do
        local font = Theme.font("caps", s)
        if font:getWidth(name) <= room or s == least then return font end
    end
end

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
    -- the name band grows with the subline under the text size setting
    local th = r.height - CARD_TEXT_H - math.floor((Theme.textSize(15) - 15) * 1.4 + 0.5)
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
        Theme.checkSeal(r.x + r.width - 27, r.y + 27, 17)
    end
    if self.saved and self.saved.levelId == level.id then
        Theme.giltTag("SAVED · WAVE " .. (self.saved.wave or 0), r.x + 10, r.y + 10)
    elseif level.isNew then
        Theme.giltTag("NEW", r.x + 10, r.y + 10)
    end

    -- Roman numeral + name, then the subline with the stars on its right: a
    -- three-column card is too narrow for a long name and the stars in one row
    local tx, inner = r.x + 14, r.width - 28
    local nameY = r.y + th + 8
    local numFont = Theme.font("caps", 13)
    Theme.setColor(Theme.colors.gold, level.unlocked and 1 or 0.6)
    local nw = Theme.print(Theme.roman(level.index) .. ".", tx, nameY + 2, numFont)
    Theme.setColor(level.unlocked and Theme.colors.text or Theme.colors.textMuted)
    local name, room = level.name or "?", inner - nw - 6
    local nameFont = LevelSelectState.nameFont(name, room, 16, 14)
    local drop = Theme.font("caps", 16):getAscent() - nameFont:getAscent()
    Theme.print(Theme.ellipsize(name, nameFont, room), tx + nw + 6, nameY + drop, nameFont)
    local subFont = Theme.font("italic", 15)
    local subY = math.min(nameY + 22, r.y + r.height - subFont:getHeight() + 1)
    local subW = inner
    if level.unlocked then
        subW = inner - 8 - starRow(r.x + r.width - 14, subY + subFont:getHeight() / 2, 6, level,
            Theme.colors.goldLight, { 0.94, 0.82, 0.48, 0.55 })
    end
    Theme.setColor(Theme.colors.textMuted)
    Theme.print(Theme.ellipsize(self:cardSubline(level), subFont, subW), tx, subY, subFont)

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

    self:drawStarsPill()
end

-- Stars pill: this faction's stars / possible on this screen's maps
function LevelSelectState:drawStarsPill()
    local numFont, wordFont = Theme.font("caps", 15), Theme.font("italic", 15)
    local num = self.starsEarned .. " / " .. self.starsMax
    local w = 16 + 18 + 8 + numFont:getWidth(num) + 8 + wordFont:getWidth("stars") + 16
    local px, py, ph = PANEL.x + PANEL.width - w, 24, 44
    Theme.glass(px, py, w, ph, ph / 2, { fill = { 40 / 255, 30 / 255, 22 / 255, 0.82 } })
    Theme.star(px + 16 + 9, py + ph / 2, 9, Theme.hex("#D9B158"), true)
    Theme.setColor(Theme.colors.text)
    Theme.print(num, px + 16 + 18 + 8, py + (ph - numFont:getHeight()) / 2, numFont)
    Theme.setColor(Theme.colors.textMuted)
    Theme.print("stars", px + 16 + 18 + 8 + numFont:getWidth(num) + 8, py + (ph - wordFont:getHeight()) / 2, wordFont)
end

-- The panel's foe block: a wrapping row of dots and names, then what each foe
-- can do (systems/enemy.lua powers), whole entries per line. Measured before
-- drawing, because the picture above it takes what height is left.
-- wide: rows after the first, and the powers, use the panel's full width.
function LevelSelectState:foeLayout(level, w, wide)
    local font, noteFont = Theme.font("body", 15), Theme.font("italic", 14)
    local first, rowPitch, linePitch = 50, 25, Theme.pitch(18, 14)
    local indent = wide and 0 or first
    local dots, lines, cur = {}, {}, nil
    local fx, row = first, 0
    local Enemy = require('systems.enemy')
    for _, f in ipairs(levelFoes(level)) do
        local note = f.note and (" (" .. f.note .. ")") or nil
        local iw = 22 + font:getWidth(f.name) + (note and noteFont:getWidth(note) or 0)
        if fx > indent and fx + iw > w then fx, row = indent, row + 1 end
        dots[#dots + 1] = { x = fx, y = row * rowPitch, name = f.name, color = f.color, note = note }
        fx = fx + iw + 14
        local names = {}
        for _, pw in ipairs(Enemy.powers(f.type)) do names[#names + 1] = pw.name:lower() end
        if #names > 0 then
            local part = Enemy.types[f.type].name .. ": " .. table.concat(names, ", ")
            local try = cur and (cur .. "  ·  " .. part) or part
            if cur and noteFont:getWidth(try) > w - indent then
                lines[#lines + 1] = cur
                cur = part
            else
                cur = try
            end
        end
    end
    if cur then lines[#lines + 1] = cur end
    return { dots = dots, lines = lines, total = #lines, rows = row + 1, font = font, noteFont = noteFont, indent = indent,
        rowPitch = rowPitch, linePitch = linePitch, height = (row + 1) * rowPitch + #lines * linePitch }
end

-- The lowest the best result may reach: just above the key hints, or above
-- the March button when the panel has no room for the hints
function LevelSelectState:panelLimit(noHints)
    return self.marchRect.y - (noHints and 10 or 36)
end

function LevelSelectState:drawPanel(mx, my)
    local p = PANEL
    local level = self.selectedLevel
    Theme.parchment(p.x, p.y, p.width, p.height, 20)
    if not level then return end

    local x, w = p.x + 18, p.width - 36
    local y = p.y + 18

    -- A long foe list (or large text) takes room in steps: the picture gives
    -- up height (the card shows the whole map anyway), the foes use the full
    -- width, the key hints go, and last the foes' power lines are cut
    local descN = math.min(3, #(self.descLines or {}))
    local bonus = require('data.objectives').text(level.id)
    local bonusH = bonus and Theme.pitch(24, 15) or 0
    local fixed = 52 + descN * Theme.pitch(21, 16) + 10 + 62 + bonusH + 14 + BEST_H
    local foes = self:foeLayout(level, w)
    local noHints = false
    local function room() return self:panelLimit(noHints) - y - fixed - foes.height end
    if room() < 60 + 12 then foes = self:foeLayout(level, w, true) end
    if room() < 0 then noHints = true end
    while room() < 0 and #foes.lines > 0 do
        foes.lines[#foes.lines] = nil
        foes.height = foes.height - foes.linePitch
    end
    self.panelNoHints, self.panelCut = noHints, foes.total - #foes.lines
    local th = math.min(108, room() - 12)
    if th >= 24 then
        self:drawThumb(level, x, y, w, th, 12, 2.0)
        if not level.unlocked then
            love.graphics.setColor(20 / 255, 14 / 255, 8 / 255, 0.55)
            love.graphics.rectangle("fill", x, y, w, th, 12, 12)
            Theme.padlock(x + w / 2, y + th / 2 - 4, math.min(30, th - 10), Theme.hex("#E9DCC0"))
        end
        Theme.outline(x, y, w, th, 12, { 0.24, 0.16, 0.08, 0.4 }, 1)
        y = y + th + 12
    end

    -- Name, difficulty pips
    local name = level.name or "?"
    local nameFont = LevelSelectState.nameFont(name, w - 64, 22, 18)
    Theme.setColor(Theme.colors.ink)
    Theme.print(name, x, y + Theme.font("caps", 22):getAscent() - nameFont:getAscent(), nameFont)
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
    for i = 1, descN do
        Theme.print(self.descLines[i], x, y, descFont)
        y = y + Theme.pitch(21, 16)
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

    -- The optional role objective: its star, the task, the role it suits
    if bonus then
        local font, roleFont = Theme.font("body", 15), Theme.font("italic", 14)
        local role = require('data.objectives').ROLES[require('data.objectives').get(level.id).kind]
        Theme.star(x + 8, y + 7, 7, Theme.hex("#B08532"), level.bonus == true)
        Theme.setColor(Theme.colors.ink)
        local tw2 = Theme.print(bonus, x + 22, y - 2, font)
        Theme.setColor(Theme.colors.inkMuted)
        if 22 + tw2 + 12 + roleFont:getWidth(role) <= w then Theme.print(role, x + w, y - 1, roleFont, "right") end
        self.bonusWidth = 22 + tw2
        y = y + bonusH
    end

    -- Foes (wrapping row of dots and names)
    Theme.setColor(Theme.colors.inkMuted)
    Theme.print("Foes:", x, y, foes.font)
    for _, f in ipairs(foes.dots) do
        local fx, fy = x + f.x, y + f.y
        foeDot(fx + 9, fy + 10, f.color)
        Theme.setColor(Theme.colors.ink)
        local tx = fx + 22 + Theme.print(f.name, fx + 22, fy, foes.font)
        if f.note then
            Theme.setColor(Theme.colors.inkMuted)
            Theme.print(f.note, tx, fy + 1, foes.noteFont)
        end
    end
    y = y + foes.rows * foes.rowPitch
    Theme.setColor(Theme.colors.inkMuted)
    for _, line in ipairs(foes.lines) do
        Theme.print(line, x + foes.indent, y, foes.noteFont)
        y = y + foes.linePitch
    end
    y = y + 14
    self.panelBottom = y + BEST_H

    -- Best result, or why it is locked
    local bh = BEST_H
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
        starRow(x + 64 + Save.starsMax(level.id) * 19, y + bh / 2, 7.5, level, Theme.hex("#B08532"), Theme.hex("#B08532"))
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
    if not noHints then
        Theme.keyHints({ { "ARROWS", "choose" }, { "ENTER", "marches" }, { "ESC", "camp" } }, x + w / 2, m.y - 28,
            { font = Theme.font("italic", 14), color = Theme.colors.inkMuted, light = true, gap = 5, spacing = 14 })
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
