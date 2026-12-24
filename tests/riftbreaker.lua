-- riftbreaker: the Riftbreaker fight (map 12; docs/DESIGN.md section 6). The
-- ward it swallows, its open chest, the heat of its last phase, a save with
-- the chest open, its lines, the screen, the way from the last wave to the
-- results, and the balance targets with fixed seeds.
-- Run with: love . --test riftbreaker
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
    local DEF = Bosses.byId.riftbreaker
    local FACTIONS = { "radiant", "shadow", "twilight" }
    local GUARD = { { kind = "guard" }, { kind = "guard" }, { kind = "guard" } }

    -- towers: { type, dps, kind }; the first joins the party
    local function list(towers)
        local out = {}
        for i, t in ipairs(towers) do
            out[i] = { type = t[1], name = t[1]:upper(), dps = t[2] or 20, kind = t[3] or "magic", rank = 1, rate = 1 }
        end
        return out
    end
    local function fight(hero, towers, opts)
        opts = opts or {}
        return BossFight.new({ boss = "riftbreaker", hero = hero, level = opts.level or 10,
            partner = { hero = Party.default(hero), level = 6 }, lives = opts.lives or 15, towers = list(towers),
            towerPick = 1, supplies = { repair_kit = 0, freeze_potion = 0 }, seed = opts.seed or 1 })
    end
    local function has(events, kind, text)
        for _, e in ipairs(events) do
            if (not kind or e.kind == kind) and (not text or tostring(e.text):find(text, 1, true)) then return e end
        end
        return nil
    end
    local function near(a, b) return math.abs(a - b) < 0.01 end
    local function play(f, id)
        f.boss.force = id
        return f:act(GUARD)
    end

    local function rules()
        check(Bosses.forLevel("world_broken_wardline") == DEF, "map 12 ends in the Riftbreaker fight")
        check(Bosses.upcoming.riftbreaker == nil, "it is no longer listed as art only")

        -- what it swallows: the type worth most to the Volley, half at most
        local party = { "own", 90 }
        local f = fight("galahad", { party, { "a", 30 }, { "b", 20 }, { "b", 20 }, { "c", 30 } })
        check(f.boss.held and f.boss.held.type == "b", "it swallows the type that adds most: " .. tostring(f.boss.held and f.boss.held.type))
        check(#f.intro == 1 and f.intro[1].kind == "devour" and f.intro[1].text == "B falls silent: the Volley is 40% weaker",
            "and says so as it appears: " .. tostring(f.intro[1] and f.intro[1].text))
        check(near(f:silenced(), 0.4), "40% of the Volley is lost")
        local held = f:volley()
        f.boss.held = nil
        check(near(held, f:volley() * 0.6), "the Volley leaves the silenced towers out")
        -- the party's own tower type is swallowed for the Volley only
        f = fight("galahad", { { "b", 20 }, { "b", 20 }, { "a", 5 } })
        local before = f:attackDamage(3)
        f.boss.held = nil
        check(f:attackDamage(3) == before, "the tower in the party keeps its strength")
        -- Armor counts: 20 physical is worth 12 against 40%
        f = fight("galahad", { party, { "p", 20, "physical" }, { "m", 14 } })
        check(f.boss.held.type == "m", "a type is worth what gets through its Armor")
        -- an army of one type: half its Volley, and nothing new to swallow
        f = fight("malachi", { party, { "a" }, { "a" }, { "a" } })
        check(near(f:silenced(), 0.5) and f:volley() > 0, "an army of one type keeps half its Volley")
        f.boss.hp = math.floor(0.6 * f.boss.maxHp) - 1
        local ev = {}
        f:checkPhase(ev)
        check(not has(ev, "devour") and f.boss.held.type == "a", "with no other type it keeps the one it holds")
        -- no tower outside the party: nothing to swallow, no open chest
        f = fight("galahad", { party })
        check(f.boss.held == nil and #f.intro == 0, "with no tower outside the party there is no ward to swallow")
        play(f, "flare")
        check(f.boss.telegraph == "wardbreak" and f.boss.chest == nil, "and its chest stays shut")

        -- a new phase takes another type, and lets the first one go
        f = fight("galahad", { party, { "a", 60 }, { "b", 20 }, { "c", 10 } })
        check(f.boss.held.type == "a" and near(f:silenced(), 0.5), "one strong type: at most half the Volley")
        f.boss.hp = math.floor(0.6 * f.boss.maxHp) - 1
        ev = {}
        f:checkPhase(ev)
        check(f.boss.held.type == "b" and near(f:silenced(), 20 / 90), "phase 2 swallows the next, never the same twice in a row")
        check(ev[1].kind == "devour" and ev[2].kind == "phase", "it swallows, then changes")
        f.boss.hp = math.floor(0.3 * f.boss.maxHp) - 1
        f:checkPhase({})
        check(f.boss.phase == 3 and f.boss.held.type == "a", "phase 3 can take the first again")

        -- Flare deals nothing and opens the chest for 8% of its health
        f = fight("galahad", { party, { "a" }, { "b", 10 } })
        ev = play(f, "flare")
        check(not has(ev, "struck") and has(ev, "warn", "Wardbreak next turn, on the whole party"), "Flare warns and deals no damage")
        check(f.boss.chest == math.floor(0.08 * f.boss.maxHp + 0.5) and f.boss.chest == 344, "the chest opens: " .. tostring(f.boss.chest))
        local g = BossFight.restore(json.decode(json.encode(f:snapshot())))
        check(g.boss.chest == 344 and g.boss.held.type == "a" and near(g:volley(), f:volley()), "a save keeps the chest and the ward")
        g:hurt(0, 100, {}, "Hit")
        check(g.boss.chest and g.boss.chest < 344 and g.boss.held, "a small hit is not enough")
        ev = {}
        g:hurt(0, 500, ev, "Hit")
        check(has(ev, "freed", "A is free") and not g.boss.held and not g.boss.chest and g:silenced() == 0, "enough damage frees the ward")
        -- Wardbreak: the whole party; half after a cracked chest
        local function blow(x)
            local e, sum, n = x:act(GUARD), 0, 0
            for _, k in ipairs(e) do
                if k.kind == "struck" then sum, n = sum + k.amount, n + 1 end
            end
            return sum, n
        end
        g.rng, f.rng = 5, 5
        local soft, n1 = blow(g)
        local hard, n2 = blow(f)
        check(n1 == 3 and n2 == 3, "Wardbreak hits the whole party")
        check(soft / hard > 0.4 and soft / hard < 0.6, "half as hard after a cracked chest: " .. soft .. " against " .. hard)
        check(f.boss.chest == nil and f.boss.held and not g.boss.cracked, "the chest shuts after the blow, the ward still inside")

        -- a stun puts Wardbreak off; the chest stays open
        f = fight("galahad", { party, { "a" } })
        play(f, "flare")
        f.boss.skip = true
        f:act(GUARD)
        check(f.boss.chest == 344 and f.boss.telegraph == "wardbreak", "a stunned boss leaves its chest open")

        -- the heat of a long last phase: from its fourth round, half more each
        f = fight("galahad", { party, { "a" } })
        check(f:phaseHit() == 1, "no heat before the last phase")
        f.boss.hp, f.boss.maxHp = 1000, 4300
        f:checkPhase({})
        local seen = {}
        for r = 1, 6 do
            seen[r] = string.format("%.2f", f:phaseHit())
            for _, m in ipairs(f.party) do m.hp = m.maxHp end
            f.boss.telegraph = nil
            play(f, "ram")
        end
        check(table.concat(seen, " ") == "1.10 1.10 1.10 1.65 2.20 2.75", "hits by round of the last phase: " .. table.concat(seen, " "))
        check(DEF.speed < Bosses.byId.bone_colossus.speed, "it is the slowest boss")
    end

    -- the balance targets (owner, 2026-12-24): the average battle is 15 lives
    -- and 50 towers of 25 damage a second at rank II, spread over the armory
    local function scenarios()
        local ARRIVAL = { radiant = { 10, 6 }, shadow = { 10, 6 }, twilight = { 10, 7 } }
        local FLOOR = { 9, 5 }
        -- Zephyr with Lyra, accepted with the draft at 53% (owner, 2026-12-24)
        local TWICE = { zephyr = 60 }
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
            for i = 1, 50 do
                local t = arm[(i - 1) % #arm + 1]
                tw[i] = { dps = 25, rank = 2, kind = t.kind, type = t.id }
            end
            local wins, rounds, n = 0, 0, 0
            for pick = 1, #arm do
                for seed = 1, seeds do
                    local f = BossFight.new({ boss = "riftbreaker", hero = h.id, level = levels[1], spent = spentA,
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
            local lv = ARRIVAL[h.faction]
            local win, len = measure(h, lv, 60, 1)
            local low = measure(h, FLOOR, 60, 1)
            local twice = measure(h, lv, 40, 2)
            print(string.format("RIFT %-9s + %-9s L%d/L%d wins %3d%% in %4.1f rounds; L%d/L%d %3d%%; twice the health %2d%%",
                h.id, Party.default(h.id), lv[1], lv[2], win, len, FLOOR[1], FLOOR[2], low, twice))
            check(win >= 65, name .. ": wins " .. math.floor(win) .. "% (needs 65%)")
            check(low >= 65, name .. " at the lowest arrival levels: " .. math.floor(low) .. "% (needs 65%)")
            local cap = TWICE[h.id] or 50
            check(twice < cap, name .. ": beats twice its health in " .. math.floor(twice) .. "% (under " .. cap .. "%)")
            local q = fac[h.faction] or { n = 0, win = 0, len = 0 }
            fac[h.faction] = q
            q.n, q.win, q.len = q.n + 1, q.win + win, q.len + len
        end
        for _, id in ipairs(FACTIONS) do
            local q = fac[id]
            local len = q.len / q.n
            print(string.format("RIFT %-9s wins %.0f%% in %.1f rounds", id, q.win / q.n, len))
            check(len >= 8 and len <= 12, id .. ": " .. string.format("%.1f", len) .. " rounds (8 to 12)")
        end
    end

    local function screen()
        local Save = require 'systems.save'
        local BossState = require 'states.boss_fight'
        local Music = require 'systems.music'
        local Story = require 'data.story'
        local Theme = require 'systems.theme'
        local lines = Story.bosses.riftbreaker
        local TOWERS = { { "own" }, { "a", 40 }, { "b" } }
        local function open(hero, towers)
            local st = BossState.new(nil, { boss = "riftbreaker", hero = hero, partner = Party.default(hero), level = 10,
                lives = 15, towers = list(towers or TOWERS), towerPick = 1, faction = Heroes.get(hero).faction })
            st:enter()
            return st
        end
        local function texts(st)
            local out = {}
            for _, b in ipairs(st.beats or {}) do for _, e in ipairs(b.events) do out[#out + 1] = e.text end end
            return out
        end
        Save.setCurrentSlot(1)
        Save.updateFactionSelection("radiant")
        -- the start: told, the ward goes down, Galahad answers
        local s = open("galahad")
        check(s.music == "boss_world" and Music.TRACKS[s.music], "the fight has the world boss track")
        local t = texts(s)
        check(#s.beats == 3 and t[1] == lines.start[1] and t[2]:find("A falls silent", 1, true)
            and t[3] == Heroes.get("galahad").name .. ": " .. lines.start.galahad, "the first attempt: " .. table.concat(t, " / "))
        s:jNext()
        s:update(0.2)
        check(s:jPoseKey() == "devour" and s.poseCur == DEF.poses[1].devour, "it is seen eating the ward")
        s:jSkip()
        s:update(0.05)
        check(s:jPoseKey() == "rest", "then it rests")
        -- a second attempt, and Fight again, keep the ward and drop the lines
        local again = open("galahad")
        check(not again.fight.dialog and #texts(again) == 1 and texts(again)[1]:find("A falls silent", 1, true),
            "a second attempt shows only the ward: " .. table.concat(texts(again), " / "))
        again:jSkip()
        again:fightAgain()
        check(again.fight.boss.held and #texts(again) == 1, "and so does Fight again")
        -- no other tower: no ward, and no line about one
        Save.updateFactionSelection("shadow")
        check(#texts(open("malachi", { { "own" } })) == 0, "with no other tower nothing is swallowed or told")
        Save.updateFactionSelection("twilight")
        local font, long = Theme.font("body", 18), {}
        for m, set in pairs(lines) do
            for who, line in pairs(set) do
                local name = type(who) == "string" and (Heroes.get(who).name .. ": ") or ""
                if font:getWidth(name .. line) > BossState.jHelpWidth() then long[#long + 1] = m end
            end
        end
        check(#long == 0, "every line fits the message window: " .. table.concat(long, ", "))

        -- the open chest on the screen, and the longest tower names in it
        local h = open("zephyr", { { "own" }, { "a", 40 }, { "b" } })
        h:jSkip()
        local ev = h:withDialog(play(h.fight, "flare"))
        local told
        for i, e in ipairs(ev) do if e.kind == "warn" then told = ev[i + 1] end end
        check(told and told.text == lines.warn[1] and told.narration, "the first Flare has its line")
        h:update(0.05)
        check(h:jChestText() == "Chest open · 344 damage frees A", "the notice: " .. tostring(h:jChestText()))
        check(h:jPoseKey() == "warn", "in its warning pose")
        local ok, err = pcall(function() h:draw() end)
        check(ok, "the open chest draws: " .. tostring(err))
        local caps = Theme.font("capsSemi", 12)
        local worst = 0
        for _, id in ipairs(FACTIONS) do
            for _, tw in pairs(require('states.game').towersFor(id)) do
                local str = ("Chest open · 344 damage frees " .. (tw.name or "")):upper()
                worst = math.max(worst, caps:getWidth(str) + 1.5 * #str)
            end
        end
        check(worst > 0 and worst <= 450, "the notice fits every tower's name: " .. worst)
        h.fight:hurt(0, 500, {}, "Hit")
        check(h:jChestText() == "Chest cracked · Wardbreak hits half as hard", "then: " .. tostring(h:jChestText()))
        ok, err = pcall(function() h:draw() end)
        check(ok, "the cracked chest draws: " .. tostring(err))

        -- the last phase: it eats in its old look, then burns white-hot
        local f = h.fight
        f.boss.telegraph, f.boss.cracked = nil, nil
        f.boss.hp = math.floor(0.3 * f.boss.maxHp) + 1
        f.boss.phase = 2
        h:update(0.05)
        local bars = { members = {}, boss = f.boss.hp, shield = f.shield }
        for i, m in ipairs(f.party) do bars.members[i] = m.hp end
        ev = {}
        f:hurt(0, 60, ev, "Hit")
        f:checkPhase(ev)
        h:jStartPlayback(ev, bars)
        local poses = {}
        while h:jPlaying() do
            h:update(0.05)
            if poses[#poses] ~= h.poseCur then poses[#poses + 1] = h.poseCur end
        end
        local ate
        for i, p in ipairs(poses) do if p == DEF.poses[1].devour then ate = i end end
        check(ate and poses[#poses] == DEF.poses[3].rest, "it eats, then turns white-hot: " .. table.concat(poses, " "))
        f.boss.heat = 4
        ok, err = pcall(function() h:draw() end)
        check(ok, "the white-hot boss draws with its heat: " .. tostring(err))
        -- a Continue shows the ward it holds at once
        local back = BossState.new(nil, h.carry, json.decode(json.encode(f:snapshot())))
        back:enter()
        check(not back:jPlaying() and back.fight.boss.held, "Continue does not swallow again")
        ok, err = pcall(function() back:draw() end)
        check(ok, "and draws: " .. tostring(err))
    end

    -- the last wave of map 12, the fight, the results
    local function flow()
        local Save = require 'systems.save'
        local Levels = require 'data.levels'
        local Treasury = require 'systems.treasury'
        local BS = require 'systems.battle_save'
        local BossState = require 'states.boss_fight'
        local Story = require 'data.story'
        require('systems.prefs').set("autoCallWaves", false)
        Save.setCurrentSlot(1)
        Save.updateFactionSelection("shadow")
        Save.updateHeroSelection("vesper")
        for _, l in ipairs(Levels.list("shadow")) do Save.recordLevelResult(l.id, { victory = true, lives = 20, time = 60 }) end
        local g = require('states.game').new()
        g:setup(require('utils.selection').resolveFaction("shadow"), "vesper", "world_broken_wardline")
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
        check(getmetatable(s) == BossState and s.fight.bossId == "riftbreaker", "the last wave of map 12 leads to it")
        check(not g.isGameOver and #g.bossPending.carry.towers == 4, "with the towers that stand")
        while s.mode == "setup" do s.items[1].activate() end
        local held = s.fight.boss.held
        check(held and (held.name == "Soul Harvester" or held.name == "Magic Tower"),
            "it swallows a tower built in battle, by its name: " .. tostring(held and held.name))
        s:jSkip()
        check(BS.describe(BS.read()):find("Riftbreaker", 1, true) ~= nil, "the save names it: " .. tostring(BS.describe(BS.read())))
        local before = Treasury.balance()
        s.fight.boss.hp = 1
        s:playRound({ kind = "attack", target = 0 })
        check(s.fight.result == "win", "it falls")
        s:claimWin()
        local paid
        for _, l in ipairs(g.payout and g.payout.lines or {}) do if l[2] == "Riftbreaker" then paid = l[1] end end
        check(paid == 250 and Treasury.balance() >= before + 250, "the scroll pays 250 crowns for the Riftbreaker: " .. tostring(paid))
        require('systems.battle_results').prepare(g)
        local line = g.resultsData and g.resultsData.afterLine
        check(line == Story.world.maps[12].after, "and closes with map 12's line: " .. tostring(line))
        check(Save.isLevelCompleted("world_broken_wardline"), "map 12 is won for Shadow")
    end

    rules()
    scenarios()
    screen()
    flow()
end
