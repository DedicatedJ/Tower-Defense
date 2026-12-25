-- factions: every faction tower's special (auras, smite, chain, slows, burns) and sounds.
-- Run with: love . --test factions
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check

    local function near(a, b) return math.abs(a - b) < 1e-6 end
    local g
    local HERO = { radiant = "galahad", shadow = "malachi", twilight = "lyra" }
    local function newGame(faction)
      local Selection = require 'utils.selection'
      local Save = require 'systems.save'
      Save.updateFactionSelection(faction)
      g = require('states.game').new()
      g:setup(Selection.resolveFaction(faction), HERO[faction], "sunlit_meadows")
      Gamestate.switch(g)
      g.resources = 5000
      return g
    end

    local function setup()
      local Save = require 'systems.save'
      require('systems.prefs').set("autoCallWaves", false)
      require('systems.input').resetAll()
      Save.setCurrentSlot(1)
      Save.updateFactionSelection("radiant")
      Save.updateHeroSelection("galahad")
    end

    -- buildable cells, far from each other or adjacent as asked
    local function cells() return T.spots(g) end
    local function place(id, x, y)
      check(g:placeTower(x, y, id), "placed " .. id)
      return g.towers[#g.towers]
    end

    -- Stand-in foe that records what hits it
    local function foe(x, y, hp)
      local e = { x = x, y = y, radius = 12, health = hp or 100, maxHealth = 100, taken = {}, value = 10 }
      function e:takeDamage(a) self.taken[#self.taken + 1] = a; self.health = self.health - a; if self.health <= 0 then self.dead = true end end
      function e:applySlow(a, d) self.slow = { a, d } end
      function e:applyDot(a, d) self.dot = { a, d } end
      return e
    end

    -- Fire once at `target` and land the projectile right away
    local function fireAt(t, target)
      t.target = target
      local before = #g.projectiles
      t:attack(g)
      local p = g.projectiles[#g.projectiles]
      check(#g.projectiles == before + 1, "projectile made by " .. t.id)
      p:damageEnemy(target, g)
      p.destroyed = true
      return p
    end

    local function test()
      local Tower = require 'systems.tower'
      local Tiers = require 'data.tower_tiers'
      local Save = require 'systems.save'
      Tower.init()
      setup()

      -- data and art
      local ids = { HUMAN = { "holy_guardian", "light_bringer" }, ELF = { "soul_harvester", "void_walker" },
        DWARF = { "balance_keeper", "harmony_weaver" } }
      for set, list in pairs(ids) do
        local n = 0; for _ in pairs(Tower[set]) do n = n + 1 end
        check(n == 4, set .. " has 4 towers")
        for _, id in ipairs(list) do
          check(Tower[set][id] ~= nil, id .. " defined")
          check(Tower.images[id] ~= nil, id .. " painted sprite loaded")
          local t = Tiers.get(id)
          check(#t == 2 and t[2].rank == 3, id .. " has ranks II and III")
          check(Tiers.special(t[1]) ~= nil, id .. " tier note: " .. tostring(Tiers.special(t[1])))
          check(Tiers.specialStat(Tower[set][id]) ~= nil, id .. " special stat: " .. Tiers.specialStat(Tower[set][id]).label)
          check(require('systems.shots').KINDS[Tower[set][id].projectileType] ~= nil, id .. " has its own shot")
        end
      end

      -- Holy Guardian blesses a neighbour
      newGame("radiant")
      local c = cells()
      local gx, gy = c[1][1], c[1][2]
      local guard = place("holy_guardian", gx, gy)
      -- find a buildable spot beside it
      local ax, ay
      for _, p in ipairs(c) do
        local d = math.sqrt((p[1] - gx) ^ 2 + (p[2] - gy) ^ 2)
        if d > 0 and d <= 70 and not ax then ax, ay = p[1], p[2] end
      end
      local archer = place("archer_tower", ax, ay)
      guard:update(1 / 60, g)
      check(archer:isBlessed(), "archer near the guardian is blessed")
      check(not guard:isBlessed(), "guardian does not bless itself")
      local e = foe(archer:getCenter())
      local p = fireAt(archer, e)
      check(near(p.damage, 15 * 1.15), "blessed shot +15%: " .. p.damage)
      -- blessing fades once the guardian is gone
      g.towers = { archer }
      for _ = 1, 40 do archer:update(1 / 60, g) end
      check(not archer:isBlessed(), "blessing fades without the guardian")
      -- rank III aura
      g.towers = { guard, archer }
      g.unlockedRanks = { holy_guardian = 3 }
      g.selectedPlaced = guard
      g:tryUpgrade(); g:tryUpgrade("b")
      check(guard.level == 3 and near(guard.aura, 0.25), "guardian rank III aura 25%")
      guard:update(1 / 60, g)
      e = foe(archer:getCenter())
      p = fireAt(archer, e)
      check(near(p.damage, 15 * 1.25), "rank III blessing +25%: " .. p.damage)

      -- Light Bringer smites every 4th shot
      newGame("radiant")
      c = cells()
      local lb = place("light_bringer", c[1][1], c[1][2])
      local dmg = {}
      for i = 1, 8 do
        e = foe(lb:getCenter())
        p = fireAt(lb, e)
        dmg[i] = p.damage
      end
      check(dmg[1] == 18 and dmg[3] == 18 and near(dmg[4], 45) and dmg[5] == 18 and near(dmg[8], 45),
        "smite on shots 4 and 8: " .. table.concat(dmg, ","))

      -- Soul Harvester: kills in reach pay +2
      newGame("shadow")
      c = cells()
      local sh = place("soul_harvester", c[1][1], c[1][2])
      local sx, sy = sh:getCenter()
      local before = g.resources
      e = foe(sx + 20, sy); e.value = 10
      g:enemyKilled(e)
      check(g.resources == before + 12, "kill in reach pays 10 + 2: " .. (g.resources - before))
      before = g.resources
      e = foe(sx + 600, sy + 600); e.value = 10
      g:enemyKilled(e)
      check(g.resources == before + 10, "kill out of reach pays 10")
      check(g.stats.soulGold == 2, "soul gold counted")

      -- Void Walker: blight plus slow
      local vw = place("void_walker", c[3][1], c[3][2])
      e = foe(vw:getCenter())
      fireAt(vw, e)
      check(e.dot and e.dot[1] == 6 and e.dot[2] == 3, "blight 6/s for 3s")
      check(e.slow and e.slow[1] == 0.25 and e.slow[2] == 1.5, "slow 25% for 1.5s")
      g.unlockedRanks = { void_walker = 3 }; g.selectedPlaced = vw
      g:tryUpgrade(); g:tryUpgrade("a")
      e = foe(vw:getCenter())
      fireAt(vw, e)
      check(vw.level == 3 and e.dot[1] == 13 and e.slow[1] == 0.35, "rank III blight 13, slow 35%")

      -- Balance Keeper: double vs healthy
      newGame("twilight")
      c = cells()
      local bk = place("balance_keeper", c[1][1], c[1][2])
      e = foe(bk:getCenter()); e.health = 100
      fireAt(bk, e)
      check(e.taken[1] == 36, "full health foe takes x2: " .. tostring(e.taken[1]))
      e = foe(bk:getCenter()); e.health = 60
      fireAt(bk, e)
      check(e.taken[1] == 18, "wounded foe takes base: " .. tostring(e.taken[1]))

      -- Harmony Weaver: chains to 2 more foes, weaker each leap
      local hw = place("harmony_weaver", c[3][1], c[3][2])
      local hx, hy = hw:getCenter()
      local e1, e2, e3, e4 = foe(hx, hy), foe(hx + 50, hy), foe(hx + 100, hy), foe(hx + 150, hy)
      g.enemies = { e1, e2, e3, e4 }
      local nfx = #g.effects
      fireAt(hw, e1)
      check(e1.taken[1] == 14, "first foe 14")
      check(e2.taken[1] and near(e2.taken[1], 14 * 0.7), "second foe 70%: " .. tostring(e2.taken[1]))
      check(e3.taken[1] and near(e3.taken[1], 14 * 0.49), "third foe 49%: " .. tostring(e3.taken[1]))
      check(#e4.taken == 0, "chain stops after 2 leaps")
      check(#g.effects == nfx + 1, "chain arc effect added")
      g.enemies = {}

      -- Bombard splash: target hit once in full, neighbours take 50% to 25%
      local bb = place("bombard_tower", c[5][1], c[5][2])
      local bx, by = bb:getCenter()
      local t1, t2, t3, t4 = foe(bx, by, 1000), foe(bx + 1, by, 1000), foe(bx + 60, by, 1000), foe(bx + 200, by, 1000)
      for _, f in ipairs({ t1, t2, t3, t4 }) do f.maxHealth = 1000 end
      g.enemies = { t1, t2, t3, t4 }
      bb.target = t1; bb:attack(g)
      local bp = g.projectiles[#g.projectiles]
      bp.x, bp.y = t1.x, t1.y
      bp:update(1 / 600, g)
      check(#t1.taken == 1 and t1.taken[1] == 35, "bombard target hit once for 35: " .. table.concat(t1.taken, ","))
      check(#t2.taken == 1 and math.abs(t2.taken[1] - 35 * 0.5 * (1 - 0.5 / 60)) < 0.01, "neighbour at center ~50%: " .. tostring(t2.taken[1]))
      check(#t3.taken == 1 and math.abs(t3.taken[1] - 35 * 0.25) < 0.01, "edge of splash 25%: " .. tostring(t3.taken[1]))
      check(#t4.taken == 0, "outside splash untouched")
      g.enemies = {}

      -- Workshop shows each faction's 4 towers with their special column
      local p2 = Save.getCurrentProfile(); p2.crowns = 2000; Save.saveProfile(p2, 1)
      for fac, set in pairs({ radiant = "HUMAN", shadow = "ELF", twilight = "DWARF" }) do
        Save.updateFactionSelection(fac)
        local W = require('states.tower_upgrade').new(); W:setup(fac, HERO[fac]); Gamestate.switch(W)
        check(#W.towers == 4, fac .. " workshop lists 4 towers")
        for i, t in ipairs(W.towers) do
          W:selectTower(i)
          W:draw()
        end
      end

      -- a short real battle with every new tower firing at real foes
      for _, fac in ipairs({ "radiant", "shadow", "twilight" }) do
        newGame(fac)
        c = cells()
        local k = 0
        for _, id in ipairs(ids[({ radiant = "HUMAN", shadow = "ELF", twilight = "DWARF" })[fac]]) do
          for i = 1, #c, 7 do
            if k < 8 and g:placeTower(c[i][1], c[i][2], id) then k = k + 1 end
          end
        end
        g:startNextWave()
        local okRun, err = pcall(function()
          for _ = 1, 60 * 40 do g:update(1 / 60) end
        end)
        check(okRun, fac .. " battle ran 40s with faction towers: " .. tostring(err))
        check(g.stats.kills > 0, fac .. " towers killed foes: " .. g.stats.kills)
      end

      -- Touch: first tap aims, second tap on the same spot builds
      local Input = require 'systems.input'
      newGame("radiant"); g.resources = 500
      c = cells()
      local function tap(wx, wy)
        local sx, sy = g:worldToScreen(wx, wy)
        love.touchpressed(); love.mousepressed(sx, sy, 1, true); love.mousereleased(sx, sy, 1, true)
        g:update(1 / 60)
      end
      g:selectTowerType("holy_guardian")
      g:update(1 / 60)
      check(Input.touch == false or g.towerPreview.hidden, "no preview before the first tap")
      local tx, ty = c[20][1], c[20][2]
      tap(tx, ty)
      check(Input.touch, "touch noted")
      check(#g.towers == 0, "first tap does not build")
      check(g.touchAim and near(g.touchAim.x, tx, 1) and not g.towerPreview.hidden and near(g.towerPreview.x, tx, 1), "first tap aims the preview")
      local ux, uy = c[30][1], c[30][2]
      tap(ux, uy)
      check(#g.towers == 0 and near(g.touchAim.x, ux, 1), "tap elsewhere moves the aim")
      tap(ux, uy)
      check(#g.towers == 1 and near(g.towers[1].x, ux, 1), "second tap on the aim builds")
      check(g.touchAim == nil, "aim cleared after building")
      -- a mouse click still builds at once
      Input.touch = false
      g:selectTowerType("archer_tower")
      local sx, sy = g:worldToScreen(tx, ty)
      g:mousepressed(sx, sy, 1, false)
      check(#g.towers == 2, "mouse click builds in one step")

      -- Music follows the screen; recorded cues are loaded
      local Music = require 'systems.music'
      newGame("radiant")
      check(Music.current() == "game", "battle plays the game track: " .. tostring(Music.current()))
      for _ = 1, 90 do love.update(1 / 60) end
      check(Music.isPlaying(), "game track is sounding")
      g:gameOver(false)
      check(Music.current() == "defeat", "defeat track after a loss: " .. tostring(Music.current()))
      local h = require('states.hub').new(); h:setup("radiant", "galahad"); Gamestate.switch(h)
      check(Music.current() == "menu", "camp plays the menu track")
      local W = require('states.tower_upgrade').new(); W:setup("radiant", "galahad"); Gamestate.switch(W)
      check(Music.current() == "menu", "workshop keeps the menu track")
      for _ = 1, 120 do love.update(1 / 60) end
      check(Music.isPlaying(), "menu track is sounding")
      local Sfx = require 'systems.sfx'
      for _, cue in ipairs({ "build", "sell", "upgrade", "horn", "fanfare", "dirge", "kill", "shot_light", "shot_heavy", "shot_magic", "shot_bolt" }) do
        local okp = pcall(Sfx.play, cue)
        check(okp, "cue plays: " .. cue)
      end
      for _ = 1, 10 do Sfx.shot("arrow") end
    end


    -- art: every champion has a portrait file, and the menu backdrops exist
    local function art()
      local FactionArt = require 'data.faction_art'
      for _, h in ipairs(require('data.heroes').list) do
        local path = FactionArt.portrait(h.id)
        if FactionArt.artPending[h.id] then
          check(path == nil, "no portrait yet for " .. h.id .. ": the sigil stands in")
        else
          check(path and love.filesystem.getInfo(path) ~= nil, "portrait file for " .. tostring(h.id))
        end
      end
      for _, f in ipairs({ "sprites/ui/backgrounds/menu.jpg", "sprites/ui/backgrounds/faction_select.jpg" }) do
        check(love.filesystem.getInfo(f) ~= nil, "backdrop " .. f)
      end
    end

    -- Faction select labels Shadow's all-magic trait (docs/DESIGN.md,
    -- damage types) and no mixed faction
    local function trait()
      local FS = require 'states.faction_select'
      local Selection = require 'utils.selection'
      check(FS.traitLine(Selection.resolveFaction("shadow")) == "All magic: easy on Armored foes, hard on Warded",
        "Shadow is labelled all magic")
      check(FS.traitLine(Selection.resolveFaction("radiant")) == nil, "Radiant (mixed) has no trait label")
      check(FS.traitLine(Selection.resolveFaction("twilight")) == nil, "Twilight (mixed) has no trait label")
      check(FS.strengthLine(Selection.resolveFaction("radiant")) == "Physical and magic: no foe resists them all",
        "mixed factions get the mixed line")
      -- Faction cards are about the faction (owner, 2026-12-17): scene, faces, road out
      local Art = require 'data.faction_art'
      for _, id in ipairs(Art.order) do
        local a = Art.factions[id]
        check(a.faces and a.road and a.scene and love.filesystem.getInfo(a.scene) ~= nil, "card facts and scene for " .. id)
        local physical, magic = FS.towerKinds(Selection.resolveFaction(id))
        check(#physical + #magic == 4, id .. " card lists its 4 towers: " .. (#physical + #magic))
      end
    end

    local function run()
      test()
      art()
      trait()
    end

    run()
end
