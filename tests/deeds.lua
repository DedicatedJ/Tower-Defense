-- deeds: achievements earned in battle and paid in crowns.
-- Run with: love . --test deeds
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check

    local g
    local function newGame(faction, hero, level)
      local Selection = require 'utils.selection'
      g = require('states.game').new()
      g:setup(Selection.resolveFaction(faction or "radiant"), hero or "galahad", level or "sunlit_meadows")
      Gamestate.switch(g)
      return g
    end
    local function cells()
      local out = {}
      for y = 1, #g.grid do for x = 1, #g.grid[1] do if g.grid[y][x] == 1 then out[#out + 1] = { x, y } end end end
      return out
    end
    local function clearWave()
      local guard = 0
      while g.waveInProgress and guard < 5000 do
        for _, e in ipairs(g.enemies) do if not e.dead then e:takeDamage(1e6) end end
        g:simulate(0.1); guard = guard + 1
      end
    end
    local function win()
      for w = 1, g.maxWaves do g:startNextWave(); clearWave(); if g.isGameOver then break end end
    end

    local function setup(faction, hero)
      local Save = require 'systems.save'
      require('systems.prefs').set("autoCallWaves", false)
      require('systems.input').resetAll()
      Save.setCurrentSlot(1)
      Save.updateFactionSelection(faction or "radiant")
      Save.updateHeroSelection(hero or "galahad")
    end

    local function test()
      local A = require 'systems.achievement'
      local T = require 'systems.treasury'
      local Save = require 'systems.save'
      setup()
      A.reload()
      for _, d in ipairs(A.list()) do check(not A.isEarned(d.id), "not earned at start: " .. d.id) end
      local c0 = T.balance()

      newGame(); g.resources = 5000
      local cs = cells()
      g:placeTower(cs[1][1], cs[1][2], "archer_tower")
      check(A.isEarned("first_tower"), "first tower earned")
      check(T.balance() == c0 + 25, "first tower paid 25 crowns: " .. T.balance())
      check(#g.deedToasts == 1 and g.deedToasts[1].def.id == "first_tower", "toast queued")
      for i = 2, 9 do g:placeTower(cs[i * 3][1], cs[i * 3][2], "archer_tower") end
      check(not A.isEarned("tower_master"), "9 towers not enough")
      local v, tgt = A.progress("tower_master")
      check(v == 9 and tgt == 10, "tower_master progress 9/10: " .. tostring(v))
      g:placeTower(cs[40][1], cs[40][2], "cannon_tower")
      check(A.isEarned("tower_master"), "10 towers: tower master")

      -- synergy: needs both tower types at rank II
      local p = Save.getCurrentProfile()
      p.towerUpgrades = { archer_tower = 3, cannon_tower = 2, light_bringer = 2, holy_guardian = 2 }; Save.saveProfile(p, 1)
      newGame(); g.resources = 5000
      g:placeTower(cs[1][1], cs[1][2], "archer_tower"); g:placeTower(cs[5][1], cs[5][2], "cannon_tower")
      g:placeTower(cs[9][1], cs[9][2], "light_bringer"); g:placeTower(cs[13][1], cs[13][2], "holy_guardian")
      for i = 1, 3 do g.selectedPlaced = g.towers[i]; g:tryUpgrade() end
      check(not A.isEarned("tower_synergy"), "three of four ranked is not synergy")
      g.selectedPlaced = g.towers[4]; g:tryUpgrade()
      check(A.isEarned("tower_synergy"), "all four ranked: tower synergy")

      -- casts
      newGame(); g.resources = 500
      local hc = cells()
      g:placeTower(hc[1][1], hc[1][2], "archer_tower")
      local casts = 0
      for i = 1, 60 do
        g.hero.cooldowns = { 0, 0, 0 }
        g.hero.x, g.hero.y = g.towers[1]:getCenter()
        g:castAbility(2)
      end
      v, tgt = A.progress("hero_legend")
      check(A.isEarned("hero_legend"), "50 casts: hero legend (" .. tostring(v) .. "/" .. tostring(tgt) .. ")")

      -- gold
      newGame(); g.resources = 990
      g:startNextWave(); for _ = 1, 200 do g:simulate(1 / 30) end
      local e = g.enemies[1]; e:takeDamage(1e6); g:simulate(1 / 30)
      check(A.isEarned("resource_king"), "1000 gold: resource king (" .. g.resources .. ")")

      -- victory with full lives
      newGame()
      local before = T.balance()
      win()
      check(g.victory, "won")
      check(A.isEarned("wave_survivor"), "wave survivor")
      check(A.isEarned("perfect_wave"), "perfect defense")
      local deedsLine
      for _, l in ipairs(g.payout.lines) do if l[2]:find("deed") then deedsLine = l end end
      check(deedsLine and deedsLine[1] == 100, "results list deed crowns: " .. tostring(deedsLine and deedsLine[1]))
      v = A.progress("faction_master")
      check(v == 1, "1 faction won")
      check(not A.isEarned("faction_master"), "faction master not yet")

      -- defeat with lives lost does not give perfect
      -- other factions
      setup("shadow", "malachi"); newGame("shadow", "malachi", "haunted_forest"); win()
      setup("twilight", "lyra"); newGame("twilight", "lyra", "misty_borderlands"); win()
      check(A.isEarned("faction_master"), "faction master after 3 factions")

      -- persistence
      A.reload()
      local n = 0
      for _, d in ipairs(A.list()) do if A.isEarned(d.id) then n = n + 1 end end
      check(n == 8, "all 8 earned and saved: " .. n)
      local S = require('states.achievement').new()
      local m = 0
      for _, a in ipairs(S.achievements) do if a.unlocked then m = m + 1 end end
      check(#S.achievements == 8 and m == 8, "hall of deeds shows 8 earned")
      -- a deed is not paid twice
      local b2 = T.balance()
      newGame(); g.resources = 500; g:placeTower(cs[1][1], cs[1][2], "archer_tower")
      check(T.balance() == b2 and #g.deedToasts == 0, "no second payment")

    end


    local function run()
      test()
    end

    run()
end
