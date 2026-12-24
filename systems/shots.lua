-- What each tower shoots, as it is seen: the shot in flight, its trail and
-- the burst where it lands, one look per projectile type (docs/DESIGN.md
-- section 4). Drawing only: where a shot goes and what it does is in
-- systems/tower.lua.
--
--   Shots.draw(type, x, y, angle, age, scale, smite)
--   Shots.drawTrail(type, points, age, scale)   points: newest first, { x, y }
--   Shots.hit(type, x, y, angle, t, scale, seed, smite)   t: 0..1
--
-- Scale 1 is the map; the boss fight draws them larger. With Reduce motion
-- nothing spins or scatters, and trails are short.
local Fx = require 'systems.battle_fx'
local Theme = require 'systems.theme'

local Shots = {}
local lg = love.graphics
local cos, sin, pi = math.cos, math.sin, math.pi

local function still() return Theme.reduceMotion() end

local function set(c, a, k)
    k = k or 0
    lg.setColor(c[1] + (1 - c[1]) * k, c[2] + (1 - c[2]) * k, c[3] + (1 - c[3]) * k, a or 1)
end

-- A steady scatter: the same k and seed always give the same number 0..1
local function rnd(k, seed) return (sin(k * 12.9898 + (seed or 0) * 4.7) * 43758.5453) % 1 end

local function glow(x, y, r, c, a, k)
    set(c, a, k)
    Fx.soft(x, y, r, r)
end

-- A four pointed star
local function star(x, y, r, waist)
    lg.polygon("fill", x, y - r, x + r * waist, y, x, y + r, x - r * waist, y)
    lg.polygon("fill", x - r, y, x, y - r * waist, x + r, y, x, y + r * waist)
end

-- A ring of light growing from nothing
local function ring(x, y, r, w, c, a, squash)
    set(c, a, 0.2)
    lg.setLineWidth(math.max(0.8, w))
    lg.ellipse("line", x, y, math.max(0.1, r), math.max(0.1, r * (squash or 1)), 32)
    lg.setLineWidth(1)
end

-- Bits thrown out from a point: fn(x, y, angle, share of the way, k)
local function scatter(x, y, n, reach, t, seed, fn)
    local out = still() and 0.6 or 1 - (1 - t) ^ 2
    for k = 1, n do
        local ang = (k + rnd(k, seed) * 0.8) * 2 * pi / n
        local far = reach * out * (0.55 + 0.45 * rnd(k + 9, seed))
        fn(x + cos(ang) * far, y + sin(ang) * far, ang, k)
    end
end

------------------------------------------------------------------------
-- Trails. `p`: points, newest first; `s`: scale; `age`: seconds in flight
------------------------------------------------------------------------

-- A tapering band of light
local function ribbon(p, w, c, a, k)
    local n = #p
    local lx, ly, rx, ry
    for i = 1, n do
        -- the pieces share their edges, so no seam shows
        local b, d = p[math.max(1, i - 1)], p[math.min(n, i + 1)]
        local dx, dy = b[1] - d[1], b[2] - d[2]
        local h = math.max(0.3, w * (1 - (i - 1) / n)) / 2 / math.max(0.01, math.sqrt(dx * dx + dy * dy))
        local x1, y1, x2, y2 = p[i][1] - dy * h, p[i][2] + dx * h, p[i][1] + dy * h, p[i][2] - dx * h
        if i > 1 then
            set(c, a * (1 - (i - 2) / (n - 1)), k)
            lg.polygon("fill", lx, ly, x1, y1, x2, y2, rx, ry)
        end
        lx, ly, rx, ry = x1, y1, x2, y2
    end
end

-- Puffs that swell and thin out behind a round shot
local function smoke(p, w, a)
    for i = 2, #p do
        local q = i / #p
        lg.setColor(0.78, 0.75, 0.7, a * (1 - q * 0.85))
        Fx.soft(p[i][1], p[i][2] - q * w * 0.8, w * (0.7 + q), w * (0.7 + q))
    end
end

-- The band again, swaying across the path (phase shifts each strand)
local function strand(p, s, amp, phase, age, c, a)
    local q = {}
    for i = 1, #p do
        local b, d = p[math.max(1, i - 1)], p[math.min(#p, i + 1)]
        local dx, dy = b[1] - d[1], b[2] - d[2]
        local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
        local off = sin((still() and 0 or age * 14) - i * 0.75 + phase) * amp * s
        q[i] = { p[i][1] - dy / len * off, p[i][2] + dx / len * off }
    end
    ribbon(q, 2.4 * s, c, a, 0.15)
    return q[1]
end

------------------------------------------------------------------------
-- The shots. fly(s, age, smite) draws around 0, 0, flying to the right when
-- `turn` is set (else upright). arc: how high it is lobbed, as a share of
-- the way. tail: points of trail.
------------------------------------------------------------------------

local GOLD, SUN = { 1, 0.8, 0.3 }, { 1, 0.93, 0.6 }
local VIOLET, ICE = { 0.72, 0.36, 1 }, { 0.5, 0.82, 1 }
local SOUL, VOID = { 0.4, 0.95, 0.55 }, { 0.6, 0.28, 0.98 }
local FIRE, TEAL = { 1, 0.5, 0.14 }, { 0.3, 0.92, 0.85 }
local NIGHT = { 0.36, 0.42, 0.95 }
local WOOD, STEEL, FEATHER = { 0.4, 0.26, 0.13 }, { 0.84, 0.86, 0.88 }, { 0.95, 0.92, 0.84 }
local IRON, PALE = { 0.17, 0.17, 0.19 }, { 1, 0.97, 0.88 }

local KINDS = {}
Shots.KINDS = KINDS

-- Archer Tower: a slim feathered arrow
KINDS.arrow = {
    turn = true, arc = 0.07, tail = 7,
    trail = function(p, s) ribbon(p, 1.8 * s, PALE, 0.4) end,
    fly = function()
        set(WOOD); lg.setLineWidth(1.5); lg.line(-11, 0, 4, 0); lg.setLineWidth(1)
        set(STEEL); lg.polygon("fill", 8, 0, 2.5, -2.4, 3.8, 0, 2.5, 2.4)
        set(FEATHER)
        lg.polygon("fill", -12, 0, -14, -2.6, -8.5, -2.4, -6.5, 0)
        lg.polygon("fill", -12, 0, -6.5, 0, -8.5, 2.4, -14, 2.6)
    end,
    burst = function(x, y, ang, t, s, seed)
        local a = 1 - t
        lg.push(); lg.translate(x, y); lg.rotate(ang); lg.scale(s)
        set(WOOD, a); lg.setLineWidth(1.5); lg.line(-13, 0, -1, 0); lg.setLineWidth(1)
        set(FEATHER, a); lg.polygon("fill", -13, 0, -15, -2.6, -9.5, 0, -15, 2.6)
        lg.pop()
        scatter(x, y, 5, 12 * s, t, seed, function(bx, by, k)
            set(PALE, a); lg.setLineWidth(1.4 * s)
            lg.line(bx, by, bx + cos(k) * 4 * s * a, by + sin(k) * 4 * s * a)
        end)
        lg.setLineWidth(1)
    end,
}

-- Crossbow Tower: a short heavy bolt that punches flat and fast
KINDS.bolt = {
    turn = true, tail = 9,
    trail = function(p, s)
        lg.setBlendMode("add")
        ribbon(p, 4.5 * s, { 1, 0.75, 0.4 }, 0.25)
        ribbon(p, 1.6 * s, PALE, 0.6)
        lg.setBlendMode("alpha")
    end,
    fly = function()
        set({ 0.28, 0.17, 0.09 }); lg.setLineWidth(2.8); lg.line(-8, 0, 3, 0); lg.setLineWidth(1)
        set({ 0.66, 0.27, 0.16 })
        lg.polygon("fill", -9, -1, -11, -3.6, -4, -1.2); lg.polygon("fill", -9, 1, -11, 3.6, -4, 1.2)
        set({ 0.55, 0.57, 0.62 }); lg.polygon("fill", 9, 0, 2, -3.4, 2, 3.4)
        set(STEEL); lg.polygon("fill", 9, 0, 2, -3.4, 2, 0)
    end,
    burst = function(x, y, ang, t, s, seed)
        local a = 1 - t
        lg.setBlendMode("add")
        local far = (still() and 0.7 or math.min(1, t * 3)) * 20 * s
        Fx.streak(x - cos(ang) * 8 * s, y - sin(ang) * 8 * s, x + cos(ang) * far, y + sin(ang) * far, 3 * s * a, { 1, 0.8, 0.5 }, 2 * a)
        glow(x, y, 9 * s, { 1, 0.75, 0.4 }, 0.6 * a)
        lg.setBlendMode("alpha")
        scatter(x, y, 6, 15 * s, t, seed, function(bx, by, k)
            set({ 0.5, 0.33, 0.18 }, a); lg.setLineWidth(1.6 * s)
            lg.line(bx, by, bx + cos(k + t * 5) * 4 * s, by + sin(k + t * 5) * 4 * s)
        end)
        lg.setLineWidth(1)
    end,
}

-- A round iron shot, lit from the upper left
local function iron(r)
    lg.setColor(0, 0, 0, 0.5); lg.circle("fill", 0, 0, r + 0.8, 20)
    set(IRON); lg.circle("fill", 0, 0, r, 20)
    set({ 0.36, 0.36, 0.4 }); lg.circle("fill", -r * 0.22, -r * 0.24, r * 0.62, 16)
    set({ 0.72, 0.73, 0.78 }); lg.circle("fill", -r * 0.38, -r * 0.42, r * 0.24, 10)
end

-- Dirt, stones and smoke where a heavy shot lands
local function blast(x, y, t, s, seed, r, fire)
    local a = 1 - t
    scatter(x, y, 6, r * 0.8, t, seed, function(bx, by, _, k)
        lg.setColor(0.6, 0.55, 0.48, 0.55 * a)
        local w = r * (0.35 + 0.3 * t + 0.1 * rnd(k, seed))
        Fx.soft(bx, by - t * r * 0.5, w, w)
    end)
    lg.setBlendMode("add")
    local f = math.max(0, 1 - t * 1.9)
    glow(x, y, r * (0.8 + 0.5 * t), fire, f)
    glow(x, y, r * 0.45, fire, f, 0.7)
    lg.setBlendMode("alpha")
    local drop = still() and 0 or (t * 2 - 0.6) * t * r
    scatter(x, y, 7, r * 1.15, t, seed + 3, function(bx, by, ang, k)
        local w = (1.2 + 1.3 * rnd(k, seed)) * s
        lg.setColor(0.3, 0.24, 0.18, math.min(1, 2 * a))
        lg.push(); lg.translate(bx, by + drop); lg.rotate(ang + t * 6)
        lg.rectangle("fill", -w, -w, 2 * w, 2 * w); lg.pop()
    end)
end

-- Cannon Tower: an iron ball trailing powder smoke
KINDS.cannonball = {
    arc = 0.14, tail = 9, shadow = 4.5,
    trail = function(p, s) smoke(p, 5 * s, 0.6) end,
    fly = function() iron(4.8) end,
    burst = function(x, y, _, t, s, seed) blast(x, y, t, s, seed, 16 * s, { 1, 0.66, 0.3 }) end,
}

-- Bombard Tower: a bomb lobbed high, its fuse spitting sparks
KINDS.bomb = {
    arc = 0.34, tail = 10, shadow = 6,
    trail = function(p, s, age)
        smoke(p, 4.5 * s, 0.45)
        lg.setBlendMode("add")
        for i = 1, #p, 2 do
            glow(p[i][1] + (rnd(i, math.floor(age * 20)) - 0.5) * 6 * s, p[i][2], 3.5 * s, FIRE, 0.8 * (1 - i / #p), 0.3)
        end
        lg.setBlendMode("alpha")
    end,
    fly = function(age)
        lg.push(); lg.rotate(still() and 0.4 or age * 7)
        iron(6)
        set({ 0.45, 0.43, 0.42 }); lg.rectangle("fill", -2, -7.6, 4, 2.6)
        set({ 0.75, 0.62, 0.42 }); lg.setLineWidth(1.3); lg.line(0, -7.5, 1.5, -10, 4, -10.5); lg.setLineWidth(1)
        lg.setBlendMode("add")
        local w = still() and 5 or 4 + 2 * rnd(math.floor(age * 30))
        glow(4, -10.5, w * 1.5, FIRE, 1); glow(4, -10.5, w * 0.7, SUN, 1, 0.6)
        lg.setBlendMode("alpha"); lg.pop()
    end,
    burst = function(x, y, _, t, s, seed)
        blast(x, y, t, s, seed, 25 * s, FIRE)
        lg.setBlendMode("add")
        scatter(x, y, 9, 34 * s, t, seed + 5, function(bx, by, ang)
            Fx.streak(bx - cos(ang) * 9 * s, by - sin(ang) * 9 * s, bx, by, 1.4 * s, FIRE, 2 * (1 - t))
        end)
        lg.setBlendMode("alpha")
    end,
}

-- Holy Guardian: a small turning sun with a halo
KINDS.holy = {
    tail = 9,
    trail = function(p, s)
        lg.setBlendMode("add")
        ribbon(p, 6 * s, GOLD, 0.35)
        for i = 3, #p, 3 do set(SUN, 0.8 * (1 - i / #p)); star(p[i][1], p[i][2] + (i % 2 == 0 and 3 or -3) * s, 3 * s, 0.25) end
        lg.setBlendMode("alpha")
    end,
    fly = function(age)
        lg.setBlendMode("add")
        glow(0, 0, 13, GOLD, 0.9)
        lg.push(); lg.rotate(still() and 0 or age * 5)
        set(SUN, 0.95); star(0, 0, 9, 0.2)
        lg.rotate(pi / 4); set(GOLD, 0.9); star(0, 0, 6.5, 0.22); lg.pop()
        ring(0, 0, 6.5, 1.1, SUN, 0.9)
        glow(0, 0, 5, SUN, 1, 0.8)
        lg.setBlendMode("alpha")
    end,
    burst = function(x, y, _, t, s)
        local a, g = 1 - t, still() and 0.8 or 1 - (1 - t) ^ 3
        lg.setBlendMode("add")
        -- the sun breaks open: twelve rays, long and short
        glow(x, y, 20 * s, GOLD, 0.8 * a)
        glow(x, y, 9 * s, SUN, a, 0.7)
        for k = 0, 11 do
            local ang = k * pi / 6
            local ux, uy, far = cos(ang), sin(ang), (k % 2 == 0 and 21 or 14) * s
            Fx.streak(x + ux * far, y + uy * far, x + ux * (4 + 9 * g) * s, y + uy * (4 + 9 * g) * s, 1.9 * s * a, GOLD, 2.4 * a)
        end
        lg.setBlendMode("alpha")
    end,
}

-- Light Bringer: a lance of light; a smite is a great one
KINDS.light = {
    turn = true, tail = 12,
    trail = function(p, s, _, smite)
        lg.setBlendMode("add")
        ribbon(p, (smite and 10 or 5) * s, SUN, 0.35)
        ribbon(p, (smite and 4 or 2) * s, SUN, 0.7, 0.6)
        lg.setBlendMode("alpha")
    end,
    fly = function(_, smite)
        local k = smite and 1.7 or 1
        lg.setBlendMode("add")
        glow(0, 0, 11 * k, SUN, 0.8)
        set(SUN, 0.8); lg.polygon("fill", 13 * k, 0, 0, -2.8 * k, -17 * k, 0, 0, 2.8 * k)
        lg.setColor(1, 1, 1, 1); lg.polygon("fill", 11 * k, 0, 1, -1.3 * k, -11 * k, 0, 1, 1.3 * k)
        if smite then set(SUN, 0.9); star(3, 0, 13, 0.14) end
        lg.setBlendMode("alpha")
    end,
    burst = function(x, y, _, t, s, _, smite)
        local a, k = 1 - t, smite and 1.8 or 1
        Fx.pillar(x, y + 8 * s, 13 * k * s, (smite and 75 or 34) * s, t, SUN)
        lg.setBlendMode("add")
        glow(x, y, 15 * k * s, SUN, 0.8 * a)
        lg.setColor(1, 1, 1, a); star(x, y, 13 * k * s * (0.6 + 0.4 * a), 0.12)
        lg.setBlendMode("alpha")
    end,
}

-- Magic Tower: a violet orb with two sparks circling it
KINDS.magic = {
    tail = 10,
    trail = function(p, s, age)
        lg.setBlendMode("add")
        ribbon(p, 7 * s, VIOLET, 0.35)
        strand(p, s, 4, 0, age, { 1, 0.55, 0.95 }, 0.7)
        lg.setBlendMode("alpha")
    end,
    fly = function(age)
        set({ 0.3, 0.08, 0.5 }, 0.9); lg.circle("fill", 0, 0, 5.2, 18)
        lg.setBlendMode("add")
        glow(0, 0, 12, VIOLET, 0.9); glow(-1, -1, 4.5, VIOLET, 1, 0.7)
        for k = 0, 1 do
            local ang = (still() and 0.6 or age * 11) + k * pi
            glow(cos(ang) * 8.5, sin(ang) * 4.5, 3.6, { 1, 0.6, 0.95 }, 1, 0.5)
        end
        lg.setBlendMode("alpha")
    end,
    burst = function(x, y, _, t, s, seed)
        local a, g = 1 - t, still() and 0.8 or 1 - (1 - t) ^ 2
        lg.setBlendMode("add")
        glow(x, y, 17 * s, VIOLET, 0.9 * a)
        ring(x, y, 16 * g * s, 2 * s * a, VIOLET, a)
        for k = 1, 7 do
            local ang = k * 2 * pi / 7 + (still() and 0 or t * 3.5) + seed
            glow(x + cos(ang) * 18 * g * s, y + sin(ang) * 18 * g * s, 4 * s * (0.4 + 0.6 * a), { 1, 0.6, 0.95 }, a, 0.4)
        end
        lg.setBlendMode("alpha")
    end,
}

-- A sliver of ice pointing right, w long
local function shard(w, a)
    set({ 0.3, 0.62, 0.95 }, a); lg.polygon("fill", w, 0, 0, -w * 0.32, -w * 0.8, 0, 0, w * 0.32)
    set({ 0.86, 0.96, 1 }, a); lg.polygon("fill", w, 0, 0, -w * 0.32, -w * 0.8, 0)
end

-- Frost Tower: a shard of ice shedding snow
KINDS.frost = {
    turn = true, tail = 10,
    trail = function(p, s, age)
        lg.setBlendMode("add")
        ribbon(p, 5 * s, ICE, 0.3)
        lg.setBlendMode("alpha")
        for i = 2, #p, 2 do
            local seed = still() and 0 or math.floor(age * 12)
            lg.setColor(0.93, 0.98, 1, 0.9 * (1 - i / #p))
            lg.circle("fill", p[i][1] + (rnd(i, seed) - 0.5) * 9 * s, p[i][2] + (rnd(i + 5, seed) - 0.3) * 8 * s, 1.2 * s, 8)
        end
    end,
    fly = function()
        lg.setBlendMode("add"); glow(0, 0, 13, ICE, 0.7); lg.setBlendMode("alpha")
        lg.push(); lg.translate(-4, -2.5); lg.rotate(-0.4); shard(6, 0.9); lg.pop()
        lg.push(); lg.translate(-4, 2.5); lg.rotate(0.4); shard(6, 0.9); lg.pop()
        shard(11, 1)
    end,
    burst = function(x, y, _, t, s, seed)
        local a, g = 1 - t, still() and 0.8 or 1 - (1 - t) ^ 3
        lg.setBlendMode("add"); glow(x, y, 18 * s, ICE, 0.7 * a); lg.setBlendMode("alpha")
        -- a snowflake opens
        lg.setColor(0.9, 0.97, 1, a); lg.setLineWidth(1.7 * s)
        local r = 15 * g * s
        for k = 0, 5 do
            local ang = k * pi / 3 + seed
            local ux, uy = cos(ang), sin(ang)
            lg.line(x, y, x + ux * r, y + uy * r)
            for side = -1, 1, 2 do
                local b = ang + side * 0.7
                lg.line(x + ux * r * 0.55, y + uy * r * 0.55, x + ux * r * 0.55 + cos(b) * r * 0.32, y + uy * r * 0.55 + sin(b) * r * 0.32)
            end
        end
        lg.setLineWidth(1)
        scatter(x, y, 5, 22 * s, t, seed, function(bx, by, ang)
            lg.push(); lg.translate(bx, by); lg.rotate(ang); shard(4.5 * s, a); lg.pop()
        end)
    end,
}

-- Soul Harvester: a howling spirit, green fire streaming behind it
KINDS.soul = {
    turn = true, tail = 12,
    trail = function(p, s, age)
        lg.setBlendMode("add")
        ribbon(p, 8 * s, SOUL, 0.3)
        strand(p, s, 3.5, 0, age, SOUL, 0.6)
        strand(p, s, 3.5, pi, age, SOUL, 0.6)
        lg.setBlendMode("alpha")
    end,
    fly = function(age)
        local w = still() and 0 or sin(age * 20)
        lg.setBlendMode("add"); glow(-1, 0, 14, SOUL, 0.8); lg.setBlendMode("alpha")
        set({ 0.72, 1, 0.8 }, 0.95)
        lg.polygon("fill", 1, -5, -9, -4 + w, -6, -1.5, -14, w * 1.5, -6, 1.5, -9, 4 + w, 1, 5)
        lg.circle("fill", 1.5, 0, 5.4, 18)
        lg.setColor(0.03, 0.2, 0.1, 1)
        lg.ellipse("fill", 2.6, -2.2, 1.7, 1.3, 10); lg.ellipse("fill", 2.6, 2.2, 1.7, 1.3, 10)
        lg.ellipse("fill", 5.3, 0, 0.9, 1.2, 8)
    end,
    burst = function(x, y, _, t, s, seed)
        local a, up = 1 - t, still() and 0.5 or t
        lg.setBlendMode("add")
        glow(x, y, 17 * s, SOUL, 0.8 * a)
        for k = -1, 1 do
            for j = 0, 4 do
                local q = j / 4
                glow(x + (k * 8 + sin(q * 4 + t * 7 + k + seed) * 4) * s, y - (up * 24 * (1 - 0.25 * math.abs(k)) + q * -14) * s,
                    (6.5 - 4 * q) * s, SOUL, a * (1 - q * 0.6), 0.35 * (1 - q))
            end
        end
        lg.setBlendMode("alpha")
    end,
}

-- Void Walker: a hole in the air with light falling into it
KINDS.void = {
    tail = 10,
    trail = function(p, s)
        ribbon(p, 7 * s, { 0.12, 0.03, 0.22 }, 0.55)
        lg.setBlendMode("add"); ribbon(p, 3 * s, VOID, 0.6); lg.setBlendMode("alpha")
    end,
    fly = function(age)
        lg.setBlendMode("add"); glow(0, 0, 15, VOID, 1); lg.setBlendMode("alpha")
        local turn = still() and 0 or -age * 9
        for k = 0, 2 do
            for j = 0, 5 do
                local ang = turn + k * 2 * pi / 3 + j * 0.28
                set(VOID, 1 - j * 0.14, 0.55 - j * 0.08)
                lg.circle("fill", cos(ang) * (5.2 + j * 0.75), sin(ang) * (5.2 + j * 0.75), 1.7 - j * 0.2, 8)
            end
        end
        lg.setColor(0.04, 0, 0.09, 1); lg.circle("fill", 0, 0, 4.6, 18)
        ring(0, 0, 4.8, 1.1, VOID, 1)
    end,
    burst = function(x, y, _, t, s, seed)
        -- everything is drawn in, then it snaps shut
        local a, r = 1 - t, (still() and 0.5 or 1 - t) * 20 * s
        lg.setColor(0.04, 0, 0.09, 0.85 * a); Fx.soft(x, y, 13 * s, 13 * s)
        lg.setBlendMode("add")
        ring(x, y, r, 2.2 * s, VOID, math.min(1, 0.3 + t))
        for k = 1, 8 do
            local ang = k * pi / 4 + seed + (still() and 0 or t * 2.4)
            Fx.streak(x + cos(ang) * (r + 9 * s * a), y + sin(ang) * (r + 9 * s * a), x + cos(ang) * r, y + sin(ang) * r, 1.6 * s, VOID, 2.2 * a)
        end
        if t > 0.6 then glow(x, y, 14 * s, VOID, (1 - t) * 2.5, 0.5) end
        lg.setBlendMode("alpha")
    end,
}

-- Balance Keeper: sun and moon turning as one disc
local function halves(r, a)
    set(GOLD, a, 0.25); lg.arc("fill", 0, 0, r, -pi / 2, pi / 2, 16)
    set({ 0.16, 0.18, 0.5 }, a); lg.arc("fill", 0, 0, r, pi / 2, 3 * pi / 2, 16)
    set(GOLD, a, 0.25); lg.circle("fill", 0, -r / 2, r / 2, 12)
    set({ 0.16, 0.18, 0.5 }, a); lg.circle("fill", 0, r / 2, r / 2, 12)
    set({ 0.16, 0.18, 0.5 }, a); lg.circle("fill", 0, -r / 2, r * 0.16, 8)
    set(GOLD, a, 0.6); lg.circle("fill", 0, r / 2, r * 0.16, 8)
end
KINDS.balance = {
    tail = 10,
    trail = function(p, s, age)
        lg.setBlendMode("add")
        strand(p, s, 4, 0, age, GOLD, 0.8)
        strand(p, s, 4, pi, age, NIGHT, 0.95)
        lg.setBlendMode("alpha")
    end,
    fly = function(age)
        lg.setBlendMode("add"); glow(0, 0, 13, SUN, 0.75); lg.setBlendMode("alpha")
        lg.push(); lg.rotate(still() and 0.5 or age * 12)
        halves(6, 1)
        lg.pop()
        set(PALE, 0.9); lg.setLineWidth(1); lg.circle("line", 0, 0, 6.3, 20)
    end,
    burst = function(x, y, ang, t, s)
        local a, g = 1 - t, still() and 0.8 or 1 - (1 - t) ^ 3
        lg.setBlendMode("add")
        glow(x, y, 15 * s, SUN, 0.6 * a)
        lg.push(); lg.translate(x, y); lg.rotate(ang + (still() and 0 or t * 3))
        lg.setLineWidth(3.2 * s * a + 0.5)
        set(GOLD, a, 0.2); lg.arc("line", "open", 0, 0, 18 * g * s, -pi / 2 + 0.25, pi / 2 - 0.25, 18)
        set(NIGHT, a, 0.2); lg.arc("line", "open", 0, 0, 18 * g * s, pi / 2 + 0.25, 3 * pi / 2 - 0.25, 18)
        lg.setLineWidth(1); lg.pop()
        set(PALE, a); star(x, y, 9 * s * a, 0.2)
        lg.setBlendMode("alpha")
    end,
}

-- Harmony Weaver: three threads of light braided into one
local THREADS = { TEAL, GOLD, { 0.85, 0.45, 1 } }
KINDS.harmony = {
    tail = 14,
    trail = function(p, s, age)
        lg.setBlendMode("add")
        for k = 1, 3 do
            local head = strand(p, s, 5, k * 2 * pi / 3, age, THREADS[k], 0.85)
            glow(head[1], head[2], 5 * s, THREADS[k], 1, 0.35)
        end
        lg.setBlendMode("alpha")
    end,
    fly = function()
        lg.setBlendMode("add"); glow(0, 0, 10, TEAL, 0.6); glow(0, 0, 4, PALE, 0.9); lg.setBlendMode("alpha")
    end,
    burst = function(x, y, _, t, s)
        lg.setBlendMode("add")
        glow(x, y, 14 * s, TEAL, 0.7 * (1 - t))
        for k = 1, 3 do
            local q = still() and 0.7 or math.max(0, math.min(1, t * 1.5 - (k - 1) * 0.22))
            if q > 0 then ring(x, y, (5 + 15 * q) * s, 2 * s, THREADS[k], (1 - t) * (1.2 - q * 0.6)) end
        end
        lg.setBlendMode("alpha")
    end,
}

------------------------------------------------------------------------

Shots.HIT_TIME = 0.38

-- How high above its path a lobbed shot is, f (0..1) of the way along
function Shots.lob(type, reach, f)
    local k = KINDS[type]
    if not k or not k.arc or f >= 1 or still() then return 0 end
    return k.arc * reach * 4 * f * (1 - f)
end

function Shots.tail(type)
    if still() then return 3 end
    return KINDS[type] and KINDS[type].tail or 6
end

function Shots.drawTrail(type, points, age, scale, smite)
    local k = KINDS[type]
    if not k or not points or #points < 2 then return end
    k.trail(points, scale or 1, age or 0, smite)
    lg.setColor(1, 1, 1, 1)
end

function Shots.draw(type, x, y, angle, age, scale, smite)
    local k = KINDS[type]
    if not k then return end
    lg.push()
    lg.translate(x, y)
    if k.turn then lg.rotate(angle) end
    lg.scale(scale or 1)
    k.fly(age or 0, smite)
    lg.pop()
    lg.setColor(1, 1, 1, 1)
end

-- The shadow of a shot lobbed over the ground
function Shots.shadow(type, x, y, scale)
    local w = KINDS[type] and KINDS[type].shadow
    if not w then return end
    lg.setColor(0, 0, 0, 0.3)
    lg.ellipse("fill", x, y, w * (scale or 1), w * 0.5 * (scale or 1), 16)
    lg.setColor(1, 1, 1, 1)
end

function Shots.hit(type, x, y, angle, t, scale, seed, smite)
    local k = KINDS[type]
    if not k or t < 0 or t >= 1 then return end
    k.burst(x, y, angle or 0, t, scale or 1, seed or 0, smite)
    lg.setColor(1, 1, 1, 1)
end

return Shots
