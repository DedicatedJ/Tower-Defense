-- Battle effects drawn by states/game.lua: enemy figures with styled health
-- bars and status badges, floating damage numbers, bounty popups, hit
-- sparks, splash rings, projectile trails and placement markers.
-- Spec: BattleEffects / BattleFeedback / Accessibility artboards.
--
-- Everything here draws in map (world) coordinates unless it says screen.
-- Durations follow Theme.reduceMotion(): no shake anywhere, shorter and
-- fewer animations when it is on.

local Theme = require 'systems.theme'

local Fx = {}
Fx.__index = Fx

local hex = Theme.hex
local INK = hex("#2A1A08")

local function reduce() return Theme.reduceMotion() end

function Fx.new()
    return setmetatable({ numbers = {}, sparks = {}, hits = {}, bounties = {}, flights = {}, assaults = {} }, Fx)
end

------------------------------------------------------------------------
-- Text with a dark outline, readable on grass and road
------------------------------------------------------------------------

function Fx.outlined(text, x, y, font, color, alpha, align)
    alpha = alpha or 1
    love.graphics.setFont(font)
    local w = font:getWidth(text)
    if align == "center" then x = x - w / 2 end
    love.graphics.setColor(INK[1], INK[2], INK[3], 0.9 * alpha)
    for _, o in ipairs({ { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 }, { 0, 2 }, { -1, 1 }, { 1, 1 } }) do
        love.graphics.print(text, x + o[1], y + o[2])
    end
    Theme.setColor(color, alpha)
    love.graphics.print(text, x, y)
    love.graphics.setColor(1, 1, 1, 1)
    return w
end

------------------------------------------------------------------------
-- Health bars: dark frame, gold hairline, color by health with a red rim
-- and a hatch when critical (shape cue, not color alone). Bosses get a
-- wider, taller bar in the boss color with quarter ticks.
------------------------------------------------------------------------

local function lighten(c, k)
    return { c[1] + (1 - c[1]) * k, c[2] + (1 - c[2]) * k, c[3] + (1 - c[3]) * k, 1 }
end

function Fx.healthState(pct)
    if pct > 0.6 then return "healthy" elseif pct > 0.25 then return "hurt" end
    return "critical"
end

function Fx.healthBar(cx, y, w, h, pct, boss)
    pct = math.max(0, math.min(1, pct))
    local x = cx - w / 2
    local state = Fx.healthState(pct)
    local r = h / 2
    -- outer rim: gold hairline, red when critical
    local rim = state == "critical" and hex("#FF9E8E") or { 0.94, 0.82, 0.48, 0.55 }
    love.graphics.setColor(rim[1], rim[2], rim[3], rim[4] or 1)
    love.graphics.rectangle("fill", x - 2.5, y - 2.5, w + 5, h + 5, r + 2.5, r + 2.5)
    love.graphics.setColor(0.12, 0.08, 0.04, 0.9)
    love.graphics.rectangle("fill", x - 1.5, y - 1.5, w + 3, h + 3, r + 1.5, r + 1.5)
    love.graphics.setColor(0.118, 0.078, 0.047, 1)
    love.graphics.rectangle("fill", x, y, w, h, r, r)

    local base = boss and Theme.cv("boss") or Theme.cv(state)
    if pct > 0 then
        local fw = math.max(h, w * pct)
        Theme.fill(x, y, fw, h, r, { lighten(base, 0.45), base })
        if state == "critical" then
            -- hatch over the fill so critical reads without color
            Theme.hatch(x, y, fw, h, r, { 0.12, 0.06, 0.03, 0.55 }, 4)
        end
    end
    if boss then
        love.graphics.setColor(0.12, 0.08, 0.04, 0.6)
        for i = 1, 3 do
            local tx = math.floor(x + w * i / 4) + 0.5
            love.graphics.line(tx, y, tx, y + h)
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Status badges (icon + color, so color is never the only cue)
------------------------------------------------------------------------

function Fx.badge(kind, cx, cy, r)
    r = r or 6
    if kind == "slowed" then
        love.graphics.setColor(0.867, 0.922, 1, 1)
        love.graphics.circle("fill", cx, cy, r + 1.2, 20)
        Theme.setColor(hex("#2F6DB0"))
        love.graphics.circle("fill", cx, cy, r, 20)
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.setLineWidth(1.4)
        local k = r * 0.65
        love.graphics.line(cx, cy - k, cx, cy + k)
        love.graphics.line(cx - k * 0.87, cy - k * 0.5, cx + k * 0.87, cy + k * 0.5)
        love.graphics.line(cx - k * 0.87, cy + k * 0.5, cx + k * 0.87, cy - k * 0.5)
        love.graphics.setLineWidth(1)
    elseif kind == "frail" then
        -- a cracked shield: it takes more damage, or its Armor is cut
        love.graphics.setColor(0.95, 0.85, 1, 1)
        love.graphics.circle("fill", cx, cy, r + 1.2, 20)
        Theme.setColor(hex("#7A3FA8"))
        love.graphics.circle("fill", cx, cy, r, 20)
        love.graphics.setColor(1, 1, 1, 1)
        local k = r * 0.65
        love.graphics.polygon("fill", cx - k, cy - k, cx + k, cy - k, cx + k * 0.8, cy + k * 0.2, cx, cy + k * 1.1, cx - k * 0.8, cy + k * 0.2)
        Theme.setColor(hex("#7A3FA8"))
        love.graphics.setLineWidth(1.4)
        love.graphics.line(cx + k * 0.2, cy - k, cx - k * 0.25, cy - k * 0.1, cx + k * 0.25, cy + k * 0.1, cx, cy + k)
        love.graphics.setLineWidth(1)
    elseif kind == "burning" then
        love.graphics.setColor(1, 0.85, 0.69, 1)
        love.graphics.circle("fill", cx, cy, r + 1.2, 20)
        Theme.setColor(hex("#C8501E"))
        love.graphics.circle("fill", cx, cy, r, 20)
        Theme.setColor(hex("#FFF3DC"))
        local k = r * 0.6
        love.graphics.polygon("fill", cx, cy - k * 1.1, cx + k * 0.7, cy + k * 0.3, cx, cy + k * 0.9, cx - k * 0.7, cy + k * 0.3)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Enemy figure. Mirrors the sprite part of Enemy:draw (systems/enemy.lua)
-- and replaces its plain health bar with the styled one.
------------------------------------------------------------------------

function Fx.isBoss(enemy)
    return enemy.isBoss == true
end

-- look (optional, for the keep assault): ox, oy offset, alpha, scale,
-- frame (walk frame index), bare (no health bar or badges)
function Fx.drawEnemy(enemy, look)
    if enemy.removed then return end
    local Enemy = require 'systems.enemy'
    look = look or {}
    local ox, oy, la, ls = look.ox or 0, look.oy or 0, look.alpha or 1, look.scale or 1
    local slowed = enemy.effects and enemy.effects.slowed or enemy.drags and next(enemy.drags) ~= nil
    local tint = slowed and { 0.72, 0.86, 1 } or { 1, 1, 1 }
    local barW = Fx.isBoss(enemy) and 46 or 30
    local barH = Fx.isBoss(enemy) and 7 or 5
    local barCX, barY

    local sheet = Enemy.sheets and Enemy.sheets[enemy.type]
    if sheet then
        local meta = sheet.meta
        local h = Enemy.DRAW_HEIGHT[enemy.type] or Enemy.DRAW_HEIGHT.default
        local s = h / meta.figureH * ls
        local groundY = enemy.y + Enemy.FOOT_OFFSET + oy
        local flying = meta.anchor == "mass"
        local footX = enemy.x + ox
        local footY = flying and (groundY - Enemy.HOVER_HEIGHT) or groundY
        local alpha = la
        if enemy.dead then alpha = math.max(0, 1 - (enemy.deadTime or 0)) end

        love.graphics.setColor(0, 0, 0, (flying and 0.18 or 0.3) * alpha)
        love.graphics.ellipse("fill", footX + 2, groundY, h * (flying and 0.22 or 0.28), h * (flying and 0.07 or 0.09))

        local row = Enemy.FACING_ROW[enemy.direction] or 1
        local col = 2
        if look.frame then
            col = Enemy.WALK_CYCLE[(look.frame % #Enemy.WALK_CYCLE) + 1]
        elseif not enemy.dead then
            local step = math.floor((enemy.animTime or 0) / Enemy.FRAME_TIME) % #Enemy.WALK_CYCLE
            col = Enemy.WALK_CYCLE[step + 1]
        end
        -- Striking: the attack sheet's frame. A foe in its place before the
        -- champion stands between blows.
        local swing = look.swing or (not look.frame and Enemy.swingFrame(enemy)) or nil
        local hit = swing and Enemy.attackSheet(enemy.type)
        if not look.frame and not enemy.dead and enemy.engagedBy and enemy.settled then col = 2 end
        love.graphics.setColor(tint[1], tint[2], tint[3], alpha)
        if hit then
            love.graphics.draw(hit.image, hit.quads[row][swing], footX, footY, 0, s, s, hit.meta.footX, hit.meta.footY)
        else
            love.graphics.draw(sheet.image, sheet.quads[row][col], footX, footY, 0, s, s, meta.footX, meta.footY)
        end
        if enemy.dead or look.bare then love.graphics.setColor(1, 1, 1, 1); return end
        barCX = enemy.x
        barY = footY - (meta.footY - (meta.topY or 0)) * s - 9
    else
        local cx, cy = enemy.x + ox, enemy.y + oy
        local w, h = enemy.width * ls, enemy.height * ls
        local left, top = cx - w / 2, cy - h / 2
        love.graphics.setColor(0, 0, 0, 0.3 * la)
        love.graphics.ellipse("fill", cx, top + h - 5, w / 2 - 2, 6)
        local sprite = Enemy.sprites and Enemy.sprites[enemy.type]
        local alpha = enemy.dead and math.max(0, 1 - (enemy.deadTime or 0)) or la
        love.graphics.setColor(tint[1], tint[2], tint[3], alpha)
        if sprite then
            love.graphics.draw(sprite, left, top, 0, ls, ls)
        else
            love.graphics.circle("fill", cx, cy, w / 3)
        end
        if enemy.dead or look.bare then love.graphics.setColor(1, 1, 1, 1); return end
        barCX, barY = enemy.x, top - 9
    end

    -- The road runs along the top row: keep the bar (and its badges) inside
    -- the map, where the HUD bar cannot cover it.
    barY = math.max(barY, 3)
    Fx.healthBar(barCX, barY, barW, barH, enemy.health / enemy.maxHealth, Fx.isBoss(enemy))
    -- Shield wall: a steel strip over the health bar, one notch per hit left
    if (enemy.shield or 0) > 0 and enemy.shieldMax then
        local sy = barY - 4
        local p = enemy.shield / enemy.shieldMax
        love.graphics.setColor(0.08, 0.08, 0.1, 0.75 * la)
        love.graphics.rectangle("fill", barCX - barW / 2 - 1, sy - 1, barW + 2, 4)
        love.graphics.setColor(0.82, 0.86, 0.94, la)
        love.graphics.rectangle("fill", barCX - barW / 2, sy, barW * p, 2)
        barY = sy
    end
    -- badges right of the bar, newest first, at most 3
    local bx = barCX + barW / 2 + 9
    local by = barY + barH / 2
    if slowed then Fx.badge("slowed", bx, by); bx = bx + 14 end
    if enemy.effects and enemy.effects.dot then Fx.badge("burning", bx, by); bx = bx + 14 end
    if enemy.frail or enemy.rent then Fx.badge("frail", bx, by) end
    enemy._barTop = barY
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Floating damage numbers: merge hits on one enemy within 0.2 s.
-- The game has no critical hits, so there is no crit style here.
------------------------------------------------------------------------

function Fx:damage(enemy, amount)
    if amount <= 0 then return end
    local n = enemy._fxNumber
    if n and n.age < 0.2 and not n.done then
        n.value = n.value + amount
        n.age = 0
        n.x, n.y0 = enemy.x, (enemy._barTop or (enemy.y - 30)) - 4
        return
    end
    if #self.numbers > 40 then table.remove(self.numbers, 1) end
    n = { value = amount, x = enemy.x, y0 = (enemy._barTop or (enemy.y - 30)) - 4, age = 0, life = reduce() and 0.5 or 0.8 }
    enemy._fxNumber = n
    table.insert(self.numbers, n)
end

-- A word floating up from a foe ("ENRAGED", "IMMUNE"), drawn with the numbers
function Fx:label(x, y, text, color)
    if #self.numbers > 40 then table.remove(self.numbers, 1) end
    table.insert(self.numbers, { text = text, color = color, value = 0, x = x, y0 = y, age = 0,
        life = reduce() and 0.9 or 1.2 })
end

function Fx:spark(x, y)
    if reduce() and #self.sparks > 6 then return end
    if #self.sparks > 30 then table.remove(self.sparks, 1) end
    table.insert(self.sparks, { x = x, y = y, age = 0, life = reduce() and 0.1 or 0.18 })
end

-- A tower's shot lands: the burst of its kind (systems/shots.lua)
function Fx:hit(type, x, y, angle, smite)
    if #self.hits > 30 then table.remove(self.hits, 1) end
    self.hitCount = (self.hitCount or 0) + 1
    table.insert(self.hits, { type = type, x = x, y = y, angle = angle, smite = smite, seed = self.hitCount % 7, age = 0,
        life = require('systems.shots').HIT_TIME * (reduce() and 0.5 or 1) })
end

-- +gold at a kill: text pops at the enemy, then a coin flies to the purse
-- (screen space; game.lua supplies both ends when drawing).
function Fx:bounty(x, y, amount)
    if #self.bounties > 30 then table.remove(self.bounties, 1) end
    table.insert(self.bounties, { x = x, y = y, value = amount, age = 0, life = reduce() and 0.7 or 1.0 })
end

------------------------------------------------------------------------
-- A foe that reaches the keep: it winds up, throws itself at the gate and
-- is gone (the life is already lost; this is only the picture). Dust
-- kicks up on impact. With Reduce motion it simply fades at the gate.
------------------------------------------------------------------------

local DIRS = { right = { 1, 0 }, left = { -1, 0 }, down = { 0, 1 }, up = { 0, -1 } }
Fx.ASSAULT_TIME = 0.6
Fx.ASSAULT_HIT = 0.38 -- share of the time when it strikes the gate

function Fx:keepAssault(enemy)
    if #self.assaults > 12 then table.remove(self.assaults, 1) end
    local d = DIRS[enemy.direction] or { 1, 0 }
    local dust = {}
    for i = 1, 5 do
        local ang = math.atan2(-d[2], -d[1]) + (i - 3) * 0.45 + (love.math.random() - 0.5) * 0.3
        dust[i] = { ang = ang, dist = 10 + love.math.random() * 10, r = 3 + love.math.random() * 2.5 }
    end
    table.insert(self.assaults, {
        enemy = enemy, dx = d[1], dy = d[2], dust = dust,
        age = 0, life = reduce() and 0.35 or Fx.ASSAULT_TIME,
    })
end

-- True while a struck gate should shake (keep marker jitter)
function Fx:keepShake()
    if reduce() then return 0, 0 end
    local sx, sy = 0, 0
    for _, a in ipairs(self.assaults) do
        local t = a.age / a.life
        if t >= Fx.ASSAULT_HIT then
            local k = 1 - (t - Fx.ASSAULT_HIT) / (1 - Fx.ASSAULT_HIT)
            sx = sx + math.sin(a.age * 70) * 2.5 * k
            sy = sy + math.cos(a.age * 55) * 1.2 * k
        end
    end
    return sx, sy
end

function Fx:drawAssaults()
    for _, a in ipairs(self.assaults) do
        local e = a.enemy
        local t = a.age / a.life
        if reduce() then
            Fx.drawEnemy(e, { alpha = 1 - t, bare = true, frame = 1 })
        else
            local hit = Fx.ASSAULT_HIT
            local off, alpha, scale, frame, swing
            if t < hit * 0.55 then
                -- wind up: lean back
                local k = t / (hit * 0.55)
                off, alpha, scale, frame, swing = -14 - 6 * k, 1, 1, 0, 1
            elseif t < hit then
                -- charge into the gate
                local k = (t - hit * 0.55) / (hit * 0.45)
                off, alpha, scale, frame, swing = -20 + 26 * k * k, 1, 1 + 0.08 * k, 2, 2
            else
                -- inside: shrink and fade into the gate
                local k = (t - hit) / (1 - hit)
                off, alpha, scale, frame, swing = 6 + 6 * k, 1 - k, 1.08 - 0.35 * k, 2, 3
            end
            Fx.drawEnemy(e, { ox = a.dx * off, oy = a.dy * off, alpha = alpha, scale = scale, frame = frame, swing = swing, bare = true })
            -- dust and a flash on impact
            if t >= hit then
                local k = (t - hit) / (1 - hit)
                for _, p in ipairs(a.dust) do
                    local px = e.x + math.cos(p.ang) * p.dist * (0.4 + k)
                    local py = e.y + 6 + math.sin(p.ang) * p.dist * (0.4 + k) * 0.6 - 6 * k
                    love.graphics.setColor(0.55, 0.43, 0.3, 0.55 * (1 - k))
                    love.graphics.circle("fill", px, py, p.r * (1 + k), 12)
                end
                if k < 0.35 then
                    local f = 1 - k / 0.35
                    love.graphics.setColor(1, 0.9, 0.7, 0.7 * f)
                    love.graphics.circle("fill", e.x + a.dx * 8, e.y + a.dy * 8, 9 * (1 + k), 16)
                end
            end
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function Fx:update(dt)
    for _, list in ipairs({ self.numbers, self.sparks, self.hits, self.bounties, self.assaults }) do
        for i = #list, 1, -1 do
            local it = list[i]
            it.age = it.age + dt
            if it.age >= it.life then
                it.done = true
                table.remove(list, i)
            end
        end
    end
end

function Fx:drawWorld()
    for _, h in ipairs(self.hits) do
        require('systems.shots').hit(h.type, h.x, h.y, h.angle, h.age / h.life, 1, h.seed, h.smite)
    end
    local font = Theme.font("caps", 13)
    for _, n in ipairs(self.numbers) do
        local t = n.age / n.life
        local rise = reduce() and 0 or 24 * (1 - (1 - t) * (1 - t))
        local a = t < 0.6 and 1 or (1 - (t - 0.6) / 0.4)
        -- kept inside the map so numbers on the top row do not climb into the HUD
        local y = math.max(2, n.y0 - font:getHeight() - rise)
        if n.text then
            Fx.outlined(n.text, n.x, y, font, n.color or hex("#FFF8E6"), a, "center")
        else
            Fx.outlined("-" .. math.floor(n.value + 0.5), n.x, y, font,
                hex("#FFF8E6"), a, "center")
        end
    end
    for _, s in ipairs(self.sparks) do
        local t = s.age / s.life
        local a = 1 - t
        local r1, r2 = 4 + 6 * t, 9 + 7 * t
        love.graphics.setColor(1, 0.95, 0.77, a)
        love.graphics.setLineWidth(2)
        for i = 0, 7 do
            local ang = i * math.pi / 4
            love.graphics.line(s.x + math.cos(ang) * r1, s.y + math.sin(ang) * r1,
                s.x + math.cos(ang) * r2, s.y + math.sin(ang) * r2)
        end
        love.graphics.setLineWidth(1)
        love.graphics.setColor(1, 0.97, 0.9, a)
        love.graphics.circle("fill", s.x, s.y, 3.5 * (1 - t * 0.5), 12)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Bounty popups. toScreen(x, y) maps world to screen; purseX/Y is the gold
-- counter in screen pixels; scale is the HUD scale (text size).
function Fx:drawBounties(toScreen, purseX, purseY, scale)
    local font = Theme.font("caps", 15)
    for _, b in ipairs(self.bounties) do
        local t = b.age / b.life
        local sx, sy = toScreen(b.x, b.y - 26)
        local popEnd = 0.4
        if t < popEnd or reduce() then
            local k = reduce() and 0 or t / popEnd
            local a = reduce() and (1 - t) or 1
            love.graphics.push()
            love.graphics.translate(sx, sy - 10 * k * scale)
            love.graphics.scale(scale, scale)
            Theme.coin(-font:getWidth("+" .. b.value) / 2 - 6, 0, 6)
            Fx.outlined("+" .. b.value, 4, -font:getHeight() / 2 - 1, font, hex("#FBE08A"), a, "center")
            love.graphics.pop()
        else
            -- coin flies to the purse and fades in
            local k = (t - popEnd) / (1 - popEnd)
            local e = k * k
            local x = sx + (purseX - sx) * e
            local y = (sy - 10 * scale) + (purseY - sy + 10 * scale) * e - math.sin(k * math.pi) * 30 * scale
            love.graphics.push()
            love.graphics.translate(x, y)
            love.graphics.scale(scale, scale)
            Theme.coin(0, 0, 6 * (1 - 0.3 * k))
            love.graphics.pop()
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Splash ring at the real AOE radius (wraps the tower system's effect)
------------------------------------------------------------------------

function Fx.styleSplash(effect)
    if effect._styled or not effect.maxRadius then return end
    effect._styled = true
    effect.duration = reduce() and 0.3 or 0.45
    effect.draw = function(self)
        local t = math.min(1, self.currentTime / self.duration)
        local grow = reduce() and 1 or math.min(1, t / 0.45)
        local r = self.maxRadius * (0.35 + 0.65 * grow)
        local a = 1 - t
        love.graphics.setColor(1, 0.78, 0.47, 0.18 * a)
        love.graphics.circle("fill", self.x, self.y, r, 48)
        love.graphics.setColor(0.47, 0.35, 0.24, 0.45 * a)
        love.graphics.circle("fill", self.x, self.y, self.maxRadius * 0.3, 32)
        love.graphics.setColor(1, 0.82, 0.54, 0.95 * a)
        love.graphics.setLineWidth(3)
        love.graphics.circle("line", self.x, self.y, r, 48)
        love.graphics.setLineWidth(1)
        love.graphics.setColor(1, 1, 1, 1)
    end
    -- the tower system grows `radius` from 0; our draw uses maxRadius
end

-- Where a shot was seen lately, newest first (systems/shots.lua draws it)
function Fx.trackTrail(p)
    p._trail = p._trail or {}
    local tr = p._trail
    local x, y = p.x, p.y
    if p.seenAt then x, y = p:seenAt() end
    table.insert(tr, 1, { x, y })
    local maxN = require('systems.shots').tail(p.type)
    while #tr > maxN do table.remove(tr) end
end

------------------------------------------------------------------------
-- Placement marker: shape + badge + label so validity never relies on
-- color alone (Accessibility artboard, "Tower placement").
--   kind "valid"   solid ring + check badge + "Can build · cost"
--   kind "blocked" dashed ring + X badge + reason
--   kind "poor"    dotted ring + "!" badge + "Need N more"
------------------------------------------------------------------------


-- part: "ring" (ring only), "badge" (badge and label only), nil (all)
-- `maxX` (optional): right edge of the map, so the label stays on it
function Fx.placement(kind, cx, cy, label, part, maxX)
    local r = 18
    if part == "badge" then
        -- skip the ring
    elseif kind == "valid" then
        local c = Theme.cv("valid")
        love.graphics.setColor(1, 0.97, 0.9, 0.4)
        love.graphics.circle("fill", cx, cy, r, 40)
        Theme.setColor(c)
        love.graphics.setLineWidth(3)
        love.graphics.circle("line", cx, cy, r, 40)
        love.graphics.setLineWidth(1)
    elseif kind == "blocked" then
        local c = Theme.cv("blocked")
        love.graphics.setColor(0.78, 0.24, 0.16, 0.25)
        love.graphics.circle("fill", cx, cy, r, 40)
        Theme.setColor(c)
        Theme.dashedCircle(cx, cy, r, 5, 4, 3)
    else
        love.graphics.setColor(0.31, 0.31, 0.31, 0.25)
        love.graphics.circle("fill", cx, cy, r, 40)
        Theme.setColor(hex("#D8D2C4"))
        Theme.dashedCircle(cx, cy, r, 2, 4, 3)
    end

    if part == "ring" then love.graphics.setColor(1, 1, 1, 1); return end
    -- badge, upper right
    local bx, by = cx + 14, cy - 14
    if kind == "valid" then
        love.graphics.setColor(0.9, 0.96, 0.85, 1)
        love.graphics.circle("fill", bx, by, 10.5, 24)
        Theme.setColor(hex("#2E6A2A"))
        love.graphics.circle("fill", bx, by, 9, 24)
        Theme.checkMark(bx, by, 1, { 1, 1, 1, 1 })
    elseif kind == "blocked" then
        love.graphics.setColor(1, 0.88, 0.85, 1)
        love.graphics.circle("fill", bx, by, 10.5, 24)
        Theme.setColor(hex("#8A2219"))
        love.graphics.circle("fill", bx, by, 9, 24)
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.setLineWidth(2)
        love.graphics.line(bx - 3.5, by - 3.5, bx + 3.5, by + 3.5)
        love.graphics.line(bx + 3.5, by - 3.5, bx - 3.5, by + 3.5)
        love.graphics.setLineWidth(1)
    else
        love.graphics.setColor(1, 0.95, 0.77, 1)
        love.graphics.circle("fill", bx, by, 10.5, 24)
        Theme.setColor(hex("#C99A3A"))
        love.graphics.circle("fill", bx, by, 9, 24)
        local f = Theme.font("caps", 12)
        Theme.setColor(INK)
        Theme.print("!", bx, by - f:getHeight() / 2, f, "center")
    end

    if label then
        local f = Theme.font("medium", 14)
        local w = f:getWidth(label) + 20
        local ly = cy + r + 8
        local lx = cx
        if maxX then lx = math.max(w / 2 + 4, math.min(maxX - w / 2 - 4, cx)) end
        love.graphics.setColor(0.157, 0.118, 0.086, 0.88)
        love.graphics.rectangle("fill", lx - w / 2, ly, w, 22, 11, 11)
        Theme.setColor(hex("#FFF8E6"))
        Theme.print(label, lx, ly + 11 - f:getHeight() / 2 - 1, f, "center")
    end
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Map markers at the path ends
------------------------------------------------------------------------

-- dx, dy: the way the road runs from here (default east); the arrow follows it
function Fx.spawnMarker(cx, cy, t, dx, dy)
    dx, dy = dx or 1, dy or 0
    local spin = reduce() and 0 or (t or 0) * 0.6
    love.graphics.setColor(0.63, 0.24, 0.78, 0.18)
    love.graphics.circle("fill", cx, cy, 24, 40)
    Theme.setColor(hex("#B67BE0"))
    love.graphics.push()
    love.graphics.translate(cx, cy)
    love.graphics.rotate(spin)
    Theme.dashedCircle(0, 0, 24, 2, 5, 2)
    love.graphics.pop()
    love.graphics.setColor(0.35, 0.12, 0.51, 0.55)
    love.graphics.circle("fill", cx, cy, 15, 32)
    Theme.setColor(hex("#D8B0F4"))
    love.graphics.setLineWidth(2)
    love.graphics.circle("line", cx, cy, 15, 32)
    love.graphics.setColor(1, 0.95, 1, 1)
    love.graphics.setLineWidth(2.5)
    love.graphics.line(cx - 5 * dx + 6 * dy, cy - 5 * dy - 6 * dx, cx + 6 * dx, cy + 6 * dy,
        cx - 5 * dx - 6 * dy, cy - 5 * dy + 6 * dx)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

function Fx.keepMarker(cx, cy)
    love.graphics.setColor(0.94, 0.82, 0.48, 0.3)
    love.graphics.circle("fill", cx, cy, 15, 32)
    Theme.setColor(Theme.colors.goldLight)
    love.graphics.setLineWidth(2)
    love.graphics.circle("line", cx, cy, 15, 32)
    love.graphics.setLineWidth(1)
    -- little gate
    Theme.setColor(hex("#6A4628"))
    love.graphics.rectangle("fill", cx - 5.5, cy - 2, 11, 7)
    love.graphics.arc("fill", cx, cy - 2, 5.5, math.pi, 2 * math.pi, 12)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Small glass tag ("SPAWN", "KEEP") centered on cx at top y.
function Fx.tag(text, cx, y, color)
    local f = Theme.font("caps", 10)
    local w = Theme.trackedWidth(text, f, 1.5) + 18
    love.graphics.setColor(0.157, 0.118, 0.086, 0.82)
    love.graphics.rectangle("fill", cx - w / 2, y, w, 19, 9.5, 9.5)
    love.graphics.setColor(0.94, 0.82, 0.48, 0.38)
    love.graphics.rectangle("line", cx - w / 2 + 0.5, y + 0.5, w - 1, 18, 9, 9)
    Theme.setColor(color)
    Theme.printTracked(text, cx, y + 9.5 - f:getHeight() / 2, f, 1.5, "center")
    love.graphics.setColor(1, 1, 1, 1)
end

-- Life lost: burst at the keep (no burst with reduce motion, just a glow)
function Fx.keepBurst(cx, cy, t)
    local a = 1 - t
    if reduce() then
        love.graphics.setColor(0.94, 0.35, 0.24, 0.35 * a)
        love.graphics.circle("fill", cx, cy, 22, 32)
        love.graphics.setColor(1, 1, 1, 1)
        return
    end
    local r1, r2 = 26 + 14 * t, 40 + 18 * t
    love.graphics.setColor(1, 0.54, 0.44, a)
    love.graphics.setLineWidth(4)
    for i = 0, 7 do
        local ang = i * math.pi / 4
        love.graphics.line(cx + math.cos(ang) * r1, cy + math.sin(ang) * r1, cx + math.cos(ang) * r2, cy + math.sin(ang) * r2)
    end
    love.graphics.setLineWidth(1)
    love.graphics.setColor(0.94, 0.35, 0.24, 0.35 * a)
    love.graphics.circle("fill", cx, cy, 22, 32)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Enemy portrait (standing frame of the walk sheet) inside a small orb, for
-- the next-wave preview. Boss gets a red outer ring.
function Fx.enemyOrb(type, cx, cy, r, boss)
    local Enemy = require 'systems.enemy'
    if boss then
        love.graphics.setColor(0.94, 0.44, 0.37, 1)
        love.graphics.setLineWidth(2)
        love.graphics.circle("line", cx, cy, r + 3, 32)
        love.graphics.setLineWidth(1)
    end
    Theme.circle(cx, cy, r, { hex("#5A4632"), hex("#3A2B1E"), hex("#241910") })
    local sheet = Enemy.sheets and Enemy.sheets[type]
    if sheet then
        local meta = sheet.meta
        local s = (r * 2.1) / meta.figureH
        Theme.withMask(function()
            love.graphics.circle("fill", cx, cy, r, 32)
        end, function()
            love.graphics.setColor(1, 1, 1, 1)
            local fy = meta.anchor == "mass" and cy or cy + r * 0.95
            love.graphics.draw(sheet.image, sheet.quads[1][2], cx, fy, 0, s, s, meta.footX, meta.footY)
        end)
    end
    love.graphics.setColor(0.83, 0.67, 0.31, 1)
    love.graphics.setLineWidth(1.5)
    love.graphics.circle("line", cx, cy, r, 32)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Star shape (results), filled or outlined.
-- A blade's hit: a thin crescent of light sweeping across the target, bright
-- on its edge and soft behind it, then sparks. t 0..1; angle: the way the
-- blow travels. With reduced motion the whole crescent shows and fades.
function Fx.slash(x, y, r, angle, t, color, seed)
    local sweep = reduce() and 1 or 1 - (1 - math.min(1, t / 0.5)) ^ 2
    local fade = t < 0.4 and 1 or math.max(0, 1 - (t - 0.4) / 0.6)
    -- the arc leans across the way of the blow, from high to low
    local lean = angle + (math.cos(angle) < 0 and 0.45 or -0.45)
    local dir = math.cos(angle) < 0 and -1 or 1
    local n, from, span = 20, lean - dir * 1.35, dir * 2.7
    local ox, oy = x - math.cos(lean) * r * 0.8, y - math.sin(lean) * r * 0.8
    local function edge(k, wide)
        local p = k / n * sweep
        local a = from + span * p
        -- pointed at both ends, widest near the leading tip
        local w = r * wide * math.sin(math.pi * (k / n) ^ 1.4)
        return ox + math.cos(a) * r, oy + math.sin(a) * r, ox + math.cos(a) * (r - w), oy + math.sin(a) * (r - w)
    end
    love.graphics.setBlendMode("add")
    for i, wide in ipairs({ 0.42, 0.32, 0.22, 0.13, 0.06 }) do
        local c = lighten(color, i * 0.17)
        love.graphics.setColor(c[1], c[2], c[3], (0.12 + 0.1 * i) * fade)
        for k = 0, n - 1 do
            local ax, ay, bx, by = edge(k, wide)
            local dx, dy, ex, ey = edge(k + 1, wide)
            love.graphics.polygon("fill", ax, ay, dx, dy, ex, ey)
            love.graphics.polygon("fill", ax, ay, ex, ey, bx, by)
        end
    end
    love.graphics.setBlendMode("alpha")
    if t > 0.2 then Fx.impact(x, y, r * 0.8, (t - 0.2) / 0.8, color, seed) end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Where a blow lands: tapered sparks thrown outward from a soft glow
function Fx.impact(x, y, r, t, color, seed)
    local a = 1 - t
    local reach = reduce() and 0.8 or 1 - (1 - t) ^ 3
    local c = lighten(color, 0.45)
    love.graphics.setBlendMode("add")
    for k = 1, 5 do
        love.graphics.setColor(c[1], c[2], c[3], 0.12 * a)
        love.graphics.circle("fill", x, y, r * 0.11 * k, 24)
    end
    for k = 0, 8 do
        local ang = k * 2 * math.pi / 9 + (seed or 0) * 0.7 + ((k * 5) % 9) * 0.05
        local far = r * reach * (0.65 + 0.45 * ((k * 4) % 9) / 8)
        local near, w = far * 0.45, math.max(0.6, r * 0.035 * a)
        local ux, uy = math.cos(ang), math.sin(ang)
        love.graphics.setColor(c[1], c[2], c[3], 0.9 * a)
        love.graphics.polygon("fill", x + ux * near - uy * w, y + uy * near + ux * w,
            x + ux * far, y + uy * far, x + ux * near + uy * w, y + uy * near - ux * w)
    end
    love.graphics.setBlendMode("alpha")
end

-- An ability called down from above: a pillar of light on (x, foot)
function Fx.pillar(x, foot, w, h, t, color)
    local a = 1 - t
    local half = w / 2 * (reduce() and 0.8 or (0.5 + 0.5 * math.min(1, t * 4)))
    love.graphics.setBlendMode("add")
    for k = 1, 10 do
        local s = half * (1.1 - k * 0.1)
        local c = lighten(color, k * 0.06)
        love.graphics.setColor(c[1], c[2], c[3], 0.085 * a)
        love.graphics.polygon("fill", x - s * 0.7, foot - h, x + s * 0.7, foot - h, x + s, foot, x - s, foot)
    end
    local c, spread = lighten(color, 0.3), 0.5 + 0.5 * t
    love.graphics.setColor(c[1], c[2], c[3], 0.7 * a)
    love.graphics.setLineWidth(3)
    love.graphics.ellipse("line", x, foot, w * spread, w * 0.16 * spread, 40)
    love.graphics.setLineWidth(1)
    love.graphics.setBlendMode("alpha")
    love.graphics.setColor(1, 1, 1, 1)
end

-- What a champion's strike looks like between the weapon
-- and the foe. t 0..1: things that fly arrive at Fx.FLY, then burst.
-- (x1, y1) the weapon's end, (x2, y2) the foe, r the size of the hit.
Fx.FLY = 0.35

-- A tapered streak of light from tail to head
local function streak(x1, y1, x2, y2, w, c, a)
    local dx, dy = x2 - x1, y2 - y1
    local d = math.max(0.01, math.sqrt(dx * dx + dy * dy))
    local nx, ny = -dy / d, dx / d
    for i, k in ipairs({ 1, 0.55, 0.22 }) do
        local l = lighten(c, (i - 1) * 0.15)
        love.graphics.setColor(l[1], l[2], l[3], 0.3 * a)
        love.graphics.polygon("fill", x1, y1, x2 + nx * w * k, y2 + ny * w * k, x2 - nx * w * k, y2 - ny * w * k)
    end
end

-- A soft round glow (made once): drawn stretched it is also a wisp
local softImage
local function soft(x, y, rx, ry)
    if not softImage then
        local data = love.image.newImageData(64, 64)
        data:mapPixel(function(px, py)
            local d = math.sqrt((px - 31.5) ^ 2 + (py - 31.5) ^ 2) / 32
            return 1, 1, 1, d < 1 and (1 - d * d) ^ 2 or 0
        end)
        softImage = love.graphics.newImage(data)
    end
    love.graphics.draw(softImage, x, y, 0, rx / 32, ry / 32, 32, 32)
end

local function ball(x, y, r, c, a)
    love.graphics.setColor(c[1], c[2], c[3], math.min(1, 0.9 * a))
    soft(x, y, r * 1.7, r * 1.7)
    local l = lighten(c, 0.75)
    love.graphics.setColor(l[1], l[2], l[3], math.min(1, 0.9 * a))
    soft(x, y, r * 0.85, r * 0.85)
end

Fx.soft, Fx.streak = soft, streak

local Flying = {}

-- A mote of magic with a tail
function Flying.bolt(x1, y1, x, y, r, p, c)
    local q = math.max(0, p - 0.6)
    love.graphics.setBlendMode("add")
    streak(x1 + (x - x1) * (p > 0 and q / p or 0), y1 + (y - y1) * (p > 0 and q / p or 0), x, y, r * 0.2, c, 1)
    ball(x, y, r * 0.34, c, 1)
    love.graphics.setBlendMode("alpha")
end

-- An arrow: shaft, head and feathers, with a faint streak
function Flying.arrow(x1, y1, x, y, r, _, c)
    local ang = math.atan2(y - y1, x - x1)
    if x == x1 and y == y1 then ang = 0 end
    local s = math.max(0.45, r / 62)
    love.graphics.setBlendMode("add")
    streak(x1, y1, x, y, 2 * s, c, 0.5)
    love.graphics.setBlendMode("alpha")
    love.graphics.push()
    love.graphics.translate(x, y)
    love.graphics.rotate(ang)
    love.graphics.scale(s)
    love.graphics.setColor(0.36, 0.24, 0.13, 1)
    love.graphics.setLineWidth(2.6)
    love.graphics.line(-44, 0, -6, 0)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(0.86, 0.87, 0.85, 1)
    love.graphics.polygon("fill", 0, 0, -10, -4.5, -7, 0, -10, 4.5)
    love.graphics.setColor(0.93, 0.9, 0.8, 1)
    love.graphics.polygon("fill", -46, 0, -51, -3.5, -39, -3, -35, 0)
    love.graphics.polygon("fill", -46, 0, -35, 0, -39, 3, -51, 3.5)
    love.graphics.pop()
end

-- A lance of light driven through the foe
local function thrust(x1, y1, x2, y2, r, t, c, seed)
    local dx, dy = x2 - x1, y2 - y1
    local d = math.max(0.01, math.sqrt(dx * dx + dy * dy))
    local ux, uy = dx / d, dy / d
    local out = reduce() and 1 or math.min(1, t / 0.25)
    local fade = t < 0.35 and 1 or 1 - (t - 0.35) / 0.65
    local back, ahead = r * 1.2, r * (-0.4 + 1.5 * out)
    local mx, my, w = x2 + ux * ahead * 0.35, y2 + uy * ahead * 0.35, r * 0.13 * fade
    love.graphics.setBlendMode("add")
    for i, k in ipairs({ 1.6, 1, 0.45 }) do
        local l = lighten(c, (i - 1) * 0.35)
        love.graphics.setColor(l[1], l[2], l[3], 0.5 * fade)
        love.graphics.polygon("fill", x2 - ux * back, y2 - uy * back, mx - uy * w * k, my + ux * w * k,
            x2 + ux * ahead, y2 + uy * ahead, mx + uy * w * k, my - ux * w * k)
    end
    love.graphics.setBlendMode("alpha")
    if t > 0.15 then Fx.impact(x2, y2, r * 0.85, (t - 0.15) / 0.85, c, seed) end
end

-- A bell's toll: arcs of sound that widen from the bell and wash over the foe
local function toll(x1, y1, x2, y2, r, t, c)
    local dx, dy = x2 - x1, y2 - y1
    local d, ang = math.sqrt(dx * dx + dy * dy), math.atan2(dy, dx)
    love.graphics.setBlendMode("add")
    for k = 0, 2 do
        local p = reduce() and 1 - k * 0.12 or t / 0.7 - k * 0.16
        if p > 0 and p <= 1.15 then
            local rr = math.max(2, (d + r * 0.3) * math.min(1, p))
            local half = math.min(0.9, math.atan2(r * 0.75, rr))
            local a = (1 - k * 0.22) * (reduce() and 1 - t or math.min(1, (1.15 - p) * 3))
            for i, w in ipairs({ 0.13, 0.07, 0.025 }) do
                local l = lighten(c, (i - 1) * 0.35)
                love.graphics.setColor(l[1], l[2], l[3], 0.4 * a)
                love.graphics.setLineWidth(math.max(1, r * w))
                love.graphics.arc("line", "open", x1, y1, rr, ang - half, ang + half, 24)
            end
        end
    end
    love.graphics.setLineWidth(1)
    love.graphics.setBlendMode("alpha")
    if t > 0.45 then Fx.impact(x2, y2, r * 0.6, (t - 0.45) / 0.55, c) end
end

function Fx.strike(kind, x1, y1, x2, y2, r, t, color, seed)
    if kind == "thrust" then thrust(x1, y1, x2, y2, r, t, color, seed)
    elseif kind == "toll" then toll(x1, y1, x2, y2, r, t, color)
    elseif Flying[kind] then
        local p = reduce() and 1 or math.min(1, t / Fx.FLY)
        if t < Fx.FLY then Flying[kind](x1, y1, x1 + (x2 - x1) * p, y1 + (y2 - y1) * p, r, p, color)
        else Fx.impact(x2, y2, r, (t - Fx.FLY) / (1 - Fx.FLY), color, seed) end
    else
        Fx.slash(x2, y2, r, math.atan2(y2 - y1, x2 - x1), t, color, seed)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- A tower's mouth as it fires. kind "powder" (flame and smoke), "string"
-- (a glint) or "glow" (its magic flares). t 0..1; angle: where it aims.
function Fx.muzzle(kind, x, y, r, angle, t, c)
    if t >= 1 then return end
    local a = 1 - t
    if kind == "powder" then
        for k = 0, 4 do
            local drift = reduce() and 0.4 or t
            local ang = angle + (k - 2) * 0.35
            love.graphics.setColor(0.82, 0.79, 0.74, 0.42 * a)
            love.graphics.circle("fill", x + math.cos(ang) * r * (0.5 + 0.8 * drift),
                y + math.sin(ang) * r * (0.5 + 0.8 * drift) - r * 0.7 * drift, r * (0.22 + 0.3 * drift), 16)
        end
    end
    love.graphics.setBlendMode("add")
    if kind == "powder" then
        if t < 0.5 then
            local f = 1 - t * 2
            streak(x + math.cos(angle) * r * 1.3, y + math.sin(angle) * r * 1.3, x, y, r * 0.5, { 1, 0.55, 0.18 }, 1.6 * f)
            ball(x, y, r * 0.6, { 1, 0.6, 0.22 }, 1.4 * f)
        end
    elseif kind == "string" then
        streak(x - math.cos(angle) * r * 0.4, y - math.sin(angle) * r * 0.4,
            x + math.cos(angle) * r * (0.5 + 0.5 * t), y + math.sin(angle) * r * (0.5 + 0.5 * t), r * 0.14, c, a)
    else
        ball(x, y, r * (0.7 + 0.35 * (reduce() and 0 or t)), c, 1.1 * a)
    end
    love.graphics.setBlendMode("alpha")
    love.graphics.setColor(1, 1, 1, 1)
end

-- An ability taking hold at someone's feet, in the way of the faction:
-- Radiant light falls from above, Shadow rises from the ground, Twilight
-- circles and closes in. w: how wide, h: how tall they stand.
function Fx.cast(faction, x, foot, w, h, t, color)
    if faction == "radiant" then return Fx.pillar(x, foot, w, h, t, color) end
    local still = reduce()
    local a = t < 0.15 and t / 0.15 or 1 - (t - 0.15) / 0.85
    if faction == "shadow" then
        love.graphics.setColor(0.03, 0.01, 0.05, 0.55 * a)
        love.graphics.ellipse("fill", x, foot, w * 0.6, w * 0.18, 36)
        love.graphics.setBlendMode("add")
        -- ghost fire: tongues of soft light that sway, thin out and climb
        for k = 0, 8 do
            local off = (k - 4) / 4
            local up = h * (0.45 + 0.4 * ((k * 5) % 9) / 8) * (still and 0.8 or math.min(1, 0.3 + t * 1.5))
            local bx = x + off * w * 0.48
            local by = foot + (1 - off * off) * w * 0.12 * (k % 2 == 0 and 1 or -1)
            for j = 0, 3 do
                local q = j / 3
                local sway = math.sin(q * 3 + k * 1.7 + (still and 0 or t * 8)) * w * 0.07 * q
                local l = lighten(color, 0.3 * (1 - q))
                love.graphics.setColor(l[1], l[2], l[3], 0.62 * a * (1 - 0.55 * q))
                soft(bx + sway, by - up * (0.18 + 0.62 * q), w * 0.15 * (1 - 0.65 * q), up * 0.3)
            end
        end
    else
        love.graphics.setBlendMode("add")
        local close = still and 0.6 or 1 - 0.65 * t
        for ring = 0, 1 do
            local l = lighten(color, 0.2)
            love.graphics.setColor(l[1], l[2], l[3], 0.5 * a)
            love.graphics.setLineWidth(2)
            love.graphics.ellipse("line", x, foot - h * (0.12 + 0.5 * ring), w * 0.75 * close, w * 0.22 * close, 40)
        end
        love.graphics.setLineWidth(1)
        for k = 0, 9 do
            local ang = k * math.pi / 5 + (still and 0 or t * 4)
            local mx = x + math.cos(ang) * w * 0.75 * close
            local my = foot - h * (0.12 + 0.5 * (k % 2)) + math.sin(ang) * w * 0.22 * close - (still and 0 or h * 0.2 * t)
            local s = w * 0.07
            ball(mx, my, s, color, a)
            local l = lighten(color, 0.7)
            love.graphics.setColor(l[1], l[2], l[3], 0.9 * a)
            love.graphics.polygon("fill", mx, my - s * 1.5, mx + s * 0.3, my, mx, my + s * 1.5, mx - s * 0.3, my)
            love.graphics.polygon("fill", mx - s * 1.5, my, mx, my - s * 0.3, mx + s * 1.5, my, mx, my + s * 0.3)
        end
    end
    love.graphics.setBlendMode("alpha")
    love.graphics.setColor(1, 1, 1, 1)
end

function Fx.star(cx, cy, r, filled)
    if filled then
        Theme.star(cx, cy, r, hex("#D9B158"), true, { line = hex("#7A5618"), lineWidth = 1.4 })
    else
        Theme.star(cx, cy, r, { 0.54, 0.42, 0.2, 0.18 }, true, { line = { 0.48, 0.34, 0.09, 0.6 }, lineWidth = 1.4 })
    end
end

return Fx
