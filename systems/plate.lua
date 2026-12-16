-- Ground plates for battle maps.
--
-- A level with a painted plate (sprites/maps/<plate>.png, see
-- art/README.md) uses it as is: its painted road is the road. Every other
-- level gets a plate built here from the old Sunlit Meadows painting
-- (sprites/maps/level1.png):
--   1. grass: road-free patches of the painting, scattered with soft edges
--   2. road: a straight stretch of the painted road, cut once, laid along
--      each road of the level (systems/path.lua center lines, rounded
--      corners) with feathered edges
--   3. gate: the painted keep gate at the end of the main road
--   4. grade: the level's color grade (data/levels.lua GRADES)
-- Generation is seeded by the level, so a level always looks the same.
-- A painted plate for a level replaces the generated one with no code change
-- (sprites/maps/<plate or id>.png or .jpg).

local Levels = require 'data.levels'
local Level = require 'systems.level'

local Plate = {}

local SOURCE_FILE = "sprites/maps/level1.png"
-- The road painted on level1.png (the old 4:3 Sunlit Meadows, read stretched
-- over the 32 x 18 field). Kept here since Sunlit Meadows moved to its 16:9
-- repaint (sprites/maps/sunlit_meadows.jpg, 2026-12-16) with a new road.
local SOURCE_LEVEL = {
    id = "level1_source", roadWidth = 40,
    paths = {
        { {-1,0.5}, {10,0.5}, {10,7.5}, {18,7.5}, {18,2.5}, {23.33,2.5}, {23.33,11.5}, {4.67,11.5}, {4.67,16.5}, {23.33,16.5} },
    },
}
local CELL = 64                        -- plate pixels per unit
local PLATE_W, PLATE_H = Levels.COLS * CELL, Levels.ROWS * CELL
local K = CELL / Levels.UNIT           -- plate pixels per world pixel
local GRASS_PATCH, GRASS_STEP = 224, 136
-- Gate crop around the source keep, in source pixels
local GATE = { x = -160, y = -106, w = 240, h = 160 }
-- The painted road stretch the strip is cut from: an east-west run of the
-- level1.png road (SOURCE_LEVEL), given as two of its waypoint indices
-- (minus the corners).
local STRIP_RUN = { 7, 8 }
local STRIP_EDGE = 18                  -- source px of verge kept each side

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

local STRIP_SHADER = [[
extern float feather;  // fraction of the strip width that fades out
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec4 c = Texel(tex, tc);
    float a = smoothstep(0.0, feather, tc.y) * smoothstep(0.0, feather, 1.0 - tc.y);
    return vec4(c.rgb, c.a * a) * color;
}
]]

local featherShader, gradeShader, stripShader

local function shaders()
    if not featherShader then
        featherShader = love.graphics.newShader(FEATHER_SHADER)
        gradeShader = love.graphics.newShader(GRADE_SHADER)
        stripShader = love.graphics.newShader(STRIP_SHADER)
    end
end

-- From the source painting: road-free grass patch spots, the average grass
-- color, the painted road strip and where the gate sits. The source is
-- read through its own level data (world px -> source px by its size).
local function buildCatalog()
    local level = SOURCE_LEVEL
    local map = Level.build(level)
    local data = love.image.newImageData(SOURCE_FILE)
    local iw, ih = data:getDimensions()
    local kx, ky = iw / Levels.WIDTH, ih / Levels.HEIGHT

    -- grass patches clear of the road (and its verge) and the gate
    local keepX, keepY = map.keep.x * kx, map.keep.y * ky
    local spots = {}
    for py = 0, ih - GRASS_PATCH, 32 do
        for px = 0, iw - GRASS_PATCH, 32 do
            local ok = true
            for sy = py, py + GRASS_PATCH, 28 do
                for sx = px, px + GRASS_PATCH, 28 do
                    if ok and (Level.onRoad(map, sx / kx, sy / ky, 18)
                        or (sx - keepX) ^ 2 + (sy - keepY) ^ 2 < 200 ^ 2) then ok = false end
                end
            end
            if ok then spots[#spots + 1] = { x = px, y = py } end
        end
    end
    local r, g, b, n = 0, 0, 0, 0
    for _, sp in ipairs(spots) do
        local pr, pg, pb = data:getPixel(sp.x + GRASS_PATCH / 2, sp.y + GRASS_PATCH / 2)
        r, g, b, n = r + pr, g + pg, b + pb, n + 1
    end
    if n == 0 then r, g, b, n = 0.37, 0.39, 0.13, 1 end

    -- the road strip: an east-west run, its painted band measured
    local wps = level.paths[1]
    local a, z = wps[STRIP_RUN[1]], wps[STRIP_RUN[2]]
    local corner = Levels.ROAD_WIDTH * 1.2
    local x0 = math.min(a[1], z[1]) * Levels.UNIT + corner
    local x1 = math.max(a[1], z[1]) * Levels.UNIT - corner
    local cy = a[2] * Levels.UNIT * ky
    local function roadish(px, py)
        local pr, pg, pb = data:getPixel(px, py)
        return not (pg >= pr * 0.97 and pg > pb * 1.2)
    end
    local first, last
    for o = -80, 80 do
        local hits, m = 0, 0
        for x = math.floor(x0 * kx), math.floor(x1 * kx), 8 do
            local y = math.floor(cy + o)
            if y >= 0 and y < ih then
                m = m + 1
                if roadish(x, y) then hits = hits + 1 end
            end
        end
        if m > 0 and hits / m > 0.6 then
            first = first or o
            last = o
        end
    end
    first, last = first or -32, last or 32
    local top = math.max(0, math.floor(cy + first - STRIP_EDGE))
    local bottom = math.min(ih - 1, math.floor(cy + last + STRIP_EDGE))
    local sx0, sx1 = math.floor(x0 * kx), math.floor(x1 * kx)
    local strip = love.image.newImageData(sx1 - sx0, bottom - top)
    strip:paste(data, 0, 0, sx0, top, sx1 - sx0, bottom - top)
    data:release()
    local stripImg = love.graphics.newImage(strip)
    stripImg:setWrap("mirroredrepeat", "clamp")
    stripImg:setFilter("linear", "linear")
    strip:release()

    return {
        spots = spots,
        grass = { r / n, g / n, b / n },
        strip = stripImg,
        gate = { x = keepX, y = keepY },
    }
end

-- A path as a textured strip (plate pixels): the road picture runs along
-- the center line, its width across the road
local function stripMesh(path, width, img)
    local verts = {}
    local tw, th = img:getDimensions()
    local uLen = tw * width / th          -- plate px per texture repeat
    for _, samples in ipairs(path.pieces) do
        local n = #samples
        if n >= 2 then
            local s = 0
            for i = 1, n do
                local p = samples[i]
                local prev, nxt = samples[math.max(1, i - 1)], samples[math.min(n, i + 1)]
                local dx, dy = nxt[1] - prev[1], nxt[2] - prev[2]
                local l = math.sqrt(dx * dx + dy * dy)
                if l == 0 then dx, dy, l = 1, 0, 1 end
                local nx, ny = -dy / l, dx / l
                if i > 1 then
                    local q = samples[i - 1]
                    s = s + math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2) * K
                end
                local x, y, h = p[1] * K, p[2] * K, width / 2
                local u = s / uLen
                verts[#verts + 1] = { x + nx * h, y + ny * h, u, 0 }
                verts[#verts + 1] = { x - nx * h, y - ny * h, u, 1 }
            end
            if #verts >= 4 then
                local mesh = love.graphics.newMesh(verts, "strip", "static")
                mesh:setTexture(img)
                love.graphics.draw(mesh)
                mesh:release()
            end
            verts = {}
        end
    end
end

-- Flat roads for the fallback map with no source painting (map pixels)
function Plate.drawRoads(map, road, edge)
    local function stroke(w, c)
        love.graphics.setColor(c)
        love.graphics.setLineWidth(w)
        love.graphics.setLineJoin("none")
        local paths = {}
        for _, p in ipairs(map.spurs) do paths[#paths + 1] = p end
        for _, p in ipairs(map.roads) do paths[#paths + 1] = p end
        for _, path in ipairs(paths) do
            for _, samples in ipairs(path.pieces) do
                local pts = {}
                for _, q in ipairs(samples) do
                    pts[#pts + 1] = q[1]
                    pts[#pts + 1] = q[2]
                end
                if #pts >= 4 then love.graphics.line(pts) end
                for i = 1, #pts, 2 do love.graphics.circle("fill", pts[i], pts[i + 1], w / 2) end
            end
        end
    end
    stroke(map.roadWidth, edge)
    stroke(map.roadWidth - 10, road)
    love.graphics.setLineWidth(1)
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
    local map = Level.build(level)

    love.graphics.clear(catalog.grass[1], catalog.grass[2], catalog.grass[3], 1)
    love.graphics.setShader(featherShader)
    love.graphics.setColor(1, 1, 1, 1)

    -- 1. grass
    local spots = catalog.spots
    if #spots > 0 then
        for gy = -GRASS_STEP, PLATE_H, GRASS_STEP do
            for gx = -GRASS_STEP, PLATE_W, GRASS_STEP do
                local sp = spots[rng:random(#spots)]
                local jx, jy = rng:random(-28, 28), rng:random(-28, 28)
                drawPiece(sp.x, sp.y, GRASS_PATCH, GRASS_PATCH, gx + jx, gy + jy, 56, rng:random() < 0.5)
            end
        end
    end

    -- 2. roads: dead ends first, then the entrances, the main road on top
    love.graphics.setShader(stripShader)
    stripShader:send("feather", 0.16)
    local width = map.roadWidth * K * 1.25
    for _, spur in ipairs(map.spurs) do stripMesh(spur, width, catalog.strip) end
    for i = #map.roads, 1, -1 do stripMesh(map.roads[i], width, catalog.strip) end

    -- 3. gate at the keep
    love.graphics.setShader(featherShader)
    drawPiece(catalog.gate.x + GATE.x, catalog.gate.y + GATE.y, GATE.w, GATE.h,
        map.keep.x * K + GATE.x, map.keep.y * K + GATE.y, 26, false)
    love.graphics.setShader()
end

-- Build a graded plate canvas at `scale` (1 = 2048x1152).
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

-- Small plate for level select cards (512x288), cached per level.
function Plate.thumbnail(levelId)
    if thumbs[levelId] ~= nil then return thumbs[levelId] or nil end
    local level = Levels.get(levelId)
    local thumb = false
    if level then
        local scale = 0.25
        local file = paintedPath(level)
        local web = require('systems.web').isBrowser()
        if file and web then
            -- Browser: the painting itself, no canvas. A thumbnail canvas
            -- drawn into came out blank on a phone (2026-12-16).
            local ok, img = pcall(love.graphics.newImage, file)
            if ok then
                img:setFilter("linear", "linear")
                thumb = img
            end
        elseif file then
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
