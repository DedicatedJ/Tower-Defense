-- How the balance bot spends gold and crowns (tests/foes.lua "play"; not a
-- suite). It weighs every tower on every open spot, and every rank it could
-- raise, by the lives each saves per gold, as a player who knows the map
-- would.
--
-- For each wave still to come, on each road and flight line: the damage the
-- towers can deal while that wave passes, against its health (with the wave's
-- Armor and Ward). A wave far from covered is worth a lot, one that is well
-- covered almost nothing. On top of a tower's own damage:
--   slow      foes stay longer, so every tower there does more
--   blessing  a Holy Guardian raises the towers in its reach
--   splash, chains   by how many foes walk that close together
--   blight    full damage per second, except to foes immune to it
--   healthy   Balance Keeper: the first 30% of a foe's health at its bonus
--
-- Not weighed: the champion, shields, healers, summons, split-offs, towers
-- sapped or scorched, Soul Harvester gold.

local Tiers = require 'data.tower_tiers'
local Treasury = require 'systems.treasury'

local Bot = {}
Bot.__index = Bot

-- Flyers count double: the champion never holds them, so towers alone must
-- kill them
Bot.AIR_WEIGHT = 2
-- How fast a wave stops mattering as the towers' damage outgrows its health:
-- what is left of its weight is exp(-CARE * damage / health)
Bot.CARE = 1
-- Buy now rather than save up when the best affordable choice is worth at
-- least this share of the best one, per gold
Bot.PATIENCE = 0.5

-- A faction mix: no tower type takes more than this share of a battle's gold,
-- after the first MIX_AFTER gold. Without it the bot puts nearly all of it
-- into the cheapest tower, the best value on most maps (BOT_MIX=1: no cap)
Bot.PATH = os.getenv("BOT_PATH")
Bot.MIX = tonumber(os.getenv("BOT_MIX") or "0.5")
Bot.MIX_AFTER = 500

local RADII = { 60, 70, 80, 90 } -- splash and chain reaches the towers have

local STEP = 32 -- world px between samples of a line

-- The lines foes take: each road, and each entrance's straight flight line.
-- { air, lane, samples = { { x, y } }, step, waves, near }; waves are the
-- groups still to come on it:
-- { health, speed, lasts (s from first to last foe), lives, p, m, d (share of
-- a physical, magic or blight hit that counts), hidden }
function Bot.lines(g, levelId, from)
    local Enemy, Waves, Level = require 'systems.enemy', require 'data.waves', require 'systems.level'
    local step = require('states.game').WAVE_HP_STEP
    local n = #g.map.roads
    local out, airHs, allHs = {}, 0, 0
    for i = 1, n do
        for _, air in ipairs({ false, true }) do
            local road = air and Level.straight(g.map, i) or g.map.roads[i]
            local k = math.max(1, math.ceil(road:length() / STEP))
            local l = { air = air, lane = i, step = road:length() / k, samples = {}, waves = {}, near = {}, hs = 0 }
            for d = 0, k do
                local x, y = road:pointAt(road:length() * d / k)
                l.samples[#l.samples + 1] = { x = x, y = y }
            end
            out[#out + 1] = l
        end
    end
    local turn = 0
    for w = 1, g.maxWaves do
        local hp = 1 + step * math.max(0, w - 1)
        local t, wave, groups = 0, {}, {}
        for _, e in ipairs(Waves.queue(levelId, w)) do
            t = t + e.d
            local lane = e.l
            if not lane then turn = turn % n + 1; lane = turn end -- as GameState:spawnEnemy
            local def = Enemy.types[e.t]
            if def then wave[#wave + 1] = { def = def, line = out[2 * lane - (def.flying and 0 or 1)], t = t } end
        end
        for _, a in ipairs(w >= from and wave or {}) do
            local def, l = a.def, a.line
            local health = def.health * hp
            local hs = health / math.max(1, def.speed)
            local key = l.lane .. (l.air and "a" or def.stealth and "h" or "g")
            local b = groups[key]
            if not b then
                b = { health = 0, hs = 0, lives = 0, p = 0, m = 0, d = 0, t0 = a.t, hidden = def.stealth and true or false }
                groups[key] = b
                l.waves[#l.waves + 1] = b
            end
            b.health, b.hs, b.lasts = b.health + health, b.hs + hs, a.t - b.t0
            b.lives = b.lives + (def.damage or 1) * (l.air and Bot.AIR_WEIGHT or 1)
            b.p = b.p + health * (1 - (def.armor or 0))
            b.m = b.m + health * (1 - (def.magicResist or 0))
            b.d = b.d + (def.dotImmune and 0 or health)
            l.hs, allHs = l.hs + hs, allHs + hs
            if l.air then airHs = airHs + hs end
            -- foes that walk within each reach of this one
            for _, r in ipairs(RADII) do
                local near = 0
                for _, o in ipairs(wave) do
                    if o ~= a and o.line == l and math.abs(o.t - a.t) * def.speed <= r then near = near + 1 end
                end
                l.near[r] = (l.near[r] or 0) + near * hs
            end
        end
        for _, b in pairs(groups) do
            b.speed, b.all = b.health / b.hs, 1
            b.p, b.m, b.d = b.p / b.health, b.m / b.health, b.d / b.health
        end
    end
    for _, l in ipairs(out) do
        for _, r in ipairs(RADII) do l.near[r] = l.hs > 0 and (l.near[r] or 0) / l.hs or 0 end
    end
    return out, allHs > 0 and airHs / allHs or 0
end

function Bot.new(g, levelId)
    local self = setmetatable({ g = g, levelId = levelId }, Bot)
    self.open = require('systems.level').openSpots(g.map, 16)
    self.ids = {}
    for id in pairs(g.towerData) do self.ids[#self.ids + 1] = id end
    table.sort(self.ids, function(a, b)
        local ca, cb = g.towerData[a].cost, g.towerData[b].cost
        if ca ~= cb then return ca < cb end
        return a < b
    end)
    -- the tower that sees hidden foes
    for _, id in ipairs(self.ids) do
        local s = g.towerData[id].special
        if s and s.detects then self.detector = id end
    end
    self.spent = {} -- gold put into each tower type this battle
    return self
end

-- What a shot of this tower does, from its data or a built tower's fields
local function shot(t)
    local s = type(t.special) == "table" and t.special or {}
    local function f(k) if t[k] ~= nil then return t[k] end return s[k] end
    local rate = 1 / math.max(0.05, t.attackSpeed or 1)
    local dps = (t.damage or 0) * rate
    if f("smiteMult") then dps = dps * (1 + (f("smiteMult") - 1) / f("smiteEvery")) end
    if f("healthyMult") then dps = dps * (1 + (f("healthyMult") - 1) * (1 - (f("healthyAt") or 0.7))) end
    local kind = require('systems.enemy').damageKind(t.projectileType) == "physical" and "p" or "m"
    -- rank III paths (data/tower_tiers.lua), from the tower's own fields
    local bias = 1
    if t.execute then bias = bias / (1 - t.execute) end
    if t.interest then bias = bias * 1.1 end
    return { dps = dps * bias, kind = kind, pen = t.pen, volley = t.volley, cone = t.cone, pierce = t.pierce,
        pierceShare = t.pierce and f("smiteMult") and f("smiteMult") / (f("smiteEvery") - 1 + f("smiteMult")) or 1,
        frail = t.frail, frailFor = t.frailTime, field = t.field, plague = t.plague, auraSlow = t.auraSlow,
        hold = (t.freezeChance or 0) * (t.freezeTime or 0) + (t.stun and t.stun * math.min(1, (t.stun + t.stunRest) * rate) or 0),
        holdAll = t.stun ~= nil, back = (t.throwChance or 0) * (t.throwBack or 0),
        limp = t.limp, range = t.range or 0, rate = rate, detects = f("detects"),
        splash = f("aoeRadius"), splashMult = f("aoeDamageMultiplier") or 0.5,
        chain = f("chain"), chainRange = f("chainRange"), falloff = f("chainFalloff") or 0.7,
        blight = f("dotDamage"), slow = f("slowAmount"), slowFor = f("slowDuration"),
        aura = f("aura"), auraRange = f("auraRange") or 120 }
end

local function nearest(near, r)
    local best
    for _, k in ipairs(RADII) do if not best or math.abs(k - r) < math.abs(best - r) then best = k end end
    return near[best] or 0
end

local function within(ax, ay, bx, by, r) return (ax - bx) ^ 2 + (ay - by) ^ 2 <= r * r end

-- Damage per second on foes of this line, before Armor and Ward, and how
-- much longer its slow keeps them (0.5 = half as long again)
local function onLine(s, l)
    local dps = s.dps
    if s.splash then dps = dps * (1 + s.splashMult * 0.75 * nearest(l.near, s.splash)) end
    if s.chain then
        local n, add, m = math.min(s.chain, nearest(l.near, s.chainRange or 90)), 0, 1
        for k = 1, math.ceil(n) do m = m * s.falloff; add = add + m * math.min(1, n - k + 1) end
        dps = dps * (1 + add)
    end
    local near = nearest(l.near, 90)
    local inside = near * s.range / 90 -- other foes in reach
    if s.volley then dps = dps * (1 + math.min(s.volley - 1, inside)) end
    if s.cone then dps = dps * (1 + 0.5 * inside) end
    if s.pierce then dps = dps * (1 + s.pierceShare * 0.4 * inside) end
    if s.field and s.field.dps and not l.air then
        dps = dps + s.field.dps * math.min(1, s.field.time * s.rate) * 0.6 * (1 + nearest(l.near, 60) * 0.6)
    end
    local gain = 0
    if s.slow and s.slow < 1 then
        -- shots go to one foe at a time: the share of the foes in reach it
        -- can keep slowed
        local inReach = 1 + nearest(l.near, 90) * s.range / 90
        gain = s.slow / (1 - s.slow) * math.min(1, (s.slowFor or 0) * s.rate / inReach)
    end
    if s.auraSlow then gain = math.max(gain, s.auraSlow / (1 - s.auraSlow) * math.min(1, s.auraRange / s.range)) end
    if s.field and s.field.slow and not l.air then
        gain = gain + s.field.slow / (1 - s.field.slow) * math.min(1, 2 * s.field.radius / s.range) * 0.5
    end
    if s.hold > 0 then gain = gain + s.hold * s.rate / (s.holdAll and 1 or 1 + inside) end
    if s.back > 0 and not l.air then gain = gain + s.back / (2 * s.range) * s.rate end
    if s.limp then gain = gain + 0.5 * s.limp / (1 - s.limp) * math.min(1, 2 * s.rate / (1 + inside)) end
    return dps, gain
end

-- The battle as it stands: the towers, the slow on each sample, and what a
-- point of damage is worth on each line now
function Bot:refresh()
    local g = self.g
    local from = g.wave + (g.waveInProgress and 0 or 1)
    if self.from ~= from then
        self.lines, self.from = Bot.lines(g, self.levelId, from), from
        self.options = nil
    end
    if self.options then return end
    self.shots = {}
    for i, t in ipairs(g.towers) do
        local s = shot(t)
        s.x, s.y = t:getCenter()
        s.bless = 1
        self.shots[i] = s
    end
    for _, a in ipairs(self.shots) do
        if a.aura then
            for _, s in ipairs(self.shots) do
                if s ~= a and within(a.x, a.y, s.x, s.y, a.auraRange) then s.bless = s.bless * (1 + a.aura) end
            end
        end
    end
    for _, l in ipairs(self.lines) do
        if #l.waves > 0 then self:weigh(l) end
    end
    for _, s in ipairs(self.shots) do s.does = self:does(s, s.x, s.y, s.bless) end
end

-- One line: slow and sight on its samples, the damage each coming wave would
-- take, and from that the worth of more. Fills
--   l.pass  worth of 1 dps for each px of the line it reaches
--   l.stay  worth of 1 dps that reaches the line at all (a long wave keeps
--           passing even a short reach)
-- each { p, m, d }, and { p, m, d } again under `hidden` for unseen foes
function Bot:weigh(l)
    for _, c in ipairs(l.samples) do
        c.slow, c.seen, c.sum = 0, false, 0
        for _, s in ipairs(self.shots) do
            if within(c.x, c.y, s.x, s.y, s.range) then
                local _, gain = onLine(s, l)
                if gain > c.slow then c.slow = gain end
            end
            if s.detects and within(c.x, c.y, s.x, s.y, s.range + 70) then c.seen = true end
        end
    end
    -- px each tower reaches, slow counted as more px
    local reach = {}
    for i, s in ipairs(self.shots) do
        local px, seen = 0, 0
        for _, c in ipairs(l.samples) do
            if within(c.x, c.y, s.x, s.y, s.range) then
                px = px + l.step * (1 + c.slow)
                if c.seen then seen = seen + l.step * (1 + c.slow) end
            end
        end
        reach[i] = { px, seen }
    end
    local function zero() return { p = 0, m = 0, d = 0, all = 0 } end
    l.pass, l.stay, l.hidden = zero(), zero(), { pass = zero(), stay = zero(), any = false }
    for _, b in ipairs(l.waves) do
        local dealt = 0
        for i, s in ipairs(self.shots) do
            local px = reach[i][b.hidden and 2 or 1]
            if px > 0 then
                dealt = dealt + (onLine(s, l) * b[s.pen and "all" or s.kind] + (s.blight or 0) * b.d) * s.bless * (px / b.speed + b.lasts)
            end
        end
        local worth = b.lives / b.health * math.exp(-Bot.CARE * dealt / b.health)
        local into = b.hidden and l.hidden or l
        if b.hidden then l.hidden.any = true end
        for k in pairs(into.pass) do
            into.pass[k] = into.pass[k] + worth * b[k] / b.speed
            into.stay[k] = into.stay[k] + worth * b[k] * b.lasts
        end
    end
    -- worth of what already stands at each sample (a better slow scales it)
    for _, s in ipairs(self.shots) do
        local dps = onLine(s, l)
        for _, c in ipairs(l.samples) do
            if within(c.x, c.y, s.x, s.y, s.range) then
                c.sum = c.sum + self:per(s, l, "pass", dps, c.seen) * s.bless * l.step
            end
        end
    end
end

-- Worth of a tower's damage on line l, by px ("pass") or by presence ("stay")
function Bot:per(s, l, how, dps, seen)
    local w, h = l[how], seen and l.hidden.any and l.hidden[how]
    -- a shot that ignores Ward does what an unresisted one does
    local kind = s.pen and "all" or s.kind
    local v = dps * (w[kind] + (h and h[kind] or 0))
    if s.blight then v = v + s.blight * (s.plague and 1.5 or 1) * (w.d + (h and h.d or 0)) end
    return v
end

-- Worth of tower `s` standing at x, y
function Bot:does(s, x, y, bless)
    local total = 0
    for _, l in ipairs(self.lines) do
        if #l.waves > 0 then
            local dps, gain, any, sees, plain, lit
            local near = nearest(l.near, 90)
            for _, c in ipairs(l.samples) do
                if within(c.x, c.y, x, y, s.range) then
                    if not any then
                        any = true
                        dps, gain = onLine(s, l)
                        plain = self:per(s, l, "pass", dps, false) * bless * l.step
                        lit = self:per(s, l, "pass", dps, true) * bless * l.step
                    end
                    local seen = c.seen or s.detects
                    sees = sees or seen
                    total = total + (seen and lit or plain) * (1 + math.max(gain, c.slow))
                    if gain > c.slow then total = total + c.sum * (gain - c.slow) end
                    if s.frail then
                        local hit = math.min(1, s.frailFor * s.rate * (1 + math.min(s.chain or 0, near)) / (1 + near * s.range / 90))
                        total = total + c.sum * s.frail * hit
                    end
                end
            end
            if any then total = total + self:per(s, l, "stay", dps, sees) * bless end
        end
    end
    return total
end

-- What tower `s` at x, y adds. `old`: the same tower before a rank
function Bot:adds(s, x, y, old)
    local bless = old and old.bless or 1
    if not old then
        for _, a in ipairs(self.shots) do
            if a.aura and within(a.x, a.y, x, y, a.auraRange) then bless = bless * (1 + a.aura) end
        end
    end
    local total = self:does(s, x, y, bless) - (old and old.does or 0)
    local extra = s.aura and (old and (1 + s.aura) / (1 + (old.aura or 0)) - 1 or s.aura) or 0
    if extra > 0 then
        for _, o in ipairs(self.shots) do
            if o ~= old and within(o.x, o.y, x, y, s.auraRange) then total = total + o.does * extra end
        end
    end
    return total
end

-- The best open spot for a tower type: { id, x, y, cost, adds }
function Bot:bestSpot(id)
    local Level = require 'systems.level'
    local data = self.g.towerData[id]
    local s = shot(data)
    local best
    for _, p in ipairs(self.open) do
        local free = true
        for _, t in ipairs(self.shots) do
            if (t.x - p[1]) ^ 2 + (t.y - p[2]) ^ 2 < Level.TOWER_SPACING ^ 2 then free = false; break end
        end
        if free then
            local v = self:adds(s, p[1], p[2])
            if not best or v > best.adds then best = { id = id, x = p[1], y = p[2], cost = data.cost, adds = v } end
        end
    end
    return best
end

-- Every choice worth making now, best per gold first
function Bot:choices()
    self:refresh()
    if self.options then return self.options end
    local g, out = self.g, {}
    for _, id in ipairs(self.ids) do out[#out + 1] = self:bestSpot(id) end
    for i, t in ipairs(g.towers) do
        local tier = Tiers.next(t.id, t.level or 1)
        if tier and (g.unlockedRanks[t.id] or 1) > (t.level or 1) then
            -- rank III: both paths are choices (BOT_PATH=a or b takes that one everywhere)
            for _, path in ipairs(tier.rank == 3 and Tiers.paths(t.id) or { {} }) do
                if not path.id or not Bot.PATH or Bot.PATH == path.id then
                    local up = {}
                    for k, v in pairs(t) do if type(v) ~= "function" then up[k] = v end end
                    Tiers.apply(up, t.id, tier.rank - 1, tier.rank)
                    if path.id then Tiers.applyPath(up, t.id, path.id) end
                    g:applyTowerBonuses(up)
                    out[#out + 1] = { id = t.id, tower = t, path = path.id, cost = tier.gold,
                        adds = self:adds(shot(up), self.shots[i].x, self.shots[i].y, self.shots[i]) }
                end
            end
        end
    end
    for i, c in ipairs(out) do c.worth, c.order = c.adds / c.cost, i end
    table.sort(out, function(a, b)
        if a.worth ~= b.worth then return a.worth > b.worth end
        return a.order < b.order
    end)
    self.options = out
    return out
end

-- Stealth: a player who reads "unseen until a detecting tower is near" keeps
-- a detector on every road stealth foes walk, and one more for every 8
-- towers, saving up for it when one is due
function Bot:detectorDue()
    if not self.detector then return false end
    local walk, need, have = {}, 0, 0
    for _, l in ipairs(self.lines) do
        for _, b in ipairs(l.waves) do
            if b.hidden and not walk[l.lane] then walk[l.lane] = true; need = need + 1 end
        end
    end
    if need == 0 then return false end
    for _, t in ipairs(self.g.towers) do if t.detects then have = have + 1 end end
    return have < math.max(need, math.ceil(#self.g.towers / 8))
end

-- Whether buying this keeps its tower type within the mix
function Bot:mixes(c)
    local all = c.cost
    for _, gold in pairs(self.spent) do all = all + gold end
    return all <= Bot.MIX_AFTER or (self.spent[c.id] or 0) + c.cost <= all * Bot.MIX
end

-- Spends the gold on hand
function Bot:spend()
    local g = self.g
    while true do
        local list = self:choices()
        local pick
        if self:detectorDue() then
            for _, c in ipairs(list) do if c.id == self.detector and not c.tower then pick = c end end
            if not pick or g.resources < pick.cost then return end
        else
            local best
            for _, c in ipairs(list) do
                if self:mixes(c) and c.adds > 0 then
                    best = best or c.worth
                    if c.worth < best * Bot.PATIENCE then break end
                    if g.resources >= c.cost then pick = c; break end
                end
            end
            if not pick then return end
        end
        local ok
        if pick.tower then
            g.selectedPlaced = pick.tower
            ok = g:tryUpgrade(pick.path)
            g.selectedPlaced = nil
        else
            ok = g:placeTower(pick.x, pick.y, pick.id)
        end
        if not ok then return end
        self.spent[pick.id] = (self.spent[pick.id] or 0) + pick.cost
        self.options = nil
    end
end

-- Between battles: ranks in the Workshop for the crowns on hand. The tower
-- the last battle put most gold into per crown of the price comes first; it
-- saves up for that one rather than take a lesser one. Crowns go to ranks
-- only: the Quartermaster's relics and supplies stay unbought.
function Bot.shop(spent)
    local bought = {}
    while true do
        local best
        for id, gold in pairs(spent) do
            local tier = Tiers.next(id, Treasury.towerRank(id))
            if tier then
                local worth = gold / tier.crowns
                if not best or worth > best.worth or (worth == best.worth and id < best.id) then
                    best = { id = id, worth = worth, tier = tier }
                end
            end
        end
        if not best or Treasury.balance() < best.tier.crowns or not Treasury.unlockRank(best.id) then return bought end
        bought[#bought + 1] = best.id .. " " .. best.tier.rank
    end
end

return Bot
