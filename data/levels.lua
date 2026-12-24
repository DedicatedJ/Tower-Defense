-- Levels: the one source of truth for every battlefield.
--
-- Each battlefield is 32 x 18 units, the whole 16:9 screen. A unit is 32
-- world pixels (world 1024 x 576), drawn at 40 px on the 1280 x 720 design
-- screen; the road is 2 units wide (64 world px, 80 design px). Positions
-- are in units, {0, 0} at the top left, fractions allowed. A point just
-- off the map (x -1 or 33, y -1 or 19) makes a road enter from the edge.
--
--   paths   = { {waypoints}, ... }  roads, entrance to keep. The road runs
--       straight between waypoints and its corners are rounded
--       (systems/path.lua). The string "portal" between two waypoints means
--       foes vanish at the first and reappear at the second. paths[1] is
--       the main road; its last point is the keep. More paths are more
--       entrances: each runs on to the keep (they share the last stretch),
--       and waves take turns between them (data/waves.lua `>n` picks one).
--   spurs   = { {waypoints}, ... }  road nobody walks (painted dead ends);
--       no building on it.
--   blocked = { {x1, y1, x2, y2}, ... }  rectangles in units with rocks,
--       pits or ruins painted on them; no building there.
--   zones   = { {x1, y1, x2, y2}, ... }  optional: where towers may be
--       built. Without zones the whole field is open.
--   roadWidth  optional, world px (default Levels.ROAD_WIDTH). Painted
--       plates set it to their painted road, curbs included, read off
--       the plate (2026-12-16); towers keep clear of that edge.
-- Towers stand anywhere open: off the road, the spurs, the blocked
-- rectangles and the HUD, and apart from other towers (systems/level.lua).
-- Levels.validate checks the data.
--
-- Lives are 20 on every field so the star rule "15+ lives left" means the
-- same thing everywhere (Save.STAR_RULES). Difficulty comes from the road
-- length, wave count, starting gold and foe toughness (hpScale).
--
-- Plates: sprites/maps/<plate>.png or .jpg when it exists (painted, see
-- art/README.md); otherwise systems/plate.lua builds one from the
-- sunlit_meadows painting, graded with the level's `grade`, with the roads
-- drawn from this data. A painted plate is drawn as is: its painted road is
-- the road (`painted = true`).

local Levels = {}

Levels.COLS, Levels.ROWS = 32, 18
Levels.UNIT = 32                          -- world px per unit
Levels.WIDTH, Levels.HEIGHT = Levels.COLS * Levels.UNIT, Levels.ROWS * Levels.UNIT
Levels.ROAD_WIDTH = 64                    -- world px (80 on the design screen)
Levels.LIVES = 20

-- The battle HUD boxes on the 1280 x 720 design screen ({x, y, w, h}),
-- PR #4's four plus the satchel. Towers are not built under them
-- (systems/level.lua); roads keep out of them (Levels.hudConflicts). On a
-- screen that is not 16:9 the boxes are pinned to the screen edges, so
-- they never cover more of the map than this.
Levels.DESIGN_SCALE = 1.25                -- design px per world px
Levels.HUD = {
    status   = { 460, 6, 360, 40 },       -- gold, lives, wave
    controls = { 1004, 6, 270, 44 },      -- pause, speed, call wave
    help     = { 960, 10, 36, 36 },       -- the ? button left of pause (key help)
    hero     = { 6, 630, 284, 84 },       -- champion and abilities
    towers   = { 1004, 630, 270, 84 },    -- tower buttons
    satchel  = { 880, 630, 116, 84 },     -- Repair Kit, Freeze
}
Levels.HUD_ORDER = { "status", "help", "controls", "hero", "satchel", "towers" }

-- The HUD boxes in world px ({x, y, w, h}).
function Levels.hudWorld()
    local k, out = Levels.DESIGN_SCALE, {}
    for _, name in ipairs(Levels.HUD_ORDER) do
        local b = Levels.HUD[name]
        out[#out + 1] = { b[1] / k, b[2] / k, b[3] / k, b[4] / k, name = name }
    end
    return out
end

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
        roadWidth = 46, painted = true, plate = "sunlit_meadows", grade = "meadow", seed = 11,
        paths = {
            { {-1,2.05}, {9.2,2.05}, {9.2,6.82}, {17.2,6.82}, {17.2,2.05}, {25.92,2.05}, {25.92,10.42}, {4.97,10.42}, {4.97,14.72}, {21.1,14.72} },
        },
    },
    {
        id = "crystal_spires", faction = "radiant", name = "Crystal Spires",
        description = "Two roads enter from the west, join at a crossing and run on to the keep.",
        difficulty = 2, waves = 12, startGold = 220, hpScale = 1.15,
        roadWidth = 42, painted = true, plate = "crystal_spires", grade = "highland", seed = 23,
        paths = {
            { {-1,14.42}, {6.15,14.42}, {6.15,8.48}, {16.67,8.48}, {16.67,13.93}, {25.86,13.93}, {25.86,9.5}, {31.33,9.5} },
            { {-1,2.72}, {11.34,2.72}, {11.34,8.48}, {16.67,8.48}, {16.67,13.93}, {25.86,13.93}, {25.86,9.5}, {31.33,9.5} },
        },
        blocked = { {23.7,0.93,30.75,6.33}, {18.7,10.0,23.95,12.95} },
    },
    {
        id = "celestial_citadel", faction = "radiant", name = "Celestial Citadel",
        description = "The road spirals inward to a keep at the heart of the field.",
        difficulty = 3, waves = 13, startGold = 240, hpScale = 1.3,
        -- painted (2026-12-23) onto the road it already had; roadWidth stays
        -- the default 64, wider than the painted 43, so tower spots did not change
        painted = true, plate = "celestial_citadel", grade = "golden", seed = 37,
        paths = {
            { {-1,2.5}, {28.67,2.5}, {28.67,14.5}, {3.33,14.5}, {3.33,6}, {23.33,6}, {23.33,11}, {10,11}, {10,8.5}, {16.67,8.5} },
        },
    },
    {
        -- Map 4, the road out: the Emberwaste (docs/DESIGN.md section 1)
        id = "dawnward_pass", faction = "radiant", name = "The Dawnward Pass",
        description = "Two roads cross the ash: one switches back past a smouldering crater, one runs straight. They meet before the keep.",
        difficulty = 3, waves = 14, startGold = 260, hpScale = 1.5,
        roadWidth = 44, painted = true, plate = "dawnward_pass", grade = "ember", seed = 131,
        paths = {
            { {-1,2.03}, {9.15,2.03}, {9.15,10.44}, {17.19,10.44}, {17.19,2.03}, {25.88,2.03}, {25.88,6.96}, {31.4,6.96} },
            { {-1,13.7}, {25.88,13.7}, {25.88,6.96}, {31.4,6.96} },
        },
        blocked = { {10.0,6.0,12.3,9.5} },
    },
    {
        -- Map 5, the road out: the Emberwaste
        id = "cinder_flats", faction = "radiant", name = "The Pilgrim Road",
        description = "Two roads cross the cinders: one zigzags past a rubble pit, one runs straight east. They meet and climb to the keep.",
        difficulty = 4, waves = 15, startGold = 280, hpScale = 1.6,
        roadWidth = 42, painted = true, plate = "cinder_flats", grade = "ember", seed = 173,
        paths = {
            { {-1,2.0}, {6.28,2.0}, {6.28,8.84}, {12.03,8.84}, {12.03,3.93}, {17.62,3.93}, {17.62,11.03}, {24.04,11.03}, {24.04,6.04}, {31.4,6.04} },
            { {-1,13.88}, {17.62,13.88}, {17.62,11.03}, {24.04,11.03}, {24.04,6.04}, {31.4,6.04} },
        },
        blocked = { {13.5,5.9,16.1,9.2} },
    },
    {
        -- Map 6, the road out: the Emberwaste
        id = "ashen_causeway", faction = "radiant", name = "The Scorched Approach",
        description = "One long causeway snakes north and south across the ash before it reaches the keep.",
        difficulty = 4, waves = 15, startGold = 300, hpScale = 1.7,
        roadWidth = 42, painted = true, plate = "ashen_causeway", grade = "ember", seed = 179,
        paths = {
            { {-1,7.92}, {3.97,7.92}, {3.97,2.85}, {9.88,2.85}, {9.88,13.02}, {16.04,13.02}, {16.04,2.85}, {21.95,2.85}, {21.95,13.02}, {26.98,13.02}, {26.98,7.91}, {31.4,7.91} },
        },
        blocked = { {5.3,10.0,8.5,14.0} },
    },

    -- Shadow Covenant -------------------------------------------------
    {
        id = "haunted_forest", faction = "shadow", name = "Haunted Forest",
        description = "A trail that doubles back across the forest floor three times, in and out by the west edge.",
        difficulty = 1, waves = 10, startGold = 200, hpScale = 1.0,
        roadWidth = 44, painted = true, plate = "haunted_forest", grade = "gloom", seed = 41,
        paths = {
            { {-1,2.25}, {25.81,2.25}, {25.81,6.43}, {6.39,6.43}, {6.39,10.49}, {25.81,10.49}, {25.81,14.64}, {0.71,14.64} },
        },
    },
    {
        id = "obsidian_caves", faction = "shadow", name = "Obsidian Caves",
        description = "A narrow track between rock pits, with little open floor to build on. Gold is scarce.",
        difficulty = 2, waves = 12, startGold = 160, hpScale = 1.2,
        roadWidth = 36, painted = true, plate = "obsidian_caves", grade = "ember", seed = 53,
        paths = {
            { {-1,8.55}, {7.27,8.55}, {7.27,2.5}, {15.5,2.5}, {15.5,14.85}, {23.27,14.85}, {23.27,8.55}, {31.34,8.55} },
        },
        blocked = { {0,0,5.51,6.19}, {9.58,5.18,13.56,12.3}, {17.53,0,32,6.19}, {17.53,8.21,21.48,12.3}, {0,11.28,12.24,18}, {25.42,11.28,32,18} },
    },
    {
        id = "necropolis", faction = "shadow", name = "Necropolis",
        description = "Portal to portal around a chasm. A short road, and the dead are tougher here.",
        difficulty = 3, waves = 13, startGold = 260, hpScale = 1.4,
        roadWidth = 46, painted = true, plate = "necropolis", grade = "grave", seed = 67,
        paths = {
            { {3.15,4.08}, {11.04,4.08}, {11.04,8.97}, {17.73,8.97}, {17.73,13.04}, {25.39,13.04}, {25.39,5.98}, {29.87,5.98} },
        },
        spurs = { { {11.04,8.97}, {6.9,8.97}, {6.9,13.04}, {3.15,13.04} } },
        blocked = { {18.39,0,23.62,8.37} },
    },
    {
        -- Map 4, the road out: the Mirefen
        id = "ossuary_road", faction = "shadow", name = "The Ossuary Road",
        description = "Two causeways cross the fen, join above a black pool and run on to the keep.",
        difficulty = 3, waves = 14, startGold = 270, hpScale = 1.5,
        roadWidth = 44, painted = true, plate = "ossuary_road", grade = "grave", seed = 137,
        paths = {
            { {-1,2.28}, {9.28,2.28}, {9.28,8.92}, {17.21,8.92}, {17.21,13.75}, {23.91,13.75}, {23.91,3.85}, {31.4,3.85} },
            { {-1,13.75}, {5.97,13.75}, {5.97,8.92}, {9.28,8.92}, {17.21,8.92}, {17.21,13.75}, {23.91,13.75}, {23.91,3.85}, {31.4,3.85} },
        },
        blocked = { {11.2,10.8,15.3,15.0} },
    },
    {
        -- Map 5, the road out: the Mirefen
        id = "fenwatch_crossing", faction = "shadow", name = "Blackwater Crossing",
        description = "A road from the north and one from the west meet below a black pool and wind east to the keep.",
        difficulty = 4, waves = 15, startGold = 280, hpScale = 1.6,
        roadWidth = 44, painted = true, plate = "fenwatch_crossing", grade = "grave", seed = 151,
        paths = {
            { {7.01,-1}, {7.01,5.89}, {13.96,5.89}, {13.96,12.03}, {21.09,12.03}, {21.09,4.89}, {31.4,4.89} },
            { {-1,11.03}, {9.93,11.03}, {9.93,14.0}, {13.96,14.0}, {13.96,12.03}, {21.09,12.03}, {21.09,4.89}, {31.4,4.89} },
        },
        blocked = { {15.6,6.9,19.5,10.9} },
    },
    {
        -- Map 6, the road out: the Mirefen
        id = "drowned_road", faction = "shadow", name = "The Sunken Graves",
        description = "One causeway loops north and south across the drowned fen, past a sunken pool, to the keep.",
        difficulty = 4, waves = 15, startGold = 300, hpScale = 1.7,
        roadWidth = 44, painted = true, plate = "drowned_road", grade = "grave", seed = 157,
        paths = {
            { {-1,2.83}, {5.11,2.83}, {5.11,12.91}, {10.86,12.91}, {10.86,2.78}, {16.95,2.78}, {16.95,12.92}, {22.98,12.92}, {22.98,2.77}, {27.95,2.77}, {27.95,9.81}, {31.4,9.81} },
        },
        blocked = { {6.4,5.6,9.6,9.5} },
    },

    -- Twilight Balance ------------------------------------------------
    {
        id = "misty_borderlands", faction = "twilight", name = "Misty Borderlands",
        description = "A sunken track through the fog that climbs north, drops south, then turns east for the keep.",
        difficulty = 1, waves = 10, startGold = 200, hpScale = 1.0,
        roadWidth = 40, painted = true, plate = "misty_borderlands", grade = "mist", seed = 71,
        paths = {
            { {-1,8.61}, {7.92,8.61}, {7.92,2.87}, {14.86,2.87}, {14.86,14.35}, {22.09,14.35}, {22.09,5.82}, {31.33,5.82} },
        },
    },
    {
        id = "ethereal_ruins", faction = "twilight", name = "Ethereal Ruins",
        description = "Two roads, one out of the ruins and one from the west, join and climb east to the keep.",
        difficulty = 2, waves = 12, startGold = 220, hpScale = 1.2,
        roadWidth = 38, painted = true, plate = "ethereal_ruins", grade = "dusk", seed = 83,
        paths = {
            { {-1,14.44}, {8.08,14.44}, {8.08,8.41}, {17.54,8.41}, {17.54,13.53}, {23.73,13.53}, {23.73,4.56}, {31.35,4.56} },
            { {3.12,2.62}, {11.33,2.62}, {11.33,8.41}, {17.54,8.41}, {17.54,13.53}, {23.73,13.53}, {23.73,4.56}, {31.35,4.56} },
        },
        blocked = { {18.33,1.05,22.78,7.94}, {0,0,2.5,9.93}, {29.41,9.93,32,18}, {25.54,0,29.41,2.1} },
    },
    {
        id = "nexus_of_balance", faction = "twilight", name = "Nexus of Balance",
        description = "Roads from the shadow side and the radiant side meet in the middle, then run east together.",
        difficulty = 3, waves = 13, startGold = 250, hpScale = 1.4,
        roadWidth = 31, painted = true, plate = "nexus_of_balance", grade = "nexus", seed = 97,
        paths = {
            { {-1,2.54}, {10.93,2.54}, {10.93,8.44}, {7.0,8.44}, {7.0,14.29}, {16.2,14.29}, {16.2,10.38}, {20.98,10.38}, {20.98,15.22}, {31.34,15.22} },
            { {22.18,-1}, {22.18,3.49}, {24.82,3.49}, {24.82,7.47}, {16.2,7.47}, {16.2,10.38}, {20.98,10.38}, {20.98,15.22}, {31.34,15.22} },
        },
        blocked = { {11.12,9.87,15.6,12.83}, {21.5,10.8,25.33,13.87} },
    },
    {
        -- Map 4, the road out: the Frostmarch
        id = "thornveil_hollow", faction = "twilight", name = "Thornveil Hollow",
        description = "A road comes down from the north, around a frozen pond, and winds east to the keep.",
        difficulty = 3, waves = 14, startGold = 260, hpScale = 1.5,
        roadWidth = 48, painted = true, plate = "thornveil_hollow", grade = "mist", seed = 139,
        paths = {
            { {8.52,-1}, {8.52,5.95}, {3.5,5.95}, {3.5,12.43}, {14.04,12.43}, {14.04,4.9}, {21.04,4.9}, {21.04,12.43}, {27.02,12.43}, {27.02,8.47}, {31.4,8.47} },
        },
        blocked = { {5.9,7.4,11.75,11.0} },
    },
    {
        -- Map 5, the road out: the Frostmarch
        id = "rimeglass_ford", faction = "twilight", name = "Rimeglass Mere",
        description = "A road from the north and one from the west meet beside a frozen pond and wind east to the keep.",
        difficulty = 4, waves = 15, startGold = 280, hpScale = 1.6,
        roadWidth = 44, painted = true, plate = "rimeglass_ford", grade = "mist", seed = 163,
        paths = {
            { {3.97,-1}, {3.97,5.08}, {11.95,5.08}, {11.95,12.25}, {18.95,12.25}, {18.95,4.38}, {25.72,4.38}, {25.72,8.6}, {31.4,8.6} },
            { {-1,12.73}, {11.95,12.73}, {11.95,12.25}, {18.95,12.25}, {18.95,4.38}, {25.72,4.38}, {25.72,8.6}, {31.4,8.6} },
        },
        blocked = { {5.7,7.3,11.3,11.1} },
    },
    {
        -- Map 6, the road out: the Frostmarch
        id = "whiteveil_pass", faction = "twilight", name = "The Silent Pass",
        description = "A road comes down from the north, around a boulder field, and winds back and forth east to the keep.",
        difficulty = 4, waves = 15, startGold = 300, hpScale = 1.7,
        roadWidth = 48, painted = true, plate = "whiteveil_pass", grade = "mist", seed = 167,
        paths = {
            { {8.43,-1}, {8.43,6.04}, {3.52,6.04}, {3.52,12.77}, {9.32,12.77}, {9.32,8.03}, {14.89,8.03}, {14.89,12.87}, {20.85,12.87}, {20.85,3.94}, {26.12,3.94}, {26.12,11.99}, {31.4,11.99} },
        },
        blocked = { {4.6,7.1,8.0,11.1} },
    },

    -- Fallback territory (a faction id the game does not know) --------
    {
        id = "training_grounds", faction = "default", name = "Training Grounds",
        description = "One bend and a long straight. Fewer waves and weaker foes.",
        difficulty = 1, waves = 8, startGold = 250, hpScale = 0.85,
        grade = "meadow", seed = 101,
        paths = {
            { {-1,4.5}, {15.33,4.5}, {15.33,12.5}, {27.33,12.5} },
        },
    },
    {
        id = "wilderness", faction = "default", name = "Wilderness",
        description = "A road that climbs north, crosses the field and drops to the keep.",
        difficulty = 2, waves = 10, startGold = 200, hpScale = 1.0,
        grade = "highland", seed = 113,
        paths = {
            { {-1,13.5}, {8.67,13.5}, {8.67,3.5}, {22,3.5}, {22,11.5}, {28.67,11.5} },
        },
    },
    {
        id = "ancient_ruins", faction = "default", name = "Ancient Ruins",
        description = "Two old roads meet among the ruins and run east together to the keep.",
        difficulty = 3, waves = 14, startGold = 240, hpScale = 1.3,
        roadWidth = 46, painted = true, plate = "ancient_ruins", grade = "dusk", seed = 127,
        paths = {
            { {-1,14.48}, {6.66,14.48}, {6.66,8.57}, {18.01,8.57}, {18.01,13.51}, {25.36,13.51}, {25.36,4.61}, {31.28,4.61} },
            { {-1,2.8}, {10.68,2.8}, {10.68,8.57}, {18.01,8.57}, {18.01,13.51}, {25.36,13.51}, {25.36,4.61}, {31.28,4.61} },
        },
        blocked = { {19.91,0,23.64,8.1}, {0,4.25,3.6,14.01}, {26.22,16.06,32,18}, {0,16.06,8.66,18} },
    },
}

-- The world maps, 7 to 15, by map number (docs/DESIGN.md section 2): one
-- shared level each, the same for every faction (faction = "world"). All nine
-- are painted, their roads traced on the paintings. Maps with waves, gold and
-- foe health (all nine) can be played: Levels.get, Levels.world, and the World
-- map screen (states/world_map.lua). They are not in LIST or any faction's
-- list. Names and cards: Story.world.maps.
Levels.WORLD = {
    [7] = {
        id = "world_ancient_ruins", faction = "world", map = 7, biome = "frostmarch", name = "Ancient Ruins",
        description = "Two roads from the west meet among the snowbound ruins and wind east to the keep.",
        difficulty = 4, waves = 16, startGold = 320, hpScale = 1.8,
        roadWidth = 44, painted = true, plate = "world_ancient_ruins", grade = "mist",
        paths = {
            { {-1,14.42}, {6.34,14.42}, {6.34,8.42}, {17.26,8.42}, {17.26,13.3}, {25.32,13.3}, {25.32,4.55}, {31.4,4.55} },
            { {-1,2.64}, {9.92,2.64}, {9.92,8.42}, {17.26,8.42}, {17.26,13.3}, {25.32,13.3}, {25.32,4.55}, {31.4,4.55} },
        },
        blocked = { {19.8,0,23.5,8.0}, {0,3.8,3.65,13.3}, {0,15.7,8.15,18}, {26.0,15.6,32,18} },
    },
    [8] = {
        id = "world_wilderness", faction = "world", map = 8, biome = "frostmarch", name = "Wilderness",
        description = "One long road comes down from the north, past a frozen lake, and winds east to the keep.",
        difficulty = 4, waves = 16, startGold = 340, hpScale = 2.0,
        roadWidth = 43, painted = true, plate = "world_wilderness", grade = "mist",
        paths = {
            { {22.07,-1}, {22.07,4.08}, {3.95,4.08}, {3.95,8.95}, {17.95,8.95}, {17.95,13.66}, {23.88,13.66}, {23.88,8.58}, {28.08,8.58}, {28.08,12.08}, {31.4,12.08} },
        },
        blocked = { {6.4,10.7,15.1,14.4} },
    },
    [9] = {
        id = "world_veiled_heights", faction = "world", map = 9, biome = "frostmarch", name = "The Veiled Heights",
        description = "Two roads come down from the north and share one long stretch before the keep.",
        difficulty = 4, waves = 15, startGold = 360, hpScale = 2.3,
        roadWidth = 44, painted = true, plate = "world_veiled_heights", grade = "mist",
        paths = {
            { {8.46,-1}, {8.46,5.99}, {3.55,5.99}, {3.55,12.7}, {9.38,12.7}, {9.38,8.0}, {16.06,8.0}, {16.06,12.98}, {23.6,12.98}, {23.6,9.66}, {28.3,9.66}, {28.3,12.38}, {31.4,12.38} },
            { {22.25,-1}, {22.25,3.13}, {27.45,3.13}, {27.45,6.32}, {16.06,6.32}, {16.06,8.0}, {16.06,12.98}, {23.6,12.98}, {23.6,9.66}, {28.3,9.66}, {28.3,12.38}, {31.4,12.38} },
        },
        blocked = { {4.7,7.1,8.35,11.6} },
    },
    [10] = {
        id = "world_cinder_fields", faction = "world", map = 10, biome = "emberwaste", name = "The Cinder Fields",
        description = "Two roads from the west stay apart across the ash and meet late, before the keep.",
        difficulty = 4, waves = 17, startGold = 460, hpScale = 2.4,
        roadWidth = 44, painted = true, plate = "world_cinder_fields", grade = "ember",
        paths = {
            { {-1,2.96}, {8.08,2.96}, {8.08,7.03}, {14.1,7.03}, {14.1,2.96}, {20.01,2.96}, {20.01,8.64}, {24.34,8.64}, {24.34,13.61}, {28.45,13.61}, {28.45,5.58}, {31.4,5.58} },
            { {-1,13.95}, {8.08,13.95}, {8.08,10.42}, {14.1,10.42}, {14.1,13.95}, {20.01,13.95}, {20.01,8.64}, {24.34,8.64}, {24.34,13.61}, {28.45,13.61}, {28.45,5.58}, {31.4,5.58} },
        },
        blocked = { {15.8,5.2,18.3,11.8} },
    },
    [11] = {
        id = "world_cairn_of_kings", faction = "world", map = 11, biome = "emberwaste", name = "The Cairn of Kings",
        description = "Two roads, from the west and the east, spiral in to a keep in the middle of the field.",
        difficulty = 4, waves = 17, startGold = 480, hpScale = 2.5,
        roadWidth = 45, painted = true, plate = "world_cairn_of_kings", grade = "ember",
        paths = {
            { {-1,2.65}, {26.68,2.65}, {26.68,11.26}, {10.13,11.26}, {10.13,8.71}, {16.08,8.71} },
            { {33,14.59}, {4.06,14.59}, {4.06,6.12}, {22.08,6.12}, {22.08,8.71}, {16.08,8.71} },
        },
    },
    [12] = {
        id = "world_broken_wardline", faction = "world", map = 12, biome = "emberwaste", name = "The Broken Wardline",
        description = "One very long road runs back and forth past two old wardstones to the keep.",
        difficulty = 4, waves = 16, startGold = 520, hpScale = 2.6,
        roadWidth = 46, painted = true, plate = "world_broken_wardline", grade = "ember",
        paths = {
            { {-1,2.99}, {26.17,2.99}, {26.17,8.36}, {5.02,8.36}, {5.02,13.74}, {31.4,13.74} },
        },
        blocked = { {14.5,4.1,17.5,7.2}, {14.5,9.5,17.5,12.6} },
    },
    [13] = {
        id = "world_reedwater_causeway", faction = "world", map = 13, biome = "mirefen", name = "Reedwater Causeway",
        description = "Two roads, from the west and the east, meet and wind down to a keep mid-field.",
        difficulty = 4, waves = 18, startGold = 540, hpScale = 2.7,
        roadWidth = 43, painted = true, plate = "world_reedwater_causeway", grade = "grave",
        paths = {
            { {-1,2.98}, {3.75,2.98}, {3.75,13.6}, {8.75,13.6}, {8.75,2.98}, {16.04,2.98}, {16.04,6.54}, {12.07,6.54}, {12.07,10.22}, {19.93,10.22}, {19.93,13.86}, {14.45,13.86} },
            { {33,2.98}, {28.25,2.98}, {28.25,13.6}, {23.24,13.6}, {23.24,2.98}, {16.04,2.98}, {16.04,6.54}, {12.07,6.54}, {12.07,10.22}, {19.93,10.22}, {19.93,13.86}, {14.45,13.86} },
        },
        blocked = { {5.0,5.7,7.4,10.5}, {24.6,5.7,27.0,10.6} },
    },
    [14] = {
        id = "world_drowned_streets", faction = "world", map = 14, biome = "mirefen", name = "The Drowned Streets",
        description = "Three roads, two from the north and one from the west, join between flooded houses.",
        difficulty = 4, waves = 18, startGold = 720, hpScale = 2.3,
        roadWidth = 47, painted = true, plate = "world_drowned_streets", grade = "grave",
        paths = {
            { {9.08,-1}, {9.08,8.66}, {15.55,8.66}, {15.55,13.48}, {21.57,13.48}, {21.57,6.74}, {27.26,6.74}, {27.26,9.98}, {31.4,9.98} },
            { {-1,13.48}, {9.08,13.48}, {9.08,8.66}, {15.55,8.66}, {15.55,13.48}, {21.57,13.48}, {21.57,6.74}, {27.26,6.74}, {27.26,9.98}, {31.4,9.98} },
            { {22.3,-1}, {22.3,3.06}, {15.55,3.06}, {15.55,8.66}, {15.55,13.48}, {21.57,13.48}, {21.57,6.74}, {27.26,6.74}, {27.26,9.98}, {31.4,9.98} },
        },
        blocked = { {0,0,6.0,6.2}, {10.9,1.7,13.7,6.6}, {17.2,4.8,19.8,8.9}, {11.0,10.9,13.6,15.3}, {23.1,12.0,31.7,15.8} },
    },
    [15] = {
        id = "world_hollow_throne", faction = "world", map = 15, biome = "mirefen", name = "The Hollow Throne",
        description = "One very long road spirals out of the Rift, mid-field, to the keep in the west.",
        difficulty = 4, waves = 16, startGold = 660, hpScale = 2.9,
        roadWidth = 44, painted = true, plate = "world_hollow_throne", grade = "grave",
        paths = {
            { {18.3,8.8}, {21.57,8.8}, {21.57,11.94}, {10.56,11.94}, {10.56,5.62}, {25.32,5.62}, {25.32,14.73}, {5.19,14.73}, {5.19,2.76}, {1.5,2.76} },
        },
        blocked = { {11.8,6.8,18.25,10.8} },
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

-- World maps that can be played, in map order
local WORLD_LIST = {}
for n = 7, 15 do
    local level = Levels.WORLD[n]
    if level and level.waves then
        BY_ID[level.id] = level
        WORLD_LIST[#WORLD_LIST + 1] = level
        level.index = #WORLD_LIST
        level.lives = Levels.LIVES
    end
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

-- World maps with waves, the same list for every faction.
function Levels.world()
    return WORLD_LIST
end

-- True for the shared world maps, 7 to 15 (by level id)
function Levels.isWorld(id)
    local level = BY_ID[tostring(id)]
    return level ~= nil and level.faction == "world"
end

-- The level after this one in its campaign, or nil: a faction's map 6 leads
-- to map 7, the first world map.
function Levels.nextAfter(id)
    local level = BY_ID[tostring(id)]
    if not level then return nil end
    if level.faction == "world" then return WORLD_LIST[level.index + 1] end
    return BY_FACTION[level.faction][level.index + 1] or (level.faction ~= "default" and WORLD_LIST[1] or nil)
end

-- Waypoints (units, "portal" markers) to pieces of world-pixel points
function Levels.pieces(waypoints)
    local u = Levels.UNIT
    local pieces, cur = {}, {}
    for _, wp in ipairs(waypoints) do
        if wp == "portal" then
            pieces[#pieces + 1] = cur
            cur = {}
        else
            cur[#cur + 1] = { wp[1] * u, wp[2] * u }
        end
    end
    pieces[#pieces + 1] = cur
    return pieces
end

-- Number of entrances (roads) on a level
function Levels.entrances(level)
    return #level.paths
end

-- The keep: the main road's last point, in world px
function Levels.keep(level)
    local p = level.paths[1]
    local last = p[#p]
    return last[1] * Levels.UNIT, last[2] * Levels.UNIT
end

local function inside(x, y, r, pad)
    return x > r[1] + pad and x < r[3] - pad and y > r[2] + pad and y < r[4] - pad
end

-- Returns true, or false and the first problem found.
function Levels.validate(level)
    local paths = level.paths
    if type(paths) ~= "table" or #paths == 0 then return false, "no paths" end
    local slack = 1.5   -- units a road may run off the map to enter or leave
    for pi, wps in ipairs(paths) do
        local n = 0
        for _, piece in ipairs(Levels.pieces(wps)) do
            if #piece < 2 then return false, ("path %d has a piece with fewer than 2 points"):format(pi) end
            n = n + #piece
        end
        for i, wp in ipairs(wps) do
            if wp ~= "portal" then
                if type(wp) ~= "table" or type(wp[1]) ~= "number" or type(wp[2]) ~= "number" then
                    return false, ("path %d point %d is not {x, y}"):format(pi, i)
                end
                if wp[1] < -slack or wp[2] < -slack or wp[1] > Levels.COLS + slack or wp[2] > Levels.ROWS + slack then
                    return false, ("path %d point %d is too far off the map"):format(pi, i)
                end
            end
        end
    end
    local kx, ky = paths[1][#paths[1]][1], paths[1][#paths[1]][2]
    if kx < 0 or ky < 0 or kx > Levels.COLS or ky > Levels.ROWS then
        return false, "the keep (last point of path 1) is off the map"
    end
    for i, r in ipairs(level.blocked or {}) do
        if not (r[1] < r[3] and r[2] < r[4]) then return false, ("blocked %d is not x1 < x2, y1 < y2"):format(i) end
        -- no road center line runs through a blocked rectangle
        for pi, wps in ipairs(paths) do
            for _, piece in ipairs(Levels.pieces(wps)) do
                for k = 1, #piece - 1 do
                    local a, b = piece[k], piece[k + 1]
                    for t = 0, 1, 0.05 do
                        local x = (a[1] + (b[1] - a[1]) * t) / Levels.UNIT
                        local y = (a[2] + (b[2] - a[2]) * t) / Levels.UNIT
                        if inside(x, y, r, 0.01) then
                            return false, ("blocked %d covers path %d"):format(i, pi)
                        end
                    end
                end
            end
        end
    end
    for i, z in ipairs(level.zones or {}) do
        if not (z[1] < z[3] and z[2] < z[4]) then return false, ("zone %d is not x1 < x2, y1 < y2"):format(i) end
    end
    return true
end

-- HUD boxes a level's road surface runs under, by name (empty when the
-- roads keep clear). Straight runs between waypoints are checked, every
-- 4 world px, with the level's road width.
function Levels.hudConflicts(level)
    local half = (level.roadWidth or Levels.ROAD_WIDTH) / 2
    local hits, list = {}, {}
    for _, wps in ipairs(level.paths or {}) do
        for _, piece in ipairs(Levels.pieces(wps)) do
            for k = 1, #piece - 1 do
                local a, b = piece[k], piece[k + 1]
                local len = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
                for i = 0, math.max(1, math.ceil(len / 4)) do
                    local t = i / math.max(1, math.ceil(len / 4))
                    local x, y = a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t
                    for _, h in ipairs(Levels.hudWorld()) do
                        local dx = math.max(h[1] - x, 0, x - (h[1] + h[3]))
                        local dy = math.max(h[2] - y, 0, y - (h[2] + h[4]))
                        if dx * dx + dy * dy < half * half and not hits[h.name] then
                            hits[h.name] = true
                            list[#list + 1] = h.name
                        end
                    end
                end
            end
        end
    end
    table.sort(list)
    return list
end

return Levels
