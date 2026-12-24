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

    -- Every champion: both sheets, where the weapon ends, a known strike look
    local Fx = require 'systems.battle_fx'
    local Tower = require 'systems.tower'
    local FROM_AFAR = { bolt = true, arrow = true, toll = true }
    local LOOKS = { slash = true, thrust = true, bolt = true, arrow = true, toll = true }
    local everyone = {}
    for _, faction in ipairs({ "radiant", "shadow", "twilight" }) do
        for _, h in ipairs(Heroes.forFaction(faction)) do everyone[#everyone + 1] = h end
    end
    for _, h in ipairs(everyone) do
        local a, b = Hero.attackSheet(h.id), Hero.attackSheet(h.id, true)
        check(a and b and #a.meta.tips == 4 and #b.meta.tips == 2 and LOOKS[h.strike],
            h.id .. " has both sheets, weapon tips and a strike (" .. tostring(h.strike) .. ")")
        check(a.meta.tips[2][1] > 0 and a.meta.tips[3][1] < 0 and b.meta.tips[1][1] < 0,
            "  the weapon points where the figure faces")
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

    -- Each champion on the map: one strike effect per strike, of their own look
    for _, h in ipairs(everyone) do
        local w = require('states.game').new()
        w:setup(Selection.resolveFaction(h.faction), h.id, "sunlit_meadows")
        w.waveEnemies = { "orc" }; w:spawnEnemy()
        local e = w.enemies[1]
        e.x, e.y, e.health, e.maxHealth = w.hero.x + 50, w.hero.y, 9999, 9999
        w.hero.attackTimer = 0
        w.hero:update(1 / 60)
        local seen
        for _, v in ipairs(w.hero.vfx or {}) do if v.kind == "strike" then seen = v end end
        check(e.health < 9999 and seen and seen.look == h.strike and seen.x1 > w.hero.x and seen.x2 == e.x,
            h.id .. " strikes from the weapon's end to the foe")
        check(draws(w), "  and it draws")
    end

    -- Towers: the kick and flash change nothing but the picture
    if not Tower.initialized then Tower.init() end
    local function shoot(id)
        local w = battle()
        w.hero.x, w.hero.y = 100, 600
        w.enemies[1].x, w.enemies[1].y = 740, 400
        local t = Tower.create(id, 640, 390)
        w.towers = { t }
        local log, kicked = {}, false
        for k = 1, 90 do
            t:update(1 / 60, w)
            for i = #w.projectiles, 1, -1 do
                w.projectiles[i]:update(1 / 60, w)
                if w.projectiles[i].destroyed then table.remove(w.projectiles, i) end
            end
            if t.shotAge then kicked = true end
            log[k] = w.enemies[1].health
        end
        return log, kicked, t, w
    end
    for _, id in ipairs({ "archer_tower", "cannon_tower", "holy_guardian", "light_bringer", "magic_tower", "frost_tower",
        "soul_harvester", "void_walker", "crossbow_tower", "bombard_tower", "balance_keeper", "harmony_weaver" }) do
        local _, kicked, t = shoot(id)
        check(Tower.MOUTHS[id] and kicked, id .. " kicks when it fires")
        t.shotAge, t.shotAngle = 0.05, 0
        t:update(1, { enemies = {}, towers = {}, projectiles = {} })
        check(not t.shotAge, "  and settles")
    end
    local log1, _, _, w1 = shoot("cannon_tower")
    check(draws(w1), "a firing tower draws")
    local mouth = Tower.mouthHeight
    Tower.mouthHeight = function() return 0 end
    local log2 = shoot("cannon_tower")
    Tower.mouthHeight = mouth
    local equal = log1[90] < 9999 and log1[90] > 9500
    for k = 1, 90 do if log1[k] ~= log2[k] then equal = false end end
    check(equal, "shots hit at the same moments for the same damage wherever they are drawn from")
    local right, left3 = Tower.kick("cannon_tower", 0, 0.2), Tower.kick("cannon_tower", math.pi, 0.2)
    check(right.lean < 0 and left3.lean > 0, "a tower leans away from its shot")
    Prefs.set("reduceMotion", true)
    check(not Tower.kick("cannon_tower", 0, 0.2), "reduced motion: no kick")
    Prefs.set("reduceMotion", false)

    -- What they shoot: a look of its own for each tower, in flight and landing
    local Shots = require 'systems.shots'
    local taken = {}
    for _, set in ipairs({ "HUMAN", "ELF", "DWARF" }) do
        for id, def in pairs(Tower[set]) do
            local k = def.projectileType
            check(Shots.KINDS[k] and not taken[k] and Tower.MOUTHS[id].fx == k, id .. " shoots its own shot: " .. tostring(k))
            taken[k] = true
        end
    end
    for _, reduced in ipairs({ false, true }) do
        Prefs.set("reduceMotion", reduced)
        for k in pairs(Shots.KINDS) do
            local points = {}
            for i = 1, Shots.tail(k) do points[i] = { 300 - i * 5, 300 + i } end
            local ok, err = pcall(function()
                love.graphics.setCanvas({ canvas, stencil = true })
                for i = 0, 10 do
                    for _, smite in ipairs({ false, true }) do
                        Shots.drawTrail(k, points, i / 10, 1, smite)
                        Shots.draw(k, 300, 300, i, i / 10, 1, smite)
                        Shots.hit(k, 300, 300, i, i / 10, 1, i, smite)
                    end
                end
                Shots.drawTrail(k, { { 5, 5 }, { 5, 5 } }, 0, 1)
            end)
            local mode, width = love.graphics.getBlendMode(), love.graphics.getLineWidth()
            love.graphics.reset()
            check(ok and mode == "alpha" and width == 1, k .. (reduced and " (reduced motion)" or "") .. " draws and leaves no settings behind " .. tostring(err or ""))
        end
    end
    check(Shots.lob("bomb", 100, 0.5) == 0, "reduced motion: a bomb flies straight")
    Prefs.set("reduceMotion", false)
    check(Shots.lob("bomb", 100, 0.5) > 20 and Shots.lob("bomb", 100, 0) == 0 and Shots.lob("bomb", 100, 1) == 0,
        "a bomb is lobbed, and leaves and lands on its path")

    -- One burst for the foe a shot struck, a spark for those the splash caught
    local w2 = battle()
    w2.waveEnemies = { "orc" }; w2:spawnEnemy()
    w2.hero.x, w2.hero.y = 100, 600
    for i = 1, 2 do
        local e = w2.enemies[i]
        e.x, e.y, e.health, e.maxHealth, e.update = 720 + i * 14, 400, 9999, 9999, function() end
    end
    local bt = Tower.create("bombard_tower", 640, 390)
    w2.towers = { bt }
    bt.target = w2.enemies[1]; bt:attack(w2)
    local shot = w2.projectiles[1]
    w2:wrapProjectile(shot)
    for _ = 1, 90 do
        if shot.destroyed then break end
        shot:update(1 / 60, w2); Fx.trackTrail(shot)
        love.graphics.setCanvas({ canvas, stencil = true }); shot:draw(); love.graphics.reset()
    end
    check(shot.destroyed and #w2.fx.hits == 1 and w2.fx.hits[1].type == "bomb" and #w2.fx.sparks == 1,
        "a bomb bursts on the foe it hit and sparks on the one beside it")
    check(draws(w2), "  and it draws")
    w2.fx:update(1)
    check(#w2.fx.hits == 0, "  then it is gone")

    -- Boss fight
    local guardian = { type = "holy_guardian", name = "Holy Guardian", kind = "magic", dps = 20, rank = 1,
        sprite = "sprites/towers/holy_guardian.png" }
    local function fight(lead)
        local towers = {}
        for i = 1, 12 do towers[i] = guardian end
        local s = BossFightState.new(nil, { boss = "grimtusk", hero = lead, partner = Party.default(lead),
            level = 5, lives = 15, towers = towers, towerPick = 1, faction = Heroes.get(lead).faction })
        s:enter(); s:update(0.1); s:jSkip(); s.popups = {}
        return s
    end
    local function act(s, action, who)
        local before = { members = {}, boss = s.fight.boss.hp, shield = s.fight.shield, thralls = 0 }
        for i, p in ipairs(s.fight.party) do before.members[i] = p.hp end
        local ev = {}
        s.fight:championTurn(action, ev, who or 1)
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

    -- Every champion: melee steps in, the others shoot from where they stand;
    -- each ability draws, and a curse plays on the boss
    local cast, strike = Fx.cast, Fx.strike
    local casts, struck = {}, {}
    Fx.cast = function(...) casts[#casts + 1] = { ... }; return cast(...) end
    Fx.strike = function(...) struck[#struck + 1] = (...); return strike(...) end
    for _, h in ipairs(everyone) do
        s = fight(h.id)
        local home = s:jMemberFeet(1)
        act(s, { kind = "attack", target = 0 })
        struck = {}
        local nearest = home
        local ok, err = true, ""
        for _ = 1, 24 do
            s:update(1 / 40)
            nearest = math.min(nearest, (s:jMemberFeet(1)))
            local fine, why = draws(s)
            if not fine then ok, err = false, why end
        end
        check(ok and struck[1] == h.strike and #s.popups == 1, h.id .. " attacks with a " .. h.strike .. " " .. err)
        check((home - nearest > 40) == not FROM_AFAR[h.strike], "  and " .. (FROM_AFAR[h.strike] and "stays back" or "steps in"))
        for slot = 1, 3 do
            s = fight(h.id)
            local events = act(s, { kind = "ability", slot = slot })
            casts, ok, err = {}, true, ""
            for _ = 1, 10 do
                s:update(1 / 16)
                local fine, why = draws(s)
                if not fine then ok, err = false, why end
            end
            local hurt = false
            for _, e in ipairs(events) do if e.kind == "hurt" and e.act == "ability" then hurt = true end end
            check(ok and #casts > 0 and casts[1][1] == h.faction, "  ability " .. slot .. " casts " .. h.faction .. " magic " .. err)
            check((casts[1][2] < 640) == (hurt or s:jCurses(s.fight.party[1], slot)), "    on the right side of the field")
        end
    end

    -- A tower's shot: it flies first, then the number lands, once
    for _, id in ipairs({ "holy_guardian", "cannon_tower", "crossbow_tower" }) do
        guardian.type = id
        s = fight("galahad")
        act(s, { kind = "attack", target = 0 }, 3)
        struck = {}
        check(s:jSwing(s.beats[1]) == "fire" and #s.popups == 0, id .. " fires in the boss fight: the shot is in the air")
        local kind, flying, draw = nil, 0, Shots.draw
        Shots.draw = function(k, ...) kind, flying = k, flying + 1; return draw(k, ...) end
        s:update(0.05)
        check(draws(s) and flying == 1 and kind == Tower.MOUTHS[id].fx, "  its own shot flies (" .. tostring(kind) .. ")")
        Shots.draw = draw
        for _ = 1, 12 do s:update(1 / 60) end
        check(#s.popups == 1 and s.shown.boss == s.fight.boss.hp, "  and its number lands with it")
        for _ = 1, 40 do s:update(1 / 60) end
        check(not s:jPlaying() and #s.popups <= 1, "  once")
        s = fight("galahad")
        act(s, { kind = "attack", target = 0 }, 3)
        s:jSkip()
        check(#s.popups == 1, "  skipping still shows it")
    end
    guardian.type = "holy_guardian"
    Fx.cast, Fx.strike = cast, strike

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

    -- Foes: every type that strikes has a sheet, scaled as its walk sheet
    local Enemy = require 'systems.enemy'
    Enemy.init()
    local strikers = {}
    for id, t in pairs(Enemy.types) do
        if t.strike then strikers[#strikers + 1] = id end
        local a = Enemy.attackSheet(id)
        check((a ~= nil) == (t.strike ~= nil), id .. (t.strike and " strikes and has an attack sheet" or " never strikes: no attack sheet"))
        if a then
            local iw, ih = a.image:getDimensions()
            check(a.meta.cols == 3 and a.meta.rows == 4 and a.meta.figureH == Enemy.sheets[id].meta.figureH
                and iw == a.meta.frameW * 3 and ih == a.meta.frameH * 4, "  3 by 4, scaled as the walk sheet")
        end
    end
    table.sort(strikers)

    -- Held by a champion: wind up, the blow as it lands, the follow through;
    -- the same blows at the same moments with and without the sheets
    local function blows(id, seconds)
        local w = battle()
        w.waveEnemies = { id }; w:spawnEnemy()
        local e = w.enemies[#w.enemies]
        w.enemies = { e }
        e.x, e.y, e.health, e.maxHealth, e.hidden = w.hero.x + 14, w.hero.y, 9999, 9999, false
        local hits, frame, take = {}, {}, w.hero.takeHit
        w.hero.takeHit = function(_, dmg, kind) hits[#hits + 1] = { frame = #frame + 1, dmg = dmg, kind = kind } end
        for _ = 1, seconds * 60 do
            e:update(1 / 60, w)
            w.hero:update(1 / 60)
            frame[#frame + 1] = Enemy.swingFrame(e) or 0
        end
        w.hero.takeHit = take
        return hits, frame, e, w
    end
    for _, id in ipairs(strikers) do
        local hits, frame, e, w = blows(id, 5)
        local ok = #hits >= 2
        for i = 2, #hits do
            local n = hits[i].frame
            if frame[n - 1] ~= 1 or frame[n] ~= 2 then ok = false end
        end
        local follow = false
        for _, f in ipairs(frame) do if f == 3 then follow = true end end
        check(ok and follow, id .. ": " .. #hits .. " blows, each wound up, struck and followed through")
        check(draws(w), "  and it draws")
        local sheet = Enemy.attackSheet
        Enemy.attackSheet = function() return nil end
        local plain = blows(id, 5)
        Enemy.attackSheet = sheet
        local same = #plain == #hits
        for i = 1, #hits do
            if not plain[i] or plain[i].frame ~= hits[i].frame or plain[i].dmg ~= hits[i].dmg then same = false end
        end
        check(same and hits[1].dmg == e.strike.damage, "  the same blows as without a sheet")
        e.engagedBy = nil
        check(Enemy.swingFrame(e) == nil, "  let go, it swings no more")
        e.engagedBy = { held = {} }
        e.strikeTimer = 0
        check(Enemy.swingFrame(e) == nil, "  held by a thrall it does not strike back")
        e.engagedBy, e.sapping = nil, { left = 0.5 }
        check(Enemy.swingFrame(e) ~= nil, "  at work on a tower it swings")
    end
end
