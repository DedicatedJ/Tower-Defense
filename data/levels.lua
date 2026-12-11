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
-- Plates: sprites/maps/<plate>.png when it exists (painted, see
-- art/README.md); otherwise systems/plate.lua builds one from the
-- sunlit_meadows painting, graded with the level's `grade`.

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
        description = "Three long folds of road. Towers between the folds reach two lanes at once.",
        difficulty = 2, waves = 12, startGold = 220, hpScale = 1.15,
        grade = "highland", seed = 23,
        road = { {1,4}, {6,4}, {6,14}, {11,14}, {11,4}, {16,4}, {16,14}, {21,14} },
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
        description = "A winding trail under a dim sky, doubling back on itself twice.",
        difficulty = 1, waves = 10, startGold = 200, hpScale = 1.0,
        grade = "gloom", seed = 41,
        road = { {1,9}, {5,9}, {5,3}, {10,3}, {10,15}, {15,15}, {15,6}, {19,6}, {19,11}, {22,11} },
    },
    {
        id = "obsidian_caves", faction = "shadow", name = "Obsidian Caves",
        description = "Five tight switchbacks with only two rows of ground between them. Gold is scarce.",
        difficulty = 2, waves = 12, startGold = 160, hpScale = 1.2,
        grade = "ember", seed = 53,
        road = { {1,3}, {20,3}, {20,6}, {3,6}, {3,9}, {20,9}, {20,12}, {3,12}, {3,15}, {21,15} },
    },
    {
        id = "necropolis", faction = "shadow", name = "Necropolis",
        description = "A short road to the keep. Every wave arrives fast, and the dead are tougher here.",
        difficulty = 3, waves = 15, startGold = 260, hpScale = 1.4,
        grade = "grave", seed = 67,
        road = { {1,15}, {8,15}, {8,4}, {16,4}, {16,13}, {22,13} },
    },

    -- Twilight Balance ------------------------------------------------
    {
        id = "misty_borderlands", faction = "twilight", name = "Misty Borderlands",
        description = "A long road across grey fields, folding back before it turns for the keep.",
        difficulty = 1, waves = 10, startGold = 200, hpScale = 1.0,
        grade = "mist", seed = 71,
        road = { {1,3}, {12,3}, {12,9}, {4,9}, {4,15}, {19,15}, {19,8}, {22,8} },
    },
    {
        id = "ethereal_ruins", faction = "twilight", name = "Ethereal Ruins",
        description = "The road steps down the field like a stair, then climbs to the keep.",
        difficulty = 2, waves = 12, startGold = 220, hpScale = 1.2,
        grade = "dusk", seed = 83,
        road = { {1,3}, {5,3}, {5,7}, {9,7}, {9,11}, {13,11}, {13,15}, {17,15}, {17,7}, {22,7} },
    },
    {
        id = "nexus_of_balance", faction = "twilight", name = "Nexus of Balance",
        description = "Two deep folds meet in the middle of the field. Short road, strong foes.",
        difficulty = 3, waves = 15, startGold = 250, hpScale = 1.4,
        grade = "nexus", seed = 97,
        road = { {1,9}, {6,9}, {6,2}, {12,2}, {12,16}, {18,16}, {18,9}, {22,9} },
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
        description = "The road rings the field and curls into a keep inside the ring.",
        difficulty = 3, waves = 14, startGold = 240, hpScale = 1.3,
        grade = "dusk", seed = 127,
        road = { {1,16}, {21,16}, {21,3}, {4,3}, {4,12}, {16,12}, {16,7}, {19,7} },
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

-- Road cells in order: { {x, y}, ... } (cached on the level).
function Levels.cells(level)
    if level.cells then return level.cells end
    local cells = {}
    local road = level.road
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
    level.cells = cells
    return cells
end

-- Grid for a level: 0 = road, 1 = open ground.
function Levels.grid(level)
    local grid = {}
    for y = 1, Levels.GRID_H do
        grid[y] = {}
        for x = 1, Levels.GRID_W do grid[y][x] = 1 end
    end
    for _, c in ipairs(Levels.cells(level)) do grid[c[2]][c[1]] = 0 end
    return grid
end

-- Returns true, or false and the first problem found.
function Levels.validate(level)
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
