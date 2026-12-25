-- foes: foe powers (armor, enrage, raise dead, dragon flight and breath), wave mix.
-- T.mode "play" (love . --test balance): a bot plays every field and prints the results.
-- Run with: love . --test foes
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check

    local g
    local archetypes

    local function setup()
      local Save = require 'systems.save'
      require('systems.prefs').set("autoCallWaves", false)
      Save.setCurrentSlot(1)
      Save.updateFactionSelection(nil or "radiant")
      Save.updateHeroSelection(nil or "galahad")
    end
    local function newGame(level)
      local Selection = require 'utils.selection'
      local game = require('states.game').new()
      game:setup(Selection.resolveFaction(nil or "radiant"), nil or "galahad", level or "sunlit_meadows")
      Gamestate.switch(game)
      return game
    end
    local function step(game, secs) local n = math.floor(secs * 60); for _ = 1, n do game:simulate(1/60) end end
    local function count(game, t) local n = 0; for _, e in ipairs(game.enemies) do if e.type == t and not e.dead then n = n + 1 end end; return n end

    local function test()
      setup()
      local Enemy = require 'systems.enemy'
      Enemy.init()
      for id, def in pairs(Enemy.types) do
        if def.spriteSheet then check(Enemy.sheets[id] ~= nil, "walk sheet loads for " .. id) end
      end
      g = newGame()
      -- spawn helpers
      g.wave = 1
      local function spawn(t) g.waveEnemies = { t }; g:spawnEnemy(); return g.enemies[#g.enemies] end

      -- damage kinds
      check(Enemy.damageKind("arrow") == "physical" and Enemy.damageKind("bomb") == "physical", "arrow/bomb physical")
      check(Enemy.damageKind("holy") == "magic" and Enemy.damageKind("void") == "magic", "holy/void magic")
      local orc = spawn("orc"); local h0 = orc.health
      orc:takeDamage(100, "physical"); check(math.abs((h0 - orc.health) - 65) < 0.01, "orc armor: 100 physical -> 65 (" .. (h0 - orc.health) .. ")")
      local h1 = orc.health; orc:takeDamage(10, "magic"); check(math.abs((h1 - orc.health) - 10) < 0.01, "orc takes full magic")
      local h2 = orc.health; orc:takeDamage(10); check(math.abs((h2 - orc.health) - 10) < 0.01, "champion damage ignores armor")
      check(not orc.enraged, "orc not enraged above half: " .. orc.health .. "/" .. orc.maxHealth)
      orc:takeDamage(orc.health - orc.maxHealth * 0.45)
      step(g, 0.05)
      check(orc.enraged, "orc enraged below half")
      check(math.abs(orc.currentSpeed - orc.speed * 1.4) < 0.01, "enraged speed x1.4")
      local dragon = spawn("dragon"); local d0 = dragon.health
      dragon:takeDamage(100, "magic"); check(math.abs((d0 - dragon.health) - 75) < 0.01, "dragon resists magic: 100 -> 75")
      local d1 = dragon.health; dragon:takeDamage(100, "physical"); check(math.abs((d1 - dragon.health) - 100) < 0.01, "dragon full physical")
      check(#dragon.road.xs == 2, "dragon road is a straight line (2 points)")
      -- skeleton immune to dot
      local sk = spawn("skeleton"); sk:applyDot(10, 3)
      check(sk.effects.dot == nil, "skeleton ignores damage over time")
      local z = spawn("zombie"); z:applyDot(10, 3); check(z.effects.dot ~= nil, "zombie takes damage over time")
      step(g, 0.05)
      -- towers: real projectile path
      g.enemies = {}
      local Tower = require 'systems.tower'
      -- necromancer raises
      local nec = spawn("necromancer")
      local before = #g.enemies
      local wt = g.waveTotal
      step(g, 3.2)
      check(count(g, "zombie") == 2, "necromancer raised 2 zombies at 3s: " .. count(g, "zombie"))
      check(g.waveTotal == wt + 2, "wave total counts raised dead")
      local zz; for _, e in ipairs(g.enemies) do if e.raised then zz = e end end
      check(zz and zz.value == 2, "raised zombie bounty 2: " .. tostring(zz and zz.value))
      check(zz and math.abs(zz.distance - nec.distance) <= 40 and (zz.x - nec.x)^2 + (zz.y - nec.y)^2 < 60^2, "raised zombie walks on from the caster: at " .. tostring(zz and math.floor(zz.distance)) .. " vs " .. math.floor(nec.distance))
      check(zz and zz.maxHealth < 100 * (g.hpScale or 1), "raised zombie weaker: " .. (zz and zz.maxHealth or -1))
      step(g, 12.2)
      check(count(g, "zombie") == 6, "max 6 raised: " .. count(g, "zombie"))
      step(g, 7)
      check(count(g, "zombie") == 6, "no more than 6")
      -- held necromancer does not raise
      g.enemies = {}
      local nec2 = spawn("necromancer")
      nec2:applySlowEffect(1, 10)
      step(g, 5)
      check(count(g, "zombie") == 0, "stunned necromancer raises nobody")
      -- dragon breath scorches nearest tower
      g.enemies = {}; g.towers = {}
      local dr = spawn("dragon")
      local t = Tower.create("archer_tower", dr.x + 32, dr.y); table.insert(g.towers, t)
      step(g, 4.1)
      check((t.scorched or 0) > 2, "breath scorched the tower: " .. tostring(t.scorched))
      local fired = 0; local att = t.attack; t.attack = function(...) fired = fired + 1; return att(...) end
      step(g, 1.0)
      check(fired == 0, "scorched tower does not fire (" .. fired .. ")")
      step(g, 2)
      check(fired > 0, "fires again after the scorch (" .. fired .. ")")
      check((t.scorched or 0) == 0 or t.scorched > 2, "scorch wears off (or a new breath)")
      -- notice on first sighting
      local seen = false
      for _, m in ipairs(g.errorMessages) do if m.message:find("^Dragon: flies") then seen = true end end
      check(seen or g.foesSeen.dragon, "dragon notice shown")
      local orcMsg; for _, m in ipairs(g.errorMessages) do if m.message:find("^Orc") then orcMsg = m.message end end
      print("notice examples:"); for _, m in ipairs(g.errorMessages) do print("   ", m.message) end
      check(Enemy.powers("zombie")[1] == nil and #Enemy.powers("dragon") == 3, "powers: zombie none, dragon 3")
      -- dragon lines shown when next wave has a dragon
      g.enemies = {}; g.waveEnemies = {}; g.waveInProgress = false; g.wave = 7
      check(g:dragonLines(), "flight line warns before wave 8")
      g.wave = 3; check(not g:dragonLines(), "no flight line before wave 4")
      -- a foe at the keep: life lost at once, then the assault plays out
      g = newGame()
      g.wave = 1
      local Fx = require 'systems.battle_fx'
      local zk = spawn("zombie")
      local lives0 = g.lives
      zk.distance = zk.road:length() - 4; zk:placeAt()
      for _ = 1, 120 do g:simulate(1 / 60); if g.lives < lives0 then break end end
      check(g.lives == lives0 - 1, "a foe at the keep costs a life at once")
      check(#g.fx.assaults == 1 and g.fx.assaults[1].enemy == zk, "the foe's assault on the gate starts")
      check(g.keepBurst and g.keepBurst < 0, "the keep's rays wait for the strike")
      local found = false
      for _, e in ipairs(g.enemies) do if e == zk then found = true end end
      check(not found, "the foe leaves the field (no longer a target)")
      g.fx:update(Fx.ASSAULT_TIME * 0.2)
      local sx0 = g.fx:keepShake()
      check(sx0 == 0, "the gate is still before the strike")
      g.fx:update(Fx.ASSAULT_TIME * 0.3)
      local sx1, sy1 = g.fx:keepShake()
      check(sx1 ~= 0 or sy1 ~= 0, "the gate shakes after the strike")
      g.fx:update(Fx.ASSAULT_TIME)
      check(#g.fx.assaults == 0 and g.fx:keepShake() == 0, "the assault ends")
      require('systems.prefs').set("reduceMotion", true)
      g.fx:keepAssault(zk)
      g.keepBurst = nil
      local zr = spawn("zombie"); local l1 = g.lives
      zr.distance = zr.road:length() - 4; zr:placeAt()
      for _ = 1, 120 do g:simulate(1 / 60); if g.lives < l1 then break end end
      check(g.keepBurst and g.keepBurst >= 0, "Reduce motion: the rays show at once")
      g.fx:update(0.2)
      check(g.fx:keepShake() == 0, "Reduce motion: no shake")
      g.fx:update(0.2)
      check(#g.fx.assaults == 0, "Reduce motion: a short fade")
      require('systems.prefs').set("reduceMotion", false)

      -- wave mix: the old formula (levels without a script)
      local Waves = require 'data.waves'
      for w = 1, 15 do
        local c = {}
        for _, t in ipairs(Waves.generated(w)) do c[t] = (c[t] or 0) + 1 end
        if w == 8 then check((c.dragon or 0) == 1, "formula wave 8: one dragon") end
        if w == 12 then check((c.dragon or 0) == 3, "formula wave 12: three dragons") end
        if w < 8 then check((c.dragon or 0) == 0, "formula: no dragon in wave " .. w) end
      end
      -- scripted waves (data/waves.lua)
      local Levels = require 'data.levels'
      local problems = Waves.validate(Levels, Enemy.types)
      check(#problems == 0, "every wave script is valid" .. (#problems > 0 and (": " .. table.concat(problems, "; ")) or ""))
      for _, fac in ipairs({ "radiant", "shadow", "twilight" }) do
        for _, lv in ipairs(Levels.list(fac)) do
          check(Waves.hasScript(lv.id), lv.id .. " has a wave script")
        end
      end
      -- level data, and roads against the HUD boxes. Crystal Spires and Nexus of Balance
      -- keep their painted roads under the see-through boxes (owner,
      -- 2026-12-16: no repaint).
      local HUD_PENDING = {}
      local Level = require 'systems.level'
      for _, lv in ipairs(Levels.all()) do
        local ok, why = Levels.validate(lv)
        check(ok, lv.id .. " level data is valid" .. (why and (": " .. why) or ""))
        local got = table.concat(Levels.hudConflicts(lv), " ")
        check(got == (HUD_PENDING[lv.id] or ""), lv.id .. " roads under the HUD: '" .. got .. "'")
      end
      -- the world maps (7 to 15): all painted
      for n = 7, 15 do check(Levels.WORLD[n] ~= nil, "world map " .. n .. " is there") end
      for n, lv in pairs(Levels.WORLD) do
        local ok, why = Levels.validate(lv)
        check(n >= 7 and n <= 15 and ok, "world map " .. n .. " level data is valid" .. (why and (": " .. why) or ""))
        check(#Levels.hudConflicts(lv) == 0, "world map " .. n .. " roads clear the HUD")
        check(love.filesystem.getInfo("sprites/maps/" .. lv.plate .. ".jpg") ~= nil, "world map " .. n .. " has its painting")
        check((Levels.get(lv.id) ~= nil) == (lv.waves ~= nil), "world map " .. n .. " can be played once it has waves")
      end
      -- playable world maps have waves, gold and foe health; they are in no
      -- faction's list, and every faction's map 6 leads to the first
      local listed = {}
      for _, lv in ipairs(Levels.all()) do listed[lv.id] = true end
      for _, f in ipairs({ "radiant", "shadow", "twilight" }) do
        local list = Levels.list(f)
        check(Levels.nextAfter(list[#list].id) == Levels.WORLD[7] and Levels.nextAfter(list[1].id) == list[2],
          f .. ": map 6 leads to map 7")
      end
      check(#Levels.world() == 9, "maps 7 to 15 can be played: " .. #Levels.world())
      for i, lv in ipairs(Levels.world()) do
        check(lv.map == 6 + i and Levels.WORLD[lv.map] == lv and lv.faction == "world", lv.id .. " is world map " .. 6 + i)
        check(Waves.hasScript(lv.id) and lv.startGold and lv.hpScale and lv.lives == 20, lv.id .. " has waves, gold and foe health")
        check(lv.difficulty >= 1 and lv.difficulty <= 4, lv.id .. " has a difficulty the map cards have a word for")
        check(not listed[lv.id] and Levels.isWorld(lv.id) and Levels.nextAfter(lv.id) == Levels.world()[i + 1],
          lv.id .. " leads to the next world map")
      end
      -- the spawn arrow follows its road, from every side of the map
      local function arrow(lv, i) local s = g.spawns[i]; return lv.id .. " spawn " .. i .. " points " .. s.dx .. "," .. s.dy end
      for _, c in ipairs({ { 11, 1, 1, 0 }, { 11, 2, -1, 0 }, { 8, 1, 0, 1 } }) do
        local lv = Levels.WORLD[c[1]]
        g:loadMap(lv)
        check(g.spawns[c[2]].dx == c[3] and g.spawns[c[2]].dy == c[4], arrow(lv, c[2]))
      end
      g:loadMap("sunlit_meadows")
      check(Level.canBuild(Level.build(Levels.get("haunted_forest")), 640 / 1.25, 26 / 1.25) == false,
        "no tower under the status box")
      check(Level.canBuild(Level.build(Levels.get("haunted_forest")), 1100 / 1.25, 670 / 1.25) == false,
        "no tower under the towers box")
      check(Waves.parse("6 zombie @0.8 +3 >2")[1].lane == 2, "parse reads count, gap, wait and entrance")
      check(Waves.parse("6 zombie ^2") == nil, "parse refuses an unknown option")
      local q = Waves.queue("crystal_spires", 1)
      check(#q == 6 and q[1].l == 1 and q[4].l == 2, "scripted entrances reach the queue")
      check(q[1].d == Waves.GAP and q[2].d == Waves.GAP, "default gap between foes")
      local q5 = Waves.queue("sunlit_meadows", 2)
      check(q5[6].d == 3, "a group's wait comes before its first foe")
      check(#Waves.types("sunlit_meadows", 99) == #Waves.types("sunlit_meadows", 10), "past the script the last wave repeats")
      -- radiant fields are raided by the dead, shadow fields by the warband
      local function share(id, kind)
        local n, all = 0, 0
        for w = 1, Waves.count(id) do
          for _, t in ipairs(Waves.types(id, w)) do all = all + 1; if t == kind then n = n + 1 end end
        end
        return n / all
      end
      check(share("sunlit_meadows", "orc") == 0, "no orcs on Sunlit Meadows")
      check(share("haunted_forest", "orc") > 0.4, "orcs lead the Haunted Forest waves")
      -- a scripted wave spawns in order, on its entrances, with its gaps
      g = newGame("crystal_spires")
      g.resources = 0
      g:startNextWave()
      check(#g.waveEnemies == 6, "wave 1 queue from the script")
      local spawned = {}
      for _ = 1, 60 * 12 do
        local before = #g.enemies
        g:simulate(1 / 60)
        if #g.enemies > before then spawned[#spawned + 1] = g.enemies[#g.enemies] end
        if #g.waveEnemies == 0 then break end
      end
      check(#spawned == 6, "all six spawned: " .. #spawned)
      local fromBranch = 0
      for i = 4, 6 do
        if spawned[i] and spawned[i].lane == 2 and spawned[i].road == g.map.roads[2] then fromBranch = fromBranch + 1 end
      end
      check(fromBranch == 3, "the skeletons come down the branch: " .. fromBranch)
      -- full wave 8 sim: a real battle with towers to make sure nothing breaks
      g = newGame("crystal_spires")
      g.resources = 99999

      archetypes(Enemy, Waves)
    end

    -- Batch A foes (Banshee, Goblin, Shaman, Troll) and tower targeting
    function archetypes(Enemy, Waves)
      -- rosters: each homeland's invaders, and the level card reads the scripts
      local function has(id, kind)
        for w = 1, Waves.count(id) do
          for _, t in ipairs(Waves.types(id, w)) do if t == kind then return true end end
        end
        return false
      end
      for _, id in ipairs({ "haunted_forest", "obsidian_caves", "necropolis" }) do
        local undead = has(id, "zombie") or has(id, "skeleton") or has(id, "necromancer") or has(id, "dragon")
        check(not undead, id .. ": no undead or dragons in the Iron Warband's raids")
        check(has(id, "goblin") and has(id, "shaman") and has(id, "troll"), id .. ": goblins, shamans and trolls come")
      end
      for _, id in ipairs({ "sunlit_meadows", "crystal_spires", "celestial_citadel" }) do
        check(has(id, "banshee") and not has(id, "dragon") and not has(id, "orc"), id .. ": banshees, no dragons or orcs")
      end
      local roster = Waves.roster("sunlit_meadows")
      check(roster[1].type == "zombie" and roster[1].first == 1, "roster starts with wave 1 foes")
      local firstBanshee
      for _, r in ipairs(roster) do if r.type == "banshee" then firstBanshee = r.first end end
      check(firstBanshee == 6, "roster: banshees first come in wave 6: " .. tostring(firstBanshee))

      g = newGame("haunted_forest")
      g.wave = 1
      local function spawn(t) g.waveEnemies = { t }; g:spawnEnemy(); return g.enemies[#g.enemies] end

      -- Banshee: a warded flyer
      local b = spawn("banshee")
      check(b.flying and #b.road.xs == 2, "banshee flies straight to the keep")
      local b0 = b.health; b:takeDamage(100, "magic")
      check(math.abs((b0 - b.health) - 60) < 0.01, "banshee wards off magic: 100 -> 60")
      local b1 = b.health; b:takeDamage(100, "physical")
      check(math.abs((b1 - b.health) - 100) < 0.01, "banshee takes full physical")
      check(Enemy.powers("banshee")[2].name == "Warded" and Enemy.powers("dragon")[2].name == "Scaled", "warded and scaled are named apart")
      check(g:dragonLines(), "a banshee in the field shows the flight line")

      -- Goblin: a runner
      check(Enemy.types.goblin.speed > Enemy.types.skeleton.speed and Enemy.types.goblin.health < Enemy.types.skeleton.health,
        "goblin is faster and frailer than a skeleton")

      -- Troll: the shield takes the first tower hits
      local tr = spawn("troll"); local hp = tr.health
      for _ = 1, 7 do tr:takeDamage(50, "physical") end
      check(tr.health == hp and tr.shield == 1, "troll shield blocks 7 hits, 1 left: " .. tr.shield)
      tr:takeDamage(30)
      check(tr.health == hp - 30 and tr.shield == 1, "champion damage goes past the shield and keeps it")
      tr:takeDamage(50, "magic")
      check(tr.health == hp - 30 and tr.shield == 0, "8th tower hit breaks the shield")
      local broke = false
      for _, ev in ipairs(tr.events) do if ev.kind == "shieldBroken" then broke = true end end
      check(broke, "breaking the shield is an event")
      tr:takeDamage(50, "magic")
      check(tr.health == hp - 80, "after the shield, hits land")
      g:handleFoeEvents(tr)

      -- Shaman: mends foes near it, not itself, not far ones
      for _, e in ipairs(g.enemies) do e.dead = true; e.state = "dead"; e.removed = true end
      g.enemies = {}
      local sh = spawn("shaman")
      local near = spawn("orc"); near.x, near.y = sh.x + 20, sh.y
      local far = spawn("orc"); far.x, far.y = sh.x + 400, sh.y + 400
      for _, e in ipairs({ sh, near, far }) do e.speed = 0; e.health = e.maxHealth * 0.5 end
      local n0, f0, s0 = near.health, far.health, sh.health
      sh.healTimer = 0.01
      step(g, 0.1)
      check(math.abs((near.health - n0) - near.maxHealth * 0.12) < 0.5, "shaman mends a near orc by 12%: " .. (near.health - n0))
      check(far.health == f0, "shaman does not reach a far orc")
      check(sh.health == s0, "shaman does not mend itself")
      check((g.stats.healed or 0) > 0, "mending is counted")
      near.health = near.maxHealth - 1
      sh.healTimer = 0.01
      step(g, 0.1)
      check(near.health == near.maxHealth, "mending stops at full health")

      -- Road left: shrinks as a foe walks
      local walker = spawn("zombie")
      local left0 = walker:remaining()
      step(g, 1)
      check(walker:remaining() < left0 - 20, "road left shrinks as it walks: " .. left0 .. " -> " .. walker:remaining())

      -- Batch B: the Feral Wilds
      for _, id in ipairs({ "misty_borderlands", "ethereal_ruins", "nexus_of_balance" }) do
        local others = has(id, "zombie") or has(id, "skeleton") or has(id, "necromancer") or has(id, "orc")
        check(not others and has(id, "wisp") and has(id, "golem") and has(id, "harpy"), id .. ": the Feral Wilds' own foes only")
      end
      check(Enemy.powers("wisp")[1].name == "Swarm", "wisps are a swarm")
      check(Enemy.sheets.shard == nil or Enemy.sheets.shard == Enemy.sheets.golem, "the shard draws with the golem's sheet")
      check((Enemy.DRAW_HEIGHT.shard or 0) < Enemy.DRAW_HEIGHT.golem, "the shard is drawn smaller")
      local hp = spawn("harpy")
      check(hp.flying and #hp.road.xs == 2, "harpy flies")
      -- a golem breaks into two shards that walk on from where it fell
      for _, e in ipairs(g.enemies) do e.dead = true; e.state = "dead"; e.removed = true; e._counted = true end
      g.enemies = {}
      local go = spawn("golem")
      step(g, 2)
      local wt, gold = g.waveTotal, g.resources
      local at = go.distance
      go:takeDamage(go.health + 10)
      step(g, 0.05)
      local shards = {}
      for _, e in ipairs(g.enemies) do if e.type == "shard" then shards[#shards + 1] = e end end
      check(#shards == 2, "golem splits into 2 shards: " .. #shards)
      check(g.waveTotal == wt + 2, "shards count toward the wave")
      check(g.resources >= gold + go.value, "the golem still pays its bounty")
      local near = true
      for _, sh in ipairs(shards) do
        if math.abs(sh.distance - at) > 32 or (sh.x - go.x) ^ 2 + (sh.y - go.y) ^ 2 > 40 ^ 2 then near = false end
      end
      check(near, "shards walk on from where the golem fell")
      shards[1]:takeDamage(1000)
      step(g, 0.05)
      local n = 0
      for _, e in ipairs(g.enemies) do if e.type == "shard" and not e.dead then n = n + 1 end end
      check(n == 1, "a slain shard does not split again")
      check(Enemy.powers("golem")[2] and Enemy.powers("golem")[2].name == "Splits", "golem lists Splits")

      -- Targeting priority
      local Tower = require 'systems.tower'
      local tw = Tower.create("archer_tower", 16, 16)
      check(tw.aim == "first", "towers aim at the first foe by default")
      local a = Enemy.create("zombie", walker.road, { distance = 5 * 32, offset = 0 })
      local c = Enemy.create("orc", walker.road, { distance = 2 * 32, offset = 0 })
      local list = { a, c }
      local px, py = c.x, c.y -- a point next to c
      tw.aim = "first"; check(tw:pickTarget(list, px, py, 9999) == a, "first: the foe furthest along")
      tw.aim = "last"; check(tw:pickTarget(list, px, py, 9999) == c, "last: the foe furthest back")
      tw.aim = "close"; check(tw:pickTarget(list, px, py, 9999) == c, "closest: the nearest foe")
      tw.aim = "strong"; check(tw:pickTarget(list, px, py, 9999) == c, "strongest: the orc (more health)")
      a.health = 1000; check(tw:pickTarget(list, px, py, 9999) == a, "strongest follows health")
      tw.aim = "first"
      check(tw:pickTarget(list, px, py, 5) == c, "range still limits the choice")
      a.hidden = true; check(tw:pickTarget(list, px, py, 9999) == c, "hidden foes cannot be targeted")

      -- The card and key step through the four
      g.selectedPlaced = tw
      g:cycleAim(1); check(tw.aim == "last", "aim steps First -> Last")
      g:cycleAim(1); g:cycleAim(1); check(tw.aim == "close", "-> Strongest -> Closest")
      g:cycleAim(1); check(tw.aim == "first", "and back to First")
      g:cycleAim(-1); check(tw.aim == "close", "backwards wraps to Closest")
      g.selectedPlaced = nil
      g:cycleAim(1) -- nothing selected: a hint, no change
      check(tw.aim == "close", "with no tower selected nothing changes")
    end

    -- Balance bot: builds, raises towers and shops for ranks by
    -- tests/build_bot.lua, posts the champion on the road and casts whenever
    -- it can; calls each wave as soon as the last one is over (no early-call
    -- gold).
    local function play()
      setup()
      local Enemy = require 'systems.enemy'
      local Levels = require 'data.levels'
      local Save = require 'systems.save'
      local Selection = require 'utils.selection'
      local Game = require 'states.game'
      local Bot = require 'tests.build_bot'
      local Achievement = require 'systems.achievement'
      local heroes = { radiant = "galahad", shadow = "malachi", twilight = "zephyr" }
      -- BOT_HERO=<id> leads its faction instead; BOT_HERO=custom leads the
      -- Radiant with a hero from the creator, BOT_ABILITIES=<q>,<w>,<e> its picks
      local lead = require('data.heroes').get(os.getenv("BOT_HERO") or "")
      if lead then heroes[lead.faction] = lead.id end
      local made = os.getenv("BOT_HERO") == "custom" and { name = "Tester", faction = "radiant", class = "tank", sex = "m",
        look = 1, hair = "med", shade = "medium", abilities = {} } or nil
      for a in (made and os.getenv("BOT_ABILITIES") or ""):gmatch("[%w_]+") do made.abilities[#made.abilities + 1] = a end
      local totals = {}
      for slot, fac in ipairs({ "radiant", "shadow", "twilight" }) do
       -- BOT_FACTION=<id> plays that faction's fields only
       if not os.getenv("BOT_FACTION") or os.getenv("BOT_FACTION") == fac then
        -- Each faction is a new campaign: its own slot and crowns, and the
        -- deeds earned again (the tests' own save folder), so a faction
        -- played alone matches the full run
        Save.setCurrentSlot(slot)
        love.filesystem.remove(Achievement.FILE)
        Achievement.reload()
        Save.updateFactionSelection(fac); Save.updateHeroSelection(heroes[fac])
        if made and made.faction == fac then
          assert(require('systems.custom_hero').save(made))
          heroes[fac] = "custom"
          Save.updateHeroSelection("custom")
        end
        local spent = {} -- gold per tower type in the last battle
        -- the faction's own maps, then the shared world maps built so far
        local fields = {}
        for _, lv in ipairs(Levels.list(fac)) do fields[#fields + 1] = lv end
        for _, lv in ipairs(Levels.world()) do fields[#fields + 1] = lv end
        for _, lv in ipairs(fields) do
         -- BOT_LEVEL=<id> plays that one field only (tools/test.sh balance)
         if not os.getenv("BOT_LEVEL") or os.getenv("BOT_LEVEL") == lv.id then
          -- The lead places its points before each field as Auto would
          -- (a player who spends them; partners already fight on Auto)
          do
            local Stats, HL = require 'systems.stats', require 'systems.hero_level'
            local hid = heroes[fac]
            local pts = os.getenv("BOT_NO_POINTS") and {} or Stats.autoSpend(require('data.heroes').get(hid), HL.level(hid))
            Stats.save(hid, pts)
            Stats.setAuto(hid, not os.getenv("BOT_NO_POINTS"))
          end
          -- The Workshop, with the crowns of the battles before (BOT_NO_RANKS=1
          -- never shops)
          local bought = os.getenv("BOT_NO_RANKS") and {} or Bot.shop(spent)
          print("SHOP " .. lv.id .. " " .. (#bought > 0 and table.concat(bought, ", ") or "nothing")
            .. " | crowns left " .. require('systems.treasury').balance())
          -- Foes take a random lane offset: a fixed seed per field keeps
          -- runs comparable (BOT_SEED=<n> tries another)
          love.math.setRandomSeed(tonumber(os.getenv("BOT_SEED") or "1"))
          -- BOT_AT, BOT_ALLY=<n>: the bonus objective's place (units before the
          -- keep) and the ally's health
          local bonus = require('data.objectives').get(lv.id)
          if bonus then
            bonus.at = bonus.at and tonumber(os.getenv("BOT_AT") or "") or bonus.at
            bonus.health = bonus.kind == "ally" and tonumber(os.getenv("BOT_ALLY") or "") or bonus.health
          end
          local game = Game.new()
          game:setup(Selection.resolveFaction(fac), heroes[fac], lv.id)
          Gamestate.switch(game)
          g = game
          local bot = Bot.new(g, lv.id)
          local _, airAll = Bot.lines(g, lv.id, 1)
          -- champion post: 10 units (320 px) before the keep on the first
          -- entrance's road. On most maps with two entrances this stretch is
          -- shared; on The Dawnward Pass the roads share only the last 5.5
          -- units, so the champion meets the first road's walkers only
          if g.hero then
            local r1 = g.map.roads[1]
            -- BOT_BONUS=1 posts it at the bonus objective's gate or ally
            local o = os.getenv("BOT_BONUS") and g.objective and g.objective.left and g.objective
            g.hero:moveTo(r1:pointAt(math.max(0, r1:length() - (o and o.left or 320))))
          end
          -- BOT_MOVE=<units> sends the ally of a bonus objective that much
          -- farther from the keep (negative: closer) before wave 1,
          -- BOT_SIDE=1 to the road's other edge
          local ally = g.objective and g.objective.kind == "ally" and g.objective
          if ally and (os.getenv("BOT_MOVE") or os.getenv("BOT_SIDE")) then
            local l = math.max(ally.near, math.min(ally.far, ally.left + 32 * tonumber(os.getenv("BOT_MOVE") or "0")))
            local x, y, nx, ny = ally.road:pointAt(ally.road:length() - l)
            local off = ally.off * (os.getenv("BOT_SIDE") == "1" and -1 or 1)
            ally:sendTo(x + nx * off, y + ny * off)
            for _ = 1, 60 * 20 do if not ally.goal then break end ally:update(1 / 60) end
            if os.getenv("BOT_BONUS") and g.hero then g.hero:moveTo(ally.road:pointAt(ally.road:length() - ally.left)) end
          end
          local guard = 0
          while not g.isGameOver and not g.bossPending and guard < 60 * 60 * 40 do
            if not g.waveInProgress then bot:spend(); g:startNextWave() end
            if guard % 60 == 0 then
              bot:spend()
              if g.hero then for i = 1, 3 do if not g.hero:blocked(i) then g.hero:cast(i) end end end
            end
            g:simulate(1 / 60); guard = guard + 1
          end
          -- Time at normal speed: what the bot played (it calls each wave at
          -- once), and with the 12 s auto-call wait before every wave after
          -- the first, as a player who never calls early sees it
          local secs = guard / 60
          local waited = secs + Game.AUTO_CALL_DELAY * math.max(0, g.wave - 1)
          local function mmss(t) return string.format("%d:%02d", math.floor(t / 60), math.floor(t % 60)) end
          local lk = {}
          for t, n in pairs(g.stats.leaks or {}) do lk[#lk + 1] = t .. "=" .. n end
          table.sort(lk)
          local lw = {}
          for t, waves in pairs(g.stats.leakWaves or {}) do for w, n in pairs(waves) do lw[#lw + 1] = t .. "@" .. w .. "x" .. n end end
          table.sort(lw)
          print("LEAKS " .. lv.id .. " " .. table.concat(lk, " ") .. " | " .. table.concat(lw, " "))
          local flyLeaks = 0
          for t, n in pairs(g.stats.leaks or {}) do if Enemy.types[t] and Enemy.types[t].flying then flyLeaks = flyLeaks + n end end
          local kinds = {}
          for _, t in ipairs(g.towers) do
            local k = kinds[t.id] or { 0, 0, 0 }
            kinds[t.id] = k
            k[t.level or 1] = k[t.level or 1] + 1
          end
          local kl = {}
          for k, n in pairs(kinds) do kl[#kl + 1] = k .. "=" .. table.concat(n, "/") end -- at rank I/II/III, then paths a, b
          for _, t in ipairs(g.towers) do if t.path then local k = "path " .. t.pathName; kinds[k] = (kinds[k] or 0) + 1 end end
          for k, n in pairs(kinds) do if type(n) == "number" then kl[#kl + 1] = k .. "=" .. n end end
          table.sort(kl)
          print("TOWERS " .. lv.id .. " " .. table.concat(kl, " "))
          print(string.format("PLAY %-8s %-18s %-7s wave %2d/%2d lives %2d towers %2d raised %3d scorched %3d",
            fac, lv.id, (g.victory or g.bossPending) and "WIN" or (g.isGameOver and "LOSS" or "TIMEOUT"), g.wave, g.maxWaves, g.lives, #g.towers,
            g.stats.raised or 0, g.stats.scorched or 0))
          print(string.format("TIME %-18s played %s, with auto-call waits %s  air %2.0f%% of foe health-seconds, flyers leaked %d",
            lv.id, mmss(secs), mmss(waited), airAll * 100, flyLeaks))
          if g.objective then
            local o, text = g.objective, g.objective:status()
            print(string.format("BONUS %-18s %-4s %-6s with %s: %s%s", lv.id, o.kind,
              o:earned(g.victory == true) and "earned" or "missed", g.hero and g.hero.id or "nobody", text,
              o.health and string.format(" (health %d of %d, struck for %d)", math.floor(o.health),
                o.maxHealth, o.taken or 0) or o.killedAt and string.format(" (at %d%% of its road)", math.floor(o.killedAt * 100))
                or o.heldAt and " (in wave " .. o.heldAt .. ")" or ""))
          end
          totals[#totals + 1] = { id = lv.id, secs = secs, waited = waited }
          check(g.victory or g.bossPending, "bot wins " .. fac .. " " .. lv.id)
          -- A boss map: the fight from what this battle carries over
          if g.bossPending then
            local c = g.bossPending.carry
            local BossFight = require 'systems.boss_fight'
            -- the party, as the fight screen builds it: the carried partner
            -- (its level and points from the profile) and the first tower
            local function fight(seed)
              local x = BossFight.new({ boss = c.boss, hero = c.hero, level = c.level, spent = c.spent, lives = c.lives,
                towers = c.towers, towerPick = #c.towers > 0 and 1 or nil,
                partner = c.partner and require('systems.party').spec(c.partner) or nil,
                faction = c.faction, supplies = {}, seed = seed })
              return x, require('tests.boss_policy').play(x, 400)
            end
            local f, r = fight(1)
            -- one roll of the dice says little: the share won over 40, held
            -- to the same 65% as the boss suites
            local rolls, won = 40, r == "win" and 1 or 0
            for seed = 2, rolls do
              local _, r2 = fight(seed)
              if r2 == "win" then won = won + 1 end
            end
            local share = 100 * won / rolls
            local p2 = f.party[2]
            print(string.format("BOSS %-18s wins %d%%; seed 1 %s in %d rounds: level %d with %s, lives %d, towers %d, volley %d, health left %d/%d",
              lv.id, math.floor(share), tostring(r), f.round - 1, c.level, p2 and (p2.name .. " level " .. (p2.level or 1)) or "no partner",
              c.lives, #c.towers, math.floor(f:volley() + 0.5), f.champ.hp, f.champ.maxHp))
            -- what it brought, as tests/boss.lua BOT_CARRY keeps it
            local groups, order = {}, {}
            for _, tw in ipairs(c.towers) do
              local key = tw.type .. " " .. tw.rank
              if not groups[key] then groups[key] = { t = tw, n = 0 }; order[#order + 1] = key end
              groups[key].n = groups[key].n + 1
            end
            for _, key in ipairs(order) do
              local tw = groups[key].t
              print(string.format("CARRY %-18s %s x%d %s dps %.2f rate %.3f", lv.id, key, groups[key].n, tw.kind, tw.dps, tw.rate))
            end
            check(share >= 65, "bot beats the boss after " .. lv.id .. " in " .. math.floor(share) .. "% of fights (needs 65%)")
            -- as BossFightState:claimWin: the map's victory and the boss's own pay
            g.bossPending = nil
            Gamestate.switch(g)
            g:gameOver(share >= 65, f:bossDef())
          end
          spent = bot.spent
          if g.hero then print(string.format("HERO %-18s falls %d level %d xp %d kills %d", lv.id, g.hero.falls or 0, g.hero.level or 1, g.hero.xpGained or 0, g.hero.kills or 0)) end
         end
        end
       end
      end
      -- Battle lengths, longest first
      table.sort(totals, function(a, b) return a.waited > b.waited end)
      local parts = {}
      for _, t in ipairs(totals) do
        parts[#parts + 1] = string.format("%s %d:%02d", t.id, math.floor(t.waited / 60), math.floor(t.waited % 60))
      end
      print("LENGTHS with auto-call waits, normal speed: " .. table.concat(parts, ", "))
    end

    local function run()
      if T.mode == "play" then return play() end
      test()
    end

    run()
end
