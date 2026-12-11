local GameState = {}
GameState.__index = GameState

-- The map plate is drawn at this offset from the window's top-left corner,
-- below the top bar and left of the Armory panel (see initUI for the layout).
GameState.MAP_OFFSET_X = 8
GameState.MAP_OFFSET_Y = 56

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'
local Error = require 'utils.error'
local Theme = require 'systems.theme'
local FactionArt = require 'data.faction_art'

function GameState.new()
    local self = setmetatable({}, GameState)
    
    -- Game properties
    self.map = nil
    self.heroes = {}
    self.towers = {}
    self.enemies = {}
    self.projectiles = {}
    self.resources = 200
    self.lives = 20
    self.wave = 0
    self.waveInProgress = false
    self.currentHero = nil
    self.selectedFaction = nil
    self.selectedTower = nil
    self.placingTower = false
    -- Not `gameOver`: an instance field with that name would shadow the
    -- GameState:gameOver() method and make every call to it crash.
    self.isGameOver = false
    self.victory = false
    
    -- UI properties
    self.buttons = {}
    self.tooltip = nil
    self.waveTimer = 0
    self.waveDelay = 30
    
    -- Timer for game events
    self.timer = Timer.new()
    
    return self
end

-- HUMP calls init() with no arguments the first time a state is switched to.
-- Callers that have real data call setup(...) before switching; init() only
-- fills in defaults when that didn't happen.
function GameState:init()
    if not self.isSetUp then
        self:setup()
    end
end

function GameState:setup(selectedFaction, selectedHero)
    self.isSetUp = true
    self.map = nil
    self.grid = nil
    self.tileSize = 32
    self.selectedFaction = selectedFaction or "human"
    self.selectedHero = selectedHero
    self.resources = 200
    self.lives = 20
    self.maxLives = 20
    self.wave = 0
    self.waveTotal = 0
    self.maxWaves = 10
    self.waveInProgress = false
    -- Not `gameOver`: an instance field with that name would shadow the
    -- GameState:gameOver() method and make every call to it crash.
    self.isGameOver = false
    self.towers = {}
    self.enemies = {}
    self.projectiles = {}
    self.effects = {} -- Add effects array
    self.selectedTower = nil
    self.towerPreview = nil
    self.towerData = {}
    self.enemySpawnTimer = 0
    self.enemySpawnDelay = 1.5
    self.waveEnemies = {}
    self.tooltip = nil
    self.errorMessages = {}
    
    -- Set default fonts if global fonts are not available
    if not gFonts then
        self.fonts = {
            small = love.graphics.newFont(12),
            medium = love.graphics.newFont(18),
            large = love.graphics.newFont(24),
            title = love.graphics.newFont(36)
        }
    else
        self.fonts = gFonts
    end
    
    -- Load map
    self:loadMap("level1")
    
    -- Load tower data
    self:loadTowerData()
    
    -- Initialize UI
    self:initUI()
    
    -- Initialize enemy system
    require("systems.enemy").init()
    
    -- Initialize tower system
    require("systems.tower").init()
end

function GameState:initMap()
    local success, result = Error.pcall(function()
        local Map = require('systems.map')
        self.map = Map.new('map1')
        
        -- Add fallback rendering if map fails to load properly
        if not self.map or not self.map.map then
            -- Create a default grid-based map
            self:createDefaultMap()
        end
    end)
    
    if not success then
        Error.handle(Error.TYPES.SYSTEM, "MAP_LOAD_FAILED", tostring(result))
        -- Create a default map as fallback
        self:createDefaultMap()
    end
end

function GameState:createDefaultMap()
    print("Creating default map as fallback")
    self.useDefaultMap = true
    self.defaultMapData = {
        gridSize = 32,
        width = 30,
        height = 20,
        towerSpots = {
            {x = 160, y = 96, width = 32, height = 32},
            {x = 160, y = 352, width = 32, height = 32},
            {x = 768, y = 96, width = 32, height = 32},
            {x = 768, y = 352, width = 32, height = 32}
        },
        waypoints = {
            {x = 0, y = 224, order = 1},
            {x = 464, y = 224, order = 2},
            {x = 960, y = 224, order = 3}
        },
        spawnPoints = {
            {x = 0, y = 224, type = "default"}
        },
        exitPoints = {
            {x = 960, y = 224}
        },
        pathArea = {
            x = 224, y = 192, width = 512, height = 64
        }
    }
    
    -- Add methods to default map
    self.map = {
        draw = function()
            self:drawDefaultMap()
        end,
        update = function(_, dt)
            -- Nothing to update in default map
        end,
        worldToGrid = function(_, x, y)
            return math.floor(x / self.defaultMapData.gridSize) + 1, 
                   math.floor(y / self.defaultMapData.gridSize) + 1
        end,
        gridToWorld = function(_, gridX, gridY)
            return (gridX - 0.5) * self.defaultMapData.gridSize, 
                   (gridY - 0.5) * self.defaultMapData.gridSize
        end,
        canPlaceTower = function(_, gridX, gridY)
            local worldX = (gridX - 0.5) * self.defaultMapData.gridSize
            local worldY = (gridY - 0.5) * self.defaultMapData.gridSize
            
            -- Check if position is on a tower spot
            for _, spot in ipairs(self.defaultMapData.towerSpots) do
                if worldX >= spot.x and worldX < spot.x + spot.width and
                   worldY >= spot.y and worldY < spot.y + spot.height then
                    return true
                end
            end
            
            -- Check if not on path
            local path = self.defaultMapData.pathArea
            if worldX >= path.x and worldX < path.x + path.width and
               worldY >= path.y and worldY < path.y + path.height then
                return false
            end
            
            return false
        end,
        getSpawnPoint = function(_, type)
            for _, point in ipairs(self.defaultMapData.spawnPoints) do
                if point.type == type then
                    return point.x, point.y
                end
            end
            return self.defaultMapData.spawnPoints[1].x, self.defaultMapData.spawnPoints[1].y
        end,
        getExitPoint = function(_)
            return self.defaultMapData.exitPoints[1].x, self.defaultMapData.exitPoints[1].y
        end,
        getWaypoints = function(_)
            return self.defaultMapData.waypoints
        end,
        findPath = function(_, startX, startY, endX, endY)
            -- Simple direct path through waypoints
            local path = {}
            for _, waypoint in ipairs(self.defaultMapData.waypoints) do
                table.insert(path, {x = waypoint.x, y = waypoint.y})
            end
            return path
        end
    }
end

function GameState:drawDefaultMap()
    -- Draw background
    love.graphics.setColor(0.1, 0.1, 0.2, 1)
    love.graphics.rectangle("fill", 0, 0, 
        self.defaultMapData.width * self.defaultMapData.gridSize, 
        self.defaultMapData.height * self.defaultMapData.gridSize)
    
    -- Draw grass border
    love.graphics.setColor(0.2, 0.5, 0.2, 1)
    love.graphics.rectangle("fill", 
        32, 32, 
        (self.defaultMapData.width - 2) * self.defaultMapData.gridSize, 
        (self.defaultMapData.height - 2) * self.defaultMapData.gridSize)
    
    -- Draw path
    love.graphics.setColor(0.6, 0.5, 0.3, 1)
    local path = self.defaultMapData.pathArea
    love.graphics.rectangle("fill", path.x, path.y, path.width, path.height)
    
    -- Draw tower spots
    love.graphics.setColor(0.3, 0.3, 0.6, 1)
    for _, spot in ipairs(self.defaultMapData.towerSpots) do
        love.graphics.rectangle("fill", spot.x, spot.y, spot.width, spot.height)
    end
    
    -- Reset color
    love.graphics.setColor(1, 1, 1, 1)
end

function GameState:initHero(selectedHero)
    local success, result = Error.pcall(function()
        local Hero = require('systems.hero')
        self.currentHero = Hero.create(selectedHero, self.selectedFaction)
        table.insert(self.heroes, self.currentHero)
    end)
    
    if not success then
        Error.show("Failed to create hero: " .. tostring(result))
    end
end

-- HUD layout, in window pixels (the game is laid out for 1024x768):
--   top bar      8..776 x 8..48     gold, lives, wave progress, pause
--   map plate    8..776 x 56..632   (MAP_OFFSET_X/Y, 24x18 tiles of 32)
--   info strip   8..560 x 640..760  parchment card for the hovered tower
--   hero plate   568..776 x 640..760
--   Armory       784..1016 x 8..760 tower list and the Call Wave button
function GameState:initUI()
    local mapW = #self.grid[1] * self.tileSize
    local mapH = #self.grid * self.tileSize
    local left = GameState.MAP_OFFSET_X
    local panelX = left + mapW + 8

    self.ui = {
        map = { x = left, y = GameState.MAP_OFFSET_Y, width = mapW, height = mapH },
        topBar = { x = left, y = 8, width = mapW, height = 40 },
        pause = { x = left + mapW - 40, y = 12, width = 32, height = 32 },
        towerPanel = { x = panelX, y = 8, width = 232, height = 752 },
        info = { x = left, y = 640, width = 552, height = 120 },
        hero = { x = left + 560, y = 640, width = mapW - 560, height = 120 },
        startWave = { x = panelX + 12, y = 696, width = 208, height = 52 },
        results = {},
    }
    self.ui.draw = function() self:drawHUD() end
end

-- "Archer Tower" -> "Archer": the Armory already says these are towers.
local function shortTowerName(name)
    return (name:gsub("%s+Tower$", ""))
end

local function heroName(hero)
    if type(hero) == "table" then return hero.name or hero.id or "Champion" end
    if type(hero) == "string" then return (hero:gsub("_", " "):gsub("^%l", string.upper)) end
    return "Champion"
end

function GameState:drawHUD()
    self:drawTopBar()
    self:drawArmory()
    self:drawInfoCard()
    self:drawHeroPlate()
end

function GameState:drawTopBar()
    local bar = self.ui.topBar
    local cy = bar.y + bar.height / 2
    Theme.glass(bar.x, bar.y, bar.width, bar.height, bar.height / 2)

    local num = Theme.font("caps", 17)
    local small = Theme.font("italic", 15)
    local label = Theme.font("capsSemi", 11)
    local numY = cy - num:getHeight() / 2 - 1

    -- Gold
    Theme.coin(bar.x + 26, cy, 9)
    Theme.setColor(Theme.colors.goldPale)
    Theme.print(tostring(self.resources), bar.x + 42, numY, num)

    -- Lives
    local lx = bar.x + 132
    Theme.heart(lx, cy, 18)
    Theme.setColor(self.lives <= 5 and Theme.colors.danger or Theme.colors.textBright)
    local livesText = tostring(math.max(0, self.lives))
    Theme.print(livesText, lx + 16, numY, num)
    Theme.setColor(Theme.colors.textMuted)
    Theme.print("of " .. self.maxLives, lx + 22 + num:getWidth(livesText), cy - small:getHeight() / 2, small)

    -- Separators
    love.graphics.setColor(0.94, 0.82, 0.48, 0.25)
    love.graphics.line(bar.x + 112, bar.y + 10, bar.x + 112, bar.y + bar.height - 10)
    love.graphics.line(bar.x + 250, bar.y + 10, bar.x + 250, bar.y + bar.height - 10)

    -- Wave and progress
    local wx = bar.x + 272
    Theme.setColor(Theme.colors.gold)
    Theme.printTracked("WAVE", wx, cy - label:getHeight() / 2, label, 1.6)
    local waveText = math.max(self.wave, 0) .. " / " .. self.maxWaves
    Theme.setColor(Theme.colors.textBright)
    Theme.print(waveText, wx + 52, numY, num)

    local remaining = #self.enemies + #self.waveEnemies
    local progress = 0
    if self.waveInProgress and self.waveTotal > 0 then
        progress = 1 - remaining / self.waveTotal
    elseif self.wave > 0 then
        progress = 1
    end
    local px, pw, ph = wx + 130, 170, 8
    Theme.solid(px, cy - ph / 2, pw, ph, ph / 2, { 0, 0, 0, 0.45 })
    if progress > 0 then
        Theme.fill(px, cy - ph / 2, math.max(ph, pw * progress), ph, ph / 2, Theme.stops.gilt)
    end
    Theme.outline(px, cy - ph / 2, pw, ph, ph / 2, { 0.94, 0.82, 0.48, 0.35 }, 1)

    Theme.setColor(Theme.colors.textMuted)
    local status
    if self.waveInProgress then
        status = remaining .. " remain"
    elseif self.wave == 0 then
        status = "Awaiting the horde"
    else
        status = "Wave cleared"
    end
    Theme.print(status, px + pw + 14, cy - small:getHeight() / 2, small)

    -- Pause
    local p = self.ui.pause
    local hover = self:isMouseOver(p)
    local pcx, pcy = p.x + p.width / 2, p.y + p.height / 2
    Theme.circle(pcx, pcy, p.width / 2, hover and Theme.stops.giltHover or Theme.stops.gilt)
    love.graphics.setColor(0.48, 0.34, 0.09, 1)
    love.graphics.circle("line", pcx, pcy, p.width / 2, 32)
    Theme.setColor(Theme.colors.inkButton)
    love.graphics.rectangle("fill", pcx - 5, pcy - 6, 3.5, 12, 1, 1)
    love.graphics.rectangle("fill", pcx + 1.5, pcy - 6, 3.5, 12, 1, 1)
    love.graphics.setColor(1, 1, 1, 1)
end

function GameState:drawArmory()
    local panel = self.ui.towerPanel
    local cx = panel.x + panel.width / 2
    Theme.glass(panel.x, panel.y, panel.width, panel.height, 18)

    Theme.setColor(Theme.colors.gold)
    Theme.printTracked("ARMORY", cx, panel.y + 18, Theme.font("caps", 16), 3, "center")
    Theme.setColor(Theme.colors.textMuted)
    Theme.print(FactionArt.title(self.selectedFaction) or "", cx, panel.y + 42, Theme.font("italic", 15), "center")
    Theme.divider(cx, panel.y + 72, 86, { 0.83, 0.67, 0.31, 0.8 })

    local Tower = require("systems.tower")
    local nameFont = Theme.font("caps", 13)
    local costFont = Theme.font("medium", 16)
    local keyFont = Theme.font("capsSemi", 11)
    self.hoverTowerId = nil

    for i, b in ipairs(self:getTowerButtons()) do
        local tower = b.tower
        local hover = self:isMouseOver(b)
        local selected = self.selectedTower == b.id
        local affordable = tower.cost <= self.resources
        local a = affordable and 1 or 0.5
        if hover then self.hoverTowerId = b.id end

        if selected then
            Theme.solid(b.x, b.y, b.width, b.height, 16, { 0.94, 0.82, 0.48, 0.18 })
            Theme.outline(b.x, b.y, b.width, b.height, 16, Theme.colors.goldLight, 1.5)
        else
            Theme.solid(b.x, b.y, b.width, b.height, 16, { 1, 0.95, 0.84, hover and 0.12 or 0.05 })
            Theme.outline(b.x, b.y, b.width, b.height, 16, { 0.94, 0.82, 0.48, hover and 0.6 or 0.22 }, 1)
        end

        local ocx, ocy = b.x + 32, b.y + b.height / 2
        Theme.orb(ocx, ocy, 22, { alpha = a, glow = selected })
        love.graphics.setColor(1, 1, 1, a)
        if not Tower.drawIcon(b.id, ocx - 20, ocy - 24, 40, 44) then
            Theme.diamond(ocx, ocy, 8, Theme.colors.goldDeep)
        end

        local tx = b.x + 66
        Theme.setColor(Theme.colors.textBright, a)
        Theme.printTracked(shortTowerName(tower.name):upper(), tx, b.y + 11, nameFont, 1)
        Theme.coin(tx + 6, b.y + 41, 6)
        Theme.setColor(affordable and Theme.colors.goldPale or Theme.colors.danger)
        Theme.print(tostring(tower.cost), tx + 18, b.y + 41 - costFont:getHeight() / 2 - 1, costFont)

        if i <= 9 then
            Theme.setColor(Theme.colors.textMuted, 0.7)
            Theme.print(tostring(i), b.x + b.width - 14, b.y + 10, keyFont, "right")
        end
    end

    -- Wave call
    local btn = self.ui.startWave
    local canCall = not self.waveInProgress and self.wave < self.maxWaves
    Theme.setColor(Theme.colors.textMuted)
    local note
    if canCall then
        note = "Next: wave " .. (self.wave + 1) .. " of " .. self.maxWaves
    elseif self.waveInProgress then
        note = "The horde is upon you"
    else
        note = "Every wave has been called"
    end
    Theme.print(note, cx, btn.y - 30, Theme.font("italic", 15), "center")

    if canCall then
        Theme.giltButton(btn, "Call Wave " .. (self.wave + 1), {
            hover = self:isMouseOver(btn), size = 15 })
    else
        Theme.ghostButton(btn, self.waveInProgress and "Wave in progress" or "All waves called",
            { size = 13, disabled = true })
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function GameState:drawInfoCard()
    local card = self.ui.info
    Theme.parchment(card.x, card.y, card.width, card.height, 16, { shadow = false })

    local id = self.hoverTowerId or self.selectedTower
    local tower = id and self.towerData[id]
    if not tower then
        local cx = card.x + card.width / 2
        Theme.setColor(Theme.colors.inkMuted)
        Theme.printTracked("FIELD NOTES", cx, card.y + 20, Theme.font("caps", 12), 2, "center")
        Theme.setColor(Theme.colors.ink)
        Theme.print("Choose a tower from the Armory, then click open ground to raise it.",
            cx, card.y + 44, Theme.font("italic", 17), "center")
        Theme.setColor(Theme.colors.inkMuted)
        Theme.print("Space calls the next wave  ·  1-9 pick a tower  ·  Esc pauses",
            cx, card.y + 76, Theme.font("body", 14), "center")
        love.graphics.setColor(1, 1, 1, 1)
        return
    end

    -- Icon medallion
    local ocx, ocy = card.x + 50, card.y + card.height / 2
    Theme.orb(ocx, ocy, 32, { ring = Theme.colors.goldDeep })
    require("systems.tower").drawIcon(id, ocx - 28, ocy - 34, 56, 64)

    -- Name and description
    local tx, textW = card.x + 98, 270
    Theme.setColor(Theme.colors.ink)
    Theme.printTracked(tower.name:upper(), tx, card.y + 16, Theme.font("caps", 17), 1.5)
    local descFont = Theme.font("italic", 15)
    Theme.setColor(Theme.colors.inkMuted)
    local lines = Theme.wrap(tower.description or "", descFont, textW)
    for i = 1, math.min(#lines, 2) do
        Theme.print(lines[i], tx, card.y + 42 + (i - 1) * 18, descFont)
    end
    if self.selectedTower == id then
        Theme.setColor(Theme.colors.goldDeep)
        Theme.print("Click to build  ·  right-click to cancel", tx, card.y + 88,
            Theme.font("medium", 14))
    elseif tower.cost > self.resources then
        love.graphics.setColor(0.6, 0.18, 0.12, 1)
        Theme.print("Need " .. (tower.cost - self.resources) .. " more gold", tx, card.y + 88,
            Theme.font("medium", 14))
    end

    -- Stats
    local sx, sw = card.x + card.width - 172, 154
    love.graphics.setColor(0.54, 0.42, 0.2, 0.4)
    love.graphics.line(sx - 14, card.y + 18, sx - 14, card.y + card.height - 18)
    local stats = {
        { "DAMAGE", tostring(tower.damage or "-") },
        { "RANGE", tostring(tower.range or "-") },
        { "SPEED", tower.attackSpeed and (tower.attackSpeed .. "s") or "-" },
    }
    local labelFont, valueFont = Theme.font("capsSemi", 11), Theme.font("medium", 17)
    for i, st in ipairs(stats) do
        local y = card.y + 20 + (i - 1) * 28
        Theme.setColor(Theme.colors.inkMuted)
        Theme.printTracked(st[1], sx, y + 3, labelFont, 1.4)
        Theme.setColor(Theme.colors.ink)
        Theme.print(st[2], sx + sw, y, valueFont, "right")
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function GameState:drawHeroPlate()
    local plate = self.ui.hero
    Theme.glass(plate.x, plate.y, plate.width, plate.height, 16, { shadow = false })

    local px, py, pw, ph = plate.x + 12, plate.y + 12, 72, plate.height - 24
    local path = FactionArt.portrait(self.selectedHero)
    local img = path and Theme.image(path)
    if img then
        Theme.withMask(function()
            love.graphics.rectangle("fill", px, py, pw, ph, 12, 12, 24)
        end, function()
            Theme.drawCover(img, px, py, pw, ph, 0.5, 0.12)
        end)
    else
        Theme.solid(px, py, pw, ph, 12, { 0.2, 0.14, 0.1, 1 })
        Theme.shield(px + pw / 2, py + ph / 2, 30, self:factionKey())
    end
    Theme.outline(px, py, pw, ph, 12, { 0.94, 0.82, 0.48, 0.7 }, 1)

    local tx, tw = px + pw + 12, plate.x + plate.width - (px + pw + 12) - 10
    local accent = Theme.factionColors[self:factionKey()] or Theme.colors.gold
    Theme.setColor(accent)
    Theme.printTracked("CHAMPION", tx, py + 4, Theme.font("capsSemi", 10), 1.6)
    local nameFont = Theme.font("caps", 15)
    local lines = Theme.wrap(heroName(self.selectedHero), nameFont, tw)
    Theme.setColor(Theme.colors.textBright)
    for i = 1, math.min(#lines, 2) do
        Theme.print(lines[i], tx, py + 22 + (i - 1) * 19, nameFont)
    end
    Theme.setColor(Theme.colors.textMuted)
    local title = FactionArt.title(self.selectedFaction) or ""
    Theme.print(title, tx, py + ph - 20, Theme.font("italic", 14))
    love.graphics.setColor(1, 1, 1, 1)
end

-- Faction ids from data/factions.lua mapped to the tower sets that
-- systems/tower.lua actually defines. PLACEHOLDER: replace once each
-- faction has its own towers in the tower system.
local FACTION_TOWER_SETS = {
    radiant = "HUMAN",
    shadow = "ELF",
    twilight = "DWARF",
    human = "HUMAN",
    elf = "ELF",
    dwarf = "DWARF"
}

-- selectedFaction arrives as a faction table (hero select), an id string
-- (saved profile), or nil. Return a lowercase id string.
local function factionId(faction)
    if type(faction) == "table" then
        faction = faction.id or faction.name
    end
    if type(faction) ~= "string" then
        return "human"
    end
    return faction:lower()
end

function GameState:factionKey()
    return factionId(self.selectedFaction)
end

-- Tower definitions (id -> data) a faction builds with. Also used by the hub.
function GameState.towersFor(faction)
    local Tower = require("systems.tower")
    if not Tower.initialized then
        Tower.init()
    end

    local id = factionId(faction)
    local set = FACTION_TOWER_SETS[id]
    if not set then
        print("No tower set for faction '" .. id .. "', using HUMAN towers")
        set = "HUMAN"
    end
    return Tower[set]
end

function GameState:loadTowerData()
    self.towerData = GameState.towersFor(self.selectedFaction)
end

-- Tower panel buttons in a fixed order (pairs() order is unspecified),
-- shared by draw and mousepressed so both agree on what is where.
function GameState:getTowerButtons()
    local ids = {}
    for id in pairs(self.towerData) do
        table.insert(ids, id)
    end
    table.sort(ids, function(a, b)
        local ca, cb = self.towerData[a].cost, self.towerData[b].cost
        if ca ~= cb then return ca < cb end
        return a < b
    end)

    local panel = self.ui.towerPanel
    local buttons = {}
    for i, id in ipairs(ids) do
        table.insert(buttons, {
            id = id,
            tower = self.towerData[id],
            x = panel.x + 12,
            y = panel.y + 92 + (i - 1) * 72,
            width = panel.width - 24,
            height = 62
        })
    end
    return buttons
end

function GameState:pointInRect(px, py, r)
    return px >= r.x and px <= r.x + r.width and
           py >= r.y and py <= r.y + r.height
end

function GameState:selectTowerType(id)
    local tower = self.towerData[id]
    if not tower then return end

    if self.selectedTower == id then
        self.selectedTower = nil
        self.towerPreview = nil
    elseif tower.cost > self.resources then
        self:showError("Not enough resources!")
    else
        self.selectedTower = id
        self.towerPreview = {
            type = id,
            gridX = 0,
            gridY = 0,
            x = 0,
            y = 0,
            range = tower.range,
            canPlace = false
        }
    end
end

function GameState:mousepressed(x, y, button)
    if self.isGameOver then
        if button == 1 then
            for _, b in ipairs(self:getResultButtons()) do
                if self:pointInRect(x, y, b) then
                    b.action()
                    return
                end
            end
        end
        return
    end

    -- Right click cancels placement
    if button == 2 then
        self.selectedTower = nil
        self.towerPreview = nil
        return
    end

    if button ~= 1 then return end

    if self:pointInRect(x, y, self.ui.pause) then
        self:pauseGame()
        return
    end

    -- Start wave button
    if self:pointInRect(x, y, self.ui.startWave) then
        self:callWave()
        return
    end

    -- Tower panel buttons
    for _, b in ipairs(self:getTowerButtons()) do
        if self:pointInRect(x, y, b) then
            self:selectTowerType(b.id)
            return
        end
    end

    -- Only clicks on the map place towers
    if not self:pointInRect(x, y, self.ui.map) then return end

    -- Place the selected tower on the map
    if self.selectedTower then
        local gridX, gridY = self:pixelToGrid(x, y)
        if self:placeTower(gridX, gridY, self.selectedTower) then
            -- Keep the tower selected for repeat placement while affordable
            local data = self.towerData[self.selectedTower]
            if data.cost > self.resources then
                self.selectedTower = nil
                self.towerPreview = nil
            end
        else
            self:showError("Can't build there")
        end
    end
end

function GameState:keypressed(key)
    if self.isGameOver then
        local buttons = self:getResultButtons()
        if key == "return" or key == "kpenter" or key == "space" then
            buttons[1].action()
        elseif key == "escape" then
            buttons[2].action()
        end
        return
    end

    if key == "escape" or key == "p" then
        if key == "escape" and self.selectedTower then
            self.selectedTower = nil
            self.towerPreview = nil
        else
            self:pauseGame()
        end
    elseif key == "space" then
        self:callWave()
    else
        local n = tonumber(key)
        local buttons = self:getTowerButtons()
        if n and buttons[n] then
            self:selectTowerType(buttons[n].id)
        end
    end
end

function GameState:callWave()
    if not self.waveInProgress and self.wave < self.maxWaves then
        self:startNextWave()
    end
end

function GameState:pauseGame()
    Gamestate.push(require('states.pause').new(self))
end

-- Buttons on the victory/defeat scroll: [1] primary, [2] main menu.
function GameState:getResultButtons()
    local cx, y = love.graphics.getWidth() / 2, self:resultsTop() + 318
    local primary = { x = cx - 225, y = y, width = 220, height = 52 }
    local menu = { x = cx + 15, y = y + 2, width = 190, height = 48 }
    if self.victory then
        primary.label = "Return to Hub"
        primary.action = function()
            local hub = require('states.hub').new()
            hub:setup(self.selectedFaction, self.selectedHero)
            Gamestate.switch(hub)
        end
    else
        primary.label = "Try Again"
        primary.action = function()
            local game = GameState.new()
            game:setup(self.selectedFaction, self.selectedHero)
            Gamestate.switch(game)
        end
    end
    menu.label = "Main Menu"
    menu.action = function()
        Gamestate.switch(require('states.menu').new())
    end
    return { primary, menu }
end

function GameState:resultsTop()
    return math.floor(love.graphics.getHeight() / 2 - 206)
end

function GameState:enter(previous, faction, hero)
    if faction and hero then
        self:setup(faction, hero)
    end
    
    -- Initialize auto-save
    local success, result = Error.pcall(function()
        local Save = require('systems.save')
        if Save and Save.autoSave then
            Save.autoSave()
        end
    end)
    
    if not success then
        Error.show("Auto-save initialization failed: " .. tostring(result))
    end
end

function GameState:update(dt)
    if self.isGameOver then return end
    
    -- Update error messages
    self:updateErrorMessages(dt)
    
    -- Update towers
    -- Towers get the whole game state (towers, enemies, projectiles, effects)
    for _, tower in ipairs(self.towers) do
        tower:update(dt, self)
    end
    
    -- Update enemies
    for i = #self.enemies, 1, -1 do
        local enemy = self.enemies[i]
        enemy:update(dt)
        
        -- Check if enemy reached the end
        if enemy.state == "attacking" then
            self.lives = math.max(0, self.lives - enemy.damage)
            table.remove(self.enemies, i)
            
            -- Check game over condition
            if self.lives <= 0 then
                self:gameOver(false)
                return
            end
        elseif enemy.removed then
            -- Enemy was killed, add resources
            self.resources = self.resources + enemy.value
            table.remove(self.enemies, i)
        end
    end
    
    -- Update projectiles
    for i = #self.projectiles, 1, -1 do
        local projectile = self.projectiles[i]
        projectile:update(dt, self)

        if projectile.destroyed then
            table.remove(self.projectiles, i)
        end
    end

    -- Update effects
    for i = #self.effects, 1, -1 do
        local effect = self.effects[i]
        local finished = effect:update(dt)

        if finished or effect.done then
            table.remove(self.effects, i)
        end
    end
    
    -- Handle wave logic
    if self.waveInProgress then
        -- Spawn enemies
        if #self.waveEnemies > 0 then
            self.enemySpawnTimer = self.enemySpawnTimer + dt
            
            if self.enemySpawnTimer >= self.enemySpawnDelay then
                self:spawnEnemy()
                self.enemySpawnTimer = 0
            end
        end
        
        -- Check if wave is complete
        if #self.waveEnemies == 0 and #self.enemies == 0 then
            self.waveInProgress = false
            
            -- Check if all waves complete
            if self.wave >= self.maxWaves then
                self:gameOver(true)
            end
        end
    end
    
    -- Update tower preview
    if self.towerPreview then
        local mouseX, mouseY = love.mouse.getPosition()
        local gridX, gridY = self:pixelToGrid(mouseX, mouseY)
        
        self.towerPreview.gridX = gridX
        self.towerPreview.gridY = gridY
        self.towerPreview.x = (gridX - 1) * self.tileSize
        self.towerPreview.y = (gridY - 1) * self.tileSize
        self.towerPreview.canPlace = self:canPlaceTower(gridX, gridY)
    end
end

function GameState:startNextWave()
    if self.waveInProgress then return end
    
    self.wave = self.wave + 1
    self.waveInProgress = true
    
    -- Generate wave enemies
    self.waveEnemies = self:generateWaveEnemies(self.wave)
    self.waveTotal = #self.waveEnemies
    self.enemySpawnTimer = 0
end

function GameState:generateWaveEnemies(waveNumber)
    local waveEnemies = {}
    local baseCount = 5 + math.floor(waveNumber * 1.5)
    local types = {"zombie", "skeleton", "orc"}
    
    -- Add special enemies for later waves
    if waveNumber >= 5 then
        table.insert(types, "necromancer")
    end
    
    if waveNumber >= 8 then
        table.insert(types, "dragon")
    end
    
    -- Add enemies to wave
    for i = 1, baseCount do
        -- Distribute enemy types based on wave number
        local typeIndex
        if i == baseCount and waveNumber >= 8 then
            -- Boss enemy at the end
            typeIndex = #types
        else
            typeIndex = math.min(math.ceil(i / 3), #types)
        end
        
        table.insert(waveEnemies, types[typeIndex])
    end
    
    return waveEnemies
end

function GameState:spawnEnemy()
    if #self.waveEnemies == 0 then return end
    
    -- Get enemy type from queue
    local enemyType = table.remove(self.waveEnemies, 1)
    
    -- Find path from start to end
    local path = require("systems.enemy").findPath(self.startX, self.startY, self.endX, self.endY)
    
    -- Create enemy
    local enemy = require("systems.enemy").create(enemyType, path, self.tileSize)
    
    -- Add enemy to game
    if enemy then
        table.insert(self.enemies, enemy)
    end
end

function GameState:draw()
    local W, H = love.graphics.getDimensions()
    local map = self.ui.map

    -- Warm dark frame behind everything
    Theme.fill(0, 0, W, H, 0, { Theme.hex("#3A2B1E"), Theme.hex("#251A12"), Theme.hex("#140D08") },
        { mode = "radial", center = { 0.4, 0.45 } })

    -- Map plate, clipped to a rounded frame
    Theme.shadow(map.x, map.y, map.width, map.height, 14, { alpha = 0.5, spread = 10, offsetY = 4 })
    Theme.withMask(function()
        love.graphics.rectangle("fill", map.x, map.y, map.width, map.height, 14, 14, 32)
    end, function()
        love.graphics.push()
        love.graphics.translate(map.x, map.y)
        self:drawMapPlate()
        love.graphics.pop()
    end)
    Theme.outline(map.x, map.y, map.width, map.height, 14, { 0.94, 0.82, 0.48, 0.55 }, 1)
    Theme.outline(map.x, map.y, map.width, map.height, 14, { 0, 0, 0, 0.25 }, 1, 1)

    -- Everything on the map is drawn in map coordinates. Figures are not
    -- clipped, so flyers on the top row can rise over the frame.
    love.graphics.push()
    love.graphics.translate(GameState.MAP_OFFSET_X, GameState.MAP_OFFSET_Y)

    -- Draw towers and enemies together, back to front by where they touch
    -- the ground, so a tall tower covers whatever stands behind it and
    -- anything in front of it covers the tower.
    local drawables = {}
    for _, tower in ipairs(self.towers) do
        local _, baseY = tower:getCenter()
        drawables[#drawables + 1] = { y = baseY, obj = tower }
    end
    for _, enemy in ipairs(self.enemies) do
        drawables[#drawables + 1] = { y = enemy.y + (enemy.height or 32) / 4, obj = enemy }
    end
    table.sort(drawables, function(a, b) return a.y < b.y end)
    for _, d in ipairs(drawables) do
        d.obj:draw()
    end

    -- Range of the tower under the mouse
    if not self.towerPreview then
        local gx, gy = self:pixelToGrid(love.mouse.getPosition())
        for _, tower in ipairs(self.towers) do
            if tower.gridX == gx and tower.gridY == gy then
                tower:drawRange()
                break
            end
        end
    end

    -- Draw projectiles
    for _, projectile in ipairs(self.projectiles) do
        projectile:draw()
    end
    
    -- Draw effects
    for _, effect in ipairs(self.effects) do
        effect:draw()
    end
    
    -- Draw tower preview
    if self.towerPreview then
        local p = self.towerPreview
        local ts = self.tileSize
        local pcx, pcy = p.x + ts / 2, p.y + ts / 2
        local tint = p.canPlace and { 0.56, 0.88, 0.48 } or { 1, 0.45, 0.38 }

        -- Range
        love.graphics.setColor(1, 0.92, 0.7, 0.08)
        love.graphics.circle("fill", pcx, pcy, p.range, 64)
        love.graphics.setColor(0.94, 0.82, 0.48, 0.75)
        love.graphics.setLineWidth(1.5)
        love.graphics.circle("line", pcx, pcy, p.range, 64)

        -- Footprint
        love.graphics.setColor(tint[1], tint[2], tint[3], 0.28)
        love.graphics.rectangle("fill", p.x + 2, p.y + 2, ts - 4, ts - 4, 6, 6)
        love.graphics.setColor(tint[1], tint[2], tint[3], 0.9)
        love.graphics.rectangle("line", p.x + 2, p.y + 2, ts - 4, ts - 4, 6, 6)
        love.graphics.setLineWidth(1)

        -- Ghost of the painted tower where it would stand
        local Tower = require("systems.tower")
        local img = Tower.images and Tower.images[p.type]
        if img then
            Tower.drawPainted(img, pcx, pcy, Tower.DRAW_WIDTH, 0.6, false)
        end
        love.graphics.setColor(1, 1, 1, 1)
    end

    love.graphics.pop()

    -- HUD
    self.ui.draw()
    self:drawErrorMessages()

    if self.isGameOver then
        self:drawResults()
    end
end

-- Ground plate (or the flat fallback map), in map coordinates.
function GameState:drawMapPlate()
    if not self.grid then return end
    local ts = self.tileSize
    local mapW, mapH = #self.grid[1] * ts, #self.grid * ts

    if self.mapImage then
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(self.mapImage, 0, 0, 0,
            mapW / self.mapImage:getWidth(), mapH / self.mapImage:getHeight())
    else
        love.graphics.setColor(0.42, 0.62, 0.32)
        love.graphics.rectangle("fill", 0, 0, mapW, mapH)
        love.graphics.setColor(0.86, 0.75, 0.52)
        for y = 1, #self.grid do
            for x = 1, #self.grid[1] do
                if self.grid[y][x] == 0 then
                    love.graphics.rectangle("fill", (x - 1) * ts, (y - 1) * ts, ts, ts)
                end
            end
        end
    end

    -- Build grid only while placing a tower, so it never sits over the art
    if self.towerPreview then
        love.graphics.setColor(1, 0.95, 0.8, 0.14)
        for y = 1, #self.grid do
            for x = 1, #self.grid[1] do
                if self.grid[y][x] == 1 then
                    love.graphics.rectangle("line", (x - 1) * ts + 0.5, (y - 1) * ts + 0.5, ts - 1, ts - 1, 4, 4)
                end
            end
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Victory / defeat scroll over the dimmed field.
function GameState:drawResults()
    local W, H = love.graphics.getDimensions()
    love.graphics.setColor(0.06, 0.04, 0.03, 0.72)
    love.graphics.rectangle("fill", 0, 0, W, H)
    if self.victory then
        Theme.fill(0, 0, W, H, 0, { { 1, 0.85, 0.45, 0.22 }, { 1, 0.85, 0.45, 0.05 }, { 0, 0, 0, 0 } },
            { mode = "radial", center = { 0.5, 0.45 } })
    end

    local cx = W / 2
    local top = self:resultsTop()
    local sheetW, sheetH = 500, 412
    local sx = cx - sheetW / 2

    -- Paper sheet between the two rolls
    Theme.shadow(sx, top, sheetW, sheetH, 4, { alpha = 0.5, spread = 18, offsetY = 12 })
    Theme.fill(sx, top, sheetW, sheetH, 4, Theme.stops.parchment, {
        mode = "radial", center = { 0.5, 0.45 },
        edgeColor = { 0.47, 0.31, 0.12, 0.35 }, edgeSize = 22,
    })
    -- Faint side shading where the paper curls toward the rolls
    Theme.fill(sx, top, 26, sheetH, 0, { { 0.4, 0.27, 0.1, 0.18 }, { 0.4, 0.27, 0.1, 0 } }, { mode = "horizontal" })
    Theme.fill(sx + sheetW - 26, top, 26, sheetH, 0, { { 0.4, 0.27, 0.1, 0 }, { 0.4, 0.27, 0.1, 0.18 } }, { mode = "horizontal" })

    Theme.scrollRoll(cx, top, 600)
    Theme.scrollRoll(cx, top + sheetH, 600)

    -- Heading
    local ink = self.victory and Theme.hex("#7A5412") or Theme.hex("#7A1E16")
    Theme.setColor(Theme.colors.inkMuted)
    Theme.printTracked(self.victory and "THE KEEP STANDS" or "THE KEEP HAS FALLEN",
        cx, top + 40, Theme.font("caps", 13), 3, "center")
    Theme.setColor(ink)
    Theme.print(self.victory and "Victory" or "Defeat", cx, top + 58, Theme.font("display", 54), "center")
    Theme.divider(cx, top + 140, 150, Theme.colors.goldDeep)
    Theme.setColor(Theme.colors.inkMuted)
    Theme.print(self.victory and "Every wave broke upon your walls." or "The horde broke through. Regroup and return.",
        cx, top + 154, Theme.font("italic", 19), "center")

    -- Stats
    local held = self.victory and self.wave or math.max(0, self.wave - 1)
    local stats = {
        { held .. " / " .. self.maxWaves, "WAVES HELD" },
        { tostring(math.max(0, self.lives)), "LIVES LEFT" },
        { tostring(#self.towers), "TOWERS BUILT" },
    }
    local valueFont, labelFont = Theme.font("caps", 26), Theme.font("capsSemi", 11)
    for i, st in ipairs(stats) do
        local colX = cx + (i - 2) * 150
        Theme.setColor(Theme.colors.ink)
        Theme.print(st[1], colX, top + 206, valueFont, "center")
        Theme.setColor(Theme.colors.inkMuted)
        Theme.printTracked(st[2], colX, top + 244, labelFont, 1.6, "center")
        if i > 1 then
            love.graphics.setColor(0.54, 0.42, 0.2, 0.45)
            love.graphics.line(colX - 75, top + 208, colX - 75, top + 258)
        end
    end

    -- Buttons
    local buttons = self:getResultButtons()
    Theme.giltButton(buttons[1], buttons[1].label, { hover = self:isMouseOver(buttons[1]), size = 15 })
    Theme.ghostButton(buttons[2], buttons[2].label, { hover = self:isMouseOver(buttons[2]), size = 14, onLight = true })
    love.graphics.setColor(1, 1, 1, 1)
end

function GameState:placeTower(gridX, gridY, type)
    -- Check if tower can be placed
    if not self:canPlaceTower(gridX, gridY) then
        return false
    end
    
    -- Get tower data
    local towerData = self.towerData[type]
    if not towerData then
        self:showError("Invalid tower type: " .. tostring(type))
        return false
    end
    
    -- Check if we have enough resources
    if self.resources < towerData.cost then
        self:showError("Not enough resources!")
        return false
    end
    
    -- Deduct resources
    self.resources = self.resources - towerData.cost
    
    -- Create tower
    local Tower = require("systems.tower")
    local tower = Tower.create(type, gridX, gridY, self.tileSize)
    
    -- Add tower to the game
    table.insert(self.towers, tower)
    
    -- Update grid to mark as occupied
    self.grid[gridY][gridX] = 2
    
    return true
end

function GameState:canPlaceTower(gridX, gridY)
    -- Check if coordinates are within grid bounds
    if gridX < 1 or gridY < 1 or gridX > #self.grid[1] or gridY > #self.grid then
        return false
    end
    
    -- Check if the grid cell is a tower placement cell and not occupied
    return self.grid[gridY][gridX] == 1
end

-- Screen pixel to grid cell; the map is drawn at (MAP_OFFSET_X, MAP_OFFSET_Y)
function GameState:pixelToGrid(pixelX, pixelY)
    local gridX = math.floor((pixelX - GameState.MAP_OFFSET_X) / self.tileSize) + 1
    local gridY = math.floor((pixelY - GameState.MAP_OFFSET_Y) / self.tileSize) + 1
    return gridX, gridY
end

function GameState:loadMap(mapName)
    -- For now, create a sample map
    local gridWidth = 24
    local gridHeight = 18
    
    -- Initialize grid with all cells set to 1 (tower placement)
    self.grid = {}
    for y = 1, gridHeight do
        self.grid[y] = {}
        for x = 1, gridWidth do
            self.grid[y][x] = 1 -- Default to tower placement
        end
    end
    
    -- Define the path (0 = path, 1 = tower placement, 2 = occupied)
    local path = {
        {1, 1}, {2, 1}, {3, 1}, {4, 1}, {5, 1}, {6, 1}, {7, 1}, {8, 1},
        {8, 2}, {8, 3}, {8, 4}, {8, 5}, {8, 6}, {8, 7}, {8, 8},
        {9, 8}, {10, 8}, {11, 8}, {12, 8}, {13, 8}, {14, 8},
        {14, 7}, {14, 6}, {14, 5}, {14, 4}, {14, 3},
        {15, 3}, {16, 3}, {17, 3}, {18, 3},
        {18, 4}, {18, 5}, {18, 6}, {18, 7}, {18, 8}, {18, 9}, {18, 10}, {18, 11}, {18, 12},
        {17, 12}, {16, 12}, {15, 12}, {14, 12}, {13, 12}, {12, 12}, {11, 12}, {10, 12}, {9, 12}, {8, 12}, {7, 12}, {6, 12}, {5, 12}, {4, 12},
        {4, 13}, {4, 14}, {4, 15}, {4, 16}, {4, 17},
        {5, 17}, {6, 17}, {7, 17}, {8, 17}, {9, 17}, {10, 17}, {11, 17}, {12, 17}, {13, 17}, {14, 17}, {15, 17}, {16, 17}, {17, 17}, {18, 17}
    }
    
    -- Mark path cells in the grid
    for _, point in ipairs(path) do
        self.grid[point[2]][point[1]] = 0 -- Path
    end
    
    -- Set start and end points
    self.startX, self.startY = 1, 1
    self.endX, self.endY = 18, 17

    -- Set up enemy pathfinder
    require("systems.enemy").setPathfinder(self.grid, 0)

    -- Painted ground plate (art/README.md). The path above stays the source
    -- of truth; the plate is cut and warped to match it (tools/artcut mapfix).
    self.mapImage = nil
    local platePath = "sprites/maps/" .. tostring(mapName) .. ".png"
    if love.filesystem.getInfo(platePath) then
        local ok, img = pcall(love.graphics.newImage, platePath, { mipmaps = true })
        if ok then
            img:setFilter("linear", "linear")
            img:setMipmapFilter("linear")
            self.mapImage = img
        else
            print("WARNING: could not load map plate " .. platePath)
        end
    end
end

function GameState:gameOver(victory)
    self.isGameOver = true
    self.victory = victory
    
    -- Play sound effect
    if victory then
        -- Play victory sound
        -- self.sounds.victory:play()
    else
        -- Play defeat sound
        -- self.sounds.defeat:play()
    end
    
    -- Unlock achievements
    if victory then
        -- Unlock achievement for completing the game
        -- Achievement.unlock("complete_game")
    end
    
    -- Save game state
    require("systems.save").saveGameState({
        victory = victory,
        wave = self.wave,
        resources = self.resources,
        lives = self.lives,
        towerCount = #self.towers,
        -- Profiles store ids (see utils/selection.lua), never whole tables
        faction = factionId(self.selectedFaction),
        hero = type(self.selectedHero) == "table" and self.selectedHero.id or self.selectedHero
    })
    
    -- Show game over dialog
    local text = victory and "Victory! You have successfully defended your base!" or
                  "Game Over! Your base has been destroyed!"
    
    -- TODO: Replace with proper dialog
    print(text)
end

function GameState:isMouseOver(element)
    local mx, my = love.mouse.getPosition()
    return mx >= element.x and mx <= element.x + element.width and
           my >= element.y and my <= element.y + element.height
end

function GameState:showError(message)
    table.insert(self.errorMessages, {
        message = message,
        timer = 3 -- Show for 3 seconds
    })
end

function GameState:updateErrorMessages(dt)
    for i = #self.errorMessages, 1, -1 do
        local error = self.errorMessages[i]
        error.timer = error.timer - dt
        
        if error.timer <= 0 then
            table.remove(self.errorMessages, i)
        end
    end
end

function GameState:drawErrorMessages()
    local font = Theme.font("medium", 16)
    local cx = self.ui.map.x + self.ui.map.width / 2
    local y = self.ui.map.y + 14

    for _, msg in ipairs(self.errorMessages) do
        local a = math.min(1, msg.timer)
        local w = font:getWidth(msg.message) + 44
        Theme.solid(cx - w / 2, y, w, 34, 17, { 0.16, 0.1, 0.07, 0.88 * a })
        Theme.outline(cx - w / 2, y, w, 34, 17, { 1, 0.62, 0.56, 0.55 * a }, 1)
        Theme.setColor(Theme.colors.danger, a)
        Theme.print(msg.message, cx, y + 17 - font:getHeight() / 2 - 1, font, "center")
        y = y + 42
    end

    love.graphics.setColor(1, 1, 1, 1)
end

return GameState
