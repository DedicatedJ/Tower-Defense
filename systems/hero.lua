-- The champion in battle: one hero per battle, from data/heroes.lua.
--
--   local hero = Hero.new(game, heroData, x, y)
--   hero:update(dt)          game seconds (called from GameState:simulate)
--   hero:cast(i)             ability 1..3; returns ok, message
--   hero:moveTo(x, y)        map pixels; the hero walks there
--   hero:drawGround(sel)     ring and range under the hero (world space)
--   hero:draw()              token (world space, sorted with towers/enemies)
--   hero:drawEffects()       ability rings, beams and hex marks (world space)
--   hero:bountyMult()        kill gold multiplier while empowered
--   hero:damageMult(enemy)   extra damage taken by a hexed foe
--
-- The hero has no health: foes walk past it, it strikes the nearest foe in
-- range when standing still, and its abilities act around where it stands.

local Theme = require 'systems.theme'
local FactionArt = require 'data.faction_art'

local Hero = {}
Hero.__index = Hero

Hero.SPEED = 110       -- map pixels per game second
Hero.RADIUS = 17       -- token radius
Hero.PICK_RADIUS = 22  -- click distance that selects the hero

local function dist(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

local function alive(e)
    return e and not e.dead and not e.reachedEnd and e.state ~= "dead"
end

function Hero.new(game, data, x, y)
    local self = setmetatable({}, Hero)
    self.game = game
    self.data = data
    self.id = data.id
    self.name = data.name
    self.attack = data.attack or { damage = 10, range = 120, interval = 1 }
    self.color = data.color or { 0.94, 0.82, 0.48 }
    self.x, self.y = x, y
    self.homeX, self.homeY = x, y
    self.tx, self.ty = nil, nil
    self.time = 0
    self.cooldowns = { 0, 0, 0 }
    self.flash = { 0, 0, 0 }       -- real-time glow on cast / ready
    self.attackTimer = 0
    self.empower = nil             -- { damage, rate, bounty, t }
    self.vfx = {}
    self.kills = 0
    self.casts = 0
    self.facing = 1
    self.walk = 0
    self.target = nil
    -- Gear from the Quartermaster (set by the battle, see GameState:initHero)
    self.dmgMult, self.cdMult, self.speedMult = 1, 1, 1
    return self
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
    if self.empower then
        self.empower.t = self.empower.t - dt
        if self.empower.t <= 0 then self.empower = nil end
    end

    -- Walk toward the ordered point
    local moving = false
    if self.tx then
        local d = dist(self.x, self.y, self.tx, self.ty)
        local step = Hero.SPEED * (self.speedMult or 1) * dt
        if d <= step then
            self.x, self.y = self.tx, self.ty
            self.tx, self.ty = nil, nil
        else
            local dx, dy = (self.tx - self.x) / d, (self.ty - self.y) / d
            self.x, self.y = self.x + dx * step, self.y + dy * step
            if math.abs(dx) > 0.2 then self.facing = dx > 0 and 1 or -1 end
            moving = true
        end
    end
    self.walk = moving and (self.walk + dt) or 0

    -- Strike the nearest foe in range while standing
    self.attackTimer = self.attackTimer - dt
    if not alive(self.target) or dist(self.x, self.y, self.target.x, self.target.y) > self.attack.range then
        self.target = self:nearest(self.attack.range)
    end
    if not moving and self.target and self.attackTimer <= 0 then
        local mult, rate = 1, 1
        if self.empower then mult, rate = self.empower.damage or 1, self.empower.rate or 1 end
        local e = self.target
        self:hit(e, self.attack.damage * mult)
        if self.attack.slow and alive(e) and e.applySlowEffect then
            local cur = e.effects and e.effects.slowed
            if not cur or cur.amount <= self.attack.slow then
                e:applySlowEffect(self.attack.slow, self.attack.slowTime or 1)
            end
        end
        self:addFx({ kind = "beam", x1 = self.x, y1 = self.y - 6, x2 = e.x, y2 = e.y - 6, life = 0.16 })
        self.attackTimer = self.attack.interval / rate
        if e.x ~= self.x then self.facing = e.x > self.x and 1 or -1 end
    end

    for i = #self.vfx, 1, -1 do
        local v = self.vfx[i]
        v.age = v.age + dt
        if v.age >= v.life then table.remove(self.vfx, i) end
    end
end

-- Real-time glow decay (not game speed)
function Hero:updateReal(dt)
    for i = 1, 3 do self.flash[i] = math.max(0, self.flash[i] - dt * 1.5) end
end

function Hero:addFx(v)
    v.age = 0
    v.color = v.color or self.color
    self.vfx[#self.vfx + 1] = v
end

function Hero:moveTo(x, y)
    local mapW = #self.game.grid[1] * self.game.tileSize
    local mapH = #self.game.grid * self.game.tileSize
    self.tx = math.max(Hero.RADIUS, math.min(mapW - Hero.RADIUS, x))
    self.ty = math.max(Hero.RADIUS, math.min(mapH - Hero.RADIUS, y))
    self.target = nil
end

function Hero:isMoving()
    return self.tx ~= nil
end

function Hero:contains(x, y)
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

function Hero:towersWithin(radius)
    local out = {}
    for _, t in ipairs(self.game.towers) do
        local cx, cy = t:getCenter()
        if not radius or dist(self.x, self.y, cx, cy) <= radius then out[#out + 1] = t end
    end
    return out
end

function Hero:hit(e, amount)
    if not alive(e) then return end
    e:takeDamage(amount * (self.dmgMult or 1))
    if e.dead then self.kills = self.kills + 1 end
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
            mend = mend or (self.game.lives < (self.game.maxLives or self.game.lives))
        elseif k == "empower" then
            selfBuff = true
        end
    end
    return foes, towers, mend, selfBuff
end

-- Why an ability cannot be cast now, or nil when it can.
function Hero:blocked(i)
    local ability = self:abilities()[i]
    if not ability then return "No ability on that key" end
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
            for _, e in ipairs(self:foesWithin(fx.radius)) do self:hit(e, fx.damage) end
            self:addFx({ kind = "ring", x = self.x, y = self.y, r = fx.radius, life = 0.55 })
        elseif k == "strike" then
            local gold = 0
            for _, e in ipairs(self:nearest(fx.radius, fx.count or 99)) do
                self:addFx({ kind = "beam", x1 = self.x, y1 = self.y - 6, x2 = e.x, y2 = e.y - 6, life = 0.35, wide = true })
                self:hit(e, fx.damage)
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
                self:hit(e, fx.damage)
                if fx.stun and alive(e) then e:applySlowEffect(1, fx.stun) end
            end
        elseif k == "slow" then
            for _, e in ipairs(self:foesWithin(fx.radius)) do
                local cur = e.effects and e.effects.slowed
                if not cur or cur.amount <= fx.amount then e:applySlowEffect(fx.amount, fx.time) end
            end
            self:addFx({ kind = "ring", x = self.x, y = self.y, r = fx.radius, life = 0.7, soft = true, color = { 0.6, 0.78, 1 } })
        elseif k == "stun" then
            local list = fx.count and self:nearest(fx.radius, fx.count) or self:foesWithin(fx.radius)
            for _, e in ipairs(list) do
                e:applySlowEffect(1, fx.time)
                self:addFx({ kind = "bind", x = e.x, y = e.y, life = fx.time, target = e })
            end
        elseif k == "burn" then
            for _, e in ipairs(self:foesWithin(fx.radius)) do
                e:applyDotEffect(fx.dps * (self.dmgMult or 1) * 0.5, fx.time, 0.5)
            end
            self:addFx({ kind = "ring", x = self.x, y = self.y, r = fx.radius, life = 0.7, soft = true, color = { 1, 0.55, 0.25 } })
        elseif k == "hex" then
            for _, e in ipairs(self:foesWithin(fx.radius)) do
                e.hexMult = math.max(e.hexUntil and e.hexUntil > self.time and e.hexMult or 1, fx.mult)
                e.hexUntil = self.time + fx.time
            end
            self:addFx({ kind = "ring", x = self.x, y = self.y, r = fx.radius, life = 0.7, soft = true, color = { 0.78, 0.5, 1 } })
        elseif k == "rally" then
            for _, t in ipairs(self:towersWithin(not fx.all and fx.radius or nil)) do
                t.buffs = t.buffs or {}
                t.buffs.hero = { damageMod = fx.damage, attackSpeedMod = fx.rate, duration = fx.time, hero = true }
            end
            if fx.all then
                notes[#notes + 1] = "every tower rallied"
            else
                self:addFx({ kind = "ring", x = self.x, y = self.y, r = fx.radius, life = 0.8, soft = true })
            end
        elseif k == "empower" then
            self.empower = { damage = fx.damage, rate = fx.rate, bounty = fx.bounty, t = fx.time, time = fx.time }
            self.attackTimer = 0
        elseif k == "mend" then
            local before = game.lives
            game.lives = math.min(game.maxLives or game.lives, game.lives + fx.lives)
            local got = game.lives - before
            if got > 0 then
                notes[#notes + 1] = "+" .. got .. (got == 1 and " life" or " lives")
            end
        end
    end
    self.cooldowns[i] = (ability.cooldown or 10) * (self.cdMult or 1)
    self.flash[i] = 1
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
        love.graphics.line(self.x, self.y, self.tx, self.ty)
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

function Hero:draw(selected, clock)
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
        love.graphics.setColor(0.25, 0.18, 0.12, 1)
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
    love.graphics.setColor(1, 1, 1, 1)
end

function Hero:drawEffects()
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
