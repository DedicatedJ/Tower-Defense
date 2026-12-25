-- sound: the cue caps in systems/sfx.lua. Shots and kills are capped so a
-- full field of towers does not turn into noise. Stand-in voices that
-- report "still playing" (or "finished") make the check independent of the
-- audio device: a null or dummy driver, as under xvfb in tools/check.sh, ends every sound at once.
-- Run with: love . --test sound
return function(T)
    local check = T.check
    local Sfx = require 'systems.sfx'
    local Prefs = require 'systems.prefs'
    Sfx.init()

    local still = { isPlaying = function() return true end }
    local done = { isPlaying = function() return false end }

    -- Every capped cue: plays below its cap, refuses at it, frees a place
    -- when a copy finishes. The gap between plays is skipped (lastPlay
    -- cleared) so only the cap is under test.
    local capped = {}
    for name, cap in pairs(Sfx._caps) do capped[#capped + 1] = { name, cap } end
    table.sort(capped, function(a, b) return a[1] < b[1] end)
    check(#capped >= 5, "capped cues loaded (kill and four shots): " .. #capped)

    local vol = Prefs.get("effectsVolume")
    for _, c in ipairs(capped) do
        local name, cap = c[1], c[2]
        local function fill(n, v)
            local list = {}
            for i = 1, n do list[i] = v end
            Sfx._voices[name] = list
            Sfx._lastPlay[name] = nil
        end
        fill(cap - 1, still)
        local below = Sfx.play(name)
        fill(cap, still)
        local at = Sfx.play(name)
        fill(cap, done)
        local freed = Sfx.play(name)
        check(below and not at and freed,
            string.format("%s: at most %d at once; a finished copy frees a place", name, cap))
        Sfx._voices[name] = {}
        Sfx._lastPlay[name] = nil
    end

    -- The minimum gap: a second kill straight after the first is dropped
    Sfx._voices.kill, Sfx._lastPlay.kill = {}, nil
    local first = Sfx.play("kill")
    local second = Sfx.play("kill")
    check(first and not second, "kill: a second copy inside the gap is dropped")

    -- Muted effects play nothing
    Prefs.set("effectsVolume", 0)
    Sfx._voices.kill, Sfx._lastPlay.kill = {}, nil
    check(not Sfx.play("kill"), "effects volume 0: nothing plays")
    Prefs.set("effectsVolume", vol)
    check(Sfx.play("no_such_cue") == false, "an unknown cue plays nothing")

    -- Every audio file named in the code is in the game
    local Music = require 'systems.music'
    local missing = {}
    local function need(path)
        if not love.filesystem.getInfo(path) then missing[#missing + 1] = path end
    end
    for _, f in pairs(Sfx._files) do need(f[1]) end
    for name, f in pairs(Sfx._vintage) do
        if type(f) == "table" then need(f[1])
        elseif f and f ~= "horn" and f ~= "bell" and not Sfx._files[f] then missing[#missing + 1] = name .. " > " .. f end
        if not Sfx._files[name] then missing[#missing + 1] = "a new sound for " .. name end
    end
    for _, t in pairs(Music.TRACKS) do
        need(t.file)
        if t.old and not Music.TRACKS[t.old] then missing[#missing + 1] = "track " .. t.old end
    end
    check(#missing == 0, "every sound and track file is there: " .. table.concat(missing, ", "))
    for _, b in ipairs(require('data.bosses').list) do
        for id, mv in pairs(b.moves) do
            if mv.cue then check(Sfx._files[mv.cue] ~= nil, b.name .. " " .. id .. ": its sound exists") end
        end
        for i, p in ipairs(b.phases) do
            if p.cue then check(Sfx._files[p.cue] ~= nil, b.name .. " phase " .. i .. ": its sound exists") end
        end
        if b.fallCue then check(Sfx._files[b.fallCue] ~= nil, b.name .. ": its last sound exists") end
    end

    -- Vintage sounds (owner, 2026-12-23): the originals play, new cues are
    -- silent, and the music changes over at once
    local was = Prefs.get("vintageSound")
    check(Prefs.defaults.vintageSound == false, "vintage sounds are off by default")
    Prefs.set("vintageSound", false)
    check(Sfx.play("boss_slam") and Sfx.play("build"), "new sounds: the boss slam and the build sound play")
    Music.stopAll()
    Music.play("boss_home")
    local name, real = Music.current()
    check(name == "boss_home" and real == "boss_home", "a boss fight has its own track")
    Prefs.set("vintageSound", true)
    Music.update(1 / 60)
    name, real = Music.current()
    check(name == "boss_home" and real == "old_game", "vintage: the original battle track takes over: " .. tostring(real))
    check(not Sfx.play("boss_slam") and not Sfx.play("boss_raise"), "vintage: cues that did not exist stay silent")
    check(Sfx.play("build") and Sfx.play("horn"), "vintage: old cues play, replaced or not")
    Music.play("victory")
    name, real = Music.current()
    check(real == "old_victory", "vintage: the original victory track: " .. tostring(real))
    Music.play("map_frost")
    name, real = Music.current()
    check(real == "old_game", "vintage: the world maps have the original battle track: " .. tostring(real))
    -- a moment that had another sound before gets that one back; the rest are silent
    local function again(cue) Sfx._voices[cue], Sfx._lastPlay[cue] = {}, nil end
    again("shot_heavy")
    check(Sfx.play("shot_bomb") and Sfx._lastPlay.shot_heavy, "vintage: a bomb sounds like the cannon again")
    check(Sfx.play("gate_hit") and Sfx._lastPlay.bell, "vintage: the bell rings for a foe at the keep")
    check(Sfx.play("boss_warn") and Sfx._lastPlay.horn, "vintage: the horn warns of a big move")
    check(not Sfx.play("party_hit") and not Sfx.play("sword_hit") and not Sfx.play("heal"), "vintage: the new blows and heals are silent")
    Prefs.set("vintageSound", false)
    Music.play("menu")
    Music.update(1 / 60)
    name, real = Music.current()
    check(real == "menu", "switched off: the new menu track: " .. tostring(real))
    Music.stopAll()

    -- Which moment plays what (owner's picks, 2026-12-25)
    local Selection = require 'utils.selection'
    local T0, heard = Sfx.play, {}
    Sfx.play = function(cue) heard[#heard + 1] = cue; return true end
    local function said(fn) heard = {}; fn(); table.sort(heard); return table.concat(heard, " ") end
    local function same(got, want, what) check(got == want, what .. ": " .. got .. (got == want and "" or ", not " .. want)) end

    local ok, err = pcall(function()
        local Fight = require 'states.boss_fight'
        local seen = {}
        local function fight(id)
            local hero = ({ bone_colossus = "galahad", grimtusk = "malachi", elder_dragon = "zephyr" })[id] or "galahad"
            local s = Fight.new(nil, { boss = id, hero = hero, level = 5, towers = {}, towerPick = false, partner = false })
            return s
        end
        local s = fight("bone_colossus")
        same(said(function() s:react({ { kind = "hurt", amount = 5, target = 0, act = "attack", actor = 1 },
            { kind = "hurt", amount = 7, target = 0, act = "attack", actor = 1 } }) end), "party_hit", "two hits of a champion")
        same(said(function() s:react({ { kind = "hurt", amount = 5, target = 0 } }) end), "", "a burn on the boss")
        same(said(function() s:react({ { kind = "struck", amount = 5, member = 1, actor = "boss" } }) end), "boss_hit", "a plain blow")
        same(said(function() s:react({ { kind = "struck", amount = 5, member = 1, actor = "boss", add = true } }) end), "", "a servant's blow")
        same(said(function() s:react({ { kind = "struck", amount = 5, member = 1, actor = "boss", cue = "bone_slam", lands = true } }) end),
            "bone_slam", "a move with its own blow")
        same(said(function() s:react({ { kind = "limit" }, { kind = "hurt", amount = 90, target = 0, act = "limit" } }) end), "limit_break", "the Volley")
        same(said(function() s:react({ { kind = "heal", amount = 9, member = 1 }, { kind = "heal", amount = 9, boss = true } }) end), "heal", "a party heal")
        same(said(function() s:react({ { kind = "guard" } }) end), "guard", "Guard")
        same(said(function() s:react({ { kind = "down", member = 1 } }) end), "hero_fall", "a champion falls")
        same(said(function() s:react({ { kind = "devour" } }) end), "ward_devour", "a ward is swallowed")

        -- every boss, move by move, through the engine: what the round plays
        local want = {
            bone_colossus = { slam = "bone_slam", double = "bone_slam", raise = "boss_raise", warn = "bone_slam boss_warn", quake = "boss_slam" },
            grimtusk = { axe = "boss_hit", warcry = "boss_warn orc_roar", cleave = "boss_slam", call = "boss_hit boss_raise" },
            elder_dragon = { claw = "boss_hit", sweep = "boss_hit", breath = "boss_warn", firestorm = "dragon_fire", swarm = "boss_hit boss_raise" },
            veil_matron = { lash = "boss_hit", shroud = "boss_warn veil_fade", chill = "boss_hit boss_warn veil_fade", embrace = "ice_strike", call = "boss_raise" },
            riftbreaker = { ram = "boss_hit", twin = "boss_hit", flare = "boss_warn furnace_flare", wardbreak = "boss_slam" },
            hollow_king = { touch = "boss_hit", dead = "boss_raise", warband = "boss_raise", wild = "boss_raise",
                open = "boss_warn veil_fade", emptying = "void_pull" },
        }
        for _, b in ipairs(require('data.bosses').list) do
            for id in pairs(b.moves) do
                local w = want[b.id][id]
                if w then
                    local f = fight(b.id)
                    for _, m in ipairs(f.fight.party) do m.hp, m.maxHp = 1e6, 1e6 end
                    f.fight.adds, f.fight.boss.wallDown = {}, 0
                    local ev = {}
                    f.fight:bossTurn(ev, id)
                    same(said(function() f:react(ev) end), w, b.name .. " " .. id)
                end
            end
            -- a phase change, and the fall
            local f = fight(b.id)
            f.fight.boss.hp = math.floor(b.health * b.phases[2].below) - 1
            local ev = {}
            f.fight:checkPhase(ev)
            local got = said(function() f:react(ev) end)
            check(got:find("boss_phase", 1, true) and (b.id == "elder_dragon") == (got:find("dragon_roar", 1, true) ~= nil), b.name .. " changes: " .. got)
            f.fight.boss.hp, ev = 0, {}
            f.fight:checkEnd(ev)
            f.beats = nil -- past the opening lines
            local fall = said(function() f:react(ev); f:finish(); for _ = 1, 100 do f:update(1 / 60) end end)
            check(not f.overCue, b.name .. ": the fanfare plays with the result box")
            same(fall, "boss_fall " .. (b.fallCue and "crown_drop " or "") .. "fanfare", b.name .. " falls")
        end

        -- a champion with a blade swings it; one with a bow does not
        for id, sword in pairs({ galahad = true, cassia = false }) do
            local f = fight("bone_colossus")
            f.fight.party[1].heroId = id
            f.beats, f.beatT = nil, 0
            local got = said(function()
                f:jStartPlayback({ { kind = "hurt", amount = 5, target = 0, act = "attack", actor = 1 } }, nil)
                for _ = 1, 60 do f:update(1 / 60) end
            end)
            same(got, sword and "party_hit sword_hit" or "party_hit", id .. " attacks")
        end

        -- The battlefield
        for lv, track in pairs({ sunlit_meadows = "game", world_ancient_ruins = "map_frost", world_cairn_of_kings = "map_ember",
            world_hollow_throne = "map_mire" }) do
            local g = require('states.game').new()
            g:setup(Selection.resolveFaction("radiant"), "galahad", lv)
            same(g.music, track, lv .. " track")
            check(Music.TRACKS[g.music] ~= nil, lv .. ": the track exists")
        end
        same(require('states.world_map').music, "world_map", "World map track")
        local g = require('states.game').new()
        g:setup(Selection.resolveFaction("radiant"), "galahad", "sunlit_meadows")
        for kind, cue in pairs({ levelup = "level_up", fall = "hero_fall" }) do
            g.hero.down = 5
            g.hero.events = { { kind = kind, level = 2 } }
            same(said(function() g:handleHeroEvents() end), cue, "champion " .. kind)
        end
        for kind, cue in pairs({ frost = "shot_frost", bomb = "shot_bomb", cannonball = "shot_heavy", magic = "shot_magic", bolt = "shot_bolt" }) do
            same(said(function() Sfx.shot(kind) end), cue, kind .. " shot")
        end
    end)
    Sfx.play = T0
    check(ok, "the moments ran" .. (ok and "" or ": " .. tostring(err)))
    Prefs.set("vintageSound", was)
end
