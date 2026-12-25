-- Test runner: drives the real game in-process and prints ok / FAIL lines.
--   love . --test                 every suite in Run.SUITES
--   love . --test guide foes      only those suites
--   love . --test balance         the bot playthrough (slow, not in the default set)
-- Needs a display (on a headless Linux box: xvfb-run -a love . --test).
-- Exit code 0 when every check passes, 1 otherwise.
--
-- Saves go to their own identity ("tower-defense-tests"), wiped before each
-- suite, so a player's campaigns are never touched.
--
-- A suite is tests/<name>.lua returning function(T):
--   T.check(cond, message)   one check
--   T.near(a, b [, tol])     number compare (default 0.01)
--   T.arg, T.mode            per-run parameters (see Run.RUNS)
--   T.spots(g)               open tower spots { {x, y}, ... } (world px)
--                            on a 48 px lattice, so any of them can take
--                            a tower together; free of the towers built now
--   T.roadPoint(g, f, lane)  a point f (0..1) of the way along a road

local Run = {}

Run.IDENTITY = "tower-defense-tests"

-- name, file, arg, mode
Run.RUNS = {
    { "profiles", "profiles" },
    { "battle_save", "battle_save" },
    { "champion", "champion" },
    { "heroes:galahad", "heroes", "galahad" },
    { "heroes:malachi", "heroes", "malachi" },
    { "heroes:lyra", "heroes", "lyra" },
    { "heroes:vesper", "heroes", "vesper" },
    { "heroes:seraphiel", "heroes", "seraphiel" },
    { "heroes:ossian", "heroes", "ossian" },
    { "heroes:rowan", "heroes", "rowan" },
    { "heroes:cassia", "heroes", "cassia" },
    { "heroes:torren", "heroes", "torren" },
    { "attack", "attack" },
    { "third", "third" },
    { "fourth", "fourth" },
    { "creator", "creator" },
    { "stats", "stats" },
    { "stat_tab", "stat_tab" },
    { "foes", "foes" },
    { "economy", "economy" },
    { "tiers", "tiers" },
    { "paths", "paths" },
    { "deeds", "deeds" },
    { "bestiary", "bestiary" },
    { "objectives", "objectives" },
    { "prestige", "prestige" },
    { "prestige:hero", "prestige", nil, "hero" },
    { "factions", "factions" },
    { "gamepad", "gamepad" },
    { "guide", "guide" },
    { "theme", "theme" },
    { "zoom", "zoom" },
    { "screens", "screens" },
    { "sound", "sound" },
    { "campaign", "campaign" },
    { "unbound", "unbound" },
    { "road_walk", "road_walk" },
    { "flow", "flow" },
    { "story", "story" },
    { "boss", "boss" },
    { "matron", "matron" },
    { "riftbreaker", "riftbreaker" },
    { "hollow_king", "hollow_king" },
}
-- Only when named
Run.EXTRA = {
    { "balance", "foes", nil, "play" },
}

function Run.requested(args)
    local on, names = false, {}
    for _, a in ipairs(args or {}) do
        if a == "--test" then on = true
        elseif on and not a:find("^%-") then names[#names + 1] = a end
    end
    return on, names
end

-- Runs for the names given (all of Run.RUNS when none); also how many
-- names matched nothing
local function select(names)
    if #names == 0 then return Run.RUNS, 0 end
    local out, missing = {}, 0
    for _, want in ipairs(names) do
        local found = false
        for _, list in ipairs({ Run.RUNS, Run.EXTRA }) do
            for _, r in ipairs(list) do
                -- "heroes" picks every heroes:* run
                if r[1] == want or r[2] == want and list == Run.RUNS then
                    out[#out + 1] = r; found = true
                end
            end
        end
        if not found then print("No such suite: " .. want); missing = missing + 1 end
    end
    return out, missing
end

-- Fresh saves and settings for each suite
local function reset(originals)
    for _, f in ipairs(love.filesystem.getDirectoryItems("save")) do
        love.filesystem.remove("save/" .. f)
    end
    love.filesystem.remove("settings.json")
    local Save = require 'systems.save'
    for i = 1, #Save.slots() do Save.deleteProfile(i) end
    Save.setCurrentSlot(1)
    require('systems.prefs').load()
    require('systems.achievement').reload()
    local Input = require 'systems.input'
    Input.resetAll()
    for k, v in pairs(originals.input) do Input[k] = v end
    Input.lastDevice = "mouse"
    local Error = require 'utils.error'
    Error.notifications = {}
end

local function runAll(runs, missing)
    local Input = require 'systems.input'
    local originals = { input = { gamepad = Input.gamepad } }
    local total, failed, results = 0, 0, {}
    local started = love.timer.getTime()
    for _, r in ipairs(runs) do
        local name, file, arg, mode = r[1], r[2], r[3], r[4]
        reset(originals)
        local n, bad = 0, 0
        local T = { arg = arg, mode = mode }
        function T.check(cond, msg)
            n = n + 1
            if cond then
                print("  ok    " .. tostring(msg))
            else
                bad = bad + 1
                print("  FAIL  " .. tostring(msg))
            end
            return cond
        end
        function T.near(a, b, tol) return math.abs(a - b) <= (tol or 0.01) end
        function T.spots(g)
            local Level = require 'systems.level'
            local out = {}
            for _, p in ipairs(Level.openSpots(g.map, 48)) do
                if Level.canBuild(g.map, p[1], p[2], g.towers) then out[#out + 1] = p end
            end
            return out
        end
        function T.roadPoint(g, f, lane)
            local road = g.map.roads[lane or 1]
            return road:pointAt(road:length() * f)
        end
        print("== " .. name)
        local t0 = love.timer.getTime()
        local ok, err = xpcall(function()
            package.loaded["tests." .. file] = nil
            require("tests." .. file)(T)
        end, debug.traceback)
        if not ok then
            bad = bad + 1
            print("  ERROR " .. tostring(err))
        end
        results[#results + 1] = { name = name, checks = n, fails = bad, time = love.timer.getTime() - t0 }
        total, failed = total + n, failed + bad
    end
    print("")
    print(string.format("%-18s %7s %6s %7s", "suite", "checks", "fails", "time"))
    for _, r in ipairs(results) do
        print(string.format("%-18s %7d %6d %6.1fs", r.name, r.checks, r.fails, r.time))
    end
    print(string.format("%-18s %7d %6d %6.1fs", "TOTAL", total, failed, love.timer.getTime() - started))
    print((failed == 0 and missing == 0) and "RESULT: PASS" or "RESULT: FAIL")
    return failed
end

-- Called from main.lua when the command line has --test
function Run.install(args)
    io.stdout:setvbuf("no")
    local _, names = Run.requested(args)
    local runs, missing = select(names)
    love.filesystem.setIdentity(Run.IDENTITY)
    local gameLoad = love.load
    love.load = function(...)
        gameLoad(...)
        local failed = runAll(runs, missing) + missing
        love.event.quit(failed == 0 and 0 or 1)
    end
    -- An error outside a suite: print it and exit non-zero
    love.errorhandler = function(msg)
        print("ERROR " .. tostring(msg) .. "\n" .. debug.traceback())
        return function() return 1 end
    end
end

return Run
