-- Mid-battle saves: one battle per profile slot, in save/battle_<slot>.json.
--
-- Kept: gold, lives, the wave (in progress or cleared), foes still to come,
-- every tower (type, spot, rank, gold put in, kills), every foe on the field
-- (type, entrance, distance along its road, health, power clocks), the champion (place and
-- cooldowns) and the battle's running stats.
-- Not kept: shots in flight, and short effects that run on clocks (slows,
-- burns, hexes, champion buffs, frost); they end when a battle is loaded.
--
-- Written by Pause > Save Game / Save and Quit and after every cleared
-- wave; removed when the battle is won, lost or abandoned, or when another
-- battle starts. Read by the menu (Continue) and level select (Resume).

local json = require 'utils.json'

local BattleSave = {}
BattleSave.VERSION = 2   -- 2: pixel roads (16:9 maps); older saves are dropped

local function path(slot)
    return string.format("save/battle_%d.json", slot or require('systems.save').activeSlot())
end

-- JSON objects cannot have number keys mixed in; tag them and untag on load
local function pack(v)
    if type(v) ~= "table" then return v end
    local n = #v
    local isList = true
    for k in pairs(v) do
        if type(k) ~= "number" or k < 1 or k > n or k % 1 ~= 0 then isList = false break end
    end
    local out = {}
    if isList then
        for i = 1, n do out[i] = pack(v[i]) end
    else
        for k, x in pairs(v) do
            if type(x) ~= "function" then
                out[type(k) == "number" and ("#" .. k) or tostring(k)] = pack(x)
            end
        end
    end
    return out
end

local function unpack_(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do
        local num = type(k) == "string" and k:match("^#(%-?[%d%.]+)$")
        out[num and tonumber(num) or k] = unpack_(x)
    end
    return out
end

local function round(v, p)
    local m = 10 ^ (p or 2)
    return math.floor(v * m + 0.5) / m
end

------------------------------------------------------------------------
-- Snapshot
------------------------------------------------------------------------

function BattleSave.snapshot(g)
    local function factionId(f) return type(f) == "table" and f.id or f end
    local function heroId(h) return type(h) == "table" and (h.id or h.name) or h end
    local snap = {
        version = BattleSave.VERSION,
        savedAt = os.time(),
        levelId = g.levelId,
        levelName = g.level and g.level.name,
        faction = factionId(g.selectedFaction),
        hero = g.heroData and g.heroData.id or heroId(g.selectedHero),
        resources = g.resources,
        lives = g.lives,
        maxLives = g.maxLives,
        wave = g.wave,
        maxWaves = g.maxWaves,
        waveInProgress = g.waveInProgress and true or false,
        waveEnemies = pack(g.waveEnemies or {}),
        waveTotal = g.waveTotal,
        enemySpawnTimer = round(g.enemySpawnTimer or 0, 3),
        spawnTurn = g.spawnTurn,
        clock = round(g.clock or 0, 2),
        stats = pack(g.stats or {}),
        foesSeen = pack(g.foesSeen or {}),
        towers = {},
        enemies = {},
        -- The last wave fell and the boss fight is pending: { carry, fight }
        -- (carry: what the fight starts from; fight: a fight in progress)
        boss = g.bossPending,
        objective = g.objective and g.objective:snapshot() or nil,
    }
    for _, t in ipairs(g.towers or {}) do
        snap.towers[#snap.towers + 1] = {
            id = t.id, x = round(t.x, 2), y = round(t.y, 2), rank = t.level or 1, path = t.path,
            invested = t.invested, kills = t.kills or 0,
            aim = (t.aim and t.aim ~= "first") and t.aim or nil,
            scorched = t.scorched and round(t.scorched, 2) or nil,
            sapped = (t.sapped or 0) > 0 and round(t.sapped, 2) or nil,
            sappedFor = (t.sapped or 0) > 0 and t.sappedFor and round(t.sappedFor, 2) or nil,
            attackTimer = round(math.max(0, t.attackTimer or 0), 3),
        }
    end
    for _, e in ipairs(g.enemies or {}) do
        if not e.dead and not e.reachedEnd and e.road then
            snap.enemies[#snap.enemies + 1] = {
                type = e.type,
                lane = e.lane or 1,
                distance = round(e.distance or 0, 2), offset = round(e.offset or 0, 2),
                x = round(e.x, 2), y = round(e.y, 2),
                health = round(e.health, 2), maxHealth = round(e.maxHealth, 2),
                value = e.value, raised = e.raised or nil,
                marked = e.marked, pastGate = e.pastGate,
                direction = e.direction,
                enraged = e.enraged or nil,
                summoned = e.summoned, summonTimer = e.summonTimer and round(e.summonTimer, 2),
                breathTimer = e.breathTimer and round(e.breathTimer, 2),
                healTimer = e.healTimer and round(e.healTimer, 2),
                shield = e.shield,
                revealed = (e.revealed or 0) > 0 and not e.hidden and round(e.revealed, 2) or nil,
                sapCooldown = (e.sapCooldown or 0) > 0 and round(e.sapCooldown, 2) or nil,
                sapping = e.sapping and e.sapping.tower and { x = round(e.sapping.tower.x, 2), y = round(e.sapping.tower.y, 2),
                    left = round(e.sapping.left, 2) } or nil,
            }
        end
    end
    local h = g.hero
    if h then
        snap.champion = {
            x = round(h.x, 2), y = round(h.y, 2), cooldowns = pack(h.cooldowns or {}),
            health = round(h.health or 0, 2), down = round(h.down or 0, 2),
            xpGained = h.xpGained or 0, falls = h.falls or 0, kills = h.kills or 0,
        }
    end
    return snap
end

------------------------------------------------------------------------
-- Restore (after GameState:setup with the same level, faction and hero)
------------------------------------------------------------------------

function BattleSave.restore(g, snap)
    local Enemy = require 'systems.enemy'
    local Tower = require 'systems.tower'
    local Tiers = require 'data.tower_tiers'

    g.resources = snap.resources
    g.lives = snap.lives
    g.maxLives = snap.maxLives or g.maxLives
    g.wave = snap.wave or 0
    g.waveInProgress = snap.waveInProgress and true or false
    g.waveEnemies = unpack_(snap.waveEnemies or {})
    g.waveTotal = snap.waveTotal or #g.waveEnemies
    g.enemySpawnTimer = snap.enemySpawnTimer or 0
    g.spawnTurn = snap.spawnTurn
    g.clock = snap.clock or 0
    local stats = unpack_(snap.stats or {})
    for k, v in pairs(stats) do g.stats[k] = v end
    g.foesSeen = unpack_(snap.foesSeen or {})
    if g.objective then g.objective:restore(snap.objective) end

    -- Towers, as if built and raised again (same bonuses and ranks)
    for _, s in ipairs(snap.towers or {}) do
        if g.towerData[s.id] and g:canPlaceTower(s.x, s.y) then
            local t = Tower.create(s.id, s.x, s.y)
            if t then
                t.kills = s.kills or 0
                if s.aim then t.aim = s.aim end
                t.invested = s.invested or g.towerData[s.id].cost
                g:applyTowerBonuses(t)
                for r = 2, (s.rank or 1) do
                    t.level = r
                    Tiers.apply(t, t.id, r - 1, r)
                    -- a rank III saved before the fork has no path: it keeps the tier's own stats
                    if r == 3 and s.path then
                        Tiers.applyPath(t, t.id, s.path)
                        t.aim = s.aim or "first"
                    end
                    g:applyTowerBonuses(t)
                end
                t.scorched = s.scorched
                t.scorchedFor = s.scorched
                t.sapped = s.sapped
                t.sappedFor = s.sappedFor or s.sapped
                t.attackTimer = s.attackTimer or 0
                table.insert(g.towers, t)
            end
        end
    end

    -- Foes, back on their roads where they were
    for _, s in ipairs(snap.enemies or {}) do
        local lane = g.map.roads[s.lane or 1] and (s.lane or 1) or 1
        if Enemy.types[s.type] then
            local road = g:roadFor(s.type, lane)
            local e = Enemy.create(s.type, road, { lane = lane, offset = s.offset or 0,
                distance = math.max(0, math.min(road:length(), s.distance or 0)) })
            if e then
                g:addEnemy(e)
                e.x, e.y = s.x or e.x, s.y or e.y
                e.health, e.maxHealth = s.health, s.maxHealth
                e.value = s.value or e.value
                e.raised = s.raised
                e.marked, e.pastGate = s.marked, s.pastGate
                e.direction = s.direction or e.direction
                e.enraged = s.enraged
                if s.summoned then e.summoned = s.summoned end
                if s.summonTimer then e.summonTimer = s.summonTimer end
                if s.breathTimer then e.breathTimer = s.breathTimer end
                if s.healTimer then e.healTimer = s.healTimer end
                if s.shield then e.shield = s.shield end
                if s.revealed and e.stealth then e.hidden, e.revealed = nil, s.revealed end
                if s.sapCooldown then e.sapCooldown = s.sapCooldown end
                if s.sapping then
                    for _, t in ipairs(g.towers) do
                        if math.abs(t.x - s.sapping.x) < 0.5 and math.abs(t.y - s.sapping.y) < 0.5 then
                            e.sapping = { tower = t, left = s.sapping.left }
                        end
                    end
                end
            end
        end
    end

    local c, h = snap.champion, g.hero
    if c and h then
        h.x, h.y = c.x, c.y
        h.route, h.tx, h.ty = nil, nil, nil
        local cds = unpack_(c.cooldowns or {})
        for i in pairs(h.cooldowns or {}) do h.cooldowns[i] = cds[i] or 0 end
        -- Experience earned before the save; banked when the battle ends
        if h.setXp then h:setXp(h.xpBase or 0, tonumber(c.xpGained) or 0) end
        h.falls = tonumber(c.falls) or 0
        h.kills = tonumber(c.kills) or 0
        if tonumber(c.down) and c.down > 0 then
            h.down = c.down
            h.health = 0
            h.x, h.y = h.homeX, h.homeY
        elseif tonumber(c.health) then
            h.health = math.max(1, math.min(h.maxHealth or c.health, c.health))
        end
    end
    g.bossPending = type(snap.boss) == "table" and type(snap.boss.carry) == "table" and snap.boss or nil
    g.resumedFrom = snap
end

------------------------------------------------------------------------
-- Files
------------------------------------------------------------------------

function BattleSave.write(g, slot)
    local ok, err = pcall(function()
        love.filesystem.createDirectory("save")
        local data = json.encode(BattleSave.snapshot(g))
        assert(love.filesystem.write(path(slot), data))
    end)
    return ok, (not ok) and tostring(err) or nil
end

-- The saved battle, or nil (missing, unreadable or from an older version)
function BattleSave.read(slot)
    local p = path(slot)
    if not love.filesystem.getInfo(p) then return nil end
    local ok, snap = pcall(function() return json.decode(love.filesystem.read(p)) end)
    if not ok or type(snap) ~= "table" or snap.version ~= BattleSave.VERSION then return nil end
    if not require('data.levels').get(snap.levelId) then return nil end
    return snap
end

function BattleSave.exists(slot)
    return BattleSave.read(slot) ~= nil
end

function BattleSave.clear(slot)
    local p = path(slot)
    if love.filesystem.getInfo(p) then love.filesystem.remove(p) end
end

-- "Sunlit Meadows · wave 5 of 10" (or "before wave 1")
function BattleSave.describe(snap)
    if not snap then return nil end
    local where = snap.levelName or snap.levelId
    local wave = snap.wave or 0
    if type(snap.boss) == "table" then
        local boss = snap.boss.carry and require('data.bosses').byId[snap.boss.carry.boss]
        return where .. " · " .. (boss and boss.name or "boss") .. (snap.boss.fight and " fight" or " ahead")
    end
    if wave <= 0 then return where .. " · before wave 1" end
    return where .. " · wave " .. wave .. " of " .. (snap.maxWaves or "?")
        .. (snap.waveInProgress and "" or " cleared")
end

-- Start a battle from a save: the state to switch to, or nil
function BattleSave.resume(slot)
    local snap = BattleSave.read(slot)
    if not snap then return nil end
    local Selection = require 'utils.selection'
    local g = require('states.game').new()
    g:setup(Selection.resolveFaction(snap.faction), snap.hero, snap.levelId, nil, { resume = snap })
    -- The boss fight was pending: back into it
    if g.bossPending then
        return require('states.boss_fight').new(g, g.bossPending.carry, g.bossPending.fight)
    end
    return g
end

return BattleSave
