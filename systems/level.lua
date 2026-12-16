-- The built battlefield: a level's roads as pixel paths (systems/path.lua)
-- and the rules for where a tower may stand. Data is in data/levels.lua;
-- world pixels throughout (Levels.UNIT per unit, Levels.WIDTH x HEIGHT).
--
--   Level.build(level)            the map table below (cached on nothing:
--                                 build once per battle)
--   Level.nearestRoad(map, x, y)  distance from the nearest road center
--                                 line, its road index, distance along it
--   Level.onRoad(map, x, y, m)    on a road or spur surface (m widens it)
--   Level.canBuild(map, x, y, towers)
--                                 true, or false and the reason:
--                                 "edge", "zone", "blocked", "road", "hud",
--                                 "tower"
--   Level.straight(map, i)        straight flying line from entrance i to
--                                 the keep, as a Path

local Levels = require 'data.levels'
local Path = require 'systems.path'

local Level = {}

Level.TOWER_CLEARANCE = 19   -- a tower stands this far off the road edge (24 design px)
Level.TOWER_SPACING = 42     -- and this far from another tower (52 design px)
Level.TOWER_RADIUS = 14      -- and its center this far inside the field
Level.HUD_MARGIN = 19        -- and this far outside the HUD boxes

-- The playable map:
--   width, height  world px
--   roadWidth      world px
--   roads          one Path per entrance (paths[1] is the main road)
--   spurs          Paths nobody walks (no building on them)
--   portals        { from = {x, y}, to = {x, y} } jumps on the roads
--   keep           { x, y } where the main road ends
--   blocked        rectangles {x1, y1, x2, y2} in world px
--   zones          rectangles where building is allowed (nil = anywhere)
--   hud            rectangles {x, y, w, h} in world px the HUD covers
--                  (Levels.HUD on the 16:9 screen)
function Level.build(level)
    local u = Levels.UNIT
    local map = {
        width = Levels.WIDTH, height = Levels.HEIGHT,
        roadWidth = level.roadWidth or Levels.ROAD_WIDTH,
        roads = {}, spurs = {}, portals = {}, blocked = {}, hud = Levels.hudWorld(),
    }
    for _, wps in ipairs(level.paths) do
        local road = Path.new(Levels.pieces(wps), map.roadWidth)
        map.roads[#map.roads + 1] = road
        for _, p in ipairs(road:portals()) do map.portals[#map.portals + 1] = p end
    end
    for _, wps in ipairs(level.spurs or {}) do
        map.spurs[#map.spurs + 1] = Path.new(Levels.pieces(wps), map.roadWidth)
    end
    local kx, ky = Levels.keep(level)
    map.keep = { x = kx, y = ky }
    for _, r in ipairs(level.blocked or {}) do
        map.blocked[#map.blocked + 1] = { r[1] * u, r[2] * u, r[3] * u, r[4] * u }
    end
    if level.zones then
        map.zones = {}
        for _, z in ipairs(level.zones) do
            map.zones[#map.zones + 1] = { z[1] * u, z[2] * u, z[3] * u, z[4] * u }
        end
    end
    return map
end

-- Nearest road center line to (x, y): distance, road index, distance along
-- that road, and the center-line point
function Level.nearestRoad(map, x, y)
    local bd, bi, bs, bx, by
    for i, road in ipairs(map.roads) do
        local s, d, cx, cy = road:nearest(x, y)
        if not bd or d < bd then bd, bi, bs, bx, by = d, i, s, cx, cy end
    end
    return bd, bi, bs, bx, by
end

-- Nearest distance to any road or spur center line
local function nearestSurface(map, x, y)
    local d = Level.nearestRoad(map, x, y)
    for _, spur in ipairs(map.spurs) do
        local _, ds = spur:nearest(x, y)
        if not d or ds < d then d = ds end
    end
    return d
end

-- On a road or spur surface (margin widens or, negative, narrows it)
function Level.onRoad(map, x, y, margin)
    local d = nearestSurface(map, x, y)
    return d ~= nil and d <= map.roadWidth / 2 + (margin or 0)
end

function Level.inRects(rects, x, y, margin)
    margin = margin or 0
    for _, r in ipairs(rects) do
        if x >= r[1] - margin and x <= r[3] + margin and y >= r[2] - margin and y <= r[4] + margin then
            return true
        end
    end
    return false
end

function Level.inHud(map, x, y, margin)
    margin = margin or 0
    for _, b in ipairs(map.hud) do
        if x >= b[1] - margin and x <= b[1] + b[3] + margin
            and y >= b[2] - margin and y <= b[2] + b[4] + margin then
            return true
        end
    end
    return false
end

-- Whether a tower can stand at (x, y). towers: placed towers (x, y).
function Level.canBuild(map, x, y, towers)
    local r = Level.TOWER_RADIUS
    if x < r or y < r or x > map.width - r or y > map.height - r then return false, "edge" end
    if map.zones and not Level.inRects(map.zones, x, y) then return false, "zone" end
    if Level.inRects(map.blocked, x, y) then return false, "blocked" end
    if Level.inHud(map, x, y, Level.HUD_MARGIN) then return false, "hud" end
    local d = nearestSurface(map, x, y)
    if d and d < map.roadWidth / 2 + Level.TOWER_CLEARANCE then return false, "road" end
    for _, t in ipairs(towers or {}) do
        if (t.x - x) ^ 2 + (t.y - y) ^ 2 < Level.TOWER_SPACING ^ 2 then return false, "tower" end
    end
    return true
end

-- Where entrance i starts on the field: its first on-map point (a road
-- that enters from off the map starts where it crosses the edge)
function Level.entrance(map, i)
    local road = map.roads[i] or map.roads[1]
    local len = road:length()
    for s = 0, len, 4 do
        local x, y = road:pointAt(s)
        if x >= 0 and y >= 0 and x <= map.width and y <= map.height then return x, y, s end
    end
    return road:pointAt(0)
end

-- Straight flying line from entrance i to the keep (flyers ignore roads)
function Level.straight(map, i)
    map.lines = map.lines or {}
    if not map.lines[i] then
        local road = map.roads[i] or map.roads[1]
        local x, y = road:pointAt(0)
        map.lines[i] = Path.new({ { { x, y }, { map.keep.x, map.keep.y } } }, map.roadWidth)
    end
    return map.lines[i]
end

-- Open spots on a lattice (world px step): every point where a tower could
-- stand with no towers built. For bots, the guide and tests.
function Level.openSpots(map, step)
    step = step or 16
    local out = {}
    for y = step / 2, map.height, step do
        for x = step / 2, map.width, step do
            if Level.canBuild(map, x, y) then out[#out + 1] = { x, y } end
        end
    end
    return out
end

return Level
