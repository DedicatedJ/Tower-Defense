local GameState = {}
GameState.__index = GameState
GameState.music = "game" -- battle track (systems/music.lua)

-- The map is scaled to fit the window (see refreshLayout); always convert
-- with screenToWorld / worldToScreen.
GameState.TAP_AGAIN = 20       -- world px: a second tap this close builds
GameState.TOWER_PICK = 20      -- world px: a click this close picks a tower

local Gamestate = require 'libs.hump.gamestate'
local Theme = require 'systems.theme'
local FactionArt = require 'data.faction_art'
local Story = require 'data.story'
local Prefs = require 'systems.prefs'
local Input = require 'systems.input'
local Prestige = require 'systems.prestige'
local Sfx = require 'systems.sfx'
local Fx = require 'systems.battle_fx'
local Levels = require 'data.levels'
local Level = require 'systems.level'
local Plate = require 'systems.plate'
local Hero = require 'systems.hero'
local Heroes = require 'data.heroes'
local HeroLevel = require 'systems.hero_level'
local Stats = require 'systems.stats'
local Selection = require 'utils.selection'
local Treasury = require 'systems.treasury'
local Wares = require 'data.wares'
local Tiers = require 'data.tower_tiers'
local Achievement = require 'systems.achievement'
local Guide = require 'systems.battle_guide'

-- Rules the player was told about (UX brief)
GameState.SPEEDS = { 1, 2, 3 }
GameState.AUTO_CALL_DELAY = 12     -- seconds after a cleared wave
GameState.EARLY_CALL_BONUS = 20    -- gold for calling before the auto timer
GameState.SELL_RATE = 0.7          -- refund share (same as systems/ui.lua)
GameState.HOLD_TO_SELL = 0.6       -- seconds
GameState.WAVE_REWARD = 15         -- battle gold for clearing a wave ...
GameState.WAVE_REWARD_STEP = 3     -- ... plus this per wave number
GameState.WAVE_HP_STEP = 0.05      -- foes gain 5% health per wave after the first

local SIM_STEP = 1 / 60

function GameState.new()
    local self = setmetatable({}, GameState)

    -- Game properties
    self.towers = {}
    self.enemies = {}
    self.projectiles = {}
    self.resources = 200
    self.lives = 20
    self.wave = 0
    self.waveInProgress = false
    self.selectedFaction = nil
    self.selectedTower = nil
    self.placingTower = false
    -- Not `gameOver`: an instance field with that name would shadow the
    -- GameState:gameOver() method and make every call to it crash.
    self.isGameOver = false
    self.victory = false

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

-- levelId: id from level select (results are saved under it, "training"
-- when nil). levelInfo: optional { name, areaName, index }.
-- opts.resume: a snapshot from systems/battle_save.lua to continue from
function GameState:setup(selectedFaction, selectedHero, levelId, levelInfo, opts)
    opts = opts or {}
    self.isSetUp = true
    self.map = nil
    self.selectedFaction = selectedFaction or "human"
    self.selectedHero = selectedHero
    -- Level data (data/levels.lua); an unknown or missing id plays the
    -- first battlefield of the faction's territory.
    local level = Levels.get(levelId)
    if not level then
        local list = Levels.list(selectedFaction)
        level = list and list[1] or Levels.get("sunlit_meadows")
    end
    self.level = level
    self.levelId = level.id
    self.music = require('systems.music').BIOMES[level.biome or ""] or GameState.music
    self.levelInfo = type(levelInfo) == "table" and levelInfo or
        { name = level.name, areaName = FactionArt.title(selectedFaction), index = level.index }
    self.resources = level.startGold
    self.lives = level.lives
    self.maxLives = level.lives
    self.hpScale = level.hpScale or 1
    self.wave = 0
    self.waveTotal = 0
    self.maxWaves = level.waves
    self.waveInProgress = false
    -- Not `gameOver`: an instance field with that name would shadow the
    -- GameState:gameOver() method and make every call to it crash.
    self.isGameOver = false
    self.victory = false
    self.towers = {}
    self.enemies = {}
    self.projectiles = {}
    self.effects = {} -- Add effects array
    self.fields = {} -- ice and fire that rank III towers leave on the road
    self.selectedTower = nil      -- tower TYPE being placed (Armory)
    self.selectedPlaced = nil     -- built tower selected on the map
    self.towerPreview = nil
    self.towerData = {}
    self.enemySpawnTimer = 0
    self.enemySpawnDelay = 1.5
    self.waveEnemies = {}
    self.errorMessages = {}
    self.deedToasts = {}          -- deeds earned this battle, shown in turn

    -- Battle feedback state
    self.speed = 1
    self.autoCallTimer = nil
    self.banner = nil
    self.livesFlash = 0
    self.livesFloats = {}
    self.vignette = 0
    self.keepBurst = nil
    self.hold = nil
    self.showKeys = false
    self.clock = 0
    self.lastCoin = -1
    self.fx = Fx.new()
    self.stats = {
        kills = 0, bounty = 0, time = 0, soldTower = false, earlyBonus = 0,
        leaks = {}, leakWaves = {}, totalLeaks = 0,
        waveBounty = 0, waveLivesLost = 0,
    }
    self.result = nil

    -- Load map
    self:loadMap(self.level)

    -- Relics from the Quartermaster (systems/treasury.lua)
    self.bonuses = Treasury.bonuses()
    -- Prestige (systems/prestige.lua): lasting boons, tougher foes
    self.prestigeLevel = Prestige.level()
    local pb = Prestige.bonuses(self.prestigeLevel)
    self.prestigeBonuses = pb
    self.resources = math.floor(self.resources * (1 + pb.startGold) + 0.5)
    self.lives = self.lives + pb.lives
    self.maxLives = self.maxLives + pb.lives
    self.hpScale = self.hpScale * Prestige.healthMult(self.prestigeLevel)
    self.bonuses.heroCooldown = (self.bonuses.heroCooldown or 0) + pb.heroCooldown
    -- Ranks unlocked in the Workshop, read once per battle
    self.unlockedRanks = {}
    for id in pairs(GameState.towersFor(self.selectedFaction)) do
        self.unlockedRanks[id] = Treasury.towerRank(id)
    end
    self.frost = 0

    -- Load tower data
    self:loadTowerData()

    -- Initialize UI
    self:initUI()

    -- Initialize enemy system
    require("systems.enemy").init()

    -- Initialize tower system
    require("systems.tower").init()

    -- The champion
    self.heroSelected = false
    self.allySelected = false
    self:initHero(selectedHero)

    -- The map's optional role objective (systems/objective.lua), or nil
    self.objective = require('systems.objective').new(self)

    -- A saved battle: put everything back and stop (its supplies were
    -- spent when it began)
    local BattleSave = require 'systems.battle_save'
    if opts.resume then
        BattleSave.restore(self, opts.resume)
        if not self.bossPending then
            local n = self:showError("Battle resumed: " .. BattleSave.describe(opts.resume), "info")
            n.timer = 4
        end
        return
    end
    -- A new battle replaces any saved one
    BattleSave.clear()

    -- Guided first battle (systems/battle_guide.lua)
    self.guide = Guide.start(self)

    -- Supplies used automatically when a battle begins
    for _, ware in ipairs(Wares.list) do
        if ware.kind == "supply" and ware.use and ware.use.gold and Treasury.stock(ware.id) > 0 then
            if Treasury.useSupply(ware.id) then
                self.resources = self.resources + ware.use.gold
                self.stats.supplyGold = (self.stats.supplyGold or 0) + ware.use.gold
                self:showError(ware.name .. ": +" .. ware.use.gold .. " gold (" .. Treasury.stock(ware.id) .. " left)", "gold")
            end
        end
    end

    -- The champion's battle line (data/story.lua), as a notice
    local hd = self.hero and self.hero.data
    local said = hd and Story.heroes[hd.id]
    if said and said.battle then
        local n = self:showError((hd.name or "") .. ": \"" .. said.battle .. "\"", "info")
        n.timer = 5
    end
end

-- The champion from data/heroes.lua: the chosen hero, or the faction's
-- first when the selection is missing. Starts on the road a few steps in
-- front of the keep.
function GameState:resolveHeroData(selectedHero)
    local faction = Selection.resolveFaction(self:factionKey())
    local hero = Selection.resolveHero(faction, selectedHero)
    if type(hero) == "table" and not hero.attack then hero = Heroes.get(hero.id) end
    if not hero then
        local list = Heroes.forFaction(self:factionKey())
        hero = list[1] or Heroes.list[1]
    end
    return hero
end

function GameState:initHero(selectedHero)
    self.hero = nil
    local data = self:resolveHeroData(selectedHero)
    if not data then return end
    self.heroData = data
    -- three units back along the main road from the keep
    local road = self.map.roads[1]
    local x, y = road:pointAt(math.max(0, road:length() - 3 * Levels.UNIT))
    self.hero = Hero.new(self, data, x, y)
    local b = self.bonuses or {}
    self.hero.dmgMult = 1 + (b.heroDamage or 0)
    self.hero.cdMult = math.max(0.3, 1 - (b.heroCooldown or 0))
    self.hero.speedMult = 1 + (b.heroSpeed or 0)
    -- Level from the experience banked in the profile, stats from Auto or
    -- the points placed on the champion screen (systems/stats.lua)
    local okXp, banked = pcall(HeroLevel.xp, data.id)
    self.hero:setXp(okXp and banked or 0, 0)
    self.hero:setStats(Stats.build(data, self.hero.level))
    self.hero.health = self.hero.maxHealth
end

-- Level ups, falls and returns reported by the champion
function GameState:handleHeroEvents()
    local hero = self.hero
    if not hero or #hero.events == 0 then return end
    local events = hero.events
    hero.events = {}
    for _, ev in ipairs(events) do
        if ev.kind == "levelup" then
            self.fx:label(hero.x, hero.y - 44, "LEVEL " .. ev.level, Theme.colors.goldLight)
            local n = self:showError(hero.name .. " reached level " .. ev.level .. ": +" .. Stats.POINTS_PER_LEVEL
                .. " stat points " .. (Stats.isAuto(hero.data.id) and "after the battle" or "to place after the battle"), "gold")
            n.timer = 4
            Sfx.play("level_up")
        elseif ev.kind == "fall" then
            self.stats.heroFalls = (self.stats.heroFalls or 0) + 1
            self.heroSelected = false
            self:showError(hero.name .. " has fallen: back at the keep in " .. math.ceil(hero.down) .. "s", "leak")
            Sfx.play("hero_fall")
        elseif ev.kind == "rise" then
            self:showError(hero.name .. " is back at the keep", "info")
            Sfx.play("horn")
        end
    end
end

------------------------------------------------------------------------
-- Layout
--
-- The map fills the window: whole, as large as it fits, centered; on a
-- window that is not 16:9 the painted ground fills the spare strips. The
-- HUD floats over it in Theme.BATTLE design space (1280 x 720, scaled by
-- Theme.designTransform(Theme.BATTLE)) in the boxes of Levels.HUD, pinned
-- to the visible window edges (Theme.designBounds), so on a 16:9 window
-- they sit exactly where the map keeps them clear:
--   status    top center: gold, lives, wave
--   controls  top right: pause, speed, call wave; the next-wave chip
--             sits just left of it
--   hero      bottom left: the champion and abilities
--   satchel   bottom right, left of the towers box: Repair Kit, Freeze
--   towers    bottom right: tower buttons; the stats card pops up above
--             the one under the mouse
-- The selected tower's card opens beside the tower; notices and deed
-- toasts sit top left under the status row; the Fit chip bottom center.
------------------------------------------------------------------------

local FRAME = Theme.BATTLE

-- Screen point -> HUD design point
function GameState:toHud(x, y)
    return Theme.toDesign(x, y, FRAME)
end

function GameState:initUI()
    -- each battle starts with the whole map in view
    self.zoom, self.zoomFocus = 1, nil
    self.touches, self.pinch, self.pinchEnded = nil, nil, nil
    self.layoutKey = nil
    self:refreshLayout()
    self.ui.draw = function() self:drawHUD() end
end

function GameState:refreshLayout(force)
    local W, H = love.graphics.getDimensions()
    local s, ox, oy = Theme.designTransform(FRAME)
    local key = W .. "x" .. H .. "@" .. s
    if not force and self.layoutKey == key and self.ui then return end
    self.layoutKey = key

    local b = Theme.designBounds(FRAME)
    local mapW, mapH = self.map.width, self.map.height
    local function box(name, x, y)
        local d = Levels.HUD[name]
        return { x = x, y = y, width = d[3], height = d[4] }
    end
    local m = Levels.HUD.status[2]   -- edge margin (6)
    local cx = (b.left + b.right) / 2

    local drawFn = self.ui and self.ui.draw
    self.ui = {
        field = { x = b.left, y = b.top, width = b.right - b.left, height = b.bottom - b.top },
        results = {},
        draw = drawFn,
    }
    local ui = self.ui
    ui.status = box("status", cx - Levels.HUD.status[3] / 2, b.top + m)
    ui.controls = box("controls", b.right - m - Levels.HUD.controls[3], b.top + m)
    ui.hero = box("hero", b.left + m, b.bottom - m - Levels.HUD.hero[4])
    ui.towerPanel = box("towers", b.right - m - Levels.HUD.towers[3], b.bottom - m - Levels.HUD.towers[4])
    ui.satchel = box("satchel", ui.towerPanel.x - 8 - Levels.HUD.satchel[3], ui.towerPanel.y)
    -- the ? button (key help card), just left of pause
    local hb = Levels.HUD.help
    ui.help = { x = ui.controls.x - (Levels.HUD.controls[1] - hb[1]), y = b.top + hb[2], width = hb[3], height = hb[4] }
    ui.boxes = { ui.status, ui.help, ui.controls, ui.hero, ui.satchel, ui.towerPanel }

    -- Controls: pause, speed (cycles), call wave
    local c = ui.controls
    ui.pause = { x = c.x, y = c.y, width = 44, height = c.height }
    ui.speed = { x = c.x + 52, y = c.y, width = 44, height = c.height }
    ui.startWave = { x = c.x + 104, y = c.y, width = c.width - 104, height = c.height }
    -- Tower stats on hover: a card above the towers box
    local t = ui.towerPanel
    ui.info = { x = t.x + t.width - 440, y = t.y - 8 - 120, width = 440, height = 120 }
    -- Notices and deed toasts: top left, under the status row
    ui.notices = { x = b.left + 12, y = ui.status.y + ui.status.height + 10 }

    -- Map transform: the whole window is the field, the map fits inside it
    local ms = math.min(W / mapW, H / mapH)
    self.view = {
        s = s, ox = ox, oy = oy,
        fieldX = 0, fieldY = 0, fieldW = W, fieldH = H,
        baseScale = ms, mapScale = ms,
        mapX = (W - mapW * ms) / 2,
        mapY = (H - mapH * ms) / 2,
        mapW = mapW, mapH = mapH,
    }
    -- Fit chip: bottom center while zoomed in
    ui.zoomFit = { x = cx - 49, y = b.bottom - m - 6 - 28, width = 98, height = 28 }
    self:applyZoom()
end

------------------------------------------------------------------------
-- Zoom: pinch (touch) or the wheel (mouse) zooms the field around a
-- point; the Fit chip goes back. self.zoom is 1 (the whole map fits) to
-- ZOOM_MAX; self.zoomFocus is the world point at the field center.
------------------------------------------------------------------------

GameState.ZOOM_MAX = 2.5

function GameState:applyZoom()
    local v = self.view
    local z = self.zoom or 1
    local ms = v.baseScale * z
    local mw, mh = v.mapW * ms, v.mapH * ms
    local f = self.zoomFocus or { x = v.mapW / 2, y = v.mapH / 2 }
    local function axis(origin, size, len, c)
        if len <= size then return origin + (size - len) / 2 end
        return math.max(origin + size - len, math.min(origin, origin + size / 2 - c * ms))
    end
    v.mapScale = ms
    v.mapX = axis(v.fieldX, v.fieldW, mw, f.x)
    v.mapY = axis(v.fieldY, v.fieldH, mh, f.y)
    -- keep the focus where the clamp left it, so panning past an edge stops there
    if z > 1 then
        self.zoomFocus = { x = (v.fieldX + v.fieldW / 2 - v.mapX) / ms, y = (v.fieldY + v.fieldH / 2 - v.mapY) / ms }
    end
    -- Old field name kept for callers: the map plate in design space
    self.ui.map = {
        x = (v.mapX - v.ox) / v.s, y = (v.mapY - v.oy) / v.s,
        width = mw / v.s, height = mh / v.s,
    }
end

function GameState:zoomed()
    return (self.zoom or 1) > 1.001
end

-- Zoom to z keeping the world point under screen point (px, py) in place
function GameState:zoomAt(px, py, z)
    local v = self.view
    z = math.max(1, math.min(GameState.ZOOM_MAX, z))
    local wx, wy = self:screenToWorld(px, py)
    local ms = v.baseScale * z
    self.zoom = z
    self.zoomFocus = { x = wx + (v.fieldX + v.fieldW / 2 - px) / ms, y = wy + (v.fieldY + v.fieldH / 2 - py) / ms }
    if z <= 1.001 then self.zoom, self.zoomFocus = 1, nil end
    self:applyZoom()
end

-- Move the view by a screen offset (the fingers' midpoint moved by dx, dy)
function GameState:panBy(dx, dy)
    if not self:zoomed() then return end
    local f, ms = self.zoomFocus, self.view.mapScale
    self.zoomFocus = { x = f.x - dx / ms, y = f.y - dy / ms }
    self:applyZoom()
end

function GameState:resetZoom()
    self.zoom, self.zoomFocus = 1, nil
    self:applyZoom()
end

-- Pan just enough that world point (x, y) sits inside the field with a margin
function GameState:keepInView(x, y)
    if not self:zoomed() then return end
    local v = self.view
    local sx, sy = self:worldToScreen(x, y)
    local m = 48 * v.s
    local dx = math.max(0, v.fieldX + m - sx) - math.max(0, sx - (v.fieldX + v.fieldW - m))
    local dy = math.max(0, v.fieldY + m - sy) - math.max(0, sy - (v.fieldY + v.fieldH - m))
    if dx ~= 0 or dy ~= 0 then self:panBy(dx, dy) end
end

function GameState:wheelmoved(_, wy)
    if wy == 0 or self.isGameOver or self.showKeys then return end
    self:refreshLayout()
    local mx, my = love.mouse.getPosition()
    local dx, dy = self:toHud(mx, my)
    if not self:pointInRect(dx, dy, self.ui.field) or self:overHud(dx, dy) then return end
    self:zoomAt(mx, my, (self.zoom or 1) * (1.15 ^ wy))
end

-- Two fingers on the field pinch-zoom and pan. While they are down, the
-- mouse events the system makes from the first finger are ignored.
function GameState:touchpressed(id, x, y)
    if id == nil then return end
    self.touches = self.touches or {}
    -- drop fingers the system no longer reports (a release lost to another
    -- screen), so a stale finger never turns the next tap into a pinch
    local active = love.touch and love.touch.getTouches and love.touch.getTouches() or {}
    if #active > 0 then
        local live = {}
        for _, t in ipairs(active) do live[t] = true end
        for tid in pairs(self.touches) do
            if not live[tid] then self.touches[tid] = nil end
        end
    end
    self.touches[id] = { x = x, y = y }
    local ids = {}
    for tid in pairs(self.touches) do ids[#ids + 1] = tid end
    if #ids == 2 and not self.pinch and not self.isGameOver and not self.showKeys then
        self:refreshLayout()
        local a, b = self.touches[ids[1]], self.touches[ids[2]]
        local ax, ay = self:toHud(a.x, a.y)
        local bx, by = self:toHud(b.x, b.y)
        if self:pointInRect(ax, ay, self.ui.field) and self:pointInRect(bx, by, self.ui.field) then
            local d = math.max(1, math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2))
            self.pinch = { a = ids[1], b = ids[2], dist = d, zoom = self.zoom or 1,
                mx = (a.x + b.x) / 2, my = (a.y + b.y) / 2 }
            -- the first finger's tap aimed a tower spot; a pinch is not a tap
            self.touchAim = nil
            self.hold = nil
        end
    end
end

function GameState:touchmoved(id, x, y)
    if not (self.touches and self.touches[id]) then return end
    self.touches[id].x, self.touches[id].y = x, y
    local p = self.pinch
    if not p then return end
    local a, b = self.touches[p.a], self.touches[p.b]
    if not (a and b) then return end
    local d = math.max(1, math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2))
    local mx, my = (a.x + b.x) / 2, (a.y + b.y) / 2
    -- the world point under the old midpoint follows the fingers
    self:zoomAt(p.mx, p.my, p.zoom * d / p.dist)
    self:panBy(mx - p.mx, my - p.my)
    p.mx, p.my = mx, my
end

function GameState:touchreleased(id)
    if self.touches then self.touches[id] = nil end
    if self.pinch and (id == self.pinch.a or id == self.pinch.b) then
        self.pinch = nil
        self.pinchEnded = true -- until every finger is up
    end
    if not (self.touches and next(self.touches)) then self.pinchEnded = nil end
end

-- Back from pause or another screen: fingers that went down there are not ours
function GameState:resume()
    self.touches, self.pinch, self.pinchEnded = nil, nil, nil
end

-- True while a pinch owns the fingers (mouse events from them are skipped)
function GameState:gesturing()
    return self.pinch ~= nil or self.pinchEnded == true
end

function GameState:resize()
    self:refreshLayout(true)
end

-- Screen pixels <-> map (world) pixels
function GameState:screenToWorld(x, y)
    local v = self.view
    return (x - v.mapX) / v.mapScale, (y - v.mapY) / v.mapScale
end

function GameState:worldToScreen(x, y)
    local v = self.view
    return v.mapX + x * v.mapScale, v.mapY + y * v.mapScale
end

function GameState:worldToDesign(x, y)
    local sx, sy = self:worldToScreen(x, y)
    return (sx - self.view.ox) / self.view.s, (sy - self.view.oy) / self.view.s
end

function GameState:mouseDesign()
    return self:toHud(love.mouse.getPosition())
end

------------------------------------------------------------------------
-- Gamepad: a cursor on the field, moved by the left stick
--
--   left stick      move the cursor          A    act at the cursor (build,
--   right stick     previous / next tower         select a tower, select or
--   LB / RB         armory slot back / next;      send the champion)
--                   on a tower, its target
--   LT / RT / RS    abilities 1 / 2 / 3      B    cancel, then pause
--   LS (click)      select the champion      X    upgrade the selected tower
--   D-pad up/down   Repair Kit / Freeze      Y    call the wave; on a
--   D-pad L / R     slower / faster               selected tower, sell it
--   Start           pause (B cancels first)   Back  key reference
------------------------------------------------------------------------

GameState.PAD_SPEED = 300   -- cursor speed at full tilt, map pixels a second
GameState.PAD_DEAD = 0.22   -- stick dead zone

function GameState:padActive()
    return Input.lastDevice == "gamepad" and self.padCursor ~= nil
end

function GameState:ensurePadCursor()
    if self.padCursor then return end
    local h = self.hero
    if h then
        self.padCursor = { x = h.x, y = h.y }
    else
        self.padCursor = { x = self.map.width / 2, y = self.map.height / 2 }
    end
end

-- Screen position the field reacts to: the gamepad cursor while a pad is in
-- use, else the mouse
function GameState:pointer()
    if self:padActive() then return self:worldToScreen(self.padCursor.x, self.padCursor.y) end
    return love.mouse.getPosition()
end

function GameState:movePadCursor(x, y)
    self:ensurePadCursor()
    self.padCursor.x = math.max(2, math.min(self.map.width - 2, x))
    self.padCursor.y = math.max(2, math.min(self.map.height - 2, y))
    self:keepInView(self.padCursor.x, self.padCursor.y)
end

-- Sticks and triggers are axes: poll them (real time, not game speed)
function GameState:updatePad(dt)
    local pad = Input.gamepad()
    if not pad then return end
    local lx, ly = pad:getGamepadAxis("leftx"), pad:getGamepadAxis("lefty")
    local mag = math.sqrt(lx * lx + ly * ly)
    if mag > GameState.PAD_DEAD then
        Input.notePad()
        self:ensurePadCursor()
        local k = math.min(1, (mag - GameState.PAD_DEAD) / (1 - GameState.PAD_DEAD))
        local v = GameState.PAD_SPEED * k * k / mag
        self:movePadCursor(self.padCursor.x + lx * v * dt, self.padCursor.y + ly * v * dt)
    end
    -- Triggers and the right stick act once per push
    self.padAxes = self.padAxes or {}
    local function edge(name, on)
        local was = self.padAxes[name]
        self.padAxes[name] = on
        return on and not was
    end
    if edge("lt", pad:getGamepadAxis("triggerleft") > 0.5) then self:gamepadpressed("triggerleft") end
    if edge("rt", pad:getGamepadAxis("triggerright") > 0.5) then self:gamepadpressed("triggerright") end
    local rx = pad:getGamepadAxis("rightx")
    if edge("rl", rx < -0.6) then self:gamepadpressed("rightstickleft") end
    if edge("rr", rx > 0.6) then self:gamepadpressed("rightstickright") end
end

function GameState:cycleArmory(dir)
    local buttons = self:getTowerButtons()
    if #buttons == 0 then return end
    local idx = 0
    for i, b in ipairs(buttons) do if b.id == self.selectedTower then idx = i end end
    idx = idx + dir
    if idx < 1 then idx = #buttons elseif idx > #buttons then idx = 1 end
    if self.selectedTower == buttons[idx].id then return end
    self.selectedTower = nil
    self:selectTowerType(buttons[idx].id)
end

-- Tower on the map before / after the selected one; the cursor goes to it
function GameState:padCycleTowers(dir)
    if #self.towers == 0 then
        Sfx.play("error")
        self:showError("No towers on the map yet", "info")
        return
    end
    local idx = dir > 0 and 0 or 1
    for i, t in ipairs(self.towers) do if t == self.selectedPlaced then idx = i end end
    idx = (idx - 1 + dir) % #self.towers + 1
    self.selectedTower = nil
    self.towerPreview = nil
    self.heroSelected = false
    self.allySelected = false
    self.hold = nil
    self.selectedPlaced = self.towers[idx]
    local cx, cy = self.selectedPlaced:getCenter()
    self:movePadCursor(cx, cy)
    Sfx.play("select")
end

function GameState:stepSpeed(dir)
    local idx = 1
    for i, sp in ipairs(GameState.SPEEDS) do if sp == self.speed then idx = i end end
    local n = math.max(1, math.min(#GameState.SPEEDS, idx + dir))
    if n == idx then Sfx.play("error"); return end
    self:setSpeed(GameState.SPEEDS[n])
end

-- Battle buttons; returns true when handled (else main.lua sends the
-- button's menu key: A Enter, B Esc, Start pause, Back key reference)
function GameState:gamepadpressed(button)
    if self.isGameOver or self.showKeys then return false end
    Input.notePad()
    self:ensurePadCursor()
    if button == "start" then
        -- B cancels first; Start always pauses
        self.hold = nil
        self:pauseGame()
    elseif button == "a" then
        local sx, sy = self:worldToScreen(self.padCursor.x, self.padCursor.y)
        self:mousepressed(sx, sy, 1)
    elseif button == "x" then
        self:tryUpgrade()
    elseif button == "y" then
        if self.selectedPlaced then
            self:beginSell("pad")
        elseif self:canCallWave() then
            self:callWave()
        else
            Sfx.play("error")
        end
    elseif button == "leftshoulder" or button == "rightshoulder" then
        local dir = button == "leftshoulder" and -1 or 1
        -- on a selected tower the shoulders change its target instead
        if self:openPaths() then
            self.pathPick = dir < 0 and 1 or 2
            Sfx.play("select")
        elseif self.selectedPlaced then self:cycleAim(dir)
        else self:cycleArmory(dir) end
    elseif button == "triggerleft" then
        self:castAbility(1)
    elseif button == "triggerright" then
        self:castAbility(2)
    elseif button == "rightstick" then
        self:castAbility(3)
    elseif button == "leftstick" then
        if self.hero and not self.hero:isDown() then self:movePadCursor(self.hero.x, self.hero.y) end
        self:toggleHeroSelected()
    elseif button == "dpup" or button == "dpdown" then
        local want = button == "dpup" and "supply1" or "supply2"
        for _, ware in ipairs(Wares.satchel()) do
            if ware.action == want then self:useSupply(ware) end
        end
    elseif button == "dpleft" then
        self:stepSpeed(-1)
    elseif button == "dpright" then
        self:stepSpeed(1)
    elseif button == "rightstickleft" then
        self:padCycleTowers(-1)
    elseif button == "rightstickright" then
        self:padCycleTowers(1)
    else
        return false
    end
    return true
end

function GameState:gamepadreleased(button)
    if button == "y" and self.hold and self.hold.source == "pad" then
        self.hold = nil
        return true
    end
    return false
end

-- Cursor: corner brackets on the cell, a dot on the exact point
function GameState:drawPadCursor()
    if not self:padActive() or self.isGameOver then return end
    -- brackets of a 32 px square centered on the cursor
    local c, ts = self.padCursor, 32
    local x, y = c.x - ts / 2, c.y - ts / 2
    local pulse = 0.75 + 0.25 * math.sin(self.clock * 5)
    -- Champion selected: where A would send it
    local h = self.hero
    if self.heroSelected and h and not h:isDown() then
        love.graphics.setColor(h.color[1], h.color[2], h.color[3], 0.5)
        love.graphics.setLineWidth(1.5)
        love.graphics.line(h.x, h.y, c.x, c.y)
        love.graphics.ellipse("line", c.x, c.y, 9, 4.5, 20)
        love.graphics.setLineWidth(1)
    end
    local L = 8
    love.graphics.setLineWidth(3)
    love.graphics.setColor(0.1, 0.07, 0.04, 0.6)
    for pass = 1, 2 do
        if pass == 2 then
            Theme.setColor(Theme.colors.goldLight, pulse)
            love.graphics.setLineWidth(2)
        end
        love.graphics.line(x, y + L, x, y, x + L, y)
        love.graphics.line(x + ts - L, y, x + ts, y, x + ts, y + L)
        love.graphics.line(x, y + ts - L, x, y + ts, x + L, y + ts)
        love.graphics.line(x + ts - L, y + ts, x + ts, y + ts, x + ts, y + ts - L)
    end
    love.graphics.setLineWidth(1)
    love.graphics.setColor(0.1, 0.07, 0.04, 0.7)
    love.graphics.circle("fill", c.x, c.y, 4, 16)
    Theme.setColor(Theme.colors.goldLight)
    love.graphics.circle("fill", c.x, c.y, 2.5, 16)
    love.graphics.setColor(1, 1, 1, 1)
end

-- "Archer Tower" -> "Archer": the Armory already says these are towers.
local function shortTowerName(name)
    return (name:gsub("%s+Tower$", ""))
end

-- Caps title that steps its font down until it fits `room` pixels
local function fitTitle(text, x, y, size, tracking, room)
    local f = Theme.font("caps", size)
    local s = size
    while s > 11 and Theme.trackedWidth(text, f, tracking) > room do
        s = s - 1
        f = Theme.font("caps", s)
    end
    Theme.printTracked(text, x, y + (size - s) / 2, f, tracking)
end

local function heroName(hero)
    if type(hero) == "table" then return hero.name or hero.id or "Champion" end
    if type(hero) == "string" then return (hero:gsub("_", " "):gsub("^%l", string.upper)) end
    return "Champion"
end

local function prettyId(id)
    return (tostring(id):gsub("_", " "):gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end))
end

local function article(name)
    return name:match("^[AEIOUaeiou]") and "An" or "A"
end

local function plural(name, n)
    if n == 1 then return name end
    return name .. "s"
end

local function enemyName(t)
    local Enemy = require 'systems.enemy'
    return (Enemy.types and Enemy.types[t] and Enemy.types[t].name) or prettyId(t)
end

local function joinList(parts)
    if #parts == 0 then return "" end
    if #parts == 1 then return parts[1] end
    return table.concat(parts, ", ", 1, #parts - 1) .. " and " .. parts[#parts]
end

local function fmtTime(t)
    t = math.floor(t or 0)
    return string.format("%d:%02d", math.floor(t / 60), t % 60)
end
GameState.fmtTime = fmtTime

-- Shown on the results eyebrow and in the field notes
function GameState:levelName()
    if self.levelInfo and self.levelInfo.name then return self.levelInfo.name end
    if self.level then return self.level.name end
    if self.levelId then return prettyId(self.levelId) end
    return "Training Field"
end

------------------------------------------------------------------------
-- HUD
------------------------------------------------------------------------

function GameState:drawHUD()
    self:selectedCard()
    self:drawStatus()
    self:drawControls()
    self:drawZoomChip()
    self:drawTowerBox()
    self:drawSatchel()
    self:drawHeroPlate()
    if self.ui.card then self:drawSelectedCard(self.ui.card) end
    self:drawNextChip()
    self:drawInfoCard()
    self:drawSatchelTip()
    self:drawBanner()
    if self.objective then self.objective:drawLine(self.ui.notices.x, self.ui.notices.y) end
    self:drawErrorMessages()
    self:drawDeedToast()
end

-- HUD box background: see-through (HUD_ALPHA) so the map shows under it,
-- solid while the pointer is on it
GameState.HUD_ALPHA = 0.4
function GameState:hudGlass(r, radius)
    local g = Theme.colors.glass
    if self:isMouseOver(r) then
        Theme.glass(r.x, r.y, r.width, r.height, radius)
    else
        Theme.glass(r.x, r.y, r.width, r.height, radius, { shadow = false,
            fill = { g[1], g[2], g[3], GameState.HUD_ALPHA }, line = { 0.94, 0.82, 0.48, 0.3 } })
    end
end

-- A HUD point over one of the boxes or an open card (clicks there do not
-- reach the map)
function GameState:overHud(x, y)
    local ui = self.ui
    for _, r in ipairs(ui.boxes or {}) do
        if self:pointInRect(x, y, r) then return true end
    end
    if ui.card and self:pointInRect(x, y, ui.card) then return true end
    if ui.next and self:pointInRect(x, y, ui.next) then return true end
    return false
end

-- While zoomed in: the zoom level and a Fit chip that shows the whole map
function GameState:drawZoomChip()
    if not self:zoomed() then return end
    local r = self.ui.zoomFit
    local mx, my = self:mouseDesign()
    local hover = self:pointInRect(mx, my, r)
    Theme.glass(r.x, r.y, r.width, r.height, r.height / 2)
    if hover then
        Theme.outline(r.x, r.y, r.width, r.height, r.height / 2, Theme.colors.goldLight, 1.5)
    end
    -- four corner ticks: "fit to frame"
    local cx, cy, k = r.x + 18, r.y + r.height / 2, 6
    Theme.setColor(Theme.colors.goldLight)
    love.graphics.setLineWidth(1.5)
    for _, d in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
        local x, y = cx + d[1] * k, cy + d[2] * k
        love.graphics.line(x, y - d[2] * 3, x, y, x - d[1] * 3, y)
    end
    love.graphics.setLineWidth(1)
    Theme.setColor(Theme.colors.text)
    local f = Theme.font("capsSemi", 11)
    Theme.printTracked("FIT", r.x + 32, cy - f:getHeight() / 2, f, 1.6)
    -- the zoom level, on the right
    Theme.setColor(Theme.colors.textMuted)
    local zf = Theme.font("medium", 13, { fixed = true })
    Theme.print(string.format("%.1f\195\151", self.zoom), r.x + r.width - 12, cy - zf:getHeight() / 2 - 1, zf, "right")
    love.graphics.setColor(1, 1, 1, 1)
end

-- Status box, top center: gold, lives, wave and its progress
function GameState:drawStatus()
    local bar = self.ui.status
    local cy = bar.y + bar.height / 2
    self:hudGlass(bar, bar.height / 2)

    local num = Theme.font("caps", 17)
    local small = Theme.font("italic", 14)
    local label = Theme.font("capsSemi", 11)
    local numY = cy - num:getHeight() / 2 - 1

    -- Gold
    Theme.coin(bar.x + 24, cy, 9)
    Theme.setColor(Theme.colors.goldPale)
    Theme.print(tostring(self.resources), bar.x + 40, numY, num)

    -- Lives (flashes red with "-N" when a foe reaches the keep)
    local lx = bar.x + 128
    if self.livesFlash > 0 then
        local a = math.min(1, self.livesFlash / 0.4)
        Theme.solid(bar.x + 114, bar.y + 5, 112, bar.height - 10, (bar.height - 10) / 2, { 0.86, 0.24, 0.16, 0.45 * a })
        Theme.outline(bar.x + 114, bar.y + 5, 112, bar.height - 10, (bar.height - 10) / 2, { 1, 0.62, 0.56, a }, 1.5)
    end
    Theme.heart(lx, cy, 18)
    Theme.setColor(self.lives <= 5 and Theme.colors.danger or Theme.colors.textBright)
    local livesText = tostring(math.max(0, self.lives))
    Theme.print(livesText, lx + 16, numY, num)
    Theme.setColor(Theme.colors.textMuted)
    Theme.print("of " .. self.maxLives, lx + 22 + num:getWidth(livesText), cy - small:getHeight() / 2, small)
    for _, f in ipairs(self.livesFloats) do
        local t = f.age / f.life
        local rise = Theme.reduceMotion() and 0 or 18 * t
        Fx.outlined("-" .. f.value, lx + 6, bar.y + bar.height + 2 + rise, Theme.font("caps", 20),
            Theme.colors.danger, 1 - t * t, "center")
    end

    -- Separators
    love.graphics.setColor(0.94, 0.82, 0.48, 0.25)
    love.graphics.line(bar.x + 106, bar.y + 10, bar.x + 106, bar.y + bar.height - 10)
    love.graphics.line(bar.x + 234, bar.y + 10, bar.x + 234, bar.y + bar.height - 10)

    -- Wave, with its progress as a thin bar under it
    local wx = bar.x + 248
    Theme.setColor(Theme.colors.gold)
    Theme.printTracked("WAVE", wx, cy - label:getHeight() / 2 - 2, label, 1.6)
    local waveText = math.max(self.wave, 0) .. "/" .. self.maxWaves
    Theme.setColor(Theme.colors.textBright)
    Theme.print(waveText, bar.x + bar.width - 18, numY - 2, num, "right")

    local remaining = #self.waveEnemies
    for _, e in ipairs(self.enemies) do if not e.dead then remaining = remaining + 1 end end
    local progress = 0
    if self.waveInProgress and self.waveTotal > 0 then
        progress = 1 - remaining / self.waveTotal
    elseif self.wave > 0 then
        progress = 1
    end
    local px, pw, ph, py = wx, bar.x + bar.width - 18 - wx, 3, bar.y + bar.height - 9
    Theme.solid(px, py, pw, ph, ph / 2, { 0, 0, 0, 0.45 })
    if progress > 0 then
        Theme.fill(px, py, math.max(ph, pw * progress), ph, ph / 2, Theme.stops.gilt)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Controls box, top right: pause, speed (each click steps up and wraps),
-- call wave
function GameState:drawControls()
    -- ? : the key help card
    local q = self.ui.help
    local qhover = self:isMouseOver(q)
    local qcx, qcy = q.x + q.width / 2, q.y + q.height / 2
    self:hudGlass(q, q.height / 2)
    if qhover or self.showKeys then
        Theme.solid(q.x + 2, q.y + 2, q.width - 4, q.height - 4, (q.height - 4) / 2, { 0.94, 0.82, 0.48, 0.14 })
    end
    Theme.setColor((qhover or self.showKeys) and Theme.colors.goldPale or Theme.colors.text)
    local qf = Theme.font("caps", 18)
    Theme.print("?", qcx, qcy - qf:getHeight() / 2, qf, "center")
    Theme.keycap(Input.hint("keyHelp"), q.x + q.width + 2, q.y - 5, { align = "right", size = 9, height = 15, minWidth = 15 })

    -- Pause
    local p = self.ui.pause
    local hover = self:isMouseOver(p)
    local pcx, pcy = p.x + p.width / 2, p.y + p.height / 2
    local r = p.height / 2 - 1
    Theme.circle(pcx, pcy, r, hover and Theme.stops.giltHover or Theme.stops.gilt)
    love.graphics.setColor(0.48, 0.34, 0.09, 1)
    love.graphics.circle("line", pcx, pcy, r, 32)
    Theme.setColor(Theme.colors.inkButton)
    love.graphics.rectangle("fill", pcx - 5.5, pcy - 7, 4, 14, 1, 1)
    love.graphics.rectangle("fill", pcx + 1.5, pcy - 7, 4, 14, 1, 1)

    -- Speed
    local sp = self.ui.speed
    local shover = self:isMouseOver(sp)
    local scx, scy = sp.x + sp.width / 2, sp.y + sp.height / 2
    local fast = (self.speed or 1) > 1
    self:hudGlass(sp, sp.height / 2)
    if fast then
        Theme.fill(sp.x + 2, sp.y + 2, sp.width - 4, sp.height - 4, (sp.height - 4) / 2, Theme.stops.gilt)
        Theme.setColor(Theme.colors.inkButton)
    else
        if shover then Theme.solid(sp.x + 2, sp.y + 2, sp.width - 4, sp.height - 4, (sp.height - 4) / 2, { 0.94, 0.82, 0.48, 0.14 }) end
        Theme.setColor(shover and Theme.colors.goldPale or Theme.colors.text)
    end
    local sf = Theme.font("caps", 15)
    Theme.print((self.speed or 1) .. "\195\151", scx, scy - sf:getHeight() / 2, sf, "center")
    Theme.keycap(Input.hint("speed"), sp.x + sp.width + 2, sp.y - 5, { align = "right", size = 9, height = 15, minWidth = 15 })

    self:drawCallButton()
    love.graphics.setColor(1, 1, 1, 1)
end

-- Next wave chip, top, just left of the ? button and pause: the coming
-- foes as small orbs with their counts; hovering it names them. Auto-call
-- is in Settings > Gameplay.
function GameState:nextWaveChip()
    local c = self.ui.controls
    local n = self.wave + 1
    local label = n > self.maxWaves and "FINAL" or ("NEXT " .. n)
    local groups = n <= self.maxWaves and self:waveGroups(n) or {}
    local lf = Theme.font("capsSemi", 10)
    local step = 30
    local right = self.ui.help.x      -- the chip sits left of the ? button
    local left = self.ui.status.x + self.ui.status.width + 8
    local room = right - 8 - left
    local base = 12 + Theme.trackedWidth(label, lf, 1.4) + 10
    local fit = math.max(0, math.floor((room - base - 8) / step))
    local shown = math.min(#groups, fit)
    local w = base + shown * step + 6
    local chip = { x = right - 8 - w, y = c.y, width = w, height = c.height,
        label = label, groups = groups, shown = shown, base = base, step = step }
    self.ui.next = chip
    return chip
end

function GameState:drawNextChip()
    if self.isGameOver then self.ui.next = nil return end
    local r = self:nextWaveChip()
    self:hudGlass(r, r.height / 2)
    local cy = r.y + r.height / 2
    Theme.setColor(Theme.colors.gold)
    local lf = Theme.font("capsSemi", 10)
    Theme.printTracked(r.label, r.x + 12, cy - lf:getHeight() / 2, lf, 1.4)
    local cf = Theme.font("caps", 10)
    for i = 1, r.shown do
        local g = r.groups[i]
        local ox = r.x + r.base + (i - 1) * r.step + r.step / 2
        local boss = GameState.isBossType(g.type)
        Fx.enemyOrb(g.type, ox, cy - 5, 11, boss)
        Fx.outlined("\195\151" .. g.count, ox, cy + 6, cf, boss and Theme.hex("#FFB4A6") or Theme.colors.textBright, 1, "center")
    end
    if self:isMouseOver(r) then
        -- names, under the chip
        local names = {}
        for _, g in ipairs(r.groups) do
            names[#names + 1] = g.count .. " " .. plural(enemyName(g.type), g.count) .. (GameState.isBossType(g.type) and " (boss)" or "")
        end
        local text = #names > 0 and joinList(names) or "No more waves after this one. Hold the keep."
        local f = Theme.font("italic", 14)
        local w = 260
        local lines = Theme.wrap(text, f, w - 24)
        local h = 16 + #lines * Theme.pitch(18, 14)
        local x = math.max(r.x + r.width - w, Theme.designBounds(FRAME).left + 6)
        local y = r.y + r.height + 6
        Theme.solid(x, y, w, h, 10, { 0.12, 0.08, 0.05, 0.95 })
        Theme.outline(x, y, w, h, 10, { 0.94, 0.82, 0.48, 0.6 }, 1)
        Theme.setColor(Theme.hex("#D6C4A4"))
        for k, line in ipairs(lines) do Theme.print(line, x + 12, y + 8 + (k - 1) * Theme.pitch(18, 14), f) end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Next wave composition from the wave generator (real counts).
function GameState:waveGroups(n)
    local list = self:generateWaveEnemies(n)
    local groups, idx = {}, {}
    for _, t in ipairs(list) do
        if not idx[t] then
            idx[t] = #groups + 1
            groups[idx[t]] = { type = t, count = 0 }
        end
        groups[idx[t]].count = groups[idx[t]].count + 1
    end
    return groups, #list
end

-- The dragon is the boss-class foe: the wave generator puts it at the end
-- of waves 8 and later, and it has by far the most health.
function GameState.isBossType(t)
    return t == "dragon"
end

function GameState:compositionText(groups)
    local parts = {}
    for _, g in ipairs(groups) do
        parts[#parts + 1] = g.count .. " " .. plural(enemyName(g.type), g.count)
    end
    return joinList(parts)
end

-- Which map edge entrance i (default 1) comes in from, or nil when its
-- road starts inside the field (a portal, a ruin)
function GameState:spawnDirection(i)
    local road = self.map.roads[i or 1]
    if not road then return nil end
    local x, y = road:pointAt(0)
    local u = Levels.UNIT
    if x <= u then return "west" end
    if x >= self.map.width - u then return "east" end
    if y <= u then return "north" end
    if y >= self.map.height - u then return "south" end
    return nil
end

-- Towers box, bottom right: one button per tower (icon, cost, hotkey);
-- the stats card above it names the one under the mouse
function GameState:drawTowerBox()
    local panel = self.ui.towerPanel
    self:hudGlass(panel, 16)

    local Tower = require("systems.tower")
    local costFont = Theme.font("medium", 15)
    self.hoverTowerId = nil

    for i, b in ipairs(self:getTowerButtons()) do
        local tower = b.tower
        local hover = self:isMouseOver(b)
        local selected = self.selectedTower == b.id
        local affordable = tower.cost <= self.resources
        local a = affordable and 1 or 0.5
        if hover then self.hoverTowerId = b.id end

        if selected then
            Theme.solid(b.x, b.y, b.width, b.height, 12, { 0.94, 0.82, 0.48, 0.18 })
            Theme.outline(b.x, b.y, b.width, b.height, 12, Theme.colors.goldLight, 1.5)
        else
            Theme.solid(b.x, b.y, b.width, b.height, 12, { 1, 0.95, 0.84, hover and 0.12 or 0.05 })
            Theme.outline(b.x, b.y, b.width, b.height, 12, { 0.94, 0.82, 0.48, hover and 0.6 or 0.22 }, 1)
        end

        local ocx, ocy = b.x + b.width / 2, b.y + 26
        Theme.orb(ocx, ocy, 20, { alpha = a, glow = selected })
        love.graphics.setColor(1, 1, 1, a)
        if not Tower.drawIcon(b.id, ocx - 18, ocy - 22, 36, 40) then
            Theme.diamond(ocx, ocy, 8, Theme.colors.goldDeep)
        end

        -- cost along the bottom
        local cost = tostring(tower.cost)
        local cw = 14 + costFont:getWidth(cost)
        local cx0 = b.x + (b.width - cw) / 2
        local cyc = b.y + b.height - 10
        Theme.coin(cx0 + 5, cyc, 5)
        Theme.setColor(affordable and Theme.colors.goldPale or Theme.colors.danger)
        Theme.print(cost, cx0 + 14, cyc - costFont:getHeight() / 2 - 1, costFont)

        if i <= 6 and Input.hint("tower" .. i) ~= "" then
            Theme.keycap(Input.hint("tower" .. i), b.x + 3, b.y + 3, { size = 9, height = 15, minWidth = 15 })
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Satchel box, left of the towers box: supplies bought from the
-- Quartermaster, used with a key or a click
function GameState:satchelButtons()
    local box = self.ui.satchel
    local list = Wares.satchel()
    local out = {}
    local pad, gap = 6, 4
    local h = (box.height - 2 * pad - gap * (#list - 1)) / math.max(1, #list)
    for i, ware in ipairs(list) do
        out[i] = { ware = ware, x = box.x + pad, y = box.y + pad + (i - 1) * (h + gap), width = box.width - 2 * pad, height = h }
    end
    return out
end

local function supplyGlyph(ware, cx, cy, a)
    if ware.use and ware.use.lives then
        Theme.heart(cx, cy + 1, 16, Theme.hex("#C9483A"))
    else
        love.graphics.setColor(0.62, 0.82, 1, a)
        love.graphics.setLineWidth(2)
        for k = 0, 2 do
            local ang = k * math.pi / 3
            love.graphics.line(cx - math.cos(ang) * 8, cy - math.sin(ang) * 8, cx + math.cos(ang) * 8, cy + math.sin(ang) * 8)
        end
        love.graphics.setLineWidth(1)
    end
end

function GameState:drawSatchel()
    local buttons = self:satchelButtons()
    self.satchelHover = nil
    if #buttons == 0 then return end
    local box = self.ui.satchel
    self:hudGlass(box, 16)
    for _, b in ipairs(buttons) do
        local n = Treasury.stock(b.ware.id)
        local hover = self:isMouseOver(b)
        local a = n > 0 and 1 or 0.45
        Theme.solid(b.x, b.y, b.width, b.height, 10, { 1, 0.95, 0.84, (hover and n > 0) and 0.12 or 0.05 })
        Theme.outline(b.x, b.y, b.width, b.height, 10, { 0.94, 0.82, 0.48, (hover and n > 0) and 0.6 or 0.22 }, 1)
        love.graphics.setColor(1, 1, 1, a)
        supplyGlyph(b.ware, b.x + 14, b.y + b.height / 2, a)
        Theme.setColor(Theme.colors.textBright, a)
        local label = b.ware.use.lives and "REPAIR" or "FREEZE"
        Theme.printTracked(label, b.x + 28, b.y + 3, Theme.font("capsSemi", 10), 1)
        Theme.setColor(n > 0 and Theme.colors.goldPale or Theme.colors.textMuted)
        Theme.print("\195\151" .. n, b.x + 28, b.y + 15, Theme.font("medium", 13))
        Theme.keycap(Input.hint(b.ware.action), b.x + b.width - 4, b.y + b.height - 18, { align = "right", size = 9, height = 15, minWidth = 15 })
        if hover then
            self.satchelHover = { ware = b.ware, rect = b, stock = n }
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function GameState:drawSatchelTip()
    local h = self.satchelHover
    if not h then return end
    local w = 300
    local f = Theme.font("italic", 14)
    local lines = Theme.wrap(h.ware.description or "", f, w - 28)
    local ht = 54 + #lines * 18
    -- above the satchel box, kept on screen
    local b = Theme.designBounds(FRAME)
    local x = math.min(self.ui.satchel.x, b.right - 6 - w)
    local y = self.ui.satchel.y - ht - 8
    Theme.solid(x, y, w, ht, 12, { 0.12, 0.08, 0.05, 0.95 })
    Theme.outline(x, y, w, ht, 12, { 0.94, 0.82, 0.48, 0.6 }, 1)
    Theme.setColor(Theme.colors.textBright)
    Theme.print(h.ware.name, x + 14, y + 10, Theme.font("caps", 14))
    Theme.setColor(h.stock > 0 and Theme.colors.goldLight or Theme.colors.textMuted)
    Theme.print(h.stock > 0 and (h.stock .. " in your satchel") or "None left: the Quartermaster sells them",
        x + 14, y + 30, Theme.font("italic", 13))
    Theme.setColor(Theme.hex("#D6C4A4"))
    for k, line in ipairs(lines) do Theme.print(line, x + 14, y + 48 + (k - 1) * Theme.pitch(18, 14), f) end
    love.graphics.setColor(1, 1, 1, 1)
end

function GameState:useSupply(ware)
    if self.isGameOver then return end
    local n = Treasury.stock(ware.id)
    if n <= 0 then
        Sfx.play("error")
        self:showError("No " .. ware.name .. " in your satchel: the Quartermaster sells them", "info")
        return false
    end
    if ware.use.lives then
        if self.lives >= (self.maxLives or self.lives) then
            Sfx.play("error")
            self:showError("Lives are already full", "info")
            return false
        end
        Treasury.useSupply(ware.id)
        local before = self.lives
        self.lives = math.min(self.maxLives or self.lives, self.lives + ware.use.lives)
        local got = self.lives - before
        Sfx.play("cast")
        Sfx.play("heal")
        self:showError(ware.name .. ": +" .. got .. (got == 1 and " life" or " lives") .. " (" .. Treasury.stock(ware.id) .. " left)", "gold")
    elseif ware.use.freeze then
        local any = false
        for _, e in ipairs(self.enemies) do if not e.dead and not e.reachedEnd then any = true end end
        if not any then
            Sfx.play("error")
            self:showError("No foes on the field", "info")
            return false
        end
        Treasury.useSupply(ware.id)
        for _, e in ipairs(self.enemies) do
            if not e.dead and not e.reachedEnd and e.applySlowEffect then e:applySlowEffect(1, ware.use.freeze) end
        end
        self.frost = 1
        Sfx.play("cast")
        self:showError(ware.name .. ": foes frozen for " .. ware.use.freeze .. "s (" .. Treasury.stock(ware.id) .. " left)", "gold")
    end
    self.stats.suppliesUsed = (self.stats.suppliesUsed or 0) + 1
    return true
end

function GameState:canCallWave()
    return not self.waveInProgress and self.wave < self.maxWaves and not self.isGameOver
end

function GameState:drawCallButton()
    local btn = self.ui.startWave
    if self:canCallWave() then
        local sub
        if self.autoCallTimer then
            sub = "+" .. GameState.EARLY_CALL_BONUS .. " early · auto " .. fmtTime(math.ceil(self.autoCallTimer))
        elseif self.wave == 0 then
            sub = "The horde waits"
        elseif not Prefs.get("autoCallWaves") then
            sub = "Auto-call is off"
        end
        if self.autoCallTimer and not Theme.reduceMotion() then
            -- ready glow
            local pulse = 0.5 + 0.5 * math.sin(self.clock * 3)
            Theme.outline(btn.x - 6, btn.y - 6, btn.width + 12, btn.height + 12, btn.height / 2 + 6,
                { 0.94, 0.82, 0.48, 0.25 + 0.25 * pulse }, 3)
        end
        Theme.giltButton(btn, "Call Wave " .. (self.wave + 1), {
            hover = self:isMouseOver(btn), size = 13, sub = sub })
        Theme.keycap(Input.hint("callWave"), btn.x + btn.width - 14, btn.y - 5, { align = "right", size = 9, height = 15, minWidth = 15 })
    else
        self:hudGlass(btn, btn.height / 2)
        Theme.ghostButton(btn, self.waveInProgress and "In progress" or "All called",
            { size = 12, disabled = true })
    end
end

-- The tower type the stats card shows: the tower button under the mouse
function GameState:infoTowerId()
    local id = self.hoverTowerId
    return id and self.towerData[id] and id or nil
end

-- Stats card: pops up above the tower button under the mouse, kept on
-- screen
function GameState:drawInfoCard()
    local id = self:infoTowerId()
    if not id then return end
    local tower = self.towerData[id]
    local card = self.ui.info
    local b = Theme.designBounds(FRAME)
    for _, btn in ipairs(self:getTowerButtons()) do
        if btn.id == id then
            card.x = math.max(b.left + 6, math.min(b.right - 6 - card.width, btn.x + btn.width / 2 - card.width / 2))
        end
    end
    Theme.parchment(card.x, card.y, card.width, card.height, 16, { shadow = true })

    -- Icon medallion
    local ocx, ocy = card.x + 50, card.y + card.height / 2
    Theme.orb(ocx, ocy, 32, { ring = Theme.colors.goldDeep })
    require("systems.tower").drawIcon(id, ocx - 28, ocy - 34, 56, 64)

    -- Name and description
    local tx, textW = card.x + 98, 160
    Theme.setColor(Theme.colors.ink)
    fitTitle(shortTowerName(tower.name):upper(), tx, card.y + 16, 16, 1.5, card.width - 162 - 14 - 98 - 10)
    local descFont = Theme.font("italic", 15)
    Theme.setColor(Theme.colors.inkMuted)
    local lines = Theme.wrap(tower.description or "", descFont, textW)
    -- the hint lines sit on the card bottom; the description takes what is left
    local bottom = card.y + card.height - 4
    local hintF, subF = Theme.font("medium", 14), Theme.font("body", 13)
    local hintTop = bottom
    if tower.cost > self.resources then
        hintTop = math.min(card.y + 86, bottom - hintF:getHeight())
        love.graphics.setColor(0.6, 0.18, 0.12, 1)
        Theme.print(Theme.ellipsize("Need " .. (tower.cost - self.resources) .. " more gold", hintF, textW + 4), tx, hintTop, hintF)
    elseif self.selectedTower == id then
        local subY = math.min(card.y + 98, bottom - subF:getHeight())
        hintTop = math.min(card.y + 80, subY - Theme.pitch(18, 14))
        Theme.setColor(Theme.colors.goldDeep)
        -- two short lines: the stat column starts right after textW
        local pad = Input.lastDevice == "gamepad"
        Theme.print(pad and "Aim, then A builds" or Input.touch and "Tap the map to aim" or "Click to build", tx, hintTop, hintF)
        Theme.setColor(Theme.colors.inkMuted)
        Theme.print(pad and "B cancels" or Input.touch and "Tap again to build" or "Right-click cancels", tx, subY, subF)
    end
    Theme.setColor(Theme.colors.inkMuted)
    Theme.printLines(lines, tx, card.y + 42, descFont,
        { size = 15, pitch = 18, maxLines = 2, room = hintTop - card.y - 42, width = textW })

    -- Stats
    local sx, sw = card.x + card.width - 162, 146
    love.graphics.setColor(0.54, 0.42, 0.2, 0.4)
    love.graphics.line(sx - 14, card.y + 18, sx - 14, card.y + card.height - 18)
    local stats = {
        { "DAMAGE", tostring(tower.damage or "-") },
        { "RANGE", tostring(tower.range or "-") },
        { "SPEED", tower.attackSpeed and (tower.attackSpeed .. "s") or "-" },
    }
    local sp = Tiers.specialStat(tower)
    if sp then stats[3] = { sp.label, Tiers.specialText(sp) } end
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

-- Refund: a share of the build cost plus every upgrade paid for it
function GameState:sellValue(tower)
    return math.floor((tower.invested or tower.cost or 0) * GameState.SELL_RATE)
end

-- The next rank of a built tower and whether it can be raised now:
-- tier (or nil at the top), state = "ok" | "locked" | "gold" | "max".
-- Ranks are unlocked in the Workshop (crowns); raising one costs gold.
function GameState:nextRank(tower)
    local rank = tower.level or 1
    local tier = Tiers.next(tower.id, rank)
    if not tier then return nil, "max" end
    if (self.unlockedRanks and self.unlockedRanks[tower.id] or 1) <= rank then return tier, "locked" end
    if self.resources < tier.gold then return tier, "gold" end
    return tier, "ok"
end

function GameState:upgradeAvailable(tower)
    local _, state = self:nextRank(tower)
    return state == "ok"
end

-- Card of the selected built tower, beside it (right, else left), clear of
-- the top and bottom HUD rows and kept on screen. Sets ui.card and its
-- buttons (nil when no tower is selected).
GameState.CARD_W, GameState.CARD_H = 440, 120
GameState.PATH_H, GameState.PATH_TOP = 76, 142 -- the two rank III paths under the card
function GameState:selectedCard()
    local ui = self.ui
    local t = self.selectedPlaced
    ui.pathBtns = nil
    if not t or self.isGameOver then
        ui.card, ui.upgradeBtn, ui.sellBtn, ui.aimBtn = nil, nil, nil, nil
        return nil
    end
    local b = Theme.designBounds(FRAME)
    local w, h = GameState.CARD_W, GameState.CARD_H
    local paths = self:openPaths()
    if paths then h = GameState.PATH_TOP + #paths * (GameState.PATH_H + 8) + 8
    elseif t.path then h = h + 44 end
    local tx, ty = self:worldToDesign(t.x, t.y)
    local gap = 34 * (self.view.mapScale / self.view.s)
    local x = tx + gap
    if x + w > b.right - 6 then x = tx - gap - w end
    x = math.max(b.left + 6, math.min(b.right - 6 - w, x))
    local top = math.max(ui.status.y + ui.status.height, ui.controls.y + ui.controls.height) + 8
    local bottom = math.min(ui.hero.y, ui.towerPanel.y) - 8
    local y = math.max(top, math.min(bottom - h, ty - h / 2))
    local card = { x = x, y = y, width = w, height = h }
    ui.card = card
    ui.upgradeBtn = { x = card.x + card.width - 168, y = card.y + 16, width = 152, height = 40 }
    ui.sellBtn = { x = card.x + card.width - 168, y = card.y + 64, width = 152, height = 40 }
    ui.aimBtn = { x = card.x + 186, y = card.y + 35, width = 76, height = 20 }
    if paths then
        ui.pathBtns = {}
        for i, p in ipairs(paths) do
            ui.pathBtns[i] = { x = card.x + 16, y = card.y + GameState.PATH_TOP + (i - 1) * (GameState.PATH_H + 8),
                width = card.width - 32, height = GameState.PATH_H, path = p }
        end
    end
    return card
end

-- The two paths while the selected tower's rank III choice is open, or nil.
-- Its Upgrade button opens it; picking one raises the tower for good.
function GameState:openPaths()
    local t = self.selectedPlaced
    if not t or self.choosing ~= t then return nil end
    local tier, state = self:nextRank(t)
    if state ~= "ok" and state ~= "gold" then return nil end
    return tier.rank == 3 and Tiers.paths(t.id) or nil
end

-- One path of the open choice: name, price, what it does
function GameState:drawPath(b, i)
    local tier, state = self:nextRank(self.selectedPlaced)
    local lit = state == "ok" and (self.pathPick == i or self:isMouseOver(b))
    Theme.solid(b.x, b.y, b.width, b.height, 12, { 0.54, 0.42, 0.2, lit and 0.3 or 0.14 })
    Theme.outline(b.x, b.y, b.width, b.height, 12, lit and Theme.colors.goldDeep or { 0.42, 0.31, 0.2, 0.6 }, lit and 2 or 1)
    local alpha = state == "ok" and 1 or 0.6
    Theme.setColor(Theme.colors.ink, alpha)
    fitTitle(b.path.name:upper(), b.x + 14, b.y + 8, 14, 1.2, b.width - 110)
    Theme.print(tier.gold .. " gold", b.x + b.width - 14, b.y + 7, Theme.font("caps", 13), "right")
    local f = Theme.font("body", 14)
    local _, lines = f:getWrap(b.path.text, b.width - 28)
    for k = 1, math.min(2, #lines) do
        Theme.print(lines[k], b.x + 14, b.y + 30 + (k - 1) * 19, f)
    end
    if Input.lastDevice ~= "gamepad" and not Input.touch then
        Theme.keycap(Input.label("tower" .. i), b.x + b.width + 4, b.y - 5,
            { light = true, align = "right", size = 9, height = 15, minWidth = 15 })
    end
end

function GameState:drawSelectedCard(card)
    local t = self.selectedPlaced
    Theme.parchment(card.x, card.y, card.width, card.height, 16, { shadow = true })
    local ocx, ocy = card.x + 46, card.y + GameState.CARD_H / 2
    Theme.orb(ocx, ocy, 30, { ring = Theme.colors.goldDeep, glow = true })
    require("systems.tower").drawIcon(t.id, ocx - 26, ocy - 32, 52, 60)

    local tx = card.x + 88
    Theme.setColor(Theme.colors.ink)
    fitTitle(shortTowerName(t.name or "Tower"):upper(), tx, card.y + 16, 16, 1.4, self.ui.upgradeBtn.x - tx - 12)
    Theme.setColor(Theme.colors.inkMuted)
    Theme.print(t.pathName or "Rank " .. Theme.roman(t.level or 1) .. " of " .. Theme.roman(#Tiers.get(t.id) + 1),
        tx, card.y + 36, Theme.font("italic", 15))

    -- Target: who this tower shoots (click or the aim key to change)
    local Tower = require("systems.tower")
    local ab = self.ui.aimBtn
    local hoverAim = self:isMouseOver(ab)
    Theme.solid(ab.x, ab.y, ab.width, ab.height, ab.height / 2, { 0.54, 0.42, 0.2, hoverAim and 0.26 or 0.14 })
    Theme.outline(ab.x, ab.y, ab.width, ab.height, ab.height / 2, { 0.42, 0.31, 0.2, 0.6 }, 1)
    Theme.setColor(Theme.colors.ink)
    local af = Theme.font("caps", 10)
    Theme.printTracked((Tower.AIM_NAMES[t.aim or "first"] or "First"):upper(), ab.x + ab.width / 2,
        ab.y + (ab.height - af:getHeight()) / 2, af, 1, "center")
    Theme.keycap(Input.hint("aim"), ab.x + ab.width + 2, ab.y - 6, { light = true, align = "right", size = 9, height = 15, minWidth = 15 })
    if hoverAim then
        -- what the setting means, in a tag over the card
        local tip = "Shoots " .. Tower.AIM_HELP[t.aim or "first"] .. ". Click to change."
        local tf = Theme.font("body", 14)
        local tw = tf:getWidth(tip) + 20
        local tipX, tipY = ab.x - 10, card.y - 34
        Theme.solid(tipX, tipY, tw, 26, 8, { 0.1, 0.07, 0.05, 0.92 })
        Theme.setColor(Theme.colors.text)
        Theme.print(tip, tipX + 10, tipY + (26 - tf:getHeight()) / 2, tf)
    end

    -- stat chips
    local function round(v) return type(v) == "number" and tostring(math.floor(v + 0.5)) or "-" end
    local chips = {
        { round(t.damage), "Damage" },
        { round(t.range), "Range" },
        { tostring(t.kills or 0), "Slain" },
    }
    local cw, gap = 54, 5
    for i, c in ipairs(chips) do
        local x = tx + (i - 1) * (cw + gap)
        local y = card.y + 60
        Theme.solid(x, y, cw, 44, 10, { 0.54, 0.42, 0.2, 0.14 })
        Theme.setColor(Theme.colors.ink)
        Theme.print(c[1], x + cw / 2, y + 4, Theme.font("caps", 16), "center")
        Theme.setColor(Theme.colors.inkMuted)
        Theme.print(c[2], x + cw / 2, y + 24, Theme.font("body", 13), "center")
    end

    -- Upgrade to the next rank for gold, or disabled with the reason
    local up = self.ui.upgradeBtn
    local tier, state = self:nextRank(t)
    if state == "ok" then
        Theme.giltButton(up, "Rank " .. Theme.roman(tier.rank) .. " · " .. tier.gold, { hover = self:isMouseOver(up), size = 12 })
    else
        local reason = state == "max" and "Highest rank"
            or state == "locked" and "Unlock in the Workshop"
            or ("Need " .. (tier.gold - self.resources) .. " more gold")
        Theme.ghostButton(up, "", { onLight = true, disabled = true })
        Theme.setColor(Theme.colors.ink, 0.55)
        local f = Theme.font("caps", 11)
        Theme.printTracked(state == "max" and "UPGRADE" or ("RANK " .. Theme.roman(tier.rank) .. " · " .. tier.gold),
            up.x + up.width / 2, up.y + 6, f, 1.2, "center")
        Theme.print(reason, up.x + up.width / 2, up.y + 20, Theme.font("italic", 13), "center")
    end
    Theme.keycap(Input.hint("upgrade"), up.x + up.width + 2, up.y - 6, { light = true, align = "right", size = 9, height = 15, minWidth = 15 })

    -- Rank III: the choice of two paths, or what the picked one does
    if self.ui.pathBtns then
        Theme.setColor(Theme.colors.ink)
        Theme.print("Pick one path. It stays until you sell the tower.", card.x + 18, card.y + 117, Theme.font("italic", 15))
        for i, b in ipairs(self.ui.pathBtns) do self:drawPath(b, i) end
    elseif t.path then
        Theme.setColor(Theme.colors.ink)
        local pf = Theme.font("body", 14)
        local _, lines = pf:getWrap(t.pathText, card.width - 36)
        for k = 1, math.min(2, #lines) do
            Theme.print(lines[k], card.x + 18, card.y + 114 + (k - 1) * 19, pf)
        end
    end

    -- Sell, with hold-to-sell progress
    local sb = self.ui.sellBtn
    local hover = self:isMouseOver(sb)
    local value = self:sellValue(t)
    local holding = self.hold ~= nil
    if hover or holding then Theme.solid(sb.x, sb.y, sb.width, sb.height, sb.height / 2, { 0.54, 0.42, 0.2, 0.14 }) end
    if holding then
        local p = math.min(1, self.hold.t / GameState.HOLD_TO_SELL)
        Theme.withMask(function()
            love.graphics.rectangle("fill", sb.x, sb.y, sb.width * p, sb.height)
        end, function()
            Theme.fill(sb.x, sb.y, sb.width, sb.height, sb.height / 2, Theme.stops.gilt)
        end)
    end
    Theme.outline(sb.x, sb.y, sb.width, sb.height, sb.height / 2, { 0.42, 0.31, 0.2, 0.75 }, 1.5)
    local f = Theme.font("caps", 12)
    Theme.setColor(Theme.colors.ink)
    local label = holding and "HOLD TO SELL" or ("SELL · " .. value)
    Theme.printTracked(label, sb.x + sb.width / 2, sb.y + (sb.height - f:getHeight()) / 2, f, 1.2, "center")
    Theme.keycap(Input.hint("sell"), sb.x + sb.width + 2, sb.y - 6, { light = true, align = "right", size = 9, height = 15, minWidth = 15 })
    if Prefs.get("holdToSell") and not holding then
        Theme.setColor(Theme.colors.inkMuted)
        Theme.print("hold", sb.x + 18, sb.y + sb.height / 2 - 8, Theme.font("italic", 13))
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Hero abilities for the plate and key help.
function GameState:heroAbilities()
    local data = self.hero and self.hero.data or self:resolveHeroData(self.selectedHero)
    return data and data.abilities or {}
end

-- Small white glyph for an ability, from its first effect
local function abilityGlyph(ab, cx, cy, a)
    local kind = ab.effects and ab.effects[1] and ab.effects[1].kind or "nova"
    love.graphics.setColor(1, 0.98, 0.92, a or 1)
    love.graphics.setLineWidth(1.8)
    if kind == "nova" or kind == "strike" then
        for k = 0, 7 do
            local ang = k * math.pi / 4
            local r0, r1 = 3, (k % 2 == 0) and 9 or 6
            love.graphics.line(cx + math.cos(ang) * r0, cy + math.sin(ang) * r0, cx + math.cos(ang) * r1, cy + math.sin(ang) * r1)
        end
        love.graphics.circle("fill", cx, cy, 2.4, 12)
    elseif kind == "smite" then
        love.graphics.polygon("fill", cx + 2, cy - 9, cx - 5, cy + 1, cx - 0.5, cy + 1, cx - 2, cy + 9, cx + 5, cy - 1, cx + 0.5, cy - 1)
    elseif kind == "burn" then
        love.graphics.polygon("fill", cx, cy - 9, cx + 6, cy + 1, cx + 4, cy + 7, cx - 4, cy + 7, cx - 6, cy + 1)
    elseif kind == "slow" then
        for k = 0, 2 do
            local ang = k * math.pi / 3
            love.graphics.line(cx - math.cos(ang) * 8, cy - math.sin(ang) * 8, cx + math.cos(ang) * 8, cy + math.sin(ang) * 8)
        end
    elseif kind == "stun" then
        love.graphics.ellipse("line", cx - 3.5, cy, 4.5, 3, 16)
        love.graphics.ellipse("line", cx + 3.5, cy, 4.5, 3, 16)
    elseif kind == "hex" then
        love.graphics.ellipse("line", cx, cy, 8, 4.5, 20)
        love.graphics.circle("fill", cx, cy, 2.6, 12)
    elseif kind == "rally" then
        love.graphics.line(cx - 7, cy + 1, cx, cy - 6, cx + 7, cy + 1)
        love.graphics.line(cx - 7, cy + 7, cx, cy, cx + 7, cy + 7)
    elseif kind == "empower" then
        love.graphics.polygon("fill", cx, cy - 9, cx + 7, cy - 1, cx + 3, cy - 1, cx + 3, cy + 8, cx - 3, cy + 8, cx - 3, cy - 1, cx - 7, cy - 1)
    elseif kind == "mend" then
        love.graphics.circle("fill", cx - 3.2, cy - 2, 3.6, 12)
        love.graphics.circle("fill", cx + 3.2, cy - 2, 3.6, 12)
        love.graphics.polygon("fill", cx - 6.7, cy - 0.8, cx + 6.7, cy - 0.8, cx, cy + 7)
    elseif kind == "ward" then          -- a shield
        love.graphics.polygon("fill", cx - 7, cy - 7, cx + 7, cy - 7, cx + 7, cy + 1, cx, cy + 9, cx - 7, cy + 1)
    elseif kind == "thralls" then       -- two raised figures
        for _, d in ipairs({ -4, 4 }) do
            love.graphics.circle("fill", cx + d, cy - 5, 2.8, 12)
            love.graphics.polygon("fill", cx + d - 3.4, cy + 7, cx + d, cy - 2, cx + d + 3.4, cy + 7)
        end
    elseif kind == "snare" then         -- a ring of teeth
        love.graphics.circle("line", cx, cy, 8, 20)
        for k = 0, 5 do
            local ang = k * math.pi / 3
            love.graphics.line(cx + math.cos(ang) * 8, cy + math.sin(ang) * 8, cx + math.cos(ang) * 3.5, cy + math.sin(ang) * 3.5)
        end
    elseif kind == "mark" then          -- crosshairs
        love.graphics.circle("line", cx, cy, 6, 20)
        love.graphics.line(cx - 9, cy, cx - 3, cy)
        love.graphics.line(cx + 3, cy, cx + 9, cy)
        love.graphics.line(cx, cy - 9, cx, cy - 3)
        love.graphics.line(cx, cy + 3, cx, cy + 9)
    elseif kind == "reveal" then        -- a beacon: light rising over a line
        love.graphics.arc("fill", cx, cy + 5, 4.2, -math.pi, 0, 16)
        love.graphics.line(cx - 9, cy + 6.5, cx + 9, cy + 6.5)
        for k = 0, 4 do
            local ang = -math.pi + k * math.pi / 4
            love.graphics.line(cx + math.cos(ang) * 6.5, cy + 4 + math.sin(ang) * 6.5, cx + math.cos(ang) * 11, cy + 4 + math.sin(ang) * 11)
        end
    end
    love.graphics.setLineWidth(1)
end
GameState.abilityGlyph = abilityGlyph   -- the tests check that no kind is blank

function GameState:drawHeroPlate()
    local plate = self.ui.hero
    if plate.width < 160 then return end
    self:hudGlass(plate, 16)
    local hero = self.hero
    local data = hero and hero.data or self:resolveHeroData(self.selectedHero)

    local px, py, pw, ph = plate.x + 10, plate.y + 10, 64, plate.height - 20
    self.ui.heroPortrait = { x = px, y = py, width = pw, height = ph }
    local path = FactionArt.portrait(data)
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
    if hero then
        -- Fallen: dim the portrait and show the time left
        if hero:isDown() then
            Theme.solid(px, py, pw, ph, 12, { 0.06, 0.04, 0.03, 0.72 })
            Fx.outlined(tostring(math.ceil(hero.down)) .. "s", px + pw / 2, py + ph / 2 - 16,
                Theme.font("medium", 20), Theme.colors.textBright, 1, "center")
        end
        -- Health and experience along the bottom of the portrait
        local bx, bw, by = px + 5, pw - 10, py + ph - 16
        Theme.solid(px + 3, by - 4, pw - 6, 18, 7, { 0.06, 0.04, 0.03, 0.82 })
        local frac = math.max(0, math.min(1, hero.health / hero.maxHealth))
        love.graphics.setColor(0.2, 0.15, 0.1, 1)
        love.graphics.rectangle("fill", bx, by, bw, 6, 2, 2)
        Theme.setColor(Theme.cv(frac > 0.6 and "healthy" or frac > 0.3 and "hurt" or "critical"))
        love.graphics.rectangle("fill", bx, by, bw * frac, 6, 2, 2)
        local into, need = hero:xpProgress()
        love.graphics.setColor(0.2, 0.15, 0.1, 1)
        love.graphics.rectangle("fill", bx, by + 8, bw, 3, 1, 1)
        Theme.setColor(Theme.colors.goldLight)
        love.graphics.rectangle("fill", bx, by + 8, need > 0 and bw * into / need or bw, 3, 1, 1)
    end
    if self.heroSelected then
        Theme.outline(px - 2, py - 2, pw + 4, ph + 4, 14, Theme.colors.goldLight, 2)
    else
        Theme.outline(px, py, pw, ph, 12, { 0.94, 0.82, 0.48, 0.7 }, 1)
    end
    Theme.keycap(Input.hint("hero"), px + pw - 2, py + 3, { size = 9, height = 15, minWidth = 15, align = "right" })

    local tx = px + pw + 10
    local right = plate.x + plate.width - 10
    local accent = Theme.factionColors[self:factionKey()] or Theme.colors.gold
    local levelW = 0
    if hero then
        Theme.setColor(Theme.colors.goldLight)
        local lf = Theme.font("italic", 13)
        local lt = "Lv " .. hero.level
        levelW = lf:getWidth(lt) + 8
        Theme.print(lt, right, py - 1, lf, "right")
    end
    Theme.setColor(Theme.colors.textBright)
    local nf = Theme.font("caps", 14)
    Theme.print(Theme.ellipsize(data and data.name or heroName(self.selectedHero), nf, right - levelW - tx), tx, py - 2, nf)

    local abilities = data and data.abilities or {}
    local areaW = plate.x + plate.width - 10 - tx
    local step = math.min(64, areaW / 3)
    self.abilityRects = {}
    local mdx, mdy = self:mouseDesign()
    local hovered
    for i = 1, math.min(3, #abilities) do
        local ab = abilities[i]
        local cx = tx + 16 + (i - 1) * step
        local cy = py + 47
        local cd = hero and hero.cooldowns[i] or 0
        local total = (ab.cooldown or 1) * (hero and hero.cdMult or 1)
        local flash = hero and hero.flash[i] or 0
        local rect = { x = cx - 16, y = cy - 16, width = 32, height = 32, index = i }
        self.abilityRects[i] = rect
        local over = self:pointInRect(mdx, mdy, rect)
        if over then hovered = i end

        love.graphics.setColor(0.12, 0.08, 0.04, 0.45)
        love.graphics.circle("fill", cx, cy + 2, 16, 32)
        if cd > 0 then
            love.graphics.setColor(0.22, 0.19, 0.16, 1)
            love.graphics.circle("fill", cx, cy, 15, 32)
            -- recharge sweep
            local frac = 1 - cd / total
            love.graphics.setColor(accent[1], accent[2], accent[3], 0.45)
            love.graphics.arc("fill", cx, cy, 15, -math.pi / 2, -math.pi / 2 + frac * 2 * math.pi, 32)
            love.graphics.setColor(0.54, 0.48, 0.37, 1)
            love.graphics.setLineWidth(2)
            love.graphics.circle("line", cx, cy, 15, 32)
            love.graphics.setLineWidth(1)
            Fx.outlined(tostring(math.ceil(cd)), cx, cy - 8, Theme.font("caps", 13), Theme.colors.textBright, 1, "center")
        else
            love.graphics.setColor(accent[1] * 0.55, accent[2] * 0.55, accent[3] * 0.55, 1)
            love.graphics.circle("fill", cx, cy, 15, 32)
            love.graphics.setColor(accent[1], accent[2], accent[3], over and 1 or 0.85)
            love.graphics.circle("fill", cx, cy - 1.5, 12.5, 32)
            love.graphics.setColor(1, 1, 1, 0.25)
            love.graphics.ellipse("fill", cx, cy - 6, 8, 4, 16)
            Theme.setColor(Theme.colors.goldLight)
            love.graphics.setLineWidth(over and 2.5 or 2)
            love.graphics.circle("line", cx, cy, 15, 32)
            love.graphics.setLineWidth(1)
            love.graphics.setColor(0, 0, 0, 0.35)
            abilityGlyph(ab, cx + 0.8, cy + 0.8, 0.45)
            abilityGlyph(ab, cx, cy, 1)
        end
        if flash > 0 then
            love.graphics.setColor(1, 0.95, 0.75, flash * 0.8)
            love.graphics.setLineWidth(2)
            love.graphics.circle("line", cx, cy, 15 + (1 - flash) * 8, 32)
            love.graphics.setLineWidth(1)
        end
        Theme.keycap(Input.hint("ability" .. i), cx + 18, cy + 2, { size = 9, height = 15, minWidth = 15 })
    end

    -- Fallen: abilities wait for the champion's return
    if hero and hero:isDown() and #abilities > 0 then
        Theme.solid(tx, py + 29, math.min(areaW, step * 3), 36, 10, { 0.06, 0.04, 0.03, 0.6 })
    end

    -- Status line
    local note
    if hero and hero:isDown() then
        note = "Fallen: back at the keep in " .. math.ceil(hero.down) .. "s"
    elseif hero and #hero.held > 0 then
        note = "Holding " .. #hero.held .. (#hero.held == 1 and " foe" or " foes") .. " back"
    elseif hero and hero.empower then
        note = "Empowered for " .. math.ceil(hero.empower.t) .. "s"
    elseif self.heroSelected then
        note = (Input.lastDevice == "gamepad" and "Aim and press A to send " or "Click the field to send ")
            .. (data and data.name or "the champion")
    else
        note = Input.lastDevice == "gamepad" and "LS selects the champion, A sends it"
            or (Input.label("hero") .. " or click the champion to move")
    end
    Theme.setColor(Theme.colors.textMuted)
    local f = Theme.font("italic", 12)
    Theme.print(Theme.ellipsize(note, f, right - tx), tx, py + 14, f)

    if hovered then self:drawAbilityTip(abilities[hovered], hovered, self.abilityRects[hovered]) end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Ability card above the hero plate
function GameState:drawAbilityTip(ab, i, rect)
    local w = 270
    local descFont = Theme.font("italic", 14)
    local lines = Theme.wrap(ab.description or "", descFont, w - 28)
    local h = 62 + #lines * 18
    local x = math.max(8, math.min(rect.x + rect.width / 2 - w / 2, self.ui.hero.x + self.ui.hero.width - w))
    local y = self.ui.hero.y - h - 8
    Theme.solid(x, y, w, h, 12, { 0.12, 0.08, 0.05, 0.95 })
    Theme.outline(x, y, w, h, 12, { 0.94, 0.82, 0.48, 0.6 }, 1)
    Theme.setColor(Theme.colors.textBright)
    Theme.print(ab.name or "", x + 14, y + 10, Theme.font("caps", 14))
    local hero = self.hero
    local cd = hero and hero.cooldowns[i] or 0
    local status
    if cd > 0 then
        status = "ready in " .. math.ceil(cd) .. "s"
    else
        local why = hero and hero:blocked(i)
        status = why and "ready, nothing in reach" or "ready"
    end
    Theme.setColor(cd > 0 and Theme.colors.textMuted or Theme.colors.goldLight)
    local cdText = tostring(math.floor((ab.cooldown or 0) * (hero and hero.cdMult or 1) * 10 + 0.5) / 10):gsub("%.0$", "")
    Theme.print(status:sub(1, 1):upper() .. status:sub(2) .. " · " .. cdText .. "s cooldown", x + 14, y + 30, Theme.font("italic", 13))
    Theme.setColor(Theme.hex("#D6C4A4"))
    for k, line in ipairs(lines) do
        Theme.print(line, x + 14, y + 48 + (k - 1) * Theme.pitch(18, 14), descFont)
    end
end

function GameState:castAbility(i)
    if not self.hero then
        Sfx.play("error")
        return
    end
    local ok, msg = self.hero:cast(i)
    if ok then
        Sfx.play("cast")
        for _, fx in ipairs(self.hero:abilities()[i].effects or {}) do
            if fx.kind == "mend" then Sfx.play("heal") elseif fx.kind == "ward" then Sfx.play("ward_up") end
        end
        if msg then self:showError(msg, "gold") end
        self:noteDeed("cast")
        self:handleHeroEvents()
    else
        Sfx.play("error")
        self:showError(msg or "Not now", "info")
    end
end

function GameState:toggleHeroSelected()
    if not self.hero then return end
    if self.hero:isDown() then
        Sfx.play("error")
        self:showError(self.hero.name .. " has fallen: back in " .. math.ceil(self.hero.down) .. "s", "info")
        self.heroSelected = false
        return
    end
    self.heroSelected = not self.heroSelected
    if self.heroSelected then
        self.allySelected = false
        self.selectedTower = nil
        self.towerPreview = nil
        self.selectedPlaced = nil
        self.hold = nil
    end
    Sfx.play("select")
end

-- The wardkeeper of a bonus objective takes orders between waves
-- (systems/objective.lua)
function GameState:toggleAllySelected()
    if not self.objective:canMove() then
        Sfx.play("error")
        self:showError("The wardkeeper holds their post until the wave is over", "info")
        return
    end
    self.allySelected = not self.allySelected
    if self.allySelected then
        self.heroSelected = false
        self.selectedPlaced = nil
        self.hold = nil
    end
    Sfx.play("select")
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

-- Tower stats with relic bonuses applied (copies; the tower system's
-- tables stay untouched)
function GameState:applyTowerBonuses(t)
    local b = self.bonuses or {}
    if t.damage then t.damage = t.damage * (1 + (b.towerDamage or 0)) end
    if t.range then t.range = t.range * (1 + (b.towerRange or 0)) end
    if t.attackSpeed then t.attackSpeed = t.attackSpeed / (1 + (b.towerRate or 0)) end
    return t
end

function GameState:loadTowerData()
    self.towerData = {}
    local discount = self.prestigeBonuses and self.prestigeBonuses.towerCost or 0
    for id, data in pairs(GameState.towersFor(self.selectedFaction)) do
        local copy = {}
        for k, v in pairs(data) do copy[k] = v end
        -- Prestige II: cheaper towers, rounded to 5 gold
        if discount > 0 then copy.cost = math.floor(copy.cost * (1 - discount) / 5 + 0.5) * 5 end
        self.towerData[id] = self:applyTowerBonuses(copy)
    end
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
    local n, pad, gap = #ids, 6, 6
    local w = (panel.width - 2 * pad - gap * (n - 1)) / math.max(1, n)
    for i, id in ipairs(ids) do
        table.insert(buttons, {
            id = id,
            tower = self.towerData[id],
            x = panel.x + pad + (i - 1) * (w + gap),
            y = panel.y + pad,
            width = w,
            height = panel.height - 2 * pad
        })
    end
    return buttons
end

function GameState:pointInRect(px, py, r)
    return px >= r.x and px <= r.x + r.width and
           py >= r.y and py <= r.y + r.height
end

-- Armory pick. Unaffordable towers can still be picked so the map shows
-- how much is missing ("Need N more").
function GameState:selectTowerType(id)
    local tower = self.towerData[id]
    if not tower then return end
    self.heroSelected = false
    self.allySelected = false
    self.touchAim = nil

    self.selectedPlaced = nil
    self.hold = nil
    if self.selectedTower == id then
        self.selectedTower = nil
        self.towerPreview = nil
    else
        Sfx.play("select")
        self.selectedTower = id
        self.towerPreview = {
            type = id,
            x = 0,
            y = 0,
            range = tower.range,
            canPlace = false
        }
    end
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function GameState:mousepressed(x, y, button)
    self:refreshLayout()
    if self:gesturing() then return end
    local dx, dy = self:toHud(x, y)

    if self.isGameOver then
        if button == 1 then
            -- the results scroll is laid out in the 1280 x 720 design frame
            local rx, ry = Theme.toDesign(x, y)
            for _, b in ipairs(self:getResultButtons()) do
                if self:pointInRect(rx, ry, b) then
                    b.action()
                    return
                end
            end
        end
        return
    end

    if self.showKeys then
        self.showKeys = false
        return
    end

    if button == 1 and self.guide and self.guide:mousepressed(dx, dy) then return end

    -- Right click cancels placement / selection
    if button == 2 then
        self.heroSelected = false
        self.allySelected = false
        self.selectedTower = nil
        self.towerPreview = nil
        self.selectedPlaced = nil
        self.hold = nil
        return
    end

    if button ~= 1 then return end

    if self:pointInRect(dx, dy, self.ui.pause) then
        Sfx.play("click")
        self:pauseGame()
        return
    end

    if self:pointInRect(dx, dy, self.ui.help) then
        self.showKeys = true
        Sfx.play("select")
        return
    end

    if self:zoomed() and self:pointInRect(dx, dy, self.ui.zoomFit) then
        Sfx.play("click")
        self:resetZoom()
        return
    end

    if self:pointInRect(dx, dy, self.ui.speed) then
        self:cycleSpeed()
        return
    end

    -- Start wave button
    if self:pointInRect(dx, dy, self.ui.startWave) then
        if self:canCallWave() then self:callWave() end
        return
    end


    -- Satchel
    for _, b in ipairs(self:satchelButtons()) do
        if self:pointInRect(dx, dy, b) then
            self:useSupply(b.ware)
            return
        end
    end

    -- Tower panel buttons
    for _, b in ipairs(self:getTowerButtons()) do
        if self:pointInRect(dx, dy, b) then
            self:selectTowerType(b.id)
            return
        end
    end

    -- Selected tower card buttons
    if self:selectedCard() then
        if self:pointInRect(dx, dy, self.ui.sellBtn) then
            self:beginSell("mouse")
            return
        end
        if self:pointInRect(dx, dy, self.ui.upgradeBtn) then
            if self:openPaths() then self:closePaths(); Sfx.play("click") else self:tryUpgrade() end
            return
        end
        for _, b in ipairs(self.ui.pathBtns or {}) do
            if self:pointInRect(dx, dy, b) then
                self:tryUpgrade(b.path.id)
                return
            end
        end
        if self:pointInRect(dx, dy, self.ui.aimBtn) then
            self:cycleAim(1)
            return
        end
    end

    -- Hero plate: ability orbs cast, the portrait selects the champion
    for _, r in ipairs(self.abilityRects or {}) do
        if self:pointInRect(dx, dy, r) then
            self:castAbility(r.index)
            return
        end
    end
    if self.ui.heroPortrait and self:pointInRect(dx, dy, self.ui.heroPortrait) then
        self:toggleHeroSelected()
        return
    end

    if self:overHud(dx, dy) then return end

    -- Only clicks in the field reach the map
    if not self:pointInRect(dx, dy, self.ui.field) then return end
    self:refreshLayout()
    local wx, wy = self:screenToWorld(x, y)

    -- The champion: click selects it; with it selected, a click on open
    -- ground sends it there (a click on a tower selects the tower instead)
    if self.hero and not self.selectedTower then
        if self.hero:contains(wx, wy) then
            self:toggleHeroSelected()
            return
        end
        -- The wardkeeper, the same way: click them, then the road's edge
        if self.objective and self.objective:contains(wx, wy) and not self.heroSelected then
            self:toggleAllySelected()
            return
        end
        if self.allySelected and not self:towerAt(wx, wy) and self.objective:sendTo(wx, wy) then
            self.allySelected = false
            Sfx.play("click")
            return
        end
        self.allySelected = false
        if self.heroSelected and not self:towerAt(wx, wy) then
            self.hero:moveTo(wx, wy)
            Sfx.play("click")
            return
        end
        self.heroSelected = false
    end

    if self.selectedTower then
        local kind, reason = self:placementState(wx, wy, self.selectedTower)
        -- Touch has no hover: the first tap aims (ghost, range, cost and
        -- whether it can be built show there), a second tap on that spot builds
        if Input.touch then
            local aim = self.touchAim
            if not (aim and (aim.x - wx) ^ 2 + (aim.y - wy) ^ 2 <= GameState.TAP_AGAIN ^ 2) then
                self.touchAim = { x = wx, y = wy }
                Sfx.play(kind == "valid" and "select" or "error")
                return
            end
        end
        if kind == "valid" then
            local aim = self.touchAim
            if Input.touch and aim then wx, wy = aim.x, aim.y end
            self.touchAim = nil
            self:placeTower(wx, wy, self.selectedTower)
        else
            Sfx.play("error")
            self:showError(reason)
        end
        return
    end

    -- Select a built tower
    local hit = self:towerAt(wx, wy)
    if hit then
        Sfx.play("select")
        self.selectedPlaced = (self.selectedPlaced ~= hit) and hit or nil
        self.hold = nil
    else
        self.selectedPlaced = nil
        self.hold = nil
    end
end

function GameState:mousereleased(x, y, button)
    if self:gesturing() then return end
    if button == 1 and self.hold and self.hold.source == "mouse" then
        self.hold = nil
    end
end

function GameState:keyreleased(key)
    if self.hold and self.hold.source == "key" and Input.is(key, "sell") then
        self.hold = nil
    end
end

function GameState:resultsKeypressed(key)
    if not self.resultFocus then return end
    if self.resultFocus:keypressed(key) then return end
    if key == "escape" or Input.is(key, "pause") then
        local buttons = self:getResultButtons()
        for _, b in ipairs(buttons) do
            if b.id == "hub" then b.action(); return end
        end
    elseif key == "space" then
        self:getResultButtons()[1].action()
    end
end

function GameState:keypressed(key)
    self:refreshLayout()
    if self.isGameOver then
        self:resultsKeypressed(key)
        return
    end

    if self.showKeys then
        if Input.is(key, "keyHelp") or Input.is(key, "pause") or key == "escape" or key == "return" then
            self.showKeys = false
        end
        return
    end

    if Input.is(key, "keyHelp") then
        self.showKeys = true
        Sfx.play("select")
        return
    end

    if self.guide and self.guide:keypressed(key) then return end

    local pauseKey = Input.is(key, "pause") or (key == "p" and not Input.actionFor("p"))
    if pauseKey then
        -- Esc cancels first (hold, selection, placement), then pauses
        if self.hold then
            self.hold = nil
        elseif self.heroSelected or self.allySelected then
            self.heroSelected, self.allySelected = false, false
        elseif self:openPaths() then
            self:closePaths()
        elseif self.selectedPlaced then
            self.selectedPlaced = nil
        elseif self.selectedTower then
            self.selectedTower = nil
            self.towerPreview = nil
        else
            self:pauseGame()
        end
        return
    end

    if Input.is(key, "callWave") then
        if self:canCallWave() then self:callWave() else Sfx.play("error") end
    elseif Input.is(key, "speed") then
        self:cycleSpeed()
    elseif Input.is(key, "sell") then
        if self.selectedPlaced then
            self:beginSell("key")
        else
            Sfx.play("error")
            self:showError("Select a tower to sell first", "info")
        end
    elseif Input.is(key, "upgrade") then
        self:tryUpgrade()
    elseif Input.is(key, "aim") then
        self:cycleAim(1)
    elseif Input.is(key, "nextTower") then
        self:cycleTowers()
    elseif Input.is(key, "ability1") then
        self:castAbility(1)
    elseif Input.is(key, "ability2") then
        self:castAbility(2)
    elseif Input.is(key, "ability3") then
        self:castAbility(3)
    elseif Input.is(key, "hero") then
        self:toggleHeroSelected()
    elseif Input.is(key, "supply1") or Input.is(key, "supply2") then
        for _, ware in ipairs(Wares.satchel()) do
            if Input.is(key, ware.action) then self:useSupply(ware) end
        end
    else
        for i = 1, 6 do
            if Input.is(key, "tower" .. i) then
                -- while a rank III choice is open, 1 and 2 pick its paths
                local paths = self:openPaths()
                local buttons = self:getTowerButtons()
                if paths and paths[i] then
                    self:tryUpgrade(paths[i].id)
                elseif buttons[i] then
                    self:selectTowerType(buttons[i].id)
                else
                    Sfx.play("error")
                end
                return
            end
        end
    end
end

function GameState:setSpeed(sp)
    if self.speed ~= sp then Sfx.play("click") end
    self.speed = sp
end

function GameState:cycleSpeed()
    local idx = 1
    for i, sp in ipairs(GameState.SPEEDS) do if sp == self.speed then idx = i end end
    self:setSpeed(GameState.SPEEDS[idx % #GameState.SPEEDS + 1])
end

function GameState:toggleAutoCall()
    local on = not Prefs.get("autoCallWaves")
    Prefs.set("autoCallWaves", on)
    Prefs.save()
    Sfx.play("click")
    if not on then
        self.autoCallTimer = nil
    elseif self:canCallWave() and self.wave > 0 then
        self.autoCallTimer = GameState.AUTO_CALL_DELAY
    end
end

function GameState:cycleTowers()
    if #self.towers == 0 then
        Sfx.play("error")
        self:showError("No towers on the map yet", "info")
        return
    end
    local idx = 0
    for i, t in ipairs(self.towers) do if t == self.selectedPlaced then idx = i end end
    self.selectedTower = nil
    self.towerPreview = nil
    self.hold = nil
    self.selectedPlaced = self.towers[idx % #self.towers + 1]
    Sfx.play("select")
end

-- Step the selected tower's target: First, Last, Strongest, Closest
function GameState:cycleAim(dir)
    local t = self.selectedPlaced
    if not t then
        Sfx.play("error")
        self:showError("Select a tower to change its target", "info")
        return
    end
    local Tower = require("systems.tower")
    local aims = Tower.AIMS
    local i = 1
    for k, a in ipairs(aims) do if a == (t.aim or "first") then i = k end end
    t.aim = aims[(i - 1 + (dir or 1)) % #aims + 1]
    self.stats.aimChanged = (self.stats.aimChanged or 0) + 1
    Sfx.play("click")
end

function GameState:closePaths()
    self.choosing, self.pathPick = nil, nil
end

-- Raise the selected tower a rank. Rank III is one of two paths: `path`
-- ("a" or "b") picks it; without one this opens the choice, or takes the
-- path a gamepad has highlighted in it.
function GameState:tryUpgrade(path)
    if not self.selectedPlaced then
        Sfx.play("error")
        self:showError("Select a tower to upgrade first", "info")
        return
    end
    local t = self.selectedPlaced
    local tier, state = self:nextRank(t)
    if state == "max" then
        Sfx.play("error")
        self:showError((t.name or "Tower") .. " is at its highest rank", "info")
        return false
    elseif state == "locked" then
        Sfx.play("error")
        self:showError("Unlock rank " .. Theme.roman(tier.rank) .. " (" .. Tiers.title(t.id, tier) .. ") in the Workshop first", "info")
        return false
    end
    local paths = tier.rank == 3 and Tiers.paths(t.id)
    if paths and not path then
        if self.choosing ~= t then
            self.choosing, self.pathPick = t, nil
            Sfx.play("select")
            return false
        end
        path = paths[self.pathPick or 0] and paths[self.pathPick].id
        if not path then
            Sfx.play("error")
            self:showError(Input.lastDevice == "gamepad" and "Choose a path with LB or RB"
                or ("Choose a path: " .. Input.label("tower1") .. " or " .. Input.label("tower2")), "info")
            return false
        end
    end
    if state == "gold" then
        Sfx.play("error")
        self:showError("Need " .. (tier.gold - self.resources) .. " more gold")
        return false
    end
    self.resources = self.resources - tier.gold
    t.invested = (t.invested or t.cost or 0) + tier.gold
    t.level = tier.rank
    Tiers.apply(t, t.id, tier.rank - 1, tier.rank)
    if paths then Tiers.applyPath(t, t.id, path) end
    self:closePaths()
    self:applyTowerBonuses(t)
    self.stats.upgrades = (self.stats.upgrades or 0) + 1
    local cx, cy = t:getCenter()
    self.fx:spark(cx, cy - 12)
    Sfx.play("upgrade")
    self:showError((t.name or "Tower") .. " raised to rank " .. Theme.roman(tier.rank) .. ": " .. (t.pathName or tier.name), "info")
    self:noteDeed("tower_upgraded")
    return true
end

function GameState:beginSell(source)
    if not self.selectedPlaced then return end
    if Prefs.get("holdToSell") then
        self.hold = { t = 0, source = source }
    else
        self:sellSelected()
    end
end

function GameState:sellSelected()
    local t = self.selectedPlaced
    if not t then return false end
    local value = self:sellValue(t)
    for i, other in ipairs(self.towers) do
        if other == t then table.remove(self.towers, i); break end
    end
    self.resources = self.resources + value
    self.stats.soldTower = true
    self.selectedPlaced = nil
    self.hold = nil
    local cx, cy = t:getCenter()
    self.fx:bounty(cx, cy, value)
    Sfx.play("sell")
    return true, value
end

function GameState:callWave()
    if not self:canCallWave() then return false end
    local early = self.autoCallTimer ~= nil
    self.autoCallTimer = nil
    if early then
        self.resources = self.resources + GameState.EARLY_CALL_BONUS
        self.stats.earlyBonus = self.stats.earlyBonus + GameState.EARLY_CALL_BONUS
        Sfx.play("coin")
    end
    self:startNextWave()
    if early then
        self:showError("+" .. GameState.EARLY_CALL_BONUS .. " gold for calling the wave early", "gold")
    end
    return true, early
end

function GameState:pauseGame()
    Gamestate.push(require('states.pause').new(self))
end

-- main.lua calls this when the window loses focus (Prefs pauseOnFocusLoss).
function GameState:focusLost()
    if self.isGameOver then return end
    if Gamestate.current() ~= self then return end
    self.hold = nil
    Gamestate.push(require('states.pause').new(self, { reason = "focus" }))
end

-- Buttons on the victory/defeat scroll; [1] is the primary action.
function GameState:getResultButtons()
    return require('systems.battle_results').buttons(self)
end

function GameState:enter(previous, faction, hero)
    if faction and hero then
        self:setup(faction, hero)
    end
    -- the battle saves itself at each wave break (see waveCleared)
end

------------------------------------------------------------------------
-- Update
------------------------------------------------------------------------

function GameState:update(dt)
    self:refreshLayout()
    self.clock = self.clock + dt
    if self.isGameOver then
        self.resultsAge = (self.resultsAge or 0) + dt
        return
    end

    self:updateErrorMessages(dt)
    self:updateDeedToasts(dt)
    self:updateFeedback(dt)
    if self.showKeys then return end

    -- Hold to sell (real time, not game speed)
    if self.hold then
        if self.hold.source == "mouse" and not (self.ui.sellBtn and self:isMouseOver(self.ui.sellBtn)) then
            self.hold = nil
        else
            self.hold.t = self.hold.t + dt
            if self.hold.t >= GameState.HOLD_TO_SELL then
                self:sellSelected()
            end
        end
    end

    self.stats.time = self.stats.time + dt
    self:updatePad(dt)
    if self.guide then self.guide:update(dt) end

    -- Game speed multiplies simulated time, stepped in small slices so fast
    -- projectiles still hit at 3x.
    local simDt = dt * self.speed
    local steps = math.max(1, math.ceil(simDt / SIM_STEP - 1e-6))
    local h = simDt / steps
    for _ = 1, steps do
        self:simulate(h)
        if self.isGameOver then return end
    end
    self.simTime = (self.simTime or 0) + simDt

    -- Update tower preview: under the mouse, or on the tapped cell (touch)
    if not self.towerPreview then self.touchAim = nil end
    if self.towerPreview then
        self:refreshLayout()
        local wx, wy = self:screenToWorld(self:pointer())
        local aim = Input.touch and self.touchAim
        if aim then wx, wy = aim.x, aim.y end
        self.towerPreview.hidden = Input.touch and not aim
        self.towerPreview.x = wx
        self.towerPreview.y = wy
        self.towerPreview.canPlace = self:canPlaceTower(wx, wy)
    end
end

-- Banners, notices, flashes: real time
function GameState:updateFeedback(dt)
    self.fx:update(dt)
    if self.hero then self.hero:updateReal(dt) end
    if self.banner then
        self.banner.age = self.banner.age + dt
        if self.banner.age >= self.banner.life then self.banner = nil end
    end
    self.livesFlash = math.max(0, self.livesFlash - dt)
    self.frost = math.max(0, (self.frost or 0) - dt * 0.8)
    self.vignette = math.max(0, self.vignette - dt)
    for i = #self.livesFloats, 1, -1 do
        local f = self.livesFloats[i]
        f.age = f.age + dt
        if f.age >= f.life then table.remove(self.livesFloats, i) end
    end
    if self.keepBurst then
        self.keepBurst = self.keepBurst + dt
        if self.keepBurst > 0.7 then self.keepBurst = nil end
    end
end

function GameState:simulate(dt)
    -- Who can be seen and who is wrecking a tower, before anyone aims
    self:updateStealth(dt)
    self:updateSappers(dt)

    if self.hero then
        self.hero:update(dt)
        self:handleHeroEvents()
    end

    self:updateFields(dt)

    -- Towers get the whole game state (towers, enemies, projectiles, effects)
    for _, tower in ipairs(self.towers) do
        tower:update(dt, self)
    end

    -- Enemies
    for i = #self.enemies, 1, -1 do
        local enemy = self.enemies[i]
        enemy:update(dt)
        if not enemy.dead then self:handleFoeEvents(enemy) end

        if enemy.state == "attacking" then
            table.remove(self.enemies, i)
            self.fx:keepAssault(enemy)
            self:enemyLeaked(enemy)
            if self.lives <= 0 then
                self:gameOver(false)
                return
            end
        else
            if enemy.dead and not enemy._counted then
                self:enemyKilled(enemy)
            end
            if enemy.removed then
                table.remove(self.enemies, i)
            end
        end
    end

    if self.objective then self.objective:update(dt) end

    -- Short-lived power effects (raise circles, breath beams)
    for _, list in ipairs({ self.raiseFx or {}, self.breathFx or {} }) do
        for i = #list, 1, -1 do
            list[i].age = list[i].age + dt
            if list[i].age > 0.8 then table.remove(list, i) end
        end
    end

    -- Projectiles (wrapped once so kills are credited to towers and hits
    -- make a spark; the tower system owns the projectile logic)
    for i = #self.projectiles, 1, -1 do
        local projectile = self.projectiles[i]
        if not projectile._battle then self:wrapProjectile(projectile) end
        projectile:update(dt, self)
        Fx.trackTrail(projectile)
        if projectile.destroyed then
            table.remove(self.projectiles, i)
        end
    end

    -- Effects
    for i = #self.effects, 1, -1 do
        local effect = self.effects[i]
        Fx.styleSplash(effect)
        local finished = effect:update(dt)
        if finished or effect.done then
            table.remove(self.effects, i)
        end
    end

    -- Waves
    if self.waveInProgress then
        if #self.waveEnemies > 0 then
            self.enemySpawnTimer = self.enemySpawnTimer + dt
            -- each queued foe carries its own delay (data/waves.lua)
            local nextFoe = self.waveEnemies[1]
            local delay = type(nextFoe) == "table" and nextFoe.d or self.enemySpawnDelay
            if self.enemySpawnTimer >= delay then
                self:spawnEnemy()
                self.enemySpawnTimer = 0
            end
        end
        if #self.waveEnemies == 0 and #self.enemies == 0 then
            self:waveCleared()
        end
    elseif self.autoCallTimer then
        if not Prefs.get("autoCallWaves") then
            self.autoCallTimer = nil
        else
            self.autoCallTimer = self.autoCallTimer - dt
            if self.autoCallTimer <= 0 then
                self.autoCallTimer = nil
                self.autoCalled = (self.autoCalled or 0) + 1
                self:startNextWave()
            end
        end
    end
end

function GameState:wrapProjectile(p)
    p._battle = true
    local game = self
    local orig = p.damageEnemy
    if type(orig) ~= "function" then return end
    p.damageEnemy = function(proj, enemy, gs, ...)
        local wasDead = enemy.dead
        orig(proj, enemy, gs, ...)
        if not wasDead then
            -- the foe it struck gets the shot's own burst, splash and leaps a spark
            if proj.landed then game.fx:spark(enemy.x, enemy.y - 6)
            else game.fx:hit(proj.type, enemy.x, enemy.y - 6, proj.angle, proj.smite) end
            proj.landed = true
            if enemy.dead and proj.source then
                proj.source.kills = (proj.source.kills or 0) + 1
            end
        end
    end
end

function GameState:enemyKilled(enemy)
    enemy._counted = true
    if self.objective then self.objective:killed(enemy) end
    -- Stone golems break into shards that walk on
    if enemy.split and not enemy.reachedEnd then
        for k = 1, enemy.split.count do self:spawnBeside(enemy, enemy.split.type, k) end
        self.stats.split = (self.stats.split or 0) + enemy.split.count
        self.raiseFx = self.raiseFx or {}
        table.insert(self.raiseFx, { x = enemy.x, y = enemy.y, age = 0, radius = 40, color = { 0.85, 0.7, 0.45 } })
    end
    local value = enemy.value or 0
    -- Dark Ritual and the like: kills pay more while the hero is empowered
    if self.hero then value = math.floor(value * self.hero:bountyMult() + 0.5) end
    self.resources = self.resources + value
    self.stats.kills = self.stats.kills + 1
    self.stats.bounty = self.stats.bounty + value
    self.stats.waveBounty = self.stats.waveBounty + value
    -- Soul Harvester: the best harvester whose reach covers the foe adds gold
    local soul = 0
    for _, t in ipairs(self.towers or {}) do
        if t.soulBounty and t.soulBounty > soul then
            local tx, ty = t:getCenter()
            local r = t.range or 0
            if (tx - enemy.x)^2 + (ty - enemy.y)^2 <= r * r then soul = t.soulBounty end
        end
    end
    if soul > 0 then
        value = value + soul
        self.resources = self.resources + soul
        self.stats.bounty = self.stats.bounty + soul
        self.stats.waveBounty = self.stats.waveBounty + soul
        self.stats.soulGold = (self.stats.soulGold or 0) + soul
    end
    self.fx:bounty(enemy.x, enemy.y, value)
    if enemy.plague then self:spreadPlague(enemy) end
    -- Champion experience (owner, 2026-12-17): half the foe's worth for the
    -- killing blow, half shared by the damage dealt to it. Tower damage
    -- the champion rallied or set up counts half as its own.
    local hero = self.hero
    if hero then
        local xp = GameState.killXp(enemy)
        if xp > 0 then hero:gainXp(xp) end
    end
    if self.resources >= 1000 and not Achievement.isEarned("resource_king") then self:noteDeed("gold") end
    Sfx.play("kill")
    -- coin chime, throttled so a splash kill does not ring five times
    if self.clock - self.lastCoin > 0.15 then
        self.lastCoin = self.clock
        Sfx.play("coin")
    end
end

-- Plague (Void Walker): the blight of a slain foe takes hold, at full length,
-- of the nearest foes that have none
function GameState:spreadPlague(from)
    local dot = from.plague
    for _ = 1, dot.plague do
        local best, bestD = nil, dot.plagueRange ^ 2
        for _, e in ipairs(self.enemies) do
            if not e.dead and not e.reachedEnd and not e.hidden and not e.dotImmune and not e.effects.dot then
                local d = (e.x - from.x) ^ 2 + (e.y - from.y) ^ 2
                if d <= bestD then best, bestD = e, d end
            end
        end
        if not best then return end
        best:applyDot(dot.damage, dot.duration, dot.interval, dot.credit)
        best.effects.dot.plague, best.effects.dot.plagueRange = dot.plague, dot.plagueRange
        self.stats.plagued = (self.stats.plagued or 0) + 1
        table.insert(self.effects, require("systems.tower").chainEffect({ { from.x, from.y }, { best.x, best.y } }, { 0.6, 0.85, 0.3 }))
    end
end

-- Ground that rank III towers leave on the road: a Blizzard's ice slows who
-- crosses it, a Firestorm's fire burns them twice a second (as burns do: no
-- Armor or Ward). Flyers pass over; overlapping fire of one tower burns once.
GameState.FIELD_TICK = 0.5
function GameState:updateFields(dt)
    for i = #self.fields, 1, -1 do
        local f = self.fields[i]
        f.left = f.left - dt
        if f.left <= 0 then table.remove(self.fields, i) end
    end
    if #self.fields == 0 then self.fieldClock = 0; return end
    self.fieldClock = (self.fieldClock or 0) + dt
    local tick = self.fieldClock >= GameState.FIELD_TICK
    if tick then self.fieldClock = self.fieldClock - GameState.FIELD_TICK end
    for _, e in ipairs(self.enemies) do
        if not e.dead and not e.reachedEnd and not e.flying then
            local burnt = {}
            for _, f in ipairs(self.fields) do
                if (e.x - f.x) ^ 2 + (e.y - f.y) ^ 2 <= f.radius ^ 2 then
                    if f.slow then
                        e:applyDrag("ice", f.slow, 0.2)
                    elseif tick and f.dps and not e.dotImmune and not e.dead and not burnt[f.source] then
                        burnt[f.source] = true
                        e:takeDamage(f.dps * GameState.FIELD_TICK, nil, { credit = 0 })
                        if e.dead then f.source.kills = (f.source.kills or 0) + 1 end
                    end
                end
            end
        end
    end
end

function GameState:enemyLeaked(enemy)
    if self.objective then self.objective:leaked(enemy) end
    local lost = math.min(self.lives, enemy.damage or 1)
    self.lives = math.max(0, self.lives - (enemy.damage or 1))
    local st = self.stats
    st.totalLeaks = st.totalLeaks + 1
    st.leaks[enemy.type] = (st.leaks[enemy.type] or 0) + 1
    st.leakWaves[enemy.type] = st.leakWaves[enemy.type] or {}
    st.leakWaves[enemy.type][self.wave] = (st.leakWaves[enemy.type][self.wave] or 0) + 1
    st.waveLivesLost = st.waveLivesLost + (enemy.damage or 1)

    self.livesFlash = 1.0
    self.vignette = Theme.reduceMotion() and 0.5 or 0.9
    -- The rays wait for the foe's strike (Fx:keepAssault); no wait with reduce motion
    self.keepBurst = Theme.reduceMotion() and 0 or -(Fx.ASSAULT_HIT * Fx.ASSAULT_TIME)
    table.insert(self.livesFloats, { value = lost, age = 0, life = 1.1 })
    Sfx.play("gate_hit")

    -- One notice that counts repeats of the same foe
    local name = enemyName(enemy.type)
    local last = self.leakNotice
    if last and last.type == enemy.type and last.timer > 0 then
        last.count = last.count + 1
        last.message = last.count .. " " .. plural(name, last.count) .. " reached the keep"
        last.timer = 3
    else
        local n = self:showError(article(name) .. " " .. name .. " reached the keep", "leak")
        n.type, n.count = enemy.type, 1
        self.leakNotice = n
    end
end

function GameState:waveReward(wave)
    return GameState.WAVE_REWARD + GameState.WAVE_REWARD_STEP * wave
end

-- Soul Bank: a share of the gold on hand when a wave ends, from the one
-- tower that pays most
function GameState:waveInterest()
    local most = 0
    for _, t in ipairs(self.towers) do
        if t.interest then most = math.max(most, math.min(t.interestMax, math.floor(self.resources * t.interest))) end
    end
    return most
end

function GameState:waveCleared()
    self.waveInProgress = false
    local reward = self:waveReward(self.wave)
    self.resources = self.resources + reward
    local interest = self:waveInterest()
    self.resources = self.resources + interest
    self.stats.interest = (self.stats.interest or 0) + interest
    self.stats.waveRewards = (self.stats.waveRewards or 0) + reward
    self:noteDeed("gold")
    self:noteDeed("wave_cleared")
    if self.hero then
        self.hero:gainXp(HeroLevel.WAVE_XP)
        self:handleHeroEvents()
    end
    if self.wave >= self.maxWaves then
        -- A boss map: the fight comes before the victory (docs/DESIGN.md section 6)
        local boss = require('data.bosses').forLevel(self.levelId)
        if boss then
            self:startBoss(boss)
            return
        end
        self:gameOver(true)
        return
    end
    -- Autosave at every wave break (Continue picks it up)
    if require('systems.battle_save').write(self) then
        self.lastSaved = { wave = self.wave, auto = true, clock = self.clock }
    end
    local lost = self.stats.waveLivesLost
    self.banner = {
        kind = "cleared", wave = self.wave, age = 0, life = Theme.reduceMotion() and 2.2 or 3.0,
        bounty = self.stats.waveBounty,
        line = "+" .. self.stats.waveBounty .. " bounty · +" .. reward .. " wave reward · " ..
            (interest > 0 and "+" .. interest .. " interest · " or "") ..
            (lost == 0 and "no lives lost" or (lost .. (lost == 1 and " life" or " lives") .. " lost")),
    }
    if Prefs.get("autoCallWaves") then
        self.autoCallTimer = GameState.AUTO_CALL_DELAY
    end
end

function GameState:startNextWave()
    if self.waveInProgress then return end

    self.wave = self.wave + 1
    self.waveInProgress = true
    self.autoCallTimer = nil
    self.allySelected = false

    -- The wave's spawn queue (data/waves.lua)
    self.waveEnemies = require('data.waves').queue(self.levelId, self.wave)
    self.waveTotal = #self.waveEnemies
    if self.objective then self.objective:waveStarted() end
    self.enemySpawnTimer = 0
    self.stats.waveBounty = 0
    self.stats.waveLivesLost = 0

    local groups, total = self:waveGroups(self.wave)
    -- the entrances this wave uses: scripted lanes, or all of them in turn
    local used, all = {}, false
    for _, q in ipairs(self.waveEnemies) do
        if type(q) == "table" and q.l then used[q.l] = true else all = true end
    end
    local dirs, seen = {}, {}
    for i in ipairs(self.map.roads) do
        local d = (all or used[i]) and self:spawnDirection(i)
        if d and not seen[d] then seen[d] = true; dirs[#dirs + 1] = d end
    end
    local line = self:compositionText(groups) .. (total == 1 and " marches" or " march")
    line = line .. (#dirs > 0 and (" from the " .. joinList(dirs)) or " on the keep")
    self.banner = { kind = "start", wave = self.wave, age = 0, life = Theme.reduceMotion() and 2.2 or 3.2, line = line }
    Sfx.play("horn")
end

-- Foe types of wave n, in order: the level's script (data/waves.lua), or
-- the old formula for a level without one.
function GameState:generateWaveEnemies(waveNumber)
    return require('data.waves').types(self.levelId, waveNumber)
end

function GameState:spawnEnemy()
    if #self.waveEnemies == 0 then return end

    -- Next in the queue: { t = type, d = delay, l = entrance } (a plain type
    -- string in battles saved before scripted waves)
    local entry = table.remove(self.waveEnemies, 1)
    local enemyType = type(entry) == "table" and entry.t or entry
    local lane = type(entry) == "table" and entry.l or nil

    -- The scripted entrance, else the next entrance in turn
    local roads = self.map.roads
    if not (lane and roads[lane]) then
        lane = 1
        if #roads > 1 then
            self.spawnTurn = (self.spawnTurn or 0) % #roads + 1
            lane = self.spawnTurn
        end
    end

    -- Create enemy: on its road, or (flyers) the straight line to the keep
    local enemy = require("systems.enemy").create(enemyType, self:roadFor(enemyType, lane), { lane = lane })
    if not enemy then return end
    local mark = type(entry) == "table" and entry.mark and self.objective
    enemy.marked = mark and true or nil
    self:addEnemy(enemy, mark and mark.data.health or nil)
end

-- The road a foe of this type takes from entrance `lane`: flyers go
-- straight to the keep (systems/level.lua)
function GameState:roadFor(enemyType, lane)
    local Enemy = require("systems.enemy")
    local t = Enemy.types[enemyType]
    if t and t.flying then return Level.straight(self.map, lane) end
    return self.map.roads[lane] or self.map.roads[1]
end

-- Health scaling, battle hooks and the first-sighting notice for a new foe
-- (wave spawns and raised dead). healthMult scales on top (summons).
function GameState:addEnemy(enemy, healthMult)
    enemy.isBoss = GameState.isBossType(enemy.type)
    -- Level toughness (data/levels.lua hpScale)
    -- and foes grow tougher wave by wave
    local scale = (self.hpScale or 1) * (1 + GameState.WAVE_HP_STEP * math.max(0, self.wave - 1)) * (healthMult or 1)
    if scale ~= 1 then
        enemy.health = math.max(1, math.floor(enemy.health * scale + 0.5))
        enemy.maxHealth = enemy.health
    end
    -- Floating damage numbers: watch the real damage taken
    local game = self
    local takeDamage = enemy.takeDamage
    enemy.takeDamage = function(e, amount, kind, opts)
        local before = e.health
        -- Hexed foes take extra damage from everything
        if game.hero then amount = amount * game.hero:damageMult(e) end
        takeDamage(e, amount, kind, opts)
        if e.health < before then
            game.fx:damage(e, math.min(before, before - e.health))
        end
    end
    table.insert(self.enemies, enemy)
    self:noteFoe(enemy.type)
    return enemy
end

-- The champion's experience for a felled foe
function GameState.killXp(enemy)
    local worth = HeroLevel.killXp(enemy)
    local share = (enemy.dmgTotal or 0) > 0 and math.min(1, (enemy.dmgHero or 0) / enemy.dmgTotal) or 0
    return worth * (HeroLevel.KILL_SHARE * (enemy._heroKill and 1 or 0) + (1 - HeroLevel.KILL_SHARE) * share)
end

-- First time a foe with powers shows up in this battle: say what it does
function GameState:noteFoe(typeId)
    self.foesSeen = self.foesSeen or {}
    if self.foesSeen[typeId] then return end
    self.foesSeen[typeId] = true
    require('systems.bestiary').note(typeId)
    local powers = require("systems.enemy").powers(typeId)
    if #powers == 0 then return end
    local parts = {}
    for _, pw in ipairs(powers) do parts[#parts + 1] = pw.short end
    local n = self:showError(enemyName(typeId) .. ": " .. joinList(parts), "info")
    n.timer = 5
end

-- A foe that joins the field beside another (raised dead, a golem's
-- shards) and walks on along its road. Counts toward the wave.
function GameState:spawnBeside(enemy, typeId, k, healthMult, value)
    local Enemy = require("systems.enemy")
    -- a little behind it, on its own side of the road; it starts where the
    -- parent stands and steps back onto its line
    local flies = Enemy.types[typeId] and Enemy.types[typeId].flying and true or false
    local road, at = enemy.road, enemy.distance
    if flies ~= (enemy.flying and true or false) then
        road = self:roadFor(typeId, enemy.lane or 1)
        at = road:nearest(enemy.x, enemy.y)
    end
    local back = math.max(0, math.min(road:length(), at - 4 * k))
    local minion = Enemy.create(typeId, road, { distance = back, lane = enemy.lane,
        offset = enemy.offset + (k % 2 == 0 and 1 or -1) * (6 + 4 * k) })
    if not minion then return nil end
    minion.x, minion.y = enemy.x, enemy.y
    minion.direction = enemy.direction
    minion.value = value or minion.value
    self:addEnemy(minion, healthMult)
    self.waveTotal = self.waveTotal + 1
    return minion
end

-- Raised dead, fire breath and rage, queued by the foes themselves
-- Stealth: a hidden foe is seen while within reach of a detecting tower
-- (Light Bringer, Soul Harvester, Balance Keeper; scorched or sapped ones
-- still see) or of a champion's sense (Ossian), and for its `linger`
-- seconds after; then it hides again. Sunfall reveals for a time.
-- Hidden foes cannot be targeted, struck or held (tower.lua, hero.lua).
function GameState:updateStealth(dt)
    for _, e in ipairs(self.enemies) do
        if e.stealth and not e.dead and not e.reachedEnd then
            local seen = false
            -- Grave Sense: a champion with `sense` sees foes that close
            local h = self.hero
            if h and h.data and h.data.sense and not h:isDown()
                and (h.x - e.x) ^ 2 + (h.y - e.y) ^ 2 <= h.data.sense ^ 2 then
                seen = true
            end
            for _, t in ipairs(self.towers) do
                if t.detects then
                    local cx, cy = t:getCenter()
                    local r = math.max(t.currentRange or t.range or 0, t.detectRange or 0)
                    if (cx - e.x) ^ 2 + (cy - e.y) ^ 2 <= r * r then seen = true; break end
                end
            end
            if seen then
                if e.hidden then
                    e.hidden = nil
                    self.stats.revealed = (self.stats.revealed or 0) + 1
                    if self.clock - (self.lastRevealLabel or -10) > 0.6 then
                        self.lastRevealLabel = self.clock
                        self.fx:label(e.x, e.y - 34, "REVEALED", Theme.hex("#F2A6E8"))
                    end
                end
                e.revealed = e.stealth.linger
            elseif not e.hidden then
                e.revealed = math.max(0, (e.revealed or 0) - dt)
                if e.revealed <= 0 then e.hidden = true end
            end
        end
    end
end

-- Sappers: walking past a tower within `reach` cells, a sapper stops and
-- works on it; when the work is done the tower cannot fire for `disable`
-- seconds (half in a Holy Guardian's blessing). A champion holding the
-- sapper, or the tower being sold, ends the work; a stun pauses it.
function GameState:updateSappers(dt)
    local ts = Levels.UNIT
    -- work under way, drawn on each tower (rebuilt every frame, so a sapper
    -- that dies at work leaves nothing behind)
    for _, t in ipairs(self.towers) do t.sapWork = nil end
    for _, e in ipairs(self.enemies) do
        local sp = e.sap
        if sp and not e.dead and not e.reachedEnd and e.state == "walking" then
            local job = e.sapping
            if job then
                local standing = false
                for _, t in ipairs(self.towers) do if t == job.tower then standing = not t:isWarded(); break end end
                if not standing or e.engagedBy then
                    e.sapping = nil
                else
                    if not e:isHeld() then job.left = job.left - dt end
                    job.tower.sapWork = math.max(job.tower.sapWork or 0, 1 - job.left / sp.work)
                    if job.left <= 0 then
                        local t = job.tower
                        local d = sp.disable * ((t.isBlessed and t:isBlessed()) and 0.5 or 1)
                        t.sapped = math.max(t.sapped or 0, d)
                        t.sappedFor = t.sapped
                        t.sapWork = nil
                        e.sapping = nil
                        e.sapCooldown = sp.cooldown
                        self.stats.sapped = (self.stats.sapped or 0) + 1
                        local cx, cy = t:getCenter()
                        self.fx:label(cx, cy - 46, "SAPPED", Theme.hex("#F2A6E8"))
                        Sfx.play("tower_jam")
                    end
                end
            elseif (e.sapCooldown or 0) > 0 then
                e.sapCooldown = math.max(0, e.sapCooldown - dt)
            elseif not e.engagedBy and not e:isHeld() then
                -- the nearest tower in reach that is not already out of action
                local reach = sp.reach * ts
                local best, bestD = nil, reach * reach
                for _, t in ipairs(self.towers) do
                    if (t.sapped or 0) <= 0 and not t:isWarded() then
                        local cx, cy = t:getCenter()
                        local d = (cx - e.x) ^ 2 + (cy - e.y) ^ 2
                        if d <= bestD then best, bestD = t, d end
                    end
                end
                if best then
                    e.sapping = { tower = best, left = sp.work }
                    best.sapWork = math.max(best.sapWork or 0, 0)
                    local cx, cy = best:getCenter()
                    local dx, dy = cx - e.x, cy - e.y
                    if math.abs(dx) > math.abs(dy) then e.direction = dx > 0 and "right" or "left"
                    else e.direction = dy > 0 and "down" or "up" end
                end
            end
        end
    end
end

function GameState:handleFoeEvents(enemy)
    local Enemy = require("systems.enemy")
    while #enemy.events > 0 do
        local ev = table.remove(enemy.events, 1)
        if ev.kind == "summon" then
            for k = 1, ev.count do
                local minion = self:spawnBeside(enemy, ev.type, k, ev.health, ev.value)
                if minion then minion.raised = true end
            end
            self.stats.raised = (self.stats.raised or 0) + ev.count
            self.raiseFx = self.raiseFx or {}
            table.insert(self.raiseFx, { x = enemy.x, y = enemy.y, age = 0 })
            Sfx.play("cast")
        elseif ev.kind == "breath" then
            local gx, gy = enemy.x, enemy.y + 10
            local best, bestD = nil, ev.range * ev.range
            for _, t in ipairs(self.towers) do
                local cx, cy = t:getCenter()
                local d = (cx - gx) ^ 2 + (cy - gy) ^ 2
                if d <= bestD then best, bestD = t, d end
            end
            if best then
                local cx, cy = best:getCenter()
                if best:isWarded() then
                    -- a Bastion's aura: the fire comes, the tower fires on
                    self.fx:label(cx, cy - 46, "WARDED", Theme.colors.goldPale)
                else
                    best.scorched = math.max(best.scorched or 0, ev.silence)
                    best.scorchedFor = ev.silence
                    self.stats.scorched = (self.stats.scorched or 0) + 1
                    Sfx.play("tower_jam")
                end
                self.breathFx = self.breathFx or {}
                table.insert(self.breathFx, { x1 = enemy.x, y1 = enemy.y - 12, x2 = cx, y2 = cy - 10, age = 0 })
                Sfx.play("shot_heavy")
            else
                enemy.breathTimer = 1 -- nothing in reach: look again in a second
            end
        elseif ev.kind == "heal" then
            -- mend every other living foe in reach, a share of its full health
            local healed = 0
            local r2 = ev.radius * ev.radius
            for _, f in ipairs(self.enemies) do
                if f ~= enemy and not f.dead and not f.reachedEnd and f.health < f.maxHealth
                    and (f.x - enemy.x) ^ 2 + (f.y - enemy.y) ^ 2 <= r2 then
                    local add = math.min(f.maxHealth - f.health, f.maxHealth * ev.amount)
                    f.health = f.health + add
                    healed = healed + add
                end
            end
            self.raiseFx = self.raiseFx or {}
            table.insert(self.raiseFx, { x = enemy.x, y = enemy.y, age = 0, radius = ev.radius,
                color = { 0.45, 0.92, 0.85 } })
            if healed > 0 then
                self.stats.healed = (self.stats.healed or 0) + healed
                if self.clock - (self.lastHealLabel or -10) > 0.8 then
                    self.lastHealLabel = self.clock
                    self.fx:label(enemy.x, enemy.y - 34, "MEND +" .. math.floor(healed + 0.5), Theme.hex("#7FE8D6"))
                end
            end
        elseif ev.kind == "shieldBroken" then
            self.fx:label(enemy.x, enemy.y - 34, "SHIELD BROKEN", Theme.hex("#FFD27A"))
            Sfx.play("shot_heavy")
        elseif ev.kind == "enrage" then
            -- one label at a time when a pack of orcs rages together
            if self.clock - (self.lastRageLabel or -10) > 0.6 then
                self.lastRageLabel = self.clock
                self.fx:label(enemy.x, enemy.y - 34, "ENRAGED", Theme.hex("#FF8A6A"))
            end
        end
    end
    -- Shield wall soaked a hit: say so, at most once a second
    if (enemy.blocked or 0) > 0 then
        enemy.blocked = 0
        if self.clock - (enemy.blockShown or -10) > 1.0 then
            enemy.blockShown = self.clock
            self.fx:label(enemy.x, enemy.y - 34, "BLOCKED", Theme.hex("#D8DEE8"))
        end
    end
    -- Skeletons shrug off burns: say so, at most once a second and a half
    if (enemy.resisted or 0) > 0 then
        enemy.resisted = 0
        if self.clock - (enemy.resistShown or -10) > 1.5 then
            enemy.resistShown = self.clock
            self.fx:label(enemy.x, enemy.y - 34, "IMMUNE", Theme.hex("#CFE6FF"))
        end
    end
end

------------------------------------------------------------------------
-- Draw
------------------------------------------------------------------------

function GameState:draw()
    self:refreshLayout()
    local W, H = love.graphics.getDimensions()
    local v = self.view

    -- Warm dark frame behind everything
    Theme.fill(0, 0, W, H, 0, { Theme.hex("#3A2B1E"), Theme.hex("#251A12"), Theme.hex("#140D08") },
        { mode = "radial", center = { 0.4, 0.45 } })

    self:drawField()

    -- Map (world) layer. Figures are not clipped, so flyers on the top row
    -- can rise over the frame.
    local function world()
        love.graphics.push()
        love.graphics.translate(v.mapX, v.mapY)
        love.graphics.scale(v.mapScale, v.mapScale)
        Theme.setFontScale(v.mapScale)
        self:drawWorld()
        love.graphics.pop()
    end
    world()

    -- Bounty coins fly to the purse (screen space)
    local s = v.s
    local purseX, purseY = v.ox + (self.ui.status.x + 26) * s, v.oy + (self.ui.status.y + self.ui.status.height / 2) * s
    self.fx:drawBounties(function(x, y) return self:worldToScreen(x, y) end, purseX, purseY, math.max(0.75, s))

    -- Life lost: red edge vignette
    if self.vignette > 0 then
        local a = math.min(1, self.vignette / 0.5)
        Theme.fill(0, 0, W, H, 0, { { 0.75, 0.12, 0.08, 0 }, { 0.75, 0.12, 0.08, 0 }, { 0.75, 0.12, 0.08, 0.6 * a } },
            { mode = "radial", center = { 0.5, 0.5 } })
    end

    -- HUD
    Theme.pushDesign(FRAME)
    self.ui.draw()
    if self.guide then self.guide:draw() end
    if self.showKeys then self:drawKeyHelp() end
    love.graphics.pop()
    -- The results scroll is laid out in the 1280 x 720 design frame (systems/battle_results.lua)
    if self.isGameOver then
        Theme.pushDesign()
        self:drawResults()
        love.graphics.pop()
    end
end

-- Field plate: painted ground, mirrored out past its edges on windows
-- that are not 16:9. Screen space; the field is the whole window.
function GameState:drawField()
    local v = self.view
    local s = v.s
    local fx, fy, fw, fh = v.fieldX, v.fieldY, v.fieldW, v.fieldH
    local mw, mh = v.mapW * v.mapScale, v.mapH * v.mapScale

    Theme.withMask(function()
        love.graphics.rectangle("fill", fx, fy, fw, fh)
    end, function()
        if self.mapImage then
            local img = self.mapImage
            local kx, ky = mw / img:getWidth(), mh / img:getHeight()
            local wide = mw < fw - 1 or mh < fh - 1
            if wide then
                -- Grass color past the map edges. A mirrored copy feathers
                -- the seam over a short band, then it is plain grass (no
                -- mirrored roads that could read as real paths).
                local g0 = self:grassColor()
                local gc = { g0[1] * 0.86, g0[2] * 0.86, g0[3] * 0.86 }
                love.graphics.setColor(gc[1], gc[2], gc[3], 1)
                love.graphics.rectangle("fill", fx, fy, fw, fh)
                for iy = -1, 1 do
                    for ix = -1, 1 do
                        local x0 = v.mapX + ix * mw
                        local y0 = v.mapY + iy * mh
                        if (ix ~= 0 or iy ~= 0) and x0 < fx + fw and x0 + mw > fx and y0 < fy + fh and y0 + mh > fy then
                            local sx = (ix == 0) and kx or -kx
                            local sy = (iy == 0) and ky or -ky
                            local dx = (ix == 0) and x0 or (ix < 0 and v.mapX or v.mapX + 2 * mw)
                            local dy = (iy == 0) and y0 or (iy < 0 and v.mapY or v.mapY + 2 * mh)
                            love.graphics.setColor(1, 1, 1, 1)
                            love.graphics.draw(img, dx, dy, 0, sx, sy)
                        end
                    end
                end
                local steps, band = 14, 64 * s
                love.graphics.setColor(gc[1], gc[2], gc[3], 0.2)
                for i = 0, steps do
                    -- last step is opaque: no mirrored road shows far out
                    love.graphics.setColor(gc[1], gc[2], gc[3], i == steps and 1 or 0.2)
                    local grow = band * i / steps
                    local lx, rx = v.mapX - grow, v.mapX + mw + grow
                    local ty, by = v.mapY - grow, v.mapY + mh + grow
                    love.graphics.rectangle("fill", fx, fy, math.max(0, lx - fx), fh)
                    love.graphics.rectangle("fill", rx, fy, math.max(0, fx + fw - rx), fh)
                    love.graphics.rectangle("fill", math.max(fx, lx), fy, math.min(rx, fx + fw) - math.max(fx, lx), math.max(0, ty - fy))
                    love.graphics.rectangle("fill", math.max(fx, lx), by, math.min(rx, fx + fw) - math.max(fx, lx), math.max(0, fy + fh - by))
                end
                -- The road leaves the map where the enemies come from: stretch
                -- its edge strip out to the field edge (only the real road).
                self:drawRoadExtension(img, kx, ky)
            end
            love.graphics.setColor(1, 1, 1, 1)
            love.graphics.draw(img, v.mapX, v.mapY, 0, kx, ky)
        else
            love.graphics.setColor(0.42, 0.62, 0.32)
            love.graphics.rectangle("fill", fx, fy, fw, fh)
        end

        love.graphics.push()
        love.graphics.translate(v.mapX, v.mapY)
        love.graphics.scale(v.mapScale, v.mapScale)
        self:drawMapPlate(self.mapImage ~= nil)
        love.graphics.pop()
    end)
end

-- Average grass color along the map plate's edges (sampled once).
function GameState:grassColor()
    if self.grassRGB then return self.grassRGB end
    local c = { 0.37, 0.39, 0.13 }
    if self.mapImage and not self.mapPainted then
        self.grassRGB = Plate.grassColor(self.mapImage) or c
        return self.grassRGB
    end
    local ok = pcall(function()
        local file = self.level and Plate.paintedPath(self.level.id) or "sprites/maps/level1.png"
        local data = love.image.newImageData(file)
        local w, h = data:getDimensions()
        local r, g, b, n = 0, 0, 0, 0
        for y = 0, h - 1, 8 do
            for _, x in ipairs({ 1, w - 2 }) do
                local pr, pg, pb = data:getPixel(x, y)
                r, g, b, n = r + pr, g + pg, b + pb, n + 1
            end
        end
        c = { r / n, g / n, b / n }
        data:release()
    end)
    if not ok then print("grassColor: using default") end
    self.grassRGB = c
    return c
end

-- Where roads (and spurs) meet the map edge, cached per map: per side
-- ("west", "east", "north", "south") merged intervals {a0, a1} along that
-- edge, world px. A road counts when its center line comes within one unit
-- of the edge (entrances, exits, painted dead ends).
function GameState:edgeOpenings()
    local map = self.map
    if map.openings then return map.openings end
    local u, half = Levels.UNIT, map.roadWidth / 2 + 6
    local sides = { west = {}, east = {}, north = {}, south = {} }
    local function add(side, c)
        local list = sides[side]
        local a0, a1 = c - half, c + half
        for _, iv in ipairs(list) do
            if a0 <= iv[2] and a1 >= iv[1] then
                iv[1], iv[2] = math.min(iv[1], a0), math.max(iv[2], a1)
                return
            end
        end
        list[#list + 1] = { a0, a1 }
    end
    local paths = {}
    for _, road in ipairs(map.roads) do paths[#paths + 1] = road end
    for _, spur in ipairs(map.spurs) do paths[#paths + 1] = spur end
    for _, path in ipairs(paths) do
        for i = 1, #path.xs do
            local x, y = path.xs[i], path.ys[i]
            if x <= u then add("west", math.max(0, math.min(map.height, y))) end
            if x >= map.width - u then add("east", math.max(0, math.min(map.height, y))) end
            if y <= u then add("north", math.max(0, math.min(map.width, x))) end
            if y >= map.height - u then add("south", math.max(0, math.min(map.width, x))) end
        end
    end
    map.openings = sides
    return sides
end

-- Road continuing past the map edges (screen space): the plate's edge strip
-- at every opening is stretched out to the field edge.
function GameState:drawRoadExtension(img, kx, ky)
    local v = self.view
    local iw, ih = img:getDimensions()
    local mw, mh = v.mapW * v.mapScale, v.mapH * v.mapScale
    local left, right = v.mapX - v.fieldX, (v.fieldX + v.fieldW) - (v.mapX + mw)
    local top, bottom = v.mapY - v.fieldY, (v.fieldY + v.fieldH) - (v.mapY + mh)
    local open = self:edgeOpenings()
    love.graphics.setColor(1, 1, 1, 1)
    for side, list in pairs(open) do
        for _, iv in ipairs(list) do
            if side == "west" or side == "east" then
                local a0, a1 = math.max(0, iv[1]), math.min(v.mapH, iv[2])
                local qy, qh = a0 / v.mapH * ih, (a1 - a0) / v.mapH * ih
                local sy = v.mapY + a0 * v.mapScale
                if side == "west" and left > 0 then
                    love.graphics.draw(img, love.graphics.newQuad(0, qy, 2, qh, iw, ih), v.fieldX, sy, 0, left / 2, ky)
                elseif side == "east" and right > 0 then
                    love.graphics.draw(img, love.graphics.newQuad(iw - 2, qy, 2, qh, iw, ih), v.mapX + mw, sy, 0, right / 2, ky)
                end
            else
                local a0, a1 = math.max(0, iv[1]), math.min(v.mapW, iv[2])
                local qx, qw = a0 / v.mapW * iw, (a1 - a0) / v.mapW * iw
                local sx = v.mapX + a0 * v.mapScale
                if side == "north" and top > 0 then
                    love.graphics.draw(img, love.graphics.newQuad(qx, 0, qw, 2, iw, ih), sx, v.fieldY, 0, kx, top / 2)
                elseif side == "south" and bottom > 0 then
                    love.graphics.draw(img, love.graphics.newQuad(qx, ih - 2, qw, 2, iw, ih), sx, v.mapY + mh, 0, kx, bottom / 2)
                end
            end
        end
    end
end

-- Ground plate (or the flat fallback map), in map coordinates.
function GameState:drawMapPlate(imageDrawn)
    local map = self.map
    if not map then return end

    if not imageDrawn then
        love.graphics.setColor(0.42, 0.62, 0.32)
        love.graphics.rectangle("fill", 0, 0, map.width, map.height)
        Plate.drawRoads(map, { 0.86, 0.75, 0.52 }, { 0.62, 0.5, 0.32 })
    end

    -- Where towers can stand while placing, or always with Settings > Show
    -- build grid: a dot on every open spot of a 16 px lattice
    if self.towerPreview or Prefs.get("showBuildGrid") then
        local spots = self:openSpots()
        love.graphics.setColor(1, 0.95, 0.8, self.towerPreview and 0.3 or 0.18)
        for _, p in ipairs(spots) do
            love.graphics.circle("fill", p[1], p[2], 1.6, 6)
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Open spots with the towers standing now (cached until a tower is built
-- or sold)
function GameState:openSpots()
    local key = #self.towers
    for _, t in ipairs(self.towers) do key = key .. ":" .. t.x .. "," .. t.y end
    if self.spotsKey ~= key then
        self.spotsKey = key
        local list = {}
        for _, p in ipairs(Level.openSpots(self.map, 16)) do
            if Level.canBuild(self.map, p[1], p[2], self.towers) then list[#list + 1] = p end
        end
        self.spots = list
    end
    return self.spots
end

-- The tower standing at (x, y), world px: the nearest within reach
function GameState:towerAt(x, y)
    local best, bestD = nil, GameState.TOWER_PICK ^ 2
    for _, tower in ipairs(self.towers) do
        local d = (tower.x - x) ^ 2 + (tower.y - y) ^ 2
        if d <= bestD then best, bestD = tower, d end
    end
    return best
end

local function drawRangeRing(cx, cy, r, strong)
    love.graphics.setColor(1, 0.925, 0.67, strong and 0.14 or 0.08)
    love.graphics.circle("fill", cx, cy, r, 64)
    love.graphics.setColor(1, 0.94, 0.76, strong and 0.95 or 0.7)
    Theme.dashedCircle(cx, cy, r, 1.5, 6, 2)
end

-- Flyers (dragons, banshees) go straight from an entrance to the keep. While one is in the
-- field, queued, or due in the next wave, its line is drawn as a warning.
function GameState:dragonLines()
    local Enemy = require("systems.enemy")
    local function flies(t) return Enemy.types[t] and Enemy.types[t].flying end
    local due = false
    for _, q in ipairs(self.waveEnemies or {}) do if flies(type(q) == "table" and q.t or q) then due = true end end
    for _, e in ipairs(self.enemies) do if e.flying and not e.dead then due = true end end
    if not due and not self.waveInProgress and self.wave < (self.maxWaves or 0) then
        for _, t in ipairs(self:generateWaveEnemies(self.wave + 1)) do if flies(t) then due = true end end
    end
    return due
end

function GameState:drawFlightLines()
    if self.isGameOver or not self:dragonLines() then return end
    local kx, ky = self.map.keep.x, self.map.keep.y
    local pulse = Theme.reduceMotion() and 1 or (0.75 + 0.25 * math.sin(self.clock * 2.5))
    for i in ipairs(self.map.roads) do
        local sx, sy = Level.straight(self.map, i):pointAt(0)
        local dx, dy = kx - sx, ky - sy
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 1 then
            local ux, uy = dx / len, dy / len
            love.graphics.setLineWidth(3)
            local shift = Theme.reduceMotion() and 0 or (self.clock * 24) % 22
            local d = shift
            while d < len do
                local e = math.min(len, d + 12)
                love.graphics.setColor(1, 0.45, 0.25, 0.55 * pulse)
                love.graphics.line(sx + ux * d, sy + uy * d, sx + ux * e, sy + uy * e)
                d = d + 22
            end
            love.graphics.setLineWidth(1)
            -- tag at the middle of the line, kept inside the map
            local mapW = self.map.width
            local mx, my = math.max(70, math.min(mapW - 70, sx + dx * 0.5)), sy + dy * 0.5
            Fx.tag("FLIGHT LINE", mx, my - 9, Theme.hex("#FFB49A"))
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function GameState:drawFields()
    for _, f in ipairs(self.fields) do
        local a = math.min(1, f.left / 0.6, (f.time - f.left) / 0.2)
        local r, ry = f.radius, f.radius * 0.62
        if f.slow then
            love.graphics.setColor(0.72, 0.9, 1, 0.34 * a)
            love.graphics.ellipse("fill", f.x, f.y + 6, r, ry, 32)
            love.graphics.setColor(0.93, 0.98, 1, 0.75 * a)
            love.graphics.setLineWidth(1.5)
            love.graphics.ellipse("line", f.x, f.y + 6, r, ry, 32)
            for i = 0, 5 do
                local at = i * math.pi / 3 + 0.3
                love.graphics.line(f.x, f.y + 6, f.x + math.cos(at) * r * 0.8, f.y + 6 + math.sin(at) * ry * 0.8)
            end
        else
            love.graphics.setColor(0.1, 0.05, 0.03, 0.42 * a)
            love.graphics.ellipse("fill", f.x, f.y + 6, r, ry, 32)
            for i = 0, 8 do
                local at, d = i * 2.4, 0.25 + 0.65 * ((i * 7) % 9) / 9
                local lick = Theme.reduceMotion() and 1 or (0.75 + 0.35 * math.sin(self.clock * 9 + i * 1.7))
                local fx, fy = f.x + math.cos(at) * r * d, f.y + 6 + math.sin(at) * ry * d
                love.graphics.setColor(1, 0.45, 0.12, 0.75 * a)
                love.graphics.polygon("fill", fx - 4, fy, fx + 4, fy, fx, fy - 13 * lick)
                love.graphics.setColor(1, 0.85, 0.4, 0.85 * a)
                love.graphics.polygon("fill", fx - 2, fy, fx + 2, fy, fx, fy - 7 * lick)
            end
        end
    end
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

function GameState:drawRaiseFx()
    for _, r in ipairs(self.raiseFx or {}) do
        local t = r.age / 0.8
        local rad = (r.radius or 36) * (0.28 + 0.72 * t)
        local c = r.color or { 0.62, 0.95, 0.55 }
        love.graphics.setColor(c[1], c[2], c[3], 0.5 * (1 - t))
        love.graphics.setLineWidth(3)
        love.graphics.ellipse("line", r.x, r.y + 10, rad, rad * 0.45, 32)
        love.graphics.setLineWidth(1)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function GameState:drawBreathFx()
    for _, b in ipairs(self.breathFx or {}) do
        local t = b.age / 0.8
        local a = t < 0.3 and 1 or (1 - (t - 0.3) / 0.7)
        love.graphics.setLineWidth(9)
        love.graphics.setColor(1, 0.45, 0.12, 0.45 * a)
        love.graphics.line(b.x1, b.y1, b.x2, b.y2)
        love.graphics.setLineWidth(3)
        love.graphics.setColor(1, 0.85, 0.4, 0.9 * a)
        love.graphics.line(b.x1, b.y1, b.x2, b.y2)
        love.graphics.setLineWidth(1)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Scorched tower: embers at the base and a ring that runs down until it
-- can fire again
function GameState:drawScorched(tower)
    local cx, cy = tower:getCenter()
    local f = tower.scorched / math.max(0.01, tower.scorchedFor or tower.scorched)
    local flick = Theme.reduceMotion() and 1 or (0.8 + 0.2 * math.sin(self.clock * 14 + cx))
    love.graphics.setColor(1, 0.4, 0.1, 0.28 * flick)
    love.graphics.ellipse("fill", cx, cy + 2, 21, 10.5, 32)
    love.graphics.setColor(1, 0.55, 0.2, 0.95)
    love.graphics.setLineWidth(3)
    love.graphics.arc("line", "open", cx, cy - 34, 9, -math.pi / 2, -math.pi / 2 + 2 * math.pi * f, 24)
    love.graphics.setLineWidth(1)
    Fx.tag("SCORCHED", cx, cy + 14, Theme.hex("#FFB49A"))
    love.graphics.setColor(1, 1, 1, 1)
end

-- Sapped tower: a violet ring that runs down until it can fire again; while
-- a sapper is still at work, the ring fills instead
GameState.HIDDEN_LOOK = { alpha = 0.45, bare = true }
function GameState:drawSapped(tower)
    local cx, cy = tower:getCenter()
    local working = (tower.sapped or 0) <= 0
    local f = working and (tower.sapWork or 0) or tower.sapped / math.max(0.01, tower.sappedFor or tower.sapped)
    if not working then
        love.graphics.setColor(0.75, 0.3, 0.85, 0.26)
        love.graphics.ellipse("fill", cx, cy + 2, 21, 10.5, 32)
    end
    love.graphics.setColor(0.12, 0.05, 0.14, 0.7)
    love.graphics.setLineWidth(5)
    love.graphics.circle("line", cx, cy - 34, 9, 24)
    love.graphics.setColor(0.95, 0.55, 0.95, 0.95)
    love.graphics.setLineWidth(3)
    if f > 0 then love.graphics.arc("line", "open", cx, cy - 34, 9, -math.pi / 2, -math.pi / 2 + 2 * math.pi * f, 24) end
    love.graphics.setLineWidth(1)
    Fx.tag(working and "SAPPING" or "SAPPED", cx, cy + (((tower.scorched or 0) > 0) and 28 or 14), Theme.hex("#F2A6E8"))
    love.graphics.setColor(1, 1, 1, 1)
end

function GameState:drawWorld()
    -- Spawn (every entrance) and keep markers
    local kx, ky = self.map.keep.x, self.map.keep.y
    for _, sp in ipairs(self.spawns) do
        local sx, sy = sp.x, sp.markY or sp.y
        Fx.spawnMarker(sx, sy, self.clock, sp.dx, sp.dy)
        -- on the map side of a marker near the right edge
        Fx.tag("SPAWN", sx + (sx + 60 > self.map.width and -30 or 30), sy + 26, Theme.hex("#E8CCFA"))
    end
    local shx, shy = self.fx:keepShake()
    Fx.keepMarker(kx + shx, ky + shy)
    Fx.tag("KEEP", kx + shx, ky + 18 + shy, Theme.colors.goldPale)
    if self.keepBurst and self.keepBurst >= 0 then Fx.keepBurst(kx, ky, self.keepBurst / 0.7) end

    self:drawFields()
    self:drawFlightLines()
    self:drawRaiseFx()
    local objective = self.objective
    if objective then
        local mx, my = self:screenToWorld(self:pointer())
        objective:drawGround(self.allySelected, objective:canMove() and not self.towerPreview and objective:contains(mx, my), mx, my)
    end

    -- Champion: range ring, move order, rallied towers
    local hero = self.hero
    local heroHover = false
    if hero and not self.isGameOver then
        local hmx, hmy = self:screenToWorld(self:pointer())
        heroHover = hero:contains(hmx, hmy) and not self.towerPreview
        hero:drawGround(self.heroSelected, heroHover, self.clock)
    end

    -- Selected tower: range and a ring at its base
    local sel = self.selectedPlaced
    if sel then
        local cx, cy = sel:getCenter()
        drawRangeRing(cx, cy, sel.range or 0, true)
        -- Holy Guardian: the reach of its blessing, in solid gold
        if (sel.aura or sel.rangeAura) and sel.auraRange then
            love.graphics.setColor(1, 0.84, 0.4, 0.55)
            love.graphics.setLineWidth(2)
            love.graphics.circle("line", cx, cy, sel.auraRange, 64)
            love.graphics.setLineWidth(1)
        end
    end

    -- Towers and enemies, back to front by where they touch the ground
    local drawables = {}
    for _, tower in ipairs(self.towers) do
        local _, baseY = tower:getCenter()
        drawables[#drawables + 1] = { y = baseY, obj = tower, tower = true }
    end
    for _, enemy in ipairs(self.enemies) do
        -- flyers pass over everything on the ground
        drawables[#drawables + 1] = { y = enemy.y + (enemy.height or 32) / 4 + (enemy.flying and 10000 or 0), obj = enemy }
    end
    if hero then drawables[#drawables + 1] = { y = hero.y + 8, obj = hero, hero = true } end
    if objective and objective.kind == "ally" then
        drawables[#drawables + 1] = { y = objective.y + 8, obj = objective, ally = true }
    end
    table.sort(drawables, function(a, b) return a.y < b.y end)
    for _, d in ipairs(drawables) do
        if d.hero then
            d.obj:draw(self.heroSelected, self.clock)
        elseif d.ally then
            d.obj:drawAlly()
        elseif d.tower then
            if d.obj == sel then
                local cx, cy = d.obj:getCenter()
                love.graphics.setColor(0.94, 0.82, 0.48, 0.4)
                love.graphics.setLineWidth(4)
                love.graphics.ellipse("line", cx, cy + 2, 22, 11, 32)
                Theme.setColor(Theme.colors.goldLight)
                love.graphics.setLineWidth(2)
                love.graphics.ellipse("line", cx, cy + 2, 19, 9.5, 32)
                love.graphics.setLineWidth(1)
            end
            -- Blessed by a Holy Guardian: warm glow at the base
            if d.obj.isBlessed and d.obj:isBlessed() then
                local cx, cy = d.obj:getCenter()
                local pulse = Theme.reduceMotion() and 1 or (0.8 + 0.2 * math.sin(self.clock * 3))
                love.graphics.setColor(1, 0.85, 0.45, 0.22 * pulse)
                love.graphics.ellipse("fill", cx, cy + 3, 20, 10, 32)
                love.graphics.setColor(1, 0.88, 0.5, 0.6 * pulse)
                love.graphics.ellipse("line", cx, cy + 3, 17, 8.5, 32)
            end
            d.obj:draw()
            if (d.obj.scorched or 0) > 0 then self:drawScorched(d.obj) end
            if (d.obj.sapped or 0) > 0 or d.obj.sapWork then self:drawSapped(d.obj) end
        else
            if d.obj.marked and not d.obj.dead then objective.drawMark(d.obj, self.clock) end
            -- a hidden foe is only a faint shape: no health bar, no badges
            Fx.drawEnemy(d.obj, d.obj.hidden and GameState.HIDDEN_LOOK or nil)
        end
    end
    -- Foes throwing themselves at the keep (battle_fx.lua keepAssault)
    self.fx:drawAssaults()
    self:drawBreathFx()

    -- Range of the tower under the mouse (or the gamepad cursor)
    local mx, my = self:pointer()
    local mdx, mdy = self:toHud(mx, my)
    local inField = self:pointInRect(mdx, mdy, self.ui.field) and not self:overHud(mdx, mdy)
    if not self.towerPreview and inField and not self.isGameOver then
        self:refreshLayout()
        local t = self:towerAt(self:screenToWorld(mx, my))
        if t and t ~= sel then
            local cx, cy = t:getCenter()
            drawRangeRing(cx, cy, t.range or 0, false)
        end
    end

    -- Projectiles (each draws its own trail)
    for _, projectile in ipairs(self.projectiles) do
        projectile:draw()
    end

    -- Effects (splash rings at their true radius)
    for _, effect in ipairs(self.effects) do
        effect:draw()
    end
    if hero then hero:drawEffects() end
    if (self.frost or 0) > 0 then
        love.graphics.setColor(0.7, 0.86, 1, 0.28 * self.frost)
        love.graphics.rectangle("fill", 0, 0, self.map.width, self.map.height)
    end
    self.fx:drawWorld()

    -- Wave start: point at every entrance
    if self.banner and self.banner.kind == "start" then
        local a = self:bannerAlpha()
        local f = Theme.font("italic", 15)
        local text = "They come from here"
        local w = f:getWidth(text) + 40
        local mapW, mapH = self.map.width, self.map.height
        for _, sp in ipairs(self.spawns) do
            local sx, sy = sp.x, sp.markY or sp.y
            -- below the spawn tag, clear of the wave ribbon; above it when
            -- the spawn is near the bottom edge or the champion's box
            local below = sy + 104 + 26 <= mapH
            local bx = math.min(math.max(4, sx - 10), mapW - w - 4)
            local dx, dy = self:worldToDesign(bx, sy + 104 + 26)
            local plate = self.ui.hero
            if dy > plate.y and dx < plate.x + plate.width then below = false end
            local by = below and sy + 104 or sy - 62
            -- the arrow sits at the end nearer the spawn
            local atRight = sx > bx + w / 2
            local ax = atRight and bx + w - 16 or bx + 16
            love.graphics.setColor(0.157, 0.118, 0.086, 0.82 * a)
            love.graphics.rectangle("fill", bx, by, w, 26, 13, 13)
            love.graphics.setColor(0.94, 0.82, 0.48, 0.38 * a)
            love.graphics.rectangle("line", bx + 0.5, by + 0.5, w - 1, 25, 12.5, 12.5)
            love.graphics.setColor(0.91, 0.8, 0.98, a)
            love.graphics.setLineWidth(2)
            love.graphics.line(ax, by + 20, ax, by + 7)
            if below then
                love.graphics.line(ax - 5, by + 12, ax, by + 7, ax + 5, by + 12)
            else
                love.graphics.line(ax - 5, by + 15, ax, by + 20, ax + 5, by + 15)
            end
            love.graphics.setLineWidth(1)
            Theme.setColor(Theme.colors.text, a)
            Theme.print(text, bx + (atRight and 10 or 30), by + 13 - f:getHeight() / 2 - 1, f)
        end
    end

    -- Placement preview (a touch aim shows even while the finger is off the field)
    local aimed = Input.touch and self.touchAim
    if self.towerPreview and not self.towerPreview.hidden and (inField or aimed) and not self.isGameOver then
        self:drawPlacement()
    end
    self:drawPadCursor()
    love.graphics.setColor(1, 1, 1, 1)
end

-- Why a spot can or cannot take this tower: "valid" | "blocked" | "poor"
GameState.CANT_BUILD = {
    edge = "Too close to the edge", zone = "Can't build here", blocked = "Can't build here",
    road = "Too close to the road", hud = "Can't build here", tower = "Too close to a tower",
}
function GameState:placementState(x, y, type)
    local data = self.towerData[type]
    local ok, why = Level.canBuild(self.map, x, y, self.towers)
    if not ok then return "blocked", GameState.CANT_BUILD[why] or "Can't build here" end
    if data and data.cost > self.resources then
        return "poor", "Need " .. (data.cost - self.resources) .. " more"
    end
    return "valid", "Can build · " .. (data and data.cost or 0)
end

function GameState:drawPlacement()
    local p = self.towerPreview
    local kind, label = self:placementState(p.x, p.y, p.type)
    if kind == "valid" and Input.touch and self.touchAim then
        label = "Tap again to build · " .. (self.towerData[p.type] and self.towerData[p.type].cost or 0)
    end
    local cx, cy = p.x, p.y
    if kind == "valid" then
        drawRangeRing(cx, cy, p.range, false)
    end
    Fx.placement(kind, cx, cy, nil, "ring")
    if kind ~= "blocked" then
        local Tower = require("systems.tower")
        local img = Tower.images and Tower.images[p.type]
        if img then
            Tower.drawPainted(img, cx, cy, Tower.DRAW_WIDTH, kind == "valid" and 0.65 or 0.4, false)
        end
    end
    -- badge and label redrawn above the ghost so they stay readable
    Fx.placement(kind, cx, cy, label, "badge", self.map.width)
end

-- Banner fade: in 0.25 s, out over the last 0.5 s
function GameState:bannerAlpha()
    local b = self.banner
    if not b then return 0 end
    local fadeIn = Theme.reduceMotion() and 0.12 or 0.25
    local a = math.min(1, b.age / fadeIn)
    local left = b.life - b.age
    if left < 0.5 then a = math.min(a, left / 0.5) end
    return math.max(0, a)
end

function GameState:drawBanner()
    local b = self.banner
    if not b then return end
    local field = self.ui.field
    local cx = field.x + field.width / 2
    local a = self:bannerAlpha()
    local slide = Theme.reduceMotion() and 0 or (1 - math.min(1, b.age / 0.25)) * -16
    -- clear of the status box: the ribbon's edge starts 18 below y, the
    -- "Cleared" box's glow 10 above it
    local status = self.ui.status
    local y = status.y + status.height + (b.kind == "start" and -10 or 18) + slide

    if b.kind == "start" then
        -- red ribbon with gold edge and tails (440 x 96 box)
        local x0 = cx - 220
        love.graphics.push()
        love.graphics.translate(x0, y)
        love.graphics.setColor(0, 0, 0, 0.3 * a)
        love.graphics.rectangle("fill", 40, 26, 360, 56, 4, 4)
        love.graphics.setColor(0.29, 0.08, 0.09, a)
        love.graphics.polygon("fill", 0, 30, 46, 30, 46, 82, 0, 82, 16, 56)
        love.graphics.polygon("fill", 440, 30, 394, 30, 394, 82, 440, 82, 424, 56)
        love.graphics.pop()
        Theme.fill(x0 + 40, y + 18, 360, 56, 0, { Theme.hex("#7A2A30"), Theme.hex("#4A1418") }, { alpha = a })
        love.graphics.setColor(0.83, 0.67, 0.31, a)
        love.graphics.setLineWidth(3)
        love.graphics.rectangle("line", x0 + 40, y + 18, 360, 56)
        love.graphics.setLineWidth(1)
        love.graphics.setColor(0.94, 0.82, 0.48, 0.5 * a)
        for xx = x0 + 50, x0 + 386, 8 do
            love.graphics.line(xx, y + 26, xx + 4, y + 26)
            love.graphics.line(xx, y + 66, xx + 4, y + 66)
        end
        local font = Theme.font("display", 30)
        love.graphics.setColor(0, 0, 0, 0.4 * a)
        Theme.printTracked("WAVE " .. Theme.roman(b.wave), cx, y + 46 - font:getHeight() / 2 + 2, font, 3, "center")
        Theme.setColor(Theme.colors.textBright, a)
        Theme.printTracked("WAVE " .. Theme.roman(b.wave), cx, y + 46 - font:getHeight() / 2, font, 3, "center")

        local lf = Theme.font("italic", 17)
        local lines = Theme.wrap(b.line, lf, math.min(field.width - 60, 560))
        local lw = 0
        for _, l in ipairs(lines) do lw = math.max(lw, lf:getWidth(l)) end
        local gh = #lines * 20 + 14
        local gy = y + 86
        Theme.solid(cx - lw / 2 - 18, gy, lw + 36, gh, 18, { 0.157, 0.118, 0.086, 0.8 * a })
        Theme.outline(cx - lw / 2 - 18, gy, lw + 36, gh, 18, { 0.94, 0.82, 0.48, 0.38 * a }, 1)
        Theme.setColor(Theme.hex("#F6EBD2"), a)
        for i, l in ipairs(lines) do
            Theme.print(l, cx, gy + 6 + (i - 1) * Theme.pitch(20, 17), lf, "center")
        end
    else
        local w, h = 300, 96
        local x = cx - w / 2
        love.graphics.setColor(0.94, 0.82, 0.48, 0.16 * a)
        love.graphics.rectangle("fill", x - 10, y - 10, w + 20, h + 20, 40, 40)
        Theme.solid(x, y, w, h, 30, { 0.157, 0.118, 0.086, 0.82 * a })
        Theme.outline(x, y, w, h, 30, { 0.94, 0.82, 0.48, 0.6 * a }, 1)
        Theme.setColor(Theme.colors.goldPale, a)
        Theme.printTracked("WAVE " .. Theme.roman(b.wave), cx, y + 12, Theme.font("caps", 12), 3.6, "center")
        Theme.setColor(Theme.hex("#FBE7A6"), a)
        Theme.print("Cleared", cx, y + 26, Theme.font("display", 32), "center")
        Theme.setColor(Theme.hex("#E9DCC0"), a)
        Theme.print(b.line, cx, y + 70, Theme.font("italic", 16), "center")
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- F1: key reference (Accessibility artboard panel). The battle holds
-- still while it is open.
function GameState:keyHelpRows()
    local towerKeys = {}
    local sequential = true
    for i = 1, 6 do
        towerKeys[i] = Input.label("tower" .. i)
        if towerKeys[i] ~= tostring(i) then sequential = false end
    end
    local towerLabel = sequential and "1-6" or table.concat(towerKeys, " ")
    return {
        { "Click", "Build, select, send the champion", "A at the cursor" },
        { towerLabel, "Pick tower from Armory", Input.padLabel("tower1") },
        { Input.label("ability1") .. " " .. Input.label("ability2") .. " " .. Input.label("ability3"),
            "Hero abilities", "LT  RT  RS" },
        { Input.label("hero"), "Select champion, then click to move", Input.padLabel("hero") },
        { Input.label("supply1") .. " " .. Input.label("supply2"), "Use Repair Kit, Freeze Potion", "D-pad Up / Down" },
        { Input.label("upgrade"), "Upgrade selected tower", Input.padLabel("upgrade") },
        { Input.label("aim"), "Change the selected tower's target", Input.padLabel("aim") },
        { Input.label("sell"), Prefs.get("holdToSell") and "Sell selected tower (hold)" or "Sell selected tower", Input.padLabel("sell") },
        { Input.label("speed"), "Cycle speed 1×, 2×, 3×", Input.padLabel("speed") },
        { Input.label("callWave"), "Call next wave early", Input.padLabel("callWave") },
        { Input.label("nextTower"), "Next tower on the map", Input.padLabel("nextTower") },
        { Input.label("pause"), "Cancel, then pause", "B; Start pauses" },
        { Input.label("keyHelp"), "Show or hide this card", Input.padLabel("keyHelp") },
        { "Mouse", "Aim on the field", "Left stick" },
        { "Wheel", "Zoom the field; on touch, pinch", "" },
    }
end

function GameState:drawKeyHelp()
    local b = Theme.designBounds(FRAME)
    local cx, cy = FRAME.w / 2, FRAME.h / 2
    love.graphics.setColor(0.055, 0.04, 0.024, 0.55)
    love.graphics.rectangle("fill", b.left, b.top, b.right - b.left, b.bottom - b.top)
    local rows = self:keyHelpRows()
    local w, rowH = 500, 28
    local h = 86 + #rows * rowH + 44
    local x, y = cx - w / 2, cy - h / 2
    Theme.glass(x, y, w, h, 22, { fill = { 30 / 255, 22 / 255, 16 / 255, 0.92 } })
    Theme.setColor(Theme.colors.gold)
    Theme.printTracked("KEY REFERENCE", cx, y + 22, Theme.font("caps", 12), 3, "center")
    Theme.setColor(Theme.hex("#FBE7A6"))
    Theme.print("Battle keys", cx, y + 40, Theme.font("caps", 22), "center")
    Theme.setColor(Theme.colors.textMuted, 0.8)
    Theme.printTracked("GAMEPAD", x + w - 24, y + 70, Theme.font("capsSemi", 10), 1.6, "right")
    local body = Theme.font("body", 16)
    local small = Theme.font("italic", 13)
    for i, r in ipairs(rows) do
        local ry = y + 86 + (i - 1) * rowH
        Theme.keycap(r[1], x + 110, ry, { align = "right", size = 11, height = 22, minWidth = 26 })
        Theme.setColor(Theme.hex("#E9DCC0"))
        Theme.print(r[2], x + 124, ry + 11 - body:getHeight() / 2 - 1, body)
        Theme.setColor(Theme.colors.textMuted, 0.8)
        Theme.print(r[3] or "", x + w - 24, ry + 11 - small:getHeight() / 2 - 1, small, "right")
    end
    Theme.setColor(Theme.colors.textMuted)
    Theme.print("Rebind keys in Settings > Controls. The battle waits while this card is open.",
        cx, y + h - 34, Theme.font("italic", 14), "center")
    love.graphics.setColor(1, 1, 1, 1)
end

-- Victory / defeat scroll (systems/battle_results.lua)
function GameState:drawResults()
    require('systems.battle_results').draw(self)
end

-- Build a tower of `type` standing at (x, y), world px
function GameState:placeTower(x, y, type)
    if not self:canPlaceTower(x, y) then
        return false
    end

    local towerData = self.towerData[type]
    if not towerData then
        self:showError("Invalid tower type: " .. tostring(type))
        return false
    end

    if self.resources < towerData.cost then
        Sfx.play("error")
        self:showError("Need " .. (towerData.cost - self.resources) .. " more gold")
        return false
    end

    self.resources = self.resources - towerData.cost

    local Tower = require("systems.tower")
    local tower = Tower.create(type, x, y)
    tower.kills = 0
    tower.invested = towerData.cost
    self:applyTowerBonuses(tower)

    table.insert(self.towers, tower)
    Sfx.play("build")
    self:noteDeed("tower_placed")

    return true
end

-- Off the road, the spurs, painted obstacles and the HUD, inside the
-- field and apart from other towers (systems/level.lua)
function GameState:canPlaceTower(x, y)
    return (Level.canBuild(self.map, x, y, self.towers))
end

-- Roads, keep, entrances and ground plate for a level (data/levels.lua).
function GameState:loadMap(level)
    if type(level) ~= "table" then level = Levels.get(level) or Levels.get("sunlit_meadows") end
    self.map = Level.build(level)
    -- Every entrance (painted maps can have more than one); waves take turns
    self.spawns = {}
    -- The marker of an entrance on the top edge is drawn just below the top
    -- HUD row (status, next wave chip, controls), not under it
    local topRow = (Levels.HUD.controls[2] + Levels.HUD.controls[4]) / Levels.DESIGN_SCALE + 22
    for i in ipairs(self.map.roads) do
        local x, y, s = Level.entrance(self.map, i)
        local _, _, _, _, dx, dy = self.map.roads[i]:pointAt(s or 0)
        self.spawns[i] = { x = x, y = y, markY = math.max(y, topRow), dx = dx, dy = dy }
    end
    self.spawnTurn = 0
    self.grassRGB = nil
    self.spotsKey = nil

    -- Painted plate when the level has one (art/README.md), otherwise one
    -- generated from the Sunlit Meadows painting (systems/plate.lua). The
    -- level data stays the source of truth either way.
    local img, painted = Plate.get(level.id)
    self.mapImage = img
    self.mapPainted = painted
    if not img then print("WARNING: no ground plate for " .. level.id .. " (flat fallback)") end
end

-- Next battlefield after this one for the same faction, or nil. Reads the
-- level list level select builds (no other source of level order exists).
function GameState:nextLevel()
    return self.levelId and Levels.nextAfter(self.levelId) or nil
end

-- What the boss fight carries over from this battle (systems/boss_fight.lua)
function GameState:bossCarry(boss)
    local BossFight = require 'systems.boss_fight'
    local towers = {}
    for _, t in ipairs(self.towers or {}) do
        towers[#towers + 1] = { dps = BossFight.towerDps(t), rank = t.level or 1,
            kind = require('systems.enemy').damageKind(t.projectileType) or "magic",
            name = t.name, rate = BossFight.towerRate(t), sprite = t.sprite, type = t.id,
            pen = t.pen, volley = t.volleyMult }
    end
    local faction = self.selectedFaction
    local lead = self.heroData and self.heroData.id
    -- the party (owner, 2026-12-17): the partner the player picked last for
    -- this lead, else the default by class; the tower is picked on the
    -- fight screen (towerPick stays nil until then)
    local partner = lead and require('systems.party').pick(lead)
    return {
        boss = boss.id,
        hero = lead,
        partner = partner,
        level = self.hero and self.hero.level or 1,
        spent = self.hero and self.hero.spent or {},
        lives = math.max(0, self.lives),
        towers = towers,
        faction = type(faction) == "table" and faction.id or faction,
        seed = os.time() % 2147483646,
    }
end

-- The last wave fell on a boss map: save the battle with the fight pending
-- (Continue resumes the fight) and switch to it
function GameState:startBoss(boss)
    self.hold = nil
    self.banner = nil
    self.autoCallTimer = nil
    self.bossPending = { carry = self:bossCarry(boss) }
    require('systems.battle_save').write(self)
    Gamestate.switch(require('states.boss_fight').new(self, self.bossPending.carry))
end

function GameState:gameOver(victory, boss)
    if self.isGameOver then return end
    self.isGameOver = true
    if self.guide then self.guide:finish(true) end
    -- The battle is over: nothing left to resume
    require('systems.battle_save').clear()
    self.victory = victory
    self.hold = nil
    self.showKeys = false
    self.banner = nil
    self.autoCallTimer = nil
    self.resultsAge = 0

    Sfx.play(victory and "fanfare" or "dirge")
    require('systems.music').play(victory and "victory" or "defeat")

    -- Level result (stars) for level select and the results scroll
    local record = {
        victory = victory == true,
        lives = math.max(0, self.lives),
        maxLives = self.maxLives,
        time = math.floor(self.stats.time),
        kills = self.stats.kills,
        bounty = self.stats.bounty,
        soldTower = self.stats.soldTower,
        wave = self.wave,
        totalWaves = self.maxWaves,
        bonus = self.objective ~= nil and self.objective:earned(victory == true),
    }
    self.record = record
    local ok, result = pcall(function()
        return require('systems.save').recordLevelResult(self.levelId or "training", record)
    end)
    if not ok then print("recordLevelResult failed: " .. tostring(result)) end
    self.result = ok and result or nil
    if victory then self:noteDeed("victory") end
    -- A boss win: the boss's experience on top of the victory's
    if victory and boss and boss.reward and self.hero then self.hero:gainXp(boss.reward.xp or 0) end
    self:bankHeroXp(victory)
    -- Crowns for the campaign treasury (only when the result was saved)
    if self.result then
        local okPay, pay = pcall(Treasury.payBattle, record, self.result)
        if okPay then self.payout = pay else print("payBattle failed: " .. tostring(pay)) end
        -- Deeds paid as they were earned; the scroll shows them with the rest
        local deeds = self.stats.deedCrowns or 0
        if okPay and deeds > 0 then
            pay.total = pay.total + deeds
            pay.lines[#pay.lines + 1] = { deeds, (self.stats.deedCount or 0) == 1 and "a deed" or "deeds" }
        end
        -- A boss win pays its own crowns on top
        local bossCrowns = victory and boss and boss.reward and boss.reward.crowns or 0
        if okPay and bossCrowns > 0 and Treasury.grant(bossCrowns) ~= false then
            pay.total = pay.total + bossCrowns
            pay.lines[#pay.lines + 1] = { bossCrowns, boss.name }
        end
    end
    if not self.result then
        -- No profile loaded: show what the rules say, but nothing was saved
        local earned = {
            victory = record.victory,
            lives = record.victory and record.lives >= 15,
            nosell = record.victory and not record.soldTower,
        }
        self.result = {
            stars = (earned.victory and 1 or 0) + (earned.lives and 1 or 0) + (earned.nosell and 1 or 0),
            earned = earned, bonus = record.bonus, unsaved = true,
        }
    end
    if victory and self.result.firstClear then
        self.unlockedLevel = self:nextLevel()
    end
    require('systems.battle_results').prepare(self)
    print(victory and "Victory! You have successfully defended your base!" or
        "Game Over! Your base has been destroyed!")
end

-- The battle's experience goes into the profile, win or lose
function GameState:bankHeroXp(victory)
    local hero = self.hero
    if not hero then return end
    if victory then hero:gainXp(HeroLevel.VICTORY_XP) end
    hero.events = {}
    local report = {
        name = hero.name, id = hero.id, gained = hero.xpGained, falls = hero.falls, kills = hero.kills,
        startLevel = (HeroLevel.fromXp(hero.xpBase)), level = hero.level,
    }
    local ok, before, after = pcall(HeroLevel.bank, hero.id, hero.xpGained)
    if ok and before then
        report.startLevel, report.level = before, after
    else
        report.unsaved = true
    end
    report.into, report.need = hero:xpProgress()
    self.heroReport = report
    -- every other champion of the faction: its share of the lead's
    -- experience (HeroLevel.FACTION_SHARE), into its own levels
    local lead = require('data.heroes').get(hero.id)
    local gained = math.floor(hero.xpGained * HeroLevel.FACTION_SHARE)
    local others = { gained = gained, list = {} }
    for _, h in ipairs(lead and require('data.heroes').forFaction(lead.faction) or {}) do
        if h.id ~= hero.id and gained > 0 then
            local r = { name = h.name, id = h.id, gained = gained }
            local okO, b, a2 = pcall(HeroLevel.bank, h.id, gained)
            if okO and b then r.startLevel, r.level = b, a2 else r.unsaved = true end
            others.list[#others.list + 1] = r
        end
    end
    self.othersReport = others
end

function GameState:isMouseOver(element)
    local mx, my = self:mouseDesign()
    return mx >= element.x and mx <= element.x + element.width and
           my >= element.y and my <= element.y + element.height
end

-- Reports a battle event to the deeds tracker; new deeds get a toast.
function GameState:noteDeed(event)
    local ok, earned = pcall(Achievement.notify, self, event)
    if not ok then
        print("Achievement.notify failed: " .. tostring(earned))
        return
    end
    for _, e in ipairs(earned) do
        self.deedToasts[#self.deedToasts + 1] = { def = e.def, paid = e.paid, age = 0, life = 4 }
        if e.paid then
            self.stats.deedCrowns = (self.stats.deedCrowns or 0) + e.def.crowns
            self.stats.deedCount = (self.stats.deedCount or 0) + 1
        end
    end
end

function GameState:updateDeedToasts(dt)
    local t = self.deedToasts[1]
    if not t then return end
    if t.age == 0 then Sfx.play("bell") end
    t.age = t.age + dt
    if t.age >= t.life then table.remove(self.deedToasts, 1) end
end

-- Top of the deed toast: under the wave banner when one shows
-- Top of the notice stack: top left under the status row, or under the
-- training coach card when it sits there
function GameState:deedToastY()
    local n = self.ui.notices
    -- below the bonus objective's line, which stays
    local y = n.y + (self.objective and self.objective.LINE_H + 8 or 0)
    local card = self.guide and self.guide.active and not self.guide.hidden and self.guide.card
    if card and card.x < n.x + 400 and card.y < y + 80 then y = card.y + card.height + 10 end
    return y
end

-- One deed at a time, at the top of the field (notices move below it)
function GameState:drawDeedToast()
    local t = self.deedToasts[1]
    if not t then return end
    local d = t.def
    local field = self.ui.field
    local inT, outT = math.min(1, t.age / 0.3), math.min(1, (t.life - t.age) / 0.5)
    local a = math.min(inT, outT)
    local w, h = 380, 66
    local x = self.ui.notices.x
    local y = self:deedToastY() - (1 - inT) * 12
    Theme.shadow(x, y, w, h, 18, { alpha = 0.5 * a, spread = 14, offsetY = 6 })
    Theme.solid(x, y, w, h, 18, { 30 / 255, 22 / 255, 16 / 255, 0.94 * a })
    Theme.outline(x, y, w, h, 18, { 0.94, 0.82, 0.48, 0.9 * a }, 1.5)
    -- medallion
    local cx, cy, r = x + 38, y + h / 2, 24
    local icon = Theme.image(d.icon)
    if icon then
        Theme.withMask(function() love.graphics.circle("fill", cx, cy, r, 40) end, function()
            local s = (r * 2 + 4) / icon:getWidth()
            love.graphics.setColor(1, 1, 1, a)
            love.graphics.draw(icon, cx, cy, 0, s, s, icon:getWidth() / 2, icon:getHeight() / 2)
        end)
    else
        Theme.orb(cx, cy, r, { alpha = a })
    end
    Theme.setColor(Theme.colors.gold, a)
    love.graphics.setLineWidth(1.5)
    love.graphics.circle("line", cx, cy, r + 0.5, 40)
    love.graphics.setLineWidth(1)
    local tx = x + 74
    Theme.setColor(Theme.colors.gold, a)
    Theme.printTracked("DEED EARNED", tx, y + 12, Theme.font("capsSemi", 10), 2.2)
    Theme.setColor(Theme.colors.textBright, a)
    Theme.printTracked(d.title:upper(), tx, y + 28, Theme.font("caps", 17), 1.2)
    if t.paid then
        local f = Theme.font("caps", 16)
        local text = "+" .. d.crowns
        Theme.setColor(Theme.colors.goldPale, a)
        Theme.print(text, x + w - 20, cy - f:getHeight() / 2 - 1, f, "right")
        Theme.crown(x + w - 36 - f:getWidth(text), cy, 9)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Glass notice at the top of the field. kind: "error" (default), "leak",
-- "info", "gold".
function GameState:showError(message, kind)
    for _, m in ipairs(self.errorMessages) do
        if m.message == message then m.timer = 3; return m end
    end
    if #self.errorMessages >= 3 then table.remove(self.errorMessages, 1) end
    local entry = {
        message = message,
        kind = kind or "error",
        timer = 3 -- Show for 3 seconds
    }
    table.insert(self.errorMessages, entry)
    return entry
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
    local field = self.ui.field
    local x0 = self.ui.notices.x
    local y = self:deedToastY()
    if self.deedToasts[1] then y = y + 66 + 10 end

    for _, msg in ipairs(self.errorMessages) do
        local a = math.min(1, msg.timer)
        local w = font:getWidth(msg.message) + 44 + 20
        local edge, ink = { 1, 0.62, 0.56 }, Theme.colors.danger
        if msg.kind == "info" then edge, ink = { 0.94, 0.82, 0.48 }, Theme.colors.text end
        if msg.kind == "gold" then edge, ink = { 0.94, 0.82, 0.48 }, Theme.colors.goldPale end
        Theme.solid(x0, y, w, 34, 17, { 0.16, 0.1, 0.07, 0.88 * a })
        Theme.outline(x0, y, w, 34, 17, { edge[1], edge[2], edge[3], (msg.kind == "leak" and 0.8 or 0.55) * a }, 1)
        -- icon: circled "!" for problems, circled "i" for notices, coin for
        -- gold (the kind reads by shape, not only color)
        local ix, iy = x0 + 22, y + 17
        if msg.kind == "gold" then
            Theme.coin(ix, iy, 7)
        else
            Theme.setColor(ink, a)
            love.graphics.setLineWidth(1.8)
            love.graphics.circle("line", ix, iy, 7, 20)
            if msg.kind == "info" then
                love.graphics.circle("fill", ix, iy - 3.6, 1.1, 8)
                love.graphics.line(ix, iy - 1, ix, iy + 3.5)
            else
                love.graphics.line(ix, iy - 3.5, ix, iy + 1)
                love.graphics.circle("fill", ix, iy + 3.8, 1.1, 8)
            end
            love.graphics.setLineWidth(1)
        end
        Theme.setColor(ink, a)
        Theme.print(msg.message, x0 + w / 2 + 10, y + 17 - font:getHeight() / 2 - 1, font, "center")
        y = y + 42
    end

    love.graphics.setColor(1, 1, 1, 1)
end

return GameState
