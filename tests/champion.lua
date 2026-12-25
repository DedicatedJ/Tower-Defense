-- champion: health, holding foes, falling and returning, healing, experience
-- and levels, saved champion state.
-- Run with: love . --test champion
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check

    local function near(a, b, tol) return math.abs(a - b) <= (tol or 0.01) end

    local function setup(hero)
      local Save = require 'systems.save'
      require('systems.prefs').set("autoCallWaves", false)
      Save.setCurrentSlot(1)
      Save.updateFactionSelection("radiant")
      Save.updateHeroSelection(hero or "galahad")
    end
    local function newGame(level, hero)
      local Selection = require 'utils.selection'
      local g = require('states.game').new()
      g:setup(Selection.resolveFaction("radiant"), hero or "galahad", level or "sunlit_meadows")
      Gamestate.switch(g)
      return g
    end
    local function sim(g, sec) for _ = 1, math.floor(sec * 60) do g:simulate(1 / 60); if g.isGameOver then return end end end
    local function spawn(g, t)
      g.waveEnemies = { t }; g:spawnEnemy()
      local e = g.enemies[#g.enemies]
      return e
    end
    local function at(e, h) e.x, e.y = h.x, h.y end
    local function notices(g)
      local out = {}
      for _, m in ipairs(g.errorMessages or {}) do out[#out + 1] = m.message end
      return table.concat(out, " | ")
    end

    local function test()
      setup()
      local HL = require 'systems.hero_level'
      local Save = require 'systems.save'
      local Stats = require 'systems.stats'
      -- 1. curve
      check(HL.fromXp(0) == 1 and select(3, HL.fromXp(0)) == 60, "level 1 at 0 xp, needs 60")
      local l, into, need = HL.fromXp(200)
      check(l == 3 and into == 20 and need == 180, "200 xp is level 3, 20/180: " .. l .. " " .. into .. "/" .. need)
      check(HL.fromXp(2700) == 10 and HL.fromXp(2699) == 9, "level 10 at 2700 xp")
      check(select(3, HL.fromXp(99999)) == 0, "cap needs nothing")

      -- 2. fresh champion
      local g = newGame()
      local h = g.hero
      check(h.level == 1 and h.maxHealth == 480 and h.health == 480, "Galahad level 1 with 480 health")
      check(h.hold == 3, "Galahad holds 3")

      -- 3. holding: a zombie walked into the hero stops and fights
      local z = spawn(g, "zombie"); at(z, h)
      sim(g, 0.05)
      check(z.engagedBy == h and #h.held == 1, "zombie held")
      h.attack = { damage = 0, range = 1, interval = 99 } -- keep it alive for the test
      sim(g, 0.6)
      local zx, zy = z.x, z.y
      check(math.abs(zx - h.x) + math.abs(zy - h.y) > 10, "held foe steps out in front of the hero")
      sim(g, 1.4)
      check(near(z.x, zx) and near(z.y, zy), "held zombie does not walk")
      check(h.health < 480 and h.health >= 480 - 8 * 3, "zombie strikes the hero: " .. h.health)
      -- stunned foes do not strike
      local hp = h.health
      z:applySlowEffect(1, 3)
      sim(g, 2.5)
      check(h.health == hp, "stunned held foe does not strike")
      sim(g, 1.5)

      -- 4. hold cap
      local extra = {}
      for i = 1, 4 do extra[i] = spawn(g, "skeleton"); at(extra[i], h) end
      sim(g, 0.05)
      local heldN = 0
      for _, e in ipairs(extra) do if e.engagedBy == h then heldN = heldN + 1 end end
      check(#h.held == 3 and heldN == 2, "holds at most 3 (zombie + 2 skeletons), got " .. #h.held)
      sim(g, 1)
      local walked = 0
      for _, e in ipairs(extra) do if not e.engagedBy and (math.abs(e.x - h.x) + math.abs(e.y - h.y)) > 10 then walked = walked + 1 end end
      check(walked == 2, "the rest walk on: " .. walked)

      -- 5. moving lets them go
      h:moveTo(h.x + 60, h.y)
      sim(g, 0.05)
      check(#h.held == 0 and z.engagedBy == nil, "moving releases held foes")
      sim(g, 1)

      -- 6. dragons are not held
      local g2 = newGame()
      local h2 = g2.hero
      local d = spawn(g2, "dragon"); at(d, h2)
      sim(g2, 0.1)
      check(d.engagedBy == nil, "dragon flies over the champion")

      -- 7. falling and returning
      local g3 = newGame()
      local h3 = g3.hero
      h3.attack = { damage = 0, range = 1, interval = 99 }
      local o = spawn(g3, "orc"); at(o, h3)
      h3:moveTo(h3.x + 40, h3.y); sim(g3, 0.6); at(o, h3)
      sim(g3, 0.05)
      check(o.engagedBy == h3, "orc held")
      h3.health = 5
      sim(g3, 1.3)
      check(h3:isDown() and h3.health == 0, "champion falls at 0 health")
      check(o.engagedBy == nil and #h3.held == 0, "fallen champion lets go")
      check(notices(g3):find("has fallen") ~= nil, "fall notice: " .. notices(g3))
      check((g3.stats.heroFalls or 0) == 1, "fall counted")
      local ok, why = h3:cast(1)
      check(not ok and why:find("has fallen") ~= nil, "cannot cast while fallen: " .. tostring(why))
      check(not h3:contains(h3.x, h3.y), "fallen champion cannot be picked")
      g3:toggleHeroSelected()
      check(not g3.heroSelected, "cannot select a fallen champion")
      local cd1 = h3.cooldowns[1]
      sim(g3, 14)
      check(h3:isDown(), "still down at 14s")
      sim(g3, 1.2)
      check(not h3:isDown() and h3.health == h3.maxHealth, "back with full health after 15s")
      check(near(h3.x, h3.homeX) and near(h3.y, h3.homeY), "back at the starting point")
      check(notices(g3):find("is back at the keep") ~= nil, "return notice")

      -- 8. healing out of combat
      local g4 = newGame()
      local h4 = g4.hero
      h4:moveTo(h4.x, h4.y - 70); sim(g4, 1)
      h4.health = 200; h4.lastHurt = h4.time
      sim(g4, 3)
      check(h4.health == 200, "no healing for 4s after a hit")
      sim(g4, 2)
      check(h4.health > 200 and h4.health < 260, "heals after: " .. math.floor(h4.health))

      -- 9. experience: kills, assists, waves, victory; level up live
      local g5 = newGame()
      local h5 = g5.hero
      local z5 = spawn(g5, "zombie"); z5.health = 1; at(z5, h5)
      sim(g5, 1.5)
      check(z5.dead and h5.xpGained == 3, "a zombie felled by the champion gives 3 xp: " .. h5.xpGained)
      local s5 = spawn(g5, "skeleton"); s5.x, s5.y = h5.x + 30, h5.y
      s5:takeDamage(9999)
      sim(g5, 0.05)
      check(h5.xpGained == 3, "a tower kill the champion had no part in gives nothing: " .. h5.xpGained)
      -- the split: half the worth for the killing blow, half by damage share
      local GS = require 'states.game'
      check(near(GS.killXp({ type = "orc", dmgTotal = 100, dmgHero = 50 }), 1.5), "orc, half the damage, no blow: 1.5")
      check(near(GS.killXp({ type = "orc", dmgTotal = 100, dmgHero = 50, _heroKill = true }), 4.5), "orc, half the damage and the blow: 4.5")
      check(near(GS.killXp({ type = "orc", dmgTotal = 100, dmgHero = 0 }), 0), "orc felled by towers alone: 0")
      h5:gainXp(57)
      check(h5.level == 2 and h5.maxHealth == 480, "level 2 at 60 xp, health stays 480: " .. h5.maxHealth)
      check(Stats.unspent(h5, h5.level, h5.spent) == 10, "level 2 brings 10 stat points")
      sim(g5, 0.05)
      check(notices(g5):find("reached level 2") ~= nil, "level up notice: " .. notices(g5))
      check(near(h5:power(), 1), "levels alone do not raise damage")
      g5.waveInProgress = true; g5.wave = 1; g5.waveEnemies = {}
      for _, e in ipairs(g5.enemies) do e.dead = true; e.removed = true end
      g5:waveCleared()
      check(h5.xpGained == 70, "a held wave gives 10: " .. h5.xpGained)
      g5.wave = g5.maxWaves
      g5:gameOver(true)
      check(HL.xp("galahad") == 110, "victory banks 40 more, total 110: " .. HL.xp("galahad"))
      check(g5.heroReport and g5.heroReport.gained == 110 and g5.heroReport.level == 2, "report")
      local found
      for _, c in ipairs(g5.resultsData.spoils) do if c.kind == "hero" then found = c end end
      -- every other champion of the faction: a quarter, after every battle
      local others
      for _, c in ipairs(g5.resultsData.spoils) do if c.kind == "hero" and c.title:find("each") then others = c end end
      check(others and others.title == "+27 experience each", "the faction's others earn a quarter: " .. tostring(others and others.title))
      check(g5.othersReport and #g5.othersReport.list == #require('data.heroes').forFaction("radiant") - 1, "every other Radiant champion")
      found = nil
      for _, c in ipairs(g5.resultsData.spoils) do if c.kind == "hero" and not c.title:find("each") then found = c end end
      check(found and found.title == "+110 experience" and found.note:find("reached level 2"), "results chip: " .. tostring(found and found.note))

      -- 10. the next battle starts at the banked level
      local g6 = newGame()
      check(g6.hero.level == 2 and g6.hero.health == g6.hero.maxHealth, "next battle starts at level 2")
      -- defeat banks too
      local celestiaBefore = HL.xp("celestia")
      g6.hero:gainXp(20)
      g6:gameOver(false)
      check(HL.xp("galahad") == 130, "defeat keeps experience: " .. HL.xp("galahad"))
      check(HL.xp("celestia") - celestiaBefore == 5, "a defeat shares a quarter too: " .. (HL.xp("celestia") - celestiaBefore))

      -- 11. battle save keeps health, experience, a fall
      local BS = require 'systems.battle_save'
      local g7 = newGame()
      g7:startNextWave()
      g7.hero:gainXp(15); g7.hero.health = 300
      BS.write(g7)
      local r7 = BS.resume()
      check(r7.hero.xpGained == 15 and r7.hero.health == 300, "save keeps health 300 and 15 xp")
      r7.hero:fall(); BS.write(r7)
      local r8 = BS.resume()
      check(r8.hero:isDown() and near(r8.hero.down, 15, 0.1), "save keeps a fall")
      -- abandon tells what is lost
      local p = require('states.pause').new(r8)
      local _, facts = p:battleFacts()
      local lost = facts[1] and facts[1].text or ""
      check(lost:find("15 experience for Sir Galahad") ~= nil, "abandon names the experience: " .. lost)
      BS.clear()

      -- 12. other heroes
      local g9 = newGame(nil, "celestia")
      check(g9.hero.maxHealth == 300 and g9.hero.hold == 1 and g9.hero.level == 1, "Celestia 300 health, holds 1, level 1")
      local a, b = spawn(g9, "zombie"), spawn(g9, "zombie"); at(a, g9.hero); at(b, g9.hero)
      sim(g9, 0.05)
      check(#g9.hero.held == 1, "Celestia holds one")

      -- 13. hero select shows level and health
      -- Auto (the default) places the level's points, here and in battle
      local Stats = require 'systems.stats'
      local auto = require('states.hero_select').new(); auto:setup("radiant", "galahad", "change")
      check(auto.text.level == 2 and auto.text.auto and auto.text.unspent == 0 and auto.text.tiles[1][1] == "489",
        "Auto: level 2 Galahad shows 489 health: " .. tostring(auto.text.tiles[1][1]))
      check((auto.text.strikeNote or ""):find("10 stat points, placed by Auto") ~= nil, "Auto says so: " .. tostring(auto.text.strikeNote))
      local ga = newGame("sunlit_meadows", "galahad")
      check(Stats.total(ga.hero.spent) == 10 and ga.hero.maxHealth == 489 and ga.hero.health == 489,
        "Auto's points count in a normal battle: " .. Stats.total(ga.hero.spent) .. " points, " .. ga.hero.maxHealth .. " health")
      -- Auto off: the placed points only
      Stats.save("galahad", { sta = 10 })
      check(newGame("sunlit_meadows", "galahad").hero.maxHealth == 489, "placed points wait while Auto is on")
      Stats.setAuto("galahad", false)
      check(newGame("sunlit_meadows", "galahad").hero.maxHealth == 524, "Auto off: 10 Stamina placed gives 524 health")
      check(Stats.total(require('systems.party').spec("galahad").spent) == 10, "a boss fight partner uses the same points")
      Stats.save("galahad", { sta = 50 })
      check(Stats.total(Stats.build(require('data.heroes').get("galahad"), 2)) == 10, "more placed than the level grants: Auto's build")
      Stats.save("galahad", {})
      require('systems.save').getCurrentProfile().pointsRate = nil
      local hs = require('states.hero_select').new(); hs:setup("radiant", "galahad", "change")
      check(hs.text.level == 2 and hs.text.tiles[1][2] == "Health" and hs.text.tiles[1][1] == "480",
        "hero select: level 2, health " .. tostring(hs.text.tiles[1][1]))
      check(hs.text.unspent == 10, "hero select: 10 points to place: " .. tostring(hs.text.unspent))
      check((hs.text.strikeNote or ""):find("now earn 10 stat points a level") ~= nil,
        "a save that levelled before 10 a level is told once: " .. tostring(hs.text.strikeNote))
      local hs2 = require('states.hero_select').new(); hs2:setup("radiant", "galahad", "change")
      check(not (hs2.text.strikeNote or ""):find("now earn"), "only once: " .. tostring(hs2.text.strikeNote))
    end


    local function stress()
      setup(nil or "galahad")
      for _, hid in ipairs({ "galahad", "celestia" }) do
        local g = newGame("sunlit_meadows", hid)
        g.lives = 999; g.maxLives = 999
        local taken, lastH = 0, g.hero.health
        local maxHeld = 0
        local guard = 0
        while not g.isGameOver and g.wave < 8 and guard < 60 * 60 * 20 do
          if not g.waveInProgress then g:startNextWave() end
          g:simulate(1 / 60); guard = guard + 1
          if g.hero.health < lastH then taken = taken + (lastH - g.hero.health) end
          lastH = g.hero.health
          maxHeld = math.max(maxHeld, #g.hero.held)
        end
        print(string.format("STRESS %s waves %d falls %d taken %d kills %d leaks %d level %d maxHeld %d", hid, g.wave, g.hero.falls, taken, g.hero.kills, g.stats.totalLeaks, g.hero.level, maxHeld))
      end
    end

    -- Every ability's button in the battle bar shows an icon
    local function icons()
      local GameState = require 'states.game'
      local cv = love.graphics.newCanvas(32, 32)
      local function drawn(ab)
        love.graphics.push("all"); love.graphics.reset(); love.graphics.setCanvas(cv); love.graphics.clear(0, 0, 0, 0)
        GameState.abilityGlyph(ab, 16, 16, 1)
        love.graphics.pop()
        local d, n = cv:newImageData(), 0
        for y = 0, 31 do for x = 0, 31 do local _, _, _, a = d:getPixel(x, y); if a > 0.5 then n = n + 1 end end end
        return n
      end
      local blank, count = {}, 0
      local function each(ab)
        count = count + 1
        if drawn(ab) < 20 then blank[#blank + 1] = ab.name end
      end
      for _, h in ipairs(require('data.heroes').list) do for _, ab in ipairs(h.abilities) do each(ab) end end
      for _, slots in pairs(require('data.hero_creator').abilities) do
        for _, slot in ipairs(slots) do for _, ab in ipairs(slot) do if ab.effects then each(ab) end end end
      end
      check(count >= 39 and #blank == 0, count .. " ability icons, blank: " .. table.concat(blank, ", "))
    end

    local function run()
      if T.mode == "stress" then return stress() end
      test()
      icons()
    end

    run()
end
