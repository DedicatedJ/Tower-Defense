-- The champion in battle: one hero per battle, from data/heroes.lua.
--
--   local hero = Hero.new(game, heroData, x, y)
--   hero:update(dt)          game seconds (called from GameState:simulate)
--   hero:cast(i)             ability 1..3; returns ok, message
--   hero:moveTo(x, y)        map pixels; the hero walks there along the
--                            roads (systems/road_walk.lua), to the road
--                            point nearest (x, y)
--   hero:moveTo(x, y, { free = true })
--                            straight there, off the road: only for a
--                            skill that flies or leaves the road
--   hero:place(x, y)         set down at once (a skill that ports)
--   hero:drawGround(sel)     ring and range under the hero (world space)
--   hero:draw()              figure, or the portrait token without a sheet (world space, sorted)
--   hero:drawEffects()       ability rings, beams and hex marks (world space)
--   hero:bountyMult()        kill gold multiplier while empowered
--   hero:damageMult(enemy)   extra damage taken by a hexed foe
--   hero:gainXp(n)           experience earned this battle (levels up live)
--   hero:isDown()            fallen; back at the keep after RESPAWN seconds
--   hero:setStats(spent)     points placed on the champion screen
--                            (systems/stats.lua); the battle calls it
--   hero:marked(enemy)       hexed, slowed or bound by the champion: tower
--                            damage on it counts half as the champion's
--
-- The hero strikes the nearest foe in range when standing still, and its
-- abilities act around where it stands. Ground foes that walk into a
-- standing hero are held (up to data.hold at once): they stop and fight it.
-- At 0 health the hero falls, lets them go, and returns to its starting
-- point RESPAWN game seconds later with full health. Out of combat it heals.
-- Events for the battle (level up, fall, return) go to hero.events.
-- Champions keep to the road (owner call 2026-12-16): clicks off the road
-- walk to the nearest road point, the walk follows the road's bends, and
-- roads join only where they meet (portals carry foes only).

local Theme = require 'systems.theme'
local FactionArt = require 'data.faction_art'
local HeroLevel = require 'systems.hero_level'
local Stats = require 'systems.stats'
local RoadWalk = require 'systems.road_walk'

local Hero = {}
Hero.__index = Hero

Hero.SPEED = 110       -- map pixels per game second
Hero.RADIUS = 17       -- token radius
Hero.PICK_RADIUS = 22  -- click distance that selects the hero
Hero.CONTACT = 22      -- a ground foe this close to a standing hero is held
Hero.RESPAWN = 15      -- game seconds before a fallen hero returns
Hero.REGEN = 0.03      -- share of max health healed per second out of combat
Hero.REGEN_DELAY = 4   -- seconds without a hit before healing starts
Hero.DRAW_HEIGHT = 46  -- figure height on the map (foes are 40 to 56)
Hero.FOOT = 9          -- the feet stand this far below the hero's point
Hero.FRAME_TIME = 0.14 -- seconds per walk frame
Hero.WALK_CYCLE = { 1, 2, 3, 2 }   -- left foot, standing, right foot, standing
-- The swing of a champion with an attack sheet (mine): seconds of wind up
-- before a strike, then of the strike and the follow through. Only what is
-- drawn: a strike lands when its timer runs out, as without a sheet.
Hero.SWING = { windup = 0.18, strike = 0.14, follow = 0.16 }
Hero.FACING_ROW = { down = 1, right = 2, left = 3, up = 4 }

-- Walk sheets cut by tools/artcut (sprites/heroes/<id>.png and .lua). A
-- champion without one is drawn as the portrait token.
Hero.sheets = {}
-- large: the boss fight's figures (sprites/heroes/fight, one row facing left,
-- cut at three times the size by tools/artkit/fight_figures.py)
-- Strikes made with a blade or a spear: the sword sound, and a lunge in a
-- boss fight
Hero.MELEE = { slash = true, thrust = true }

local function loadSheet(folder, id)
    local shade = "medium"
    if id == "custom" then id = require('data.heroes').get(id) end
    if type(id) == "table" then id, shade = id.figure, id.shade or shade end
    if not id then return nil end
    local key = folder .. id
    local name = shade == "medium" and key or (key .. ":" .. shade)
    local cached = Hero.sheets[name]
    if cached ~= nil then return cached or nil end
    local png, metaPath = "sprites/heroes/" .. key .. ".png", "sprites/heroes/" .. key .. ".lua"
    local sheet = false
    if love.filesystem.getInfo(png) and love.filesystem.getInfo(metaPath) then
        local okMeta, meta = pcall(function() return love.filesystem.load(metaPath)() end)
        local okImg, img = pcall(love.graphics.newImage, png, { mipmaps = true })
        if okMeta and okImg and type(meta) == "table" then
            img = require('systems.hair').tint(img, "sprites/heroes/hair/" .. key .. ".png", shade)
            img:setFilter("linear", "linear")
            img:setMipmapFilter("linear")
            local iw, ih = img:getDimensions()
            local quads = {}
            for r = 1, meta.rows do
                quads[r] = {}
                for c = 1, meta.cols do
                    quads[r][c] = love.graphics.newQuad((c - 1) * meta.frameW, (r - 1) * meta.frameH,
                        meta.frameW, meta.frameH, iw, ih)
                end
            end
            sheet = { image = img, quads = quads, meta = meta }
        else
            print("WARNING: could not load walk sheet for hero " .. key)
        end
    end
    Hero.sheets[name] = sheet
    return sheet or nil
end

-- id: a champion's, "custom" for the player's own, or any table with a figure
-- and a hair shade (the hero creator's preview)
function Hero.sheet(id, large) return loadSheet(large and "fight/" or "", id) end

-- The attack sheet, for the champions that have one (tools/artkit/
-- attack_sheets.py). Map: a row per facing; wind up, strike, follow through.
-- Boss fight (large): row 1 the swing, row 2 the cast, both facing left.
function Hero.attackSheet(id, large) return loadSheet(large and "fight/attack/" or "attack/", id) end

local function dist(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

-- A hidden (stealthed) foe is not there for the champion: it cannot be
-- held, struck or caught in an ability
local function alive(e)
    return e and not e.dead and not e.reachedEnd and e.state ~= "dead" and not e.hidden
end

function Hero.new(game, data, x, y)
    local self = setmetatable({}, Hero)
    self.game = game
    self.data = data
    self.id = data.id
    self.name = data.name
    self.baseAttack = data.attack or { damage = 10, range = 120, interval = 1 }
    self.attack = {}
    for k, v in pairs(self.baseAttack) do self.attack[k] = v end
    self.strikeKind = Stats.strikeKind(data)
    self.color = data.color or { 0.94, 0.82, 0.48 }
    self.x, self.y = x, y
    self.homeX, self.homeY = x, y
    self.tx, self.ty = nil, nil
    self.time = 0
    self.cooldowns = { 0, 0, 0 }
    self.flash = { 0, 0, 0 }       -- real-time glow on cast / ready
    self.attackTimer = 0
    self.empower = nil             -- { damage, rate, bounty, t }
    self.ward = nil                -- { cut, t }: takes `cut` less damage
    self.thralls = {}              -- raised dead: { x, y, t, hold, dps, held, timer }
    self.snares = {}               -- traps on the road: { x, y, t, left, fx, caught }
    self.vfx = {}
    self.kills = 0
    self.casts = 0
    self.facing = 1
    self.dir = "down"              -- sheet row: down (toward camera), right, left, up
    self.walk = 0
    self.target = nil
    -- Gear from the Quartermaster (set by the battle, see GameState:initHero)
    self.dmgMult, self.cdMult, self.speedMult = 1, 1, 1
    -- Health and levels
    self.baseHealth = data.health or 300
    self.hold = data.hold or 1
    self.held = {}
    self.down = 0           -- seconds until a fallen hero returns
    self.lastHurt = -99
    self.hurt = 0           -- real-time red flash when struck
    self.falls = 0
    self.xpBase, self.xpGained = 0, 0
    self.events = {}
    self.level, self.levelMult = 1, 1
    self.critAcc, self.blockAcc, self.mendFrac, self.xpFrac = 0, 0, 0, 0
    self:setStats({})
    self.health = self.maxHealth
    return self
end

-- Points placed on the champion screen. Health keeps its share of max.
function Hero:setStats(spent)
    local share = self.maxHealth and self.maxHealth > 0 and self.health / self.maxHealth or 1
    self.spent = spent or {}
    self.stats = Stats.effects(self.data, self.spent)
    self.maxHealth = math.floor(self.baseHealth * self.stats.health + 0.5)
    self.health = math.max(0, math.min(self.maxHealth, self.maxHealth * share))
    if self.down > 0 then self.health = 0 end
    self.hold = (self.data.hold or 1) + (self.stats.extraHold or 0)
    self.attack.range = self.baseAttack.range * self.stats.range
end

-- Banked experience from the profile plus what this battle earned so far
function Hero:setXp(banked, gained)
    self.xpBase = math.max(0, banked or 0)
    self.xpGained = math.max(0, gained or 0)
    self:setLevel((HeroLevel.fromXp(self.xpBase + self.xpGained)), true)
end

-- Levels grant stat points (systems/stats.lua), placed outside a battle;
-- a level gained mid-battle is banked with its points for after.
function Hero:setLevel(level, fresh)
    self.level = level
    if fresh then self.health = self.maxHealth end
end

-- Experience may come in fractions (a share of a foe); whole points bank
function Hero:gainXp(n)
    self.xpFrac = (self.xpFrac or 0) + math.max(0, n or 0)
    n = math.floor(self.xpFrac + 1e-9)
    if n <= 0 then return end
    self.xpFrac = self.xpFrac - n
    self.xpGained = self.xpGained + n
    local level = HeroLevel.fromXp(self.xpBase + self.xpGained)
    if level > self.level then
        self:setLevel(level)
        self.events[#self.events + 1] = { kind = "levelup", level = level }
    end
end

-- Experience toward the next level: into, need (need 0 at the cap)
function Hero:xpProgress()
    local _, into, need = HeroLevel.fromXp(self.xpBase + self.xpGained)
    return into, need
end

-- Gear: every point of damage the hero deals (stats come in Hero:hit)
function Hero:power()
    return self.dmgMult or 1
end

-- Hexed, slowed or bound by the champion
function Hero:marked(e)
    return (e.hexUntil and e.hexUntil > self.time) or (e.heroMarkUntil and e.heroMarkUntil > self.time) or false
end

-- Mark a foe the champion weakened, for `t` seconds
function Hero:mark(e, t)
    e.heroMarkUntil = math.max(e.heroMarkUntil or -1, self.time + (t or 0))
end

function Hero:isDown()
    return self.down > 0
end

function Hero:abilities()
    return self.data.abilities or {}
end

------------------------------------------------------------------------
-- Update
------------------------------------------------------------------------

function Hero:update(dt)
    self.time = self.time + dt
    for i = 1, 3 do
        local was = self.cooldowns[i]
        self.cooldowns[i] = math.max(0, was - dt)
        if was > 0 and self.cooldowns[i] == 0 then self.flash[i] = 1 end
    end
    self:updateVfx(dt)
    self:updateThralls(dt)
    self:updateSnares(dt)
    if self.down > 0 then
        self.down = math.max(0, self.down - dt)
        if self.down == 0 then
            self.x, self.y = self.homeX, self.homeY
            self.health = self.maxHealth
            self.lastHurt = -99
            self.events[#self.events + 1] = { kind = "rise" }
        end
        return
    end
    if self.empower then
        self.empower.t = self.empower.t - dt
        if self.empower.t <= 0 then self.empower = nil end
    end
    if self.ward then
        self.ward.t = self.ward.t - dt
        if self.ward.t <= 0 then self.ward = nil end
    end

    -- Walk toward the ordered point, through each route point in turn
    local moving = false
    local step = Hero.SPEED * (self.speedMult or 1) * dt
    while self.tx and step > 0 do
        local wx, wy = self.tx, self.ty
        if self.route and self.route[1] then wx, wy = self.route[1][1], self.route[1][2] end
        local d = dist(self.x, self.y, wx, wy)
        if d <= step then
            self.x, self.y = wx, wy
            step = step - d
            if self.route and self.route[1] then table.remove(self.route, 1) end
            if not (self.route and self.route[1]) then
                self.route, self.tx, self.ty = nil, nil, nil
            else
                moving = true
            end
        else
            local dx, dy = (wx - self.x) / d, (wy - self.y) / d
            self.x, self.y = self.x + dx * step, self.y + dy * step
            if math.abs(dx) > 0.2 then self.facing = dx > 0 and 1 or -1 end
            self:face(dx, dy)
            moving = true
            step = 0
        end
    end
    self.walk = moving and (self.walk + dt) or 0

    self:updateHold(dt, moving)
    if self.down > 0 then return end
    self:updateSwing(dt, moving)
    if self.time - self.lastHurt >= Hero.REGEN_DELAY and self.health < self.maxHealth then
        self.health = math.min(self.maxHealth, self.health + self.maxHealth * Hero.REGEN * dt)
    end

    -- Strike a held foe first, else the nearest foe in range, while standing
    self.attackTimer = self.attackTimer - dt
    if alive(self.held[1]) then
        self.target = self.held[1]
    elseif not alive(self.target) or dist(self.x, self.y, self.target.x, self.target.y) > self.attack.range then
        self.target = self:nearest(self.attack.range)
    end
    if not moving and self.target and self.attackTimer <= 0 then
        local mult, rate = 1, 1
        if self.empower then mult, rate = self.empower.damage or 1, self.empower.rate or 1 end
        local e = self.target
        self:hit(e, self.attack.damage * mult, self.strikeKind)
        if self.attack.slow and alive(e) and e.applySlowEffect then
            local amount = math.min(0.9, self.attack.slow * (1 + self.stats.support))
            local t = Stats.lengthen(self.stats, self.attack.slowTime or 1)
            local cur = e.effects and e.effects.slowed
            if not cur or cur.amount <= amount then
                e:applySlowEffect(amount, t)
                self:mark(e, t)
            end
        end
        if Hero.MELEE[self.data.strike or "slash"] then require('systems.sfx').play("sword_hit") end
        if Hero.attackSheet(self.id) then
            self:face(e.x - self.x, e.y - self.y)
            local tx, ty = self:weaponTip()
            local look = self.data.strike or "slash"
            self:addFx({ kind = "strike", look = look, x1 = tx, y1 = ty, x2 = e.x, y2 = e.y - 6,
                life = look == "slash" and 0.22 or 0.3 })
            self.swingT = 0
        else
            self:addFx({ kind = "beam", x1 = self.x, y1 = self.y - 6, x2 = e.x, y2 = e.y - 6, life = 0.16 })
        end
        self.attackTimer = self.attack.interval / rate * Stats.strikeFactor(self.stats)
        if e.x ~= self.x then self.facing = e.x > self.x and 1 or -1 end
        self:face(e.x - self.x, e.y - self.y)
    end
end

-- The swing drawn: winding up just before the next strike lands, then the
-- strike and the follow through. Quick strikers swing faster to fit.
function Hero:updateSwing(dt, moving)
    if not Hero.attackSheet(self.id) then return end
    local sw = Hero.SWING
    local rate = self.empower and self.empower.rate or 1
    local every = self.attack.interval / rate * Stats.strikeFactor(self.stats)
    self.swingScale = math.min(1, every / (sw.windup + sw.strike + sw.follow))
    if self.swingT then
        self.swingT = self.swingT + dt
        if moving or self.swingT >= (sw.strike + sw.follow) * self.swingScale then self.swingT = nil end
    end
    local e = self.target
    self.windup = not moving and not self.swingT and self.attackTimer <= sw.windup * self.swingScale
        and alive(e) and dist(self.x, self.y, e.x, e.y) <= self.attack.range
    if self.windup then self:face(e.x - self.x, e.y - self.y) end
end

-- Where the weapon ends in the strike frame, on the map
function Hero:weaponTip()
    local m = Hero.attackSheet(self.id).meta
    local tip = m.tips[Hero.FACING_ROW[self.dir] or 1]
    local s = Hero.DRAW_HEIGHT / m.figureH
    return self.x + tip[1] * s, self.y + Hero.FOOT + tip[2] * s
end

-- The attack sheet's column to draw now, or nil: standing or walking
function Hero:swingFrame()
    if self.swingT then return self.swingT < Hero.SWING.strike * (self.swingScale or 1) and 2 or 3 end
    return self.windup and 1 or nil
end

-- Turn the figure to the stronger axis of a direction
function Hero:face(dx, dy)
    if dx == 0 and dy == 0 then return end
    if math.abs(dx) >= math.abs(dy) then
        self.dir = dx > 0 and "right" or "left"
    else
        self.dir = dy > 0 and "down" or "up"
    end
end

function Hero:updateVfx(dt)
    for i = #self.vfx, 1, -1 do
        local v = self.vfx[i]
        v.age = v.age + dt
        if v.age >= v.life then table.remove(self.vfx, i) end
    end
end

-- Foes that walk into the standing hero stop and fight it
function Hero:updateHold(dt, moving)
    for i = #self.held, 1, -1 do
        local e = self.held[i]
        if moving or not alive(e) or e.engagedBy ~= self
            or dist(self.x, self.y, e.x, e.y) > Hero.CONTACT + 12 then
            if e.engagedBy == self then e.engagedBy = nil end
            table.remove(self.held, i)
        end
    end
    if moving then return end
    if #self.held < self.hold then
        for _, e in ipairs(self.game.enemies) do
            if #self.held >= self.hold then break end
            if alive(e) and e.strike and not e.flying and not e.engagedBy
                and dist(self.x, self.y, e.x, e.y) <= Hero.CONTACT then
                e.engagedBy = self
                e.strikeTimer, e.swingT = e.strike.interval * 0.5, nil
                -- it faces the hero from the side it walked in from
                e.holdDir = { -(e.dirX or 1), -(e.dirY or 0) }
                self.held[#self.held + 1] = e
            end
        end
    end
    -- Held foes spread out in front of the hero so each one shows
    local spread = { 0, 0.85, -0.85 }
    for i, e in ipairs(self.held) do
        local a = spread[(i - 1) % 3 + 1]
        local d = e.holdDir or { -1, 0 }
        local ca, sa = math.cos(a), math.sin(a)
        local gx = self.x + (d[1] * ca - d[2] * sa) * 18
        local gy = self.y + (d[1] * sa + d[2] * ca) * 18
        local dx, dy = gx - e.x, gy - e.y
        local len = math.sqrt(dx * dx + dy * dy)
        local stepLen = 50 * dt
        e.settled = len <= 0.5 -- it has its place: it stands between blows
        if len > 0.5 then
            local k = math.min(1, stepLen / len)
            e.x, e.y = e.x + dx * k, e.y + dy * k
        end
        if math.abs(self.x - e.x) > 1 then e.direction = self.x > e.x and "right" or "left" end
    end
    -- Held foes strike back, except while stunned or frozen
    for _, e in ipairs(self.held) do
        if not (e.isHeld and e:isHeld()) then
            e.strikeTimer = (e.strikeTimer or 0) - dt
            if e.strikeTimer <= 0 then
                e.strikeTimer, e.swingT = e.strike.interval, 0
                self:addFx({ kind = "clash", x = (e.x + self.x) / 2, y = (e.y + self.y) / 2 - 8, life = 0.25,
                    color = { 1, 0.45, 0.35 } })
                self:takeHit(e.strike.damage, e.strike.kind or "physical")
                if self.down > 0 then return end
            end
        end
    end
end

-- Thralls: each holds `hold` ground foes that walk into it (foes it holds
-- do not strike back) and strikes the foe it holds, or the nearest one in
-- contact, for `dps` a second (physical, through the hero's stats). They
-- fall when their time runs out.
function Hero:raiseThrall(x, y, t, hold, dps)
    self.thralls[#self.thralls + 1] = { x = x, y = y, t = t, time = t, hold = hold or 1, dps = dps or 8,
        held = {}, timer = 0.5, dir = self.facing >= 0 and "right" or "left" }
end

function Hero:updateThralls(dt)
    for k = #self.thralls, 1, -1 do
        local th = self.thralls[k]
        th.t = th.t - dt
        for i = #th.held, 1, -1 do
            local e = th.held[i]
            if th.t <= 0 or not alive(e) or e.engagedBy ~= th then
                if e.engagedBy == th then e.engagedBy = nil end
                table.remove(th.held, i)
            end
        end
        if th.t <= 0 then
            table.remove(self.thralls, k)
        else
            for _, e in ipairs(self.game.enemies) do
                if #th.held >= th.hold then break end
                if alive(e) and e.strike and not e.flying and not e.engagedBy
                    and dist(th.x, th.y, e.x, e.y) <= Hero.CONTACT then
                    e.engagedBy = th
                    th.held[#th.held + 1] = e
                end
            end
            local target = th.held[1]
            if not target then
                for _, e in ipairs(self.game.enemies) do
                    if alive(e) and not e.flying and dist(th.x, th.y, e.x, e.y) <= Hero.CONTACT + 12 then target = e; break end
                end
            end
            th.timer = th.timer - dt
            if target and th.timer <= 0 then
                th.timer = 1
                self:hit(target, th.dps, "physical")
                th.dir = target.x >= th.x and "right" or "left"
                self:addFx({ kind = "clash", x = (target.x + th.x) / 2, y = (target.y + th.y) / 2 - 8, life = 0.25,
                    color = { 0.7, 0.95, 0.75 } })
            end
        end
    end
end

-- Snares: the first `count` ground foes to cross one are bound and struck;
-- a stealthed one is seen for `track` seconds (Tracker). Gone after `time`.
function Hero:updateSnares(dt)
    for k = #self.snares, 1, -1 do
        local sn = self.snares[k]
        sn.t = sn.t - dt
        local fx = sn.fx
        for _, e in ipairs(self.game.enemies) do
            if sn.left <= 0 then break end
            if not e.dead and not e.reachedEnd and e.state ~= "dead" and not e.flying and not sn.caught[e]
                and dist(sn.x, sn.y, e.x, e.y) <= (fx.radius or 24) then
                sn.caught[e] = true
                sn.left = sn.left - 1
                if e.stealth and fx.track then
                    if e.hidden then self.game.stats.revealed = (self.game.stats.revealed or 0) + 1 end
                    e.hidden = nil
                    e.revealed = math.max(e.revealed or 0, fx.track)
                end
                e:applySlowEffect(1, fx.bind)
                self:mark(e, fx.bind)
                self:addFx({ kind = "bind", x = e.x, y = e.y, life = fx.bind, target = e })
                self:hit(e, fx.damage, fx.dmg)
            end
        end
        if sn.t <= 0 or sn.left <= 0 then table.remove(self.snares, k) end
    end
end

-- kind: "physical" or "magic"; Armor or Ward, Versatility and a Tank's
-- Block (Mastery: every 1/chance-th hit, so the share is exact) apply
function Hero:takeHit(amount, kind)
    if self.down > 0 or amount <= 0 then return end
    local st = self.stats
    if st and st.block > 0 then
        self.blockAcc = (self.blockAcc or 0) + st.block
        if self.blockAcc >= 1 then
            self.blockAcc = self.blockAcc - 1
            self.blocks = (self.blocks or 0) + 1
            return
        end
    end
    if st then amount = amount * Stats.taken(st, kind) end
    if self.ward then amount = amount * (1 - self.ward.cut) end
    self.health = self.health - amount
    self.lastHurt = self.time
    self.hurt = 1
    if self.health <= 0 then self:fall() end
end

function Hero:releaseAll()
    for _, e in ipairs(self.held) do
        if e.engagedBy == self then e.engagedBy = nil end
    end
    self.held = {}
end

function Hero:fall()
    self.health = 0
    self.down = Hero.RESPAWN
    self.falls = self.falls + 1
    self:releaseAll()
    self.route, self.tx, self.ty = nil, nil, nil
    self.empower = nil
    self.ward = nil
    self.target = nil
    self.walk = 0
    self.events[#self.events + 1] = { kind = "fall" }
end

-- Real-time glow decay (not game speed)
function Hero:updateReal(dt)
    for i = 1, 3 do self.flash[i] = math.max(0, self.flash[i] - dt * 1.5) end
    self.hurt = math.max(0, self.hurt - dt * 3)
end

function Hero:addFx(v)
    v.age = 0
    v.color = v.color or self.color
    self.vfx[#self.vfx + 1] = v
end

function Hero:moveTo(x, y, opts)
    if self.down > 0 then return end
    local map = self.game.map
    local mapW, mapH = map and map.width or 1024, map and map.height or 576
    x = math.max(Hero.RADIUS, math.min(mapW - Hero.RADIUS, x))
    y = math.max(Hero.RADIUS, math.min(mapH - Hero.RADIUS, y))
    local free = type(opts) == "table" and opts.free
    local route = not free and map and map.roads and RoadWalk.route(map, self.x, self.y, x, y)
    if route then
        local last = route[#route]
        self.route = {}
        for i = 1, #route do
            local p = route[i]
            -- skip the points the hero already stands on
            if #self.route > 0 or math.abs(p[1] - self.x) + math.abs(p[2] - self.y) > 0.5 then
                self.route[#self.route + 1] = p
            end
        end
        if #self.route == 0 then
            self.route, self.tx, self.ty = nil, nil, nil
            return
        end
        self.tx, self.ty = last[1], last[2]
    else
        self.route = nil
        self.tx, self.ty = x, y
    end
    self.target = nil
end

-- Set down at once, for a skill that ports (no walk, no road)
function Hero:place(x, y)
    self.x, self.y = x, y
    self.route, self.tx, self.ty = nil, nil, nil
end

function Hero:isMoving()
    return self.tx ~= nil
end

function Hero:contains(x, y)
    if self.down > 0 then return false end
    if Hero.sheet(self.id) then
        -- the standing figure, feet to head
        local foot = self.y + Hero.FOOT
        return math.abs(x - self.x) <= 16 and y <= foot + 4 and y >= foot - Hero.DRAW_HEIGHT - 2
    end
    return dist(x, y, self.x, self.y - 4) <= Hero.PICK_RADIUS
end

------------------------------------------------------------------------
-- Targets
------------------------------------------------------------------------

function Hero:foesWithin(radius)
    local out = {}
    for _, e in ipairs(self.game.enemies) do
        if alive(e) and dist(self.x, self.y, e.x, e.y) <= radius then out[#out + 1] = e end
    end
    return out
end

function Hero:nearest(radius, count)
    local list = self:foesWithin(radius)
    table.sort(list, function(a, b)
        return dist(self.x, self.y, a.x, a.y) < dist(self.x, self.y, b.x, b.y)
    end)
    if not count then return list[1] end
    local out = {}
    for i = 1, math.min(count, #list) do out[i] = list[i] end
    return out
end

function Hero:toughest(radius)
    local best
    for _, e in ipairs(self:foesWithin(radius)) do
        if not best or e.health > best.health then best = e end
    end
    return best
end

-- Stealthed foes not seen right now
function Hero:hiddenWithin(radius)
    local out = {}
    for _, e in ipairs(self.game.enemies) do
        if e.hidden and not e.dead and not e.reachedEnd and dist(self.x, self.y, e.x, e.y) <= radius then
            out[#out + 1] = e
        end
    end
    return out
end

function Hero:towersWithin(radius)
    local out = {}
    for _, t in ipairs(self.game.towers) do
        local cx, cy = t:getCenter()
        if not radius or dist(self.x, self.y, cx, cy) <= radius then out[#out + 1] = t end
    end
    return out
end

-- A champion's hit: gear, main stat by kind, Versatility, Crit (every
-- 1/chance-th hit, so the share is exact) and Melee Mastery up close.
-- Experience for the foe is paid when it dies (GameState, killing blow
-- and damage share).
function Hero:hit(e, amount, kind)
    if not alive(e) then return end
    kind = kind or "magic"
    local st = self.stats
    amount = amount * self:power() * Stats.dealt(st, kind)
    self.critAcc = (self.critAcc or 0) + st.crit
    if self.critAcc >= 1 then
        self.critAcc = self.critAcc - 1
        amount = amount * Stats.CRIT_MULT
        self.crits = (self.crits or 0) + 1
    end
    if st.close > 0 and dist(self.x, self.y, e.x, e.y) <= 100 then amount = amount * (1 + st.close) end
    if (st.far or 0) > 0 and dist(self.x, self.y, e.x, e.y) > 100 then amount = amount * (1 + st.far) end
    e:takeDamage(amount, kind, { hero = true, pen = st.pen, credit = 1 })
    if e.dead then
        self.kills = self.kills + 1
        e._heroKill = true
    end
end

------------------------------------------------------------------------
-- Modifiers read by the battle
------------------------------------------------------------------------

function Hero:bountyMult()
    return self.empower and self.empower.bounty or 1
end

function Hero:damageMult(e)
    if e.hexUntil and e.hexUntil > self.time then return e.hexMult or 1 end
    return 1
end

------------------------------------------------------------------------
-- Abilities
------------------------------------------------------------------------

-- What an ability would touch right now: foes, towers, lives, self.
function Hero:reach(ability)
    local foes, towers, mend, selfBuff = 0, 0, false, false
    for _, fx in ipairs(ability.effects or {}) do
        local k = fx.kind
        if k == "nova" or k == "slow" or k == "stun" or k == "burn" or k == "hex" or k == "strike" then
            foes = math.max(foes, #self:foesWithin(fx.radius or 0))
        elseif k == "smite" then
            if self:toughest(fx.range or 0) then foes = math.max(foes, 1) end
        elseif k == "rally" then
            towers = math.max(towers, #self:towersWithin(not fx.all and fx.radius or nil))
        elseif k == "mend" then
            local o = self.game.objective
            mend = mend or (self.game.lives < (self.game.maxLives or self.game.lives)) or (o ~= nil and o:hurtAlly())
        elseif k == "empower" or k == "ward" or k == "thralls" or k == "snare" then
            selfBuff = true
        elseif k == "mark" then
            if self:toughest(fx.range or 0) then foes = math.max(foes, 1) end
        elseif k == "reveal" then
            foes = math.max(foes, #self:hiddenWithin(fx.radius or 0))
        end
    end
    return foes, towers, mend, selfBuff
end

-- Why an ability cannot be cast now, or nil when it can.
function Hero:blocked(i)
    local ability = self:abilities()[i]
    if not ability then return "No ability on that key" end
    if self.down > 0 then
        return self.name .. " has fallen: back in " .. math.ceil(self.down) .. "s"
    end
    if self.cooldowns[i] > 0 then
        return ability.name .. " is ready in " .. math.ceil(self.cooldowns[i]) .. "s"
    end
    local foes, towers, mend, selfBuff = self:reach(ability)
    if foes > 0 or towers > 0 or mend then return nil end
    if selfBuff then
        if #self.game.enemies == 0 then return "No foes on the field" end
        return nil
    end
    -- Explain what was missing
    local wantsFoes, wantsTowers, wantsMend = false, false, false
    for _, fx in ipairs(ability.effects or {}) do
        if fx.kind == "rally" then wantsTowers = true
        elseif fx.kind == "mend" then wantsMend = true
        else wantsFoes = true end
    end
    if wantsFoes then return "No foes in reach of " .. ability.name end
    if wantsTowers then return "No towers in reach of " .. ability.name end
    if wantsMend then return "Lives are already full" end
    return "Nothing to do"
end

function Hero:cast(i)
    local why = self:blocked(i)
    if why then return false, why end
    local ability = self:abilities()[i]
    local game = self.game
    local notes = {}
    for _, fx in ipairs(ability.effects) do
        local k = fx.kind
        if k == "nova" then
            local raised = 0
            for _, e in ipairs(self:foesWithin(fx.radius)) do
                self:hit(e, fx.damage, fx.dmg)
                -- Open Graves: a foe it fells rises as a thrall
                if fx.raise and e.dead and raised < (fx.raise.max or 99) and not e.flying then
                    raised = raised + 1
                    self:raiseThrall(e.x, e.y, fx.raise.time, 1, fx.raise.dps)
                end
            end
            if raised > 0 then notes[#notes + 1] = raised .. (raised == 1 and " thrall rises" or " thralls rise") end
            self:addFx({ kind = "ring", x = self.x, y = self.y, r = fx.radius, life = 0.55 })
        elseif k == "strike" then
            local gold = 0
            for _, e in ipairs(self:nearest(fx.radius, fx.count or 99)) do
                self:addFx({ kind = "beam", x1 = self.x, y1 = self.y - 6, x2 = e.x, y2 = e.y - 6, life = 0.35, wide = true })
                self:hit(e, fx.damage, fx.dmg)
                if fx.gold then
                    gold = gold + fx.gold
                    game.fx:bounty(e.x, e.y - 10, fx.gold)
                end
            end
            if gold > 0 then
                game.resources = game.resources + gold
                game.stats.bounty = game.stats.bounty + gold
                game.stats.waveBounty = game.stats.waveBounty + gold
            end
        elseif k == "smite" then
            local e = self:toughest(fx.range)
            if e then
                self:addFx({ kind = "smite", x = e.x, y = e.y, life = 0.6 })
                local ex, ey = e.x, e.y
                self:hit(e, fx.damage, fx.dmg)
                if fx.stun and alive(e) then e:applySlowEffect(1, fx.stun); self:mark(e, fx.stun) end
                -- Sunfall: the blast around the struck foe
                if fx.splash then
                    for _, o in ipairs(self:foesWithin(9999)) do
                        if o ~= e and dist(ex, ey, o.x, o.y) <= (fx.splashRadius or 90) then self:hit(o, fx.splash, fx.dmg) end
                    end
                    self:addFx({ kind = "ring", x = ex, y = ey, r = fx.splashRadius or 90, life = 0.5 })
                end
            end
        elseif k == "slow" then
            local amount = math.min(0.9, fx.amount * (1 + self.stats.support))
            local t = Stats.lengthen(self.stats, fx.time)
            for _, e in ipairs(self:foesWithin(fx.radius)) do
                local cur = e.effects and e.effects.slowed
                if not cur or cur.amount <= amount then e:applySlowEffect(amount, t) end
                self:mark(e, t)
            end
            self:addFx({ kind = "ring", x = self.x, y = self.y, r = fx.radius, life = 0.7, soft = true, color = { 0.6, 0.78, 1 } })
        elseif k == "stun" then
            local list = fx.count and self:nearest(fx.radius, fx.count) or self:foesWithin(fx.radius)
            for _, e in ipairs(list) do
                e:applySlowEffect(1, fx.time)
                self:mark(e, fx.time)
                self:addFx({ kind = "bind", x = e.x, y = e.y, life = fx.time, target = e })
            end
        elseif k == "burn" then
            for _, e in ipairs(self:foesWithin(fx.radius)) do
                e:applyDotEffect(fx.dps * self:power() * Stats.dealt(self.stats, fx.dmg or "magic") * 0.5, fx.time, 0.5, 1)
            end
            self:addFx({ kind = "ring", x = self.x, y = self.y, r = fx.radius, life = 0.7, soft = true, color = { 1, 0.55, 0.25 } })
        elseif k == "hex" then
            local mult, t = Stats.boost(self.stats, fx.mult), Stats.lengthen(self.stats, fx.time)
            for _, e in ipairs(self:foesWithin(fx.radius)) do
                e.hexMult = math.max(e.hexUntil and e.hexUntil > self.time and e.hexMult or 1, mult)
                e.hexUntil = self.time + t
            end
            self:addFx({ kind = "ring", x = self.x, y = self.y, r = fx.radius, life = 0.7, soft = true, color = { 0.78, 0.5, 1 } })
        elseif k == "rally" then
            for _, t in ipairs(self:towersWithin(not fx.all and fx.radius or nil)) do
                t.buffs = t.buffs or {}
                t.buffs.hero = { damageMod = fx.damage and Stats.boost(self.stats, fx.damage),
                    attackSpeedMod = fx.rate and Stats.boost(self.stats, fx.rate),
                    duration = Stats.lengthen(self.stats, fx.time), hero = true }
            end
            if fx.all then
                notes[#notes + 1] = "every tower rallied"
            else
                self:addFx({ kind = "ring", x = self.x, y = self.y, r = fx.radius, life = 0.8, soft = true })
            end
        elseif k == "empower" then
            self.empower = { damage = fx.damage, rate = fx.rate, bounty = fx.bounty, t = fx.time, time = fx.time }
            self.attackTimer = 0
        elseif k == "snare" then
            self.snares[#self.snares + 1] = { x = self.x, y = self.y, t = fx.time, time = fx.time, left = fx.count,
                fx = fx, caught = {} }
        elseif k == "mark" then
            local e = self:toughest(fx.range)
            if e then
                local mult, t = Stats.boost(self.stats, fx.mult), Stats.lengthen(self.stats, fx.time)
                e.hexMult = math.max(e.hexUntil and e.hexUntil > self.time and e.hexMult or 1, mult)
                e.hexUntil = self.time + t
                self:addFx({ kind = "smite", x = e.x, y = e.y, life = 0.5, color = { 0.62, 0.9, 0.5 } })
            end
        elseif k == "ward" then
            self.ward = { cut = fx.cut, t = fx.time, time = fx.time }
            self:addFx({ kind = "ring", x = self.x, y = self.y, r = 30, life = 0.6, soft = true, color = { 0.9, 0.88, 0.78 } })
        elseif k == "thralls" then
            for n = 1, fx.count or 1 do
                local side = (n % 2 == 1) and -1 or 1
                self:raiseThrall(self.x + side * 16 * math.ceil(n / 2), self.y + 4, fx.time, fx.hold, fx.dps)
            end
            notes[#notes + 1] = (fx.count or 1) .. ((fx.count or 1) == 1 and " thrall rises" or " thralls rise")
        elseif k == "reveal" then
            local n = 0
            for _, e in ipairs(self.game.enemies) do
                if e.stealth and not e.dead and not e.reachedEnd and dist(self.x, self.y, e.x, e.y) <= fx.radius then
                    if e.hidden then n = n + 1 end
                    e.hidden = nil
                    e.revealed = math.max(e.revealed or 0, fx.time)
                end
            end
            if n > 0 then notes[#notes + 1] = n .. " revealed" end
            self:addFx({ kind = "ring", x = self.x, y = self.y, r = fx.radius, life = 0.8, soft = true, color = { 1, 0.95, 0.7 } })
        elseif k == "mend" then
            local before = game.lives
            -- Healing (INT, Healer Mastery) mends fractions that add up
            self.mendFrac = (self.mendFrac or 0) + fx.lives * self.stats.heal
            local whole = math.floor(self.mendFrac + 1e-9)
            self.mendFrac = self.mendFrac - whole
            game.lives = math.min(game.maxLives or game.lives, game.lives + whole)
            local got = game.lives - before
            if got > 0 then
                notes[#notes + 1] = "+" .. got .. (got == 1 and " life" or " lives")
            end
            -- the bonus objective's ally is mended with the keep
            if game.objective and game.objective:mend(fx.lives * self.stats.heal) > 0 then
                notes[#notes + 1] = "wardkeeper healed"
            end
        end
    end
    self.cooldowns[i] = (ability.cooldown or 10) * (self.cdMult or 1) * Stats.cooldownFactor(self.stats)
    self.flash[i] = 1
    if Hero.attackSheet(self.id) then self.swingT = 0 end   -- a cast reuses the swing on the map
    self.casts = self.casts + 1
    return true, #notes > 0 and (ability.name .. ": " .. table.concat(notes, ", ")) or nil
end

------------------------------------------------------------------------
-- Drawing (world space; 1 unit = 1 map pixel)
------------------------------------------------------------------------

local function dashedCircle(cx, cy, r, dash, gap, phase)
    local c = 2 * math.pi * r
    local n = math.max(6, math.floor(c / (dash + gap)))
    local step = 2 * math.pi / n
    local frac = dash / (dash + gap)
    for k = 0, n - 1 do
        local a0 = k * step + (phase or 0)
        love.graphics.arc("line", "open", cx, cy, r, a0, a0 + step * frac, 6)
    end
end

-- Range ring, move order and selection ring: drawn under everything
function Hero:drawGround(selected, hover, clock)
    if self.down > 0 then return end
    local c = self.color
    if selected or hover then
        local a = selected and 1 or 0.55
        love.graphics.setColor(c[1], c[2], c[3], 0.08 * a)
        love.graphics.circle("fill", self.x, self.y, self.attack.range, 64)
        love.graphics.setColor(c[1], c[2], c[3], 0.55 * a)
        love.graphics.setLineWidth(1.5)
        dashedCircle(self.x, self.y, self.attack.range, 8, 6, (clock or 0) * 0.15)
        love.graphics.setLineWidth(1)
    end
    if self.tx then
        love.graphics.setColor(c[1], c[2], c[3], 0.5)
        love.graphics.setLineWidth(1.5)
        local pts = { self.x, self.y }
        for _, p in ipairs(self.route or {}) do pts[#pts + 1] = p[1]; pts[#pts + 1] = p[2] end
        if not self.route then pts[3], pts[4] = self.tx, self.ty end
        if #pts >= 4 then love.graphics.line(pts) end
        love.graphics.ellipse("line", self.tx, self.ty, 9, 4.5, 20)
        love.graphics.setLineWidth(1)
    end
    -- Buffed towers glow while a rally lasts
    for _, t in ipairs(self.game.towers) do
        local b = t.buffs and t.buffs.hero
        if b and b.duration > 0 then
            local cx, cy = t:getCenter()
            local pulse = 0.5 + 0.5 * math.sin((clock or 0) * 4)
            love.graphics.setColor(c[1], c[2], c[3], 0.18 + 0.12 * pulse)
            love.graphics.ellipse("fill", cx, cy + 4, 20, 10, 28)
            love.graphics.setColor(c[1], c[2], c[3], 0.6)
            love.graphics.ellipse("line", cx, cy + 4, 20, 10, 28)
        end
    end
end

-- Fallen: a dim marker where the hero will return, with the time left
function Hero:drawDown()
    local x, y, r = self.homeX, self.homeY - 6, Hero.RADIUS
    local c = self.color
    love.graphics.setColor(0, 0, 0, 0.3)
    love.graphics.ellipse("fill", self.homeX, self.homeY + 9, r * 0.95, r * 0.42, 24)
    love.graphics.setColor(0.1, 0.07, 0.05, 0.75)
    love.graphics.circle("fill", x, y, r + 3, 32)
    love.graphics.setColor(c[1], c[2], c[3], 0.35)
    love.graphics.setLineWidth(2)
    love.graphics.circle("line", x, y, r + 1, 32)
    local frac = 1 - self.down / Hero.RESPAWN
    love.graphics.setColor(c[1], c[2], c[3], 0.95)
    love.graphics.setLineWidth(3)
    love.graphics.arc("line", "open", x, y, r + 1, -math.pi / 2, -math.pi / 2 + frac * 2 * math.pi, 32)
    love.graphics.setLineWidth(1)
    local f = Theme.font("medium", 15)
    love.graphics.setFont(f)
    local txt = tostring(math.ceil(self.down))
    love.graphics.setColor(0, 0, 0, 0.8)
    love.graphics.print(txt, math.floor(x - f:getWidth(txt) / 2 + 1), math.floor(y - f:getHeight() / 2 + 1))
    love.graphics.setColor(1, 0.95, 0.8, 1)
    love.graphics.print(txt, math.floor(x - f:getWidth(txt) / 2), math.floor(y - f:getHeight() / 2))
    love.graphics.setColor(1, 1, 1, 1)
end

-- Health bar and level badge over the token (or at barY over the figure)
function Hero:drawBar(x, y, barY)
    local r = Hero.RADIUS
    local w, h = 34, 5
    local bx, by = x - w / 2 + 4, barY or (y - r - 22)
    love.graphics.setColor(0.08, 0.05, 0.03, 0.85)
    love.graphics.rectangle("fill", bx - 1, by - 1, w + 2, h + 2, 2, 2)
    local frac = math.max(0, math.min(1, self.health / self.maxHealth))
    local col = Theme.cv(frac > 0.6 and "healthy" or frac > 0.3 and "hurt" or "critical")
    love.graphics.setColor(col[1], col[2], col[3], 1)
    love.graphics.rectangle("fill", bx, by, w * frac, h, 2, 2)
    -- level badge on the left end of the bar
    local lx, ly = bx - 7, by + h / 2
    love.graphics.setColor(0.1, 0.07, 0.05, 1)
    love.graphics.circle("fill", lx, ly, 7.5, 20)
    Theme.setColor(Theme.colors.goldLight)
    love.graphics.setLineWidth(1.2)
    love.graphics.circle("line", lx, ly, 7.5, 20)
    love.graphics.setLineWidth(1)
    local f = Theme.font("medium", 11)   -- Cinzel digits read as letters
    love.graphics.setFont(f)
    local txt = tostring(self.level)
    love.graphics.print(txt, math.floor(lx - f:getWidth(txt) / 2 + 0.5), math.floor(ly - f:getHeight() / 2 + 0.5))
end

function Hero:draw(selected, clock)
    if self.down > 0 then return self:drawDown() end
    local sheet = Hero.sheet(self.id)
    if sheet then return self:drawFigure(sheet, selected, clock) end
    local r = Hero.RADIUS
    local bob = self.walk > 0 and math.abs(math.sin(self.walk * 9)) * 3 or math.sin((clock or 0) * 2) * 0.8
    local x, y = self.x, self.y - 6 - bob
    local c = self.color

    -- Ground shadow and selection ring
    love.graphics.setColor(0, 0, 0, 0.35)
    love.graphics.ellipse("fill", self.x, self.y + 9, r * 0.95, r * 0.42, 24)
    if selected then
        Theme.setColor(Theme.colors.goldLight)
        love.graphics.setLineWidth(2)
        love.graphics.ellipse("line", self.x, self.y + 9, r + 5, (r + 5) * 0.45, 32)
        love.graphics.setLineWidth(1)
    end

    -- Empowered aura
    if self.empower then
        local k = 0.5 + 0.5 * math.sin((clock or 0) * 8)
        love.graphics.setColor(c[1], c[2], c[3], 0.25 + 0.2 * k)
        love.graphics.circle("fill", x, y, r + 6 + k * 2, 32)
    end

    -- Portrait medallion
    love.graphics.setColor(0.1, 0.07, 0.05, 1)
    love.graphics.circle("fill", x, y, r + 3, 32)
    love.graphics.setColor(c[1], c[2], c[3], 1)
    love.graphics.circle("fill", x, y, r + 2, 32)
    local img = Theme.image(FactionArt.portrait(self.data))
    if img then
        Theme.withMask(function()
            love.graphics.circle("fill", x, y, r, 32)
        end, function()
            Theme.drawCover(img, x - r, y - r, 2 * r, 2 * r, 0.5, 0.1)
        end)
    else
        -- no portrait yet: the champion's initial on the token
        love.graphics.setColor(0.25, 0.18, 0.12, 1)
        love.graphics.circle("fill", x, y, r, 32)
        local f = Theme.font("caps", math.floor(r * 1.1))
        love.graphics.setColor(c[1], c[2], c[3], 1)
        Theme.print((self.data.name or "?"):sub(1, 1), x, y - f:getHeight() / 2, f, "center")
    end
    if self.hurt > 0 then
        love.graphics.setColor(1, 0.25, 0.2, 0.45 * self.hurt)
        love.graphics.circle("fill", x, y, r, 32)
    end
    love.graphics.setColor(1, 0.95, 0.8, 0.9)
    love.graphics.setLineWidth(1)
    love.graphics.circle("line", x, y, r, 32)
    -- little pennant on the faction side so the token reads as a unit
    love.graphics.setColor(c[1], c[2], c[3], 1)
    local px = x + self.facing * (r - 2)
    love.graphics.polygon("fill", px, y - r - 9, px + self.facing * 9, y - r - 5, px, y - r - 1)
    love.graphics.setColor(0.2, 0.14, 0.1, 1)
    love.graphics.setLineWidth(1.5)
    love.graphics.line(px, y - r - 10, px, y - r + 3)
    love.graphics.setLineWidth(1)
    self:drawBar(x, y)
    love.graphics.setColor(1, 1, 1, 1)
end

-- The walking figure from the champion's walk sheet
function Hero:drawFigure(sheet, selected, clock)
    local meta = sheet.meta
    local h = Hero.DRAW_HEIGHT
    local s = h / meta.figureH
    local fx, fy = self.x, self.y + Hero.FOOT
    local c = self.color

    love.graphics.setColor(0, 0, 0, 0.32)
    love.graphics.ellipse("fill", fx + 2, fy, h * 0.3, h * 0.1, 24)
    if selected then
        Theme.setColor(Theme.colors.goldLight)
        love.graphics.setLineWidth(2)
        love.graphics.ellipse("line", fx, fy, h * 0.42, h * 0.17, 32)
        love.graphics.setLineWidth(1)
    end
    -- Empowered: a pulsing ring of the champion's color at the feet
    if self.empower then
        local k = 0.5 + 0.5 * math.sin((clock or 0) * 8)
        love.graphics.setColor(c[1], c[2], c[3], 0.3 + 0.25 * k)
        love.graphics.ellipse("fill", fx, fy, h * 0.36 + k * 2, h * 0.14 + k, 32)
    end

    local row = Hero.FACING_ROW[self.dir] or 1
    local col = 2
    if self.walk > 0 then
        local step = math.floor(self.walk / Hero.FRAME_TIME) % #Hero.WALK_CYCLE
        col = Hero.WALK_CYCLE[step + 1]
    end
    local hurt = self.hurt or 0
    love.graphics.setColor(1, 1 - 0.55 * hurt, 1 - 0.55 * hurt, 1)
    local swing = self.walk <= 0 and self:swingFrame()
    local img, pic, m = sheet.image, sheet.quads[row][col], meta
    if swing then
        local attack = Hero.attackSheet(self.id)
        img, pic, m = attack.image, attack.quads[row][swing], attack.meta
    end
    love.graphics.draw(img, pic, fx, fy, 0, h / m.figureH, h / m.figureH, m.footX, m.footY)
    local top = fy - (meta.footY - (meta.topY or 0)) * s
    self:drawBar(self.x, self.y, top - 9)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Thralls: the skeleton foe's figure, pale green and fading as time runs out
function Hero:drawThralls()
    -- snares first: a ring of teeth on the road
    for _, sn in ipairs(self.snares) do
        local a = math.min(1, sn.t / 0.6)
        local r = (sn.fx.radius or 24) * 0.7
        love.graphics.setColor(0.25, 0.18, 0.1, 0.55 * a)
        love.graphics.circle("fill", sn.x, sn.y + 4, r, 24)
        love.graphics.setColor(0.85, 0.78, 0.6, 0.9 * a)
        love.graphics.setLineWidth(2)
        love.graphics.circle("line", sn.x, sn.y + 4, r, 24)
        for k = 0, 7 do
            local ang = k * math.pi / 4
            love.graphics.line(sn.x + math.cos(ang) * r, sn.y + 4 + math.sin(ang) * r * 0.6,
                sn.x + math.cos(ang) * r * 0.55, sn.y + 4 + math.sin(ang) * r * 0.35)
        end
        love.graphics.setLineWidth(1)
    end
    if #self.thralls == 0 then love.graphics.setColor(1, 1, 1, 1); return end
    local Fx = require 'systems.battle_fx'
    for _, th in ipairs(self.thralls) do
        local a = math.min(1, th.t / 0.6) * 0.85
        love.graphics.setColor(0.45, 0.95, 0.6, 0.22 * a)
        love.graphics.ellipse("fill", th.x, th.y + 10, 15, 6)
        Fx.drawEnemy({ type = "skeleton", x = th.x, y = th.y, direction = th.dir, animTime = 0,
            health = 1, maxHealth = 1, width = 24, height = 24 }, { bare = true, alpha = a, scale = 0.85, frame = 1 })
        love.graphics.setColor(0.6, 1, 0.7, 0.35 * a)
        love.graphics.setLineWidth(1.5)
        love.graphics.ellipse("line", th.x, th.y + 10, 13, 5)
        love.graphics.setLineWidth(1)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function Hero:drawEffects()
    self:drawThralls()
    for _, v in ipairs(self.vfx) do
        local t = v.age / v.life
        local c = v.color
        if v.kind == "ring" then
            local rr = v.soft and v.r or v.r * (0.35 + 0.65 * t)
            local a = 1 - t
            love.graphics.setColor(c[1], c[2], c[3], (v.soft and 0.14 or 0.2) * a)
            love.graphics.circle("fill", v.x, v.y, rr, 64)
            love.graphics.setColor(c[1], c[2], c[3], 0.85 * a)
            love.graphics.setLineWidth(v.soft and 2 or 3)
            love.graphics.circle("line", v.x, v.y, v.soft and v.r * (0.9 + 0.1 * t) or rr, 64)
            love.graphics.setLineWidth(1)
        elseif v.kind == "strike" then
            require('systems.battle_fx').strike(v.look, v.x1, v.y1, v.x2, v.y2, 20, t, c)
        elseif v.kind == "beam" then
            local a = 1 - t
            love.graphics.setColor(c[1], c[2], c[3], 0.35 * a)
            love.graphics.setLineWidth(v.wide and 6 or 4)
            love.graphics.line(v.x1, v.y1, v.x2, v.y2)
            love.graphics.setColor(1, 1, 0.95, 0.9 * a)
            love.graphics.setLineWidth(v.wide and 2 or 1.5)
            love.graphics.line(v.x1, v.y1, v.x2, v.y2)
            love.graphics.setLineWidth(1)
        elseif v.kind == "smite" then
            local a = 1 - t
            love.graphics.setColor(c[1], c[2], c[3], 0.5 * a)
            love.graphics.rectangle("fill", v.x - 6, v.y - 140, 12, 140)
            love.graphics.setColor(1, 1, 0.95, 0.9 * a)
            love.graphics.rectangle("fill", v.x - 2, v.y - 140, 4, 140)
            love.graphics.setColor(c[1], c[2], c[3], 0.6 * a)
            love.graphics.setLineWidth(3)
            love.graphics.circle("line", v.x, v.y, 10 + 30 * t, 32)
            love.graphics.setLineWidth(1)
        elseif v.kind == "clash" then
            local a = 1 - t
            local rr = 4 + 8 * t
            love.graphics.setColor(c[1], c[2], c[3], 0.9 * a)
            love.graphics.setLineWidth(2)
            for k = 0, 3 do
                local ang = k * math.pi / 2 + math.pi / 4
                love.graphics.line(v.x + math.cos(ang) * rr * 0.4, v.y + math.sin(ang) * rr * 0.4,
                    v.x + math.cos(ang) * rr, v.y + math.sin(ang) * rr)
            end
            love.graphics.setLineWidth(1)
        elseif v.kind == "bind" then
            local e = v.target
            if e and not e.dead then
                local a = math.min(1, (v.life - v.age) * 2)
                love.graphics.setColor(0.55, 0.35, 0.9, 0.8 * a)
                love.graphics.setLineWidth(2)
                love.graphics.ellipse("line", e.x, e.y + 8, 14, 6, 20)
                love.graphics.ellipse("line", e.x, e.y + 4, 11, 5, 20)
                love.graphics.setLineWidth(1)
            end
        end
    end
    -- Hexed foes: a violet sigil at their feet
    for _, e in ipairs(self.game.enemies) do
        if alive(e) and e.hexUntil and e.hexUntil > self.time then
            love.graphics.setColor(0.78, 0.5, 1, 0.55)
            love.graphics.setLineWidth(1.5)
            dashedCircle(e.x, e.y + 8, 13, 4, 3, self.time * 2)
            love.graphics.setLineWidth(1)
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

return Hero
