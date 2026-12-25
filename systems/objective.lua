-- A battle's role bonus objective (data/objectives.lua has the tasks and the
-- maps). game.objective is one of these, or nil on a map without one.
--
--   Objective.new(game)          the level's objective, or nil
--   o:update(dt)                 game time
--   o:waveStarted()              marks the foe of its wave in the queue
--   o:killed(foe) / o:leaked(foe)
--   o:mend(lives)                a champion's mend also heals the ally
--   o:earned(victory)            true when the battle pays the bonus
--   o:status()                   text, share (0 to 1), state ("open",
--                                "done", "lost") for the HUD line
--   o:snapshot() / o:restore(s)  kept by mid-battle saves
--
-- Nothing here slows, stops or hurts a foe: the battle itself plays the same.

local Objectives = require 'data.objectives'
local Levels = require 'data.levels'
local Theme = require 'systems.theme'
local Fx = require 'systems.battle_fx'

local Objective = {}
Objective.__index = Objective

-- First drafts (mine)
Objective.GATE_REACH = 44      -- world px of road each side of the gate
Objective.UNHELD = 0.25        -- clock speed while the champion holds nobody at the gate
Objective.ALLY_REACH = 40      -- foes strike the ally from this close
Objective.MEND = 0.1           -- share of the ally's health per life mended
Objective.TEND = 0.02          -- share per second from a Healer or Bard ...
Objective.TEND_REACH = 96      -- ... standing this close
Objective.ALLY_HEIGHT = 44     -- drawn height, world px

function Objective.new(game)
    local data = Objectives.get(game.levelId)
    if not data then return nil end
    local self = setmetatable({ game = game, data = data, kind = data.kind }, Objective)
    self.state = "open"
    if data.at then
        self.road = game.map.roads[data.road or 1]
        self.left = data.at * Levels.UNIT
        local x, y, nx, ny, dx, dy = self.road:pointAt(self.road:length() - self.left)
        self.x, self.y, self.dx, self.dy = x, y, dx, dy
        if self.kind == "ally" then
            -- on the road's edge, where no tower can stand
            local off = (data.side or 1) * ((game.level.roadWidth or Levels.ROAD_WIDTH) / 2 + 2)
            self.x, self.y = x + nx * off, y + ny * off
            self.health, self.maxHealth, self.faded = data.health, data.health, 0
        else
            self.nx, self.ny, self.clock = nx, ny, 0
        end
    end
    return self
end

function Objective:finish(state, text)
    if self.state ~= "open" then return end
    self.state = state
    if state == "done" then require('systems.sfx').play("select") end
    self.game:showError(text, state == "done" and "gold" or "error").timer = 5
end

local function walking(e)
    return not e.dead and not e.reachedEnd and e.state == "walking"
end

function Objective:update(dt)
    if self.kind == "ally" then
        self:updateAlly(dt)
    elseif self.kind == "gate" and self.state == "open" then
        self:updateGate(dt)
    end
end

function Objective:updateGate(dt)
    self.rate = 0
    if self.game.wave < self.data.wave or not self.game.waveInProgress then return end
    local hero, held = self.game.hero, false
    for _, e in ipairs(self.game.enemies) do
        if walking(e) and not e.flying and not e.pastGate then
            local left = e:remaining()
            if left < self.left - Objective.GATE_REACH then
                e.pastGate, self.breached = true, true
            elseif left <= self.left + Objective.GATE_REACH and hero and e.engagedBy == hero then
                held = true
            end
        end
    end
    self.rate = held and 1 or (self.breached and 0 or Objective.UNHELD)
    self.clock = self.clock + self.rate * dt
    if self.clock >= self.data.seconds then
        self.clock, self.heldAt = self.data.seconds, self.game.wave
        self:finish("done", "The gate held: a bonus star with the victory")
    end
end

function Objective:updateAlly(dt)
    if self.state == "lost" then
        self.faded = math.min(1, self.faded + dt)
        for _, e in ipairs(self.game.enemies) do e.atAlly = nil end
        return
    end
    -- A Healer or Bard standing near tends them
    local hero = self.game.hero
    local class = hero and hero.data.class
    self.tended = false
    if hero and not hero:isDown() and (class == "healer" or class == "bard")
        and (hero.x - self.x) ^ 2 + (hero.y - self.y) ^ 2 <= Objective.TEND_REACH ^ 2 then
        self.tended = self.health < self.maxHealth
        self:heal(Objective.TEND * hero.stats.heal * dt)
    end
    -- Foes that strike do so in passing; the champion's holding one spares them
    for _, e in ipairs(self.game.enemies) do
        local near = walking(e) and e.strike and not e.flying and not e.hidden and not e.engagedBy and not e.sapping
            and (e.x - self.x) ^ 2 + (e.y - self.y) ^ 2 <= Objective.ALLY_REACH ^ 2
        if near and not e.atAlly then
            e.atAlly, e.strikeTimer, e.swingT = true, e.strike.interval * 0.5, nil
        elseif not near then
            e.atAlly = nil
        end
        if e.atAlly and not e:isHeld() then
            e.strikeTimer = e.strikeTimer - dt
            if e.strikeTimer <= 0 then
                e.strikeTimer, e.swingT = e.strike.interval, 0
                self.health = math.max(0, self.health - e.strike.damage)
                self.taken = (self.taken or 0) + e.strike.damage
                self.hurt = self.game.clock
                if self.health <= 0 then
                    self:finish("lost", "The wardkeeper has fallen: no bonus star")
                    return
                end
            end
        end
    end
end

function Objective:heal(share)
    if self.kind ~= "ally" or self.state == "lost" then return 0 end
    local was = self.health
    self.health = math.min(self.maxHealth, self.health + share * self.maxHealth)
    return self.health - was
end

function Objective:hurtAlly()
    return self.kind == "ally" and self.state ~= "lost" and self.health < self.maxHealth
end

function Objective:mend(lives)
    return self:heal(lives * Objective.MEND)
end

function Objective:waveStarted()
    self.breached = nil
    if self.kind ~= "mark" or self.game.wave ~= self.data.wave then return end
    for _, q in ipairs(self.game.waveEnemies) do
        if q.t == self.data.foe then q.mark = true; return end
    end
end

function Objective:killed(e)
    if not e.marked then return end
    self.killedAt = e.distance / e.road:length() -- how far it got (tests)
    self:finish("done", "The marked foe is slain: a bonus star with the victory")
end

function Objective:leaked(e)
    if e.marked then self:finish("lost", "The marked foe reached the keep: no bonus star") end
end

function Objective:earned(victory)
    if not victory then return false end
    if self.kind == "ally" then return self.state ~= "lost" end
    return self.state == "done"
end

function Objective:markedFoe()
    for _, e in ipairs(self.game.enemies) do if e.marked and not e.dead then return e end end
end

function Objective:status()
    if self.kind == "ally" then
        if self.state == "lost" then return "The wardkeeper has fallen", 0, "lost" end
        return "Keep the wardkeeper alive", self.health / self.maxHealth, "open"
    elseif self.kind == "gate" then
        if self.state == "done" then return "The gate held", 1, "done" end
        if self.game.wave < self.data.wave then return Objectives.text(self.game.levelId), 0, "open" end
        return ("Hold the gate: %d of %d s"):format(math.floor(self.clock), self.data.seconds),
            self.clock / self.data.seconds, "open"
    end
    if self.state == "done" then return "The marked foe is slain", 1, "done" end
    if self.state == "lost" then return "The marked foe got through", 0, "lost" end
    local e = self:markedFoe()
    if e then return "Slay the marked " .. require('systems.enemy').types[self.data.foe].name, 1 - e.health / e.maxHealth, "open" end
    return Objectives.text(self.game.levelId), 0, "open"
end

------------------------------------------------------------------------
-- Mid-battle saves (systems/battle_save.lua; the mark is on the foe)
------------------------------------------------------------------------

function Objective:snapshot()
    return { state = self.state, clock = self.clock, health = self.health, breached = self.breached }
end

function Objective:restore(s)
    if type(s) ~= "table" then return end
    self.state = s.state or self.state
    if self.clock then self.clock, self.breached = tonumber(s.clock) or 0, s.breached end
    if self.health then
        self.health = math.min(self.maxHealth, tonumber(s.health) or self.maxHealth)
        self.faded = self.state == "lost" and 1 or 0
    end
end

------------------------------------------------------------------------
-- Drawing, on the map
------------------------------------------------------------------------

local GOLD, DONE = { 0.98, 0.84, 0.45 }, { 0.62, 0.92, 0.6 }

local function pole(x, y, color)
    love.graphics.setColor(0.2, 0.13, 0.07, 1)
    love.graphics.setLineWidth(3)
    love.graphics.line(x, y, x, y - 34)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(0.12, 0.07, 0.03, 1)
    love.graphics.polygon("fill", x + 1, y - 35, x + 18, y - 29, x + 1, y - 21)
    love.graphics.setColor(color[1], color[2], color[3], 1)
    love.graphics.polygon("fill", x + 1.5, y - 33.5, x + 15.5, y - 29, x + 1.5, y - 22.5)
end

-- Under the figures: the gate's line and its two banners, or the name tag at
-- the wardkeeper's feet (foes walk over it)
function Objective:drawGround()
    if self.kind == "ally" and self.state ~= "lost" then
        Fx.tag("WARDKEEPER", self.x, self.y + 17, Theme.hex("#BFE2FF"))
    end
    if self.kind ~= "gate" then return end
    local color = self.state == "done" and DONE or GOLD
    local w = (self.game.level.roadWidth or Levels.ROAD_WIDTH) / 2 + 2
    local ax, ay, bx, by = self.x + self.nx * w, self.y + self.ny * w, self.x - self.nx * w, self.y - self.ny * w
    local busy = (self.rate or 0) == 1 and self.state == "open"
    -- the stretch of road that counts
    love.graphics.setColor(color[1], color[2], color[3], busy and 0.2 or 0.1)
    local r = Objective.GATE_REACH
    love.graphics.polygon("fill", ax + self.dx * r, ay + self.dy * r, bx + self.dx * r, by + self.dy * r,
        bx - self.dx * r, by - self.dy * r, ax - self.dx * r, ay - self.dy * r)
    love.graphics.setColor(color[1], color[2], color[3], 0.8)
    love.graphics.setLineWidth(2)
    love.graphics.line(ax, ay, bx, by)
    love.graphics.setLineWidth(1)
    -- the farther pole first
    if ay > by then ax, ay, bx, by = bx, by, ax, ay end
    pole(ax, ay, color)
    pole(bx, by, color)
    love.graphics.setColor(1, 1, 1, 1)
end

-- With the figures: the wardkeeper (the game sorts by self.y)
local sheet
local function allySheet()
    if not sheet then
        local meta = love.filesystem.load("sprites/allies/wardkeeper.lua")()
        local img = love.graphics.newImage("sprites/allies/wardkeeper.png", { mipmaps = true })
        img:setFilter("linear", "linear")
        img:setMipmapFilter("linear")
        local iw, ih = img:getDimensions()
        sheet = { image = img, meta = meta, quads = {} }
        for r = 1, meta.rows do
            sheet.quads[r] = love.graphics.newQuad(meta.frameW, (r - 1) * meta.frameH, meta.frameW, meta.frameH, iw, ih)
        end
    end
    return sheet
end

function Objective:drawAlly()
    local a = 1 - self.faded
    if a <= 0 then return end
    local sh = allySheet()
    local s = Objective.ALLY_HEIGHT / sh.meta.figureH
    local foot = self.y + 8
    love.graphics.setColor(0, 0, 0, 0.35 * a)
    love.graphics.ellipse("fill", self.x, foot, 13, 5)
    love.graphics.setColor(0.6, 0.85, 1, 0.75 * a)
    love.graphics.setLineWidth(1.5)
    love.graphics.ellipse("line", self.x, foot, 16, 6.5)
    love.graphics.setLineWidth(1)
    -- facing the foes as they come
    local dx, dy = -self.dx, -self.dy
    local row = math.abs(dx) >= math.abs(dy) and (dx > 0 and 2 or 3) or (dy > 0 and 1 or 4)
    local hurt = self.hurt and self.game.clock - self.hurt < 0.18
    love.graphics.setColor(1, hurt and 0.45 or 1, hurt and 0.4 or 1, a)
    love.graphics.draw(sh.image, sh.quads[row], self.x, foot, 0, s, s, sh.meta.footX, sh.meta.footY)
    if self.state ~= "lost" then
        local by = foot - Objective.ALLY_HEIGHT - 9
        Fx.healthBar(self.x, by, 30, 4, self.health / self.maxHealth)
        -- a shield where a champion's bar has the level: someone to protect
        local lx, ly = self.x - 21, by + 2
        love.graphics.setColor(0.1, 0.07, 0.05, 1)
        love.graphics.circle("fill", lx, ly, 7.5, 20)
        love.graphics.setColor(0.6, 0.85, 1, 1)
        love.graphics.setLineWidth(1.2)
        love.graphics.circle("line", lx, ly, 7.5, 20)
        love.graphics.setLineWidth(1)
        love.graphics.polygon("fill", lx - 3.6, ly - 4, lx + 3.6, ly - 4, lx + 3.6, ly + 0.6, lx, ly + 4.8, lx - 3.6, ly + 0.6)
        if self.tended then
            love.graphics.setColor(0.55, 0.95, 0.6, 0.95)
            love.graphics.setLineWidth(2)
            love.graphics.line(self.x + 21, foot - Objective.ALLY_HEIGHT - 11, self.x + 21, foot - Objective.ALLY_HEIGHT - 3)
            love.graphics.line(self.x + 17, foot - Objective.ALLY_HEIGHT - 7, self.x + 25, foot - Objective.ALLY_HEIGHT - 7)
            love.graphics.setLineWidth(1)
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Under the marked foe: a gold ring with four ticks
function Objective.drawMark(e, clock)
    local turn = Theme.reduceMotion() and 0 or clock * 0.9
    local y = e.y + 10
    love.graphics.setColor(0.1, 0.05, 0.02, 0.6)
    love.graphics.setLineWidth(4)
    love.graphics.ellipse("line", e.x, y, 24, 11)
    love.graphics.setColor(1, 0.45, 0.3, 1)
    love.graphics.setLineWidth(2)
    love.graphics.ellipse("line", e.x, y, 24, 11)
    for i = 0, 3 do
        local c, s = math.cos(turn + i * math.pi / 2), math.sin(turn + i * math.pi / 2)
        love.graphics.line(e.x + c * 18, y + s * 8.2, e.x + c * 31, y + s * 14.2)
    end
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Drawing, the HUD line under the status row
------------------------------------------------------------------------

Objective.LINE_H = 30

function Objective:drawLine(x, y)
    local text, share, state = self:status()
    local font = Theme.font("medium", 15)
    local ink = state == "lost" and Theme.colors.textMuted or state == "done" and Theme.colors.goldPale or Theme.colors.text
    local w = 34 + font:getWidth(text) + 16
    Theme.solid(x, y, w, Objective.LINE_H, 15, { 0.16, 0.1, 0.07, 0.82 })
    Theme.outline(x, y, w, Objective.LINE_H, 15, { 0.94, 0.82, 0.48, state == "lost" and 0.2 or 0.5 }, 1)
    Theme.star(x + 18, y + Objective.LINE_H / 2 - 1, 7, state == "lost" and { 0.6, 0.5, 0.35, 0.8 } or Theme.hex("#D9B158"), state == "done")
    Theme.setColor(ink)
    Theme.print(text, x + 32, y + Objective.LINE_H / 2 - font:getHeight() / 2 - 2, font)
    if state == "open" and share > 0 then
        Theme.solid(x + 32, y + Objective.LINE_H - 6, w - 48, 3, 1.5, { 0, 0, 0, 0.45 })
        Theme.fill(x + 32, y + Objective.LINE_H - 6, math.max(3, (w - 48) * share), 3, 1.5, Theme.stops.gilt)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

return Objective
