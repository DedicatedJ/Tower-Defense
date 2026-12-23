-- road_walk: champions keep to the road (owner call 2026-12-16). Clicks
-- off the road walk to the nearest road point, the walk follows the road,
-- roads join only where they meet, portals carry foes only, and a skill
-- may still fly or port off the road.
-- Run with: love . --test road_walk
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local Level = require 'systems.level'
    local Levels = require 'data.levels'
    local RoadWalk = require 'systems.road_walk'
    local check = T.check

    local Save = require 'systems.save'
    require('systems.prefs').set("autoCallWaves", false)
    Save.setCurrentSlot(1)
    Save.updateFactionSelection("radiant")
    Save.updateHeroSelection("galahad")

    local function newGame(level)
        local Selection = require 'utils.selection'
        local g = require('states.game').new()
        g:setup(Selection.resolveFaction("radiant"), "galahad", level)
        Gamestate.switch(g)
        return g
    end
    -- distance from the nearest road center line
    local function offRoad(g, x, y) return (Level.nearestRoad(g.map, x, y)) end
    -- walk until arrived; returns the largest distance from a road center
    -- line seen on the way and the distance walked
    local function walk(g, h, limit)
        local worst, walked = 0, 0
        local px, py = h.x, h.y
        for _ = 1, (limit or 60) * 60 do
            g:simulate(1 / 60)
            worst = math.max(worst, offRoad(g, h.x, h.y))
            walked = walked + math.sqrt((h.x - px) ^ 2 + (h.y - py) ^ 2)
            px, py = h.x, h.y
            if not h:isMoving() then break end
        end
        return worst, walked
    end

    -- 1. A click on grass ends on the road, and the walk never leaves it
    local g = newGame("sunlit_meadows")
    local h = g.hero
    check(offRoad(g, h.x, h.y) < 1, "the champion starts on the road")
    local gx, gy = 300, 300
    check(not Level.onRoad(g.map, gx, gy), "the test point is grass")
    h:moveTo(gx, gy)
    local worst = walk(g, h)
    check(not h:isMoving(), "arrived")
    check(worst < 1, "stays on the road center line all the way: " .. string.format("%.2f", worst))
    check(offRoad(g, h.x, h.y) < 1, "stops on the road")
    -- the stop is the nearest road point to the click
    local d = offRoad(g, gx, gy)
    check(math.abs(math.sqrt((h.x - gx) ^ 2 + (h.y - gy) ^ 2) - d) < 1,
        "stops at the road point nearest the click")

    -- 2. The walk follows the road's bends: far along the road takes longer
    --    than the straight line
    local road = g.map.roads[1]
    local tx, ty = road:pointAt(road:length() * 0.3)
    local sx, sy = h.x, h.y
    h:moveTo(tx, ty)
    local walked
    worst, walked = walk(g, h, 90)
    local straight = math.sqrt((tx - sx) ^ 2 + (ty - sy) ^ 2)
    check(math.abs(h.x - tx) < 1 and math.abs(h.y - ty) < 1, "reaches a road point")
    check(walked > straight * 1.3, string.format("walks the road (%.0f px), not straight (%.0f px)", walked, straight))
    check(worst < 1, "on the road all the way")

    -- 3. A skill may leave the road: free walks straight, place sets down
    h:moveTo(gx, gy, { free = true })
    walk(g, h)
    check(math.abs(h.x - gx) < 1 and math.abs(h.y - gy) < 1, "a free move goes off the road")
    h:place(500, 120)
    check(h.x == 500 and h.y == 120 and not h:isMoving(), "place sets the champion down at once")
    -- the next order walks back onto the road first
    h:moveTo(tx, ty)
    walk(g, h, 90)
    check(math.abs(h.x - tx) < 1 and math.abs(h.y - ty) < 1, "back on the road after a skill")

    -- 4. Every map: from the champion's start, the on-map end of every
    --    road can be reached unless a portal cuts it off; every walk stays
    --    on the road
    local every = {}
    for _, level in ipairs(Levels.all()) do every[#every + 1] = level end
    for _, level in ipairs(Levels.world()) do every[#every + 1] = level end
    for _, level in ipairs(every) do
        local gl = newGame(level.id)
        local hl = gl.hero
        local fails, portals = 0, #gl.map.portals
        for i, r in ipairs(gl.map.roads) do
            -- the start of the road nearest the keep side after any portal
            local _, _, s0 = Level.entrance(gl.map, i)
            local ex, ey = r:pointAt(s0 + (r:length() - s0) * 0.5)
            local pts = RoadWalk.route(gl.map, hl.x, hl.y, ex, ey)
            local last = pts and pts[#pts]
            local reached = last and math.abs(last[1] - ex) < 2 and math.abs(last[2] - ey) < 2
            if not reached and portals == 0 then fails = fails + 1 end
            if pts then
                for k = 2, #pts do
                    local a, b = pts[k - 1], pts[k]
                    for f = 0, 1, 0.1 do
                        local x, y = a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f
                        if offRoad(gl, x, y) > gl.map.roadWidth / 2 then fails = fails + 1 end
                    end
                end
            end
        end
        check(fails == 0, level.id .. ": every road reachable and on the road")
    end

    -- 5. Portals carry foes only. No map has one today, so a test map:
    --    a road with a portal jump; from the keep side, the part before
    --    the jump is out of reach and the walk stops short on this side.
    local pm = Level.build({ id = "portal_test", paths = {
        { { 2, 9 }, { 10, 9 }, "portal", { 18, 4 }, { 18, 14 }, { 30, 14 } } } })
    check(#pm.portals == 1, "the test map has a portal")
    local u = Levels.UNIT
    local pts = RoadWalk.route(pm, 28 * u, 14 * u, 4 * u, 9 * u)
    local last = pts[#pts]
    check(math.abs(last[1] - 18 * u) < 2 and math.abs(last[2] - 9 * u) < 2,
        string.format("stops on this side of the portal: %.0f,%.0f", last[1], last[2]))
    local crossed = false
    for _, p in ipairs(pts) do if p[1] < 17 * u then crossed = true end end
    check(not crossed, "never on the far side of the portal")
    local back = RoadWalk.route(pm, 4 * u, 9 * u, 28 * u, 14 * u)
    check(math.abs(back[#back][1] - 10 * u) < 2 and math.abs(back[#back][2] - 9 * u) < 2,
        "from the far side, the near end of its own piece is as far as it goes")
end
