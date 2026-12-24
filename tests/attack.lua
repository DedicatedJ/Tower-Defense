-- Attack animations: the sheets, the map's swing, the boss fight's swing and
-- cast (docs/DESIGN.md section 4). They change what is drawn, never a number.
return function(T)
    local check = T.check
    local Hero = require 'systems.hero'
    local Heroes = require 'data.heroes'
    local Prefs = require 'systems.prefs'
    local Selection = require 'utils.selection'
    local Party = require 'systems.party'
    local BossFightState = require 'states.boss_fight'

    local canvas = love.graphics.newCanvas(1280, 720)
    local function draws(state)
        love.graphics.setCanvas({ canvas, stencil = true })
        local ok, err = pcall(state.draw, state)
        love.graphics.reset()
        return ok, tostring(err)
    end

    -- Sheets
    check(Hero.attackSheet("galahad") and Hero.attackSheet("galahad", true), "Galahad has both attack sheets")
    for _, faction in ipairs({ "radiant", "shadow", "twilight" }) do
        for _, h in ipairs(Heroes.forFaction(faction)) do
            for _, large in ipairs({ false, true }) do
                local a, w = Hero.attackSheet(h.id, large), Hero.sheet(h.id, large)
                if a then
                    local rows = large and 2 or 4
                    check(a.meta.cols == 3 and a.meta.rows == rows and a.meta.figureH == w.meta.figureH,
                        h.id .. (large and " fight" or " map") .. " attack sheet: 3 by " .. rows .. ", scaled as the walk sheet")
                    local iw, ih = a.image:getDimensions()
                    check(iw == a.meta.frameW * 3 and ih == a.meta.frameH * rows, "  its frames fill the picture")
                end
            end
        end
    end

    -- Map: a foe beside a standing champion for a few seconds
    local function battle()
        local g = require('states.game').new()
        g:setup(Selection.resolveFaction("radiant"), "galahad", "sunlit_meadows")
        g.waveEnemies = { "orc" }; g:spawnEnemy()
        local foe = g.enemies[1]
        foe.x, foe.y, foe.health, foe.maxHealth = g.hero.x + 50, g.hero.y, 9999, 9999
        return g, foe
    end
    local function strikes(seconds)
        local g, foe = battle()
        local at, frames, before = {}, {}, foe.health
        for k = 1, seconds * 60 do
            g.hero:update(1 / 60)
            if foe.health < before then at[#at + 1] = k; before = foe.health end
            frames[k] = g.hero:swingFrame() or 0
        end
        return at, frames, foe.health, g
    end
    local at, frames, left, g = strikes(4)
    check(#at >= 4, "he strikes " .. #at .. " times in 4 seconds")
    local good = true
    for i = 2, #at do
        if frames[at[i] - 1] ~= 1 or frames[at[i]] ~= 2 or frames[at[i] + 15] ~= 3 then good = false end
    end
    check(good, "each strike: wind up before it, the blow as it lands, then the follow through")
    check(frames[at[2] + 24] == 0 or frames[at[2] + 22] == 0, "he stands again between strikes")
    check(g.hero.dir == "right", "he faces the foe")
    check(draws(g), "the swing draws on the map")

    local real = Hero.attackSheet
    Hero.attackSheet = function() return nil end
    local at2, frames2, left2 = strikes(4)
    Hero.attackSheet = real
    check(#at2 == #at and at2[#at2] == at[#at] and left2 == left, "same strikes, same moments, same damage as without a sheet")
    local still = true
    for _, f in ipairs(frames2) do if f ~= 0 then still = false end end
    check(still, "without a sheet nothing swings")

    local m = battle()
    m.hero.swingT = 0
    m.hero:moveTo(m.hero.x - 60, m.hero.y)
    for _ = 1, 3 do m.hero:update(1 / 60) end
    check(m.hero:isMoving() and not m.hero:swingFrame(), "walking off ends the swing")
    m.hero.tx, m.hero.route = nil, nil
    check(m.hero:cast(1) and m.hero:swingFrame() == 2, "a cast shows the swing too")

    -- Boss fight
    local guardian = { type = "holy_guardian", name = "Holy Guardian", kind = "magic", dps = 20, rank = 1,
        sprite = "sprites/towers/holy_guardian.png" }
    local function fight(lead)
        local towers = {}
        for i = 1, 12 do towers[i] = guardian end
        local s = BossFightState.new(nil, { boss = "grimtusk", hero = lead, partner = Party.default(lead),
            level = 5, lives = 15, towers = towers, towerPick = 1, faction = "radiant" })
        s:enter(); s:update(0.1); s:jSkip(); s.popups = {}
        return s
    end
    local function act(s, action)
        local before = { members = {}, boss = s.fight.boss.hp, shield = s.fight.shield, thralls = 0 }
        for i, p in ipairs(s.fight.party) do before.members[i] = p.hp end
        local ev = {}
        s.fight:championTurn(action, ev, 1)
        s:jStartPlayback(ev, before)
        return ev, before
    end
    local s = fight("galahad")
    local ev = act(s, { kind = "attack", target = 0 })
    check(ev[1].act == "attack" and s:jSwing(s.beats[1]) == "attack", "the fight tells the screen it was an attack")
    local full = s.fight.boss.maxHp
    check(#s.popups == 0 and s.shown.boss == full, "winding up: no number yet, the bar still full")
    check(draws(s), "the wind up draws")
    for _ = 1, 15 do s:update(1 / 60) end
    check(#s.popups == 1 and s.shown.boss == s.fight.boss.hp, "the number and the bar change as the blow lands")
    check(draws(s), "the slash draws")
    for _ = 1, 40 do s:update(1 / 60) end
    check(not s:jPlaying() and #s.popups <= 1, "the beat ends, and the hit counted once")

    for slot = 1, 3 do
        s = fight("galahad")
        act(s, { kind = "ability", slot = slot })
        check(s:jSwing(s.beats[1]) == "ability", "ability " .. slot .. " plays the cast")
        local ok, err = true, ""
        for _ = 1, 9 do
            s:update(1 / 15)
            local fine, why = draws(s)
            if not fine then ok, err = false, why end
        end
        check(ok, "  and draws from start to end " .. err)
    end

    s = fight("galahad")
    act(s, { kind = "attack", target = 0 })
    s:jSkip()
    check(#s.popups == 1, "skipping still shows the hit, once")
    s = fight("galahad")
    act(s, { kind = "attack", target = 0 })
    s:jNext()
    check(#s.popups == 1, "so does moving on a beat")

    s = fight("galahad")
    act(s, { kind = "guard" })
    check(not s:jSwing(s.beats[1]), "a guard is no swing")

    Hero.attackSheet = function() return nil end
    s = fight("galahad")
    act(s, { kind = "attack", target = 0 })
    check(#s.popups == 1 and draws(s), "without a sheet the hit lands at once, as before")
    Hero.attackSheet = real

    Prefs.set("reduceMotion", true)
    s = fight("galahad")
    act(s, { kind = "attack", target = 0 })
    local x0 = s:jMemberFeet(1)
    for _ = 1, 9 do s:update(1 / 60) end
    check(#s.popups == 1 and s:jMemberFeet(1) == x0 and draws(s), "reduced motion: the poses play, he does not move")
    Prefs.set("reduceMotion", false)
end
