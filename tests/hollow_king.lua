-- hollow_king: the Hollow King fight (map 15; docs/DESIGN.md section 6). The
-- rosters he calls, Hollow Touch, The Emptying, the Echo of every champion's
-- abilities, a save in his last phase, his lines, the screen, the way from the
-- last wave to the results, and the balance targets with fixed seeds.
-- Run with: love . --test hollow_king
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check
    local BossFight = require 'systems.boss_fight'
    local Bosses = require 'data.bosses'
    local Heroes = require 'data.heroes'
    local Party = require 'systems.party'
    local Stats = require 'systems.stats'
    local Enemy = require 'systems.enemy'
    local Policy = require 'tests.boss_policy'
    local json = require 'utils.json'
    local DEF = Bosses.byId.hollow_king
    local FACTIONS = { "radiant", "shadow", "twilight" }
    local GUARD = { { kind = "guard" }, { kind = "guard" }, { kind = "guard" } }

    local function list(n)
        local out = {}
        for i = 1, n or 6 do
            out[i] = { type = i == 1 and "own" or "a", name = "Tower", dps = 20, kind = "magic", rank = 1, rate = 1 }
        end
        return out
    end
    local function fight(hero, seed)
        local f = BossFight.new({ boss = "hollow_king", hero = hero, level = 10, partner = { hero = Party.default(hero), level = 7 },
            lives = 15, towers = list(), towerPick = 1, supplies = { repair_kit = 0, freeze_potion = 0 }, seed = seed or 1 })
        f.shield = 0
        return f
    end
    local function has(events, kind, text)
        for _, e in ipairs(events) do
            if (not kind or e.kind == kind) and (not text or tostring(e.text):find(text, 1, true)) then return e end
        end
        return nil
    end
    local function count(events, kind)
        local n = 0
        for _, e in ipairs(events) do if e.kind == kind then n = n + 1 end end
        return n
    end
    local function near(a, b) return math.abs(a - b) < 0.01 end
    local function heal(f) for _, m in ipairs(f.party) do m.hp, m.down = m.maxHp, false end end
    local function to(f, share)
        f.boss.hp = math.floor(share * f.boss.maxHp) - 1
        local ev = {}
        f:checkPhase(ev)
        return ev
    end
    local function adds(f)
        local names, n = {}, 0
        for _, a in ipairs(f.adds) do if a.hp > 0 then n = n + 1; names[a.name] = (names[a.name] or 0) + 1 end end
        return names, n
    end

    local function rules()
        check(Bosses.forLevel("world_hollow_throne") == DEF, "map 15 ends in the Hollow King fight")

        -- each roster in turn, the last one gone as the next comes
        local f = fight("galahad")
        local names, n = adds(f)
        check(names.Zombie == 2 and n == 2 and f.intro[1].kind == "raise" and f.intro[1].text == "Call the Dead: 2 Zombies rise",
            "he appears with two of the dead: " .. tostring(f.intro[1] and f.intro[1].text))
        local ev = to(f, 0.8)
        names, n = adds(f)
        check(f.boss.phase == 2 and names["Orc Shaman"] == 1 and n == 1 and has(ev, "effect", "servants of Hollow King fade")
            and has(ev, "raise", "1 Orc Shaman answers"), "the Warband takes the place of the dead")
        ev = to(f, 0.6)
        names, n = adds(f)
        check(f.boss.phase == 3 and names.Wisp == 3 and n == 3 and has(ev, "raise", "3 Wisps swarm in"), "then the Wild")
        to(f, 0.4)
        names, n = adds(f)
        check(f.boss.phase == 4 and n == 0, "in The Hollow he stands alone")
        for _, id in ipairs(DEF.phases[4].pool) do check(DEF.moves[id].kind ~= "raise", "and calls no more") end

        -- his Call: up to the cap, one add in the singular, else a Hollow Touch
        f = fight("galahad")
        f.boss.force = "dead"
        ev = f:act(GUARD)
        names = adds(f)
        check(names.Zombie == 3 and has(ev, "raise", "1 Zombie rises"), "three of the dead at most")
        heal(f)
        f.boss.force = "dead"
        ev = f:act(GUARD)
        check(not has(ev, "raise") and has(ev, "struck", "Hollow Touch"), "with no room left he strikes")

        -- Hollow Touch: one turn more on the next ability, once
        f = fight("seraphiel")
        f.adds = {}
        local plain = f:abilityTurns(1, 1)
        f:drain({ 1 }, {})
        check(f.party[1].drained, "Hollow Touch drains")
        ev = {}
        f:drain({ 1 }, ev)
        check(#ev == 0, "a drained champion is not drained twice")
        f:championTurn({ kind = "ability", slot = 1, target = 0 }, {}, 1)
        check(f.party[1].cooldowns[1] == plain + 1 and not f.party[1].drained, "the next ability takes a turn more, then it is over")
        f.party[1].cooldowns[1] = 0
        f:championTurn({ kind = "ability", slot = 1, target = 0 }, {}, 1)
        check(f.party[1].cooldowns[1] == plain, "the one after it does not")
        f:drain({ 3 }, {})
        check(not f.party[3].drained, "a tower with no special has nothing to drain")
        f = fight("seraphiel")
        f.boss.force = "touch"
        ev = f:act({ { kind = "attack", target = 0 }, { kind = "attack", target = 0 }, { kind = "attack", target = 0 } })
        check(has(ev, "effect", "is drained") or has(ev, "struck", "to Tower"), "his basic hit does it")

        -- The Emptying: everyone, half the gauge, every thrall
        f = fight("ossian")
        f.adds = {}
        f.boss.force = "open"
        ev = f:act(GUARD)
        check(f.boss.telegraph == "emptying" and count(ev, "struck") == 0
            and has(ev, "warn", "opens his hands: The Emptying next turn, on the whole party"), "he opens his hands and deals nothing")
        f.thralls, f.gauge = 3, 0.6
        for k = 1, 3 do f.party[k].maxHp, f.party[k].hp = 100000, 100000 end
        ev = f:act(GUARD)
        check(count(ev, "struck") == 3, "The Emptying hits all three")
        check(f.thralls == 0 and has(ev, "effect", "thralls fade"), "the thralls fade")
        -- 0.6 and a trace from the blow, halved, and a round of the towers
        check(math.abs(f.gauge - (0.3 + BossFight.LIMIT_PER_ROUND)) < 0.01, "half the gauge is gone: " .. f.gauge)

        -- the Echo opens the last phase, after a big move already warned of
        f = fight("galahad")
        to(f, 0.4)
        check(f:chooseMove() == "echo", "his first turn in The Hollow is an Echo")
        f.boss.skip = true
        f:act(GUARD)
        check(f:chooseMove() == "echo", "a stun only puts it off")
        f.boss.telegraph = "emptying"
        check(f:chooseMove() == "emptying", "a warned Emptying still lands first")
        f.boss.telegraph = nil
        heal(f)
        ev = f:act(GUARD)
        check(not has(ev, "echo") and has(ev, "struck", "Hollow Touch"), "with nothing to copy he strikes")
        check(f.boss.first == nil, "then he picks from his pool")

        -- what every ability comes back as
        local function echoed(hero, slot, again, setup)
            local x = fight(hero)
            to(x, 0.4)
            x.adds = {}
            x.lastAbility = slot
            if again then x.boss.echoed = slot end
            for _, m in ipairs(x.party) do m.maxHp, m.hp = 100000, 100000 end
            if setup then setup(x) end
            x.boss.hp = 1000
            local out = {}
            x:bossTurn(out, "echo")
            local sum = 0
            for _, e in ipairs(out) do if e.kind == "struck" then sum = sum + e.amount end end
            return out, x, sum
        end
        for _, h in ipairs(Heroes.list) do
            for slot = 1, 3 do
                local out, x = echoed(h.id, slot)
                check(has(out, "echo", "echoes " .. h.abilities[slot].name) and has(out, "struck"),
                    h.name .. "'s " .. h.abilities[slot].name .. " comes back with a blow")
                check(x.boss.echoed == slot, "and he knows it")
            end
        end
        local x
        ev = echoed("celestia", 1)
        check(count(ev, "struck") == 3 and not has(ev, nil, "Hollow Touch"), "area damage: the whole party")
        ev, x = echoed("galahad", 3)
        check(count(ev, "struck") == 1 and x.party[1].drained and x.party[2].drained, "Judgment: one hit, and its stun drains the party")
        ev, x = echoed("celestia", 2)
        check(count(ev, "burning") == 3 and x.party[1].burn.turns == 2, "Purifying Flame: the party burns")
        ev, x = echoed("lyra", 2)
        check(near(x.exposed.mult, 1.25) and has(ev, "effect", "The party takes 25% more"), "Discord: the party takes a quarter more")
        ev, x = echoed("galahad", 2)
        check(near(x.boss.rage.mult, 1.25) and has(ev, "effect", "hits deal 25% more"), "Aegis of Dawn: he hits a quarter harder")
        ev, x = echoed("morgana", 1)
        check(near(x.chill.amount, 0.3), "Veil of Despair: the party is slower")
        ev, x = echoed("celestia", 3)
        check(x.boss.hp == 1000 + math.floor(0.04 * x.boss.maxHp + 0.5) and has(ev, "heal"), "Light's Blessing: he heals 4%")
        ev, x = echoed("ossian", 2)
        local bh = x.boss.hp
        x:hurt(0, 100, {}, "Hit")
        check(x.boss.warded and bh - x.boss.hp == 70, "Bone Wall: he takes 30% less: " .. (bh - x.boss.hp))
        ev, x = echoed("ossian", 1, false, function(y) y.thralls = 3 end)
        names = adds(x)
        check(names.Zombie == 3 and x.thralls == 0 and has(ev, "raise", "3 Zombies rise for Hollow King"), "Raise Thralls: the party's thralls answer him")
        -- the effects end by themselves
        ev, x = echoed("galahad", 2)
        x.boss.force, x.boss.first = "touch", nil
        x:act(GUARD)
        x.boss.force = "touch"
        x:act(GUARD)
        check(x.boss.rage == nil, "his strength passes")

        -- the same ability twice running: twice as hard; another breaks it
        local _, _, once = echoed("celestia", 1)
        local out, y, twice = echoed("celestia", 1, true)
        check(twice / once > 1.7 and twice / once < 2.3 and has(out, "echo", "twice as hard"), "a repeat hits twice as hard: " .. twice / once)
        y:championTurn({ kind = "ability", slot = 2, target = 0 }, {}, 1)
        y:championTurn({ kind = "ability", slot = 1, target = 0 }, {}, 1)
        out = {}
        y:bossTurn(out, "echo")
        check(has(out, "echo") and not has(out, "echo", "twice"), "another ability in between breaks the repeat")
        y:championTurn({ kind = "attack", target = 0 }, {}, 1)
        out = {}
        y:bossTurn(out, "echo")
        check(has(out, "echo", "twice as hard"), "an Attack does not")

        -- a save in the last phase keeps all of it
        ev, x = echoed("lyra", 2)
        x.boss.first = "echo"
        x.party[1].drained = true
        local g = BossFight.restore(json.decode(json.encode(x:snapshot())))
        check(g.lastAbility == 2 and g.boss.echoed == 2 and near(g.exposed.mult, 1.25) and g.boss.first == "echo" and g.party[1].drained,
            "a save keeps the Echo, the drain and what the party suffers")
    end

    -- the balance targets (owner, 2026-12-24): the average battle is 15 lives
    -- and 55 towers of 25 damage a second at rank II, spread over the armory
    local function scenarios()
        local ARRIVAL = { 10, 7 }
        local FLOOR = { 10, 5 }
        local function armory(faction)
            local out = {}
            for id, t in pairs(require('states.game').towersFor(faction)) do
                out[#out + 1] = { id = id, cost = t.cost or 0, kind = Enemy.damageKind(t.projectileType) or "magic" }
            end
            table.sort(out, function(a, b)
                if a.cost ~= b.cost then return a.cost < b.cost end
                return a.id < b.id
            end)
            return out
        end
        -- share of fights won and the average rounds of the wins, over the picks
        local function measure(h, levels, seeds, scale)
            local arm, partner = armory(h.faction), Heroes.get(Party.default(h.id))
            local spentA, spentB = Stats.autoSpend(h, levels[1]), Stats.autoSpend(partner, levels[2])
            local tw = {}
            for i = 1, 55 do
                local t = arm[(i - 1) % #arm + 1]
                tw[i] = { dps = 25, rank = 2, kind = t.kind, type = t.id }
            end
            local wins, rounds, n = 0, 0, 0
            for pick = 1, #arm do
                for seed = 1, seeds do
                    local f = BossFight.new({ boss = "hollow_king", hero = h.id, level = levels[1], spent = spentA,
                        partner = { hero = partner.id, level = levels[2], spent = spentB }, towers = tw, towerPick = pick,
                        lives = 15, faction = h.faction, supplies = { repair_kit = 1, freeze_potion = 0 }, seed = seed })
                    f.boss.maxHp = f.boss.maxHp * scale
                    f.boss.hp = f.boss.maxHp
                    n = n + 1
                    if Policy.play(f, 400) == "win" then wins, rounds = wins + 1, rounds + f.round - 1 end
                end
            end
            return 100 * wins / n, wins > 0 and rounds / wins or 0
        end
        local fac = {}
        for _, h in ipairs(Heroes.list) do
            local name = h.id .. " and " .. Party.default(h.id)
            local lv = ARRIVAL
            local win, len = measure(h, lv, 60, 1)
            local low = measure(h, FLOOR, 60, 1)
            local twice = measure(h, lv, 40, 2)
            print(string.format("KING %-9s + %-9s L%d/L%d wins %3d%% in %4.1f rounds; L%d/L%d %3d%%; twice the health %2d%%",
                h.id, Party.default(h.id), lv[1], lv[2], win, len, FLOOR[1], FLOOR[2], low, twice))
            check(win >= 65, name .. ": wins " .. math.floor(win) .. "% (needs 65%)")
            check(low >= 65, name .. " at the lowest arrival levels: " .. math.floor(low) .. "% (needs 65%)")
            check(twice < 50, name .. ": beats twice his health in " .. math.floor(twice) .. "% (under 50%)")
            local q = fac[h.faction] or { n = 0, win = 0, len = 0 }
            fac[h.faction] = q
            q.n, q.win, q.len = q.n + 1, q.win + win, q.len + len
        end
        for _, id in ipairs(FACTIONS) do
            local q = fac[id]
            local len = q.len / q.n
            print(string.format("KING %-9s wins %.0f%% in %.1f rounds", id, q.win / q.n, len))
            check(len >= 8 and len <= 12, id .. ": " .. string.format("%.1f", len) .. " rounds (8 to 12)")
        end
    end

    local function screen()
        local Save = require 'systems.save'
        local BossState = require 'states.boss_fight'
        local Music = require 'systems.music'
        local Story = require 'data.story'
        local Theme = require 'systems.theme'
        local lines = Story.bosses.hollow_king
        local function open(hero)
            local st = BossState.new(nil, { boss = "hollow_king", hero = hero, partner = Party.default(hero), level = 10,
                lives = 15, towers = list(), towerPick = 1, faction = Heroes.get(hero).faction })
            st:enter()
            return st
        end
        local function texts(st)
            local out = {}
            for _, b in ipairs(st.beats or {}) do for _, e in ipairs(b.events) do out[#out + 1] = e.text end end
            return out
        end
        Save.setCurrentSlot(1)
        Save.updateFactionSelection("shadow")
        local s = open("ossian")
        check(s.music == "boss_king" and Music.TRACKS[s.music], "the fight has his own track")
        local t = texts(s)
        check(#t == 3 and t[1]:find("Call the Dead", 1, true) and t[2] == "Hollow King: " .. lines.start.boss
            and t[3] == Heroes.get("ossian").name .. ": " .. lines.start.ossian, "the first attempt: " .. table.concat(t, " / "))
        s:jNext()
        s:jSkip()
        s:update(0.05)
        check(s:jPoseKey() == "rest" and s:jEchoText() == nil, "then he rests, and nothing is said of an Echo yet")
        Save.updateFactionSelection("radiant")
        local r = open("galahad")
        check(#texts(r) == 2, "without Ossian he speaks alone: " .. table.concat(texts(r), " / "))
        local again = open("galahad")
        check(not again.fight.dialog and #texts(again) == 1, "a second attempt drops the lines")
        local font = Theme.font("body", 18)
        for m, set in pairs(lines) do
            for who, line in pairs(set) do
                local name = who == "boss" and "Hollow King: " or type(who) == "string" and (Heroes.get(who).name .. ": ") or ""
                check(font:getWidth(name .. line) <= BossState.jHelpWidth(), "his " .. m .. " line fits the message window")
            end
        end

        -- the warning and the last phase, told once
        r:jSkip()
        local f = r.fight
        f.adds = {}
        f.boss.force = "open"
        local ev = r:withDialog(f:act(GUARD))
        check(has(ev, "say", lines.warn[1]), "his opened hands have their line")
        r:update(0.05)
        check(r:jPoseKey() == "warn", "and his warning pose")
        f.boss.telegraph = nil
        f.boss.phase = 3
        ev = r:withDialog(to(f, 0.4))
        check(has(ev, "say", lines.phase4.boss), "he asks for it back as the last phase starts")
        r:update(0.05)
        check(r.poseCur == DEF.poses[4].rest and DEF.poses[4].rest ~= DEF.poses[1].rest, "in his torn robe")
        f.lastAbility = 3
        check(r:jEchoText() == "Echoes: Judgment", "the window says what he would copy: " .. tostring(r:jEchoText()))
        f.boss.echoed = 3
        check(r:jEchoText() == "Echoes: Judgment (twice as hard)", "and that a repeat is worse")
        local body, worst = Theme.font("body", 15), 0
        for _, h in ipairs(Heroes.list) do
            for _, ab in ipairs(h.abilities) do
                worst = math.max(worst, body:getWidth("Echoes: " .. ab.name .. " (twice as hard)"))
            end
        end
        check(worst > 0 and worst <= BossState.jFoesWidth(), "every ability's name fits: " .. worst)
        f.party[1].drained = true
        local ok, err = pcall(function() r:draw() end)
        check(ok, "the last phase draws: " .. tostring(err))
        r:jStartPlayback({ { text = "e", kind = "struck", member = 1, amount = 1, actor = "boss", bossMove = "echo" } },
            { members = { 100, 100, 100 }, boss = f.boss.hp, shield = 0 })
        check(r:jPoseKey() == "slam", "an Echo is seen as a blow")
        r:jSkip()
        local back = BossState.new(nil, r.carry, json.decode(json.encode(f:snapshot())))
        back:enter()
        check(not back:jPlaying() and back:jEchoText() == "Echoes: Judgment (twice as hard)", "Continue keeps it and calls nobody again")
        ok, err = pcall(function() back:draw() end)
        check(ok, "and draws: " .. tostring(err))
        f.boss.hp, f.result = 0, "win"
        ev = r:withDialog({ { text = "falls", kind = "win" } })
        check(has(ev, "say", lines.victory.boss), "he has the last word")
    end

    -- the last wave of map 15, the fight, the results
    local function flow()
        local Save = require 'systems.save'
        local Levels = require 'data.levels'
        local Treasury = require 'systems.treasury'
        local BS = require 'systems.battle_save'
        local BossState = require 'states.boss_fight'
        require('systems.prefs').set("autoCallWaves", false)
        Save.setCurrentSlot(1)
        Save.updateFactionSelection("shadow")
        Save.updateHeroSelection("ossian")
        for _, l in ipairs(Levels.list("shadow")) do Save.recordLevelResult(l.id, { victory = true, lives = 20, time = 60 }) end
        local g = require('states.game').new()
        g:setup(require('utils.selection').resolveFaction("shadow"), "ossian", "world_hollow_throne")
        Gamestate.switch(g)
        g.resources = 5000
        local k = 0
        for _, sp in ipairs(T.spots(g)) do
            if k < 4 and g:canPlaceTower(sp[1], sp[2]) then
                k = k + 1
                g:placeTower(sp[1], sp[2], k <= 2 and "soul_harvester" or "magic_tower")
            end
        end
        g.wave, g.waveInProgress = g.maxWaves, true
        g:waveCleared()
        local s = Gamestate.current()
        check(getmetatable(s) == BossState and s.fight.bossId == "hollow_king", "the last wave of map 15 leads to him")
        while s.mode == "setup" do s.items[1].activate() end
        s:jSkip()
        check(BS.describe(BS.read()):find("Hollow King", 1, true) ~= nil, "the save names him: " .. tostring(BS.describe(BS.read())))
        local before = Treasury.balance()
        s.fight.adds, s.fight.boss.hp = {}, 1
        s:playRound({ kind = "attack", target = 0 })
        check(s.fight.result == "win", "he falls")
        -- the ending plays first, with the win already saved
        local Ending, Story = require 'states.ending', require 'data.story'
        check(Ending.due("world_hollow_throne") and not Ending.due("world_cairn_of_kings"), "the ending waits on map 15 only")
        s:claimWin()
        local e = Gamestate.current()
        check(getmetatable(e) == Ending, "his fall leads to the ending")
        check(require('systems.music').current() == "menu", "under the calm track")
        check(Save.isLevelCompleted("world_hollow_throne"), "map 15 is won for Shadow before it plays")
        local canvas = love.graphics.newCanvas(1280, 720)
        local function draws(st)
            love.graphics.push("all")
            love.graphics.setCanvas({ canvas, stencil = true })
            local ok, err = pcall(st.draw, st)
            love.graphics.setCanvas()
            love.graphics.pop()
            check(ok, "it draws: " .. tostring(err))
        end
        local lines = {}
        for i = 1, 5 do
            check(e.n == i and (e.shots[i].image ~= nil) == (i < 5), "shot " .. i .. " has its painting (the last is words)")
            lines[i] = e.shots[i].line
            draws(e)
            if i == 1 then
                check(e.shots[1].king ~= nil, "the fallen king lies in the first")
                for _ = 1, 60 * 8 do e:update(1 / 60) end -- the shot moves on by itself
            else
                e:update(0.3); draws(e) -- in the middle of the dissolve
                e:keypressed(i % 2 == 0 and "return" or "space")
            end
        end
        check(lines[4] == Story.ending.home.shadow and lines[5] == Story.prestige.screen, "Shadow's home line, then the new chronicle")
        check(Gamestate.current() == g and g.isGameOver, "then the Victory scroll")
        check(require('systems.music').current() == "victory" or not love.audio, "with the victory track")
        local paid
        for _, l in ipairs(g.payout and g.payout.lines or {}) do if l[2] == "Hollow King" then paid = l[1] end end
        check(paid == 300 and Treasury.balance() >= before + 300, "the scroll pays 300 crowns for him: " .. tostring(paid))
        draws(g)
        check(not Ending.due("world_hollow_throne"), "it plays once for Shadow")
        local profile = Save.getCurrentProfile()
        local was = profile.selectedFaction
        profile.selectedFaction = "radiant"
        check(Ending.due("world_hollow_throne"), "and once more for Radiant")
        profile.selectedFaction = was
        local skipped = false
        local e2 = Ending.new("twilight", function() skipped = true end)
        check(e2.shots[4].line == Story.ending.home.twilight, "Twilight has its own home line")
        e2:keypressed("escape")
        check(skipped, "Escape skips it")
        for _, size in ipairs({ "standard", "large", "largest" }) do
            require('systems.prefs').set("textSize", size)
            local Theme, most = require 'systems.theme', 0
            for _, f in ipairs({ "radiant", "shadow", "twilight" }) do
                for _, sh in ipairs(Ending.new(f).shots) do most = math.max(most, #Theme.wrap(sh.line, Theme.font("italic", 24), 940)) end
            end
            check(most <= 2, "every line fits on 2 rows, " .. size .. ": " .. most)
        end
        require('systems.prefs').set("textSize", "standard")
    end

    rules()
    scenarios()
    screen()
    flow()
end
