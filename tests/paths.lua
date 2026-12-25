-- paths: the rank III fork, one check or more for each of the 24 paths.
-- Run with: love . --test paths
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check
    local Tiers = require 'data.tower_tiers'
    local Enemy = require 'systems.enemy'
    local HEROES = { radiant = "galahad", shadow = "malachi", twilight = "zephyr" }
    local DT = 1 / 60

    local g
    local function near(a, b, e) return math.abs(a - b) < (e or 1e-6) end

    local function newGame(faction)
        local Selection = require 'utils.selection'
        require('systems.save').updateFactionSelection(faction)
        g = require('states.game').new()
        g:setup(Selection.resolveFaction(faction), HEROES[faction], "sunlit_meadows")
        Gamestate.switch(g)
        g.hero = nil
        g.objective = nil
        g.resources = 100000
        for id in pairs(g.towerData) do g.unlockedRanks[id] = 3 end
        return g
    end

    -- A tower on a path, on the open spot nearest the road
    local function tower(id, path, at)
        local best, bestD
        for _, p in ipairs(T.spots(g)) do
            if g:canPlaceTower(p[1], p[2]) then
                local d = math.huge
                if at then d = (p[1] - at[1]) ^ 2 + (p[2] - at[2]) ^ 2
                else
                    for k = 200, g.map.roads[1]:length() - 200, 20 do
                        local x, y = g.map.roads[1]:pointAt(k)
                        d = math.min(d, (p[1] - x) ^ 2 + (p[2] - y) ^ 2)
                    end
                end
                if not bestD or d < bestD then best, bestD = p, d end
            end
        end
        g:placeTower(best[1], best[2], id)
        local t = g.towers[#g.towers]
        g.selectedPlaced = t
        g:tryUpgrade()
        if path then g:tryUpgrade(path) end
        g.selectedPlaced = nil
        return t
    end

    -- A foe on the road at the point nearest the tower, `off` px further on
    local function foe(kind, t, off)
        local road = g.map.roads[1]
        local tx, ty = t:getCenter()
        local best, bestD
        for k = 0, road:length(), 4 do
            local x, y = road:pointAt(k)
            local d = (x - tx) ^ 2 + (y - ty) ^ 2
            if not bestD or d < bestD then best, bestD = k, d end
        end
        local e = g:addEnemy(Enemy.create(kind, road, { lane = 1, distance = best + (off or 0), offset = 0 }))
        e.maxHealth, e.health, e.armor, e.magicResist = 10000, 10000, nil, nil
        return e
    end

    local function hit(t, e)
        t.target = e
        t:attack(g)
        for _ = 1, 240 do
            for i = #g.projectiles, 1, -1 do
                local p = g.projectiles[i]
                if not p._battle then g:wrapProjectile(p) end
                p:update(DT, g)
                if p.destroyed then table.remove(g.projectiles, i) end
            end
            if #g.projectiles == 0 then break end
        end
    end
    local function lost(e) return e.maxHealth - e.health end
    -- random() always under any chance, or never
    local function lucky(yes, fn)
        local r = love.math.random
        love.math.random = function(a, b) if a then return r(a, b) end return yes and 0 or 0.999 end
        fn()
        love.math.random = r
    end

    local function test()
        local Save = require 'systems.save'
        require('systems.prefs').set("autoCallWaves", false)
        Save.setCurrentSlot(1)

        -- data: every tower has two whole paths, texts that fit the card
        local n = 0
        for id in pairs(Tiers.list) do
            local p = Tiers.paths(id)
            check(p and #p == 2 and p[1].id == "a" and p[2].id == "b", id .. " has paths a and b")
            for _, x in ipairs(p or {}) do
                n = n + 1
                check(x.name and x.damage and x.range and x.attackSpeed, id .. " " .. tostring(x.name) .. " sets all three stats")
                local _, lines = require('systems.theme').font("body", 14):getWrap(x.text, 380)
                check(#lines <= 2, x.name .. " fits two lines of the card: " .. #lines)
            end
        end
        check(n == 24, "24 paths: " .. n)

        ---------------------------------------------------------- Radiant
        newGame("radiant")
        local t = tower("archer_tower", "b")
        local a, b, c, d = foe("skeleton", t), foe("skeleton", t, 20), foe("skeleton", t, -20), foe("skeleton", t, 40)
        hit(t, a)
        local struck = 0
        for _, e in ipairs({ a, b, c, d }) do if near(lost(e), 18) then struck = struck + 1 end end
        check(struck == 3, "Ranger Volley: 3 arrows, 3 foes: " .. struck)

        newGame("radiant")
        t = tower("cannon_tower", "a")
        a, b = foe("skeleton", t), foe("skeleton", t, 40)
        hit(t, a)
        check(near(lost(a), 90) and lost(b) > 20 and lost(b) < 45, "Siege Mortar: 90, and up to half around it: " .. lost(b))

        newGame("radiant")
        t = tower("cannon_tower", "b")
        a, b, c = foe("skeleton", t), foe("skeleton", t, 15), foe("skeleton", t, 90)
        a.armor = 0.5
        hit(t, a)
        check(near(lost(a), 35) and near(lost(b), 70) and lost(c) == 0, "Grapeshot hits its cone only: " .. lost(a) .. " " .. lost(b) .. " " .. lost(c))
        hit(t, a)
        check(near(lost(a), 35 + 42), "and cuts Armor by a fifth: " .. lost(a))
        for _ = 1, 260 do a:runClocks(DT) end
        check(not a.rent, "for 4 s")

        newGame("radiant")
        t = tower("holy_guardian", "a")
        a = foe("skeleton", t)
        t:update(DT, g); a:applyEffects(DT)
        check(near(a.currentSpeed, a.speed * 0.8), "Sanctuary: foes near it walk 20% slower")
        check(not t:isWarded(), "Sanctuary wards nothing")

        newGame("radiant")
        t = tower("holy_guardian", "b")
        local x, y = t:getCenter()
        local o = tower("archer_tower", nil, { x, y })
        t:update(DT, g)
        check(t:isWarded() and o:isWarded() and o:isBlessed(), "Bastion wards itself and its neighbor, and blesses")
        local ox, oy = o:getCenter()
        a = foe("skeleton", o)
        a.x, a.y = ox + 10, oy
        a.events = { { kind = "breath", range = 60, silence = 4 } }
        g:handleFoeEvents(a)
        check((o.scorched or 0) == 0 and (t.scorched or 0) == 0, "dragon fire does not silence it")
        a.sap = { reach = 3, work = 1, disable = 5, cooldown = 1 }
        g:updateSappers(DT)
        check(not a.sapping, "a sapper finds nothing to work on")
        for _ = 1, 40 do o:update(DT, { towers = {}, enemies = {}, projectiles = {} }) end
        check(not o:isWarded(), "the ward ends with the Bastion")
        g:updateSappers(DT)
        check(a.sapping, "then the sapper starts")

        newGame("radiant")
        t = tower("light_bringer", "a")
        a, b, c = foe("skeleton", t, 0), foe("skeleton", t, 0), foe("skeleton", t, 0)
        x, y = t:getCenter()
        local ang = math.atan2(a.y - y, a.x - x)
        for i, e in ipairs({ a, b, c }) do e.x, e.y = x + math.cos(ang) * 50 * i, y + math.sin(ang) * 50 * i end
        hit(t, a); hit(t, a); hit(t, a)
        check(near(lost(a), 114) and lost(b) == 0, "Sunspear: three plain shots hit one foe: " .. lost(a))
        hit(t, a)
        check(near(lost(a), 114 + 133) and near(lost(b), 133) and near(lost(c), 133), "the smite hits all on its line: " .. lost(c))

        newGame("radiant")
        t = tower("light_bringer", "b")
        x, y = t:getCenter()
        o = tower("archer_tower", nil, { x, y })
        t:update(DT, g); o:update(DT, g)
        check(near(o.currentRange, o.range * 1.15) and near(t.currentRange, t.range), "Beacon: neighbors reach 15% further, not itself")
        a = foe("skeleton", t); a.stealth, a.hidden = { linger = 1 }, true
        a.x, a.y = x + 470, y
        g:updateStealth(DT)
        check(not a.hidden, "sees a hidden foe 470 away")
        a.x, a.hidden = x + 490, true
        g:updateStealth(DT)
        check(a.hidden, "not one 490 away")

        ---------------------------------------------------------- Shadow
        newGame("shadow")
        t = tower("magic_tower", "a")
        a = foe("skeleton", t); a.magicResist = 0.5
        hit(t, a)
        check(near(lost(a), 150), "Arcane Lance ignores Ward: " .. lost(a))

        newGame("shadow")
        t = tower("magic_tower", "b")
        a = foe("skeleton", t)
        hit(t, a); hit(t, a)
        check(near(lost(a), 40 + 50), "Hex Orb: the second hit does 25% more, no stacking: " .. lost(a))
        hit(t, a)
        check(near(lost(a), 140), "still 25%: " .. lost(a))

        newGame("shadow")
        t = tower("frost_tower", "a")
        a = foe("skeleton", t)
        lucky(false, function() hit(t, a) end)
        check(not a:isHeld() and near(a.effects.slowed.amount, 0.6), "Glacier: slowed 60%, not frozen")
        lucky(true, function() hit(t, a) end)
        check(a:isHeld(), "frozen")
        for _ = 1, 95 do a:runClocks(DT) end
        check(not a:isHeld(), "for 1.5 s")
        lucky(true, function() hit(t, a) end)
        check(not a:isHeld(), "and not again at once")
        for _ = 1, 180 do a:runClocks(DT) end
        lucky(true, function() hit(t, a) end)
        check(a:isHeld(), "but 3 s later")

        newGame("shadow")
        t = tower("frost_tower", "b")
        a = foe("skeleton", t); b = foe("skeleton", t, 25); c = foe("dragon", t)
        hit(t, a); hit(t, a)
        check(#g.fields == 1, "Blizzard: one field at a time: " .. #g.fields)
        g:updateFields(DT); b:applyEffects(DT); c:applyEffects(DT)
        check(near(b.currentSpeed, b.speed * 0.55) and near(c.currentSpeed, c.speed), "its ice slows who stands in it by 45%, not flyers")
        for _ = 1, 245 do g:updateFields(DT) end
        check(#g.fields == 0, "for 4 s")

        newGame("shadow")
        t = tower("soul_harvester", "a")
        a = foe("skeleton", t); a.health = 1227
        hit(t, a)
        check(not a.dead, "Reaper: a foe left at 12.01% lives")
        hit(t, a)
        check(a.dead and t.kills == 1, "one left under 12% dies, and counts for the tower")

        newGame("shadow")
        t = tower("soul_harvester", "b"); tower("soul_harvester", "b")
        g.resources = 1000 - g:waveReward(1)
        g.wave = 1
        g:waveCleared()
        check(g.resources == 1050, "Soul Bank: 5% of 1000, once: " .. g.resources)
        g.resources = 5000
        check(g:waveInterest() == 60, "60 at most")
        a = foe("skeleton", t); a.value = 10
        local before = g.resources
        a:die(); g:enemyKilled(a)
        check(g.resources == before + 18, "and +8 a kill: " .. (g.resources - before))

        newGame("shadow")
        t = tower("void_walker", "a")
        a, b, c, d = foe("orc", t), foe("orc", t, 30), foe("orc", t, -40), foe("orc", t, 60)
        hit(t, a)
        a:die(); g:enemyKilled(a)
        check(b.effects.dot and c.effects.dot and not d.effects.dot, "Plague: the blight jumps to the 2 nearest")
        check(b.effects.dot.damage == 13, "at full strength: " .. b.effects.dot.damage)
        b:die(); g:enemyKilled(b)
        check(d.effects.dot, "and on from them")

        newGame("shadow")
        t = tower("void_walker", "b")
        a, c = foe("skeleton", t), foe("dragon", t)
        local da, dc = a.distance, c.distance
        lucky(true, function() hit(t, a); hit(t, c) end)
        check(near(a.distance, da - 96) and near(c.distance, dc), "Rift: 96 back along the road, not flyers")
        lucky(true, function() hit(t, a) end)
        check(near(a.distance, da - 96), "once in 6 s")

        ---------------------------------------------------------- Twilight
        newGame("twilight")
        t = tower("crossbow_tower", "a")
        check(near(t.damage / t.attackSpeed, 60), "Repeater: 60 a second: " .. t.damage / t.attackSpeed)

        newGame("twilight")
        t = tower("crossbow_tower", "b")
        x, y = t:getCenter()
        a, b, c = foe("skeleton", t), foe("skeleton", t), foe("skeleton", t)
        for i, e in ipairs({ a, b, c }) do e.x, e.y = x + 45 * i, y end
        c.x = x + 200
        hit(t, a)
        check(near(lost(a), 45) and near(lost(b), 45) and lost(c) == 0, "Ballista: all on its line within 155: " .. lost(b) .. " " .. lost(c))

        newGame("twilight")
        t = tower("bombard_tower", "a")
        a = foe("orc", t); b = foe("orc", t, 10)
        hit(t, a)
        check(#g.fields == 1 and near(lost(a), 60), "Firestorm: 60 and burning ground")
        hit(t, a)
        local was = lost(b)
        for _ = 1, 61 do g:updateFields(DT) end
        check(near(lost(b) - was, 15), "15 a second, and two fires of one tower burn once: " .. lost(b) - was)

        newGame("twilight")
        t = tower("bombard_tower", "b")
        a = foe("skeleton", t); b = foe("skeleton", t, 20)
        hit(t, a)
        check(a:isHeld() and b:isHeld(), "Concussion stuns all it hits")
        for _ = 1, 40 do a:runClocks(DT) end
        check(not a:isHeld(), "for 0.6 s")
        hit(t, a)
        check(not a:isHeld(), "and not again within 2 s")

        newGame("twilight")
        t = tower("balance_keeper", "a")
        a, b = foe("troll", t), foe("skeleton", t)
        a.shield = 0
        hit(t, a); a.hidden = true; hit(t, b)
        check(near(lost(a), 38 * 3) and near(lost(b), 76), "Equalizer: x3 to a shieldbearer, x2 to the healthy: " .. lost(a) .. " " .. lost(b))
        local BossFight = require 'systems.boss_fight'
        local carry = g:bossCarry(require('data.bosses').forLevel("twilight_ravine") or { id = "elder_dragon" })
        check(carry.towers[1].volley == 1.5, "x1.5 in the Volley")
        local function volley(k)
            return BossFight.new({ boss = "elder_dragon", hero = "zephyr", level = 5, lives = 20, seed = 1,
                towers = { { dps = 50, rank = 3, kind = "magic", volley = k } } }):volley()
        end
        check(near(volley(1.5), volley(nil) * 1.5, 0.01), "the boss fight counts it")

        newGame("twilight")
        t = tower("balance_keeper", "b")
        a = foe("skeleton", t)
        hit(t, a)
        check(near(lost(a), 95) and not next(a.drags or {}), "Tipping Point: x2.5 to the healthy")
        a.health = 4000
        hit(t, a); a:applyEffects(DT)
        check(near(a.currentSpeed, a.speed * 0.7), "a foe under half health walks 30% slower")

        newGame("twilight")
        t = tower("harmony_weaver", "b")
        a, b = foe("skeleton", t), foe("skeleton", t, 30)
        hit(t, a)
        check(a.frail and b.frail and near(a.frail.share, 0.2), "Discord: all it chains to are weakened")
        t = tower("harmony_weaver", "a")
        check(t.chain == 6 and near(t.chainFalloff, 0.85), "Resonance: 6 at 85%")

        ---------------------------------------------------------- the choice
        newGame("twilight")
        t = tower("crossbow_tower")
        g.selectedPlaced = t
        g:keypressed("u")
        check(g:openPaths() and t.level == 2, "the upgrade key opens the choice")
        g:keypressed("escape")
        check(not g:openPaths() and g.selectedPlaced == t, "Esc closes it and keeps the tower selected")
        g:keypressed("u"); g:keypressed("2")
        check(t.path == "b" and t.level == 3 and not g.selectedTower, "2 picks the second path, not an armory tower")
        t = tower("bombard_tower")
        g.selectedPlaced = t
        g:gamepadpressed("x"); g:gamepadpressed("leftshoulder"); g:gamepadpressed("x")
        check(t.path == "a", "gamepad: X opens, LB highlights, X takes it")
        t = tower("balance_keeper")
        g.selectedPlaced = t
        g:tryUpgrade()
        g.resources = 0
        check(not g:tryUpgrade("a") and t.level == 2 and g:openPaths(), "too little gold: refused, the choice stays open")
        g:draw()
        check(g:sellValue(g.towers[1]) > 0, "drawn with the choice open")
    end

    test()
end
