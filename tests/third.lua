-- third: the third champions' new effects (owner approved Ossian and
-- Seraphiel, 2026-12-17): thralls, Bone Wall's damage cut, Open Graves,
-- Grave Sense, Sunfall's blast and reveal; and their boss-fight versions.
-- Run with: love . --test third
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check
    local Heroes = require 'data.heroes'
    local Selection = require 'utils.selection'
    local BossFight = require 'systems.boss_fight'

    local function battle(heroId)
        require('systems.prefs').set("autoCallWaves", false)
        require('systems.input').resetAll()
        local g = require('states.game').new()
        g:setup(Selection.resolveFaction(Heroes.get(heroId).faction), heroId, "sunlit_meadows", nil)
        Gamestate.switch(g)
        g:startNextWave()
        for _ = 1, 60 * 12 do
            g:simulate(1 / 60)
            local n = 0
            for _, e in ipairs(g.enemies) do if not e.dead and not e.flying and e.strike then n = n + 1 end end
            if n >= 2 then break end
        end
        return g, g.hero
    end
    local function ground(g)
        local out = {}
        for _, e in ipairs(g.enemies) do
            if not e.dead and not e.reachedEnd and not e.flying and e.strike then out[#out + 1] = e end
        end
        return out
    end
    local function step(g, seconds) for _ = 1, math.floor(seconds * 60) do g:simulate(1 / 60) end end

    -- Ossian in battle
    local g, h = battle("ossian")
    check(h and h.id == "ossian", "Ossian takes the field")
    local foes = ground(g)
    check(#foes >= 1, "foes on the road: " .. #foes)
    local e = foes[1]
    -- a thrall rises on the foe's path and holds it
    e.engagedBy = nil
    h.x, h.y = e.x + 400, e.y   -- out of the way
    h:raiseThrall(e.x, e.y, 3, 1, 8)
    local th = h.thralls[1]
    local hp = e.health
    step(g, 1.3)
    check(e.engagedBy == th, "a thrall holds the foe that walks into it")
    check(e.health < hp, "and strikes it: " .. hp .. " -> " .. e.health)
    step(g, 2)
    check(#h.thralls == 0 and e.engagedBy ~= th, "the thrall falls when its time runs out and lets go")
    -- Raise Thralls: two beside him
    h.x, h.y = e.x, e.y
    h.cooldowns = { 0, 0, 0 }
    local ok = h:cast(1)
    check(ok and #h.thralls == 2, "Raise Thralls: two thralls rise: " .. #h.thralls)
    check(math.abs(h.thralls[1].t - 10) < 1e-6, "for 10 seconds")
    -- Bone Wall: he takes 30% less
    h.blockAcc = -100
    h.health = h.maxHealth
    h:takeHit(100, "physical")
    local plain = h.maxHealth - h.health
    ok = h:cast(2)
    check(ok and h.ward and math.abs(h.ward.cut - 0.3) < 1e-9, "Bone Wall: the damage cut is up")
    h.health = h.maxHealth
    h:takeHit(100, "physical")
    local cut = h.maxHealth - h.health
    check(math.abs(cut - plain * 0.7) < 0.01, "and he takes 30% less: " .. plain .. " -> " .. cut)
    step(g, 6.1)
    check(h.ward == nil, "for 6 seconds")
    -- Open Graves: a foe it fells rises as a thrall
    h.thralls = {}
    foes = ground(g)
    if #foes > 0 then
        local f1 = foes[1]
        f1.health = 1
        h.x, h.y = f1.x, f1.y
        h.cooldowns = { 0, 0, 0 }
        ok = h:cast(3)
        check(ok and f1.dead and #h.thralls >= 1, "Open Graves: the foe it fells rises as a thrall: " .. #h.thralls)
        check(math.abs(h.thralls[1].t - 8) < 1e-6, "for 8 seconds")
    end
    -- Grave Sense: a stealthed foe close to him is seen
    foes = ground(g)
    if #foes > 0 then
        local s = foes[1]
        s.stealth, s.hidden, s.revealed = { linger = 0.5 }, true, 0
        h.x, h.y = s.x + 100, s.y
        g:updateStealth(0.1)
        check(not s.hidden, "Grave Sense: a stealthed foe 100 from Ossian is seen")
        h.x, h.y = s.x + 400, s.y
        g:updateStealth(0.3); g:updateStealth(0.3)
        check(s.hidden, "and hides again once he is far")
        s.stealth, s.hidden = nil, nil
    end

    -- Seraphiel: Sunfall's blast around the struck foe, and the reveal
    g, h = battle("seraphiel")
    foes = ground(g)
    check(#foes >= 2, "foes for Sunfall: " .. #foes)
    if #foes >= 2 then
        local a, b = foes[1], foes[2]
        a.health, a.maxHealth = 5000, 5000      -- the toughest
        b.x, b.y = a.x + 30, a.y
        b.health, b.maxHealth = 400, 400
        local c = foes[3]
        if c then c.stealth, c.hidden, c.revealed = { linger = 1 }, true, 0; c.x, c.y = a.x + 60, a.y + 20 end
        h.x, h.y = a.x + 120, a.y
        h.cooldowns = { 0, 0, 0 }
        local ok3 = h:cast(3)
        check(ok3 and a.health < 5000, "Sunfall strikes the toughest foe: " .. a.health)
        check(b.health < 400, "and the blast reaches the foe beside it: " .. b.health)
        if c then check(not c.hidden and (c.revealed or 0) >= 5.9, "and reveals the stealthed foe near her for 6 seconds") end
        -- a stealthed foe near her is seen again for 6 seconds
        if not b.dead then
            b.stealth, b.hidden, b.revealed = { linger = 1 }, true, 0
            h.cooldowns = { 0, 0, 0 }
            h:cast(3)
            check(not b.hidden and math.abs((b.revealed or 0) - 6) < 1e-6, "Sunfall reveals a stealthed foe near her for 6 seconds")
            b.stealth = nil
        end
    end

    -- Boss fight versions (mine, 2026-12-17; drafts in docs/DESIGN.md)
    local function bf(hero, partner, faction)
        return BossFight.new({ boss = "bone_colossus", hero = hero, level = 1, spent = {},
            partner = partner and { hero = partner, level = 1, spent = {} } or nil,
            towers = {}, lives = 0, faction = faction, seed = 4 })
    end
    local f = bf("ossian", "vesper", "shadow")
    f:act({ [1] = { kind = "ability", slot = 1 }, [2] = { kind = "guard" } })
    -- the boss acted this round after Ossian: one thrall may already be gone
    check(f.thralls >= 1 and f.thralls <= 2, "Raise Thralls: thralls stand with the party: " .. f.thralls)
    f.thralls = 2
    local hps = { f.party[1].hp, f.party[2].hp }
    f.boss.force = "slam"
    f:act({ [1] = { kind = "guard" }, [2] = { kind = "guard" } })
    check(f.thralls == 1 and f.party[1].hp == hps[1] and f.party[2].hp == hps[2],
        "a thrall takes the boss's hit in a member's place, then falls")
    -- Bone Wall: the boss and every add lose their next turn
    local f2 = bf("ossian", "vesper", "shadow")
    f2.boss.force = "raise"
    f2:act({ [1] = { kind = "guard" }, [2] = { kind = "guard" } })
    check(f2:aliveAdds() > 0, "the Colossus raises adds: " .. f2:aliveAdds())
    f2.boss.immune = 0
    local ev = f2:act({ [1] = { kind = "ability", slot = 2 }, [2] = { kind = "guard" } })
    -- after the wall goes up, neither the boss nor an add lands a hit
    local after, hits = false, 0
    for _, x in ipairs(ev) do
        if x.actor == 1 and x.text and x.text:find("Bone Wall", 1, true) then after = true end
        if after and x.kind == "struck" then hits = hits + 1 end
    end
    if hits > 0 then
        -- the boss acted before Ossian: the wall holds the next round
        ev = f2:act({ [1] = { kind = "guard" }, [2] = { kind = "guard" } })
        hits = 0
        for _, x in ipairs(ev) do if x.kind == "struck" then hits = hits + 1 end end
    end
    check(after and hits == 0, "Bone Wall: the boss and every add lose their next turn: " .. hits .. " hits")
    check(f2.party[1].buffs.ward == nil, "the damage cut lasts the round it is raised")
    -- Open Graves: adds it fells become thralls (at most 4)
    local f3 = bf("ossian", "vesper", "shadow")
    f3.boss.force = "raise"
    f3:act({ [1] = { kind = "guard" }, [2] = { kind = "guard" } })
    for _, a in ipairs(f3.adds) do a.hp = 1 end
    local n = f3:aliveAdds()
    f3.boss.force = "raise"
    f3:act({ [1] = { kind = "ability", slot = 3 }, [2] = { kind = "guard" } })
    check(f3.thralls >= math.min(n, BossFight.MAX_THRALLS) - 1, "Open Graves: each add it fells becomes a thrall: "
        .. n .. " adds, " .. f3.thralls .. " thralls")
    check(f3.thralls <= BossFight.MAX_THRALLS, "never more than 4")
    -- thralls survive a save
    local snap = BossFight.restore(f3:snapshot())
    check(snap.thralls == f3.thralls, "the save keeps the thralls")
    -- Sunfall: the blast reaches every other foe
    local f4 = bf("seraphiel", "galahad", "radiant")
    f4.boss.force = "raise"
    f4:act({ [1] = { kind = "guard" }, [2] = { kind = "guard" } })
    local addHp = f4.adds[1] and f4.adds[1].hp
    f4:act({ [1] = { kind = "ability", slot = 3, target = 0 }, [2] = { kind = "guard" } })
    check(addHp and f4.adds[1] and f4.adds[1].hp < addHp or (f4.adds[1] == nil),
        "Sunfall on the boss: the blast reaches the adds")
end
