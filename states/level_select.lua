-- Battlefield select: one card per level of the faction's territory, then
-- "Begin Battle". Laid out at 1024 x 768 (Theme.designTransform scales it).

local LevelSelectState = {}
LevelSelectState.__index = LevelSelectState

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'
local Error = require 'utils.error'
local Theme = require 'systems.theme'
local FactionArt = require 'data.faction_art'

local CARD = { width = 272, gap = 28, top = 148, height = 408, thumbH = 168 }
-- Where each card's picture looks on the campaign map when the level has
-- no thumbnail of its own (fx, fy focus)
local MAP_FOCUS = { { 0.2, 0.45 }, { 0.5, 0.28 }, { 0.8, 0.2 } }
local DIFFICULTY_WORDS = { "Gentle", "Hardened", "Deadly" }

function LevelSelectState.new()
    local self = setmetatable({}, LevelSelectState)
    self.selectedFaction = nil
    self.selectedHero = nil
    self.levels = {}
    self.levelCards = {}
    self.selectedLevel = nil
    self.fadeAlpha = 0
    self.timer = Timer.new()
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
    self:createUI()

    -- Start with the first playable battlefield chosen
    for _, level in ipairs(self.levels) do
        if level.unlocked then
            self.selectedLevel = level
            break
        end
    end
end

function LevelSelectState:loadLevels()
    -- Load levels based on faction
    local Map = require('systems.map')
    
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
        -- Create a default id based on the name if available
        if self.selectedFaction.name then
            self.selectedFaction.id = string.lower(self.selectedFaction.name)
        else
            self.selectedFaction.id = "default"
        end
        print("Faction ID created: " .. self.selectedFaction.id)
    end
    
    -- Get map presets from the Map module
    local mapPresets = {}
    local factionId = string.lower(self.selectedFaction.id)
    
    -- Match faction ID (allow for more flexible matching)
    if factionId == "radiant" or factionId:find("radiant") or factionId:find("light") then
        mapPresets = {
            {
                id = "sunlit_meadows",
                name = "Sunlit Meadows",
                description = "Open fields with multiple paths",
                difficulty = 1,
                unlocked = true,
                image = "assets/levels/sunlit_meadows_thumb.png"
            },
            {
                id = "crystal_spires",
                name = "Crystal Spires",
                description = "Elevated platforms with bridges",
                difficulty = 2,
                unlocked = true,
                image = "assets/levels/crystal_spires_thumb.png"
            },
            {
                id = "celestial_citadel",
                name = "Celestial Citadel",
                description = "Circular, central defensive point",
                difficulty = 3,
                unlocked = false,
                image = "assets/levels/celestial_citadel_thumb.png"
            }
        }
    elseif factionId == "shadow" or factionId:find("shadow") or factionId:find("dark") then
        mapPresets = {
            {
                id = "haunted_forest",
                name = "Haunted Forest",
                description = "Winding paths with dense trees",
                difficulty = 1,
                unlocked = true,
                image = "assets/levels/haunted_forest_thumb.png"
            },
            {
                id = "obsidian_caves",
                name = "Obsidian Caves",
                description = "Narrow tunnels with limited tower spots",
                difficulty = 2,
                unlocked = true,
                image = "assets/levels/obsidian_caves_thumb.png"
            },
            {
                id = "necropolis",
                name = "Necropolis",
                description = "Maze-like with teleportation portals",
                difficulty = 3,
                unlocked = false,
                image = "assets/levels/necropolis_thumb.png"
            }
        }
    elseif factionId == "twilight" or factionId:find("twilight") or factionId:find("balance") then
        mapPresets = {
            {
                id = "misty_borderlands",
                name = "Misty Borderlands",
                description = "Shifting fog reveals/hides paths",
                difficulty = 1,
                unlocked = true,
                image = "assets/levels/misty_borderlands_thumb.png"
            },
            {
                id = "ethereal_ruins",
                name = "Ethereal Ruins",
                description = "Destructible environments change pathing",
                difficulty = 2,
                unlocked = true,
                image = "assets/levels/ethereal_ruins_thumb.png"
            },
            {
                id = "nexus_of_balance",
                name = "Nexus of Balance",
                description = "Dynamic, alternates light/dark zones",
                difficulty = 3,
                unlocked = false,
                image = "assets/levels/nexus_of_balance_thumb.png"
            }
        }
    else
        -- Default maps for any other faction or fallback
        mapPresets = {
            {
                id = "training_grounds",
                name = "Training Grounds",
                description = "Basic level for learning the game",
                difficulty = 1,
                unlocked = true,
                image = "assets/levels/training_grounds_thumb.png"
            },
            {
                id = "wilderness",
                name = "Wilderness",
                description = "Standard map with varied terrain",
                difficulty = 2,
                unlocked = true,
                image = "assets/levels/wilderness_thumb.png"
            },
            {
                id = "ancient_ruins",
                name = "Ancient Ruins",
                description = "Advanced map with complex paths",
                difficulty = 3,
                unlocked = false,
                image = "assets/levels/ancient_ruins_thumb.png"
            }
        }
    end
    
    -- Create fallback thumbnails directory if it doesn't exist
    if not love.filesystem.getInfo("assets/levels") then
        love.filesystem.createDirectory("assets/levels")
    end
    
    -- Load level thumbnails
    for _, level in ipairs(mapPresets) do
        -- Check if image path exists
        if level.image and love.filesystem.getInfo(level.image) then
            local success, result = Error.pcall(function()
                level.thumbnail = love.graphics.newImage(level.image)
            end)
            
            if not success then
                level.thumbnail = nil
            end
        else
            -- Try alternative paths
            local alternativePaths = {
                "sprites/levels/" .. level.id .. ".jpg",
                "sprites/levels/" .. level.id .. ".png",
                "sprites/ui/level_placeholder.png"
            }
            
            for _, path in ipairs(alternativePaths) do
                if love.filesystem.getInfo(path) then
                    local success, result = Error.pcall(function()
                        level.thumbnail = love.graphics.newImage(path)
                    end)
                    
                    if success then
                        break
                    end
                end
            end
        end
        
        table.insert(self.levels, level)
    end
    
    if #self.levels == 0 then
        Error.handle(Error.TYPES.GAME, "NO_LEVELS", "No levels found for faction: " .. tostring(self.selectedFaction.id))
    end
end

function LevelSelectState:createUI()
    self.backRect = { x = 40, y = 30, width = 104, height = 44 }
    self.beginRect = { x = Theme.DESIGN_W / 2 - 150, y = 636, width = 300, height = 52 }

    self.levelCards = {}
    local n = #self.levels
    local totalW = n * CARD.width + math.max(0, n - 1) * CARD.gap
    local startX = (Theme.DESIGN_W - totalW) / 2
    local descFont = Theme.font("italic", 15)
    for i, level in ipairs(self.levels) do
        table.insert(self.levelCards, {
            level = level,
            index = i,
            x = startX + (i - 1) * (CARD.width + CARD.gap),
            y = CARD.top,
            width = CARD.width,
            height = CARD.height,
            yOffset = 0,
            descLines = Theme.wrap(level.description or "", descFont, CARD.width - 40),
        })
    end
end

function LevelSelectState:cardRect(card)
    return { x = card.x, y = card.y + (card.yOffset or 0), width = card.width, height = card.height }
end

function LevelSelectState:goBack()
    local hubState = require('states.hub').new()
    hubState:setup(self.selectedFaction, self.selectedHero)
    Gamestate.switch(hubState)
end

function LevelSelectState:startLevel()
    if not self.selectedLevel or not self.selectedLevel.unlocked then return end

    local gameState = require('states.game').new()
    gameState:setup(self.selectedFaction, self.selectedHero, self.selectedLevel.id)
    Gamestate.switch(gameState)
end

function LevelSelectState:selectLevel(level)
    self.selectedLevel = level
end

function LevelSelectState:enter()
    self.timer:clear()
    self.fadeAlpha = 1
    self.timer:tween(0.5, self, { fadeAlpha = 0 }, 'out-quad')
    for i, card in ipairs(self.levelCards) do
        card.yOffset = 40
        self.timer:tween(0.35 + i * 0.08, card, { yOffset = 0 }, 'out-quad')
    end
end

function LevelSelectState:update(dt)
    self.timer:update(dt)
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

function LevelSelectState:drawCard(card, hover)
    local r = self:cardRect(card)
    local level = card.level
    local selected = level == self.selectedLevel
    local accent = Theme.factionColors[self:factionId()] or Theme.colors.goldLight

    if selected then
        Theme.shadow(r.x, r.y, r.width, r.height, 20, { alpha = 0.5, spread = 18, offsetY = 12 })
        love.graphics.setColor(accent[1], accent[2], accent[3], 0.14)
        love.graphics.setLineWidth(5)
        love.graphics.rectangle("line", r.x - 2.5, r.y - 2.5, r.width + 5, r.height + 5, 22, 22, 32)
        love.graphics.setLineWidth(1)
    else
        Theme.shadow(r.x, r.y, r.width, r.height, 20, { alpha = 0.35, spread = 14, offsetY = 10 })
    end
    Theme.solid(r.x, r.y, r.width, r.height, 20, { 30 / 255, 22 / 255, 16 / 255, 0.86 })
    if selected then
        Theme.outline(r.x, r.y, r.width, r.height, 20, accent, 1.5)
    else
        Theme.outline(r.x, r.y, r.width, r.height, 20, { 0.83, 0.67, 0.31, hover and 0.6 or 0.28 }, 1)
    end

    -- Picture: the level's own thumbnail, else a different corner of the
    -- campaign map for each card
    local tx, ty, tw, th = r.x + 12, r.y + 12, r.width - 24, CARD.thumbH
    Theme.withMask(function()
        love.graphics.rectangle("fill", tx, ty, tw, th, 14, 14, 24)
    end, function()
        if level.thumbnail then
            Theme.drawCover(level.thumbnail, tx, ty, tw, th)
        elseif self.background then
            local focus = MAP_FOCUS[card.index] or { 0.5, 0.5 }
            Theme.drawCover(self.background, tx, ty, tw, th, focus[1], focus[2], 1, 2.4)
        else
            Theme.fill(tx, ty, tw, th, 0, Theme.stops.parchment)
        end
        Theme.fill(tx, ty + th * 0.45, tw, th * 0.55, 0, { { 0.08, 0.05, 0.03, 0 }, { 0.08, 0.05, 0.03, 0.55 } })
        if not level.unlocked then
            love.graphics.setColor(0.05, 0.03, 0.02, 0.6)
            love.graphics.rectangle("fill", tx, ty, tw, th)
        end
    end)
    Theme.outline(tx, ty, tw, th, 14, { 0.94, 0.82, 0.48, 0.45 }, 1)
    if not level.unlocked then
        Theme.padlock(tx + tw / 2, ty + th / 2 - 8, 36)
    end

    local cx = r.x + r.width / 2
    Theme.seal(cx, ty + th, 20, Theme.roman(card.index), Theme.font("caps", 15))

    -- Name and description
    Theme.setColor(level.unlocked and Theme.colors.textBright or Theme.colors.textMuted)
    Theme.printTracked((level.name or "?"):upper(), cx, r.y + 210, Theme.font("caps", 18), 1.2, "center")
    local descFont = Theme.font("italic", 15)
    Theme.setColor(Theme.hex("#D6C4A4"))
    for i = 1, math.min(#card.descLines, 3) do
        Theme.print(card.descLines[i], cx, r.y + 240 + (i - 1) * 19, descFont, "center")
    end

    -- Difficulty
    local d = level.difficulty or 1
    Theme.setColor(Theme.colors.textMuted)
    Theme.printTracked("DIFFICULTY", cx, r.y + 306, Theme.font("capsSemi", 10), 2, "center")
    for i = 1, 3 do
        local dx = cx + (i - 2) * 22
        if i <= d then
            Theme.diamond(dx, r.y + 332, 7, Theme.colors.gold)
        else
            love.graphics.setLineWidth(1.2)
            Theme.diamond(dx, r.y + 332, 7, { 0.83, 0.67, 0.31, 0.5 }, "line")
            love.graphics.setLineWidth(1)
        end
    end
    Theme.setColor(Theme.colors.textMuted)
    Theme.print(DIFFICULTY_WORDS[d] or "", cx, r.y + 346, Theme.font("italic", 15), "center")

    -- Status line
    local statusFont = Theme.font("capsSemi", 11)
    if not level.unlocked then
        Theme.setColor(Theme.colors.textMuted)
        Theme.print("Win the previous battle to unlock", cx, r.y + 374, Theme.font("italic", 15), "center")
    elseif selected then
        Theme.setColor(accent)
        Theme.printTracked("CHOSEN", cx, r.y + 376, statusFont, 2.4, "center")
    end

    if not selected and not hover then
        Theme.solid(r.x, r.y, r.width, r.height, 20, { 0.05, 0.03, 0.02, 0.18 })
    end
    love.graphics.setColor(1, 1, 1, 1)
end

local function drawSwords(cx, cy, color)
    Theme.setColor(color)
    love.graphics.setLineWidth(2)
    love.graphics.line(cx - 7, cy - 7, cx + 6, cy + 6)
    love.graphics.line(cx + 7, cy - 7, cx - 6, cy + 6)
    love.graphics.line(cx + 2, cy + 7, cx + 7, cy + 2)
    love.graphics.line(cx - 2, cy + 7, cx - 7, cy + 2)
    love.graphics.line(cx + 6, cy + 6, cx + 9, cy + 9)
    love.graphics.line(cx - 6, cy + 6, cx - 9, cy + 9)
    love.graphics.setLineWidth(1)
end

function LevelSelectState:factionId()
    local f = self.selectedFaction
    return f and f.id and f.id:lower() or nil
end

function LevelSelectState:canBegin()
    return self.selectedLevel ~= nil and self.selectedLevel.unlocked
end

function LevelSelectState:draw()
    Theme.background(self.background, {
        stops = { { 0.055, 0.04, 0.03, 0.66 }, { 0.055, 0.04, 0.03, 0.86 } },
    })

    local mx, my = Theme.toDesign(love.mouse.getPosition())
    Theme.pushDesign()

    Theme.backButton(self.backRect, "Camp", Theme.hit(self.backRect, mx, my))
    local title = FactionArt.title(self.selectedFaction)
    Theme.header(Theme.DESIGN_W / 2, (title and (title .. " · ") or "") .. "Territories", "Choose Your Battlefield")

    for _, card in ipairs(self.levelCards) do
        self:drawCard(card, Theme.hit(self:cardRect(card), mx, my))
    end

    -- Selected battlefield line
    local cx = Theme.DESIGN_W / 2
    local level = self.selectedLevel
    if level then
        local lead = "Battlefield: "
        local name = (level.name or "?") .. "  ·  " .. (DIFFICULTY_WORDS[level.difficulty or 1] or "")
        local leadFont, nameFont = Theme.font("italic", 16), Theme.font("capsSemi", 15)
        local w = leadFont:getWidth(lead) + nameFont:getWidth(name)
        Theme.setColor(Theme.hex("#D6C4A4"))
        Theme.print(lead, cx - w / 2, 594, leadFont)
        Theme.setColor(Theme.colors.textBright)
        Theme.print(name, cx - w / 2 + leadFont:getWidth(lead), 596, nameFont)
    else
        Theme.setColor(Theme.hex("#D6C4A4"))
        Theme.print("Choose a battlefield", cx, 594, Theme.font("italic", 16), "center")
    end

    -- Begin Battle, with ornament lines on both sides
    local m = self.beginRect
    local enabled = self:canBegin()
    Theme.giltButton(m, "", { hover = enabled and Theme.hit(m, mx, my), disabled = not enabled })
    local font = Theme.font("caps", 15)
    local label = "BEGIN BATTLE"
    local textW = Theme.trackedWidth(label, font, 1.8)
    local groupX = m.x + (m.width - (textW + 28)) / 2
    drawSwords(groupX + 9, m.y + m.height / 2, { 0.16, 0.1, 0.03, enabled and 1 or 0.5 })
    Theme.setColor(Theme.colors.inkButton, enabled and 1 or 0.5)
    Theme.printTracked(label, groupX + 28, m.y + (m.height - font:getHeight()) / 2, font, 1.8, "left")
    local midY = m.y + m.height / 2
    Theme.setColor(Theme.colors.gold)
    love.graphics.line(m.x - 128, midY, m.x - 32, midY)
    love.graphics.line(m.x + m.width + 32, midY, m.x + m.width + 128, midY)
    Theme.diamond(m.x - 24, midY, 6, Theme.colors.gold)
    Theme.diamond(m.x + m.width + 24, midY, 6, Theme.colors.gold)

    love.graphics.pop()

    if self.fadeAlpha > 0 then
        love.graphics.setColor(0, 0, 0, self.fadeAlpha)
        love.graphics.rectangle("fill", 0, 0, love.graphics.getWidth(), love.graphics.getHeight())
    end
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function LevelSelectState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local mx, my = Theme.toDesign(x, y)

    if Theme.hit(self.backRect, mx, my) then
        playSound('sfx', 'buttonClick')
        self:goBack()
        return
    end
    if Theme.hit(self.beginRect, mx, my) then
        if self:canBegin() then
            playSound('sfx', 'buttonClick')
            self:startLevel()
        end
        return
    end
    for _, card in ipairs(self.levelCards) do
        if Theme.hit(self:cardRect(card), mx, my) then
            self:selectLevel(card.level)
            return
        end
    end
end

function LevelSelectState:keypressed(key)
    if key == "escape" then
        self:goBack()
    elseif key == "left" or key == "right" then
        local current = 0
        for i, level in ipairs(self.levels) do
            if level == self.selectedLevel then current = i end
        end
        local step = key == "left" and -1 or 1
        local nextIndex = math.max(1, math.min(#self.levels, (current == 0 and 1 or current + step)))
        if self.levels[nextIndex] then
            self:selectLevel(self.levels[nextIndex])
        end
    elseif key == "return" or key == "kpenter" or key == "space" then
        self:startLevel()
    end
end

return LevelSelectState
