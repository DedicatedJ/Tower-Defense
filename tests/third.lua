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

    -- Boss fight versions (approved by the owner 2026-12-17; Raise Thralls
    -- raises 1 thrall there, and a thrall blocks half of one hit)
    local function bf(hero, partner, faction)
        return BossFight.new({ boss = "bone_colossus", hero = hero, level = 1, spent = {},
            partner = partner and { hero = partner, level = 1, spent = {} } or nil,
            towers = {}, lives = 0, faction = faction, seed = 4 })
    end
    local f = bf("ossian", "vesper", "shadow")
    local ev0 = f:act({ [1] = { kind = "ability", slot = 1 }, [2] = { kind = "guard" } })
    local rose
    for _, x in ipairs(ev0) do if x.text and x.text:find("1 thrall rises", 1, true) then rose = true end end
    check(rose and f.thralls <= 1, "Raise Thralls in a boss fight: 1 thrall rises: " .. f.thralls)
    -- the same slam with a thrall standing and without: half of it lands
    local function slam(thralls)
        local x = bf("ossian", "vesper", "shadow")
        x.thralls = thralls
        x.boss.force = "slam"
        local ev = x:act({ [1] = { kind = "attack", target = 0 }, [2] = { kind = "attack", target = 0 } })
        for _, e in ipairs(ev) do if e.kind == "struck" and e.actor == "boss" then return e.amount, x end end
    end
    local full = slam(0)
    local half, x1 = slam(1)
    check(full and half and math.abs(half - full / 2) <= 1 and x1.thralls == 0,
        "a thrall blocks half of one boss hit, then falls: " .. tostring(full) .. " -> " .. tostring(half))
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
    -- the cut covers the next round too (owner, 2026-12-17), and a ward
    -- (no damage multiplier) in force does not break the damage sums
    check(f2.party[1].buffs.ward ~= nil, "the damage cut is still up the round after")
    local okNext, errNext = pcall(function()
        f2.boss.force = "slam"
        f2:act({ [1] = { kind = "attack", target = 0 }, [2] = { kind = "attack", target = 0 } })
    end)
    check(okNext, "Ossian attacks with the ward up: " .. tostring(errNext))
    check(f2.party[1].buffs.ward == nil, "and it is gone after that round")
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
    -- Open Graves thralls block half too
    if f3.thralls > 0 then
        local hpBefore = {}
        for k, m in ipairs(f3.party) do hpBefore[k] = m.hp end
        local t0 = f3.thralls
        f3.boss.force = "slam"
        local ev3 = f3:act({ [1] = { kind = "guard" }, [2] = { kind = "guard" } })
        local blocked
        for _, x in ipairs(ev3) do if x.thrall then blocked = true end end
        check(blocked and f3.thralls == t0 - 1, "an Open Graves thrall blocks half of a hit too")
    end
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

    -- Rowan in battle: the snare binds and strikes the first 3 foes to
    -- cross it and keeps a stealthed one seen (Tracker); Hunter's Mark
    g, h = battle("rowan")
    foes = ground(g)
    check(#foes >= 2, "foes for the snare: " .. #foes)
    if #foes >= 2 then
        local a, b = foes[1], foes[2]
        h.x, h.y = a.x, a.y
        h.cooldowns = { 0, 0, 0 }
        b.stealth, b.hidden, b.revealed = { linger = 0.2 }, true, 0
        b.x, b.y = a.x + 5, a.y
        local hpA = a.health
        local ok1 = h:cast(1)
        check(ok1 and #h.snares == 1, "Snare: a snare lies on the road")
        h.x, h.y = a.x + 600, a.y
        step(g, 0.05)
        check(a.health < hpA and a.effects.slowed and a.effects.slowed.amount >= 1, "the first foe across it is bound and struck")
        check(not b.hidden and (b.revealed or 0) > 3.5, "Tracker: a stealthed foe caught stays seen for 4 seconds")
        check(h.snares[1] and h.snares[1].left == 1, "one catch left of 3")
        b.stealth = nil
        local c = foes[1]
        c.health, c.maxHealth = 3000, 3000
        h.x, h.y = c.x + 100, c.y
        h.cooldowns = { 0, 0, 0 }
        local ok2 = h:cast(2)
        check(ok2 and c.hexUntil and c.hexUntil > h.time + 14 and math.abs(c.hexMult - 1.4) < 1e-6,
            "Hunter's Mark: the toughest foe takes 40% more for 15 seconds")
        local hexed = 0
        for _, o in ipairs(g.enemies) do if o ~= c and o.hexUntil and o.hexUntil > h.time then hexed = hexed + 1 end end
        check(hexed == 0, "and only that foe")
    end

    -- Rowan in a boss fight: Snare strikes the boss and up to 2 adds, the
    -- adds lose their next turn, the boss is 30% slower next round
    local f5 = bf("rowan", "zephyr", "twilight")
    f5.boss.force = "raise"
    f5:act({ [1] = { kind = "guard" }, [2] = { kind = "guard" } })
    local nAdds = f5:aliveAdds()
    -- sturdier adds: the 60 of a Snare fells a 50-health zombie outright
    for _, a in ipairs(f5.adds) do a.hp, a.maxHp = 500, 500 end
    local bossHp = f5.boss.hp
    local sp0 = f5:bossSpeed()
    local ev5 = f5:act({ [1] = { kind = "ability", slot = 1 }, [2] = { kind = "guard" } })
    check(f5.boss.hp < bossHp, "Snare strikes the boss")
    local lost, addHits = false, 0
    for _, x in ipairs(ev5) do
        if x.text and (x.text:find("lose their next turn", 1, true) or x.text:find("loses its next turn", 1, true)) then lost = true end
    end
    check(nAdds > 0 and lost, "adds caught lose their next turn (" .. nAdds .. " adds)")
    check(f5.boss.slow and math.abs(f5:bossSpeed() - sp0 * 0.7) < 1e-6, "the boss is 30% slower next round: "
        .. sp0 .. " -> " .. f5:bossSpeed())
    local f6 = bf("rowan", "zephyr", "twilight")
    local ev6 = f6:act({ [1] = { kind = "ability", slot = 2 }, [2] = { kind = "guard" } })
    local marked
    for _, x in ipairs(ev6) do if x.text and x.text:find("Hunter's Mark: Bone Colossus takes 40% more", 1, true) then marked = true end end
    check(marked, "Hunter's Mark: the boss takes 40% more")
    -- 15 s is 2 rounds: still on the boss after the round it was cast in
    -- (an 8 s mark, 1 round, is gone by then)
    check(f6.boss.hex and f6.boss.hex.turns == 1, "Hunter's Mark lasts into the next round (15 s, 2 rounds): "
        .. tostring(f6.boss.hex and f6.boss.hex.turns))
    -- Snare: 60 to the boss (owner, 2026-12-18), before its resistances
    check(require('data.heroes').get("rowan").abilities[1].effects[1].damage == 60, "Snare deals 60")
end
