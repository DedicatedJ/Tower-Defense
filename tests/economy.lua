-- economy: crowns paid by battles, the Quartermaster, supplies, back pay.
-- Run with: love . --test economy
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check
    local spots = T.spots

    local g
    local function sim(sec) for _ = 1, math.floor(sec * 60) do g:simulate(1 / 60); if g.isGameOver then return end end end
    local function clearWave()
      local guard = 0
      while g.waveInProgress and guard < 5000 do
        for _, e in ipairs(g.enemies) do if not e.dead then e:takeDamage(1e6) end end
        g:simulate(0.1); guard = guard + 1
      end
    end
    local function newGame(level)
      local Selection = require 'utils.selection'
      g = require('states.game').new()
      g:setup(Selection.resolveFaction("radiant"), "galahad", level or "sunlit_meadows")
      Gamestate.switch(g)
      return g
    end

    local function run()
      local Save = require 'systems.save'
      local T = require 'systems.treasury'
      local Wares = require 'data.wares'
      require('systems.prefs').set("autoCallWaves", false)
      require('systems.input').resetAll()
      Save.setCurrentSlot(1)
      Save.updateFactionSelection("radiant")
      Save.updateHeroSelection("galahad")
      check(T.balance() == 0, "new profile starts with 0 crowns: " .. T.balance())

      -- Win a battle (no sells, full lives -> 3 stars, first clear)
      newGame()
      local start = g.resources
      for w = 1, g.maxWaves do
        local before = g.resources
        g:startNextWave(); clearWave()
        if w == 1 then
          local bounty = g.stats.bounty
          check(g.stats.waveRewards == 18, "wave 1 reward 18 gold: " .. tostring(g.stats.waveRewards))
        end
        if g.isGameOver then break end
      end
      check(g.isGameOver and g.victory, "battle won")
      local pay = g.payout
      local deeds = g.stats.deedCrowns or 0
      print("deed crowns this battle", deeds)
      check(pay and pay.total == 60 + 60 + 100 + deeds, "victory pays 220 crowns plus deeds: " .. tostring(pay and pay.total))
      check(T.balance() == 220 + deeds, "balance 220 plus deeds: " .. T.balance())
      local raw = love.filesystem.read("save/profile_1.json")
      check(raw and raw:find('"crowns":' .. (220 + deeds)), "crowns saved to profile file")
      local R = require 'systems.battle_results'
      R.prepare(g); local d = g.resultsData
      local found
      for _, c in ipairs(d.spoils) do if c.kind == "crowns" then found = c end end
      check(found and found.title == "+" .. (220 + deeds) .. " crowns", "results scroll shows crowns: " .. tostring(found and found.title .. " / " .. found.note))

      -- Wave hp scaling
      newGame()
      g:startNextWave(); g.wave = 5; g:spawnEnemy()
      local e = g.enemies[#g.enemies]
      check(e and e.maxHealth == math.floor(e.health), "spawned")
      print("wave 5 foe hp", e and e.maxHealth)

      -- Buy everything
      local p = Save.getCurrentProfile(); p.crowns = 3000; Save.saveProfile(p, 1)
      require('systems.achievement').reload()
      local ok, why = T.buy(Wares.get("power_core")); check(ok, "buy Power Core")
      ok, why = T.buy(Wares.get("power_core")); check(not ok and why:find("already"), "relic not bought twice: " .. tostring(why))
      for _, id in ipairs({ "tower_crystal", "agility_shard", "heroic_sword", "sage_amulet", "swiftness_boots" }) do
        check(T.buy(Wares.get(id)), "buy " .. id)
      end
      T.buy(Wares.get("gold_potion")); T.buy(Wares.get("gold_potion"))
      T.buy(Wares.get("repair_kit")); T.buy(Wares.get("freeze_potion"))
      local spent = 350 + 260 + 320 + 220 + 280 + 160 + 140 + 90 + 110
      check(T.balance() == 3000 - spent, "balance after buys " .. T.balance() .. " expected " .. (3000 - spent))
      check(T.stock("gold_potion") == 2, "2 gold potions")
      p = Save.getCurrentProfile(); p.crowns = 5; Save.saveProfile(p, 1)
      ok, why = T.buy(Wares.get("repair_kit")); check(not ok and why == "Need 85 more crowns", "can't afford: " .. tostring(why))

      -- Battle with relics and supplies
      newGame()
      local Tower = require 'systems.tower'
      local base = Tower.HUMAN.archer_tower or select(2, next(Tower.HUMAN))
      local id; for k in pairs(g.towerData) do id = k end
      local baseData = g.towersFor(g.selectedFaction)[id]
      check(math.abs(g.towerData[id].damage - baseData.damage * 1.1) < 1e-6, "tower damage +10%: " .. g.towerData[id].damage)
      check(math.abs(g.towerData[id].range - baseData.range * 1.08) < 1e-6, "tower range +8%")
      check(math.abs(g.towerData[id].attackSpeed - baseData.attackSpeed / 1.1) < 1e-6, "tower rate +10%")
      check(baseData.damage == Tower.HUMAN[id].damage and baseData.damage < g.towerData[id].damage, "tower system data untouched")
      check(g.resources == g.level.startGold + 100, "gold potion +100 at start: " .. g.resources)
      check(T.stock("gold_potion") == 1, "one gold potion used")
      check(math.abs(g.hero.dmgMult - 1.15) < 1e-6 and math.abs(g.hero.cdMult - 0.85) < 1e-6 and math.abs(g.hero.speedMult - 1.25) < 1e-6, "hero gear applied")
      -- place a tower: instance boosted
      local placed
      for _, p in ipairs(spots(g)) do
        if not placed and g:canPlaceTower(p[1], p[2]) then g:placeTower(p[1], p[2], id); placed = g.towers[#g.towers] end
      end
      check(placed and math.abs(placed.damage - baseData.damage * 1.1) < 1e-6, "placed tower boosted")
      -- supplies
      local Ware = Wares.get("repair_kit")
      check(g:useSupply(Ware) == false, "repair refused at full lives")
      g.lives = 12; check(g:useSupply(Ware) and g.lives == 17, "repair kit +5 lives: " .. g.lives)
      check(T.stock("repair_kit") == 0 and g:useSupply(Ware) == false, "no repair kit left")
      local F = Wares.get("freeze_potion")
      check(g:useSupply(F) == false, "freeze refused with no foes")
      g:startNextWave(); sim(4)
      check(#g.enemies > 0, "foes out")
      check(g:useSupply(F), "freeze used")
      local frozen = 0; for _, e in ipairs(g.enemies) do if e.effects.slowed and e.effects.slowed.amount == 1 then frozen = frozen + 1 end end
      check(frozen == #g.enemies, "all foes frozen " .. frozen .. "/" .. #g.enemies)
      -- ability cooldown shortened
      g.hero.x, g.hero.y = g.enemies[1].x, g.enemies[1].y
      g.hero:cast(1)
      check(math.abs(g.hero.cooldowns[1] - 18 * 0.85) < 0.01, "cooldown 18 * 0.85: " .. g.hero.cooldowns[1])

      -- Defeat pay
      newGame("crystal_spires")
      g.wave = 4; g.lives = 0; g:gameOver(false)
      check(g.payout and g.payout.total == 24, "defeat at wave 4 pays 24: " .. tostring(g.payout and g.payout.total))

      -- Back pay for old profiles
      local old = { playerName = "Old", selectedFaction = "radiant", selectedHero = "paladin",
        levelResults = { sunlit_meadows = { wins = 2, stars = 2, attempts = 3 }, crystal_spires = { wins = 0, stars = 0, attempts = 1 } } }
      love.filesystem.write("save/profile_2.json", require('utils.json').encode(old))
      Save.setCurrentSlot(2)
      check(T.balance() == 200, "back pay 60+40+100 = 200: " .. T.balance())

    end

    run()
end
