-- The boss fight in the style of a 90s console RPG (owner, 2026-12-17:
-- "Build the JRPG layout now on the Bone Colossus, existing art only").
-- A boss with style = "jrpg" (data/bosses.lua) uses it; the others keep the
-- panel layout in states/boss_fight.lua until the owner approves this one.
--
-- Side view: the boss on the left, the party's figures on the right (walk
-- sheets, facing left; a tower stands as its sprite). Blue windows along the
-- bottom: the foes, the current member's commands (a pointer, not buttons)
-- and the party's status with the shared shield and the LIMIT gauge. A
-- message window on top shows the focused command's help while choosing and
-- each action as the round plays out, one beat at a time.

local Theme = require 'systems.theme'
local Heroes = require 'data.heroes'
local BossFight = require 'systems.boss_fight'
local Tower = require 'systems.tower'

return function(BossFightState)

local HELP = { x = 190, y = 12, w = 900, h = 44 }
local FOES = { x = 16, y = 492, w = 352, h = 216 }
local CMDS = { x = 376, y = 492, w = 262, h = 216 }
local STATUS = { x = 646, y = 492, w = 618, h = 216 }
local BOSS = { x = 70, y = 86, w = 470, h = 392 }        -- feet on the bottom edge
local ROW = 23
local FEET = { { 930, 262 }, { 1030, 342 }, { 1130, 422 } } -- party slots: feet
local FIG_H = 150                                          -- a figure's height on screen
local BEAT = 0.62                                          -- seconds a beat lasts
local SAY = 2.5                                            -- seconds a dialog line stays (owner, 2026-12-18)
local POSE_FADE = 0.15                                     -- seconds a pose crossfades (mine)
local VEIL_FADE = 0.4                                      -- seconds a boss takes to vanish or return (mine)
local VEIL_FOUND, VEIL_LOST = 0.5, 0.1                     -- how solid a hidden boss looks: found by a tower, or not (mine)
local ADD_FOUND, ADD_LOST = 0.8, 0.4                       -- and hidden adds
-- A champion with an attack sheet: when the wind up, the strike and the
-- follow through end, as shares of its beat (mine). The hit lands, with its
-- number and sound, as the strike begins.
local SWING = { windup = 0.32, strike = 0.64, follow = 0.9 }
local MELEE = require('systems.hero').MELEE                    -- strikes that lunge at the foe
local FIRE_KICK = 0.4                                       -- seconds a tower's kick and flash last
local STRIKE_FX = 0.3                                       -- seconds a hit's slash or light shows
local POSE_HURT = 0.3                                      -- seconds the hurt pose flashes (owner, 2026-12-18)

BossFightState.JRPG = { HELP = HELP, FOES = FOES, CMDS = CMDS, STATUS = STATUS }

local WHITE = { 0.96, 0.97, 1, 1 }
local DIM = { 0.62, 0.66, 0.8, 1 }

-- A window: a deep blue gradient and a pale double border
local function window(x, y, w, h)
    love.graphics.setColor(0, 0, 0, 0.45)
    love.graphics.rectangle("fill", x + 3, y + 4, w, h, 9, 9)
    Theme.withMask(function() love.graphics.rectangle("fill", x, y, w, h, 9, 9) end, function()
        local steps = 24
        for k = 0, steps - 1 do
            local t = k / (steps - 1)
            love.graphics.setColor(0.17 - 0.1 * t, 0.24 - 0.14 * t, 0.56 - 0.3 * t, 0.96)
            love.graphics.rectangle("fill", x, y + h * k / steps, w, h / steps + 1)
        end
    end)
    love.graphics.setLineWidth(3)
    love.graphics.setColor(0.86, 0.89, 0.97, 1)
    love.graphics.rectangle("line", x + 1.5, y + 1.5, w - 3, h - 3, 8, 8)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(0.32, 0.38, 0.6, 1)
    love.graphics.rectangle("line", x + 4.5, y + 4.5, w - 9, h - 9, 6, 6)
end

local function text(str, x, y, font, color, align, width)
    Theme.printShadowed(str, x, y, font, color or WHITE, align or "left")
end

-- The pointer: a white hand-like wedge
local function pointer(x, y, t)
    local bob = Theme.reduceMotion() and 0 or math.sin((t or 0) * 8) * 2
    x = x + bob
    love.graphics.setColor(0, 0, 0, 0.5)
    love.graphics.polygon("fill", x + 1, y + 2, x + 15, y + 9, x + 1, y + 16)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.polygon("fill", x, y, x + 14, y + 7, x, y + 14)
end

local function hpColor(frac)
    if frac <= 0.25 then return { 1, 0.45, 0.35, 1 } end
    if frac <= 0.5 then return { 1, 0.85, 0.4, 1 } end
    return WHITE
end

local function thinBar(x, y, w, frac, color)
    love.graphics.setColor(0.05, 0.07, 0.18, 0.9)
    love.graphics.rectangle("fill", x, y, w, 6, 3, 3)
    frac = math.max(0, math.min(1, frac))
    if frac > 0 then
        love.graphics.setColor(color)
        love.graphics.rectangle("fill", x, y, math.max(6, w * frac), 6, 3, 3)
    end
end

------------------------------------------------------------------------
-- Menu slots: down the command window

function BossFightState:jCell(i)
    return CMDS.x + 34, CMDS.y + 38 + (i - 1) * ROW, CMDS.w - 48, ROW - 1
end

------------------------------------------------------------------------
-- The round played out in beats: each actor's events together

-- What the screen shows of health while beats play: the numbers before the
-- round, brought down hit by hit; in step with the fight once the last
-- beat has played
local function isSay(beat) return beat ~= nil and beat.events[1] ~= nil and beat.events[1].kind == "say" end

-- events: a round's (or the dialog's) events; before: what the bars showed
-- before them. A round played while the last one still plays out joins
-- the end of it.
function BossFightState:jStartPlayback(events, before)
    local beats, cur = {}, nil
    local playing = self:jPlaying()
    for _, e in ipairs(events) do
        local who = e.actor or "field"
        -- Reassemble plays as a beat of its own, for its pose
        if not cur or cur.who ~= who or e.mend or cur.mend then
            cur = { who = who, events = {}, mend = e.mend }
            beats[#beats + 1] = cur
        end
        cur.events[#cur.events + 1] = e
    end
    if playing then
        for _, b in ipairs(beats) do self.beats[#self.beats + 1] = b end
        self.shown = self.shown or before
        return
    end
    self.beats = beats
    self.beatT = 0
    self.shown = before
    if #beats > 0 then self:jBeginBeat() end
end

-- "attack" or "ability" on the beat of a champion that has an attack sheet,
-- "fire" on the beat of a tower that shoots something
function BossFightState:jSwing(beat)
    local m = beat and self.fight.party[beat.who]
    if m and m.kind == "tower" and Tower.MOUTHS[m.type or ""] then
        for _, e in ipairs(beat.events) do
            if e.kind == "hurt" and (e.act == "attack" or e.act == "special") then return "fire" end
        end
    end
    if not m or m.kind ~= "hero" or not require('systems.hero').attackSheet(m.heroId, true) then return nil end
    local act = beat.events[1].act
    return (act == "attack" or act == "ability") and act or nil
end

function BossFightState:jBeatLen(beat)
    return isSay(beat) and SAY or (Theme.reduceMotion() and BEAT * 0.6 or BEAT)
end

function BossFightState:jBeginBeat()
    local beat = self.beats[1]
    if not beat then return end
    self.beatT = 0
    local act = self:jSwing(beat)
    if not act then self:jLand(beat)
    elseif act == "attack" and MELEE[self:jLook(beat.who)] then require('systems.sfx').play("sword_hit", 3) end
end

-- What the beat does happens: numbers, sounds, flashes and the bars
function BossFightState:jLand(beat)
    if beat.landed then return end
    beat.landed = true
    self:react(beat.events)
    local shown = self.shown
    for _, e in ipairs(beat.events) do
        if shown then
            if e.kind == "struck" and e.member and shown.members[e.member] then
                shown.members[e.member] = math.max(0, shown.members[e.member] - (e.amount - (e.soaked or 0)))
                shown.shield = math.max(0, shown.shield - (e.soaked or 0))
            elseif e.kind == "hurt" and (e.target or 0) == 0 then
                shown.boss = math.max(0, shown.boss - (e.amount or 0))
            end
            if e.thralls then shown.thralls = e.thralls end
        end
        if e.kind == "hurt" and (e.target or 0) == 0 then self.poseFlash = POSE_HURT end
        if e.kind == "phase" and e.phase then self.posePhase = e.phase end
        if e.bossMove == "warn" then self.poseHold = true elseif e.bossMove == "big" then self.poseHold = nil end
    end
end

-- How solid the boss looks: a hidden one fades, and shows itself on its own
-- beats. While a round plays the screen keeps the state it started in.
function BossFightState:jVeilUpdate(dt)
    local f = self.fight
    if not self:jPlaying() or self.veil == nil then
        self.veil = f.boss.hidden and (f:seen(0) and "found" or "lost") or "open"
    end
    local beat = self:jPlaying() and self.beats[1]
    local want = 1
    if self.veil ~= "open" and f.boss.hp > 0 and not (beat and beat.who == "boss") then
        want = self.veil == "found" and VEIL_FOUND or VEIL_LOST
    end
    local now = self.veilA or want
    local step = Theme.reduceMotion() and 1 or dt / VEIL_FADE
    self.veilA = now < want and math.min(want, now + step) or math.max(want, now - step)
end

function BossFightState:jUpdate(dt)
    self:jVeilUpdate(dt)
    self:jPoseUpdate(dt)
    if not self.beats or #self.beats == 0 then return end
    self.beatT = self.beatT + dt
    local beat = self.beats[1]
    local len = self:jBeatLen(beat)
    if self.beatT >= len * SWING.windup then self:jLand(beat) end
    if self.beatT >= len then self:jNext() end
end

-- The next beat
function BossFightState:jNext()
    if not self.beats then return end
    if self.beats[1] then self:jLand(self.beats[1]) end
    table.remove(self.beats, 1)
    if #self.beats > 0 then
        self:jBeginBeat()
    else
        self.beats, self.shown = nil, nil
    end
end

-- A key while the round plays: Escape skips the rest; any other key moves
-- past a dialog line, or past the plain beats to the next dialog line
function BossFightState:jKey(key)
    if key == "escape" then self:jSkip(); return end
    if isSay(self.beats[1]) then self:jNext(); return end
    self:jNext()
    while self.beats and not isSay(self.beats[1]) do self:jNext() end
end

function BossFightState:jSaying()
    return self:jPlaying() and isSay(self.beats[1])
end

function BossFightState:jPlaying()
    return self.beats ~= nil and #self.beats > 0
end

-- Esc or a click while the round plays: show the rest at once
function BossFightState:jSkip()
    if not self:jPlaying() then return end
    for _, beat in ipairs(self.beats) do
        if not beat.landed then self:react(beat.events) end
    end
    self.beats, self.shown = nil, nil
end

------------------------------------------------------------------------
-- Positions for numbers and flashes

-- How a champion's strike looks (data/heroes.lua)
function BossFightState:jLook(i)
    return Heroes.get(self.fight.party[i].heroId).strike or "slash"
end

function BossFightState:jMemberFeet(i)
    local f = FEET[math.min(i, #FEET)]
    local beat = self.beats and self.beats[1]
    local step = 0
    if beat and beat.who == i and not Theme.reduceMotion() then
        -- a blade's swing carries further than the plain step forward; a
        -- tower that fires stands and kicks
        local act = self:jSwing(beat)
        local far = act == "fire" and 0 or act == "attack" and MELEE[self:jLook(beat.who)] and 64 or 28
        step = -far * math.sin(math.pi * math.min(1, self.beatT / BEAT))
    end
    return f[1] + step, f[2]
end

function BossFightState:jMemberPos(i)
    local x, y = self:jMemberFeet(i)
    return x, y - FIG_H * 0.6
end

function BossFightState:jBossPos()
    return BOSS.x + BOSS.w / 2, BOSS.y + 90
end

function BossFightState:jAddRect(i)
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    return { x = 530 + col * 74 - row * 30, y = 282 + row * 96, w = 64, h = 96 }
end

------------------------------------------------------------------------
-- Boss poses (owner, 2026-12-18): a boss with poses in data/bosses.lua
-- shows the one that fits the beat, crossfading between them

-- The pose set for the phase shown: the last set at or below it
function BossFightState:jPoseSet()
    local poses = self.fight:bossDef().poses
    if not poses then return nil end
    local phase = self:jPlaying() and self.posePhase or self.fight.boss.phase
    return poses[math.min(phase or 1, #poses)]
end

-- The pose's key: down, the boss's move on its beat, mend, hurt, then the
-- warning held until the big move lands, else rest
function BossFightState:jPoseKey()
    local b = self.fight.boss
    local hp = self.shown and self.shown.boss or b.hp
    if hp <= 0 then return "down" end
    local beat = self:jPlaying() and self.beats[1]
    if beat and not isSay(beat) then
        if beat.mend then return "mend" end
        for _, e in ipairs(beat.events) do
            if e.kind == "devour" then return "devour" end
            if e.kind == "phase" and e.phase == 3 then return "mend" end
        end
        if beat.who == "boss" then
            local m = beat.events[1].bossMove
            -- the big move has its own pose where the boss has one
            if m == "big" and (self:jPoseSet() or {}).big then return "big" end
            if m == "hit" or m == "double" or m == "big" or m == "echo" then return "slam" end
            if m == "warn" then return "warn" end
            if m == "raise" then return "raise" end
        end
    end
    if (self.poseFlash or 0) > 0 then return "hurt" end
    local hold
    if self:jPlaying() then hold = self.poseHold else hold = b.telegraph ~= nil end
    return hold and "warn" or "rest"
end

function BossFightState:jPoseUpdate(dt)
    if not self.fight:bossDef().poses then return end
    if not self:jPlaying() then
        self.posePhase, self.poseHold = self.fight.boss.phase, self.fight.boss.telegraph ~= nil or nil
    end
    self.poseFlash = math.max(0, (self.poseFlash or 0) - dt)
    local set = self:jPoseSet()
    local path = set[self:jPoseKey()] or set.rest
    if path ~= self.poseCur then
        self.posePrev, self.poseCur, self.poseFade = self.poseCur, path, 0
    end
    self.poseFade = Theme.reduceMotion() and 1 or math.min(1, (self.poseFade or 1) + dt / POSE_FADE)
    if self.poseFade >= 1 then self.posePrev = nil end
end

------------------------------------------------------------------------
-- Drawing

function BossFightState:jDrawBoss()
    local img = self.bossImg
    local bs = self.fight.boss
    local posed = self.fight:bossDef().poses ~= nil
    if posed then
        if not self.poseCur then self:jPoseUpdate(0) end
        img = Theme.image(self.poseCur) or img
    end
    if img then
        local s = math.min(BOSS.w / img:getWidth(), BOSS.h / img:getHeight())
        local w, h = img:getWidth() * s, img:getHeight() * s
        local lunge = 0
        local beat = self.beats and self.beats[1]
        if beat and beat.who == "boss" and not Theme.reduceMotion() then
            lunge = 30 * math.sin(math.pi * math.min(1, self.beatT / BEAT))
        end
        local bob = Theme.reduceMotion() and 0 or math.sin(self.t * 1.6) * 3
        local x, y = BOSS.x + (BOSS.w - w) / 2 + lunge, BOSS.y + BOSS.h - h + bob
        local veil = self.veilA or 1
        love.graphics.setColor(0, 0, 0, 0.35 * veil)
        -- the poses stand on a painted patch of ground: on a scene the shadow
        -- lies under it, not below it
        love.graphics.ellipse("fill", BOSS.x + BOSS.w / 2 + lunge, BOSS.y + BOSS.h - ((self.scene and posed) and 16 or 4), w * 0.42, 16)
        local hp = self.shown and self.shown.boss or bs.hp
        -- a posed boss shows its fall as the down pose, at full strength
        local r, g, bl, alpha = 1, 1, 1, veil
        if hp <= 0 and not posed then alpha = 0.35
        elseif hp > 0 and self.flash.boss > 0 then r, g, bl = 1, 0.55, 0.5 end
        -- mirrored: the boss faces the party on the right
        local prev = posed and self.posePrev and Theme.image(self.posePrev)
        local f = posed and (self.poseFade or 1) or 1
        if prev then
            -- halfway through both poses are solid, so no scene shows through
            love.graphics.setColor(r, g, bl, alpha * math.min(1, 2 * (1 - f)))
            love.graphics.draw(prev, x + w, y, 0, -s, s)
        end
        love.graphics.setColor(r, g, bl, alpha * (prev and math.min(1, 2 * f) or 1))
        love.graphics.draw(img, x + w, y, 0, -s, s)
    end
    for i, a in ipairs(self.fight.adds) do
        if a.hp > 0 then
            local r = self:jAddRect(i)
            local art = self.addArt[a.id] or {}
            if art.img then
                local iw, ih = art.img:getWidth(), art.img:getHeight()
                if art.size then iw, ih = art.size[1], art.size[2] end
                -- by height: sheet frames are wider than the figures in them
                local s = art.size and (r.h / ih) or math.min(r.w / iw, r.h / ih)
                local w, h = iw * s, ih * s
                local al = 1
                if self.def.adds[a.id].hidden then al = self.fight:seen(i) and ADD_FOUND or ADD_LOST end
                love.graphics.setColor(0, 0, 0, 0.3 * al)
                love.graphics.ellipse("fill", r.x + r.w / 2, r.y + r.h - 3, math.min(w, r.w) * 0.32, 6)
                if (self.flash.adds[i] or 0) > 0 then love.graphics.setColor(1, 0.55, 0.5, al)
                else love.graphics.setColor(1, 1, 1, al) end
                if art.quad then
                    love.graphics.draw(art.img, art.quad, r.x + (r.w + w) / 2, r.y + r.h - h, 0, -s, s)
                else
                    love.graphics.draw(art.img, r.x + (r.w + w) / 2, r.y + r.h - h, 0, -s, s)
                end
            end
        end
    end
end

function BossFightState:jDrawParty()
    local f = self.fight
    local Hero = require 'systems.hero'
    local order = {}
    for i in ipairs(f.party) do order[#order + 1] = i end
    for _, i in ipairs(order) do
        local m = f.party[i]
        local x, y = self:jMemberFeet(i)
        local active = (self.mode == "menu" or self.mode == "target" or self.mode == "item") and self.actor == i
            and not self:jPlaying()
        love.graphics.setColor(0, 0, 0, 0.35)
        if m.down and m.kind == "hero" then  -- lying to the right of its feet
            love.graphics.ellipse("fill", x + FIG_H * 0.5, y + 6, FIG_H * 0.46, 9)
        else
            love.graphics.ellipse("fill", x, y - 2, 34, 9)
        end
        local alpha = m.down and 0.35 or 1
        local fl = self.flash.members[i] or 0
        local tint = fl > 0 and { 1, 0.5, 0.45, alpha } or { 1, 1, 1, alpha }
        local drawn = false
        if m.kind == "hero" then
            local sheet = Hero.sheet(m.heroId, true) or Hero.sheet(m.heroId)
            if sheet then
                local meta = sheet.meta
                local s = FIG_H / (meta.figureH or meta.frameH)
                -- standing: the walk cycle's middle frame, a slight breath;
                -- the walk cycle only while stepping forward
                local beat = self.beats and self.beats[1]
                local stepping = beat and beat.who == i and not Theme.reduceMotion()
                local col = math.min(meta.cols, 2)
                if stepping then col = (math.floor(self.beatT * 8) % meta.cols) + 1 end
                local breath = (m.down or Theme.reduceMotion()) and 1 or (1 + 0.012 * math.sin(self.t * 2 + i))
                love.graphics.setColor(tint)
                local q = sheet.quads[math.min(3, meta.rows)][col]   -- facing left: row 3 of a map sheet
                local act = beat and beat.who == i and not m.down and self:jSwing(beat)
                local p = act and self.beatT / self:jBeatLen(beat)
                if act and p < SWING.follow then
                    sheet = Hero.attackSheet(m.heroId, true)
                    meta = sheet.meta
                    s = FIG_H / meta.figureH
                    q = sheet.quads[act == "attack" and 1 or 2][p < SWING.windup and 1 or p < SWING.strike and 2 or 3]
                end
                love.graphics.draw(sheet.image, q, x, y, m.down and math.pi / 2 or 0, s, s * breath, meta.footX, meta.footY)
                drawn = true
            end
        else
            local img = m.sprite and Theme.image(m.sprite)
            if img then
                local s = (FIG_H * 0.9) / img:getHeight()
                love.graphics.setColor(tint)
                local beat = self.beats and self.beats[1]
                local fire = beat and beat.who == i and self:jSwing(beat) == "fire"
                local t = fire and self.beatT / FIRE_KICK or 1
                local kick = t < 1 and Tower.kick(m.type, math.pi, t, 3)
                local w, h = img:getDimensions()
                if kick then
                    love.graphics.draw(img, x, y, 0, s, s * kick.squash, w / 2, h, -kick.lean / (s * h), 0)
                else
                    love.graphics.draw(img, x - w * s / 2, y - h * s, 0, s, s)
                end
                if t < 1 then
                    local mouth = Tower.MOUTHS[m.type]
                    require('systems.battle_fx').muzzle(mouth.kind, x + (kick and kick.lean or 0), y - h * s * (1 - mouth.mouth),
                        34, math.pi, t, mouth.color)
                end
                drawn = true
            end
        end
        if not drawn then
            -- no walk sheet yet: the token with the champion's initial
            local c = m.kind == "hero" and (Heroes.get(m.heroId).color or WHITE) or WHITE
            love.graphics.setColor(0.1, 0.07, 0.05, alpha)
            love.graphics.circle("fill", x, y - 40, 30, 32)
            love.graphics.setColor(c[1], c[2], c[3], alpha)
            love.graphics.circle("line", x, y - 40, 30, 32)
            local font = Theme.font("caps", 30)
            Theme.print((m.name or "?"):sub(1, 1), x, y - 40 - font:getHeight() / 2, font, "center")
        end
        if m.guard and not m.down then
            love.graphics.setColor(0.6, 0.8, 1, 0.35 + 0.15 * math.sin(self.t * 4))
            love.graphics.setLineWidth(3)
            love.graphics.ellipse("line", x, y - FIG_H * 0.45, 44, FIG_H * 0.55)
            love.graphics.setLineWidth(1)
        end
        if active then pointer(x - 70, y - FIG_H * 0.62, self.t) end
    end
end

-- An ability that is only for the foe (a curse, a slow, a snare, a burn)
local ON_FOES = { slow = true, stun = true, burn = true, hex = true, mark = true, snare = true, nova = true,
    smite = true, strike = true, reveal = true }
function BossFightState:jCurses(m, slot)
    local ab = Heroes.get(m.heroId).abilities[slot or 0]
    for _, e in ipairs(ab and ab.effects or {}) do
        if not ON_FOES[e.kind] then return false end
    end
    return ab ~= nil
end

-- The hit of a champion with an attack sheet: the strike of the champion's
-- weapon on each foe an Attack hit, the faction's magic on each foe an
-- ability hit, or on the party when the ability hits nobody. A tower's shot
-- flies before it lands.
function BossFightState:jDrawStrike()
    local beat = self:jPlaying() and self.beats[1]
    local act = beat and self:jSwing(beat)
    if not act then return end
    local Fx = require 'systems.battle_fx'
    local m = self.fight.party[beat.who]
    local lands = self:jBeatLen(beat) * SWING.windup
    local x1, y1 = self:jMemberFeet(beat.who)
    local t, look, c
    if act == "fire" then
        local mouth = Tower.MOUTHS[m.type]
        look = mouth.fx
        t = self.beatT < lands and Fx.FLY * self.beatT / lands or Fx.FLY + (1 - Fx.FLY) * (self.beatT - lands) / STRIKE_FX
        y1 = y1 - FIG_H * 0.9 * (1 - mouth.mouth)
    else
        look, c = self:jLook(beat.who), Heroes.get(m.heroId).color or Theme.colors.goldLight
        t = (self.beatT - lands) / STRIKE_FX
        local meta = require('systems.hero').attackSheet(m.heroId, true).meta
        x1, y1 = x1 + meta.tips[1][1] * FIG_H / meta.figureH, y1 + meta.tips[1][2] * FIG_H / meta.figureH
    end
    if t < 0 or t >= 1 then return end
    local faction = m.heroId and Heroes.get(m.heroId).faction
    local seen = {}
    for _, e in ipairs(beat.events) do
        local k = e.kind == "hurt" and (e.target or 0)
        if k and not seen[k] then
            seen[k] = true
            local x, y, foot, size = BOSS.x + BOSS.w / 2, BOSS.y + BOSS.h * 0.52, BOSS.y + BOSS.h - 6, 92
            if k ~= 0 then
                local r = self:jAddRect(k)
                x, y, foot, size = r.x + r.w / 2, r.y + r.h * 0.5, r.y + r.h, 40
            end
            if act == "fire" then self:jDrawShot(look, x1, y1, x, y, size, t, k)
            elseif act == "attack" and MELEE[look] then Fx.strike(look, x + size, y, x, y, size, t, c, k)
            elseif act ~= "ability" then Fx.strike(look, x1, y1, x, y, size, t, c, k)
            else
                Fx.cast(faction, x, foot, size * 1.5, faction == "radiant" and foot or size * 3.2, t, c)
                Fx.impact(x, y, size * 0.8, t, c, k)
            end
        end
    end
    if not next(seen) and act == "ability" and self:jCurses(m, beat.events[1].slot) then
        Fx.cast(faction, BOSS.x + BOSS.w / 2, BOSS.y + BOSS.h - 6, 138, faction == "radiant" and BOSS.y + BOSS.h or 294, t, c)
    elseif not next(seen) and act == "ability" then
        for j, p in ipairs(self.fight.party) do
            if not p.down then
                local x, y = self:jMemberFeet(j)
                Fx.cast(faction, x, y, 90, FIG_H * 1.25, t, c)
            end
        end
    end
end

-- A tower's shot across the field, larger than on the map, then its burst
function BossFightState:jDrawShot(kind, x1, y1, x2, y2, size, t, seed)
    local Shots, FLY = require('systems.shots'), require('systems.battle_fx').FLY
    local dx, dy = x2 - x1, y2 - y1
    if t >= FLY then
        return Shots.hit(kind, x2, y2, math.atan2(dy, dx), (t - FLY) / (1 - FLY), size / 26, seed)
    end
    local reach = math.sqrt(dx * dx + dy * dy)
    local function at(f) return { x1 + dx * f, y1 + dy * f - Shots.lob(kind, reach, f) * 0.6 } end
    local f, points = Theme.reduceMotion() and 1 or t / FLY, {}
    for i = 0, Shots.tail(kind) - 1 do
        if f - i * 0.03 >= 0 then points[#points + 1] = at(f - i * 0.03) end
    end
    local here, ahead = at(f), at(f + 0.01)
    if f == 1 then ahead = { x2 + dx, y2 + dy } end
    Shots.drawTrail(kind, points, self.beatT, 2.6)
    Shots.draw(kind, here[1], here[2], math.atan2(ahead[2] - here[2], ahead[1] - here[1]), self.beatT, 2.6)
end

-- Ossian's thralls: the skeleton foe's figure, pale green, in front of the
-- party (each takes one boss hit)
local THRALLS = { { 846, 300 }, { 900, 392 }, { 790, 352 }, { 850, 446 } }
function BossFightState:jDrawThralls()
    local shown = self.shown and self.shown.thralls
    local n = shown or self.fight.thralls or 0
    if n <= 0 then return end
    local Fx = require 'systems.battle_fx'
    for k = 1, math.min(n, #THRALLS) do
        local x, y = THRALLS[k][1], THRALLS[k][2]
        love.graphics.setColor(0.45, 0.95, 0.6, 0.2)
        love.graphics.ellipse("fill", x, y, 30, 9)
        Fx.drawEnemy({ type = "skeleton", x = x, y = y, direction = "left", animTime = 0, health = 1, maxHealth = 1,
            width = 40, height = 40 }, { bare = true, alpha = 0.82, scale = 2.1, frame = 1, oy = -12 })
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function BossFightState:jDrawHelp()
    window(HELP.x, HELP.y, HELP.w, HELP.h)
    local f = self.fight
    local line, color = nil, WHITE
    local beat = self.beats and self.beats[1]
    if beat then
        local parts = {}
        for _, e in ipairs(beat.events) do
            if e.text and e.kind ~= "order" then parts[#parts + 1] = e.text end
        end
        line = parts[1]
        if #parts > 1 then line = line .. "  ·  " .. parts[#parts] end
        for _, e in ipairs(beat.events) do
            if e.kind == "warn" or e.kind == "struck" or e.kind == "burning" or e.kind == "down" then color = { 1, 0.78, 0.7, 1 } end
            if e.kind == "say" then color = e.narration and Theme.colors.goldPale or WHITE end
        end
    else
        local cur = (self.mode ~= "pause" and self.mode ~= "over") and self.focus:current()
        local who = f.party[self.actor or 1]
        if self.mode == "setup" then
            line = (cur and cur.text) or (self.setupStep == "partner" and "Choose a partner" or "Choose a tower")
        elseif self.mode == "target" then line = "Choose a foe"
        elseif self.mode == "item" then
            line = cur and cur.item and (cur.item.name .. ": " .. (cur.item.ok and cur.item.text or (cur.item.reason or ""))) or "Choose a supply"
        elseif cur and cur.opt then
            line = cur.opt.label .. ": " .. ((cur.opt.ok and cur.opt.text) or cur.opt.reason or cur.opt.text or "")
        elseif cur and cur.back then
            line = "Back to " .. ((f.party[self:prevActor(self.actor) or 1] or {}).name or "")
        elseif self.log[#self.log] then
            line = self.log[#self.log].text
        end
        local _ = who
    end
    if line then
        local font = Theme.font("body", 18)
        text(Theme.ellipsize(line, font, HELP.w - 40), HELP.x + HELP.w / 2, HELP.y + (HELP.h - font:getHeight()) / 2, font, color, "center")
    end
    if self:jSaying() then
        local small = Theme.font("body", 13)
        local str = "Enter: next  ·  Esc: skip"
        local hx, hy, hw = HELP.x + HELP.w - 16, HELP.y + HELP.h + 4, small:getWidth(str)
        if self.scene then  -- a painted sky is bright: the hint gets its own ground
            Theme.solid(hx - hw - 10, hy, hw + 20, small:getHeight() + 2, 9, { 0.05, 0.07, 0.18, 0.78 })
        end
        text(str, hx, hy, small, self.scene and WHITE or DIM, "right")
    end
end

-- Dialog lines fit the message window (tests)
BossFightState.jHelpWidth = function() return HELP.w - 40 end
BossFightState.jFoesWidth = function() return FOES.w - 40 end

-- The warned big move, over the battlefield
function BossFightState:jDrawWarning()
    local f = self.fight
    if f.result or self:jPlaying() then return end
    local move = self.def.moves[f:nextMove() or ""]
    if not move then return end
    local pulse = Theme.reduceMotion() and 1 or (0.75 + 0.25 * math.sin(self.t * 6))
    local bw, bh = 470, 34
    local bx, by = (Theme.DESIGN_W - bw) / 2, 66
    Theme.solid(bx, by, bw, bh, 17, { 0.45, 0.08, 0.06, 0.9 })
    Theme.outline(bx, by, bw, bh, 17, { 1, 0.5, 0.4, pulse }, 2)
    local font = Theme.font("capsSemi", 13)
    Theme.setColor(Theme.colors.textBright)
    Theme.printTracked((move.name .. " next turn · Guard halves it"):upper(), bx + bw / 2, by + (bh - font:getHeight()) / 2,
        font, 2, "center")
end

-- A hidden boss, under the warning: does a tower find it
function BossFightState:jHiddenText()
    local f = self.fight
    if f.result or self:jPlaying() or not f.boss.hidden then return nil end
    local by = f:detector()
    return by and ("Hidden · found by your " .. by) or "Hidden · no detecting tower stands", by ~= nil
end

-- What the boss would copy now, in a phase that echoes; nil elsewhere
function BossFightState:jEchoText()
    local f = self.fight
    local slot = f.lastAbility
    if not f:phaseDef().alone or not slot then return nil end
    return "Echoes: " .. f:heroDef().abilities[slot].name .. (f.boss.echoed == slot and " (twice as hard)" or "")
end

-- An open chest, in the same place: what it takes to win the ward back
function BossFightState:jChestText()
    local f, b = self.fight, self.fight.boss
    if f.result or self:jPlaying() then return nil end
    if b.chest then return "Chest open · " .. b.chest .. " damage frees " .. b.held.name, true end
    if b.cracked then return "Chest cracked · " .. self.def.moves[b.telegraph or "wardbreak"].name .. " hits half as hard", true end
    return nil
end

function BossFightState:jDrawHidden()
    local str, found = self:jHiddenText()
    if not str then str, found = self:jChestText() end
    if not str then return end
    local bw, bh = 470, 30
    local bx, by = (Theme.DESIGN_W - bw) / 2, 106
    Theme.solid(bx, by, bw, bh, 15, { 0.05, 0.07, 0.18, 0.85 })
    Theme.outline(bx, by, bw, bh, 15, found and { 1, 0.9, 0.6, 0.9 } or { 0.7, 0.85, 1, 0.8 }, 1.5)
    local font = Theme.font("capsSemi", 12)
    Theme.setColor(Theme.colors.textBright)
    Theme.printTracked(str:upper(), bx + bw / 2, by + (bh - font:getHeight()) / 2, font, 1.5, "center")
end

function BossFightState:jDrawFoes()
    local f, bs = self.fight, self.fight.boss
    window(FOES.x, FOES.y, FOES.w, FOES.h)
    local x, y = FOES.x + 20, FOES.y + 16
    local big = Theme.font("body", 19)
    text(self.def.name, x, y, big)
    local hp = self.shown and self.shown.boss or bs.hp
    local phases = #self.def.phases
    text("Phase " .. bs.phase .. "/" .. phases, FOES.x + FOES.w - 20, y + 2, Theme.font("body", 15), DIM, "right")
    thinBar(x, y + 30, FOES.w - 40, hp / bs.maxHp, { 0.86, 0.3, 0.26, 1 })
    for k = 2, phases do
        local mx = x + (FOES.w - 40) * self.def.phases[k].below
        love.graphics.setColor(1, 1, 1, 0.8)
        love.graphics.rectangle("fill", mx - 1, y + 27, 2, 12)
    end
    text(hp .. " / " .. bs.maxHp, FOES.x + FOES.w - 20, y + 40, Theme.font("body", 14), DIM, "right")
    -- what is on the boss
    local tags = {}
    local ph = f:phaseDef()
    if self.veil and self.veil ~= "open" then tags[#tags + 1] = "Hidden" end
    if f:wallUp() then tags[#tags + 1] = "Shield Wall" end
    if ph.chip then
        local heat = ph.heat and f:phaseHit() / (ph.hitMult or 1) or 1
        tags[#tags + 1] = ph.chip .. (heat > 1 and string.format(" x%.1f", heat) or "")
    end
    if bs.skip then tags[#tags + 1] = "Loses next turn" end
    if bs.hex then tags[#tags + 1] = "Hexed " .. bs.hex.turns end
    if bs.burn then tags[#tags + 1] = "Burning " .. bs.burn.turns end
    if bs.slow then tags[#tags + 1] = "Slowed " .. bs.slow.turns end
    if bs.weakened then tags[#tags + 1] = "Weakened" end
    if bs.rage then tags[#tags + 1] = "Stronger" end
    if bs.warded then tags[#tags + 1] = "Warded" end
    tags[#tags + 1] = "Speed " .. string.format("%.2f", f:bossSpeed())
    text(Theme.ellipsize(table.concat(tags, " · "), Theme.font("body", 14), FOES.w - 40), x, y + 40, Theme.font("body", 14), DIM)
    -- the adds, by kind
    local counts, names, unseen = {}, {}, {}
    for i, a in ipairs(f.adds) do
        if a.hp > 0 then
            if not f:seen(i) then unseen[a.name] = true end
            if not counts[a.name] then names[#names + 1] = a.name end
            counts[a.name] = (counts[a.name] or 0) + 1
        end
    end
    local yy = y + 72
    local echo = self:jEchoText()
    if echo then
        text(echo, x, yy, Theme.font("body", 15), WHITE)
        yy = yy + 24
    end
    if bs.held then
        text("Swallowed: " .. bs.held.name, x, yy, Theme.font("body", 15), WHITE)
        text("Volley -" .. math.floor(f:silenced() * 100 + 0.5) .. "%", FOES.x + FOES.w - 20, yy, Theme.font("body", 15), DIM, "right")
        yy = yy + 24
    end
    for _, n in ipairs(names) do
        text(n .. (unseen[n] and " (hidden)" or ""), x, yy, Theme.font("body", 17), unseen[n] and DIM or WHITE)
        text("x" .. counts[n], FOES.x + FOES.w - 20, yy, Theme.font("body", 17), WHITE, "right")
        yy = yy + 24
        if yy > FOES.y + FOES.h - 30 then break end
    end
end

function BossFightState:jDrawCommands()
    local f = self.fight
    window(CMDS.x, CMDS.y, CMDS.w, CMDS.h)
    local head
    if self.mode == "setup" then head = self.setupStep == "partner" and "Partner" or "Tower"
    elseif self.mode == "target" then head = "Target"
    elseif self.mode == "item" then head = "Items"
    else
        local m = f.party[self.actor or 1]
        head = m and m.name or ""
    end
    text(Theme.ellipsize(head, Theme.font("caps", 16), CMDS.w - 40), CMDS.x + 20, CMDS.y + 12, Theme.font("caps", 16), { 1, 0.9, 0.6, 1 })
    if self.mode == "pause" or self.mode == "over" or self:jPlaying() then return end
    local cur = self.focus:current()
    local font = Theme.font("body", 17)
    for _, it in ipairs(self.items or {}) do
        local label, right
        if it.opt then
            label = it.opt.label
            if (it.opt.kind == "ability" or it.opt.kind == "special") and not it.opt.ok then right = (it.opt.turns or 0) .. "T"
            elseif it.opt.key then right = it.opt.key end
        elseif it.tgt then label, right = it.tgt.name, tostring(it.tgt.hp)
        elseif it.item then label, right = it.item.name, tostring(it.item.stock)
        elseif it.back then label = "Back"
        else label = it.label or "" end
        local color = it.disabled and DIM or WHITE
        text(Theme.ellipsize(label, font, it.width - 34), it.x, it.y, font, color)
        if right then text(right, it.x + it.width, it.y + 2, Theme.font("body", 14), DIM, "right") end
        if cur == it then pointer(it.x - 24, it.y + 3, self.t) end
    end
end

function BossFightState:jDrawStatus()
    local f = self.fight
    window(STATUS.x, STATUS.y, STATUS.w, STATUS.h)
    local x0 = STATUS.x + 20
    local nameF, numF, smallF = Theme.font("body", 18), Theme.font("body", 17), Theme.font("body", 14)
    for i, m in ipairs(f.party) do
        local y = STATUS.y + 14 + (i - 1) * 36
        local hp = (self.shown and self.shown.members[i]) or m.hp
        local frac = hp / math.max(1, m.maxHp)
        local active = (self.mode == "menu" or self.mode == "target" or self.mode == "item") and self.actor == i
            and not self:jPlaying()
        if active then
            love.graphics.setColor(1, 1, 1, 0.1)
            love.graphics.rectangle("fill", STATUS.x + 10, y - 4, STATUS.w - 20, 32, 5, 5)
        end
        text(Theme.ellipsize(m.name, nameF, 190), x0, y, nameF, m.down and DIM or WHITE)
        local tag
        if m.down then tag = m.kind == "tower" and "Destroyed" or "Down"
        elseif not self:commands(i) then tag = "Auto"
        elseif self.choices and self.choices[i] then
            local a = self.choices[i]
            tag = a.kind
            for _, o in ipairs(f:options(i)) do
                if o.kind == a.kind and (o.slot == nil or o.slot == a.slot) then tag = o.label end
            end
        elseif m.guard then tag = "Guard"
        elseif m.drained and not self:jPlaying() then tag = "Drained"
        elseif f.exposed and not self:jPlaying() then tag = "Exposed"
        elseif f.chill and not self:jPlaying() then tag = "Chilled"
        end
        if tag then text(Theme.ellipsize(tag, smallF, 120), x0 + 200, y + 3, smallF, DIM) end
        text(hp .. "/" .. m.maxHp, x0 + 450, y, numF, hpColor(frac), "right")
        thinBar(x0 + 466, y + 9, 112, frac, { 0.45, 0.85, 0.55, 1 })
    end
    -- shared: the shield and the LIMIT gauge
    local y = STATUS.y + STATUS.h - 52
    love.graphics.setColor(0.7, 0.76, 0.95, 0.35)
    love.graphics.rectangle("fill", STATUS.x + 14, y - 8, STATUS.w - 28, 1)
    local shown = self.shown and self.shown.shield or f.shield
    local shieldMax = math.max(f.shield, f.lives * BossFight.SHIELD_PER_LIFE, 1)
    text("Shield", x0, y, smallF, DIM)
    local th = (self.shown and self.shown.thralls) or f.thralls or 0
    if th > 0 then text(th .. (th == 1 and " thrall" or " thralls"), x0 + 60, y, smallF, { 0.6, 1, 0.7, 1 }) end
    text(tostring(shown), x0 + 200, y, smallF, WHITE, "right")
    thinBar(x0, y + 22, 200, shown / shieldMax, { 0.45, 0.7, 1, 1 })
    local n = #f.towers
    local ready = f:limitReady()
    local lx = x0 + 240
    text("LIMIT", lx, y, smallF, ready and { 1, 0.9, 0.5, 1 } or DIM)
    text(n == 0 and "no other tower" or (ready and "Volley ready" or (math.floor(f.gauge * 100 + 0.5) .. "%")),
        lx + 338, y, smallF, ready and { 1, 0.9, 0.5, 1 } or WHITE, "right")
    local pulse = (ready and not Theme.reduceMotion()) and (0.75 + 0.25 * math.sin(self.t * 7)) or 1
    thinBar(lx, y + 22, 338, n == 0 and 0 or f.gauge, { 1, 0.82 * pulse, 0.35, 1 })
end

function BossFightState:jDraw()
    -- without a painted scene: the map plate dimmed further, a darker floor
    if not self.scene then
        local b = Theme.designBounds()
        love.graphics.setColor(0.02, 0.02, 0.05, 0.45)
        love.graphics.rectangle("fill", b.left, b.top, b.right - b.left, b.bottom - b.top)
        for k = 0, 11 do
            love.graphics.setColor(0, 0, 0, 0.04 * k)
            love.graphics.rectangle("fill", b.left, 260 + k * 20, b.right - b.left, 20)
        end
    end
    self:jDrawBoss()
    self:jDrawThralls()
    self:jDrawParty()
    self:jDrawStrike()
    self:jDrawWarning()
    self:jDrawHidden()
    self:jDrawHelp()
    self:jDrawFoes()
    self:jDrawCommands()
    self:jDrawStatus()
    self:drawPopups()
end

end
