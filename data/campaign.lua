-- Campaign plan as data: who invades where, and the rules every level's
-- waves must follow (docs/DESIGN.md, section 1). tests/campaign.lua runs
-- Campaign.check on the real levels, so waves cannot drift from the plan.
--
-- Map numbers per faction campaign:
--   1 to 3   group 1, home: the faction's invaders only (map 3 has a boss)
--   4 to 6   group 2, the road out: each faction its own three maps
--   7 to 15  group 3, the world: one shared map each, the same for every
--            faction (faction = "world" in data/levels.lua)
-- A level's map number is its `map` field, or for a faction level without
-- one, its place in that faction's list (data/levels.lua order).

local Campaign = {}

Campaign.FACTIONS = { "radiant", "shadow", "twilight" }
Campaign.WORLD = "world" -- faction id of the shared world maps

-- Foe rosters. Split-offs (shard, mite) never appear in scripts; they are
-- listed so a script that names one still counts as the right roster.
Campaign.ROSTERS = {
    -- The Restless Dead raid the Radiant lands
    radiant  = { "zombie", "skeleton", "necromancer", "banshee" },
    -- The Iron Warband marches on the Shadow lands
    shadow   = { "orc", "goblin", "shaman", "troll" },
    -- The Feral Wilds turn on Twilight ("dragon" is the drake)
    twilight = { "wisp", "golem", "shard", "harpy", "dragon" },
    -- The Unbound come out of the Rift: world foes, first seen on map 4
    unbound  = { "wraith", "rift_sapper", "husk", "rift_hound", "voidplate",
                 "shardwing", "brood_mother", "mite", "hollow_priest" },
}

-- Mix rules for the road out (shares are of scripted foes, by count)
Campaign.MAP4_UNBOUND = { 0.15, 0.35 } -- and none in the first third of the waves
Campaign.MAP5_UNBOUND = { 0.35, 0.65 }
-- Waves of each world map (docs/DESIGN.md section 1, "Waves")
Campaign.WORLD_WAVES = { [7] = 16, [8] = 16, [9] = 15, [10] = 17, [11] = 17, [12] = 16, [13] = 18, [14] = 18, [15] = 16 }

local ROSTER_OF = {}
for roster, list in pairs(Campaign.ROSTERS) do
    for _, t in ipairs(list) do ROSTER_OF[t] = roster end
end

-- Which roster a foe type belongs to (nil: none, which check reports)
function Campaign.rosterOf(foeType)
    return ROSTER_OF[foeType]
end

local function isFaction(id)
    for _, f in ipairs(Campaign.FACTIONS) do if f == id then return true end end
    return false
end

-- Map number of a level (nil for levels outside the campaign, such as the
-- default territory's Training Grounds)
function Campaign.mapOf(level, indexInFaction)
    if level.map then return level.map end
    if isFaction(level.faction) then return indexInFaction or level.index end
    return nil
end

-- Every rule in docs/DESIGN.md section 1 over a list of levels and a waves
-- module (Waves.count, Waves.types), with the foe types (Enemy.types) for the
-- Armored and Warded rule. Returns a list of problems; empty when the plan
-- holds.
function Campaign.check(levels, Waves, foeTypes)
    local problems = {}
    local function bad(fmt, ...) problems[#problems + 1] = string.format(fmt, ...) end

    -- Scripted foes of a level, wave by wave: { { type, ... }, ... }
    local function wavesOf(level)
        local out = {}
        for w = 1, (Waves.count(level.id) or 0) do out[w] = Waves.types(level.id, w) end
        return out
    end
    local function share(waveList, from, to, roster)
        local n, hit = 0, 0
        for w = from, to do
            for _, t in ipairs(waveList[w] or {}) do
                n = n + 1
                if ROSTER_OF[t] == roster then hit = hit + 1 end
            end
        end
        return n > 0 and hit / n or 0, n
    end

    local perFaction = {}  -- faction -> map -> list of level ids
    local worldMaps = {}   -- map -> list of level ids
    local count = {}
    for _, level in ipairs(levels) do
        if isFaction(level.faction) then
            count[level.faction] = (count[level.faction] or 0) + 1
        end
        local map = Campaign.mapOf(level, count[level.faction])
        local f = level.faction
        if map and isFaction(f) then
            perFaction[f] = perFaction[f] or {}
            perFaction[f][map] = perFaction[f][map] or {}
            table.insert(perFaction[f][map], level.id)
        elseif map and f == Campaign.WORLD then
            worldMaps[map] = worldMaps[map] or {}
            table.insert(worldMaps[map], level.id)
        end

        if map then
            local waveList = wavesOf(level)
            -- Every scripted foe belongs to a roster
            for w, types in ipairs(waveList) do
                for _, t in ipairs(types) do
                    if not ROSTER_OF[t] then bad("%s wave %d: %s is in no roster", level.id, w, t) end
                end
            end

            local nWaves = #waveList
            if isFaction(f) and map <= 3 then
                -- Group 1: the faction's own invaders only
                for w, types in ipairs(waveList) do
                    for _, t in ipairs(types) do
                        if ROSTER_OF[t] and ROSTER_OF[t] ~= f then
                            bad("%s (map %d): %s in wave %d is not a %s invader", level.id, map, t, w, f)
                        end
                    end
                end
            elseif isFaction(f) and map <= 6 then
                -- Group 2: only the faction's invaders and the Unbound
                local own, unbound = 0, 0
                for w, types in ipairs(waveList) do
                    for _, t in ipairs(types) do
                        local r = ROSTER_OF[t]
                        if r == f then own = own + 1
                        elseif r == "unbound" then unbound = unbound + 1
                        elseif r then bad("%s (map %d): %s in wave %d is another faction's invader", level.id, map, t, w) end
                    end
                end
                if map == 4 then
                    if own == 0 or unbound == 0 then
                        bad("%s (map 4): needs %s invaders and at least one Unbound (%d and %d)", level.id, f, own, unbound)
                    end
                    local s = share(waveList, 1, nWaves, "unbound")
                    local lo, hi = Campaign.MAP4_UNBOUND[1], Campaign.MAP4_UNBOUND[2]
                    if s < lo or s > hi then
                        bad("%s (map 4): Unbound are %.0f%% of foes, want %.0f to %.0f%%", level.id, s * 100, lo * 100, hi * 100)
                    end
                    local third = math.floor(nWaves / 3)
                    if third >= 1 and share(waveList, 1, third, "unbound") > 0 then
                        bad("%s (map 4): Unbound in the first third of the waves (1 to %d)", level.id, third)
                    end
                elseif map == 5 then
                    local s = share(waveList, 1, nWaves, "unbound")
                    local lo, hi = Campaign.MAP5_UNBOUND[1], Campaign.MAP5_UNBOUND[2]
                    if s < lo or s > hi then
                        bad("%s (map 5): Unbound are %.0f%% of foes, want %.0f to %.0f%%", level.id, s * 100, lo * 100, hi * 100)
                    end
                elseif map == 6 and own > 0 then
                    bad("%s (map 6): %d %s invaders, want none", level.id, own, f)
                end
                if map == 4 or map == 5 then
                    local half = math.floor(nWaves / 2)
                    local first = share(waveList, 1, half, "unbound")
                    local second = share(waveList, half + 1, nWaves, "unbound")
                    if second <= first then
                        bad("%s (map %d): Unbound share must rise: %.0f%% in the first half, %.0f%% in the second",
                            level.id, map, first * 100, second * 100)
                    end
                end
            elseif isFaction(f) and map >= 7 then
                bad("%s: map %d is a world map; world maps are shared (faction = \"%s\")", level.id, map, Campaign.WORLD)
            elseif f == Campaign.WORLD and (map < 7 or map > 15) then
                bad("%s: world map number %d is outside 7 to 15", level.id, map)
            elseif f == Campaign.WORLD then
                -- Group 3: Unbound only, a chosen mix (not every kind on
                -- one map), with both Armored and Warded foes
                local seen, armored, warded, missing = {}, false, false, false
                for w, types in ipairs(waveList) do
                    for _, t in ipairs(types) do
                        seen[t] = true
                        if ROSTER_OF[t] and ROSTER_OF[t] ~= "unbound" then
                            bad("%s (map %d): %s in wave %d is not an Unbound", level.id, map, t, w)
                        end
                        local def = foeTypes and foeTypes[t] or {}
                        armored = armored or (def.armor or 0) > 0
                        warded = warded or (def.magicResist or 0) > 0
                    end
                end
                for _, t in ipairs(Campaign.ROSTERS.unbound) do
                    if t ~= "mite" and not seen[t] then missing = true end -- mites only come out of a Brood Mother
                end
                if not missing then bad("%s (map %d): every Unbound walks it, want a chosen mix", level.id, map) end
                if foeTypes and not armored then bad("%s (map %d): no Armored foe", level.id, map) end
                if foeTypes and not warded then bad("%s (map %d): no Warded foe", level.id, map) end
                if level.waves and level.waves ~= Campaign.WORLD_WAVES[map] then
                    bad("%s (map %d): %d waves, want %d", level.id, map, level.waves, Campaign.WORLD_WAVES[map])
                end
            end
        end
    end

    -- Each map 1 to 6 belongs to exactly one level per faction
    for f, maps in pairs(perFaction) do
        for map, ids in pairs(maps) do
            if #ids > 1 then bad("%s map %d: %d levels (%s), want one", f, map, #ids, table.concat(ids, ", ")) end
        end
    end
    -- Each world map is one shared level, the same for every faction
    for map, ids in pairs(worldMaps) do
        if #ids > 1 then bad("world map %d: %d levels (%s), want one shared level", map, #ids, table.concat(ids, ", ")) end
    end
    table.sort(problems)
    return problems
end

return Campaign
