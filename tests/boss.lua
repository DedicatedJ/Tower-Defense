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

    -- A faction's armory, cheapest first: the damage kind of each tower's
    -- shots (systems/enemy.lua), as the battle carries them into the fight
    local function armoryKinds(faction)
        local Enemy = require 'systems.enemy'
        local list = {}
        for id, t in pairs(require('states.game').towersFor(faction)) do
            list[#list + 1] = { id = id, cost = t.cost or 0, kind = Enemy.damageKind(t.projectileType) or "magic" }
        end
        table.sort(list, function(a, b)
            if a.cost ~= b.cost then return a.cost < b.cost end
            return a.id < b.id
        end)
        local kinds = {}
        for i, t in ipairs(list) do kinds[i] = t.kind end
        return kinds
    end
    -- n towers; with a faction, built evenly across its armory (so their
    -- shots match what that faction really builds), else all magic
    local function towers(n, dps, rank, faction)
        local kinds = faction and armoryKinds(faction) or { "magic" }
        local out = {}
        for i = 1, n do out[i] = { dps = dps, rank = rank, kind = kinds[(i - 1) % #kinds + 1] } end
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
        check(f.shield == 150, "15 lives are 150 shield: " .. f.shield)
        check(f.boss.hp == def.health, "boss starts at full health")

        -- Guard halves the next boss hit; a second Guard is refused
        local a, b = fight("galahad", { seed = 4, lives = 0 }), fight("galahad", { seed = 4, lives = 0 })
        a.boss.force, b.boss.force = "slam", "slam"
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
        check(r.shield == 50, "Repair Kit gives 50 shield: " .. r.shield)
        check(r.supplies.repair_kit == 1, "one Repair Kit used")

        -- Freeze Potion: the boss loses its next turn, then shrugs off frost
        local z = fight("galahad", { supplies = { freeze_potion = 2 } })
        local hp = z.champ.hp + z.shield
        local ev = z:act({ kind = "item", id = "freeze_potion" })
        local lost = false
        for _, e in ipairs(ev) do if e.kind == "stun" then lost = true end end
        check(lost and z.champ.hp + z.shield == hp, "Freeze Potion: the boss loses its turn")
        check(z.boss.immune == BossFight.STUN_IMMUNE, "then it shrugs off stuns for 2 turns")
        local items = z:items()
        check(not items[2].ok and items[2].reason:find("shrugs off"), "a second potion is refused while immune")

        -- A warned Grave Quake comes next turn even through a stun and a phase change
        local q = fight("galahad", { towers = {}, lives = 0 })
        q.boss.force = "warn"
        q:act({ kind = "attack", target = 0 })
        check(q.boss.telegraph == "quake", "Bone Slam warns of the Grave Quake")
        q.boss.hp = math.floor(q.boss.maxHp * 0.59) -- into phase 2 on the next check
        q.boss.skip = true
        q:act({ kind = "attack", target = 0 })
        check(q.boss.phase == 2 and q.boss.telegraph == "quake", "the warned quake waits through a stun and a phase change")
        check(q:nextMove() == "quake", "next move is still the quake")

        -- Raise Dead brings Zombies; adds take hits and fall
        local d = fight("galahad", { towers = {} })
        d.boss.force = "raise"
        d:act({ kind = "attack", target = 0 })
        check(d:aliveAdds() == 2, "Raise Dead: two Zombies rise: " .. d:aliveAdds())
        check(#d:targets() == 3, "targets: the boss and two Zombies")
        d.adds[1].hp = 1
        d.boss.force = "slam"
        d:act({ kind = "attack", target = 1 })
        check(d:aliveAdds() <= 1, "an attacked Zombie falls")

        -- Turn rules A: the boss picks in secret from a weighted pool
        local pf = fight("galahad", { towers = {}, seed = 11 })
        local seen = {}
        for _ = 1, 400 do
            local id = pf:chooseMove()
            seen[id] = (seen[id] or 0) + 1
        end
        check(seen.slam >= 160 and seen.slam <= 240 and seen.raise >= 70 and seen.warn >= 70 and seen.raise <= 130,
            "Colossus phase 1 picks Bone Slam about half the time: slam " .. seen.slam .. ", raise " .. tostring(seen.raise)
            .. ", warn " .. tostring(seen.warn))
        check(pf:nextMove() == nil, "an unwarned move stays secret")

        -- Speed order: the faster side acts first, ties to the champion
        local function firstText(ev)
            for _, e in ipairs(ev) do
                if e.kind == "order" then return "boss" end
                if e.kind == "hurt" then return "champion" end
                if e.kind == "struck" then return "boss" end
            end
        end
        local s1 = fight("galahad", { towers = {}, lives = 0, seed = 3 })
        s1.boss.force = "slam"
        check(s1:speed() > s1:bossSpeed() and firstText(s1:act({ kind = "attack", target = 0 })) == "champion",
            "Galahad (1.25) acts before the Bone Colossus (0.9)")
        local s2 = fight("morgana", { boss = "grimtusk", faction = "shadow", towers = {}, lives = 0, seed = 3, level = 1 })
        s2.boss.force = "axe"
        check(s2:speed() < s2:bossSpeed() and firstText(s2:act({ kind = "attack", target = 0 })) == "boss",
            "Grimtusk (1.35) acts before Morgana (1.25)")
        check(s2:firstFor({ kind = "guard" }) == "champion" and s2:firstFor({ kind = "item", id = "repair_kit" }) == "champion",
            "Guard and items always act first")
        s2.boss.slow = { amount = 0.3, turns = 2 }
        check(s2:firstFor({ kind = "attack" }) == "champion", "a slowed Grimtusk falls behind Morgana")
        s2.boss.slow = nil
        s2.bossSpeed = function(self) return self:speed() end
        check(s2:firstFor({ kind = "attack" }) == "champion", "a tie goes to the champion")
        s2.bossSpeed = nil

        -- A stun before the boss acts cancels this round's move; after, the next
        local st1 = fight("galahad", { towers = {}, lives = 0, seed = 5 })
        local hp1 = st1.champ.hp
        st1.boss.force = "slam"
        st1:act({ kind = "ability", slot = 3, target = 0 }) -- Judgment stuns
        check(st1.champ.hp == hp1 and st1.boss.immune == BossFight.STUN_IMMUNE, "Galahad first: Judgment cancels this round's Bone Slam")
        local st2 = fight("morgana", { boss = "grimtusk", faction = "shadow", towers = {}, lives = 0, seed = 5, level = 1 })
        st2.boss.wallDown = 9 -- keep the wall out of it
        local hp2 = st2.champ.hp
        st2.boss.force = "axe"
        st2:act({ kind = "ability", slot = 2, target = 0 }) -- Dark Binding stuns
        check(st2.champ.hp < hp2 and st2.boss.skip, "Grimtusk first: his Axe Blow lands, he loses the next turn")

        -- The Volley (limit break): Shadow's weakens the boss's next hit by 15%
        local sv = fight("malachi", { boss = "grimtusk", faction = "shadow", towers = towers(4, 18, 1), lives = 0, seed = 7 })
        local plain = fight("malachi", { boss = "grimtusk", faction = "shadow", towers = towers(4, 18, 1), lives = 0, seed = 7 })
        local _, refused = sv:act({ kind = "limit" })
        check(refused == false, "the Volley waits for a full gauge")
        sv.gauge, plain.gauge = 1, 1
        -- room for the whole Volley to land
        sv.boss.hp, sv.boss.maxHp, plain.boss.hp, plain.boss.maxHp = 5000, 5000, 5000, 5000
        sv.boss.force, plain.boss.force = "axe", "axe"
        local h1, h2, b1 = sv.champ.hp, plain.champ.hp, sv.boss.hp
        sv:act({ kind = "limit" }); plain:act({ kind = "attack", target = 0 })
        -- emptied, then refilled only by this round and the hit taken
        check(sv.gauge < plain.gauge and sv.gauge < 1 and b1 - sv.boss.hp >= sv:volley() * 0.4,
            "the Volley fires every tower and empties the gauge: " .. string.format("%.2f", sv.gauge))
        local l1, l2 = h1 - sv.champ.hp, h2 - plain.champ.hp
        check(l1 < l2 and l1 >= l2 * 0.6, "Malachi fires first, so Grimtusk's Axe Blow lands weakened: " .. l1 .. " vs " .. l2)

        -- Warlord Grimtusk: the Shield Wall
        local function grim(seed, hero, supplies)
            return fight(hero or "malachi", { boss = "grimtusk", faction = "shadow", towers = {}, lives = 0,
                seed = seed or 1, supplies = supplies })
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
        g2.boss.force = "call"
        g2:act({ kind = "guard" })
        check(g2.boss.phase == 2 and not g2:wallUp(), "under half health he goes berserk without the wall")
        check(g2:aliveAdds() == 1 and g2.adds[1].id == "shaman", "the Orc Shaman answers")
        local low = math.floor(g2.boss.maxHp * 0.3)
        g2.boss.hp = low
        g2.adds[1].hp = 9999 -- keep the Shaman standing
        g2:act({ kind = "guard" })
        check(g2.boss.hp == low + math.floor(0.03 * g2.boss.maxHp + 0.5), "the Shaman mends him 3% a turn: " .. g2.boss.hp)

        local wc = grim(4)
        wc.boss.force = "warcry"
        local hpA = wc.champ.hp
        wc:act({ kind = "guard" })
        check(wc.champ.hp == hpA and wc.boss.telegraph == "cleave", "War Cry: no hit, Cleave shown for next turn")
        local hpB = wc.champ.hp
        wc:act({ kind = "guard" })
        check(hpB - wc.champ.hp >= wc.hit * 0.8, "Cleave lands through a Guard: " .. (hpB - wc.champ.hp))

        -- Elder Dragon: Airborne halves Attack; Firestorm burns; Wisps swarm
        local function drag(seed)
            return fight("zephyr", { boss = "elder_dragon", faction = "twilight", towers = {}, lives = 0, seed = seed or 1 })
        end
        local d1 = drag()
        local ground = d1:attackOn(0)
        d1.boss.hp = math.floor(d1.boss.maxHp * 0.6); d1.boss.phase = 2
        check(math.abs(d1:attackOn(0) - ground / 2) < 0.01, "Airborne: Attack on the dragon deals half")
        check(d1:attackOn(1) == d1:attackDamage(), "Airborne: Attack on an add is not halved")
        local d2 = drag(5)
        d2.boss.hp = math.floor(d2.boss.maxHp * 0.6); d2.boss.phase = 2; d2.boss.force = "breath"
        d2:act({ kind = "guard" })
        check(d2.boss.telegraph == "firestorm", "the dragon draws breath: Firestorm next")
        d2:act({ kind = "attack", target = 0 })
        check(d2.champ.burn ~= nil, "Firestorm leaves the champion burning")
        local d3 = drag(6)
        d3.boss.hp = math.floor(d3.boss.maxHp * 0.29); d3.boss.phase = 3; d3.boss.force = "swarm"
        local hpD = d3.champ.hp
        d3:act({ kind = "guard" })
        check(d3:aliveAdds() == 3 and d3.champ.hp < hpD, "enraged: Wisps swarm in and the dragon claws too")
    end

    -- 1b. The party (owner, 2026-12-17): the lead, a partner, one tower
    local function party()
        -- the default partner by class (owner, 2026-12-17)
        local Party = require 'systems.party'
        local Stats = require 'systems.stats'
        check(Party.default("galahad") == "celestia", "a Tank lead gets the Healer")
        check(Party.default("celestia") == "galahad", "a Healer lead gets the Tank")
        check(Party.default("zephyr") == "lyra", "a Tank lead with no Healer gets the Bard")
        check(Party.default("lyra") == "zephyr", "a Bard lead gets the Tank")
        check(Party.default("malachi") == "ossian", "a damage lead gets the Tank: Ossian")
        check(Party.default("ossian") == "vesper", "Ossian, with no Healer, gets the Bard")
        check(Party.default("seraphiel") == "galahad", "Seraphiel gets the Tank")
        -- no Tank in the faction: the first other champion
        local oss = require('data.heroes').get("ossian")
        oss.class = "melee"
        check(Party.default("malachi") == "morgana", "no Tank in the faction: another champion")
        oss.class = "tank"
        local sp = Party.spec("lyra")
        check(sp and sp.level >= 1 and Stats.total(sp.spent) == Stats.points(sp.level), "a partner on Auto has its points placed")
        local function pf(seed)
            return BossFight.new({ boss = "bone_colossus", hero = "galahad", level = 1, spent = {},
                partner = { hero = "celestia", level = 1, spent = {} }, towers = towers(3, 18, 1, "radiant"),
                towerPick = 1, lives = 0, faction = "radiant", seed = seed or 1 })
        end
        local f = pf()
        check(#f.party == 3 and f.party[2].heroId == "celestia" and f.party[3].kind == "tower" and #f.towers == 2,
            "party: Galahad, Celestia and a tower; the other 2 towers fill the gauge")
        f.boss.force = "slam"
        f:act({})
        local order = table.concat((function() local o = {} for _, w in ipairs(f.order) do o[#o + 1] = tostring(w) end return o end)(), ",")
        check(order == "2,1,3,boss", "Speed order: Celestia 1.43, Galahad 1.25, the tower 1.0, the Colossus 0.9: " .. order)
        check(f.gauge >= BossFight.LIMIT_PER_ROUND, "the gauge fills each round: " .. f.gauge)
        -- the same rate with 1 tower outside or 10 (owner, 2026-12-17)
        local function fill(n)
            local g = BossFight.new({ boss = "bone_colossus", hero = "galahad", level = 1, spent = {},
                towers = towers(n, 18, 1, "radiant"), lives = 50, faction = "radiant", seed = 3 })
            g.boss.force = "raise"
            g:act({ kind = "guard" })
            return g.gauge, g.shield
        end
        local g1, s1 = fill(1)
        local g10, s10 = fill(10)
        check(math.abs(g1 - g10) < 1e-9, "more towers do not fill it faster: " .. g1 .. " vs " .. g10)
        local f2 = pf(2)
        f2.boss.force = "slam"
        f2:act({ [3] = { kind = "guard" } })
        check(f2.order[1] == 3, "Guard acts first, even for the slowest member")

        -- A Tank on Guard covers: the slam lands on Galahad whoever it aims at
        local covered = 0
        for seed = 1, 8 do
            local c = pf(seed)
            c.boss.force = "slam"
            local ev = c:act({ [1] = { kind = "guard" } })
            for _, e in ipairs(ev) do
                if e.kind == "struck" and e.actor == "boss" and e.member == 1 then covered = covered + 1 end
            end
        end
        check(covered == 8, "Galahad on Guard takes every Bone Slam: " .. covered .. " of 8")

        -- Grave Quake hits the whole party
        local q = pf(3)
        q.boss.force = "warn"
        q:act({ [1] = { kind = "attack", target = 0 } })
        local hitMembers = {}
        for _, e in ipairs(q:act({ [1] = { kind = "attack", target = 0 } })) do
            if e.kind == "struck" and e.actor == "boss" then hitMembers[e.member] = true end
        end
        check(hitMembers[1] and hitMembers[2] and hitMembers[3], "Grave Quake strikes every member")

        -- A fallen member is out; the fight goes on while a champion stands
        local d = pf(4)
        d.party[2].hp, d.party[2].down = 0, true
        d.boss.force = "slam"
        d:act({})
        check(d.result == nil and #d.order == 3, "Celestia down: the fight goes on without her")
        d.party[1].hp, d.party[1].down = 0, true
        d.boss.force = "slam"
        d:act({})
        check(d.result == "loss", "every champion down is a loss, even with the tower standing")

        -- A party fight saves and resumes exactly
        local a = pf(6)
        for _ = 1, 3 do a:act({}) end
        local b = BossFight.restore(json.decode(json.encode(a:snapshot())))
        check(#b.party == 3 and b.party[3].kind == "tower" and b.party[2].hp == a.party[2].hp and math.abs(b.gauge - a.gauge) < 1e-9,
            "a party fight restores: " .. tostring(b.party[2].hp) .. "/" .. tostring(a.party[2].hp) .. " gauge " .. tostring(b.gauge) .. "/" .. tostring(a.gauge))
        for _ = 1, 4 do a:act({}); b:act({}) end
        check(a.boss.hp == b.boss.hp and a.party[1].hp == b.party[1].hp, "and plays out the same")

        -- A save from before the party: one champion, its own shield
        local old = { bossId = "bone_colossus", heroId = "galahad", level = 1, faction = "radiant", towers = {},
            supplies = {}, rng = 5, lives = 3, hit = 76, addHits = { zombie = 13 },
            champ = { hp = 300, maxHp = 480, shield = 30, cooldowns = { 0, 1, 0 }, guard = false, buffs = {} },
            boss = { hp = 2000, maxHp = 3000, phase = 1, immune = 0, skip = false }, adds = {}, round = 4 }
        local o = BossFight.restore(old)
        check(#o.party == 1 and o.champ.heroId == "galahad" and o.champ.hp == 300 and o.shield == 30,
            "a save from before the party restores as a party of one")
        o:act({ kind = "attack", target = 0 })
        check(o.round == 5, "and plays on")
    end

    -- 1c. Tower specials (owner, 2026-12-17): a third command from the
    -- tower's battle special, in DESIGN's table
    local function specials()
        local Tower = require 'systems.tower'
        if not Tower.initialized then Tower.init() end
        local want = {
            archer_tower = "Arrow Storm", cannon_tower = "Breaching Shot", holy_guardian = "Sanctuary",
            light_bringer = "Smite", magic_tower = "Arcane Lance", frost_tower = "Brittle Frost",
            soul_harvester = "Soul Siphon", void_walker = "Void Rot", crossbow_tower = "Rapid Bolts",
            bombard_tower = "Heavy Shell", balance_keeper = "Even the Scales", harmony_weaver = "Resonance",
        }
        local turns = { holy_guardian = 4, frost_tower = 4, void_walker = 4, harmony_weaver = 4 }
        local n = 0
        for _, fac in ipairs({ Tower.HUMAN, Tower.ELF, Tower.DWARF }) do
            for id in pairs(fac) do
                n = n + 1
                local sp = BossFight.SPECIALS[id]
                check(sp and sp.name == want[id] and sp.turns == (turns[id] or 3),
                    id .. ": special " .. tostring(sp and sp.name) .. ", cooldown " .. tostring(sp and sp.turns))
            end
        end
        check(n == 12, "every one of the 12 towers has a special: " .. n)

        -- Galahad and one tower (slot 2); 2 Zombies stand unless told not to
        local function sf(ttype, o)
            o = o or {}
            local f = BossFight.new({ boss = o.boss or "bone_colossus", hero = "galahad", level = 1, spent = {},
                towers = { { dps = 20, rank = 1, kind = o.kind or "physical", name = "T", type = ttype } },
                towerPick = 1, lives = 0, faction = "radiant", seed = o.seed or 1 })
            if not o.noAdds then
                for _ = 1, 2 do
                    f.adds[#f.adds + 1] = { id = "zombie", name = "Zombie", hp = 500, maxHp = 500 }
                end
            end
            return f
        end
        -- the boss does nothing this round: a raise with no room still
        -- strikes, so the boss loses its turn instead
        local function quiet(f) f.boss.skip = true end
        local function hits(ev, i)
            local out = { boss = 0, adds = {} }
            for _, e in ipairs(ev) do
                if e.kind == "hurt" and e.actor == i then
                    if (e.target or 0) == 0 then out.boss = out.boss + e.amount
                    else out.adds[e.target] = (out.adds[e.target] or 0) + e.amount end
                end
            end
            return out
        end
        local function near(v, want, why)
            check(v >= math.floor(want * 0.9) - 1 and v <= math.ceil(want * 1.1) + 1,
                why .. ": " .. v .. " (about " .. math.floor(want + 0.5) .. ")")
        end

        -- the menu: Fire, the special, Shield; cooldown in rounds
        local f = sf("archer_tower")
        local opts = f:options(2)
        check(opts[1].label == "Fire" and opts[2].kind == "special" and opts[2].label == "Arrow Storm"
            and opts[2].key == "Q" and opts[2].ok and opts[3].label == "Shield",
            "a tower's menu: Fire, Arrow Storm, Shield")
        check(#f:options(1) > 0 and (function() for _, o in ipairs(f:options(1)) do if o.kind == "special" then return false end end return true end)(),
            "a champion has no special")
        local fire = f:attackDamage(2)
        check(fire == 60, "Fire is 3x the tower's damage a second: " .. fire)
        quiet(f)
        local h = hits(f:act({ [1] = { kind = "guard" }, [2] = { kind = "special" } }), 2)
        near(h.boss, fire * f:resist("physical"), "Arrow Storm on the boss, after Armor")
        near(h.adds[1] or 0, fire, "Arrow Storm on the first add")
        near(h.adds[2] or 0, fire, "and on the second")
        local o2 = f:options(2)[2]
        check(not o2.ok and o2.turns == 2, "after a round it is ready in 2 turns: " .. tostring(o2.turns))
        check(not f:allowed({ kind = "special" }, 2), "and cannot be used")
        quiet(f); f:act({ [1] = { kind = "guard" }, [2] = { kind = "attack", target = 0 } })
        quiet(f); f:act({ [1] = { kind = "guard" }, [2] = { kind = "attack", target = 0 } })
        check(f:allowed({ kind = "special" }, 2), "ready again on the fourth round (3 rounds, as abilities count)")

        -- Breaching Shot: 2x Fire, breaks Grimtusk's Shield Wall however small
        local g = sf("cannon_tower", { boss = "grimtusk", noAdds = true })
        check(g:wallUp(), "Grimtusk starts behind the Shield Wall")
        quiet(g)
        local ev = g:act({ [1] = { kind = "guard" }, [2] = { kind = "special" } })
        local broke = false
        for _, e in ipairs(ev) do if e.wall == false then broke = true end end
        check(broke and not g:wallUp(), "Breaching Shot breaks the Shield Wall")
        near(hits(ev, 2).boss, 2 * fire * g:resist("physical"), "Breaching Shot: 2x Fire, not halved")
        local g2 = sf("archer_tower", { boss = "grimtusk", noAdds = true })
        quiet(g2)
        g2:act({ [1] = { kind = "guard" }, [2] = { kind = "special" } })
        check(g2:wallUp(), "a smaller hit leaves the wall up")

        -- Sanctuary: the party takes 20% less this round and the next
        local function slamOn(ttype, special)
            local x = sf(ttype, { noAdds = true, seed = 7 })
            x.boss.force = "slam"
            local total = 0
            for _, e in ipairs(x:act({ [1] = { kind = "attack", target = 0 }, [2] = special and { kind = "special" } or { kind = "guard" } })) do
                if e.kind == "struck" and e.actor == "boss" then total = total + e.amount end
            end
            return total, x
        end
        local plain = slamOn("holy_guardian", false)
        local cut, sx = slamOn("holy_guardian", true)
        check(sx.buffs.sanctuary and sx.buffs.sanctuary.cut == 0.2, "Sanctuary is up")
        check(cut < plain, "Sanctuary: the slam lands softer: " .. cut .. " vs " .. plain)
        check(sx.buffs.sanctuary and sx.buffs.sanctuary.turns == 1, "and lasts into the next round")
        quiet(sx); sx:act({ [1] = { kind = "guard" }, [2] = { kind = "attack", target = 0 } })
        check(not sx.buffs.sanctuary, "then ends")

        -- Smite: 2.5x Fire on the boss
        local s = sf("light_bringer", { noAdds = true })
        quiet(s)
        near(hits(s:act({ [1] = { kind = "guard" }, [2] = { kind = "special" } }), 2).boss,
            2.5 * fire * s:resist("physical"), "Smite: 2.5x Fire")

        -- Arcane Lance: 2x Fire that ignores half the Ward
        local a = sf("magic_tower", { noAdds = true, kind = "magic", boss = "elder_dragon" })
        quiet(a)
        local ward = Bosses.byId.elder_dragon.ward
        near(hits(a:act({ [1] = { kind = "guard" }, [2] = { kind = "special" } }), 2).boss,
            2 * fire * (1 - ward * 0.5), "Arcane Lance: 2x Fire through half the Ward")

        -- Brittle Frost: Fire, then 15% more for 2 rounds
        local b = sf("frost_tower", { noAdds = true, kind = "magic" })
        quiet(b)
        b:act({ [1] = { kind = "guard" }, [2] = { kind = "special" } })
        check(b.boss.brittle and b.boss.brittle.mult == 1.15 and b.boss.brittle.turns == 1, "Brittle Frost: the boss is brittle into the next round")
        quiet(b)
        near(hits(b:act({ [1] = { kind = "guard" }, [2] = { kind = "attack", target = 0 } }), 2).boss,
            fire * b:resist("magic") * 1.15, "a hit on a brittle boss deals 15% more")
        check(not b.boss.brittle, "brittle ends after 2 rounds")

        -- Soul Siphon: the most hurt member heals half of what lands
        local so = sf("soul_harvester", { noAdds = true, kind = "magic" })
        so.party[1].hp = 100
        quiet(so)
        local sev = so:act({ [1] = { kind = "guard" }, [2] = { kind = "special" } })
        local landed, healed = hits(sev, 2).boss, 0
        for _, e in ipairs(sev) do if e.kind == "heal" and e.member == 1 then healed = e.amount end end
        check(healed == math.floor(landed * 0.5 + 0.5), "Soul Siphon heals Galahad half of " .. landed .. ": " .. healed)

        -- Void Rot: half a Fire a round for 3 rounds
        local v = sf("void_walker", { noAdds = true, kind = "magic" })
        local rot = 0
        for r = 1, 4 do
            quiet(v)
            for _, e in ipairs(v:act({ [1] = { kind = "guard" }, [2] = r == 1 and { kind = "special" } or { kind = "guard" } })) do
                if e.kind == "hurt" and e.text:find("^Void Rot:") then rot = rot + 1 end
            end
        end
        check(rot == 3 and not v.boss.rot, "Void Rot burns 3 rounds: " .. rot)

        -- Rapid Bolts: 3 hits of 0.8x Fire, adds first
        local c = sf("crossbow_tower")
        c.adds[1].hp = 30
        quiet(c)
        local bolts = {}
        for _, e in ipairs(c:act({ [1] = { kind = "guard" }, [2] = { kind = "special" } })) do
            if e.kind == "hurt" and e.actor == 2 then bolts[e.target or 0] = (bolts[e.target or 0] or 0) + 1 end
        end
        check(bolts[1] == 1 and bolts[2] == 2 and not bolts[0] and #c.adds == 1,
            "Rapid Bolts: one fells the first add, two hit the second: " .. tostring(bolts[1]) .. ", " .. tostring(bolts[2]))
        local c2 = sf("crossbow_tower", { noAdds = true })
        quiet(c2)
        near(hits(c2:act({ [1] = { kind = "guard" }, [2] = { kind = "special" } }), 2).boss,
            3 * 0.8 * fire * c2:resist("physical"), "with no adds, all 3 at the boss")

        -- Heavy Shell: 1.5x on the boss, half a Fire on every add
        local hs = sf("bombard_tower")
        quiet(hs)
        local hh = hits(hs:act({ [1] = { kind = "guard" }, [2] = { kind = "special" } }), 2)
        near(hh.boss, 1.5 * fire * hs:resist("physical"), "Heavy Shell on the boss")
        near(hh.adds[1] or 0, 0.5 * fire, "Heavy Shell splash on an add")

        -- Even the Scales: 3x above 70% health, else 1.5x
        local es = sf("balance_keeper", { noAdds = true, kind = "magic" })
        quiet(es)
        near(hits(es:act({ [1] = { kind = "guard" }, [2] = { kind = "special" } }), 2).boss,
            3 * fire * es:resist("magic"), "Even the Scales on a healthy boss: 3x")
        local el = sf("balance_keeper", { noAdds = true, kind = "magic" })
        el.boss.hp = math.floor(el.boss.maxHp * 0.65)
        el.boss.phase = 2
        quiet(el)
        near(hits(el:act({ [1] = { kind = "guard" }, [2] = { kind = "special" } }), 2).boss,
            1.5 * fire * el:resist("magic") * (Bosses.byId.bone_colossus.phases[2].takenMult or 1),
            "below 70%: 1.5x")

        -- Resonance: the party's hits deal 15% more this round and the next
        local rs = sf("harmony_weaver", { noAdds = true, kind = "magic" })
        local before = rs:attackDamage(1)
        quiet(rs)
        rs:act({ [1] = { kind = "guard" }, [2] = { kind = "special" } })
        check(math.abs(rs:attackDamage(1) - before * 1.15) < 1e-6, "Resonance: Galahad hits 15% harder next round")

        -- Auto: the special when ready; Sanctuary waits for a warned big move
        local au = sf("archer_tower")
        check(au:autoAction(2).kind == "special", "a tower on Auto uses its special when ready")
        local ag = sf("holy_guardian")
        check(ag:autoAction(2).kind == "attack", "Sanctuary on Auto waits")
        ag.boss.telegraph = "quake"
        check(ag:autoAction(2).kind == "special", "and comes up for a warned big move")

        -- a tower from an old save (no type) has no special; a save keeps it
        local old = sf(nil)
        check(old:special(2) == nil and #old:options(2) == 2, "a tower with no type: Fire and Shield only")
        local sv = sf("frost_tower", { noAdds = true })
        quiet(sv)
        sv:act({ [1] = { kind = "guard" }, [2] = { kind = "special" } })
        local rv = BossFight.restore(json.decode(json.encode(sv:snapshot())))
        check(rv.party[2].type == "frost_tower" and rv.party[2].cooldowns[1] == sv.party[2].cooldowns[1]
            and rv.boss.brittle and rv.boss.brittle.mult == 1.15, "a save keeps the tower's type, cooldown and brittle")
    end

    -- 2. Arrival-party balance (owner, 2026-12-18; 100-seed numbers in
    -- docs/DESIGN.md). Every champion leads its default partner and one
    -- tower at the levels it arrives at the boss (Bone Colossus L5/L2 since
    -- 2026-12-23, L4/L2 before; Grimtusk L4/L2, Elder Dragon L6/L2), points
    -- placed by Auto, an
    -- average battle behind them (15 lives, 20 towers of 18 dps at rank 1.5
    -- from the real armory, typed, so tower specials are on). Each of the 4
    -- cheapest towers takes a turn as the party's tower.
    -- Targets at the boss's health: 6 to 8 rounds for each faction and the
    -- factions close; at twice its health every tower pick wins under half
    -- its fights. Floor: a player who skips kills arrives at L4/L2 for every
    -- boss, and every default party must still win there (owner, 2026-12-18).
    -- Fixed health only, no bisection (that stays in the measurement
    -- scripts). SEEDS seeds a pick: 100, as the tuning numbers (the suite
    -- still runs in about 6 s).
    local function scenarios()
        local Party = require 'systems.party'
        local Heroes = require 'data.heroes'
        local Stats = require 'systems.stats'
        local Enemy = require 'systems.enemy'
        local SEEDS = 100
        local ARRIVAL = { radiant = { 5, 2 }, shadow = { 4, 2 }, twilight = { 6, 2 } }
        local FLOOR = { 4, 2 }
        for _, id in ipairs({ "radiant", "shadow", "twilight" }) do
            print("ARMORY " .. id .. ": " .. table.concat(armoryKinds(id), ", "))
        end
        local home = {}
        for _, b in ipairs(Bosses.list) do home[b.faction] = b.id end
        -- a faction's armory, cheapest first, with each tower's type id
        local function armory(faction)
            local list = {}
            for id, t in pairs(require('states.game').towersFor(faction)) do
                list[#list + 1] = { id = id, cost = t.cost or 0, kind = Enemy.damageKind(t.projectileType) or "magic" }
            end
            table.sort(list, function(a, b)
                if a.cost ~= b.cost then return a.cost < b.cost end
                return a.id < b.id
            end)
            return list
        end
        -- The balance bot's real carry at each boss map (its CARRY lines,
        -- 2026-12-23, BOT_SEED 1; owner: a tripwire only, not a tuning
        -- target): raised and mixed towers (tests/build_bot.lua). A snapshot,
        -- highest rank of each type first.
        local BOT_CARRY = {
            radiant = { lives = 20, groups = {
                { type = "light_bringer", kind = "magic", dps = 16.36, rate = 0.909, rank = 1, n = 6 },
                { type = "archer_tower", kind = "physical", dps = 26.67, rate = 1.111, rank = 2, n = 9 },
                { type = "cannon_tower", kind = "physical", dps = 35.14, rate = 0.541, rank = 2, n = 4 },
                { type = "holy_guardian", kind = "magic", dps = 12.73, rate = 0.909, rank = 1, n = 1 },
                { type = "archer_tower", kind = "physical", dps = 15, rate = 1, rank = 1, n = 3 } } },
            shadow = { lives = 20, groups = {
                { type = "magic_tower", kind = "magic", dps = 29.09, rate = 0.909, rank = 2, n = 11 },
                { type = "soul_harvester", kind = "magic", dps = 21.18, rate = 1.176, rank = 2, n = 9 },
                { type = "frost_tower", kind = "magic", dps = 10, rate = 1, rank = 1, n = 3 },
                { type = "magic_tower", kind = "magic", dps = 16.67, rate = 0.833, rank = 1, n = 1 } } },
            twilight = { lives = 20, groups = {
                { type = "crossbow_tower", kind = "physical", dps = 26.67, rate = 2.222, rank = 2, n = 11 },
                { type = "balance_keeper", kind = "magic", dps = 27.37, rate = 1.053, rank = 2, n = 7 },
                { type = "harmony_weaver", kind = "magic", dps = 12.73, rate = 0.909, rank = 1, n = 1 },
                { type = "bombard_tower", kind = "physical", dps = 14, rate = 0.4, rank = 1, n = 2 },
                { type = "crossbow_tower", kind = "physical", dps = 16, rate = 2, rank = 1, n = 2 } } },
        }
        -- the party's tower: the first of each carried type in turn
        local function carryPicks(faction)
            local picks, i, had = {}, 1, {}
            for _, g in ipairs(BOT_CARRY[faction].groups) do
                if not had[g.type] then picks[#picks + 1] = { i = i, id = g.type } end
                had[g.type], i = true, i + g.n
            end
            return picks
        end
        local function partyFight(lead, levels, pick, seed, scale, bot)
            local h = Heroes.get(lead)
            local partner = Heroes.get(Party.default(lead))
            local arm = armory(h.faction)
            local tw, lives = {}, 15
            if bot then
                local c = BOT_CARRY[h.faction]
                for _, g in ipairs(c.groups) do
                    for _ = 1, g.n do tw[#tw + 1] = { dps = g.dps, rank = g.rank, kind = g.kind, type = g.type, rate = g.rate } end
                end
                lives, pick = c.lives, carryPicks(h.faction)[pick].i
            else
                for i = 1, 20 do local t = arm[(i - 1) % #arm + 1]; tw[i] = { dps = 18, rank = 1.5, kind = t.kind, type = t.id } end
            end
            local f = BossFight.new({ boss = home[h.faction], hero = lead, level = levels[1], spent = Stats.autoSpend(h, levels[1]),
                partner = { hero = partner.id, level = levels[2], spent = Stats.autoSpend(partner, levels[2]) },
                towers = tw, towerPick = pick, lives = lives, faction = h.faction,
                supplies = { repair_kit = 1, freeze_potion = 0 }, seed = seed })
            local hp = math.floor(f.boss.maxHp * (scale or 1) + 0.5)
            f.boss.hp, f.boss.maxHp = hp, hp
            return f
        end
        -- wins and average rounds of the wins over the 4 picks; wins at
        -- twice the health per pick
        local function play(lead, levels, twice, bot)
            local arm = armory(Heroes.get(lead).faction)
            local wins, rounds, twiceWins = 0, 0, {}
            local npick = bot and #carryPicks(Heroes.get(lead).faction) or 4
            for pick = 1, npick do
                local tw = 0
                for seed = 1, SEEDS do
                    local f = partyFight(lead, levels, pick, seed, 1, bot)
                    if Policy.play(f, 400) == "win" then wins = wins + 1; rounds = rounds + f.round - 1 end
                    if twice and Policy.play(partyFight(lead, levels, pick, seed, 2), 400) == "win" then tw = tw + 1 end
                end
                twiceWins[pick] = { id = arm[pick].id, wins = tw }
            end
            return wins, wins > 0 and rounds / wins or 0, twiceWins, npick * SEEDS
        end
        local fights = 4 * SEEDS
        local byFaction = {}
        for _, h in ipairs(Heroes.list) do
            local levels = ARRIVAL[h.faction]
            local name = h.id .. " and " .. Party.default(h.id)
            local wins, avg, twice = play(h.id, levels, true)
            local tw = {}
            for _, t in ipairs(twice) do tw[#tw + 1] = t.id .. " " .. t.wins end
            print(string.format("PARTY %-13s L%d %-9s + %-9s L%d wins %2d/%d  rounds %.1f  at twice the health %s",
                home[h.faction], levels[1], h.id, Party.default(h.id), levels[2], wins, fights, avg, table.concat(tw, ", ")))
            check(wins * 100 >= fights * 65, name .. ": wins " .. wins .. " of " .. fights .. " (needs 65%)")
            check(avg >= 5 and avg <= 10, name .. ": " .. string.format("%.1f", avg) .. " rounds (5 to 10)")
            for _, t in ipairs(twice) do
                check(t.wins * 2 < SEEDS, name .. " with the " .. t.id .. " beat twice the boss's health in "
                    .. t.wins .. " of " .. SEEDS .. " (under half)")
            end
            local fa = byFaction[h.faction] or { n = 0, rounds = 0, wins = 0 }
            fa.n, fa.rounds, fa.wins = fa.n + 1, fa.rounds + avg, fa.wins + wins
            byFaction[h.faction] = fa
        end
        local lo, hi = math.huge, 0
        for id, fa in pairs(byFaction) do
            local r = fa.rounds / fa.n
            print(string.format("FACTION %-9s rounds %.1f  wins %.1f/%d", id, r, fa.wins / fa.n, fights))
            check(r >= 6 and r <= 8, id .. ": " .. string.format("%.1f", r) .. " rounds on average (6 to 8)")
            lo, hi = math.min(lo, r), math.max(hi, r)
        end
        check(hi - lo <= 2, "the factions' fights last about as long: " .. string.format("%.1f to %.1f rounds", lo, hi))
        -- the floor: parties that arrive above L4/L2 replayed there
        for _, h in ipairs(Heroes.list) do
            local a = ARRIVAL[h.faction]
            if a[1] ~= FLOOR[1] or a[2] ~= FLOOR[2] then
                local wins, avg = play(h.id, FLOOR, false)
                print(string.format("FLOOR %-13s L%d %-9s + %-9s L%d wins %2d/%d  rounds %.1f",
                    home[h.faction], FLOOR[1], h.id, Party.default(h.id), FLOOR[2], wins, fights, avg))
                check(wins * 100 >= fights * 65, h.id .. " and " .. Party.default(h.id) .. " at L4/L2 still win: "
                    .. wins .. " of " .. fights .. " (needs 65%)")
            end
        end
        -- the bot's real carry, tripwire only (owner, 2026-12-19): each party
        -- 5 to 10 rounds and 65% wins, no twice-the-health check
        for _, h in ipairs(Heroes.list) do
            local levels = ARRIVAL[h.faction]
            local name = h.id .. " and " .. Party.default(h.id)
            local wins, avg, _, n = play(h.id, levels, false, true)
            print(string.format("BOTCARRY %-13s L%d %-9s + %-9s L%d wins %3d/%d  rounds %.1f",
                home[h.faction], levels[1], h.id, Party.default(h.id), levels[2], wins, n, avg))
            check(wins * 100 >= n * 65, name .. " on the bot's carry: wins " .. wins .. " of " .. n .. " (needs 65%)")
            check(avg >= 5 and avg <= 10, name .. " on the bot's carry: " .. string.format("%.1f", avg) .. " rounds (5 to 10)")
        end
        -- the same seed plays the same fight
        local a, b = partyFight("celestia", ARRIVAL.radiant, 1, 9), partyFight("celestia", ARRIVAL.radiant, 1, 9)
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
        local HeroLevel = require 'systems.hero_level'
        -- every command name fits its button: one or two whole lines, never cut
        local Theme = require 'systems.theme'
        local width = BossState.CELL_W - 20
        local names = { "Attack", "Fire", "Item", "Guard", "Shield", "Volley", "Auto", "Back", "No tower" }
        for _, h in ipairs(require('data.heroes').list) do
            for _, ab in ipairs(h.abilities) do names[#names + 1] = ab.name end
        end
        local cut = {}
        for _, n in ipairs(names) do
            local lines, font = BossState.fitLabel(n:upper(), width)
            local ok = #lines <= 2
            for _, ln in ipairs(lines) do ok = ok and Theme.trackedWidth(ln, font, 0.5) <= width end
            if not ok then cut[#cut + 1] = n end
        end
        check(#cut == 0, "every command name fits its button: " .. table.concat(cut, ", "))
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
        check(g.bossPending.carry.partner == "celestia", "Galahad's default partner is Celestia: " .. tostring(g.bossPending.carry.partner))
        check(s.mode == "setup" and s.setupStep == "partner", "the party is picked first")
        check(not BS.read().boss.fight, "no fight is saved while the party is picked")
        s:pickPartner("celestia")
        check(s.setupStep == "tower" and s.items[1] and s.items[1].id:sub(1, 2) == "t:", "then a tower")
        local towerItems = 0
        for _, it in ipairs(s.items) do if it.id:sub(1, 2) == "t:" then towerItems = towerItems + 1 end end
        check(towerItems == 2, "the 4 towers show as 2 kinds: " .. towerItems)
        s.items[1].activate()
        check(s.mode == "menu" and #s.fight.party == 3, "the party: Galahad, Celestia and a tower")
        check(s.scene and s.scene == Theme.image(s.def.scene), "the Colossus fight shows its painted scene")
        check(s.carry.towerPick and s.carry.towerPick > 0, "the pick stays in the carry")
        -- the dialog (owner approved, 2026-12-18): first attempt only, the
        -- boss silent, a narration line then the lead's, then the partner's
        local Story = require 'data.story'
        local lines = Story.bosses.bone_colossus
        local said = {}
        for _, bt in ipairs(s.beats or {}) do said[#said + 1] = bt.events[1].text end
        check(s.fight.dialog and #said == 3 and said[1] == lines.start[1], "the fight opens with the narration: " .. tostring(said[1]))
        check(said[2] == "Sir Galahad: " .. lines.start.galahad, "then the lead's line: " .. tostring(said[2]))
        check(said[3] == "Lady Celestia: " .. lines.partner.celestia, "then the partner's: " .. tostring(said[3]))
        check(s:jSaying(), "a dialog line holds the message window")
        s:update(1.0)
        check(#s.beats == 3, "a line stays longer than a beat")
        s:update(1.6)
        check(#s.beats == 2, "and moves on after 2.5 seconds")
        s:keypressed("return")
        check(#s.beats == 1, "a key moves to the next line")
        local okSay, errSay = pcall(function() s:draw() end)
        check(okSay, "the dialog draws: " .. tostring(errSay))
        s:keypressed("escape")
        check(not s:jPlaying() and s.mode == "menu", "Escape skips the rest")
        -- mid-fight moments come once, after the event that brings them
        local ev = s:withDialog({ { text = "x", kind = "raise", count = 2 }, { text = "y", kind = "raise", count = 2 } })
        check(#ev == 4 and ev[2].text == lines.raise[1] and ev[3].text == "Sir Galahad: " .. lines.raise.galahad,
            "the first Raise Dead: narration and the lead's line after it")
        check(#s:withDialog({ { text = "z", kind = "raise" } }) == 1, "and only once a fight")
        ev = s:withDialog({ { text = "w", kind = "warn", move = "quake" }, { text = "p", kind = "phase", phase = 2 } })
        check(#ev == 6 and ev[2].text == lines.warn[1] and ev[5].text == lines.phase2[1], "the Quake warning and phase 2")
        check(s.fight.said.warn and s.fight.said.phase2 and not s.fight.said.phase3, "the fight keeps what was said")
        local fresh = BossState.new(nil, { boss = "bone_colossus", hero = "seraphiel", level = 1, lives = 15, towers = {},
            towerPick = 0, faction = "radiant" })
        check(not fresh.fight.dialog and not fresh:jPlaying(), "a second attempt has no dialog")
        -- the poses (owner approved, 2026-12-18): one canvas, the move's pose
        -- on its beat, the warning held until the Quake, a short hurt flash
        local def = fresh.fight:bossDef()
        local size, odd, missing = nil, {}, {}
        for _, set in ipairs(def.poses or {}) do
            for _, key in ipairs({ "rest", "warn", "slam", "raise", "hurt", "mend", "down" }) do
                local img = set[key] and Theme.image(set[key])
                if not img then missing[#missing + 1] = key
                else
                    local wh = img:getWidth() .. "x" .. img:getHeight()
                    size = size or wh
                    if wh ~= size then odd[#odd + 1] = set[key] end
                end
            end
        end
        check(def.poses and #def.poses == 2 and #missing == 0, "both pose sets have every pose: " .. table.concat(missing, ", "))
        check(#odd == 0, "every pose shares one canvas (" .. tostring(size) .. "): " .. table.concat(odd, ", "))
        -- every champion has a large figure for the fight, sharp at 150 px on
        -- a big window (owner, 2026-12-24)
        for _, h in ipairs(require('data.heroes').list) do
            local sh = require('systems.hero').sheet(h.id, true)
            check(sh and sh.meta.figureH >= 300 and sh.meta.rows == 1 and sh.meta.cols == 3
                and sh.image:getWidth() == sh.meta.frameW * 3 and sh.image:getHeight() == sh.meta.frameH,
                h.name .. " has a large figure for the fight")
        end
        -- painted scenes: 16:9, and on the screen of the boss that has one
        for _, bd in ipairs(Bosses.list) do
            local img = bd.scene and Theme.image(bd.scene)
            if bd.scene then
                check(img and math.abs(img:getWidth() / img:getHeight() - 16 / 9) < 0.01, bd.id .. " has a 16:9 scene")
            end
        end
        fresh:update(0.2)
        check(fresh:jPoseKey() == "rest" and fresh.poseCur == def.poses[1].rest, "between rounds it rests in the phase 1 pose")
        local hp = fresh.fight.boss.hp
        local function shownAt() return { members = { 100, 100, 100 }, boss = hp, shield = 0 } end
        fresh:jStartPlayback({
            { text = "w", kind = "warn", actor = "boss", bossMove = "warn", move = "quake" },
            { text = "a", kind = "info", actor = 1 },
            { text = "h", kind = "hurt", target = 0, amount = 5, actor = 2 },
            { text = "q", kind = "struck", member = 1, amount = 5, actor = "boss", bossMove = "big" },
            { text = "b", kind = "info", actor = 1 },
            { text = "r", kind = "raise", count = 2, actor = "boss", bossMove = "raise" },
            { text = "m", kind = "heal", boss = true, mend = true, amount = 5, actor = "boss", bossMove = "raise" },
            { text = "p", kind = "phase", phase = 2, actor = 3 },
        }, shownAt())
        local seen = {}
        while fresh:jPlaying() do
            local k = fresh:jPoseKey()
            if seen[#seen] ~= k then seen[#seen + 1] = k end
            fresh:update(0.05)
        end
        local want = "warn hurt warn slam rest raise mend rest"
        check(table.concat(seen, " ") == want, "poses follow the beats: " .. table.concat(seen, " "))
        fresh:update(0.05)
        check(fresh.posePhase == fresh.fight.boss.phase, "the frame after playback the pose follows the fight's phase")
        fresh.posePhase = 2
        fresh.beats = { { who = 3, events = { { kind = "info" } } } }
        check(fresh:jPoseSet() == def.poses[2], "phase 2 and later use the plating-shed set")
        local plated = {}
        for _, key in ipairs({ "rest", "warn", "slam", "raise", "hurt" }) do
            if def.poses[2][key] == def.poses[1][key] then plated[#plated + 1] = key end
        end
        check(#plated == 0, "no phase 1 (plated) pose comes back after the plating is shed: " .. table.concat(plated, ", "))
        fresh.beats = { { who = 3, events = { { kind = "phase", phase = 3 } } } }
        check(fresh:jPoseKey() == "mend", "the phase 3 entrance shows the mend pose")
        fresh.beats = nil
        fresh.fight.boss.telegraph = "quake"
        check(fresh:jPoseKey() == "warn", "a warned Quake holds the warning pose at the menu")
        fresh.fight.boss.telegraph = nil
        fresh.fight.boss.hp = 0
        check(fresh:jPoseKey() == "down", "a fallen boss shows the down pose")
        local okPose, errPose = pcall(function() fresh:update(0.05); fresh:draw() end)
        check(okPose and fresh.posePrev ~= nil, "the down pose crossfades in and draws: " .. tostring(errPose))
        fresh.fight.boss.hp = hp
        -- every boss with poses (owner, 2026-12-18): one canvas each, a rest
        -- and a down pose, and a pose for every move its phases can pick
        local Bosses = require 'data.bosses'
        local POSE_OF = { hit = "slam", double = "slam", big = "slam", warn = "warn", raise = "raise" }
        for _, bd in ipairs(Bosses.list) do
            if bd.poses then
                local sz, bad = nil, {}
                for pi, set in ipairs(bd.poses) do
                    if not set.rest or not set.down then bad[#bad + 1] = "set " .. pi .. " rest/down" end
                    for _, path in pairs(set) do
                        local img = Theme.image(path)
                        if not img then bad[#bad + 1] = path
                        else
                            local wh = img:getWidth() .. "x" .. img:getHeight()
                            sz = sz or wh
                            if wh ~= sz then bad[#bad + 1] = path .. " " .. wh end
                        end
                    end
                end
                for pi, ph in ipairs(bd.phases) do
                    local set = bd.poses[math.min(pi, #bd.poses)]
                    for _, id in ipairs(ph.pool) do
                        local mv = bd.moves[id]
                        local want = POSE_OF[mv.kind]
                        if not set[want] then bad[#bad + 1] = "phase " .. pi .. " " .. id .. " needs " .. want end
                        if mv.kind == "warn" then
                            local big = bd.moves[mv.big]
                            if not (set.big or set[POSE_OF[big.kind]]) then bad[#bad + 1] = "phase " .. pi .. " " .. mv.big end
                        end
                    end
                end
                check(#bad == 0, bd.name .. ": poses on one canvas, one for every move: " .. table.concat(bad, ", "))
            end
        end
        -- the world bosses' art (2026-12-23): every file is there, one canvas
        -- each, and none is a fight the player can reach yet
        for id, u in pairs(Bosses.upcoming) do
            local sz, bad = nil, {}
            for _, s in ipairs({ u.first, u.last }) do
                for _, path in pairs(s) do
                    local img = Theme.image(path)
                    local wh = img and (img:getWidth() .. "x" .. img:getHeight()) or "missing"
                    sz = sz or wh
                    if not img or wh ~= sz then bad[#bad + 1] = path .. " " .. wh end
                end
            end
            if not Theme.image(u.image) then bad[#bad + 1] = u.image end
            if not Theme.image(u.scene) then bad[#bad + 1] = u.scene end
            check(#bad == 0 and not Bosses.byId[id], u.name .. ": art ready, not offered yet: " .. table.concat(bad, ", "))
        end
        local dragon = BossState.new(nil, { boss = "elder_dragon", hero = "zephyr", level = 1, lives = 15, towers = {},
            towerPick = 0, faction = "twilight" })
        dragon:jSkip()
        dragon.fight.boss.phase = 2
        dragon:jStartPlayback({ { text = "f", kind = "struck", member = 1, amount = 1, actor = "boss", bossMove = "big" } },
            { members = { 100, 100 }, boss = dragon.fight.boss.hp, shield = 0 })
        dragon.posePhase = 2
        check(dragon:jPoseKey() == "big", "the Elder Dragon's Firestorm has its own pose")
        dragon:update(0.3)
        check(dragon.poseCur == Bosses.byId.elder_dragon.poses[2].big, "and the airborne set draws it")
        local okDr, errDr = pcall(function() dragon:draw() end)
        check(okDr, "the Elder Dragon draws with its poses: " .. tostring(errDr))
        -- every boss fight played to its end on the real screen, with every
        -- move of the boss landing at least once: the rules alone passed while
        -- the screen crashed on Firestorm's burn (2026-12-23)
        for _, bd in ipairs(Bosses.list) do
            -- a world boss meets any faction
            local fac = bd.faction == "world" and "twilight" or bd.faction
            local hero = ({ radiant = "galahad", shadow = "malachi", twilight = "zephyr" })[fac]
            local scr = BossState.new(nil, { boss = bd.id, hero = hero, level = 4, lives = 15, towers = {},
                towerPick = 0, faction = fac })
            local seen, frames = {}, 0
            local okPlay, errPlay = pcall(function()
                scr:enter()
                scr:jSkip()
                for pi, ph in ipairs(bd.phases) do
                    local ids = {}
                    for _, id in ipairs(ph.pool) do
                        ids[#ids + 1] = id
                        if bd.moves[id].big then ids[#ids + 1] = bd.moves[id].big end
                    end
                    for _, id in ipairs(ids) do
                        local fi = scr.fight
                        fi.boss.phase, fi.boss.hp = pi, math.floor(fi.boss.maxHp * ph.below * 0.95)
                        for _, m in ipairs(fi.party) do m.hp, m.down = m.maxHp, false end
                        fi.boss.telegraph, fi.boss.force = nil, id
                        local bars = { members = {}, boss = fi.boss.hp, shield = fi.shield }
                        for mi, m in ipairs(fi.party) do bars.members[mi] = m.hp end
                        local evs = fi:act({ { kind = "guard" }, { kind = "guard" }, { kind = "guard" } })
                        seen[id] = true
                        scr:jStartPlayback(evs, bars)
                        while scr:jPlaying() and frames < 5000 do scr:update(0.3); scr:draw(); frames = frames + 1 end
                    end
                end
            end)
            local n = 0
            for _ in pairs(seen) do n = n + 1 end
            check(okPlay and n > 0 and frames < 5000, bd.name .. ": all " .. n .. " moves play on the screen: " .. tostring(errPlay))
        end
        dragon.popups = {}
        dragon:react({ { text = "h", kind = "heal", amount = 32, boss = true } })
        check(#dragon.popups == 1 and dragon.popups[1].x == (dragon:targetPos(0)), "a boss's heal number shows over the boss")
        -- the engine marks the boss's moves and Reassemble
        local f = fresh.fight
        f.boss.force = "raise"
        local evs = f:act({ { kind = "guard" }, { kind = "guard" }, { kind = "guard" } })
        local raiseMarked = false
        for _, e in ipairs(evs) do if e.kind == "raise" and e.bossMove == "raise" then raiseMarked = true end end
        check(raiseMarked, "Raise Dead events carry the move")
        f.boss.phase, f.boss.hp = 3, math.floor(f.boss.maxHp * 0.2)
        f.boss.force = "slam"
        evs = f:act({ { kind = "guard" }, { kind = "guard" }, { kind = "guard" } })
        local mended, slamMarked = false, false
        for _, e in ipairs(evs) do
            if e.mend and e.kind == "heal" then mended = true end
            if e.kind == "struck" and e.actor == "boss" and e.bossMove == "hit" then slamMarked = true end
        end
        check(mended and slamMarked, "phase 3: the slam carries its move and Reassemble is marked")
        local font = Theme.font("body", 18)
        local long = {}
        for moment, set in pairs(lines) do
            for who, line in pairs(set) do
                local name = type(who) == "string" and (require('data.heroes').get(who).name .. ": ") or ""
                if font:getWidth(name .. line) > BossState.jHelpWidth() then long[#long + 1] = moment .. "/" .. tostring(who) end
            end
        end
        check(#long == 0, "every line fits the message window: " .. table.concat(long, ", "))
        -- commands: one per member, then the round plays
        check(s.actor == 1, "the lead commands first")
        s:play({ kind = "guard" })
        check(s.actor == 2 and s.fight.round == 1, "then the partner")
        s:keypressed("escape")
        check(s.actor == 1 and s.choices[1] == nil, "Escape goes back to the lead")
        s:play({ kind = "attack" }, 0)
        local autoOpt
        for _, o in ipairs(s:menuOptions()) do if o.kind == "auto" then autoOpt = o end end
        check(autoOpt ~= nil, "a partner can be put on Auto")
        s:choose(autoOpt)
        check(s:isAuto(2) and s.actor == 3, "Auto: the tower is next")
        s:play({ kind = "attack" }, 0)
        check(s.fight.round == 2, "the round plays when every member has a command")
        check(s.actor == 1 and s:nextActor(1) == 3, "next round the partner on Auto is skipped")
        s:takeCommand(2)
        check(not s:isAuto(2) and s:nextActor(1) == 2, "a click on its card takes it back")
        check(g.bossPending.carry.lives == g.lives, "and the lives left")
        local snap = BS.read()
        check(snap and snap.boss and snap.boss.carry, "the save holds the pending fight")
        check(BS.describe(snap):find("Bone Colossus", 1, true), "Continue names the boss: " .. tostring(BS.describe(snap)))

        -- a turn, then the save holds the fight in progress
        snap = BS.read()
        check(snap.boss.fight and snap.boss.fight.round == 2, "the fight saves after a turn")
        s:playRound({ kind = "item", id = "repair_kit" })
        check(Treasury.stock("repair_kit") == 0, "a Repair Kit used in the fight is spent")

        -- the console RPG layout (Bone Colossus first)
        check(s.jrpg, "the Bone Colossus uses the console RPG layout")
        local W = BossState.JRPG.CMDS
        local outside = {}
        for _, it in ipairs(s.items or {}) do
            if it.x < W.x or it.y < W.y or it.x + it.width > W.x + W.w or it.y + it.height > W.y + W.h - 6 then
                outside[#outside + 1] = it.id
            end
        end
        check(#outside == 0, "every command sits inside the command window: " .. table.concat(outside, ", "))
        check(s:jPlaying(), "the round plays out beat by beat")
        local okDraw, err = pcall(function() s:update(0.3); s:draw() end)
        check(okDraw, "the layout draws during playback: " .. tostring(err))
        s:keypressed("escape")
        check(not s:jPlaying(), "Escape skips the playback")
        okDraw, err = pcall(function() s:draw() end)
        check(okDraw, "the layout draws at the menu: " .. tostring(err))

        -- Continue: straight back into the fight
        local s2 = BS.resume()
        check(getmetatable(s2) == BossState, "Continue resumes the boss fight")
        check(s2.fight.round == s.fight.round and s2.fight.boss.hp == s.fight.boss.hp, "at the same round and health")
        Gamestate.switch(s2)
        local g2 = s2.game

        -- a loss: the save stays, with no fight in progress
        check(#s2.fight.party == 3 and s2.mode == "menu", "Continue keeps the party")
        -- the others already down, the lead at 1 health (a partner could heal it)
        for k, m in ipairs(s2.fight.party) do
            if k == 1 then m.hp = 1 else m.hp, m.down = 0, true end
        end
        s2.fight.shield = 0
        s2.fight.boss.skip = false
        s2.fight.boss.force = "quake"
        s2:playRound({ kind = "attack", target = 0 })
        check(s2.fight.result == "loss" and s2.mode == "over", "the party falls: defeat card")
        snap = BS.read()
        check(snap and snap.boss and snap.boss.fight == nil, "after a loss the save keeps the boss, ready to fight again")
        s2:fightAgain()
        check(not s2.fight.result and s2.fight.round == 1 and s2.mode == "menu", "Fight Again starts a fresh fight")
        check(#s2.fight.party == 3, "with the same party")

        -- a win: back to the battle, victory with the boss's reward
        local crownsBefore = Treasury.balance()
        s2.fight.boss.hp = 1
        s2:playRound({ kind = "attack", target = 0 })
        check(s2.fight.result == "win" and s2.mode == "over", "the boss falls: victory card")
        s2:claimWin()
        check(Gamestate.current() == g2 and g2.isGameOver and g2.victory, "victory in the battle")
        local line
        for _, l in ipairs(g2.payout and g2.payout.lines or {}) do if l[2] == "Bone Colossus" then line = l end end
        check(line and line[1] == 100, "the results scroll pays 100 crowns for the Bone Colossus")
        local crownsAfter = Treasury.balance()
        check(crownsAfter - crownsBefore >= 60 + 100, "crowns paid: the victory and the boss: " .. (crownsAfter - crownsBefore))
        check(g2.heroReport and g2.heroReport.gained >= 150 + 40, "experience includes the boss's 150: " .. tostring(g2.heroReport and g2.heroReport.gained))
        local ot = g2.othersReport
        check(ot and #ot.list == 2 and ot.list[1].id == "celestia" and ot.list[2].id == "seraphiel"
            and ot.gained == math.floor(g2.heroReport.gained * HeroLevel.FACTION_SHARE),
            "the faction's other champions each earn a quarter of it: " .. tostring(ot and ot.gained))
        check(not BS.exists(), "the save is cleared after the win")
        check(g2.result and g2.result.stars >= 1, "stars from the battle are granted")
    end

    rules()
    party()
    specials()
    scenarios()
    snapshots()
    flow()
end
