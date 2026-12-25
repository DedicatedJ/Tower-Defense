-- battle_save: mid-battle saving (round trip of a busy wave, autosave, Save and Quit,
-- Continue, level select Resume, abandon, corrupt files).
-- Run with: love . --test battle_save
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
    local function newGame(level)
      local Selection = require 'utils.selection'
      local g = require('states.game').new()
      g:setup(Selection.resolveFaction("radiant"), "galahad", level or "sunlit_meadows")
      Gamestate.switch(g)
      return g
    end
    local function sim(g, sec) for _ = 1, math.floor(sec * 60) do g:simulate(1 / 60); if g.isGameOver then return end end end
    local function cur() local c = Gamestate.current(); for k, v in pairs(package.loaded) do if type(v) == "table" and getmetatable(c) == v then return k end end end
    local function buildSome(g, n)
      local ids = { "archer_tower", "cannon_tower", "light_bringer", "holy_guardian" }
      local k = 0
      for _, p in ipairs(T.spots(g)) do
        if k < n and g:canPlaceTower(p[1], p[2]) then k = k + 1; g:placeTower(p[1], p[2], ids[(k - 1) % 4 + 1]) end
      end
    end

    local function busyBattle()
      local g = newGame()
      g.resources = 5000
      buildSome(g, 6)
      -- raise the first tower to rank III
      g.unlockedRanks.archer_tower = 3
      g.selectedPlaced = g.towers[1]; g:tryUpgrade(); g:tryUpgrade("a")
      g.towers[1].aim = "first" -- its path aims at the strongest: the player's own pick must come back
      g.selectedPlaced = nil
      g.wave = 7
      g:startNextWave()
      sim(g, 22)
      return g
    end

    local function test()
      setup()
      local BS = require 'systems.battle_save'
      local Save = require 'systems.save'
      local T = require 'systems.treasury'
      BS.clear()

      -- 1. round trip of a busy wave-8 battle
      local g = busyBattle()
      check(g.waveInProgress and #g.enemies > 3, "wave 8 in progress with foes: " .. #g.enemies)
      g.hero.cooldowns[2] = 7.5
      g.towers[2].aim = "strong"
      local tr = g:addEnemy(require('systems.enemy').create("troll", g.map.roads[1], { lane = 1, distance = 200 }))
      tr.shield = 3
      local ok = BS.write(g)
      check(ok and BS.exists(), "battle written")
      local snap = BS.read()
      local raisedNow = 0; for _, e in ipairs(g.enemies) do if e.raised and not e.dead then raisedNow = raisedNow + 1 end end
      local g2 = BS.resume()
      Gamestate.switch(g2)
      check(g2.levelId == "sunlit_meadows" and g2.wave == 8 and g2.waveInProgress, "resumed: sunlit meadows, wave 8 in progress")
      check(g2.resources == g.resources and g2.lives == g.lives and g2.maxLives == g.maxLives, "gold and lives match: " .. g2.resources .. "/" .. g2.lives)
      check(#g2.towers == #g.towers, "towers: " .. #g2.towers .. " vs " .. #g.towers)
      check(g2.towers[1].level == 3 and g2.towers[1].damage == g.towers[1].damage and g2.towers[1].range == g.towers[1].range, "rank III tower restored with same stats")
      check(g2.towers[1].path == "a" and g2.towers[1].pathName == "Marksmen", "and on its path")
      check(g2.towers[2].aim == "strong" and g2.towers[1].aim == "first", "tower targets kept")
      local tr2; for _, e in ipairs(g2.enemies) do if e.type == "troll" then tr2 = e end end
      check(tr2 and tr2.shield == 3 and tr2.shieldMax == 8, "troll shield kept: " .. tostring(tr2 and tr2.shield))
      check(g2.towers[1].invested == g.towers[1].invested and g2:sellValue(g2.towers[1]) == g:sellValue(g.towers[1]), "sell value kept")
      local alive = 0; for _, e in ipairs(g.enemies) do if not e.dead and not e.reachedEnd then alive = alive + 1 end end
      check(#g2.enemies == alive, "foes: " .. #g2.enemies .. " vs " .. alive)
      local same = true
      for i, e in ipairs(g2.enemies) do
        local s = snap.enemies[i]
        if e.type ~= s.type or math.abs(e.x - s.x) > 0.01 or math.abs(e.health - s.health) > 0.01 or math.abs(e.distance - s.distance) > 0.01 or e.lane ~= s.lane then same = false end
      end
      check(same, "every foe back at its place with its health")
      local r2 = 0; for _, e in ipairs(g2.enemies) do if e.raised then r2 = r2 + 1 end end
      check(r2 == raisedNow, "raised dead kept: " .. r2)
      local dragon; for _, e in ipairs(g2.enemies) do if e.flying then dragon = e end end
      check(#g2.waveEnemies == #g.waveEnemies, "foes still to come: " .. #g2.waveEnemies)
      check(g2.hero.cooldowns[2] == 7.5 and math.abs(g2.hero.x - g.hero.x) < 0.01, "champion place and cooldowns")
      check(g2.stats.kills == g.stats.kills and g2.stats.bounty == g.stats.bounty, "stats kept: kills " .. g2.stats.kills)
      check(g2.towers[1].x == g.towers[1].x and g2.towers[1].y == g.towers[1].y
        and not g2:canPlaceTower(g.towers[1].x, g.towers[1].y), "towers stand where they stood")
      check(g2.foesSeen and g2.foesSeen.zombie and g2.foesSeen.skeleton, "first-sighting notices not repeated")
      -- the resumed battle plays on to the wave's end
      local wave = g2.wave
      for _ = 1, 120 * 60 do g2:simulate(1 / 60); if not g2.waveInProgress or g2.isGameOver then break end end
      check(not g2.waveInProgress or g2.isGameOver, "resumed wave runs to its end (lives " .. g2.lives .. ")")

      -- 2. autosave at a wave break
      BS.clear()
      local g3 = newGame()
      check(not BS.exists(), "fresh battle: no save")
      g3.resources = 2000; buildSome(g3, 5)
      g3:startNextWave()
      for _ = 1, 90 * 60 do g3:simulate(1 / 60); if not g3.waveInProgress then break end end
      local s3 = BS.read()
      check(s3 and s3.wave == 1 and not s3.waveInProgress, "autosaved after wave 1: " .. tostring(s3 and BS.describe(s3)))
      -- 3. pause: Save and Quit, then Continue
      local Pause = require 'states.pause'
      g3:startNextWave(); sim(g3, 6)
      local p = Pause.new(g3); Gamestate.push(p)
      check(p.saveLine:find("wave 1 of 10 cleared"), "pause shows last save: " .. p.saveLine)
      p:saveAndQuit()
      check(cur() == "states.menu", "Save and Quit returns to menu")
      local s4 = BS.read()
      check(s4.wave == 2 and s4.waveInProgress, "saved mid wave 2")
      local m = Gamestate.current(); m:continueGame()
      local g4 = Gamestate.current()
      check(cur() == "states.game" and g4.wave == 2 and g4.waveInProgress and #g4.enemies > 0, "Continue resumes wave 2 with foes on the field")
      -- 4. gold potion not spent again on resume
      local pp = Save.getCurrentProfile(); pp.supplies = pp.supplies or {}; Save.saveProfile(pp, 1)
      T.grant = T.grant
      local stock0 = T.stock("gold_potion")
      local p5 = Save.getCurrentProfile(); p5.crowns = 1000; Save.saveProfile(p5, 1)
      T.buy(require('data.wares').get("gold_potion"))
      local stock1 = T.stock("gold_potion")
      local g5 = BS.resume()
      check(T.stock("gold_potion") == stock1 and g5.resources == s4.resources, "resume spends no gold potion (stock " .. stock1 .. ")")
      -- 5. level select
      local LS = require 'states.level_select'
      local ls = LS.new(); ls:setup("radiant", "galahad"); Gamestate.switch(ls)
      check(ls.saved and ls.selectedLevel.id == "sunlit_meadows", "level select starts on the saved field")
      -- pick another (unlock it first)
      local other
      for _, c in ipairs(ls.levelCards) do if c.level.id ~= "sunlit_meadows" then other = c.level end end
      other.unlocked = true
      ls:selectLevel(other, true); ls:startLevel()
      check(cur() == "states.confirm", "another field asks first")
      local conf = Gamestate.current()
      Gamestate.pop()
      check(BS.exists(), "keep it: save untouched")
      ls:selectLevel(ls.levelCards[1].level, true)
      ls:startLevel()
      check(cur() == "states.game" and Gamestate.current().wave == 2, "Resume Battle on the saved field")
      -- 6. abandon clears
      local g6 = Gamestate.current()
      local p6 = Pause.new(g6); Gamestate.push(p6)
      p6:confirmAbandon()
      local c6 = Gamestate.current()
      local hasFact = false
      for _, f in ipairs(c6.opts.facts) do if f.text:find("saved copy") then hasFact = true end end
      check(hasFact, "abandon dialog says the save is discarded")
      c6.opts.onConfirm()
      check(not BS.exists() and cur() == "states.level_select", "abandon discards the save and opens Choose a Battlefield")
      -- 7. game over clears; new battle clears
      local g7 = newGame(); g7:startNextWave(); BS.write(g7); check(BS.exists(), "saved")
      g7:gameOver(false); check(not BS.exists(), "defeat clears the save")
      local g8 = newGame(); BS.write(g8); newGame(); check(not BS.exists(), "starting a new battle clears the save")
      -- 8. hub line, menu subtitle
      local g9 = newGame(); g9:startNextWave(); sim(g9, 3); BS.write(g9)
      local hub = require('states.hub').new(); hub:setup("radiant", "galahad"); Gamestate.switch(hub)
      check(hub.savedLine == "Sunlit Meadows · wave 1 of 10", "hub line: " .. tostring(hub.savedLine))
      -- 9. corrupt or old file is ignored
      love.filesystem.write("save/battle_1.json", "{not json")
      check(BS.read() == nil and BS.resume() == nil, "unreadable save ignored")
      love.filesystem.write("save/battle_1.json", '{"version":0,"levelId":"sunlit_meadows"}')
      check(BS.read() == nil, "old version ignored")
      -- 10. deleting the profile deletes its battle
      local g10 = newGame(); BS.write(g10)
      Save.deleteProfile(1); check(not BS.exists(1), "deleting the profile deletes its battle")
    end


    local function run()
      test()
    end

    run()
end
