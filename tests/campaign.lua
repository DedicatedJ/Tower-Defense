-- campaign: the campaign plan's data checks (data/campaign.lua). The real
-- levels must pass; made-up levels that break each rule must be caught,
-- so the rules for maps 4 to 15 are proven before those maps exist.
-- Run with: love . --test campaign
return function(T)
    local check = T.check
    local Campaign = require 'data.campaign'
    local Levels = require 'data.levels'
    local Waves = require 'data.waves'
    local Enemy = require 'systems.enemy'
    Enemy.init()

    -- Real data --------------------------------------------------------
    local real = {}
    for _, level in ipairs(Levels.all()) do real[#real + 1] = level end
    for _, level in ipairs(Levels.world()) do real[#real + 1] = level end
    local problems = Campaign.check(real, Waves, Enemy.types)
    check(#problems == 0, "every level follows the campaign plan" ..
        (#problems > 0 and (": " .. table.concat(problems, "; ")) or ""))

    -- The browser page's header counts the campaign maps that can be played
    local page = love.filesystem.read("tools/web/index.html")
    if page then
        local n = #Levels.world()
        for _, f in ipairs(Campaign.FACTIONS) do n = n + #Levels.list(f) end
        local words = { [21] = "twenty-one", [24] = "twenty-four", [27] = "twenty-seven" }
        check(words[n] and page:find("Three factions, " .. words[n] .. " battlefields.", 1, true) ~= nil,
            "the browser page says " .. n .. " battlefields")
    end

    -- Every foe the game knows is in a roster (new foes must pick a side)
    for id in pairs(Enemy.types) do
        check(Campaign.rosterOf(id) ~= nil, "foe " .. id .. " is in a roster")
    end
    -- Maps 1 to 3 exist for each faction
    for _, f in ipairs(Campaign.FACTIONS) do
        local maps = {}
        for i, level in ipairs(Levels.list(f)) do maps[Campaign.mapOf(level, i)] = true end
        check(maps[1] and maps[2] and maps[3], f .. " has home maps 1 to 3")
    end

    -- Made-up levels ---------------------------------------------------
    -- Waves stand-in: scripts as lists of type lists
    local function fake(scripts)
        return {
            count = function(id) return scripts[id] and #scripts[id] or nil end,
            types = function(id, w) return scripts[id][w] end,
        }
    end
    local function rep(t, n) local out = {} for i = 1, n do out[i] = t end return out end
    local function wave(...) local out = {} for _, part in ipairs({ ... }) do for _, t in ipairs(part) do out[#out + 1] = t end end return out end
    local function caught(levels, scripts, pattern, label)
        local p = Campaign.check(levels, fake(scripts), Enemy.types)
        local hit = false
        for _, msg in ipairs(p) do if msg:find(pattern, 1, true) then hit = true end end
        check(hit, label .. (hit and "" or (": got " .. (#p > 0 and table.concat(p, "; ") or "no problems"))))
    end
    local function clean(levels, scripts, label)
        local p = Campaign.check(levels, fake(scripts), Enemy.types)
        check(#p == 0, label .. (#p > 0 and (": " .. table.concat(p, "; ")) or ""))
    end

    -- A good map 4 (12 waves, Unbound only from wave 5, about 25%) and map 5
    local good4, good5 = {}, {}
    for w = 1, 12 do
        good4[w] = w <= 4 and rep("zombie", 6) or wave(rep("zombie", 4), rep("husk", w >= 9 and 3 or 1))
        good5[w] = wave(rep("zombie", 4), rep("husk", w <= 6 and 2 or 7))
    end
    local home = { id = "h1", faction = "radiant", map = 1 }
    local m4 = { id = "r4", faction = "radiant", map = 4 }
    local m5 = { id = "r5", faction = "radiant", map = 5 }
    local m6 = { id = "r6", faction = "radiant", map = 6 }
    local w7 = { id = "w7", faction = "world", map = 7 }
    clean({ home, m4, m5, m6, w7 },
        { h1 = { rep("zombie", 5) }, r4 = good4, r5 = good5, r6 = { rep("husk", 8) }, w7 = { wave(rep("voidplate", 3), rep("shardwing", 2)) } },
        "a plan-following campaign passes")

    -- 1. maps 1 to 3: own invaders only
    caught({ home }, { h1 = { wave(rep("zombie", 4), { "orc" }) } }, "not a radiant invader", "map 1 with an orc is caught")
    caught({ home }, { h1 = { wave(rep("zombie", 4), { "husk" }) } }, "not a radiant invader", "map 1 with an Unbound is caught")
    -- 2. map 4: own invaders plus at least one Unbound
    caught({ m4 }, { r4 = { rep("zombie", 6), rep("zombie", 6), rep("zombie", 6) } }, "at least one Unbound", "map 4 without Unbound is caught")
    -- 3. map 6: no faction invaders
    caught({ m6 }, { r6 = { wave(rep("husk", 6), { "skeleton" }) } }, "want none", "map 6 with a skeleton is caught")
    -- 4. maps 7+: shared, one level per world map
    caught({ { id = "rx", faction = "radiant", map = 8 } }, { rx = { rep("husk", 3) } }, "world maps are shared", "a faction's own map 8 is caught")
    caught({ w7, { id = "w7b", faction = "world", map = 7 } }, { w7 = { rep("husk", 3) }, w7b = { rep("husk", 3) } },
        "want one shared level", "two world map 7s are caught")
    -- and a world map: Unbound only, a chosen mix, Armored and Warded foes,
    -- as many waves as the plan
    caught({ w7 }, { w7 = { wave(rep("voidplate", 3), rep("shardwing", 2), { "orc" }) } }, "not an Unbound", "a world map with an orc is caught")
    caught({ w7 }, { w7 = { wave(rep("husk", 3), rep("shardwing", 2)) } }, "no Armored foe", "a world map without Armored foes is caught")
    caught({ w7 }, { w7 = { wave(rep("husk", 3), rep("voidplate", 2)) } }, "no Warded foe", "a world map without Warded foes is caught")
    caught({ w7 }, { w7 = { { "wraith", "rift_sapper", "husk", "rift_hound", "voidplate", "shardwing", "brood_mother", "hollow_priest" } } },
        "want a chosen mix", "a world map with every Unbound is caught")
    caught({ { id = "w9", faction = "world", map = 9, waves = 16 } }, { w9 = { wave(rep("voidplate", 3), rep("shardwing", 2)) } },
        "want 15", "a world map with the wrong number of waves is caught")
    -- 5. each map 4 to 6 belongs to exactly one level per faction
    caught({ m4, { id = "r4b", faction = "radiant", map = 4 } }, { r4 = good4, r4b = good4 }, "want one", "two radiant map 4s are caught")
    caught({ m5 }, { r5 = { wave(rep("husk", 3), rep("orc", 3)) } }, "another faction's invader", "an orc on Radiant's road is caught")
    -- 6. map 4: Unbound 15 to 35%, none in the first third
    local heavy4 = {}
    for w = 1, 12 do heavy4[w] = w <= 4 and rep("zombie", 6) or wave(rep("zombie", 2), rep("husk", 4)) end
    caught({ m4 }, { r4 = heavy4 }, "want 15 to 35%", "map 4 with too many Unbound is caught")
    local early4 = {}
    for w = 1, 12 do early4[w] = good4[w] end
    early4[2] = wave(rep("zombie", 5), { "husk" })
    caught({ m4 }, { r4 = early4 }, "first third", "map 4 with an Unbound in wave 2 is caught")
    -- 7. map 5: Unbound 35 to 65%
    local light5 = {}
    for w = 1, 12 do light5[w] = wave(rep("zombie", 8), rep("husk", w <= 6 and 1 or 2)) end
    caught({ m5 }, { r5 = light5 }, "want 35 to 65%", "map 5 with too few Unbound is caught")
    -- 8. maps 4 and 5: the Unbound share rises through the map
    local flat5 = {}
    for w = 1, 12 do flat5[w] = w <= 6 and wave(rep("zombie", 3), rep("husk", 5)) or wave(rep("zombie", 5), rep("husk", 3)) end
    caught({ m5 }, { r5 = flat5 }, "must rise", "map 5 with Unbound falling off is caught")
    -- and a foe in no roster
    caught({ home }, { h1 = { { "zombie", "mystery_beast" } } }, "in no roster", "a foe in no roster is caught")
end
