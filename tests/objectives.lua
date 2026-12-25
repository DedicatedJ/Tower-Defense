-- objectives: the role bonus objectives (data/objectives.lua,
-- systems/objective.lua): their maps, the three tasks, the fourth star and
-- its crowns, mid-battle saves, and that they change nothing in the battle.
-- Run with: love . --test objectives
return function(T)
    local check = T.check
    local Save = require 'systems.save'
    local Selection = require 'utils.selection'
    local Objectives = require 'data.objectives'
    local Objective = require 'systems.objective'
    local Levels = require 'data.levels'
    local Waves = require 'data.waves'
    local Bosses = require 'data.bosses'
    local Enemy = require 'systems.enemy'
    local Treasury = require 'systems.treasury'
    local BattleSave = require 'systems.battle_save'
    local json = require 'utils.json'
    require('systems.prefs').set("autoCallWaves", false)
    Enemy.init()

    local function game(levelId, heroId, resume)
        local h = require('data.heroes').get(heroId)
        Save.setCurrentSlot(1)
        Save.updateFactionSelection(h.faction)
        Save.updateHeroSelection(heroId)
        local g = require('states.game').new()
        g:setup(Selection.resolveFaction(h.faction), heroId, levelId, nil, { resume = resume })
        return g
    end
    -- A foe of this type on road 1, `left` px before the keep
    local function foe(g, typeId, left)
        g.waveEnemies = { typeId }; g:spawnEnemy()
        local e = g.enemies[#g.enemies]
        e.distance = e.road:length() - left
        e:placeAt()
        e.health, e.maxHealth = 1e6, 1e6
        return e
    end

    -- The data: real maps without a boss, foes that come, roads long enough
    local kinds = {}
    for id, o in pairs(Objectives.list) do
        local l = Levels.get(id)
        check(l ~= nil and not Bosses.forLevel(id), id .. " is a battlefield without a boss")
        check(Objectives.ROLES[o.kind] and Objectives.text(id) ~= nil, "  a " .. o.kind .. " task, with its line")
        kinds[(l.faction == "world" and "world" or l.faction) .. " " .. o.kind] = true
        if o.wave then check(o.wave >= 1 and o.wave <= l.waves, "  its wave is one of the map's") end
        if o.kind == "mark" then
            local there = false
            for _, t in ipairs(Waves.types(id, o.wave)) do there = there or t == o.foe end
            check(there, "  the marked foe comes in its wave")
        end
    end
    for _, f in ipairs({ "radiant", "shadow", "twilight", "world" }) do
        check(kinds[f .. " ally"] and kinds[f .. " gate"] and (f ~= "world" or kinds[f .. " mark"]), f .. " maps have their tasks")
    end
    check(game("sunlit_meadows", "galahad").objective == nil, "a map without a task has none")

    local canvas = love.graphics.newCanvas(1280, 720)
    local function draws(g)
        love.graphics.setCanvas({ canvas, stencil = true })
        local ok, err = pcall(g.draw, g)
        love.graphics.reset()
        return ok, tostring(err)
    end

    -- Mark: one foe of the wave, tougher, slain or through
    local function marked()
        local g = game("world_drowned_streets", "galahad")
        g.wave = Objectives.get("world_drowned_streets").wave - 1
        g:startNextWave()
        local n, e = 0, nil
        while #g.waveEnemies > 0 do g:spawnEnemy() end
        for _, x in ipairs(g.enemies) do if x.marked then n, e = n + 1, x end end
        return g, e, n
    end
    local g, e, n = marked()
    check(n == 1 and e.type == "brood_mother", "one Brood Mother of the wave is marked")
    local plain
    for _, x in ipairs(g.enemies) do if x.type == e.type and not x.marked then plain = x end end
    check(math.abs(e.maxHealth / plain.maxHealth - g.objective.data.health) < 0.02, "with " .. g.objective.data.health .. " times the health of the others")
    check(draws(g), "it draws")
    e.health = 0; e.dead = true; g:enemyKilled(e)
    check(g.objective.state == "done" and g.objective:earned(true) and not g.objective:earned(false),
        "slain: earned with a victory, not with a defeat")
    g, e = marked()
    local lives = g.lives
    g:enemyLeaked(e)
    check(g.objective.state == "lost" and not g.objective:earned(true), "through to the keep: lost")
    check(lives - g.lives == e.damage and not g.isGameOver, "  and it costs only its usual lives")

    -- Gate: the champion's hold runs the clock, the towers' four times slower
    local function gate(heroId)
        local x = game("cinder_flats", heroId)
        x.wave, x.waveInProgress = 8, true
        x.objective:waveStarted()
        return x, x.objective
    end
    local o
    g, o = gate("galahad")
    g.wave = 7; o:update(1)
    check(o.clock == 0, "before its wave the clock stands")
    g.wave = 8; o:update(4)
    check(math.abs(o.clock - 4 * Objective.UNHELD) < 1e-6, "a clean wave runs it slowly")
    g.hero.x, g.hero.y = o.x, o.y
    e = foe(g, "husk", o.left + 8)
    e.x, e.y = o.x + 8, o.y
    g.hero:update(1 / 60)
    check(e.engagedBy == g.hero, "the champion holds a foe at the gate")
    local was = o.clock
    o:update(2)
    check(math.abs(o.clock - was - 2) < 1e-6, "  and the clock runs at full speed")
    check(draws(g), "it draws")
    e.engagedBy = nil
    e.distance = e.road:length() - (o.left - Objective.GATE_REACH - 5)
    was = o.clock
    o:update(2); o:update(2)
    check(o.clock == was and o.breached, "a foe past the gate stops the slow clock for the wave, and it never runs back")
    local bird = foe(g, "banshee", 100)
    o:waveStarted(); e.dead = true
    o:update(1)
    check(o.clock > was and not bird.pastGate, "the next wave starts clean; flyers do not count")
    o:update(1000)
    check(o.state == "done" and o.clock == o.data.seconds and o:earned(true), "at " .. o.data.seconds .. " s the gate held")

    -- Ally: struck in passing, spared by a hold, mended and tended
    g = game("crystal_spires", "galahad"); o = g.objective
    g.hero.x, g.hero.y = -1000, -1000
    e = foe(g, "zombie", o.left)
    local speed, at = e.speed, e.distance
    for _ = 1, 36 do e:update(1 / 60); o:update(1 / 60) end -- its first blow falls at 0.5 s
    check(e.atAlly and o.health < o.maxHealth, "a foe beside the wardkeeper strikes them")
    check(e.distance > at and e.speed == speed, "  without stopping")
    check(Enemy.swingFrame(e) ~= nil and draws(g), "  and its blow draws")
    was = o.health
    e.engagedBy = g.hero
    for _ = 1, 240 do o:update(1 / 60) end
    check(o.health == was, "a held foe leaves them be")
    e.dead = true
    check(g.hero:blocked(3) == nil or not g.hero.data.abilities[3].effects[1].lives, "a mend may be cast for them")
    g = game("crystal_spires", "celestia"); o = g.objective
    o.health = 100
    g.lives = g.maxLives
    check(select(3, g.hero:reach(g.hero:abilities()[3])) == true and g.hero:cast(3), "Light's Blessing works at full lives when they are hurt")
    check(math.abs(o.health - 100 - 3 * g.hero.stats.heal * Objective.MEND * o.maxHealth) < 0.01, "  and heals them")
    g.hero.x, g.hero.y = o.x + 20, o.y
    was = o.health
    o:update(1)
    check(math.abs(o.health - was - Objective.TEND * g.hero.stats.heal * o.maxHealth) < 0.01, "a Healer standing near tends them")
    g.hero.x = o.x + 500
    was = o.health
    o:update(1)
    check(o.health == was, "  not from afar")
    check(o:earned(true), "alive at the victory: earned")
    e = foe(g, "zombie", o.left)
    o.health = 1
    for _ = 1, 60 do o:update(1 / 60) end
    check(o.state == "lost" and not o:earned(true) and draws(g), "fallen: lost")
    check(o:heal(1) == 0, "  and nothing brings them back")

    -- Between waves the wardkeeper takes orders, a few steps each way
    g = game("crystal_spires", "galahad"); o = g.objective
    local function click(x, y) g.guide = nil; local sx, sy = g:worldToScreen(x, y); g:mousepressed(sx, sy, 1) end
    g.hero.x, g.hero.y = -1000, -1000
    local home, range = o.left, Objective.ALLY_RANGE * 32
    check(math.abs(o.near - (home - range)) < 0.01 and math.abs(o.far - (home + range)) < 0.01, "the wardkeeper may go " .. Objective.ALLY_RANGE .. " units each way")
    click(o.x, o.y - 10)
    check(g.allySelected and not g.heroSelected and draws(g), "a click selects them, and it draws")
    click(g.map.keep.x, g.map.keep.y)
    check(not g.allySelected and o.goal and o.goal.left == o.near, "a click past the range sends them to its end")
    check(o.left == home, "  on foot, not at once")
    g:simulate(0.5)
    check(o.walking and o.left < home and o.left > o.near and draws(g), "  they walk")
    local mid = o.left
    g:startNextWave()
    g:simulate(0.5)
    check(o.left == mid and not o.walking, "a wave stops them where they are")
    click(o.x, o.y - 10)
    check(not g.allySelected and not o:sendTo(o.x + 50, o.y) , "  and they take no orders while it runs")
    local mark = o:snapshot()
    g.waveInProgress, g.waveEnemies, g.enemies = false, {}, {}
    for _ = 1, 60 * 5 do o:update(1 / 60) end
    check(o.left == o.near and not o.goal and not o.walking, "after it they finish the walk")
    local px, py, nx, ny = o.road:pointAt(o.road:length() - o.left)
    check(math.abs(math.sqrt((o.x - px) ^ 2 + (o.y - py) ^ 2) - o.edge) < 0.01, "  and stand at the road's edge")
    local side = o.off > 0 and 1 or -1
    o:sendTo(px - nx * side * o.edge, py - ny * side * o.edge)
    for _ = 1, 60 * 5 do o:update(1 / 60) end
    check(math.abs(o.off + side * o.edge) < 0.01, "they cross to the other edge")
    o:restore(mark)
    check(o.left == mid and o.goal and o.goal.left == o.near, "a save keeps where they stood and where they were going")
    o:restore({ state = "open", health = 5 })
    check(o.health == 5 and draws(g), "a save from before the walk loads")
    click(o.x, o.y - 10)
    g:toggleHeroSelected()
    check(g.heroSelected and not g.allySelected, "the champion's order takes over")
    g:toggleHeroSelected(); g:toggleAllySelected(); g:startNextWave()
    check(not g.allySelected, "calling a wave drops the selection")

    -- The same battle with and without the task: same foes, same moments
    local function run(with)
        love.math.setRandomSeed(5)
        local x = game("obsidian_caves", "ossian")
        if not with then x.objective = nil end
        x.wave = 5
        x:startNextWave()
        for _ = 1, 60 * 45 do x:simulate(1 / 60) end
        local sum = 0
        for _, f in ipairs(x.enemies) do sum = sum + f.distance + f.health end
        return x.lives .. " " .. #x.enemies .. " " .. x.stats.kills .. " " .. string.format("%.3f", sum)
    end
    local a, b = run(true), run(false)
    check(a == b, "the battle plays the same with the task and without: " .. a .. " and " .. b)

    -- Mid-battle saves
    g, e = marked()
    local snap = json.decode(json.encode(BattleSave.snapshot(g)))
    local back = game("world_drowned_streets", "galahad", snap)
    n = 0
    for _, x in ipairs(back.enemies) do if x.marked then n = n + 1 end end
    check(n == 1, "a saved battle keeps the mark")
    g, o = gate("galahad"); o:update(20); o.breached = true
    back = game("cinder_flats", "galahad", json.decode(json.encode(BattleSave.snapshot(g))))
    check(back.objective.clock == o.clock and back.objective.breached, "  the gate's clock")
    g = game("crystal_spires", "galahad"); g.objective.health = 123
    back = game("crystal_spires", "galahad", json.decode(json.encode(BattleSave.snapshot(g))))
    check(back.objective.health == 123, "  and the ally's health")
    snap = BattleSave.snapshot(g); snap.objective = nil
    check(game("crystal_spires", "galahad", snap).objective.state == "open", "a save from before the tasks still opens")

    -- The fourth star and its crowns
    local win = { victory = true, lives = 20, time = 100, kills = 9 }
    local function record(bonus)
        win.bonus = bonus
        return Save.recordLevelResult("crystal_spires", win)
    end
    Save.getCurrentProfile().levelResults = {}
    check(Save.starsMax("crystal_spires") == 4 and Save.starsMax("sunlit_meadows") == 3, "four stars there, three elsewhere")
    local r = record(false)
    check(r.stars == 3 and Save.totalStars() == 3 and not r.bonus, "a win without the task: three stars")
    local without = Treasury.reward(win, { stars = 3 })
    r = record(true)
    check(r.bonus and r.newBest and Save.totalStars() == 4, "with it: the fourth, and a new best")
    local pay = Treasury.reward(win, { stars = 3, bonus = true })
    local total, total0 = 0, 0
    for _, l in ipairs(pay.lines or pay) do total = total + l[1] end
    for _, l in ipairs(without.lines or without) do total0 = total0 + l[1] end
    check(total - total0 == Treasury.PER_STAR + Objectives.CROWNS, "it pays " .. total - total0 .. " crowns")
    record(false)
    check(Save.totalStars() == 4, "a later win without it keeps the star")
    check(Save.recordLevelResult("crystal_spires", { victory = false, bonus = true }).bonus == false, "a defeat pays none")

    -- The Victory scroll shows the line and fits, at every text size
    local Prefs = require 'systems.prefs'
    local was2 = Prefs.get("textSize")
    for _, size in ipairs({ "standard", "large", "largest" }) do
        Prefs.set("textSize", size)
        for id in pairs(Objectives.list) do
            local f = Levels.get(id).faction
            local hero = f == "shadow" and "ossian" or f == "twilight" and "lyra" or "celestia"
            g = game(id, hero)
            g.objective.state = "done"
            g.stats.bounty, g.stats.waveRewards = 500, 100
            g:gameOver(true)
            local d = g.resultsData
            check(d.bonusText and d.bonus and draws(g), id .. ": the Victory scroll shows the bonus, text " .. size)
            check(d.top >= 0 and d.top + d.sheetH <= 720, "  and fits the screen (" .. math.floor(d.sheetH) .. ")")
        end
    end
    Prefs.set("textSize", was2)
end
