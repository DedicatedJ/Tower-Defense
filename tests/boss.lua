-- boss: the Bone Colossus fight (docs/DESIGN.md section 6). The rules
-- (systems/boss_fight.lua) with fixed seeds, the tuning scenarios, a save
-- mid-fight that resumes exactly, and the flow from the last wave of
-- Celestial Citadel through the fight to the results scroll.
-- Run with: love . --test boss
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check
    local BossFight = require 'systems.boss_fight'
    local Bosses = require 'data.bosses'
    local Policy = require 'tests.boss_policy'
    local json = require 'utils.json'

    local function towers(n, dps, rank)
        local out = {}
        for i = 1, n do out[i] = { dps = dps, rank = rank } end
        return out
    end
    local function fight(hero, opts)
        opts = opts or {}
        return BossFight.new({
            boss = opts.boss or "bone_colossus", hero = hero, level = opts.level or 5, lives = opts.lives or 15,
            towers = opts.towers or towers(20, 18, 1.5), faction = opts.faction or "radiant",
            supplies = opts.supplies or { repair_kit = 1, freeze_potion = 0 }, seed = opts.seed or 1,
        })
    end

    -- 1. Rules
    local function rules()
        local def = Bosses.forLevel("celestial_citadel")
        check(def and def.id == "bone_colossus", "Celestial Citadel ends in the Bone Colossus")
        check(def.reward.crowns == 100 and def.reward.xp == 150, "boss reward: 100 crowns, 150 experience")

        local f = fight("galahad", { lives = 15 })
        check(f.champ.shield == 150, "15 lives are 150 shield: " .. f.champ.shield)
        check(f.boss.hp == def.health, "boss starts at full health")

        -- Guard halves the next boss hit; a second Guard is refused
        local a, b = fight("galahad", { seed = 4, lives = 0 }), fight("galahad", { seed = 4, lives = 0 })
        a:act({ kind = "attack", target = 0 })
        b:act({ kind = "guard" })
        local lostA, lostB = a.champ.maxHp - a.champ.hp, b.champ.maxHp - b.champ.hp
        check(lostB < lostA * 0.65, "Guard about halves the slam: " .. lostA .. " vs " .. lostB)
        local g = fight("galahad")
        g:act({ kind = "guard" })
        g.champ.guard = true
        local _, ok = g:act({ kind = "guard" })
        check(ok == false, "a second Guard while one is up is refused")

        -- Repair Kit: +50 shield, one used
        local r = fight("galahad", { lives = 0, supplies = { repair_kit = 2 } })
        r.boss.skip = true -- keep the boss's hit out of the count
        r:act({ kind = "item", id = "repair_kit" })
        check(r.champ.shield == 50, "Repair Kit gives 50 shield: " .. r.champ.shield)
        check(r.supplies.repair_kit == 1, "one Repair Kit used")

        -- Freeze Potion: the boss loses its next turn, then shrugs off frost
        local z = fight("galahad", { supplies = { freeze_potion = 2 } })
        local hp = z.champ.hp + z.champ.shield
        local ev = z:act({ kind = "item", id = "freeze_potion" })
        local lost = false
        for _, e in ipairs(ev) do if e.kind == "stun" then lost = true end end
        check(lost and z.champ.hp + z.champ.shield == hp, "Freeze Potion: the boss loses its turn")
        check(z.boss.immune == BossFight.STUN_IMMUNE, "then it shrugs off stuns for 2 turns")
        local items = z:items()
        check(not items[2].ok and items[2].reason:find("shrugs off"), "a second potion is refused while immune")

        -- A warned Grave Quake comes next turn even through a stun and a phase change
        local q = fight("galahad", { towers = {}, lives = 0 })
        q.boss.step = 4 -- the warn
        q:act({ kind = "attack", target = 0 })
        check(q.boss.telegraph == "quake", "Bone Slam warns of the Grave Quake")
        q.boss.hp = math.floor(q.boss.maxHp * 0.59) -- into phase 2 on the next check
        q.boss.skip = true
        q:act({ kind = "attack", target = 0 })
        check(q.boss.phase == 2 and q.boss.telegraph == "quake", "the warned quake waits through a stun and a phase change")
        check(q:nextMove() == "quake", "next move is still the quake")

        -- Raise Dead brings Zombies; adds take hits and fall
        local d = fight("galahad", { towers = {} })
        d.boss.step = 2
        d:act({ kind = "attack", target = 0 })
        check(d:aliveAdds() == 2, "Raise Dead: two Zombies rise: " .. d:aliveAdds())
        check(#d:targets() == 3, "targets: the boss and two Zombies")
        d.adds[1].hp = 1
        d:act({ kind = "attack", target = 1 })
        check(d:aliveAdds() <= 1, "an attacked Zombie falls")

        -- Speed: Zephyr gets an extra turn about every 4th round
        local zp = BossFight.new({ boss = "bone_colossus", hero = "zephyr", level = 5, lives = 15, towers = {},
            faction = "twilight", seed = 2 })
        local extra = 0
        for _ = 1, 12 do
            for _, e in ipairs(zp:act({ kind = "attack", target = 0 })) do if e.kind == "extra" then extra = extra + 1 end end
            if zp.result then break end
        end
        check(extra >= 2 and extra <= 4, "Zephyr: an extra turn about every 4th round (" .. extra .. " in 12)")

        -- Warlord Grimtusk: the Shield Wall. meter = -99 keeps extra
        -- turns out of the count
        local function grim(seed, hero, supplies)
            local f = fight(hero or "malachi", { boss = "grimtusk", faction = "shadow", towers = {}, lives = 0,
                seed = seed or 1, supplies = supplies })
            f.meter = -99
            return f
        end
        check(Bosses.forLevel("necropolis").id == "grimtusk", "Necropolis ends in Warlord Grimtusk")
        check(Bosses.forLevel("nexus_of_balance").id == "elder_dragon", "Nexus of Balance ends in the Elder Dragon")
        local w = grim()
        check(w:wallUp(), "Grimtusk starts behind his Shield Wall")
        w:hurt(0, 100, {})
        local lostW = w.boss.maxHp - w.boss.hp
        check(lostW >= 45 and lostW <= 55 and w:wallUp(), "the wall halves a small hit and stays up: " .. (w.boss.maxHp - w.boss.hp))
        local hp0 = w.boss.hp
        w:hurt(0, 200, {})
        check(not w:wallUp() and hp0 - w.boss.hp >= 180, "a hit of 150 or more breaks it and lands in full: " .. (hp0 - w.boss.hp))
        w:act({ kind = "guard" })
        check(not w:wallUp(), "the wall stays down for a boss turn")
        w:act({ kind = "guard" })
        check(w:wallUp(), "the wall comes back after 2 boss turns")

        local fz = grim(1, "malachi", { freeze_potion = 1 })
        fz:act({ kind = "item", id = "freeze_potion" })
        check(not fz:wallUp() and fz.boss.wallDown == 1, "a Freeze Potion breaks the wall")
        local im = grim(1, "morgana")
        im.boss.immune = 2
        im:act({ kind = "ability", slot = 2, target = 0 })
        check(not im:wallUp(), "a stun he shrugs off still breaks the wall")

        local g2 = grim(3)
        g2.boss.hp = math.floor(g2.boss.maxHp * 0.49)
        g2:act({ kind = "guard" })
        check(g2.boss.phase == 2 and not g2:wallUp(), "under half health he goes berserk without the wall")
        check(g2:aliveAdds() == 1 and g2.adds[1].id == "shaman", "the Orc Shaman answers")
        g2.boss.hp = 1000
        g2.adds[1].hp = 9999 -- keep the Shaman standing
        g2:act({ kind = "guard" })
        check(g2.boss.hp == 1000 + math.floor(0.03 * g2.boss.maxHp + 0.5), "the Shaman mends him 3% a turn: " .. g2.boss.hp)

        local wc = grim(4)
        wc.boss.step = 3
        local hpA = wc.champ.hp
        wc:act({ kind = "guard" })
        check(wc.champ.hp == hpA and wc.boss.telegraph == "cleave", "War Cry: no hit, Cleave shown for next turn")
        local hpB = wc.champ.hp
        wc:act({ kind = "guard" })
        check(hpB - wc.champ.hp >= wc.hit * 0.8, "Cleave lands through a Guard: " .. (hpB - wc.champ.hp))

        -- Elder Dragon: Airborne halves Attack; Firestorm burns; Wisps swarm
        local function drag(seed)
            local f = fight("zephyr", { boss = "elder_dragon", faction = "twilight", towers = {}, lives = 0, seed = seed or 1 })
            f.meter = -99
            return f
        end
        local d1 = drag()
        local ground = d1:attackOn(0)
        d1.boss.hp = math.floor(d1.boss.maxHp * 0.6); d1.boss.phase = 2
        check(math.abs(d1:attackOn(0) - ground / 2) < 0.01, "Airborne: Attack on the dragon deals half")
        check(d1:attackOn(1) == d1:attackDamage(), "Airborne: Attack on an add is not halved")
        local d2 = drag(5)
        d2.boss.hp = math.floor(d2.boss.maxHp * 0.6); d2.boss.phase = 2; d2.boss.step = 2
        d2:act({ kind = "guard" })
        check(d2.boss.telegraph == "firestorm", "the dragon draws breath: Firestorm next")
        d2:act({ kind = "attack", target = 0 })
        check(d2.champ.burn ~= nil, "Firestorm leaves the champion burning")
        local d3 = drag(6)
        d3.boss.hp = math.floor(d3.boss.maxHp * 0.29); d3.boss.phase = 3; d3.boss.step = 1
        local hpD = d3.champ.hp
        d3:act({ kind = "guard" })
        check(d3:aliveAdds() == 3 and d3.champ.hp < hpD, "enraged: Wisps swarm in and the dragon claws too")
    end

    -- 2. Tuning scenarios (20 seeds each; the numbers in docs/DESIGN.md).
    -- One health per boss (owner, 2026-12-17): the damage champions must
    -- win with an average battle behind them; the support champions
    -- (Morgana, Lyra) need a strong battle behind them
    local function scenarios()
        local S = {
            avg = { "mid level, average battle", 5, 15, 20, 18, 1.5 },
            strong1 = { "level 1, strong battle", 1, 20, 35, 20, 2.5 },
            weak10 = { "level 10, weak battle", 10, 4, 6, 15, 1 },
            strong10 = { "level 10, strong battle", 10, 20, 35, 20, 2.5 },
        }
        -- boss, faction, champion, { scenario, wins needed of 20 }
        local plan = {
            { "bone_colossus", "radiant", "galahad", { { "avg", 16 }, { "strong1", 18 }, { "weak10", 16 } } },
            { "bone_colossus", "radiant", "celestia", { { "avg", 16 }, { "strong1", 18 }, { "weak10", 16 } } },
            { "grimtusk", "shadow", "malachi", { { "avg", 18 }, { "strong1", 18 }, { "weak10", 16 } } },
            { "grimtusk", "shadow", "morgana", { { "strong1", 18 }, { "strong10", 18 } } },
            { "elder_dragon", "twilight", "zephyr", { { "avg", 18 }, { "strong1", 18 }, { "weak10", 16 } } },
            { "elder_dragon", "twilight", "lyra", { { "strong1", 16 }, { "strong10", 18 } } },
        }
        for _, p in ipairs(plan) do
            for _, need in ipairs(p[4]) do
                local sc = S[need[1]]
                local wins, rounds = 0, 0
                for seed = 1, 20 do
                    local f = fight(p[3], { boss = p[1], faction = p[2], level = sc[2], lives = sc[3],
                        towers = towers(sc[4], sc[5], sc[6]), seed = seed })
                    if Policy.play(f, 300) == "win" then wins = wins + 1 end
                    rounds = rounds + f.round - 1
                end
                local avg = rounds / 20
                print(string.format("BOSS %-13s %-9s %-24s wins %2d/20  rounds %.1f", p[1], p[3], sc[1], wins, avg))
                check(wins >= need[2], p[1] .. " " .. p[3] .. " " .. sc[1] .. ": wins " .. wins .. " of 20 (needs " .. need[2] .. ")")
                check(avg >= 2 and avg <= 20, p[1] .. " " .. p[3] .. " " .. sc[1] .. ": about " .. string.format("%.1f", avg) .. " rounds")
            end
        end
        -- the same seed plays the same fight
        local a, b = fight("celestia", { seed = 9 }), fight("celestia", { seed = 9 })
        Policy.play(a); Policy.play(b)
        check(a.result == b.result and a.round == b.round and a.champ.hp == b.champ.hp, "a seed repeats its fight")
    end

    -- 3. A save mid-fight resumes exactly (through the JSON the save file uses)
    local function snapshots()
        local a = fight("galahad", { seed = 5 })
        for _ = 1, 6 do a:act(Policy.choose(a)) end
        local b = BossFight.restore(json.decode(json.encode(a:snapshot())))
        check(b.round == a.round and b.boss.hp == a.boss.hp and b.champ.hp == a.champ.hp, "restored fight matches")
        Policy.play(a); Policy.play(b)
        check(a.result == b.result and a.round == b.round and a.boss.hp == b.boss.hp and a.champ.hp == b.champ.hp,
            "a restored fight plays out the same: " .. tostring(a.result) .. " in " .. a.round .. " vs " .. tostring(b.result) .. " in " .. b.round)
    end

    -- 4. The flow in the game: last wave, fight, save, Continue, win, results
    local function flow()
        local Save = require 'systems.save'
        local BS = require 'systems.battle_save'
        local Treasury = require 'systems.treasury'
        local Selection = require 'utils.selection'
        local BossState = require 'states.boss_fight'
        require('systems.prefs').set("autoCallWaves", false)
        Save.setCurrentSlot(1)
        Save.updateFactionSelection("radiant")
        Save.updateHeroSelection("galahad")
        BS.clear()
        local p = Save.getCurrentProfile()
        p.supplies = p.supplies or {}
        p.supplies.repair_kit = 1
        Save.saveProfile(p, Save.activeSlot())

        local g = require('states.game').new()
        g:setup(Selection.resolveFaction("radiant"), "galahad", "celestial_citadel")
        Gamestate.switch(g)
        check(g.maxWaves == 13, "Celestial Citadel has 13 waves: " .. tostring(g.maxWaves))
        g.resources = 2000
        local ids = { "archer_tower", "light_bringer" }
        local k = 0
        for _, sp in ipairs(T.spots(g)) do
            if k < 4 and g:canPlaceTower(sp[1], sp[2]) then k = k + 1; g:placeTower(sp[1], sp[2], ids[(k - 1) % 2 + 1]) end
        end
        g.wave = g.maxWaves
        g.waveInProgress = true
        g:waveCleared()
        local s = Gamestate.current()
        check(getmetatable(s) == BossState, "the last wave leads to the boss fight")
        check(not g.isGameOver, "no victory yet")
        check(g.bossPending and #g.bossPending.carry.towers == 4, "the fight carries the 4 towers")
        check(g.bossPending.carry.lives == g.lives, "and the lives left")
        local snap = BS.read()
        check(snap and snap.boss and snap.boss.carry, "the save holds the pending fight")
        check(BS.describe(snap):find("Bone Colossus", 1, true), "Continue names the boss: " .. tostring(BS.describe(snap)))

        -- a turn, then the save holds the fight in progress
        s:play({ kind = "attack" }, 0)
        snap = BS.read()
        check(snap.boss.fight and snap.boss.fight.round == 2, "the fight saves after a turn")
        s:play({ kind = "item", id = "repair_kit" })
        check(Treasury.stock("repair_kit") == 0, "a Repair Kit used in the fight is spent")

        -- Continue: straight back into the fight
        local s2 = BS.resume()
        check(getmetatable(s2) == BossState, "Continue resumes the boss fight")
        check(s2.fight.round == s.fight.round and s2.fight.boss.hp == s.fight.boss.hp, "at the same round and health")
        Gamestate.switch(s2)
        local g2 = s2.game

        -- a loss: the save stays, with no fight in progress
        s2.fight.champ.hp, s2.fight.champ.shield = 1, 0
        s2.fight.boss.skip = false
        s2:play({ kind = "attack" }, 0)
        check(s2.fight.result == "loss" and s2.mode == "over", "the champion falls: defeat card")
        snap = BS.read()
        check(snap and snap.boss and snap.boss.fight == nil, "after a loss the save keeps the boss, ready to fight again")
        s2:fightAgain()
        check(not s2.fight.result and s2.fight.round == 1 and s2.mode == "menu", "Fight Again starts a fresh fight")

        -- a win: back to the battle, victory with the boss's reward
        local crownsBefore = Treasury.balance()
        s2.fight.boss.hp = 1
        s2:play({ kind = "attack" }, 0)
        check(s2.fight.result == "win" and s2.mode == "over", "the boss falls: victory card")
        s2:claimWin()
        check(Gamestate.current() == g2 and g2.isGameOver and g2.victory, "victory in the battle")
        local line
        for _, l in ipairs(g2.payout and g2.payout.lines or {}) do if l[2] == "Bone Colossus" then line = l end end
        check(line and line[1] == 100, "the results scroll pays 100 crowns for the Bone Colossus")
        local crownsAfter = Treasury.balance()
        check(crownsAfter - crownsBefore >= 60 + 100, "crowns paid: the victory and the boss: " .. (crownsAfter - crownsBefore))
        check(g2.heroReport and g2.heroReport.gained >= 150 + 40, "experience includes the boss's 150: " .. tostring(g2.heroReport and g2.heroReport.gained))
        check(not BS.exists(), "the save is cleared after the win")
        check(g2.result and g2.result.stars >= 1, "stars from the battle are granted")
    end

    rules()
    scenarios()
    snapshots()
    flow()
end
