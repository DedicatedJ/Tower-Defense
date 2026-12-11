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
    return setmetatable({ numbers = {}, sparks = {}, bounties = {}, flights = {}, assaults = {} }, Fx)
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
    local slowed = enemy.effects and enemy.effects.slowed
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
        love.graphics.setColor(tint[1], tint[2], tint[3], alpha)
        love.graphics.draw(sheet.image, sheet.quads[row][col], footX, footY, 0, s, s, meta.footX, meta.footY)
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
    -- badges right of the bar, newest first, at most 3
    local bx = barCX + barW / 2 + 9
    local by = barY + barH / 2
    if slowed then Fx.badge("slowed", bx, by); bx = bx + 14 end
    if enemy.effects and enemy.effects.dot then Fx.badge("burning", bx, by) end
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
            local off, alpha, scale, frame
            if t < hit * 0.55 then
                -- wind up: lean back
                local k = t / (hit * 0.55)
                off, alpha, scale, frame = -14 - 6 * k, 1, 1, 0
            elseif t < hit then
                -- charge into the gate
                local k = (t - hit * 0.55) / (hit * 0.45)
                off, alpha, scale, frame = -20 + 26 * k * k, 1, 1 + 0.08 * k, 2
            else
                -- inside: shrink and fade into the gate
                local k = (t - hit) / (1 - hit)
                off, alpha, scale, frame = 6 + 6 * k, 1 - k, 1.08 - 0.35 * k, 2
            end
            Fx.drawEnemy(e, { ox = a.dx * off, oy = a.dy * off, alpha = alpha, scale = scale, frame = frame, bare = true })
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
    for _, list in ipairs({ self.numbers, self.sparks, self.bounties, self.assaults }) do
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

------------------------------------------------------------------------
-- Projectile trails
------------------------------------------------------------------------

local TRAIL = {
    arrow = { 1, 0.97, 0.9 }, bolt = { 1, 0.97, 0.9 },
    cannonball = { 0.86, 0.82, 0.75 }, bomb = { 0.86, 0.82, 0.75 },
    magic = { 0.85, 0.69, 0.96 }, frost = { 0.78, 0.9, 1 },
}

function Fx.trackTrail(p)
    p._trail = p._trail or {}
    local tr = p._trail
    table.insert(tr, 1, { p.x, p.y })
    local maxN = reduce() and 3 or 6
    while #tr > maxN do table.remove(tr) end
end

function Fx.drawTrail(p)
    local tr = p._trail
    if not tr or #tr < 2 then return end
    local c = TRAIL[p.type] or { 1, 0.97, 0.9 }
    local smoke = p.type == "cannonball" or p.type == "bomb"
    for i = 1, #tr - 1 do
        local a = (1 - i / #tr) * 0.7
        love.graphics.setColor(c[1], c[2], c[3], a)
        if smoke then
            love.graphics.circle("fill", tr[i + 1][1], tr[i + 1][2], 2 + i * 0.6, 10)
        else
            love.graphics.setLineWidth(math.max(1, 3 - i * 0.4))
            love.graphics.line(tr[i][1], tr[i][2], tr[i + 1][1], tr[i + 1][2])
        end
    end
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Placement marker: shape + badge + label so validity never relies on
-- color alone (Accessibility artboard, "Tower placement").
--   kind "valid"   solid ring + check badge + "Can build · cost"
--   kind "blocked" dashed ring + X badge + reason
--   kind "poor"    dotted ring + "!" badge + "Need N more"
------------------------------------------------------------------------

local function check(cx, cy, s, color)
    Theme.setColor(color)
    love.graphics.setLineWidth(2)
    love.graphics.line(cx - 4 * s, cy, cx - 1 * s, cy + 3 * s, cx + 4.5 * s, cy - 3.5 * s)
    love.graphics.setLineWidth(1)
end
Fx.check = check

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
        check(bx, by, 1, { 1, 1, 1, 1 })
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

function Fx.spawnMarker(cx, cy, t)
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
    love.graphics.line(cx - 5, cy - 6, cx + 6, cy, cx - 5, cy + 6)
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
function Fx.star(cx, cy, r, filled)
    local pts = {}
    for i = 0, 9 do
        local ang = -math.pi / 2 + i * math.pi / 5
        local rr = (i % 2 == 0) and r or r * 0.45
        pts[#pts + 1] = cx + math.cos(ang) * rr
        pts[#pts + 1] = cy + math.sin(ang) * rr
    end
    if filled then
        Theme.setColor(hex("#D9B158"))
        local tris = love.math.triangulate(pts)
        for _, t in ipairs(tris) do love.graphics.polygon("fill", t) end
        Theme.setColor(hex("#7A5618"))
    else
        love.graphics.setColor(0.54, 0.42, 0.2, 0.18)
        local tris = love.math.triangulate(pts)
        for _, t in ipairs(tris) do love.graphics.polygon("fill", t) end
        love.graphics.setColor(0.48, 0.34, 0.09, 0.6)
    end
    love.graphics.setLineWidth(1.4)
    love.graphics.setLineJoin("bevel")
    love.graphics.polygon("line", pts)
    love.graphics.setLineJoin("miter")
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

return Fx
