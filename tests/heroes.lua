-- heroes: one champion in a real battle (T.arg = hero id): abilities, moving,
-- keys and clicks.
-- Run with: love . --test heroes
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check

    local heroId = T.arg or "galahad"
    local g -- the battle under test (set in run)

    local function sim(seconds) for _ = 1, math.floor(seconds * 60) do g:simulate(1 / 60); if g.isGameOver then return end end end
    local function roadScreen(f) return g:worldToScreen(T.roadPoint(g, f)) end

    local function run()
      local Prefs = require 'systems.prefs'
      Prefs.set("autoCallWaves", false); Prefs.set("reduceMotion", false)
      require('systems.input').resetAll()
      local Heroes = require 'data.heroes'
      local data = Heroes.get(heroId)
      local Selection = require 'utils.selection'
      local f = Selection.resolveFaction(data.faction)
      g = require('states.game').new()
      g:setup(f, nil or heroId, "sunlit_meadows", nil)
      Gamestate.switch(g)
      check(g.hero ~= nil and g.hero.id == heroId, "hero spawned as " .. tostring(g.hero and g.hero.id))
      local h = g.hero
      print("hero at", h.x, h.y)
      -- abilities refuse with no foes
      local ok, why = h:cast(1)
      print("cast with no foes:", ok, why)
      -- towers next to hero
      g.resources = 5000
      local hx, hy = h.x, h.y
      for _, c in ipairs({ {hx - 64, hy}, {hx + 64, hy}, {hx, hy - 64}, {hx, hy + 64}, {hx - 64, hy - 64}, {hx + 64, hy + 64} }) do
        if g:canPlaceTower(c[1], c[2]) then g:placeTower(c[1], c[2], next(g.towerData) and (function() for k in pairs(g.towerData) do return k end end)()) end
      end
      print("towers", #g.towers)
      -- move hero toward the spawn side, to meet foes
      h:moveTo(T.roadPoint(g, 0.6))
      check(h:isMoving(), "hero walks on order")
      g.lives = g.lives - 3
      g:startNextWave()
      sim(14)
      check(not h:isMoving(), "hero arrived")
      check(#g.enemies > 0, "foes on field " .. #g.enemies)
      local kills0 = g.stats.kills
      for i = 1, 3 do
        -- bring foes into reach: move hero onto the nearest foe
        local near, nd
        for _, e in ipairs(g.enemies) do
          if not e.dead then local d = math.abs(e.x - h.x) + math.abs(e.y - h.y); if not nd or d < nd then near, nd = e, d end end
        end
        if near then h.x, h.y = near.x, near.y; h.tx = nil end
        local rally = false
        for _, fx in ipairs(h.data.abilities[i].effects) do if fx.kind == "rally" and not fx.all then rally = true end end
        if rally and g.towers[1] then h.x, h.y = g.towers[1]:getCenter(); h.tx = nil end
        local hp = 0; for _, e in ipairs(g.enemies) do hp = hp + math.max(0, e.health) end
        local lives, res = g.lives, g.resources
        local ok, msg = h:cast(i)
        local hp2 = 0; for _, e in ipairs(g.enemies) do hp2 = hp2 + math.max(0, e.health) end
        local buffed = 0; for _, t in ipairs(g.towers) do if t.buffs and t.buffs.hero then buffed = buffed + 1 end end
        local slowed, dots, hexed = 0, 0, 0
        for _, e in ipairs(g.enemies) do
          if e.effects.slowed then slowed = slowed + 1 end
          if e.effects.dot then dots = dots + 1 end
          if e.hexUntil and e.hexUntil > h.time then hexed = hexed + 1 end
        end
        print(string.format("cast %d %-18s ok=%s msg=%s  hp %d->%d lives %d->%d gold %d->%d buffed=%d slowed=%d burning=%d hexed=%d empower=%s cd=%.0f",
          i, h.data.abilities[i].name, tostring(ok), tostring(msg), hp, hp2, lives, g.lives, res, g.resources, buffed, slowed, dots, hexed, tostring(h.empower ~= nil), h.cooldowns[i]))
        check(ok, "ability " .. i .. " casts")
        check(h.cooldowns[i] > 0, "ability " .. i .. " on cooldown")
        local again, why = h:cast(i)
        check(not again and why:find("ready in"), "ability " .. i .. " refuses during cooldown: " .. tostring(why))
        sim(0.5)
      end
      sim(6)
      print("hero kills", h.kills, "battle kills", g.stats.kills - kills0)
      if (h.data.hold or 1) > 0 then
        check(h.kills > 0, "hero struck and killed foes")
      else
        -- a champion who holds none (Vesper) weakens foes as they pass: it
        -- must land hits, not kills
        local dealt = 0
        for _, e in ipairs(g.enemies) do dealt = dealt + (e.dmgHero or 0) end
        check(dealt > 0 or h.kills > 0, "hero struck foes: " .. string.format("%.0f", dealt))
      end
      -- key path
      g.hero.cooldowns = {0, 0, 0}
      g:keypressed("h"); check(g.heroSelected, "H selects champion")
      local sx, sy = roadScreen(0.85)
      g:mousepressed(sx, sy, 1); check(h:isMoving(), "click on field moves selected champion")
      g:keypressed("escape"); check(not g.heroSelected, "Esc deselects champion")
    end

    run()
end
