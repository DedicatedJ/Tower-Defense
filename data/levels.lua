-- Levels: the one source of truth for every battlefield.
--
-- Each level is a 24x18 grid (32 world units per cell; painted plates are
-- 1536x1152, 64 px per cell). The road is a list of waypoints in grid
-- cells (1-based); consecutive waypoints share a row or a column and are
-- joined by straight runs. Rules, checked by Levels.validate:
--   * the road starts on the west edge and runs east from there,
--   * the last run heads east into the keep for 3+ cells (the gate art
--     faces west and spans two cells),
--   * a road cell never touches a road cell that is not its neighbor on
--     the road, so enemies cannot cut corners and the road art stays one
--     lane wide.
--
-- Lives are 20 on every field so the star rule "15+ lives left" means the
-- same thing everywhere (Save.STAR_RULES). Difficulty comes from the road
-- length, wave count, starting gold and foe toughness (hpScale).
--
-- Plates: sprites/maps/<plate>.png or .jpg when it exists (painted, see
-- art/README.md); otherwise systems/plate.lua builds one from the
-- sunlit_meadows painting, graded with the level's `grade`.
--
-- Painted levels (`painted = true`) follow their painting instead of the
-- rules above: the road may start or end anywhere (a portal, a ruin), and
-- the level may add
--   branches = { {waypoints}, ... }  more entrances: each starts where
--       enemies appear and ends on a cell of the main road; waves take
--       turns between the main road and each branch,
--   spurs    = { {waypoints}, ... }  painted road nobody walks (dead ends);
--       no building on it,
--   blocked  = { {x0, y0, x1, y1}, ... }  cell rectangles (inclusive) with
--       rocks, pits or ruins painted on them; no building there.
-- Levels.validate checks those against the main road.

local Levels = {}

Levels.GRID_W, Levels.GRID_H = 24, 18
Levels.LIVES = 20

-- Color grades for generated plates (systems/plate.lua).
--   sat: saturation (1 = unchanged); mul: RGB multiplier; lift: added RGB;
--   light: strength of the warm top-left light
Levels.GRADES = {
    meadow   = { sat = 1.00, mul = { 1.00, 1.00, 1.00 }, lift = { 0.00, 0.00, 0.00 }, light = 0.10 },
    highland = { sat = 0.92, mul = { 1.00, 1.02, 1.05 }, lift = { 0.02, 0.02, 0.03 }, light = 0.08 },
    golden   = { sat = 1.05, mul = { 1.08, 1.02, 0.88 }, lift = { 0.03, 0.02, 0.00 }, light = 0.14 },
    gloom    = { sat = 0.62, mul = { 0.70, 0.72, 0.86 }, lift = { 0.02, 0.01, 0.04 }, light = 0.00 },
    ember    = { sat = 0.70, mul = { 0.80, 0.66, 0.66 }, lift = { 0.03, 0.00, 0.01 }, light = 0.02 },
    grave    = { sat = 0.45, mul = { 0.66, 0.70, 0.74 }, lift = { 0.02, 0.02, 0.03 }, light = 0.00 },
    mist     = { sat = 0.70, mul = { 0.88, 0.94, 1.00 }, lift = { 0.06, 0.07, 0.09 }, light = 0.04 },
    dusk     = { sat = 0.78, mul = { 0.92, 0.84, 1.00 }, lift = { 0.04, 0.02, 0.06 }, light = 0.05 },
    nexus    = { sat = 0.85, mul = { 0.96, 0.88, 1.04 }, lift = { 0.03, 0.02, 0.05 }, light = 0.08 },
}

local LIST = {
    -- Radiant Order ---------------------------------------------------
    {
        id = "sunlit_meadows", faction = "radiant", name = "Sunlit Meadows",
        description = "A road of switchbacks through open meadow, with room to build on every side.",
        difficulty = 1, waves = 10, startGold = 200, hpScale = 1.0,
        plate = "level1", grade = "meadow", seed = 11,
        road = { {1,1}, {8,1}, {8,8}, {14,8}, {14,3}, {18,3}, {18,12}, {4,12}, {4,17}, {18,17} },
    },
    {
        id = "crystal_spires", faction = "radiant", name = "Crystal Spires",
        description = "Two roads enter from the west, join at a crossing and run on to the keep.",
        difficulty = 2, waves = 12, startGold = 220, hpScale = 1.15,
        painted = true, plate = "crystal_spires", grade = "highland", seed = 23,
        road = { {1,15}, {5,15}, {5,9}, {13,9}, {13,16}, {20,16}, {20,10}, {24,10} },
        branches = { { {1,3}, {9,3}, {9,9} } },
        blocked = { {19,2,23,6}, {15,12,18,14} },
    },
    {
        id = "celestial_citadel", faction = "radiant", name = "Celestial Citadel",
        description = "The road spirals inward to a keep at the heart of the field.",
        difficulty = 3, waves = 14, startGold = 240, hpScale = 1.3,
        grade = "golden", seed = 37,
        road = { {1,2}, {22,2}, {22,16}, {3,16}, {3,6}, {18,6}, {18,12}, {8,12}, {8,9}, {13,9} },
    },

    -- Shadow Covenant -------------------------------------------------
    {
        id = "haunted_forest", faction = "shadow", name = "Haunted Forest",
        description = "A trail that doubles back across the forest floor three times, in and out by the west edge.",
        difficulty = 1, waves = 10, startGold = 200, hpScale = 1.0,
        painted = true, plate = "haunted_forest", grade = "gloom", seed = 41,
        road = { {1,3}, {20,3}, {20,7}, {5,7}, {5,11}, {20,11}, {20,15}, {1,15} },
    },
    {
        id = "obsidian_caves", faction = "shadow", name = "Obsidian Caves",
        description = "A narrow track between rock pits, with little open floor to build on. Gold is scarce.",
        difficulty = 2, waves = 12, startGold = 160, hpScale = 1.2,
        painted = true, plate = "obsidian_caves", grade = "ember", seed = 53,
        road = { {1,9}, {6,9}, {6,3}, {12,3}, {12,15}, {18,15}, {18,9}, {24,9} },
        blocked = { {1,1,4,6}, {8,6,10,12}, {14,1,24,6}, {14,9,16,12}, {1,12,9,18}, {20,12,24,18} },
    },
    {
        id = "necropolis", faction = "shadow", name = "Necropolis",
        description = "Portal to portal around a chasm. A short road, and the dead are tougher here.",
        difficulty = 3, waves = 15, startGold = 260, hpScale = 1.4,
        painted = true, plate = "necropolis", grade = "grave", seed = 67,
        road = { {3,4}, {9,4}, {9,9}, {14,9}, {14,14}, {20,14}, {20,6}, {23,6} },
        spurs = { { {9,9}, {6,9}, {6,14}, {3,14} } },
        blocked = { {15,1,18,8} },
    },

    -- Twilight Balance ------------------------------------------------
    {
        id = "misty_borderlands", faction = "twilight", name = "Misty Borderlands",
        description = "A sunken track through the fog that climbs north, drops south, then turns east for the keep.",
        difficulty = 1, waves = 10, startGold = 200, hpScale = 1.0,
        painted = true, plate = "misty_borderlands", grade = "mist", seed = 71,
        road = { {1,9}, {6,9}, {6,3}, {12,3}, {12,15}, {17,15}, {17,6}, {24,6} },
    },
    {
        id = "ethereal_ruins", faction = "twilight", name = "Ethereal Ruins",
        description = "Two roads, one out of the ruins and one from the west, join and climb east to the keep.",
        difficulty = 2, waves = 12, startGold = 220, hpScale = 1.2,
        painted = true, plate = "ethereal_ruins", grade = "dusk", seed = 83,
        road = { {1,15}, {7,15}, {7,9}, {14,9}, {14,14}, {18,14}, {18,5}, {24,5} },
        branches = { { {3,3}, {9,3}, {9,9} } },
        blocked = { {15,2,17,8}, {1,1,2,10}, {23,11,24,18}, {20,1,22,2} },
    },
    {
        id = "nexus_of_balance", faction = "twilight", name = "Nexus of Balance",
        description = "Roads from the shadow side and the radiant side meet in the middle, then run east together.",
        difficulty = 3, waves = 15, startGold = 250, hpScale = 1.4,
        painted = true, plate = "nexus_of_balance", grade = "nexus", seed = 97,
        road = { {1,3}, {9,3}, {9,9}, {6,9}, {6,15}, {13,15}, {13,11}, {16,11}, {16,16}, {24,16} },
        branches = { { {15,1}, {15,4}, {19,4}, {19,8}, {13,8}, {13,11} } },
        blocked = { {10,11,12,13}, {17,12,19,14} },
    },

    -- Fallback territory (a faction id the game does not know) --------
    {
        id = "training_grounds", faction = "default", name = "Training Grounds",
        description = "One bend and a long straight. Fewer waves and weaker foes.",
        difficulty = 1, waves = 8, startGold = 250, hpScale = 0.85,
        grade = "meadow", seed = 101,
        road = { {1,5}, {12,5}, {12,13}, {21,13} },
    },
    {
        id = "wilderness", faction = "default", name = "Wilderness",
        description = "A road that climbs north, crosses the field and drops to the keep.",
        difficulty = 2, waves = 10, startGold = 200, hpScale = 1.0,
        grade = "highland", seed = 113,
        road = { {1,14}, {7,14}, {7,4}, {17,4}, {17,12}, {22,12} },
    },
    {
        id = "ancient_ruins", faction = "default", name = "Ancient Ruins",
        description = "Two old roads meet among the ruins and run east together to the keep.",
        difficulty = 3, waves = 14, startGold = 240, hpScale = 1.3,
        painted = true, plate = "ancient_ruins", grade = "dusk", seed = 127,
        road = { {1,15}, {6,15}, {6,9}, {14,9}, {14,14}, {20,14}, {20,5}, {24,5} },
        branches = { { {1,3}, {9,3}, {9,9} } },
        blocked = { {16,1,18,8}, {1,5,3,14}, {21,17,24,18}, {1,17,7,18} },
    },
}

local BY_ID = {}
local BY_FACTION = {}
for _, level in ipairs(LIST) do
    BY_ID[level.id] = level
    BY_FACTION[level.faction] = BY_FACTION[level.faction] or {}
    table.insert(BY_FACTION[level.faction], level)
    level.index = #BY_FACTION[level.faction]
    level.lives = Levels.LIVES
    level.image = "assets/levels/" .. level.id .. "_thumb.png"
end

-- Faction id (or table with .id) to territory key, accepting the loose
-- names older code passes ("light", "dark", "balance").
local function territory(faction)
    local id = type(faction) == "table" and faction.id or faction
    id = string.lower(tostring(id or "default"))
    if BY_FACTION[id] then return id end
    if id:find("radiant") or id:find("light") then return "radiant" end
    if id:find("shadow") or id:find("dark") then return "shadow" end
    if id:find("twilight") or id:find("balance") then return "twilight" end
    return "default"
end
Levels.territory = territory

function Levels.get(id)
    return BY_ID[tostring(id)]
end

-- Levels of a faction's territory, in campaign order.
function Levels.list(faction)
    return BY_FACTION[territory(faction)]
end

function Levels.all()
    return LIST
end

-- The level after this one in its territory, or nil.
function Levels.nextAfter(id)
    local level = BY_ID[tostring(id)]
    if not level then return nil end
    return BY_FACTION[level.faction][level.index + 1]
end

-- Waypoints to cells in order: { {x, y}, ... }.
local function expand(road)
    local cells = {}
    for i = 1, #road - 1 do
        local x0, y0, x1, y1 = road[i][1], road[i][2], road[i + 1][1], road[i + 1][2]
        local dx = (x1 > x0) and 1 or (x1 < x0 and -1 or 0)
        local dy = (y1 > y0) and 1 or (y1 < y0 and -1 or 0)
        local x, y = x0, y0
        if i == 1 then cells[#cells + 1] = { x, y } end
        repeat
            x, y = x + dx, y + dy
            cells[#cells + 1] = { x, y }
        until x == x1 and y == y1
    end
    return cells
end

-- Main road cells in order, spawn to keep (cached on the level).
function Levels.cells(level)
    if not level.cells then level.cells = expand(level.road) end
    return level.cells
end

-- Cells of each branch (entrance first) and each spur, cached.
function Levels.branchCells(level)
    if not level.branchList then
        level.branchList = {}
        for i, b in ipairs(level.branches or {}) do level.branchList[i] = expand(b) end
    end
    return level.branchList
end
local function spurCells(level)
    if not level.spurList then
        level.spurList = {}
        for i, b in ipairs(level.spurs or {}) do level.spurList[i] = expand(b) end
    end
    return level.spurList
end

-- Where enemies appear: the main road's first cell, then each branch's.
function Levels.spawns(level)
    local list = { Levels.cells(level)[1] }
    for _, b in ipairs(Levels.branchCells(level)) do list[#list + 1] = b[1] end
    return list
end

-- Grid for a level: 0 = road (main, branches, spurs), 1 = open ground,
-- 3 = painted obstacle (no building).
function Levels.grid(level)
    local grid = {}
    for y = 1, Levels.GRID_H do
        grid[y] = {}
        for x = 1, Levels.GRID_W do grid[y][x] = 1 end
    end
    for _, r in ipairs(level.blocked or {}) do
        for y = r[2], r[4] do
            for x = r[1], r[3] do
                if grid[y] and grid[y][x] then grid[y][x] = 3 end
            end
        end
    end
    for _, c in ipairs(Levels.cells(level)) do grid[c[2]][c[1]] = 0 end
    for _, list in ipairs({ Levels.branchCells(level), spurCells(level) }) do
        for _, cells in ipairs(list) do
            for _, c in ipairs(cells) do grid[c[2]][c[1]] = 0 end
        end
    end
    return grid
end

local function straightRuns(road, what)
    if type(road) ~= "table" or #road < 2 then return false, what .. " needs two waypoints" end
    for i = 1, #road - 1 do
        local a, b = road[i], road[i + 1]
        if (a[1] ~= b[1]) == (a[2] ~= b[2]) then
            return false, ("%s waypoints %d and %d are not on one row or column"):format(what, i, i + 1)
        end
    end
    for _, c in ipairs(expand(road)) do
        if c[1] < 1 or c[2] < 1 or c[1] > Levels.GRID_W or c[2] > Levels.GRID_H then
            return false, ("%s cell %d,%d is off the grid"):format(what, c[1], c[2])
        end
    end
    return true
end

-- Painted levels: straight runs on the grid, no self crossing, every
-- branch and spur ends (branch) or starts (spur) on the main road, and no
-- obstacle rectangle covers a road cell.
local function validatePainted(level)
    local ok, err = straightRuns(level.road, "road")
    if not ok then return false, err end
    local onMain = {}
    for _, c in ipairs(Levels.cells(level)) do
        local key = c[1] .. "," .. c[2]
        if onMain[key] then return false, "road crosses itself at " .. key end
        onMain[key] = true
    end
    for i, b in ipairs(level.branches or {}) do
        ok, err = straightRuns(b, "branch " .. i)
        if not ok then return false, err end
        local last = b[#b]
        if not onMain[last[1] .. "," .. last[2]] then return false, "branch " .. i .. " must end on the main road" end
    end
    for i, b in ipairs(level.spurs or {}) do
        ok, err = straightRuns(b, "spur " .. i)
        if not ok then return false, err end
        if not onMain[b[1][1] .. "," .. b[1][2]] then return false, "spur " .. i .. " must start on the main road" end
    end
    local grid = Levels.grid(level)
    for _, r in ipairs(level.blocked or {}) do
        for y = r[2], r[4] do
            for x = r[1], r[3] do
                if not (grid[y] and grid[y][x]) then return false, "blocked cell off the grid" end
                if grid[y][x] == 0 then return false, ("blocked rectangle covers road at %d,%d"):format(x, y) end
            end
        end
    end
    return true
end

-- Returns true, or false and the first problem found.
function Levels.validate(level)
    if level.painted then return validatePainted(level) end
    local road = level.road
    if type(road) ~= "table" or #road < 2 then return false, "road needs two waypoints" end
    for i = 1, #road - 1 do
        local a, b = road[i], road[i + 1]
        if (a[1] ~= b[1]) == (a[2] ~= b[2]) then
            return false, ("waypoints %d and %d are not on one row or column"):format(i, i + 1)
        end
    end
    local cells = Levels.cells(level)
    local order = {}
    for i, c in ipairs(cells) do
        if c[1] < 1 or c[2] < 1 or c[1] > Levels.GRID_W or c[2] > Levels.GRID_H then
            return false, ("cell %d,%d is off the grid"):format(c[1], c[2])
        end
        local key = c[1] .. "," .. c[2]
        if order[key] then return false, "road crosses itself at " .. key end
        order[key] = i
    end
    if cells[1][1] ~= 1 or cells[2][1] ~= 2 then return false, "road must start on the west edge heading east" end
    local n = #cells
    for k = 1, 3 do
        local c, p = cells[n - k + 1], cells[n - k]
        if not p or c[1] - p[1] ~= 1 or c[2] ~= p[2] then
            return false, "last run must head east into the keep for at least 3 cells (the gate art spans them)"
        end
    end
    if cells[n][1] > Levels.GRID_W - 1 then return false, "keep needs one free column east of it" end
    for i, c in ipairs(cells) do
        for dy = -1, 1 do
            for dx = -1, 1 do
                local j = order[(c[1] + dx) .. "," .. (c[2] + dy)]
                if j and math.abs(j - i) > 2 then
                    return false, ("road touches itself near %d,%d"):format(c[1], c[2])
                end
                -- orthogonal neighbors must be the previous or next cell
                if j and (dx == 0 or dy == 0) and math.abs(j - i) > 1 then
                    return false, ("road runs side by side near %d,%d"):format(c[1], c[2])
                end
            end
        end
    end
    return true
end

return Levels
