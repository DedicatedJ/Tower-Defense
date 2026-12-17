-- unbound: batch C of the Unbound (docs/ROADMAP.md step 4). Stealth (Wraith)
-- and detection (Light Bringer, Soul Harvester, Balance Keeper); the sapper
-- (Rift Sapper), its champion and Holy Guardian answers, and both kept
-- through a mid-battle save.
-- Run with: love . --test unbound
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check

    local Save = require 'systems.save'
    require('systems.prefs').set("autoCallWaves", false)
    Save.setCurrentSlot(1)
    Save.updateFactionSelection("radiant")
    Save.updateHeroSelection("galahad")
    local Enemy = require 'systems.enemy'
    local Tower = require 'systems.tower'
    Enemy.init()
    Tower.init()

    local function newGame()
      local Selection = require 'utils.selection'
      local g = require('states.game').new()
      g:setup(Selection.resolveFaction("radiant"), "galahad", "sunlit_meadows")
      Gamestate.switch(g)
      g.resources = 100000
      g.wave = 1
      -- the champion stays out of the way unless a check brings it in
      if g.hero then g.hero.x, g.hero.y = -1000, -1000; g.hero.tx, g.hero.ty = nil, nil end
      return g
    end
    local function step(g, secs) for _ = 1, math.floor(secs * 60 + 0.5) do g:simulate(1 / 60) end end
    local function spawn(g, t) g.waveEnemies = { t }; g:spawnEnemy(); return g.enemies[#g.enemies] end
    -- Road stops are 32 px apart: stop k is k * 32 px along the road
    local STOP = 32
    -- a foe standing still at road stop k, on the center line
    local function standAt(g, e, k)
      e.distance = k * STOP; e.offset = 0; e:placeAt(); e.speed = 0
    end
    -- a free spot just beside road stop k (either side), or nil
    local function besideRoad(g, road, k)
      local x, y, nx, ny = road:pointAt(k * STOP)
      local off = g.map.roadWidth / 2 + require('systems.level').TOWER_CLEARANCE + 4
      for _, side in ipairs({ 1, -1 }) do
        local tx, ty = x + nx * off * side, y + ny * off * side
        if g:canPlaceTower(tx, ty) then return tx, ty end
      end
    end
    local function place(g, id, x, y)
      check(g:placeTower(x, y, id), "placed " .. id .. " at " .. math.floor(x) .. "," .. math.floor(y))
      return g.towers[#g.towers]
    end
    -- the first road stop (past the entrance) with a free spot beside it
    local function roadSpot(g, road, from)
      for k = from or 4, math.floor(road:length() / STOP) - 4 do
        local x, y = besideRoad(g, road, k)
        if x then return k, x, y end
      end
    end

    ------------------------------------------------------------------
    -- Data
    ------------------------------------------------------------------
    check(Enemy.types.wraith and Enemy.types.wraith.stealth, "the Wraith is stealthed")
    check(Enemy.types.rift_sapper and Enemy.types.rift_sapper.sap, "the Rift Sapper saps")
    check(Enemy.sheets.wraith ~= nil and Enemy.sheets.rift_sapper ~= nil, "both walk sheets load")
    check(Enemy.sheets.wraith.meta.anchor == "mass" and Enemy.sheets.rift_sapper.meta.anchor == "feet",
      "the Wraith glides (mass anchor), the Rift Sapper walks (feet)")
    check(Enemy.powers("wraith")[1].name == "Stealth", "the Wraith lists Stealth")
    check(Enemy.powers("rift_sapper")[1].name == "Sapper", "the Rift Sapper lists Sapper")
    check(not Enemy.types.wraith.flying and not Enemy.types.rift_sapper.flying, "both walk the road")
    local detects = {}
    for _, list in ipairs({ Tower.HUMAN, Tower.ELF, Tower.DWARF }) do
      for id, def in pairs(list) do if def.special and def.special.detects then detects[#detects + 1] = id end end
    end
    table.sort(detects)
    check(table.concat(detects, ",") == "balance_keeper,light_bringer,soul_harvester",
      "detecting towers: Light Bringer, Soul Harvester, Balance Keeper (" .. table.concat(detects, ",") .. ")")

    ------------------------------------------------------------------
    -- Stealth
    ------------------------------------------------------------------
    local g = newGame()
    local w = spawn(g, "wraith")
    local k, bx, by = roadSpot(g, w.road)
    check(k ~= nil, "a build cell beside the road")
    standAt(g, w, k)
    w.health, w.maxHealth = 100000, 100000 -- lives through the whole check
    check(w.hidden, "a Wraith starts hidden")
    local archer = place(g, "archer_tower", bx, by)
    local hp = w.health
    step(g, 2)
    check(archer.target == nil and w.health == hp, "an archer next to a hidden Wraith neither aims nor hits")
    -- a stray shot passes through it
    check(w.hidden and #g.projectiles == 0, "no shot was fired at it")
    -- the champion walks past it
    g.hero.x, g.hero.y = w.x, w.y
    step(g, 0.5)
    check(w.engagedBy == nil, "the champion cannot hold a hidden Wraith")
    local hp2 = w.health
    check(hp2 == hp, "the champion cannot strike a hidden Wraith")
    g.hero.x, g.hero.y = -1000, -1000
    step(g, 0.1)

    -- a Light Bringer in reach reveals it to everyone
    local k2, lx, ly = roadSpot(g, w.road, k + 1)
    local lb = place(g, "light_bringer", lx, ly)
    step(g, 1 / 60)
    check(not w.hidden, "a Light Bringer in reach reveals the Wraith")
    check((g.stats.revealed or 0) == 1, "the reveal is counted")
    step(g, 1.5)
    check(archer.target == w, "the archer aims at the revealed Wraith")
    check(w.health < hp, "revealed, it takes hits: " .. hp .. " -> " .. w.health)
    -- once the detector is gone it lingers 1.5 s, then hides
    for i, t in ipairs(g.towers) do if t == lb then table.remove(g.towers, i) end end
    step(g, 1.3)
    check(not w.hidden, "still seen 1.3 s after the detector is gone")
    step(g, 0.4)
    check(w.hidden, "hidden again after 1.5 s")
    -- every detecting tower sees, and only in its reach
    for _, id in ipairs({ "soul_harvester", "balance_keeper" }) do
      local t = Tower.create(id, lx, ly)
      g.towers[#g.towers + 1] = t
      step(g, 1 / 60)
      check(not w.hidden, id .. " reveals a Wraith in its reach")
      table.remove(g.towers)
      step(g, 2)
      check(w.hidden, "and it hides again once " .. id .. " is gone")
    end
    local far = Tower.create("light_bringer", lx, ly)
    far.range = 1; far.currentRange = nil
    g.towers[#g.towers + 1] = far
    step(g, 1 / 60)
    far.currentRange = 1
    step(g, 1 / 60)
    check(w.hidden, "a detector out of reach sees nothing")
    table.remove(g.towers)

    -- a hidden foe is drawn faint, with no health bar
    check(g.HIDDEN_LOOK and g.HIDDEN_LOOK.bare and g.HIDDEN_LOOK.alpha < 0.5, "hidden foes are drawn faint and bare")

    ------------------------------------------------------------------
    -- Sapper
    ------------------------------------------------------------------
    g = newGame()
    local s = spawn(g, "rift_sapper")
    local sk, sx, sy = roadSpot(g, s.road, 6)
    standAt(g, s, sk - 3)
    s.speed = Enemy.types.rift_sapper.speed
    local target = place(g, "archer_tower", sx, sy)
    -- walk it up to the tower
    local t0 = 0
    while not s.sapping and t0 < 10 do step(g, 0.1); t0 = t0 + 0.1 end
    check(s.sapping and s.sapping.tower == target, "the sapper stops at the tower beside the road")
    local x0, y0 = s.x, s.y
    step(g, 1)
    check(s.x == x0 and s.y == y0, "it stands still while it works")
    check(target.sapWork and target.sapWork > 0.3 and target.sapWork < 0.5, "the work shows on the tower: " .. tostring(target.sapWork))
    step(g, 1.6)
    check((target.sapped or 0) > 7 and (target.sapped or 0) <= 8, "after 2.5 s the tower is sapped for 8 s: " .. tostring(target.sapped))
    check(s.sapping == nil and (s.sapCooldown or 0) > 5, "the sapper walks on and waits before sapping again")
    check((g.stats.sapped or 0) == 1, "the sap is counted")
    -- a sapped tower does not fire
    local z = spawn(g, "zombie"); standAt(g, z, sk)
    local zh = z.health
    step(g, 2)
    check(z.health == zh, "a sapped tower does not fire")
    step(g, 6.5)
    check((target.sapped or 0) == 0, "8 s later it works again")
    step(g, 1.5)
    check(z.health < zh, "and fires again")
    z:takeDamage(100000)

    -- held by the champion: the work is lost
    g = newGame()
    s = spawn(g, "rift_sapper")
    sk, sx, sy = roadSpot(g, s.road)
    standAt(g, s, sk)
    target = place(g, "archer_tower", sx, sy)
    step(g, 0.5)
    check(s.sapping and s.sapping.tower == target, "at work")
    s.engagedBy = g.hero
    step(g, 1 / 60)
    check(s.sapping == nil, "held by the champion, it stops working")
    step(g, 3)
    check((target.sapped or 0) == 0, "and the tower is not sapped")
    s.engagedBy = nil

    -- a stun pauses the work
    step(g, 0.5)
    check(s.sapping ~= nil, "released, it starts again")
    local left = s.sapping.left
    s:applySlowEffect(1, 1)
    step(g, 0.5)
    check(s.sapping and math.abs(s.sapping.left - left) < 0.02, "stunned, the work pauses")

    -- selling the tower ends the work
    for i, t in ipairs(g.towers) do if t == target then table.remove(g.towers, i) end end
    step(g, 1 / 60)
    check(s.sapping == nil, "a sold tower ends the work")

    -- in a Holy Guardian's blessing, half as long
    g = newGame()
    s = spawn(g, "rift_sapper")
    sk, sx, sy = roadSpot(g, s.road)
    standAt(g, s, sk)
    target = place(g, "archer_tower", sx, sy)
    local placedGuardian = false
    local reach = Enemy.types.rift_sapper.sap.reach * require('data.levels').UNIT
    for dy = -8, 8 do for dx = -8, 8 do
      local gx, gy = sx + dx * 16, sy + dy * 16
      if not placedGuardian and g:canPlaceTower(gx, gy) then
        -- out of the sapper's reach, so it goes for the archer
        if (gx - s.x) ^ 2 + (gy - s.y) ^ 2 > (reach + 8) ^ 2 and (gx - sx) ^ 2 + (gy - sy) ^ 2 <= 110 ^ 2 then
          place(g, "holy_guardian", gx, gy); placedGuardian = true
        end
      end
    end end
    check(placedGuardian, "a Holy Guardian beside the archer")
    step(g, 3)
    check(target:isBlessed(), "the archer is blessed")
    check((target.sapped or 0) > 3 and (target.sapped or 0) <= 4, "blessed: sapped for 4 s: " .. tostring(target.sapped))

    ------------------------------------------------------------------
    -- Mid-battle save keeps both
    ------------------------------------------------------------------
    local BattleSave = require 'systems.battle_save'
    g = newGame()
    s = spawn(g, "rift_sapper")
    sk, sx, sy = roadSpot(g, s.road)
    standAt(g, s, sk)
    target = place(g, "archer_tower", sx, sy)
    step(g, 2.6)
    check((target.sapped or 0) > 0, "sapped before saving")
    -- a second sapper half way through work on another tower
    local fx, fy = T.spots(g)[1][1], T.spots(g)[1][2]
    local other = place(g, "archer_tower", fx, fy)
    local s2 = spawn(g, "rift_sapper")
    standAt(g, s2, sk)
    s2.sapping = { tower = other, left = 1.2 }
    -- a revealed Wraith
    w = spawn(g, "wraith")
    local lk, lx2, ly2 = roadSpot(g, w.road, sk + 4)
    standAt(g, w, lk)
    w.health, w.maxHealth = 100000, 100000
    place(g, "light_bringer", lx2, ly2)
    step(g, 1 / 60)
    check(not w.hidden, "the Wraith is revealed when saved")
    local snap = BattleSave.snapshot(g)
    local worker = s2
    check(s2.sapping ~= nil, "the second sapper is at work when saved")
    local wl = s2.sapping.left
    local h = newGame()
    BattleSave.restore(h, snap)
    local rt
    for _, t in ipairs(h.towers) do if math.abs(t.x - target.x) < 1 and math.abs(t.y - target.y) < 1 then rt = t end end
    check(rt and math.abs((rt.sapped or 0) - target.sapped) < 0.02, "a sapped tower stays sapped")
    local busy, revealed
    for _, e in ipairs(h.enemies) do
      if e.sapping then busy = e end
      if e.type == "wraith" and not e.hidden then revealed = true end
    end
    check(busy and math.abs(busy.sapping.left - wl) < 0.02, "a sapper at work keeps its progress")
    check(busy and busy.sapping.tower.x == worker.sapping.tower.x and busy.sapping.tower.y == worker.sapping.tower.y, "on the same tower")
    check(revealed, "a revealed Wraith stays revealed")

    -- Step 8: Husk, Rift Hound, Voidplate, Shardwing, Brood Mother (and
    -- her Mites), Hollow Priest
    do
      for _, id in ipairs({ "husk", "rift_hound", "voidplate", "shardwing", "brood_mother", "mite", "hollow_priest" }) do
        check(Enemy.types[id] ~= nil and Enemy.sheets[id] ~= nil, id .. " has a type and a walk sheet")
      end
      local T_ = Enemy.types
      check(T_.rift_hound.speed > T_.husk.speed and T_.rift_hound.health < T_.husk.health, "the Rift Hound is a runner")
      check(T_.voidplate.armor and T_.voidplate.shield, "the Voidplate is armored and carries a shield")
      check(T_.shardwing.flying and T_.shardwing.magicResist, "the Shardwing flies and is warded")
      check(Enemy.sheets.mite == Enemy.sheets.brood_mother and Enemy.DRAW_HEIGHT.mite < Enemy.DRAW_HEIGHT.brood_mother,
        "Mites draw small from the Brood Mother's sheet")
      check(T_.mite.swarm, "Mites are a swarm")
      local hasPower = function(id, name)
        for _, p in ipairs(Enemy.powers(id)) do if p.name == name then return p end end
      end
      local raise = hasPower("hollow_priest", "Raise dead")
      check(hasPower("hollow_priest", "Mend") and raise and raise.short == "raises husks as it walks",
        "the Hollow Priest mends and raises Husks")
      check(hasPower("necromancer", "Raise dead").short == "raises zombies as it walks", "the Necromancer still raises zombies")

      local g = newGame()
      local v = spawn(g, "voidplate")
      local hp = v.health
      for _ = 1, 6 do v:takeDamage(50, "magic") end
      check(v.health == hp and v.shield == 0, "the Voidplate's shield takes the first 6 tower hits")
      v:takeDamage(100, "physical")
      check(math.abs((hp - v.health) - 60) < 0.01, "then its plate turns 40% of physical: " .. (hp - v.health))

      local sw = spawn(g, "shardwing")
      check(sw.flying and #sw.road.xs == 2, "the Shardwing flies straight")
      local s0 = sw.health
      sw:takeDamage(100, "magic")
      check(math.abs((s0 - sw.health) - 65) < 0.01, "the Shardwing wards off 35% of magic")

      for _, e in ipairs(g.enemies) do e.dead = true; e.state = "dead"; e.removed = true; e._counted = true end
      g.enemies = {}
      local bm = spawn(g, "brood_mother")
      step(g, 2)
      bm:takeDamage(bm.health + 10)
      step(g, 0.05)
      local mites = 0
      for _, e in ipairs(g.enemies) do if e.type == "mite" and not e.dead then mites = mites + 1 end end
      check(mites == 6, "the Brood Mother bursts into 6 Mites: " .. mites)

      for _, e in ipairs(g.enemies) do e.dead = true; e.state = "dead"; e.removed = true; e._counted = true end
      g.enemies = {}
      local pr = spawn(g, "hollow_priest")
      step(g, 1)
      pr.summonTimer = 0.01
      step(g, 0.1)
      local husks = 0
      for _, e in ipairs(g.enemies) do if e.type == "husk" then husks = husks + 1 end end
      check(husks == 1, "the Hollow Priest raises a Husk: " .. husks)
    end
end
