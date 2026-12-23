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
    for _, f in pairs(Sfx._vintage) do if f then need(f[1]) end end
    for _, t in pairs(Music.TRACKS) do
        need(t.file)
        if t.old and not Music.TRACKS[t.old] then missing[#missing + 1] = "track " .. t.old end
    end
    check(#missing == 0, "every sound and track file is there: " .. table.concat(missing, ", "))
    for _, b in ipairs(require('data.bosses').list) do
        for id, mv in pairs(b.moves) do
            if mv.cue then check(Sfx._files[mv.cue] ~= nil, b.name .. " " .. id .. ": its sound exists") end
        end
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
    check(real == "victory", "vintage: a track that was never replaced plays as it is")
    Prefs.set("vintageSound", false)
    Music.play("menu")
    Music.update(1 / 60)
    name, real = Music.current()
    check(real == "menu", "switched off: the new menu track: " .. tostring(real))
    Music.stopAll()
    Prefs.set("vintageSound", was)
end
