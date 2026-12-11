-- guide: the guided first battle, step by step, who gets it, skipping.
-- Run with: love . --test guide
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check

    local Save, Prefs

    local function profile(fields)
      for i = 1, 5 do love.filesystem.remove(string.format("save/profile_%d.json", i)) end
      local p = { playerName = "Rowan", selectedFaction = "radiant", selectedHero = "galahad", levelResults = {}, timestamp = os.time() }
      for k, v in pairs(fields or {}) do p[k] = v end
      Save.saveProfile(p, 1)
      Save.setActiveProfile(1)
    end
    local function newGame()
      local Selection = require 'utils.selection'
      local g = require('states.game').new()
      g:setup(Selection.resolveFaction("radiant"), "galahad", "sunlit_meadows")
      Gamestate.switch(g)
      return g
    end
    local function tick(g, n) for _ = 1, n or 1 do g:update(1 / 60) end end
    local function firstTower(g) return g:getTowerButtons()[1].id end
    local function clearWave(g)
      g.waveEnemies = {}; g.enemies = {}
      tick(g, 2)
    end

    -- Drive a game to a step
    local function driveTo(g, target)
      local gd = g.guide
      if target == "pick" then return end
      g:selectTowerType(firstTower(g)); tick(g)
      if target == "place" then return end
      g:placeTower(gd.spot[1], gd.spot[2], g.selectedTower); g.selectedTower = nil; g.towerPreview = nil; tick(g)
      if target == "call" then return end
      g:callWave(); tick(g, 90)
      if target == "hero" then return end
      local h = g.hero; h:moveTo(h.x - 40, h.y); tick(g, 30)
      if target == "ability" then return end
      for _ = 1, 600 do if #g.enemies > 0 then break end; tick(g) end
      local e = g.enemies[1]; if e then e.x, e.y = g.hero.x + 10, g.hero.y end
      g:castAbility(1); tick(g)
      if target == "watch" then return end
      clearWave(g)
      if target == "spend" then return end
      local spot
      for y = 1, #g.grid do for x = 1, #g.grid[y] do if not spot and g.grid[y][x] == 1 then spot = { x, y } end end end
      g:placeTower(spot[1], spot[2], firstTower(g)); tick(g)
    end

    local function test()
      Save = require 'systems.save'; Prefs = require 'systems.prefs'
      Prefs.set("autoCallWaves", false); Prefs.set("showTutorial", true)

      profile({ guidedBattle = true })
      local g = newGame()
      local gd = g.guide
      check(gd and gd.active and gd.step == "pick", "guide starts on pick")
      g:selectTowerType(firstTower(g)); tick(g)
      check(gd.step == "place", "picking a tower -> place")
      check(gd.spot and g.grid[gd.spot[2]][gd.spot[1]] == 1, "suggested spot is buildable")
      local sx, sy = gd.spot[1], gd.spot[2]
      local touch = false
      for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local row = g.grid[sy + d[2]]; if row and row[sx + d[1]] == 0 then touch = true end
      end
      check(touch, "suggested spot touches the road")
      g.selectedTower = nil; tick(g)
      check(gd.step == "pick", "cancelling the pick -> back to pick")
      driveTo(g, "call")
      check(#g.towers == 1 and gd.step == "call", "tower raised -> call")
      g:callWave(); tick(g)
      check(gd.step == "hero", "wave called -> hero")
      tick(g, 60)
      check(gd.step == "hero", "hero step waits for a move")
      local h = g.hero; h:moveTo(h.x - 40, h.y); tick(g)
      check(gd.step == "ability", "champion moved -> ability")
      for _ = 1, 600 do if #g.enemies > 0 then break end; tick(g) end
      g.enemies[1].x, g.enemies[1].y = g.hero.x + 10, g.hero.y
      g:castAbility(1); tick(g)
      print("DBG", gd.step, #g.enemies, g.waveInProgress, g.hero.cooldowns[1], (g.errorMessages[#g.errorMessages] or {}).message)
      check(gd.step == "watch", "ability cast -> watch")
      check(gd:keypressed("return") and gd.hidden, "Enter hides the watch card")
      clearWave(g)
      check(gd.step == "spend" and not gd.hidden, "wave cleared -> spend")
      local towers = #g.towers

      local spot
      for y = 1, #g.grid do for x = 1, #g.grid[y] do if not spot and g.grid[y][x] == 1 then spot = { x, y } end end end
      g:placeTower(spot[1], spot[2], firstTower(g)); tick(g)
      check(#g.towers == towers + 1 and gd.step == "done", "another tower -> done")
      tick(g, 60 * 10)
      check(not gd.active, "done card closes on its own")
      check(Save.readProfile(1).guidedBattle == false, "profile marked done")
      local g2 = newGame()
      check(g2.guide == nil, "no guide in the next battle")

      -- who gets it
      profile({})
      check(newGame().guide ~= nil, "unset flag, no battles yet -> guide")
      profile({ levelResults = { sunlit_meadows = { stars = 2 } } })
      check(newGame().guide == nil, "unset flag, battles recorded -> no guide")
      profile({ guidedBattle = false })
      check(newGame().guide == nil, "declined -> no guide")
      profile({ guidedBattle = true })
      Prefs.set("showTutorial", false)
      check(newGame().guide == nil, "Show tutorial off -> no guide")
      Prefs.set("showTutorial", true)

      -- skipping
      profile({ guidedBattle = true })
      local g3 = newGame()
      check(g3.guide:keypressed("backspace") and not g3.guide.active, "Backspace skips")
      check(Save.readProfile(1).guidedBattle == false, "skip marks the profile")
      profile({ guidedBattle = true })
      local g4 = newGame()
      local P = require('states.pause').new(g4)
      local found
      for _, b in ipairs(P.buttons) do if b.id == "skiptraining" then found = b end end
      check(found ~= nil, "pause menu offers Skip Training")
      local last = P.buttons[#P.buttons]
      check(last.y + last.height + 12 + 26 + 14 < P:sheetTop() + 520, "pause buttons fit the sheet")
      g4.guide:skip()
      local P2 = require('states.pause').new(g4)
      local again
      for _, b in ipairs(P2.buttons) do if b.id == "skiptraining" then again = true end end
      check(not again and #P2.buttons == 5, "no Skip Training once skipped")
      -- defeat/victory ends it
      profile({ guidedBattle = true })
      local g5 = newGame()
      g5:gameOver(false)
      check(not g5.guide.active and Save.readProfile(1).guidedBattle == false, "battle end closes the guide")

      -- onboarding choice and the manual's back pill
      profile({})
      local ob = require('states.onboarding').new({ slot = 1 })
      ob:choose("skip")
      check(Save.readProfile(1).guidedBattle == false, "onboarding 'I know the way' -> no guided battle")
      local T = require('states.tutorial')
      check(T.new().backLabel == "Menu" and T.new({ back = "Continue" }).backLabel == "Continue", "manual back pill label")

    end


    local function run()
      test()
    end

    run()
end
