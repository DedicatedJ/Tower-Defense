-- prestige: resetting the campaign for lasting boons. T.mode "hero": the
-- champion screen flow.
-- Run with: love . --test prestige
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check


    local function setup()
      local Save = require 'systems.save'
      require('systems.prefs').set("autoCallWaves", false)
      Save.setCurrentSlot(1)
      Save.updateFactionSelection("radiant")
      Save.updateHeroSelection("galahad")
    end
    local function winAll(stars)
      local Save = require 'systems.save'
      for _, l in ipairs(require('data.levels').list("radiant")) do
        Save.recordLevelResult(l.id, { victory = true, lives = stars == 3 and 20 or 10, soldTower = false, time = 300, kills = 50 })
      end
    end
    local function newGame()
      local Selection = require 'utils.selection'
      local g = require('states.game').new()
      g:setup(Selection.resolveFaction("radiant"), "galahad", "sunlit_meadows")
      Gamestate.switch(g)
      return g
    end

    local function test()
      setup()
      local P = require 'systems.prestige'
      local Save = require 'systems.save'
      local T = require 'systems.treasury'
      check(P.level() == 0, "level 0 at start")
      local ok, why = P.canAscend()
      check(not ok and why:find("^Win Sunlit Meadows, Crystal Spires and Celestial Citadel first"), "needs all 3 wins: " .. tostring(why))
      Save.recordLevelResult("sunlit_meadows", { victory = true, lives = 20, time = 100, kills = 10 })
      local won, total = P.progress()
      check(won == 1 and total == 3, "progress 1 of 3")
      ok, why = P.canAscend()
      check(why == "Win Crystal Spires and Celestial Citadel first", "reason lists the rest: " .. tostring(why))
      -- baseline battle numbers
      local g = newGame()
      local gold0, lives0, hp0 = g.resources, g.maxLives, g.hpScale
      local archer0 = g.towerData.archer_tower.cost
      winAll(3)
      local p = Save.getCurrentProfile(); p.crowns = 100; p.relics = { power_core = true }; p.towerUpgrades = { archer_tower = 2 }; Save.saveProfile(p, 1)
      require('systems.achievement').reload()
      ok = P.canAscend()
      check(ok, "can prestige after winning all")
      local ok2, info = P.ascend()
      check(ok2 and info.level == 1 and info.grant == 250, "ascend to I pays 250")
      p = Save.getCurrentProfile()
      check(p.prestigeLevel == 1, "level saved")
      check(T.balance() == 350, "crowns kept plus grant: " .. T.balance())
      check(p.relics.power_core and p.towerUpgrades.archer_tower == 2, "relics and ranks kept")
      check(next(p.levelResults) == nil and Save.totalStars() == 0, "results and stars reset")
      check(not Save.isLevelCompleted("crystal_spires"), "battlefields locked again")
      ok, why = P.canAscend()
      check(not ok, "cannot prestige again right away")
      -- level I in battle
      g = newGame()
      check(g.resources == math.floor(gold0 * 1.1 + 0.5), "start gold +10%: " .. g.resources .. " vs " .. gold0)
      check(math.abs(g.hpScale - hp0 * 1.15) < 1e-9, "foes +15% health")
      check(g.towerData.archer_tower.cost == archer0, "no discount at I")
      -- climb to V
      for lvl = 2, 5 do
        winAll(3)
        local okA, inf = P.ascend()
        check(okA and inf.level == lvl and inf.grant == 250 * lvl, "ascend to " .. lvl)
      end
      winAll(3)
      ok, why = P.canAscend()
      check(not ok and why == "Highest prestige reached", "capped at V")
      g = newGame()
      check(g.maxLives == lives0 + 3 and g.lives == lives0 + 3, "V: 3 more lives")
      check(g.towerData.archer_tower.cost == 95, "II: archer 100 -> 95: " .. g.towerData.archer_tower.cost)
      check(math.abs(g.hpScale - hp0 * 1.75) < 1e-9, "V: foes +75% health")
      check(g.hero and math.abs(g.hero.cdMult - (1 - 0.10)) < 1e-9 or g.hero.cdMult < 1, "III: faster cooldowns: " .. tostring(g.hero and g.hero.cdMult))
      local pay = T.reward({ victory = true }, { stars = 3, firstClear = true })
      local base = T.VICTORY + 3 * T.PER_STAR + T.FIRST_CLEAR
      check(pay.total == base + math.floor(base * 0.15 + 0.5), "IV: pay +15%: " .. pay.total)
      -- screens open
      local S = require('states.prestige').new(); S:setup("radiant", "galahad"); Gamestate.switch(S)
      check(S.level == 5 and not S.ready, "screen shows V, not ready")
      S:draw()
      local h = require('states.hub').new(); h:setup("radiant", "galahad"); Gamestate.switch(h); h:draw()
      local m = require('states.menu').new(); Gamestate.switch(m); m:draw()
    end


    local function heroFlow()
      setup()
      local Save = require 'systems.save'
      local function cur() local c = Gamestate.current(); for k, v in pairs(package.loaded) do if v and type(v) == "table" and getmetatable(c) == v then return k end end end
      local fs = require('states.faction_select').new(); Gamestate.switch(fs)
      check(fs.selectedIndex == 1 and fs.heroIndex[1] == 1, "faction select starts on Radiant")
      check(fs.heroRects == nil and fs.factions[1].facts ~= nil, "faction cards show facts, not heroes")
      fs:confirm()
      local hs = Gamestate.current()
      check(cur() == "states.hero_select", "Choose Champion opens hero select: " .. tostring(cur()))
      check(hs.mode == "new" and hs.heroes[hs.selectedIndex].id == "galahad", "starts on Galahad")
      hs:keypressed("down")
      check(hs.heroes[hs.selectedIndex].id == "celestia", "Down picks Celestia")
      check(hs.text and #hs.text.abilities == 3 and #hs.text.tiles == 5, "three abilities and five tiles (health, strike, dps, reach, held)")
      check(hs.text.tiles[3][1] == "20" and hs.text.tiles[1][1] == "300", "Celestia 300 health, 14 dmg / 0.7s = 20 a second: " .. hs.text.tiles[3][1])
      hs:keypressed("up")
      check(hs.heroes[hs.selectedIndex].id == "galahad", "Up picks Galahad")
      hs:keypressed("escape")
      local fs2 = Gamestate.current()
      check(cur() == "states.faction_select" and fs2.selectedIndex == 1 and fs2.heroIndex[1] == 1, "Esc back keeps Radiant and Galahad")
      -- Shadow, Morgana on the champion screen, then March
      fs2:keypressed("right")
      check(fs2.selectedIndex == 2, "Right picks Shadow")
      fs2:confirm()
      hs = Gamestate.current()
      check(hs.heroes[hs.selectedIndex].id == "malachi", "Shadow starts on its first champion")
      hs:keypressed("down")
      check(hs.heroes[hs.selectedIndex].id == "morgana" and hs.text.strikeNote ~= nil, "Morgana with slow note")
      hs:confirm()
      local p = Save.getCurrentProfile()
      check(cur() == "states.hub" and p.selectedFaction == "shadow" and p.selectedHero == "morgana", "March saves shadow/morgana and opens camp")
      -- Camp: C opens change mode; Esc keeps the hero; Lead with switches
      local hub = Gamestate.current(); hub:keypressed("c")
      hs = Gamestate.current()
      check(cur() == "states.hero_select" and hs.mode == "change", "C opens champion screen in change mode")
      hs:keypressed("up"); hs:keypressed("escape")
      check(cur() == "states.hub" and Save.getCurrentProfile().selectedHero == "morgana", "Esc from change keeps Morgana")
      Gamestate.current():keypressed("c"); hs = Gamestate.current()
      hs:pick(1); hs:keypressed("space")
      hub = Gamestate.current()
      check(Save.getCurrentProfile().selectedHero == "malachi" and hub.selectedHero.id == "malachi", "Lead with Malachi saves and shows him")
      check(Save.getCurrentProfile().selectedFaction == "shadow", "faction unchanged")
      -- Mouse: champion card is a hub target
      local found = false
      for _, t in ipairs(hub.targets) do if t.id == "champion" then found = true end end
      check(found, "champion card is clickable in camp")
      for _, f in ipairs({ "radiant", "shadow", "twilight" }) do
        local h = require('states.hero_select').new(); h:setup(f, nil, "new"); Gamestate.switch(h); h:draw()
        local n = #require('data.heroes').forFaction(f)
        check(#h.heroes == n and n >= 2, f .. " has its " .. n .. " champions and draws")
      end
    end

    local function run()
      if T.mode == "hero" then return heroFlow() end
      test()
    end

    run()
end
