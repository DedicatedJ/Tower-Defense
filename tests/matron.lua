-- matron: the Veil Matron fight (map 9; docs/DESIGN.md section 6). Hiding and
-- what still reaches her, her Wraiths, Chill, a save while she is hidden, her
-- lines, the screen, the way from the last wave to the results, and the
-- balance targets with fixed seeds.
-- Run with: love . --test matron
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
    local DEF = Bosses.byId.veil_matron
    local FACTIONS = { "radiant", "shadow", "twilight" }
    local GUARD = { { kind = "guard" }, { kind = "guard" }, { kind = "guard" } }

    local function tower(id, dps, rank)
        return { type = id, kind = "magic", dps = dps or 20, rank = rank or 1, rate = 1, name = id }
    end
    -- towers: a list of type ids; the first joins the party
    local function fight(hero, towers, opts)
        opts = opts or {}
        local list = {}
        for i, id in ipairs(towers) do list[i] = tower(id, opts.dps) end
        return BossFight.new({ boss = "veil_matron", hero = hero, level = opts.level or 10,
            partner = { hero = Party.default(hero), level = 5 }, lives = opts.lives or 15, towers = list,
            towerPick = opts.pick or 1, supplies = { repair_kit = 0, freeze_potion = 1 }, seed = opts.seed or 1 })
    end
    local function has(events, kind, text)
        for _, e in ipairs(events) do
            if (not kind or e.kind == kind) and (not text or tostring(e.text):find(text, 1, true)) then return e end
        end
        return nil
    end
    local function hide(f)
        f.boss.force = "shroud"
        return f:act(GUARD)
    end

    local function rules()
        check(Bosses.forLevel("world_veiled_heights") == DEF, "The Veiled Heights ends in the Veil Matron")
        check(Bosses.upcoming.veil_matron == nil, "she is no longer listed as art only")
        check(DEF.reward.crowns == 200 and DEF.reward.xp == 300, "200 crowns and 300 experience")
        -- the detecting towers of the fight are those of the battle
        local inBattle, inFight = {}, {}
        for _, fac in ipairs(FACTIONS) do
            for id, d in pairs(require('states.game').towersFor(fac)) do
                if d.special and d.special.detects then inBattle[#inBattle + 1] = id .. "=" .. tostring(d.name) end
            end
        end
        for id, name in pairs(BossFight.DETECTS) do inFight[#inFight + 1] = id .. "=" .. name end
        table.sort(inBattle); table.sort(inFight)
        check(table.concat(inBattle, ",") == table.concat(inFight, ","), "the same towers detect in battle and here: "
            .. table.concat(inBattle, ", "))

        -- Shroud: no hit, hidden for the whole next round, then Frost Embrace
        local f = fight("galahad", { "archer_tower", "archer_tower" })
        local ev = hide(f)
        check(not has(ev, "struck"), "Shroud does no damage")
        check(has(ev, "warn", "Frost Embrace next turn"), "it warns of Frost Embrace")
        check(f.boss.hidden and f.boss.telegraph == "embrace" and not f:seen(0), "with no detecting tower she is out of sight")
        local names = {}
        for _, o in ipairs(f:options()) do names[o.kind] = o end
        check(names.attack.text:find("no foe in sight", 1, true), "Attack says no foe is in sight: " .. names.attack.text)
        f.gauge = 1
        for _, o in ipairs(f:options()) do names[o.kind] = o end
        check(not names.limit.ok and names.limit.reason == "the boss is hidden", "the Volley waits, and says why")
        check(f:allowed({ kind = "limit" }) == false, "and cannot be forced")
        local potion = f:items()[2]
        check(not potion.ok and potion.reason == "the boss is hidden", "a Freeze Potion cannot be spent on her")
        check(#f:targets() == 0, "she is no target")
        local hp = f.boss.hp
        f.boss.burn = { dmg = 30, turns = 3 }
        ev = f:act({ { kind = "attack" }, { kind = "ability", slot = 1, target = 0 }, { kind = "attack" } })
        check(f.boss.hp < hp and hp - f.boss.hp <= 40, "only the burn already on her still hurts: " .. (hp - f.boss.hp))
        check(has(ev, "info", "only snow"), "an attack finds only snow")
        local embrace = has(ev, "struck", "Frost Embrace")
        check(embrace ~= nil, "Frost Embrace lands")
        check(not f.boss.hidden and f:seen(0), "then she is in sight again")

        -- every ability of every champion, cast while she is out of sight,
        -- leaves nothing on her
        local bad = {}
        for _, h in ipairs(Heroes.list) do
            for slot = 1, 3 do
                local x = fight(h.id, { h.faction == "shadow" and "magic_tower" or "archer_tower" })
                x.boss.hidden, x.boss.telegraph = true, "embrace"
                x:championTurn({ kind = "ability", slot = slot, target = 0 }, {}, 1)
                local b = x.boss
                if b.hp ~= b.maxHp or b.burn or b.slow or b.hex or b.skip or b.brittle or b.rot then
                    bad[#bad + 1] = h.id .. " " .. h.abilities[slot].name
                end
            end
        end
        check(#bad == 0, "no ability reaches her while she is out of sight: " .. table.concat(bad, ", "))
        -- and no tower special
        for id, sp in pairs(BossFight.SPECIALS) do
            if not BossFight.DETECTS[id] then
                local x = fight("galahad", { id })
                x.boss.hidden = true
                x:championTurn({ kind = "special" }, {}, 3)
                local b = x.boss
                if b.hp ~= b.maxHp or b.rot or b.brittle then bad[#bad + 1] = sp.name end
            end
        end
        check(#bad == 0, "and no tower special: " .. table.concat(bad, ", "))

        -- each detecting tower finds her, in the party or outside it
        for id, name in pairs(BossFight.DETECTS) do
            local a, b = fight("galahad", { id }), fight("galahad", { "archer_tower", id })
            hide(a); hide(b)
            check(a:seen(0) and b:seen(0) and a:detector() == name and b:detector() == name,
                "a " .. name .. " finds her, in the party or behind it")
            local before = a.boss.hp
            a:championTurn({ kind = "attack", target = 0 }, {}, 1)
            check(a.boss.hidden and a.boss.hp < before, "  and an attack lands")
            a.party[3].hp, a.party[3].down = 0, true
            check(not a:seen(0), "  once it is destroyed she is out of sight")
        end
        -- Smite keeps her found for the round, even if the tower then falls
        local s = fight("galahad", { "light_bringer" })
        hide(s)
        s:championTurn({ kind = "special" }, {}, 3)
        s.party[3].hp, s.party[3].down = 0, true
        check(s:seen(0), "Smite keeps her found after the Light Bringer falls")

        -- the Wraiths: at most two, out of single hits' reach, area hits land
        local w = fight("celestia", { "archer_tower" })
        w.boss.phase, w.boss.hp = 2, math.floor(w.boss.maxHp * 0.55)
        w.boss.force = "call"
        w:act(GUARD)
        check(#w.adds == 2 and w.adds[1].name == "Wraith" and w.adds[1].maxHp == 100, "she calls 2 Wraiths")
        check(#w:targets() == 1 and w:targets()[1].index == 0, "without a detecting tower they are no targets")
        w.adds[1].hp, w.adds[2].hp = 90, 90
        w:championTurn({ kind = "attack", target = 1 }, {}, 1)
        check(w.adds[1].hp == 90, "a single hit misses them")
        w.boss.hidden = true
        local nova
        for slot = 1, 3 do
            for _, e in ipairs(w:heroDef().abilities[slot].effects) do if e.kind == "nova" then nova = slot end end
        end
        if nova then
            w:championTurn({ kind = "ability", slot = nova }, {}, 1)
            check(w.adds[1].hp < 90 and w.adds[2].hp < 90, "an area effect reaches both, even while she is hidden")
        end
        w.boss.hidden = nil
        w.adds[1].hp, w.adds[2].hp = 90, 90
        w.towers[1] = tower("light_bringer")
        check(#w:targets() == 3, "a detecting tower shows them")
        w.boss.force = "call"
        local more = w:act(GUARD)
        check(#w.adds == 2 and has(more, "struck", "Veil Lash"), "with both standing she strikes instead")

        -- the last phase: every other turn, with a hit and a Chill
        local c = fight("celestia", { "light_bringer" })
        c.boss.phase, c.boss.hp = 3, math.floor(c.boss.maxHp * 0.25)
        local v1, v3 = c:speed(1), c:speed(3)
        local e1 = c:act(GUARD)
        check(has(e1, "struck", "Chill") and c.boss.hidden and c.boss.telegraph == "embrace", "Chill hits, and she vanishes")
        check(math.abs(c:speed(1) - v1 * 0.6) < 1e-6 and math.abs(c:speed(3) - v3 * 0.6) < 1e-6,
            "the whole party is 40% slower next round")
        for _, m in ipairs(c.party) do m.hp, m.down = m.maxHp, false end
        local e2 = c:act(GUARD)
        check(has(e2, "struck", "Frost Embrace") and not c.boss.hidden and c:speed(1) == v1, "Frost Embrace, and the Chill is over")
        for _, m in ipairs(c.party) do m.hp, m.down = m.maxHp, false end
        c:act(GUARD)
        check(c.boss.hidden and c.chill ~= nil, "and again: hidden every other turn")

        -- a save while she is hidden and the party chilled
        local r = BossFight.restore(json.decode(json.encode(c:snapshot())))
        check(r.boss.hidden and r.chill and r.chill.amount == 0.4 and r:speed(1) == c:speed(1), "a save keeps both")
        Policy.play(c, 400); Policy.play(r, 400)
        check(c.result == r.result and c.round == r.round and c.boss.hp == r.boss.hp, "and plays out the same")

        -- the lead's choices never run dry while she is hidden
        local d = fight("galahad", { "archer_tower" })
        hide(d)
        d.party[1].guard = true
        local n = 0
        for _, o in ipairs(d:options()) do if o.ok then n = n + 1 end end
        check(n > 0 and d:autoAction(1) ~= nil, "a guarded champion still has a command")
    end

    -- the balance targets (owner, 2026-12-24): the average battle is 15 lives
    -- and 32 towers of 25 damage a second at rank II, spread over the armory
    local function scenarios()
        local ARRIVAL = { radiant = { 10, 5 }, shadow = { 10, 5 }, twilight = { 10, 6 } }
        local FLOOR = { 8, 4 }
        local function armory(faction, blind)
            local list = {}
            for id, t in pairs(require('states.game').towersFor(faction)) do
                if not (blind and BossFight.DETECTS[id]) then
                    list[#list + 1] = { id = id, cost = t.cost or 0, kind = Enemy.damageKind(t.projectileType) or "magic" }
                end
            end
            table.sort(list, function(a, b)
                if a.cost ~= b.cost then return a.cost < b.cost end
                return a.id < b.id
            end)
            return list
        end
        -- share of fights won and the average rounds of the wins, over the picks
        local function play(h, levels, seeds, scale, blind)
            local arm, partner = armory(h.faction, blind), Heroes.get(Party.default(h.id))
            local spentA, spentB = Stats.autoSpend(h, levels[1]), Stats.autoSpend(partner, levels[2])
            local wins, rounds, n = 0, 0, 0
            for pick = 1, #arm do
                for seed = 1, seeds do
                    local tw = {}
                    for i = 1, 32 do
                        local t = arm[(i - 1) % #arm + 1]
                        tw[i] = { dps = 25, rank = 2, kind = t.kind, type = t.id }
                    end
                    local f = BossFight.new({ boss = "veil_matron", hero = h.id, level = levels[1], spent = spentA,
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
            local win, len = play(h, lv, 60, 1)
            local low = play(h, FLOOR, 40, 1)
            local blind, blindLen = play(h, lv, 40, 1, true)
            local twice = play(h, lv, 40, 2)
            print(string.format("MATRON %-9s + %-9s L%d/L%d wins %3d%% in %4.1f rounds; L%d/L%d %3d%%; no detecting tower %3d%% in %4.1f; twice the health %2d%%",
                h.id, Party.default(h.id), lv[1], lv[2], win, len, FLOOR[1], FLOOR[2], low, blind, blindLen, twice))
            check(win >= 65, name .. ": wins " .. math.floor(win) .. "% (needs 65%)")
            check(low >= 65, name .. " at the lowest arrival levels: " .. math.floor(low) .. "% (needs 65%)")
            check(twice < 50, name .. ": beats twice her health in " .. math.floor(twice) .. "% (under half)")
            check(blind <= win + 5, name .. ": no better off without a detecting tower")
            local q = fac[h.faction] or { n = 0, win = 0, len = 0, blind = 0, blindLen = 0 }
            fac[h.faction] = q
            q.n, q.win, q.len, q.blind, q.blindLen = q.n + 1, q.win + win, q.len + len, q.blind + blind, q.blindLen + blindLen
        end
        for _, id in ipairs(FACTIONS) do
            local q = fac[id]
            local len, blindLen = q.len / q.n, q.blindLen / q.n
            print(string.format("MATRON %-9s wins %.0f%% in %.1f rounds; no detecting tower %.0f%% in %.1f", id, q.win / q.n, len,
                q.blind / q.n, blindLen))
            check(len >= 8 and len <= 12, id .. ": " .. string.format("%.1f", len) .. " rounds (8 to 12)")
            check(blindLen > len + 0.5, id .. ": without a detecting tower the fight is longer: " .. string.format("%.1f", blindLen))
        end
    end

    local function screen()
        local Save = require 'systems.save'
        local BossState = require 'states.boss_fight'
        local Music = require 'systems.music'
        local Story = require 'data.story'
        local Theme = require 'systems.theme'
        local lines = Story.bosses.veil_matron
        local function open(hero, towers)
            local list = {}
            for i, id in ipairs(towers) do list[i] = tower(id) end
            local st = BossState.new(nil, { boss = "veil_matron", hero = hero, partner = Party.default(hero), level = 10,
                lives = 15, towers = list, towerPick = 1, faction = Heroes.get(hero).faction })
            st:enter()
            return st
        end
        Save.setCurrentSlot(1)
        Save.updateFactionSelection("twilight")
        -- her lines: hers at the start, the warning told, Lyra's answer at the end
        local s = open("lyra", { "crossbow_tower" })
        check(s.music == "boss_world" and Music.TRACKS[s.music], "the fight has the world boss track")
        check(s.fight.dialog and #s.beats == 1 and s.beats[1].events[1].text == "Veil Matron: " .. lines.start.boss,
            "she speaks first: " .. tostring(s.beats and s.beats[1] and s.beats[1].events[1].text))
        s:jSkip()
        local ev = s:withDialog({ { text = "x", kind = "warn", move = "embrace" } })
        check(#ev == 2 and ev[2].text == lines.warn[1] and ev[2].narration, "the first Shroud has its line")
        s.fight.result = "win"
        ev = s:withDialog({})
        check(#ev == 2 and ev[1].text == "Veil Matron: " .. lines.victory.boss and ev[2].text == "Lyra: " .. lines.victory.lyra,
            "she falls with her last line, and Lyra answers: " .. tostring(ev[2] and ev[2].text))
        check(not open("rowan", { "crossbow_tower" }).fight.dialog, "no second time for Twilight")
        local g = open("galahad", { "archer_tower" })
        check(g.fight.dialog, "Radiant hears her on its own first attempt")
        g:jSkip()
        local font, long = Theme.font("body", 18), {}
        for m, set in pairs(lines) do
            for who, line in pairs(set) do
                local name = who == "boss" and "Veil Matron: " or type(who) == "string" and (Heroes.get(who).name .. ": ") or ""
                if font:getWidth(name .. line) > BossState.jHelpWidth() then long[#long + 1] = m end
            end
        end
        check(#long == 0, "every line fits the message window: " .. table.concat(long, ", "))

        -- hidden on the screen: she fades once the round has played, shows
        -- herself on her own beat, and the notice says whether a tower finds her
        local function round(st, id)
            local f = st.fight
            f.boss.force = id
            local bars = { members = {}, boss = f.boss.hp, shield = f.shield }
            for i, m in ipairs(f.party) do bars.members[i] = m.hp end
            st:jStartPlayback(f:act(GUARD), bars)
        end
        round(g, "shroud")
        g:update(0.05)
        check(g.veil == "open" and g.veilA == 1, "while the round plays she is still there")
        g:jSkip()
        for _ = 1, 30 do g:update(0.05) end
        check(g.veil == "lost" and g.veilA < 0.2, "then she fades into the snow")
        check(g:jHiddenText() == "Hidden · no detecting tower stands", "the notice: " .. tostring(g:jHiddenText()))
        check(g:jPoseKey() == "warn", "in her warning pose")
        local ok, err = pcall(function() g:draw() end)
        check(ok, "the hidden boss draws: " .. tostring(err))
        round(g, nil)
        local shown = false
        while g:jPlaying() do
            g:update(0.05)
            if g.beats and g.beats[1] and g.beats[1].who == "boss" and g.veilA == 1 then shown = true end
        end
        check(shown, "she shows herself to strike")
        local h = open("vesper", { "soul_harvester" })
        h:jSkip()
        round(h, "shroud"); h:jSkip()
        for _ = 1, 30 do h:update(0.05) end
        check(h.veil == "found" and h.veilA == 0.5, "found by a tower she stays half seen")
        check(h:jHiddenText() == "Hidden · found by your Soul Harvester", "and the notice names it: " .. tostring(h:jHiddenText()))
        -- a Continue while she is hidden shows it from the first frame
        local back = BossState.new(nil, h.carry, json.decode(json.encode(h.fight:snapshot())))
        back:enter()
        back:update(0.01)
        check(back.veil == "found" and back.veilA == 0.5, "Continue shows her hidden at once")
        ok, err = pcall(function() back:draw() end)
        check(ok, "and draws: " .. tostring(err))
    end

    -- the last wave of map 9, the fight, the results
    local function flow()
        local Save = require 'systems.save'
        local Levels = require 'data.levels'
        local Treasury = require 'systems.treasury'
        local BS = require 'systems.battle_save'
        local BossState = require 'states.boss_fight'
        require('systems.prefs').set("autoCallWaves", false)
        Save.setCurrentSlot(1)
        Save.updateFactionSelection("shadow")
        Save.updateHeroSelection("vesper")
        for _, l in ipairs(Levels.list("shadow")) do Save.recordLevelResult(l.id, { victory = true, lives = 20, time = 60 }) end
        local g = require('states.game').new()
        g:setup(require('utils.selection').resolveFaction("shadow"), "vesper", "world_veiled_heights")
        Gamestate.switch(g)
        g.resources = 5000
        local k = 0
        for _, sp in ipairs(T.spots(g)) do
            if k < 3 and g:canPlaceTower(sp[1], sp[2]) then k = k + 1; g:placeTower(sp[1], sp[2], "soul_harvester") end
        end
        g.wave, g.waveInProgress = g.maxWaves, true
        g:waveCleared()
        local s = Gamestate.current()
        check(getmetatable(s) == BossState and s.fight.bossId == "veil_matron", "the last wave of map 9 leads to her")
        check(not g.isGameOver and #g.bossPending.carry.towers == 3, "with the towers that stand")
        while s.mode == "setup" do s.items[1].activate() end
        s:jSkip()
        check(s.fight:detector() == "Soul Harvester", "a Soul Harvester built in battle finds her: " .. tostring(s.fight:detector()))
        check(BS.describe(BS.read()):find("Veil Matron", 1, true) ~= nil, "the save names her: " .. tostring(BS.describe(BS.read())))
        local before = Treasury.balance()
        s.fight.boss.hp = 1
        s:playRound({ kind = "attack", target = 0 })
        check(s.fight.result == "win", "she falls")
        s:claimWin()
        local paid
        for _, l in ipairs(g.payout and g.payout.lines or {}) do if l[2] == "Veil Matron" then paid = l[1] end end
        check(paid == 200 and Treasury.balance() >= before + 200, "the scroll pays 200 crowns for the Veil Matron: " .. tostring(paid))
        check(Save.isLevelCompleted("world_veiled_heights"), "map 9 is won for Shadow")
        Save.updateFactionSelection("radiant")
        check(not Save.isLevelCompleted("world_veiled_heights"), "and only for Shadow")
    end

    rules()
    scenarios()
    screen()
    flow()
end
