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
end
