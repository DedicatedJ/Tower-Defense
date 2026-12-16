-- Walking on the roads: where a champion may go and the way there.
-- Owner call 2026-12-16: champions keep to the road unless a skill says
-- otherwise (a skill that flies, ports or leaves the road uses
-- Hero:moveTo(x, y, { free = true }) or Hero:place(x, y)).
--
--   RoadWalk.route(map, x1, y1, x2, y2)
--       points from (x1, y1) along the roads to the road point nearest
--       (x2, y2) that can be reached; nil when there is no road. The first
--       point is where (x1, y1) meets the road (a hop when it stands off it).
--
-- The graph is the center line of every road, cut into strands at portal
-- jumps (portals carry foes only) and at the map edge, resampled every
-- STEP px. Strands join where their center lines meet (within JOIN px):
-- where roads merge before the keep, and at the keep. Spurs are painted
-- road nobody walks, so they are not in it. Built once per map.

local RoadWalk = {}

RoadWalk.STEP = 8      -- node spacing along a road, world px
RoadWalk.JOIN = 6      -- center lines this close are one road
RoadWalk.MARGIN = 17   -- nodes stay this far inside the map (Hero.RADIUS)

local sqrt = math.sqrt

local function graph(map)
    if map.walk then return map.walk end
    local nodes, links = {}, {}   -- nodes[i] = {x, y}; links[i] = { {j, cost}, ... }
    local m = RoadWalk.MARGIN
    local function inside(x, y)
        return x >= m and y >= m and x <= map.width - m and y <= map.height - m
    end
    local function link(a, b, cost)
        links[a][#links[a] + 1] = { b, cost }
        links[b][#links[b] + 1] = { a, cost }
    end
    local edges = {}              -- {a, b} along a strand, for snapping
    for _, road in ipairs(map.roads) do
        local xs, ys = road.xs, road.ys
        local prev                -- last node of the current strand
        for i = 1, #xs - 1 do
            if road.breaks[i] then
                prev = nil
            else
                local x1, y1, x2, y2 = xs[i], ys[i], xs[i + 1], ys[i + 1]
                local l = sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
                local n = math.max(1, math.ceil(l / RoadWalk.STEP))
                for k = (prev and 1 or 0), n do
                    local f = k / n
                    local x, y = x1 + (x2 - x1) * f, y1 + (y2 - y1) * f
                    if inside(x, y) then
                        local id = #nodes + 1
                        nodes[id] = { x, y }
                        links[id] = {}
                        if prev then
                            local p = nodes[prev]
                            local c = sqrt((x - p[1]) ^ 2 + (y - p[2]) ^ 2)
                            if c > 0 then
                                link(prev, id, c)
                                edges[#edges + 1] = { prev, id }
                            end
                        end
                        prev = id
                    else
                        prev = nil
                    end
                end
            end
        end
    end
    -- Join nodes of different strands that sit on the same spot
    local cell, grid = 16, {}
    local function key(gx, gy) return gx * 4096 + gy end
    for id, p in ipairs(nodes) do
        local k = key(math.floor(p[1] / cell), math.floor(p[2] / cell))
        grid[k] = grid[k] or {}
        table.insert(grid[k], id)
    end
    local direct = {}
    for a, list in ipairs(links) do
        direct[a] = {}
        for _, l in ipairs(list) do direct[a][l[1]] = true end
    end
    for a, p in ipairs(nodes) do
        local gx, gy = math.floor(p[1] / cell), math.floor(p[2] / cell)
        for ox = -1, 1 do
            for oy = -1, 1 do
                for _, b in ipairs(grid[key(gx + ox, gy + oy)] or {}) do
                    if b > a and not direct[a][b] then
                        local q = nodes[b]
                        local d = sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2)
                        if d <= RoadWalk.JOIN then
                            link(a, b, d)
                            direct[a][b] = true
                        end
                    end
                end
            end
        end
    end
    map.walk = { nodes = nodes, links = links, edges = edges }
    return map.walk
end

-- Nearest point on an edge to (x, y), among edges that pass the filter
local function nearestEdge(g, x, y, ok)
    local best, bd2
    for _, e in ipairs(g.edges) do
        if not ok or ok(e) then
            local a, b = g.nodes[e[1]], g.nodes[e[2]]
            local vx, vy = b[1] - a[1], b[2] - a[2]
            local l2 = vx * vx + vy * vy
            local f = l2 > 0 and math.max(0, math.min(1, ((x - a[1]) * vx + (y - a[2]) * vy) / l2)) or 0
            local px, py = a[1] + vx * f, a[2] + vy * f
            local d2 = (x - px) ^ 2 + (y - py) ^ 2
            if not bd2 or d2 < bd2 then
                bd2 = d2
                best = { e = e, x = px, y = py }
            end
        end
    end
    return best
end

-- Binary heap of {cost, node}
local function push(h, c, n)
    h[#h + 1] = { c, n }
    local i = #h
    while i > 1 do
        local p = math.floor(i / 2)
        if h[p][1] <= h[i][1] then break end
        h[p], h[i] = h[i], h[p]
        i = p
    end
end
local function pop(h)
    local top = h[1]
    local last = table.remove(h)
    if #h > 0 then
        h[1] = last
        local i = 1
        while true do
            local l, r, s = 2 * i, 2 * i + 1, i
            if h[l] and h[l][1] < h[s][1] then s = l end
            if h[r] and h[r][1] < h[s][1] then s = r end
            if s == i then break end
            h[s], h[i] = h[i], h[s]
            i = s
        end
    end
    return top
end

function RoadWalk.route(map, x1, y1, x2, y2)
    local g = graph(map)
    if #g.edges == 0 then return nil end
    local nodes, links = g.nodes, g.links
    local s = nearestEdge(g, x1, y1)
    local sa, sb = nodes[s.e[1]], nodes[s.e[2]]
    local dist, from = {}, {}
    local heap = {}
    local function seed(id, p)
        local c = sqrt((s.x - p[1]) ^ 2 + (s.y - p[2]) ^ 2)
        if not dist[id] or c < dist[id] then dist[id] = c; from[id] = false; push(heap, c, id) end
    end
    seed(s.e[1], sa)
    seed(s.e[2], sb)
    while #heap > 0 do
        local top = pop(heap)
        local c, n = top[1], top[2]
        if c <= dist[n] then
            for _, l in ipairs(links[n]) do
                local nc = c + l[2]
                if not dist[l[1]] or nc < dist[l[1]] then
                    dist[l[1]], from[l[1]] = nc, n
                    push(heap, nc, l[1])
                end
            end
        end
    end
    -- The goal: the reachable road point nearest the click
    local t = nearestEdge(g, x2, y2, function(e) return dist[e[1]] ~= nil end)
    local pts = { { s.x, s.y } }
    local sameEdge = (t.e[1] == s.e[1] and t.e[2] == s.e[2])
    if not sameEdge then
        local ta, tb = nodes[t.e[1]], nodes[t.e[2]]
        local ca = dist[t.e[1]] + sqrt((t.x - ta[1]) ^ 2 + (t.y - ta[2]) ^ 2)
        local cb = dist[t.e[2]] and (dist[t.e[2]] + sqrt((t.x - tb[1]) ^ 2 + (t.y - tb[2]) ^ 2))
        local last = (cb and cb < ca) and t.e[2] or t.e[1]
        local back = {}
        local n = last
        while n do
            back[#back + 1] = n
            n = from[n] or nil
        end
        for i = #back, 1, -1 do
            local p = nodes[back[i]]
            pts[#pts + 1] = { p[1], p[2] }
        end
    end
    pts[#pts + 1] = { t.x, t.y }
    -- Drop points in the middle of a straight run (in line with both
    -- neighbors) so the walk is a short list
    local out = { pts[1] }
    for i = 2, #pts - 1 do
        local a, b, c = pts[i - 1], pts[i], pts[i + 1]
        local acx, acy = c[1] - a[1], c[2] - a[2]
        local lc = sqrt(acx * acx + acy * acy)
        local off = lc > 0 and math.abs((b[1] - a[1]) * acy - (b[2] - a[2]) * acx) / lc or 1
        if off > 0.05 then out[#out + 1] = b end
    end
    if #pts > 1 then out[#out + 1] = pts[#pts] end
    return out
end

-- Nearest road point (x, y) can walk to, as x, y; nil when no road
function RoadWalk.snap(map, fromX, fromY, x, y)
    local pts = RoadWalk.route(map, fromX, fromY, x, y)
    if not pts then return nil end
    local p = pts[#pts]
    return p[1], p[2]
end

return RoadWalk
