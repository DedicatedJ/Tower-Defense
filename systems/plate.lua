-- Ground plates for battle maps.
--
-- A level with a painted plate (sprites/maps/<plate>.png, see
-- art/README.md) uses it as is. Every other level gets a plate built here
-- from the Sunlit Meadows painting:
--   1. grass: road-free patches of the painting, scattered with soft edges
--   2. road: one painted road cell per target cell, picked from cells of the
--      painting with the same connections and clean surroundings (corners are
--      drawn after straights so their edge stones win)
--   3. gate: the painted keep gate at the end of the road
--   4. grade: the level's color grade (data/levels.lua GRADES)
-- Generation is seeded by the level, so a level always looks the same.
-- A painted plate for a level replaces the generated one with no code change
-- (sprites/maps/<plate or id>.png or .jpg).

local Levels = require 'data.levels'

local Plate = {}

local SOURCE_ID = "sunlit_meadows"
local SOURCE_FILE = "sprites/maps/level1.png"
local CELL = 64                        -- plate pixels per grid cell
local PLATE_W, PLATE_H = Levels.GRID_W * CELL, Levels.GRID_H * CELL
local MARGIN = 22                      -- crop margin around a road cell
local GRASS_PATCH, GRASS_STEP = 224, 136
-- Gate crop relative to the source end cell's top-left corner
local GATE = { x = -128, y = -74, w = 240, h = 160 }

local N, E, S, W = 1, 2, 4, 8
local DIRS = { { 0, -1, N }, { 1, 0, E }, { 0, 1, S }, { -1, 0, W } }

local source, catalog
local cache = {}        -- level id -> full-size drawable
local thumbs = {}       -- level id -> thumbnail canvas

local FEATHER_SHADER = [[
extern vec4 rect;      // quad in texture coords: u0, v0, u1, v1
extern vec2 feather;   // feather width as a fraction of the quad
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec4 c = Texel(tex, tc);
    vec2 l = (tc - rect.xy) / (rect.zw - rect.xy);
    vec2 a = smoothstep(vec2(0.0), feather, l) * smoothstep(vec2(0.0), feather, vec2(1.0) - l);
    return vec4(c.rgb, c.a * a.x * a.y) * color;
}
]]

local GRADE_SHADER = [[
extern float sat;
extern vec3 mul;
extern vec3 lift;
extern float light;
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec3 c = Texel(tex, tc).rgb;
    float l = dot(c, vec3(0.299, 0.587, 0.114));
    c = mix(vec3(l), c, sat);
    c = c * mul + lift;
    float d = length(tc * vec2(1.0, 0.75));
    c += light * vec3(1.0, 0.86, 0.52) * (1.0 - smoothstep(0.0, 0.85, d));
    vec2 q = tc - 0.5;
    c *= 1.0 - 0.22 * dot(q, q) * 2.0;
    return vec4(c, 1.0);
}
]]

local featherShader, gradeShader

local function shaders()
    if not featherShader then
        featherShader = love.graphics.newShader(FEATHER_SHADER)
        gradeShader = love.graphics.newShader(GRADE_SHADER)
    end
end

-- Connection mask of a road cell in a grid (0 = road).
local function connections(grid, x, y)
    local m = 0
    for _, d in ipairs(DIRS) do
        local row = grid[y + d[2]]
        if row and row[x + d[1]] == 0 then m = m + d[3] end
    end
    return m
end

-- Painted road cells by connection mask, and road-free grass patch spots.
local function buildCatalog()
    local level = Levels.get(SOURCE_ID)
    local grid = Levels.grid(level)
    local cells = Levels.cells(level)
    local last = cells[#cells]
    local gw, gh = Levels.GRID_W, Levels.GRID_H

    -- How far the painted road sits off each cell's center line. Measured
    -- per straight run of the painting (median, so a rock by the road does
    -- not skew it): `h` is the vertical offset of horizontal runs, `v` the
    -- horizontal offset of vertical runs.
    local data = love.image.newImageData(SOURCE_FILE)
    local iw, ih = data:getDimensions()
    local function roadish(px, py)
        local r, g, b = data:getPixel(px, py)
        return not (g >= r * 0.97 and g > b * 1.2)
    end
    local function bandCenter(horizontal, x, y)
        local px, py = (x - 1) * CELL, (y - 1) * CELL
        local first, last
        for o = -24, CELL + 23 do
            local hits, n = 0, 0
            for t = 8, CELL - 8, 4 do
                local sx, sy
                if horizontal then sx, sy = px + t, py + o else sx, sy = px + o, py + t end
                if sx >= 0 and sy >= 0 and sx < iw and sy < ih then
                    n = n + 1
                    if roadish(sx, sy) then hits = hits + 1 end
                end
            end
            if n > 0 and hits / n > 0.6 then
                first = first or o
                last = o
            end
        end
        if not first then return 0 end
        return (first + last) / 2 - CELL / 2
    end
    local function median(t)
        if #t == 0 then return 0 end
        table.sort(t)
        return t[math.floor((#t + 1) / 2)]
    end
    -- segment k runs from waypoint k to waypoint k+1
    local segOf, segOff, segH = {}, {}, {}
    do
        local road, k = level.road, 1
        for i = 1, #cells do
            local c = cells[i]
            segOf[i] = k
            if k < #road and c[1] == road[k + 1][1] and c[2] == road[k + 1][2] then k = k + 1 end
        end
        for seg = 1, #road - 1 do
            local horizontal = road[seg][2] == road[seg + 1][2]
            local samples = {}
            for i = 1, #cells do
                -- inner cells of the run only (corners and the gate skew it)
                if segOf[i] == seg and i > 1 and i < #cells - 3 and not (cells[i][1] == road[seg + 1][1] and cells[i][2] == road[seg + 1][2])
                    and not (cells[i][1] == road[seg][1] and cells[i][2] == road[seg][2]) and cells[i][2] > 1 then
                    table.insert(samples, bandCenter(horizontal, cells[i][1], cells[i][2]))
                end
            end
            segOff[seg], segH[seg] = median(samples), horizontal
        end
    end
    local function offsetsAt(i)
        -- cell i lies in segment segOf[i]; a corner also ends segment segOf[i]-1
        local ox, oy = 0, 0
        for _, seg in ipairs({ segOf[i], segOf[i] - 1 }) do
            if segOff[seg] then
                if segH[seg] then oy = (oy ~= 0) and oy or segOff[seg] else ox = (ox ~= 0) and ox or segOff[seg] end
            end
        end
        return ox, oy
    end

    local pieces = {}
    for i, c in ipairs(cells) do
        local x, y = c[1], c[2]
        local inside = x > 1 and y > 1 and x < gw and y < gh
        local nearGate = i >= #cells - 3
        if inside and not nearGate then
            local clean = true
            for _, d in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
                if grid[y + d[2]][x + d[1]] == 0 then clean = false end
            end
            if clean then
                local m = connections(grid, x, y)
                local ox, oy = offsetsAt(i)
                if m == E + W then ox = 0 elseif m == N + S then oy = 0 end
                pieces[m] = pieces[m] or {}
                table.insert(pieces[m], { x = x, y = y, ox = ox, oy = oy })
            end
        end
    end
    -- the gate run's offset, so the gate lines up with the road into it
    local gateOy = segOff[#level.road - 1] or 0

    -- Cells a grass patch must not touch: road and gate, grown by one cell
    local blocked = {}
    local function block(x, y)
        for dy = -1, 1 do
            for dx = -1, 1 do blocked[(x + dx) .. "," .. (y + dy)] = true end
        end
    end
    for _, c in ipairs(cells) do block(c[1], c[2]) end
    for dy = -2, 1 do
        for dx = -2, 1 do block(last[1] + dx, last[2] + dy) end
    end
    local spots = {}
    for py = 0, PLATE_H - GRASS_PATCH, 32 do
        for px = 0, PLATE_W - GRASS_PATCH, 32 do
            local ok = true
            for cy = math.floor(py / CELL) + 1, math.floor((py + GRASS_PATCH - 1) / CELL) + 1 do
                for cx = math.floor(px / CELL) + 1, math.floor((px + GRASS_PATCH - 1) / CELL) + 1 do
                    if blocked[cx .. "," .. cy] then ok = false end
                end
            end
            if ok then table.insert(spots, { x = px, y = py }) end
        end
    end

    -- Average grass color, for the base fill
    local r, g, b, n = 0, 0, 0, 0
    for _, s in ipairs(spots) do
        local pr, pg, pb = data:getPixel(s.x + GRASS_PATCH / 2, s.y + GRASS_PATCH / 2)
        r, g, b, n = r + pr, g + pg, b + pb, n + 1
    end
    data:release()

    return {
        pieces = pieces,
        spots = spots,
        gate = { x = (last[1] - 1) * CELL, y = (last[2] - 1) * CELL, oy = gateOy },
        grass = { r / n, g / n, b / n },
    }
end

local function ensureSource()
    if source then return true end
    if not love.filesystem.getInfo(SOURCE_FILE) then return false end
    source = love.graphics.newImage(SOURCE_FILE)
    source:setFilter("linear", "linear")
    catalog = buildCatalog()
    shaders()
    return true
end

-- Draw a feathered piece of the source at (dx, dy) in plate pixels.
local function drawPiece(sx, sy, sw, sh, dx, dy, feather, flipX)
    local iw, ih = source:getDimensions()
    local quad = love.graphics.newQuad(sx, sy, sw, sh, iw, ih)
    featherShader:send("rect", { sx / iw, sy / ih, (sx + sw) / iw, (sy + sh) / ih })
    featherShader:send("feather", { feather / sw, feather / sh })
    if flipX then
        love.graphics.draw(source, quad, dx + sw, dy, 0, -1, 1)
    else
        love.graphics.draw(source, quad, dx, dy)
    end
end

-- Compose the ungraded plate into the current canvas (plate pixels).
local function compose(level, rng)
    local grid = Levels.grid(level)
    local cells = Levels.cells(level)

    love.graphics.clear(catalog.grass[1], catalog.grass[2], catalog.grass[3], 1)
    love.graphics.setShader(featherShader)
    love.graphics.setColor(1, 1, 1, 1)

    -- 1. grass
    local spots = catalog.spots
    for gy = -GRASS_STEP, PLATE_H, GRASS_STEP do
        for gx = -GRASS_STEP, PLATE_W, GRASS_STEP do
            local s = spots[rng:random(#spots)]
            local jx, jy = rng:random(-28, 28), rng:random(-28, 28)
            drawPiece(s.x, s.y, GRASS_PATCH, GRASS_PATCH, gx + jx, gy + jy, 56, rng:random() < 0.5)
        end
    end

    -- 2. road: straights, then corners on top
    local last = #cells
    local function pieceFor(i)
        local c = cells[i]
        local m = connections(grid, c[1], c[2])
        if i == 1 and m % 16 < W then m = m + W end   -- the road enters from off the map
        local list = catalog.pieces[m]
        if not list then return nil end
        return list[rng:random(#list)], m
    end
    local plan = {}
    for i = 1, last - 1 do
        local p, m = pieceFor(i)
        if p then
            table.insert(plan, { p = p, c = cells[i], corner = not (m == E + W or m == N + S) })
        else
            print(("Plate: no painted road piece for %s cell %d"):format(level.id, i))
        end
    end
    for pass = 1, 2 do
        for _, item in ipairs(plan) do
            if item.corner == (pass == 2) then
                -- shift the crop so the painted road center sits on the cell center
                local ox, oy = item.p.ox, item.p.oy
                drawPiece((item.p.x - 1) * CELL - MARGIN + ox, (item.p.y - 1) * CELL - MARGIN + oy,
                    CELL + 2 * MARGIN, CELL + 2 * MARGIN,
                    (item.c[1] - 1) * CELL - MARGIN, (item.c[2] - 1) * CELL - MARGIN, MARGIN, false)
            end
        end
    end

    -- 3. gate at the keep
    local e = cells[last]
    drawPiece(catalog.gate.x + GATE.x, catalog.gate.y + GATE.y + catalog.gate.oy, GATE.w, GATE.h,
        (e[1] - 1) * CELL + GATE.x, (e[2] - 1) * CELL + GATE.y, 26, false)
    love.graphics.setShader()
end

-- Build a graded plate canvas at `scale` (1 = 1536x1152).
local function build(level, scale)
    scale = scale or 1
    local w, h = math.floor(PLATE_W * scale + 0.5), math.floor(PLATE_H * scale + 0.5)
    local raw = love.graphics.newCanvas(w, h)
    local out = love.graphics.newCanvas(w, h, { mipmaps = "manual" })
    local rng = love.math.newRandomGenerator(level.seed or 1)
    local grade = Levels.GRADES[level.grade or "meadow"] or Levels.GRADES.meadow

    love.graphics.push("all")
    love.graphics.origin()
    love.graphics.setStencilTest()
    love.graphics.setScissor()
    love.graphics.setCanvas(raw)
    love.graphics.scale(scale, scale)
    compose(level, rng)

    love.graphics.origin()
    love.graphics.setCanvas(out)
    love.graphics.clear(0, 0, 0, 1)
    love.graphics.setBlendMode("replace")
    gradeShader:send("sat", grade.sat)
    gradeShader:send("mul", grade.mul)
    gradeShader:send("lift", grade.lift)
    gradeShader:send("light", grade.light)
    love.graphics.setShader(gradeShader)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(raw, 0, 0)
    love.graphics.pop()

    raw:release()
    out:generateMipmaps()
    out:setFilter("linear", "linear")
    out:setMipmapFilter("linear")
    return out
end

local function paintedPath(level)
    local base = "sprites/maps/" .. tostring(level.plate or level.id)
    for _, ext in ipairs({ ".png", ".jpg" }) do
        if love.filesystem.getInfo(base .. ext) then return base .. ext end
    end
end

-- File of a level's painted plate (png or jpg), or nil.
function Plate.paintedPath(levelId)
    local level = Levels.get(levelId)
    return level and paintedPath(level) or nil
end

-- Full-size plate for a level id: a painted Image, a generated Canvas, or
-- nil (no source painting either). Keeps one level cached.
function Plate.get(levelId)
    local level = Levels.get(levelId)
    if not level then return nil end
    if cache.id == level.id then return cache.img, cache.painted end
    local img, painted
    local file = paintedPath(level)
    if file then
        local ok, res = pcall(love.graphics.newImage, file, { mipmaps = true })
        if ok then
            img, painted = res, true
            img:setFilter("linear", "linear")
            img:setMipmapFilter("linear")
        end
    end
    if not img and ensureSource() then
        local ok, res = pcall(build, level, 1)
        if ok then img = res else print("Plate: generation failed for " .. level.id .. ": " .. tostring(res)) end
    end
    -- The previous plate is left to the garbage collector: the old battle
    -- may still be drawn once (screen transition snapshot)
    cache = { id = level.id, img = img, painted = painted }
    return img, painted
end

-- Small plate for level select cards (384x288), cached per level.
function Plate.thumbnail(levelId)
    if thumbs[levelId] ~= nil then return thumbs[levelId] or nil end
    local level = Levels.get(levelId)
    local thumb = false
    if level then
        local scale = 0.25
        local file = paintedPath(level)
        if file then
            local ok, img = pcall(love.graphics.newImage, file, { mipmaps = true })
            if ok then
                img:setFilter("linear", "linear")
                img:setMipmapFilter("linear")
                thumb = love.graphics.newCanvas(PLATE_W * scale, PLATE_H * scale)
                love.graphics.push("all")
                love.graphics.origin()
                love.graphics.setStencilTest()
                love.graphics.setScissor()
                love.graphics.setCanvas(thumb)
                -- draw untinted, whatever color the caller left set
                love.graphics.setShader()
                love.graphics.setBlendMode("alpha")
                love.graphics.setColor(1, 1, 1, 1)
                love.graphics.draw(img, 0, 0, 0, thumb:getWidth() / img:getWidth(), thumb:getHeight() / img:getHeight())
                love.graphics.pop()
                img:release()
            end
        elseif ensureSource() then
            local ok, res = pcall(build, level, scale)
            if ok then thumb = res end
        end
    end
    thumbs[levelId] = thumb
    return thumb or nil
end

-- Average edge color of a plate (grass past the map edges).
function Plate.grassColor(img)
    local ok, c = pcall(function()
        local data = img.newImageData and img:newImageData() or nil
        if not data then return nil end
        local w, h = data:getDimensions()
        local r, g, b, n = 0, 0, 0, 0
        for y = 0, h - 1, 8 do
            for _, x in ipairs({ 1, w - 2 }) do
                local pr, pg, pb = data:getPixel(x, y)
                r, g, b, n = r + pr, g + pg, b + pb, n + 1
            end
        end
        data:release()
        return { r / n, g / n, b / n }
    end)
    return ok and c or nil
end

Plate.SIZE = { PLATE_W, PLATE_H }
return Plate
