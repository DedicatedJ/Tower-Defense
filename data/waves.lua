-- Waves: hand-written for each battlefield.
--
-- A level's script is a list of waves, one string per wave. A wave is
-- groups separated by ";". A group is a count and a foe type, then any of:
--   @g   seconds between this group's foes (default Waves.GAP)
--   +w   seconds of quiet before the group's first foe (default: its gap)
--   >n   entrance: 1 is the main road, 2 and up the level's branches
--        (data/levels.lua). Without it foes take turns between entrances.
-- Example: "6 zombie; 4 skeleton @0.8 +3; 1 necromancer >2"
--
-- Foe health still grows each wave (GameState.WAVE_HP_STEP) and with the
-- level's hpScale, so a script sets the mix and the pacing, not the toughness.
-- Levels without a script use Waves.generated (the old formula).
--
-- Rosters (docs/ROADMAP.md): Radiant lands are raided by the Restless Dead,
-- Shadow lands by the Iron Warband, Twilight lands by the Feral Wilds. Until
-- each roster's new foes land, scripts use the foes that exist and lean on
-- the roster's own (undead, orcs, drakes).
local Waves = {}

Waves.GAP = 1.5

Waves.SCRIPTS = {
    -- Radiant: the Restless Dead -------------------------------------
    sunlit_meadows = {
        "3 zombie; 3 skeleton",
        "5 zombie; 3 skeleton +3",
        "4 skeleton @1.0; 5 zombie +3",
        "6 zombie; 5 skeleton @1.0 +2",
        "5 zombie; 1 necromancer; 6 skeleton @1.0 +3",
        "6 skeleton @0.8; 4 zombie +2; 2 necromancer @2.5; 2 zombie",
        "5 zombie; 2 necromancer @2.5; 8 skeleton @0.9 +4",
        "6 zombie; 2 necromancer @2.5; 8 skeleton @0.9 +3; 1 dragon +4",
        "8 skeleton @0.7; 4 zombie +2; 3 necromancer @2.5; 2 zombie; 1 dragon +4",
        "6 zombie; 6 skeleton @0.8; 3 necromancer @2.5 +3; 3 zombie; 2 dragon @4 +5",
    },
    crystal_spires = {
        "3 zombie >1; 3 skeleton >2",
        "4 zombie >1; 4 skeleton @1.0 >2",
        "5 skeleton @0.9 >2; 4 zombie +2 >1",
        "6 zombie; 5 skeleton @1.0",
        "6 skeleton @0.8 >1; 6 skeleton @0.8 +1 >2",
        "5 zombie >2; 2 necromancer @2.5 >2; 7 skeleton @0.9 +3 >1",
        "8 zombie; 3 necromancer @2.5; 4 skeleton @0.8",
        "6 skeleton @0.8 >1; 6 skeleton @0.8 >2; 4 zombie +3; 1 dragon +4",
        "9 zombie >1; 3 necromancer @2.5 +2 >2; 5 skeleton @0.8 >2; 1 dragon +4",
        "8 skeleton @0.7 >2; 8 zombie +2 >1; 3 necromancer @2.5; 1 dragon +4",
        "6 zombie; 6 skeleton @0.8; 4 necromancer @2.5 +3; 3 zombie; 2 dragon @4 +5",
        "10 skeleton @0.6 >1; 6 zombie +2 >2; 4 necromancer @2.5 >2; 3 dragon @4 +5",
    },
    celestial_citadel = {
        "4 zombie; 2 skeleton",
        "5 zombie; 3 skeleton +3",
        "6 skeleton @0.9; 3 zombie +3",
        "7 zombie; 4 skeleton @1.0 +2",
        "6 zombie; 2 necromancer @2.5; 4 skeleton @1.0 +2",
        "8 skeleton @0.8; 4 zombie +2; 2 necromancer @2.5",
        "6 zombie; 3 necromancer @2.5; 6 skeleton @0.9 +3",
        "10 skeleton @0.7; 4 zombie +3; 2 necromancer @2.5; 1 dragon +4",
        "8 zombie; 4 necromancer @2.5 +2; 5 skeleton @0.8; 1 dragon +4",
        "6 skeleton @0.6; 6 skeleton @0.6 +2; 5 zombie +2; 2 necromancer @2.5; 1 dragon +4",
        "8 zombie; 4 necromancer @2.5; 7 skeleton @0.8 +3; 2 dragon @4 +4",
        "10 skeleton @0.6; 6 zombie +2; 4 necromancer @2.5; 2 zombie; 1 dragon +4",
        "8 zombie; 5 necromancer @2.5 +2; 8 skeleton @0.7 +3; 3 dragon @4 +5",
        "12 skeleton @0.6; 6 zombie +2; 5 necromancer @2.5 +2; 3 dragon @4 +5",
    },

    -- Shadow: the Iron Warband ---------------------------------------
    haunted_forest = {
        "3 orc @2.0; 3 skeleton",
        "4 orc @1.8; 4 zombie +3",
        "5 orc @1.8; 4 skeleton @1.0 +3",
        "6 orc @1.6; 5 zombie +2",
        "5 orc @1.6; 1 necromancer +2; 6 skeleton @1.0 +3",
        "8 orc @1.4; 6 skeleton @0.9 +3",
        "7 orc @1.4; 2 necromancer @2.5 +2; 6 zombie",
        "8 orc @1.3; 8 skeleton @0.9 +3; 1 dragon +4",
        "10 orc @1.2; 3 necromancer @2.5 +2; 4 skeleton @0.8; 1 dragon +4",
        "8 orc @1.2; 6 skeleton @0.8 +2; 3 orc @1.0 +3; 1 necromancer; 2 dragon @4 +5",
    },
    obsidian_caves = {
        "3 orc @2.0; 3 zombie",
        "5 orc @1.8; 3 skeleton +3",
        "4 orc @1.8; 5 zombie +3",
        "7 orc @1.6; 4 skeleton @1.0 +2",
        "6 orc @1.6; 2 necromancer @2.5; 4 zombie +2",
        "9 orc @1.4; 5 skeleton @0.9 +3",
        "8 orc @1.4; 2 necromancer @2.5 +2; 5 zombie",
        "10 orc @1.3; 6 skeleton @0.9 +3; 1 dragon +4",
        "6 orc @1.0; 6 orc @1.0 +4; 5 zombie +2; 1 dragon +4",
        "12 orc @1.2; 3 necromancer @2.5 +2; 4 skeleton @0.8; 1 dragon +4",
        "10 orc @1.1; 7 skeleton @0.8 +2; 2 necromancer @2.5; 2 dragon @4 +5",
        "14 orc @1.0; 3 necromancer @2.5 +3; 4 zombie; 2 dragon @4 +5",
    },
    necropolis = {
        "3 orc @2.0; 3 zombie",
        "4 orc @1.8; 4 skeleton @1.0 +3",
        "5 orc @1.8; 4 zombie +3",
        "6 orc @1.6; 5 skeleton @1.0 +2",
        "6 orc @1.6; 2 necromancer @2.5; 4 zombie +2",
        "8 orc @1.4; 6 skeleton @0.9 +3",
        "7 orc @1.4; 3 necromancer @2.5 +2; 5 zombie",
        "10 orc @1.3; 6 skeleton @0.9 +3; 1 dragon +4",
        "8 orc @1.2; 4 necromancer @2.5 +2; 5 zombie; 1 dragon +4",
        "6 orc @1.0; 6 orc @1.0 +4; 7 skeleton @0.8 +2; 1 dragon +4",
        "10 orc @1.2; 4 necromancer @2.5 +2; 5 zombie; 2 dragon @4 +5",
        "12 orc @1.1; 8 skeleton @0.7 +3; 2 necromancer @2.5; 1 dragon +4",
        "10 orc @1.0; 5 necromancer @2.5 +2; 7 zombie; 2 dragon @4 +5",
        "14 orc @1.0; 8 skeleton @0.7 +3; 2 necromancer @2.5; 2 dragon @4 +5",
        "16 orc @0.9; 4 necromancer @2.5 +3; 4 skeleton @0.7; 3 dragon @4 +5",
    },

    -- Twilight: the Feral Wilds --------------------------------------
    misty_borderlands = {
        "3 skeleton; 3 zombie",
        "4 skeleton @1.0; 4 orc @1.8 +3",
        "5 zombie; 4 skeleton @1.0 +3",
        "5 orc @1.6; 6 skeleton @1.0 +2",
        "6 zombie; 1 necromancer; 4 orc @1.6 +2; 1 dragon +4",
        "7 skeleton @0.9; 6 orc @1.6 +3; 1 dragon +4",
        "6 zombie; 2 necromancer @2.5; 5 orc @1.4 +2; 2 dragon @4 +4",
        "8 skeleton @0.8; 6 orc @1.4 +3; 1 necromancer; 2 dragon @4 +4",
        "7 zombie; 7 orc @1.3 +2; 2 necromancer @2.5; 2 dragon @4 +4",
        "6 skeleton @0.7; 6 orc @1.2 +2; 4 zombie; 1 necromancer; 3 dragon @4 +5",
    },
    ethereal_ruins = {
        "3 skeleton >1; 3 zombie >2",
        "4 orc @1.8 >1; 4 skeleton @1.0 >2",
        "5 zombie >2; 4 orc @1.6 +2 >1",
        "6 skeleton @0.9 >1; 5 orc @1.6 >2",
        "5 orc @1.6; 1 necromancer; 5 zombie +2; 1 dragon +4",
        "7 skeleton @0.8 >2; 6 orc @1.5 +2 >1; 1 dragon +4",
        "6 zombie >1; 2 necromancer @2.5 >1; 5 orc @1.4 +2 >2; 2 dragon @4 +4",
        "8 skeleton @0.8 >1; 6 orc @1.4 >2; 1 necromancer +2; 2 dragon @4 +4",
        "8 orc @1.3 >2; 6 zombie +2 >1; 2 necromancer @2.5; 2 dragon @4 +4",
        "7 skeleton @0.7 >1; 7 orc @1.2 +2 >2; 2 necromancer @2.5; 2 dragon @4 +4",
        "8 zombie >2; 6 orc @1.2 +2 >1; 3 necromancer @2.5 >2; 3 dragon @4 +5",
        "8 skeleton @0.6 >1; 8 orc @1.1 +2 >2; 3 necromancer @2.5; 4 dragon @3.5 +5",
    },
    nexus_of_balance = {
        "3 skeleton >1; 3 zombie >2",
        "4 orc @1.8 >2; 4 skeleton @1.0 >1",
        "5 zombie >1; 4 orc @1.6 +2 >2",
        "6 skeleton @0.9 >2; 5 orc @1.6 >1",
        "6 orc @1.6; 1 necromancer; 4 zombie +2; 1 dragon +4",
        "7 skeleton @0.8 >1; 6 orc @1.5 +2 >2; 1 dragon +4",
        "6 zombie >2; 2 necromancer @2.5 >2; 5 orc @1.4 +2 >1; 2 dragon @4 +4",
        "8 skeleton @0.8 >2; 6 orc @1.4 >1; 1 necromancer +2; 2 dragon @4 +4",
        "8 orc @1.3 >1; 6 zombie +2 >2; 2 necromancer @2.5; 2 dragon @4 +4",
        "7 skeleton @0.7 >2; 7 orc @1.2 +2 >1; 3 necromancer @2.5; 2 dragon @4 +4",
        "8 zombie >1; 7 orc @1.2 +2 >2; 3 necromancer @2.5 >1; 3 dragon @4 +5",
        "9 skeleton @0.6 >2; 8 orc @1.1 +2 >1; 2 necromancer @2.5; 3 dragon @4 +5",
        "8 orc @1.0 >1; 8 orc @1.0 >2; 4 necromancer @2.5 +3; 4 zombie; 3 dragon @4 +5",
        "10 skeleton @0.6 >1; 9 orc @1.0 +2 >2; 3 necromancer @2.5; 4 dragon @3.5 +5",
        "10 orc @1.0 >2; 8 skeleton @0.6 +2 >1; 4 necromancer @2.5; 5 dragon @3.5 +5",
    },
}

-- One group: "6 zombie @0.8 +3 >2" -> { type, count, gap, wait, lane }
local function parseGroup(text)
    local count, kind, rest = text:match("^%s*(%d+)%s+([%a_]+)(.*)$")
    if not count then return nil, "bad group: " .. text end
    local g = { type = kind, count = tonumber(count) }
    for tok in rest:gmatch("%S+") do
        local sign, num = tok:match("^([@%+>])([%d%.]+)$")
        if not sign then return nil, "bad option '" .. tok .. "' in: " .. text end
        num = tonumber(num)
        if sign == "@" then g.gap = num
        elseif sign == "+" then g.wait = num
        else g.lane = math.floor(num) end
    end
    return g
end

-- Groups of one wave string
function Waves.parse(text)
    local groups = {}
    for part in (text .. ";"):gmatch("([^;]*);") do
        if part:match("%S") then
            local g, err = parseGroup(part)
            if not g then return nil, err end
            groups[#groups + 1] = g
        end
    end
    return groups
end

-- The old formula, for levels without a script: groups of three of each
-- ground foe (zombies, skeletons, orcs, then necromancers from wave 5),
-- extras cycling through them, and from wave 8 dragons at the end.
function Waves.generated(n)
    local out = {}
    local baseCount = 5 + math.floor(n * 1.5)
    local ground = { "zombie", "skeleton", "orc" }
    if n >= 5 then ground[#ground + 1] = "necromancer" end
    local dragons = n >= 8 and (1 + math.floor((n - 8) / 2)) or 0
    for i = 1, baseCount - dragons do
        out[#out + 1] = (i <= 3 * #ground) and ground[math.ceil(i / 3)] or ground[(i - 1) % #ground + 1]
    end
    for _ = 1, dragons do out[#out + 1] = "dragon" end
    return out
end

function Waves.hasScript(levelId)
    return levelId ~= nil and Waves.SCRIPTS[levelId] ~= nil
end

-- How many waves a level's script has (nil without one)
function Waves.count(levelId)
    local s = levelId and Waves.SCRIPTS[levelId]
    return s and #s or nil
end

-- The spawn queue for wave n: entries { t = type, d = seconds after the
-- previous foe, l = entrance or nil (take turns) }. Past the end of a
-- script (endless play, tests), the last wave repeats.
function Waves.queue(levelId, n)
    local script = levelId and Waves.SCRIPTS[levelId]
    local out = {}
    if not script then
        for _, t in ipairs(Waves.generated(n)) do out[#out + 1] = { t = t, d = Waves.GAP } end
        return out
    end
    local groups = assert(Waves.parse(script[math.max(1, math.min(n, #script))]))
    for _, g in ipairs(groups) do
        local gap = g.gap or Waves.GAP
        for i = 1, g.count do
            out[#out + 1] = { t = g.type, d = (i == 1) and (g.wait or gap) or gap, l = g.lane }
        end
    end
    return out
end

-- Foe types of wave n, in order (previews, tests)
function Waves.types(levelId, n)
    local out = {}
    for _, e in ipairs(Waves.queue(levelId, n)) do out[#out + 1] = e.t end
    return out
end

-- Every script parses, names known foes and real entrances, and has as many
-- waves as its level. Returns a list of problems (empty when all is well).
function Waves.validate(Levels, foeTypes)
    local problems = {}
    for id, script in pairs(Waves.SCRIPTS) do
        local level = Levels.get(id)
        if not level then
            problems[#problems + 1] = id .. ": no such level"
        else
            if #script ~= level.waves then
                problems[#problems + 1] = string.format("%s: %d waves scripted, level has %d", id, #script, level.waves)
            end
            local lanes = #Levels.spawns(level)
            for w, text in ipairs(script) do
                local groups, err = Waves.parse(text)
                if not groups then
                    problems[#problems + 1] = id .. " wave " .. w .. ": " .. err
                else
                    for _, g in ipairs(groups) do
                        if foeTypes and not foeTypes[g.type] then
                            problems[#problems + 1] = id .. " wave " .. w .. ": unknown foe " .. g.type
                        end
                        if g.lane and (g.lane < 1 or g.lane > lanes) then
                            problems[#problems + 1] = id .. " wave " .. w .. ": entrance " .. g.lane .. " of " .. lanes
                        end
                    end
                end
            end
        end
    end
    return problems
end

return Waves
