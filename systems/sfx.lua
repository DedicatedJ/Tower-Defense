-- Interface and battle cue sounds. Most are synthesized at startup; the
-- battle cues listed in FILES use the recorded sounds in sounds/sfx (the
-- synthesized version stays as a fallback if a file cannot load).
-- Volume follows Prefs: "interface" or "effects" channel.
--
--   Sfx.play("click")
--   Sfx.shot("arrow")      -- a tower firing, by projectile type
--
-- Cues: hover, click, back, error, build, sell, coin, horn, bell,
--       fanfare, dirge, select, cast, upgrade, kill,
--       shot_light, shot_heavy, shot_magic, shot_bolt, boss_slam, boss_raise,
--       veil_fade, ice_strike, and the picks of round 2 (owner, 2026-12-25):
--       boss_hit, boss_warn, boss_phase, boss_fall, party_hit, bone_slam,
--       orc_roar, dragon_roar, dragon_fire, ward_devour, furnace_flare,
--       void_pull, crown_drop, sword_hit, guard, heal, ward_up, limit_break,
--       hero_fall, level_up, gate_hit, tower_jam, shot_frost, shot_bomb,
--       rift_open
--
-- Vintage sounds (Prefs "vintageSound"; owner, 2026-12-23): cues in VINTAGE
-- play their original recording, or the cue that sounded there before, and
-- cues that are new stay silent, so the game sounds as it did before the new
-- audio.

local Prefs = require 'systems.prefs'

local Sfx = {}

local RATE = 22050
local sources = {}
local channelOf = {
    hover = "interface", click = "interface", back = "interface", error = "interface", select = "interface",
    build = "effects", sell = "effects", coin = "effects", horn = "effects", bell = "effects",
    fanfare = "effects", dirge = "effects", cast = "effects",
    upgrade = "effects", kill = "effects",
    shot_light = "effects", shot_heavy = "effects", shot_magic = "effects", shot_bolt = "effects",
    boss_slam = "effects", boss_raise = "effects", veil_fade = "effects", ice_strike = "effects",
} -- a cue that is not listed: "effects"
local lastPlay = {}

-- Recorded cues: file, gain, minimum gap between plays (s), most copies
-- sounding at once. Shots and kills are capped so a full field of towers
-- does not turn into noise.
local FILES = {
    build = { "sounds/sfx/tower_place.wav", 0.45 },
    sell = { "sounds/sfx/tower_sell.wav", 0.75 },
    upgrade = { "sounds/sfx/tower_upgrade.wav", 0.9 },
    horn = { "sounds/sfx/wave_start.wav", 0.8 },
    fanfare = { "sounds/sfx/victory.wav", 1 },
    dirge = { "sounds/sfx/game_over.wav", 1 },
    kill = { "sounds/sfx/enemy_die.wav", 0.35, 0.07, 3 },
    shot_light = { "sounds/sfx/shot_basic.wav", 0.22, 0.08, 3 },
    shot_heavy = { "sounds/sfx/shot_cannon.wav", 0.7, 0.12, 2 },
    shot_magic = { "sounds/sfx/shot_magic.wav", 0.16, 0.08, 3 },
    shot_bolt = { "sounds/sfx/shot_sniper.wav", 0.12, 0.07, 3 },
    boss_slam = { "sounds/sfx/boss_slam.wav", 0.9 },
    boss_raise = { "sounds/sfx/boss_raise.wav", 0.8 },
    veil_fade = { "sounds/sfx/veil_fade.wav", 0.8 },
    ice_strike = { "sounds/sfx/ice_strike.wav", 0.9 },
    shot_frost = { "sounds/sfx/shot_frost.wav", 0.17, 0.08, 3 },
    shot_bomb = { "sounds/sfx/shot_bomb.wav", 0.7, 0.12, 2 },
    sword_hit = { "sounds/sfx/sword_hit.wav", 0.22, 0.15, 2 },
    boss_hit = { "sounds/sfx/boss_hit.wav", 0.8 },
    boss_warn = { "sounds/sfx/boss_warn.wav", 0.7 },
    boss_phase = { "sounds/sfx/boss_phase.wav", 0.8 },
    boss_fall = { "sounds/sfx/boss_fall.wav", 0.9 },
    party_hit = { "sounds/sfx/party_hit.wav", 0.6 },
    bone_slam = { "sounds/sfx/bone_slam.wav", 0.8 },
    orc_roar = { "sounds/sfx/orc_roar.wav", 0.8 },
    dragon_roar = { "sounds/sfx/dragon_roar.wav", 0.8 },
    dragon_fire = { "sounds/sfx/dragon_fire.wav", 0.8 },
    ward_devour = { "sounds/sfx/ward_devour.wav", 0.8 },
    furnace_flare = { "sounds/sfx/furnace_flare.wav", 0.8 },
    void_pull = { "sounds/sfx/void_pull.wav", 0.9 },
    crown_drop = { "sounds/sfx/crown_drop.wav", 0.8 },
    guard = { "sounds/sfx/guard.wav", 0.6 },
    heal = { "sounds/sfx/heal.wav", 0.6 },
    ward_up = { "sounds/sfx/ward_up.wav", 0.6 },
    limit_break = { "sounds/sfx/limit_break.wav", 0.9 },
    hero_fall = { "sounds/sfx/hero_fall.wav", 0.8 },
    level_up = { "sounds/sfx/level_up.wav", 0.7 },
    gate_hit = { "sounds/sfx/gate_hit.wav", 0.7, 0.15, 3 },
    tower_jam = { "sounds/sfx/tower_jam.wav", 0.6, 0.1, 3 },
    rift_open = { "sounds/sfx/rift_open.wav", 0.5, 0.1, 2 },
}
-- The original of a replaced cue: file, gain (gap and cap stay the cue's);
-- a name: the cue that sounded at that moment before; false: the moment had
-- no sound, so it is silent with vintage sounds on
local VINTAGE = {
    build = { "sounds/vintage/sfx/tower_place.wav", 0.8 },
    upgrade = { "sounds/vintage/sfx/tower_upgrade.wav", 0.7 },
    fanfare = { "sounds/vintage/sfx/victory.wav", 0.8 },
    dirge = { "sounds/vintage/sfx/game_over.wav", 0.6 },
    shot_light = { "sounds/vintage/sfx/shot_basic.wav", 0.22 },
    shot_heavy = { "sounds/vintage/sfx/shot_cannon.wav", 0.3 },
    sell = { "sounds/vintage/sfx/tower_sell.wav", 0.7 },
    kill = { "sounds/vintage/sfx/enemy_die.wav", 0.35 },
    shot_magic = { "sounds/vintage/sfx/shot_magic.wav", 0.25 },
    shot_bolt = { "sounds/vintage/sfx/shot_sniper.wav", 0.22 },
    shot_frost = "shot_magic", shot_bomb = "shot_heavy", tower_jam = "shot_heavy",
    boss_warn = "horn", hero_fall = "bell", gate_hit = "bell", level_up = "upgrade",
    boss_slam = false, boss_raise = false, veil_fade = false, ice_strike = false,
    sword_hit = false, boss_hit = false, boss_phase = false, boss_fall = false, party_hit = false,
    bone_slam = false, orc_roar = false, dragon_roar = false, dragon_fire = false, ward_devour = false,
    furnace_flare = false, void_pull = false, crown_drop = false, guard = false, heal = false,
    ward_up = false, limit_break = false, rift_open = false,
}
local vintage = {} -- name -> { src, gain }
Sfx._vintage, Sfx._files = VINTAGE, FILES
local gainOf, gapOf, capOf = {}, { hover = 0.06 }, {}
local voices = {} -- name -> list of playing clones (capped cues only)
-- Seen by tests/sound.lua only: the voice lists and last play times
Sfx._voices, Sfx._lastPlay, Sfx._caps = voices, lastPlay, capOf

-- Projectile type -> shot cue
local SHOTS = {
    arrow = "shot_light", light = "shot_light", balance = "shot_light",
    bolt = "shot_bolt",
    cannonball = "shot_heavy", bomb = "shot_bomb",
    magic = "shot_magic", frost = "shot_frost", holy = "shot_magic", soul = "shot_magic",
    void = "shot_magic", harmony = "shot_magic",
}

-- notes: list of {freq, start, dur, amp, wave, slide}
local function render(total, notes, noise)
    local n = math.floor(total * RATE)
    local sd = love.sound.newSoundData(n, RATE, 16, 1)
    local buf = {}
    for i = 0, n - 1 do buf[i] = 0 end
    for _, nt in ipairs(notes) do
        local f, st, du, amp, wave, slide = nt[1], nt[2], nt[3], nt[4] or 0.3, nt[5] or "sine", nt[6] or 0
        local s0, s1 = math.floor(st * RATE), math.min(n - 1, math.floor((st + du) * RATE))
        local phase = 0
        for i = s0, s1 do
            local t = (i - s0) / RATE
            local env = math.min(1, t / 0.004) * math.exp(-t * (nt[7] or 6) / du)
            local freq = f + slide * (t / du)
            phase = phase + 2 * math.pi * freq / RATE
            local v
            if wave == "square" then v = (math.sin(phase) > 0) and 0.6 or -0.6
            elseif wave == "tri" then v = 2 / math.pi * math.asin(math.sin(phase))
            elseif wave == "horn" then v = math.sin(phase) * 0.7 + math.sin(phase * 2) * 0.25 + math.sin(phase * 3) * 0.12
            else v = math.sin(phase) end
            buf[i] = buf[i] + v * amp * env
        end
    end
    if noise then
        local st, du, amp = noise[1], noise[2], noise[3]
        local s0, s1 = math.floor(st * RATE), math.min(n - 1, math.floor((st + du) * RATE))
        local last = 0
        for i = s0, s1 do
            local t = (i - s0) / RATE
            last = last * 0.6 + (love.math.random() * 2 - 1) * 0.4
            buf[i] = buf[i] + last * amp * math.exp(-t * 8 / du)
        end
    end
    for i = 0, n - 1 do
        local v = buf[i]
        if v > 1 then v = 1 elseif v < -1 then v = -1 end
        sd:setSample(i, v)
    end
    return sd
end

local function build()
    local defs = {
        hover  = function() return render(0.04, { { 2400, 0, 0.03, 0.08, "sine" } }) end,
        click  = function() return render(0.09, { { 520, 0, 0.06, 0.35, "tri", -180 } }, { 0, 0.025, 0.25 }) end,
        back   = function() return render(0.1, { { 420, 0, 0.08, 0.3, "tri", -160 } }, { 0, 0.02, 0.18 }) end,
        select = function() return render(0.12, { { 660, 0, 0.05, 0.22, "sine" }, { 990, 0.045, 0.07, 0.2, "sine" } }) end,
        error  = function() return render(0.22, { { 110, 0, 0.2, 0.5, "tri", -30, 4 } }, { 0, 0.05, 0.25 }) end,
        build  = function() return render(0.35, { { 180, 0, 0.12, 0.35, "tri", -60 }, { 140, 0.14, 0.18, 0.3, "tri", -40 } }, { 0, 0.08, 0.35 }) end,
        sell   = function() return render(0.3, { { 1318, 0, 0.12, 0.18 }, { 988, 0.08, 0.18, 0.16 } }) end,
        coin   = function() return render(0.25, { { 1568, 0, 0.08, 0.16 }, { 2093, 0.06, 0.18, 0.16 } }) end,
        horn   = function() return render(1.1, { { 196, 0, 0.45, 0.35, "horn", 0, 2 }, { 262, 0.4, 0.7, 0.35, "horn", 0, 2.5 } }) end,
        bell   = function() return render(0.9, { { 330, 0, 0.9, 0.3, "sine", 0, 5 }, { 830, 0, 0.6, 0.12, "sine", 0, 7 } }) end,
        fanfare = function() return render(1.4, {
            { 392, 0, 0.18, 0.28, "horn" }, { 523, 0.18, 0.18, 0.28, "horn" },
            { 659, 0.36, 0.18, 0.28, "horn" }, { 784, 0.54, 0.8, 0.32, "horn", 0, 3 } }) end,
        cast   = function() return render(0.5, {
            { 523, 0, 0.35, 0.2, "sine", 260 }, { 784, 0.05, 0.4, 0.16, "sine", 390 },
            { 1046, 0.1, 0.4, 0.1, "tri", 0, 5 } }, { 0, 0.12, 0.12 }) end,
        dirge  = function() return render(1.4, {
            { 330, 0, 0.4, 0.28, "horn" }, { 294, 0.4, 0.4, 0.28, "horn" }, { 220, 0.8, 0.6, 0.3, "horn", 0, 3 } }) end,
    }
    for name, fn in pairs(defs) do
        local ok, sd = pcall(fn)
        if ok then sources[name] = love.audio.newSource(sd, "static") end
    end
    for name, f in pairs(FILES) do
        if love.filesystem.getInfo(f[1]) then
            local ok, src = pcall(love.audio.newSource, f[1], "static")
            if ok then
                sources[name] = src
                gainOf[name], gapOf[name], capOf[name] = f[2], f[3], f[4]
            else
                print("Sfx: cannot load " .. f[1] .. ": " .. tostring(src))
            end
        end
    end
    for name, f in pairs(VINTAGE) do
        if type(f) == "table" and love.filesystem.getInfo(f[1]) then
            local ok, src = pcall(love.audio.newSource, f[1], "static")
            if ok then vintage[name] = { src, f[2] } else print("Sfx: cannot load " .. f[1] .. ": " .. tostring(src)) end
        end
    end
    if not sources.upgrade then sources.upgrade = sources.build end
end

function Sfx.init()
    if next(sources) then return end
    local ok, err = pcall(build)
    if not ok then print("Sfx.init failed: " .. tostring(err)) end
end

-- Plays a cue; returns true when it sounded (false: unknown cue, muted,
-- too soon after the last one, or its cap of copies is already playing).
-- loud: times the cue's volume, for one that is quiet elsewhere (optional)
function Sfx.play(name, loud)
    if Prefs.get("vintageSound") and type(VINTAGE[name]) == "string" then return Sfx.play(VINTAGE[name]) end
    local src, gain = sources[name], gainOf[name] or 1
    if Prefs.get("vintageSound") and VINTAGE[name] ~= nil then
        local v = vintage[name]
        src, gain = v and v[1], v and v[2]
    end
    if not src then return false end
    -- hover ticks are throttled so sweeping across buttons is not noisy
    local now = love.timer and love.timer.getTime() or 0
    local gap = gapOf[name]
    if gap and lastPlay[name] and now - lastPlay[name] < gap then return false end
    local vol = Prefs.volume(channelOf[name] or "effects") * gain * (loud or 1)
    if vol <= 0 then return false end
    local cap = capOf[name]
    if cap then
        local list = voices[name] or {}
        for i = #list, 1, -1 do
            if not list[i]:isPlaying() then table.remove(list, i) end
        end
        voices[name] = list
        if #list >= cap then return false end
    end
    lastPlay[name] = now
    local s = src:clone()
    s:setVolume(math.min(1, vol))
    s:play()
    if cap then table.insert(voices[name], s) end
    return true
end

-- A tower firing a projectile of `kind` (arrow, bomb, magic, ...)
function Sfx.shot(kind)
    local cue = SHOTS[kind]
    if cue then Sfx.play(cue) end
end

-- Helper for screens: call with the id of the thing under the mouse each
-- mousemove; plays a hover tick when it changes to a new non-nil id.
function Sfx.hoverTracker()
    local current
    return function(id)
        if id ~= current then
            current = id
            if id ~= nil then Sfx.play("hover") end
        end
    end
end

return Sfx
