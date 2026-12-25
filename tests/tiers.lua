-- tiers: tower ranks unlocked in the Workshop and raised in battle.
-- Run with: love . --test tiers
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check
    local spots = T.spots

    local g
    local function newGame(faction, hero)
      local Selection = require 'utils.selection'
      g = require('states.game').new()
      g:setup(Selection.resolveFaction(faction or "radiant"), hero or "galahad", "sunlit_meadows")
      Gamestate.switch(g)
      return g
    end
    local function near(a, b) return math.abs(a - b) < 1e-6 end

    local function setup()
      local Save = require 'systems.save'
      require('systems.prefs').set("autoCallWaves", false)
      require('systems.input').resetAll()
      Save.setCurrentSlot(1)
      Save.updateFactionSelection("radiant")
      Save.updateHeroSelection("galahad")
    end

    local function test()
      local Save = require 'systems.save'
      local T = require 'systems.treasury'
      local Tiers = require 'data.tower_tiers'
      local Tower = require 'systems.tower'
      Tower.init()
      setup()
      -- every built tower has 2 tiers with all fields
      for _, set in ipairs({ "HUMAN", "ELF", "DWARF" }) do
        for id in pairs(Tower[set]) do
          local t = Tiers.get(id)
          check(#t == 2 and t[1].rank == 2 and t[2].rank == 3 and t[1].crowns and t[1].gold and t[2].damage, "tiers for " .. id)
        end
      end
      check(T.towerRank("archer_tower") == 1, "rank 1 at start")
      local ok, why = T.unlockRank("archer_tower")
      check(not ok and why == "Need 150 more crowns", "unlock refused without crowns: " .. tostring(why))

      -- Workshop
      local p = Save.getCurrentProfile(); p.crowns = 1000; Save.saveProfile(p, 1)
      local W = require('states.tower_upgrade').new(); W:setup("radiant", "galahad"); Gamestate.switch(W)
      check(W.resources == 1000, "workshop purse is crowns: " .. W.resources)
      check(#W.towers == 4 and W.towers[1].id == "archer_tower", "workshop lists 4 radiant towers, archer first")
      W:selectTower(1)
      check(W:getUpgradeCost() == 150, "rank II costs 150 crowns")
      W:tryUpgrade()
      check(W.resources == 850 and T.balance() == 850, "unlock spent 150: " .. T.balance())
      check(W.towers[1].upgradeLevel == 2 and W.towers[1].damage == 24, "workshop shows rank II stats")
      check(T.towerRank("archer_tower") == 2, "rank saved")
      local raw = love.filesystem.read("save/profile_1.json")
      check(raw and raw:find('"archer_tower":2'), "towerUpgrades in profile file")
      check(Tower.HUMAN.archer_tower.damage == 15, "tower system data untouched")
      -- reload the workshop: rank persists
      W = require('states.tower_upgrade').new(); W:setup("radiant", "galahad"); Gamestate.switch(W)
      check(W.towers[1].upgradeLevel == 2 and W.towers[1].damage == 24, "rank persists after leaving")

      -- Battle
      newGame()
      g.resources = 1000
      local cx, cy
      cx, cy = spots(g)[1][1], spots(g)[1][2]
      check(g:placeTower(cx, cy, "archer_tower"), "archer placed")
      local t = g.towers[#g.towers]
      check(t.level == 1 and t.damage == 15, "built at rank I")
      g.selectedPlaced = t
      local tier, state = g:nextRank(t)
      check(state == "ok" and tier.gold == 90, "rank II available for 90 gold")
      local before = g.resources
      check(g:tryUpgrade(), "upgrade to rank II")
      check(g.resources == before - 90, "90 gold spent")
      check(t.level == 2 and t.damage == 24 and t.range == 165 and near(t.attackSpeed, 0.9), "rank II stats on the tower")
      check(g:sellValue(t) == math.floor((100 + 90) * 0.7), "sell refund counts upgrade: " .. g:sellValue(t))
      tier, state = g:nextRank(t)
      check(state == "locked", "rank III locked until unlocked in workshop")
      check(not g:tryUpgrade(), "locked upgrade refused")
      check(t.level == 2, "still rank II")

      -- rank III unlocked; gold short
      T.unlockRank("archer_tower")
      newGame(); g.resources = 1000
      g:placeTower(cx, cy, "archer_tower"); t = g.towers[#g.towers]; g.selectedPlaced = t
      g:tryUpgrade(); g.resources = 100
      tier, state = g:nextRank(t)
      check(state == "gold", "gold short for rank III")
      check(not g:tryUpgrade(), "refused when short of gold")
      g.resources = 200
      check(not g:tryUpgrade() and t.level == 2, "rank III opens the choice of paths first")
      check(g:openPaths() and #g:openPaths() == 2 and g:selectedCard().height > 200 and #g.ui.pathBtns == 2, "the card shows both paths")
      check(not g:tryUpgrade() and t.level == 2, "the upgrade key alone does not pick a path")
      check(g:tryUpgrade("a") and t.level == 3 and t.damage == 90 and t.path == "a", "rank III, Marksmen")
      check(t.aim == "strong" and not g:openPaths(), "Marksmen aims at the strongest; the choice is closed")
      tier, state = g:nextRank(t)
      check(state == "max", "max rank")

      -- relic bonuses stack with ranks
      p = Save.getCurrentProfile(); p.relics = { power_core = true }; Save.saveProfile(p, 1)
      newGame(); g.resources = 1000
      g:placeTower(cx, cy, "archer_tower"); t = g.towers[#g.towers]; g.selectedPlaced = t
      g:tryUpgrade()
      check(near(t.damage, 24 * 1.1), "rank II with Power Core: " .. t.damage)

      -- frost tiers carry slow (elf faction set)
      Save.updateFactionSelection("shadow")
      p = Save.getCurrentProfile(); p.towerUpgrades.frost_tower = 3; Save.saveProfile(p, 1)
      local Selection = require 'utils.selection'
      local fac = Selection.resolveFaction("shadow")
      local set = require('states.game').towersFor(fac)
      if set.frost_tower then
        newGame("shadow", "malachi"); g.resources = 2000
        g:placeTower(cx, cy, "frost_tower"); t = g.towers[#g.towers]; g.selectedPlaced = t
        g:tryUpgrade(); g:tryUpgrade("b")
        check(t.level == 3 and t.slowAmount == 0.6 and t.slowDuration == 4.0, "frost rank III slows 60% for 4s")
      else
        print("skip frost: twilight set has no frost tower")
      end

      -- old profile shape
      p = Save.getCurrentProfile(); p.towerUpgrades = { archer_tower = { level = 2 } }; Save.saveProfile(p, 1)
      check(T.towerRank("archer_tower") == 1, "bad towerUpgrades entry ignored")

    end


    local function run()
      test()
    end

    run()
end
