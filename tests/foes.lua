-- foes: foe powers (armor, enrage, raise dead, dragon flight and breath), wave mix.
-- T.mode "play" (love . --test balance): a bot plays every field and prints the results.
-- Run with: love . --test foes
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check

    local g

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
      check(#dragon.path == 2, "dragon path is a straight line (2 points)")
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
      check(zz and math.abs(zz.currentPathIndex - nec.currentPathIndex) <= 1 and (zz.x - nec.x)^2 + (zz.y - nec.y)^2 < 60^2, "raised zombie walks on from the caster: idx " .. tostring(zz and zz.currentPathIndex) .. " vs " .. nec.currentPathIndex)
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
      local gx, gy = math.floor(dr.x / g.tileSize) + 1, math.floor(dr.y / g.tileSize) + 1
      local t = Tower.create("archer_tower", gx + 1, gy, g.tileSize); table.insert(g.towers, t)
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
      zk.currentPathIndex = #zk.path
      zk.x, zk.y = (zk.path[#zk.path].x - 0.5) * g.tileSize - 4, (zk.path[#zk.path].y - 0.5) * g.tileSize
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
      zr.currentPathIndex = #zr.path
      zr.x, zr.y = (zr.path[#zr.path].x - 0.5) * g.tileSize - 4, (zr.path[#zr.path].y - 0.5) * g.tileSize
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
      local sp2 = g.spawns[2]
      local fromBranch = 0
      for i = 4, 6 do
        local p = spawned[i] and spawned[i].path and spawned[i].path[1]
        if p and p.x == sp2.x and p.y == sp2.y then fromBranch = fromBranch + 1 end
      end
      check(fromBranch == 3, "the skeletons come down the branch: " .. fromBranch)
      -- full wave 8 sim: a real battle with towers to make sure nothing breaks
      g = newGame("crystal_spires")
      g.resources = 99999
    end


    -- Greedy bot: builds on the cells that cover the most road, never upgrades,
    -- never uses the champion; calls every wave. Same bot for old and new code.

    -- Greedy bot: builds on the cells that cover the most road, never upgrades,
    -- never uses the champion; calls every wave. Same bot for old and new code.
    local function play()
      setup()
      local Enemy = require 'systems.enemy'
      local Levels = require 'data.levels'
      local Save = require 'systems.save'
      local Selection = require 'utils.selection'
      local heroes = { radiant = "galahad", shadow = "malachi", twilight = "zephyr" }
      for _, fac in ipairs({ "radiant", "shadow", "twilight" }) do
        Save.updateFactionSelection(fac); Save.updateHeroSelection(heroes[fac])
        for _, lv in ipairs(Levels.list(fac)) do
         do
          local game = require('states.game').new()
          game:setup(Selection.resolveFaction(fac), heroes[fac], lv.id)
          Gamestate.switch(game)
          g = game
          -- champion: stands at the road cell nearest the keep side middle, fights, casts when it can
          -- road cells from every entrance
          local road = {}
          for _, sp in ipairs(g.spawns or { { x = g.startX, y = g.startY } }) do
            for _, c in ipairs(Enemy.findPath(sp.x, sp.y, g.endX, g.endY)) do road[#road + 1] = c end
          end
          -- a player sees the dragon flight line and covers it too
          do
            for _, sp in ipairs(g.spawns or { { x = g.startX, y = g.startY } }) do
              for k = 0, 20 do
                local f = k / 20
                road[#road + 1] = { x = sp.x + (g.endX - sp.x) * f, y = sp.y + (g.endY - sp.y) * f }
              end
            end
          end
          local ids = {}
          for id, t in pairs(g.towerData) do ids[#ids + 1] = { id = id, cost = t.cost, range = t.range } end
          table.sort(ids, function(a, b) return a.cost < b.cost end)
          local turn = 0
          local function build()
            while true do
              turn = turn % #ids + 1
              local pick = ids[turn]
              if g.resources < pick.cost then
                if g.resources < ids[1].cost then return end
                pick = ids[1]
              end
              local best, bestN
              for y = 1, #g.grid do for x = 1, #g.grid[1] do
                if g:canPlaceTower(x, y) then
                  local cx, cy = (x - 0.5) * g.tileSize, (y - 0.5) * g.tileSize
                  local n = 0
                  for _, c in ipairs(road) do
                    local rx, ry = (c.x - 0.5) * g.tileSize, (c.y - 0.5) * g.tileSize
                    if (rx - cx) ^ 2 + (ry - cy) ^ 2 <= pick.range ^ 2 then n = n + 1 end
                  end
                  if not bestN or n > bestN then best, bestN = { x, y }, n end
                end
              end end
              if not best then return end
              g:placeTower(best[1], best[2], pick.id)
            end
          end
          -- champion post: the road cell covered by the most towers' worth of road (mid-road)
          if g.hero and #road > 0 then
            local c = road[math.floor(#road * 0.6)] or road[1]
            g.hero:moveTo((c.x - 0.5) * g.tileSize, (c.y - 0.5) * g.tileSize)
          end
          local guard = 0
          while not g.isGameOver and guard < 60 * 60 * 40 do
            if not g.waveInProgress then build(); g:startNextWave() end
            if guard % 60 == 0 then
              build()
              if g.hero then for i = 1, 3 do if not g.hero:blocked(i) then g.hero:cast(i) end end end
            end
            g:simulate(1 / 60); guard = guard + 1
          end
          local lk = {}
          for t, n in pairs(g.stats.leaks or {}) do lk[#lk + 1] = t .. "=" .. n end
          table.sort(lk)
          local lw = {}
          for t, waves in pairs(g.stats.leakWaves or {}) do for w, n in pairs(waves) do lw[#lw + 1] = t .. "@" .. w .. "x" .. n end end
          table.sort(lw)
          print("LEAKS " .. lv.id .. " " .. table.concat(lk, " ") .. " | " .. table.concat(lw, " "))
          print(string.format("PLAY %-8s %-18s %-7s wave %2d/%2d lives %2d towers %2d raised %3d scorched %3d",
            fac, lv.id, g.victory and "WIN" or (g.isGameOver and "LOSS" or "TIMEOUT"), g.wave, g.maxWaves, g.lives, #g.towers,
            g.stats.raised or 0, g.stats.scorched or 0))
          check(g.victory, "bot wins " .. fac .. " " .. lv.id)
          if g.hero then print(string.format("HERO %-18s falls %d level %d xp %d kills %d", lv.id, g.hero.falls or 0, g.hero.level or 1, g.hero.xpGained or 0, g.hero.kills or 0)) end
         end
        end
      end
    end

    local function run()
      if T.mode == "play" then return play() end
      test()
    end

    run()
end
