-- gamepad: battle controls with a fake pad (cursor, triggers, hold to sell).
-- Run with: love . --test gamepad
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check


    -- A fake gamepad: tests set its axes
    local axes = {}
    local fakePad = { getGamepadAxis = function(_, a) return axes[a] or 0 end, isGamepad = function() return true end }
    local Input = require 'systems.input'
    Input.gamepad = function() return fakePad end

    local function setup()
      local Save = require 'systems.save'
      require('systems.prefs').set("autoCallWaves", false)
      Save.setCurrentSlot(1)
      Save.updateFactionSelection("radiant")
      Save.updateHeroSelection("galahad")
    end
    local function newGame()
      local Selection = require 'utils.selection'
      local g = require('states.game').new()
      g:setup(Selection.resolveFaction("radiant"), "galahad", "sunlit_meadows")
      Gamestate.switch(g)
      return g
    end
    local function press(b) love.gamepadpressed(nil, b) end
    local function release(b) love.gamepadreleased(nil, b) end
    local function frames_(g, n) for _ = 1, n do g:update(1 / 60) end end
    local function cellCenter(g, x, y) return (x - 0.5) * g.tileSize, (y - 0.5) * g.tileSize end
    local function freeCell(g, near)
      local best, bd
      for y = 1, #g.grid do for x = 1, #g.grid[1] do
        if g:canPlaceTower(x, y) then
          local cx, cy = cellCenter(g, x, y)
          local d = near and ((cx - near.x) ^ 2 + (cy - near.y) ^ 2) or (x + y)
          if not bd or d < bd then best, bd = { x, y }, d end
        end
      end end
      return best
    end
    local function last(g) local m = g.errorMessages[#g.errorMessages]; return m and m.message or "" end

    local function test()
      setup()
      local g = newGame()
      g.resources = 3000
      frames_(g, 2)
      Input.lastDevice = "keyboard"
      check(Input.hint("ability1") == "Q", "keyboard hint Q")

      -- 1. armory with the shoulders; the cursor starts on the champion
      press("rightshoulder")
      local ids = g:getTowerButtons()
      check(Input.lastDevice == "gamepad", "pad noted")
      check(g.selectedTower == ids[1].id, "RB picks slot 1: " .. tostring(g.selectedTower))
      check(g.padCursor and math.abs(g.padCursor.x - g.hero.x) < 1, "cursor starts on the champion")
      press("rightshoulder"); check(g.selectedTower == ids[2].id, "RB again: slot 2")
      press("leftshoulder"); press("leftshoulder")
      check(g.selectedTower == ids[#ids].id, "LB wraps to the last slot")
      check(Input.hint("ability1") == "LT" and Input.hint("tower1") == "", "pad hints LT, no slot cap")

      -- 2. the left stick moves the cursor
      local x0 = g.padCursor.x
      axes.leftx = 1
      frames_(g, 30)
      axes.leftx = 0
      local moved = g.padCursor.x - x0
      check(moved > 100 and moved < 200, "full tilt for 0.5s moves ~150 px: " .. math.floor(moved))
      axes.leftx = 0.15; frames_(g, 30); axes.leftx = 0
      check(math.abs(g.padCursor.x - x0 - moved) < 0.01, "inside the dead zone nothing moves")
      axes.leftx = -1; frames_(g, 600); axes.leftx = 0
      check(g.padCursor.x >= 2 and g.padCursor.x < 3, "cursor stops at the map edge")

      -- 3. A builds at the cursor; the preview follows the cursor cell
      g.selectedTower = nil; press("rightshoulder")
      local c = freeCell(g, g.hero)
      g:movePadCursor(cellCenter(g, c[1], c[2]))
      frames_(g, 1)
      check(g.towerPreview.gridX == c[1] and g.towerPreview.gridY == c[2], "preview on the cursor cell")
      local n0 = #g.towers
      press("a")
      check(#g.towers == n0 + 1 and g:towerAt(c[1], c[2]), "A builds at the cursor")

      -- 4. B cancels the armory pick; A on the tower selects it
      if g.selectedTower then press("b") end
      check(g.selectedTower == nil, "B cancels the pick")
      press("a")
      check(g.selectedPlaced == g:towerAt(c[1], c[2]), "A on a tower selects it")

      -- 5. X upgrades (rank II unlocked)
      local p = require('systems.save').getCurrentProfile()
      p.towerUpgrades = p.towerUpgrades or {}; p.towerUpgrades[g.selectedPlaced.id] = 2
      g.unlockedRanks = g.unlockedRanks or {}; g.unlockedRanks[g.selectedPlaced.id] = 2
      press("x")
      check((g.selectedPlaced.level or 1) == 2, "X upgrades to rank II: " .. last(g))

      -- 6. Y on a selected tower sells it (hold); release early keeps it
      require('systems.prefs').set("holdToSell", true)
      press("y"); frames_(g, 10); release("y")
      check(g.selectedPlaced and g.hold == nil and #g.towers == n0 + 1, "short Y keeps the tower")
      press("y"); frames_(g, 45)
      check(#g.towers == n0 and g.selectedPlaced == nil, "held Y sells it")
      release("y")

      -- 7. Y with nothing selected calls the wave
      press("y")
      check(g.wave == 1 and g.waveInProgress, "Y calls wave 1")

      -- 8. triggers cast once per pull
      local h = g.hero
      local cast = 0
      local orig = g.castAbility
      g.castAbility = function(self, i) cast = cast + 1; self.lastCast = i end
      axes.triggerleft = 1; frames_(g, 5)
      check(cast == 1 and g.lastCast == 1, "LT casts ability 1 once")
      frames_(g, 5); check(cast == 1, "holding LT does not repeat")
      axes.triggerleft = 0; frames_(g, 2); axes.triggerright = 1; frames_(g, 2); axes.triggerright = 0
      check(cast == 2 and g.lastCast == 2, "RT casts ability 2")
      press("rightstick"); check(cast == 3 and g.lastCast == 3, "RS click casts ability 3")
      g.castAbility = orig

      -- 9. LS selects the champion and puts the cursor on it; A sends it
      g:movePadCursor(10, 10)
      press("leftstick")
      check(g.heroSelected and math.abs(g.padCursor.x - h.x) < 1, "LS selects the champion, cursor on it")
      local road = g.roadCells[math.floor(#g.roadCells / 2)]
      g:movePadCursor(cellCenter(g, road[1], road[2]))
      press("a")
      check(h.tx ~= nil, "A sends the champion")

      -- 10. D-pad: supplies and speed
      local Treasury = require 'systems.treasury'
      local pr = require('systems.save').getCurrentProfile(); pr.supplies = pr.supplies or {}; pr.supplies.freeze_potion = 2
      frames_(g, 240)
      local before = Treasury.stock("freeze_potion")
      press("dpdown")
      check(Treasury.stock("freeze_potion") == before - 1, "D-pad down uses a Freeze Potion: " .. last(g))
      press("dpright"); check(g.speed == 2, "D-pad right: 2x")
      press("dpright"); press("dpright"); check(g.speed == 3, "stops at 3x")
      press("dpleft"); check(g.speed == 2, "D-pad left: 2x")

      -- 11. right stick flicks through towers; the cursor follows
      g.selectedTower = nil; g.towerPreview = nil
      local c2 = freeCell(g); g:placeTower(c2[1], c2[2], ids[1].id)
      local c3 = freeCell(g); g:placeTower(c3[1], c3[2], ids[1].id)
      g.selectedPlaced = nil
      axes.rightx = 1; frames_(g, 2); axes.rightx = 0; frames_(g, 2)
      local t1 = g.selectedPlaced
      check(t1 == g.towers[1], "right stick right selects the first tower")
      local tx, ty = t1:getCenter()
      check(math.abs(g.padCursor.x - tx) < 1 and math.abs(g.padCursor.y - ty) < 1, "cursor on that tower")
      axes.rightx = -1; frames_(g, 2); axes.rightx = 0; frames_(g, 2)
      check(g.selectedPlaced == g.towers[#g.towers], "right stick left wraps to the last tower")

      -- 12. the mouse takes over again
      Input.noteMouse()
      check(not g:padActive(), "mouse turns the cursor off")
      local mx, my = love.mouse.getPosition()
      local px, py = g:pointer()
      check(px == mx and py == my, "pointer is the mouse again")

      -- 13. Start pauses; Back opens the key card
      press("start")
      love.update(1 / 60)
      check(Gamestate.current() ~= g, "Start pauses")
      Gamestate.pop()
      love.update(1 / 60)
      press("back")
      check(g.showKeys, "Back opens the key reference")
      press("b")
      check(not g.showKeys, "B closes it")

      -- 14. after the battle the menu keys apply (A = Enter on the scroll)
      g:gameOver(false)
      check(g:gamepadpressed("a") == false, "results use menu keys")
    end


    local function run()
      test()
    end

    run()
end
