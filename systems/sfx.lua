-- Interface and battle cue sounds, synthesized at startup (no audio files
-- needed). Volume follows Prefs: "interface" or "effects" channel.
--
--   Sfx.play("click")
--
-- Cues: hover, click, back, error, build, sell, coin, horn, bell,
--       fanfare, dirge, select, cast

local Prefs = require 'systems.prefs'

local Sfx = {}

local RATE = 22050
local sources = {}
local channelOf = {
    hover = "interface", click = "interface", back = "interface", error = "interface", select = "interface",
    build = "effects", sell = "effects", coin = "effects", horn = "effects", bell = "effects",
    fanfare = "effects", dirge = "effects", cast = "effects",
}
local lastPlay = {}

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
end

function Sfx.init()
    if next(sources) then return end
    local ok, err = pcall(build)
    if not ok then print("Sfx.init failed: " .. tostring(err)) end
end

function Sfx.play(name)
    local src = sources[name]
    if not src then return end
    -- hover ticks are throttled so sweeping across buttons is not noisy
    local now = love.timer and love.timer.getTime() or 0
    if name == "hover" and lastPlay.hover and now - lastPlay.hover < 0.06 then return end
    lastPlay[name] = now
    local vol = Prefs.volume(channelOf[name] or "effects")
    if vol <= 0 then return end
    local s = src:clone()
    s:setVolume(vol)
    s:play()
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
