-- Guided first battle: a coach card that walks a new commander through
-- one battle, pointing at the real HUD element for each step. Steps move
-- on when the player does the thing (or the battle moves past it).
--   pick    choose a tower in the Armory
--   place   raise it beside the road (a suggested spot pulses)
--   call    call the first wave
--   hero    move the champion
--   ability cast an ability
--   watch   hold the line until the wave is cleared
--   spend   spend the wave's gold before the next one
--   done    a closing card, then the guide ends
-- Runs when Settings > Gameplay > Show tutorial is on and the profile wants
-- it: `guidedBattle` true (chosen in onboarding), or unset on a profile
-- that has no recorded battles. Finishing or skipping sets it to false.
-- Keys: Enter = Got it (info steps), Backspace = skip. The pause menu also
-- has Skip Training (for gamepads).
--   game.guide = Guide.start(game)      -- nil when it should not run
--   guide:update(dt); guide:draw()      -- draw in design space, after the HUD
--   guide:mousepressed(dx, dy) / guide:keypressed(key) -> true if consumed

local Theme = require 'systems.theme'
local Prefs = require 'systems.prefs'
local Input = require 'systems.input'
local Sfx = require 'systems.sfx'

local Guide = {}
Guide.__index = Guide

local ORDER = { "pick", "place", "call", "hero", "ability", "watch", "spend" }
local CARD_W = 330
local DONE_TIME = 9

-- Device-specific wording: { mouse = ..., touch = ..., gamepad = ... }
local function say(t)
    local d = Input.lastDevice
    if d == "gamepad" and t.gamepad then return t.gamepad end
    if d == "touch" and t.touch then return t.touch end
    return t.mouse
end

local function key(action) return Input.label(action) end

local function profileWants()
    local ok, Save = pcall(require, 'systems.save')
    if not ok then return false end
    local p = Save.getCurrentProfile()
    if not p then return false end
    if p.guidedBattle ~= nil then return p.guidedBattle == true end
    return next(p.levelResults or {}) == nil
end

function Guide.wanted()
    return Prefs.get("showTutorial") ~= false and profileWants()
end

function Guide.start(game)
    if not Guide.wanted() then return nil end
    local self = setmetatable({}, Guide)
    self.game = game
    self.t = 0
    self.stepT = 0
    self.active = true
    self:go("pick")
    return self
end

-- Marks the training as seen in the profile (finished or skipped).
local function markDone()
    local ok, Save = pcall(require, 'systems.save')
    if not ok then return end
    local p = Save.getCurrentProfile()
    if p and p.guidedBattle ~= false then
        p.guidedBattle = false
        Save.saveProfile(p)
    end
end

function Guide:go(step)
    self.step = step
    self.stepT = 0
    self.hidden = false
    local g = self.game
    if step == "hero" and g.hero then self.heroFrom = { g.hero.x, g.hero.y } end
    if step == "spend" then self.towersAt = #g.towers end
    if step == "place" then self.spot = self:suggestSpot() end
end

function Guide:finish(silent)
    if not self.active then return end
    self.active = false
    markDone()
    if not silent then Sfx.play("select") end
end

function Guide:skip()
    if not self.active then return end
    self:finish(true)
    Sfx.play("back")
    local n = self.game:showError("Training skipped. Show tutorial in Settings turns tips off.", "info")
    if n then n.timer = 4 end
end

function Guide:index()
    for i, id in ipairs(ORDER) do if id == self.step then return i end end
    return #ORDER
end

------------------------------------------------------------------------
-- Progress
------------------------------------------------------------------------

local function waveCleared(g) return g.wave >= 1 and not g.waveInProgress end

function Guide:update(dt)
    if not self.active then return end
    self.t = self.t + dt
    self.stepT = self.stepT + dt
    local g = self.game
    if g.isGameOver then self:finish(true); return end
    local s = self.step
    if s == "pick" then
        if #g.towers > 0 then self:go(g.wave >= 1 and "hero" or "call")
        elseif g.selectedTower then self:go("place") end
    elseif s == "place" then
        if #g.towers > 0 then self:go(g.wave >= 1 and "hero" or "call")
        elseif not g.selectedTower then self:go("pick") end
    elseif s == "call" then
        if g.wave >= 1 then self:go("hero") end
    elseif s == "hero" then
        local h = g.hero
        local moved = h and self.heroFrom and (h:isMoving()
            or math.abs(h.x - self.heroFrom[1]) + math.abs(h.y - self.heroFrom[2]) > 16)
        if not h or moved then self:go("ability")
        elseif waveCleared(g) then self:go("spend") end
    elseif s == "ability" then
        local cast = false
        for _, c in ipairs(g.hero and g.hero.cooldowns or {}) do if c > 0 then cast = true end end
        if waveCleared(g) then self:go("spend")
        elseif cast or not g.hero then self:go("watch") end
    elseif s == "watch" then
        if waveCleared(g) then self:go("spend") end
    elseif s == "spend" then
        if #g.towers > self.towersAt or g.wave >= 2 then self:go("done") end
    elseif s == "done" then
        if self.stepT >= DONE_TIME then self:finish() end
    end
end

------------------------------------------------------------------------
-- Text and targets
------------------------------------------------------------------------

function Guide:content()
    local g = self.game
    local s = self.step
    local hero = g.hero and g.hero.name or "Your champion"
    if s == "pick" then
        return "Pick a tower", say({
            mouse = "Click a tower in the Armory (or press " .. key("tower1") .. "). The coin shows its cost; you start with " .. g.resources .. " gold.",
            touch = "Tap a tower in the Armory. The coin shows its cost; you start with " .. g.resources .. " gold.",
            gamepad = "LB and RB pick a tower from the Armory. The coin shows its cost.",
        })
    elseif s == "place" then
        return "Raise it beside the road", say({
            mouse = "Click open ground next to the road; the glowing spot is a good one. The ring shows its reach. Esc cancels.",
            touch = "Tap open ground next to the road to aim, then tap again to build. The glowing spot is a good one.",
            gamepad = "Move the cursor with the left stick to open ground next to the road (the glowing spot is a good one) and press A.",
        })
    elseif s == "call" then
        return "Call the first wave", say({
            mouse = "Press " .. key("callWave") .. " or Call Wave when ready. Foes walk the road to your keep; each one that gets in costs a life.",
            touch = "Tap Call Wave when ready. Foes walk the road to your keep; each one that gets in costs a life.",
            gamepad = "Press Y when ready. Foes walk the road to your keep; each one that gets in costs a life.",
        })
    elseif s == "hero" then
        return "Move your champion", hero .. " fights on the road and holds foes back. " .. say({
            mouse = "Click the champion (or press " .. key("hero") .. "), then click the road to send it there.",
            touch = "Tap the champion, then tap the road to send it there.",
            gamepad = "Press LS to select the champion, aim the cursor at the road and press A.",
        }), true
    elseif s == "ability" then
        return "Use an ability", say({
            mouse = key("ability1") .. ", " .. key("ability2") .. " and " .. key("ability3") .. " cast the champion's abilities (or click the orbs). Each recharges after use.",
            touch = "Tap an ability orb to cast it. Each recharges after use.",
            gamepad = "LT, RT and RS cast the champion's abilities. Each recharges after use.",
        }), true
    elseif s == "watch" then
        return "Hold the line", "The wave ends when the road is clear. Lives are top left; the keep falls at zero.", true
    elseif s == "spend" then
        return "Spend the spoils", "A cleared wave pays gold. Raise another tower before the next wave; it comes on its own soon, or call it early for bonus gold.", true
    end
    return "Training complete", "The rest of the battle is yours. Turn tips off in Settings, Gameplay, Show tutorial.", true
end

-- Design-space rectangles to point at (first one gets the arrow)
function Guide:targets()
    local g = self.game
    local s = self.step
    local function inflate(r, m)
        return r and { x = r.x - m, y = r.y - m, width = r.width + 2 * m, height = r.height + 2 * m }
    end
    if s == "pick" or s == "spend" then
        local b = g:getTowerButtons()[1]
        if s == "spend" then
            local list = g:getTowerButtons()
            local last = list[#list]
            if b and last then b = { x = b.x, y = b.y, width = b.width, height = last.y + last.height - b.y } end
        end
        return { inflate(b, 4) }
    elseif s == "place" then
        if self.spot then
            local ts = g.tileSize
            local x0, y0 = g:worldToDesign((self.spot[1] - 1) * ts, (self.spot[2] - 1) * ts)
            local x1, y1 = g:worldToDesign(self.spot[1] * ts, self.spot[2] * ts)
            return { { x = x0, y = y0, width = x1 - x0, height = y1 - y0, spot = true } }
        end
        return {}
    elseif s == "call" then
        return { inflate(g.ui.startWave, 4) }
    elseif s == "hero" then
        local out = {}
        if g.hero then
            local x, y = g:worldToDesign(g.hero.x, g.hero.y - 4)
            local r = 22 * (g.view.mapScale / g.view.s)
            out[1] = { x = x - r, y = y - r, width = 2 * r, height = 2 * r, round = true }
        end
        if g.ui.heroPortrait then out[#out + 1] = inflate(g.ui.heroPortrait, 3) end
        return out
    elseif s == "ability" then
        local rs = g.abilityRects or {}
        if #rs == 0 then return {} end
        local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
        for _, r in ipairs(rs) do
            x0, y0 = math.min(x0, r.x), math.min(y0, r.y)
            x1, y1 = math.max(x1, r.x + r.width), math.max(y1, r.y + r.height)
        end
        return { { x = x0 - 6, y = y0 - 6, width = x1 - x0 + 12, height = y1 - y0 + 12 } }
    elseif s == "watch" then
        return { inflate(g.ui.topBar and { x = g.ui.topBar.x, y = g.ui.topBar.y, width = 150, height = g.ui.topBar.height }, 2) }
    end
    return {}
end

-- A buildable cell next to the road that covers the most road
function Guide:suggestSpot()
    local g = self.game
    local grid = g.grid
    if not grid then return nil end
    local roads = {}
    for y = 1, #grid do
        for x = 1, #grid[y] do
            if grid[y][x] == 0 then roads[#roads + 1] = { x, y } end
        end
    end
    local keepX, keepY = g.endX or #grid[1], g.endY or #grid
    local best, bestScore
    for y = 1, #grid do
        for x = 1, #grid[y] do
            if grid[y][x] == 1 then
                local touching = false
                for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                    local row = grid[y + d[2]]
                    if row and row[x + d[1]] == 0 then touching = true end
                end
                if touching then
                    local score = 0
                    for _, r in ipairs(roads) do
                        local dx, dy = r[1] - x, r[2] - y
                        if dx * dx + dy * dy <= 9 then score = score + 1 end
                    end
                    -- ties: nearer the keep
                    score = score - (math.abs(x - keepX) + math.abs(y - keepY)) * 0.01
                    if not bestScore or score > bestScore then best, bestScore = { x, y }, score end
                end
            end
        end
    end
    return best
end

------------------------------------------------------------------------
-- Layout and drawing
------------------------------------------------------------------------

local function overlaps(a, b, m)
    m = m or 0
    return a.x < b.x + b.width + m and b.x < a.x + a.width + m
        and a.y < b.y + b.height + m and b.y < a.y + a.height + m
end

function Guide:layout()
    local g = self.game
    local title, body, gotIt = self:content()
    local bodyFont = Theme.font("body", 15)
    local lines = Theme.wrap(body, bodyFont, CARD_W - 36)
    local h = 16 + 16 + 24 + #lines * 19 + 14 + 30 + 14
    local field = g.ui.field
    local m = 14
    local cands = {
        { x = field.x + m, y = field.y + m },
        { x = field.x + field.width - CARD_W - m, y = field.y + m },
        { x = field.x + m, y = field.y + field.height - h - m },
        { x = field.x + field.width - CARD_W - m, y = field.y + field.height - h - m },
        { x = field.x + (field.width - CARD_W) / 2, y = field.y + m },
    }
    local targets = self:targets()
    local t = targets[1]
    local avoid = {}
    for _, r in ipairs(targets) do avoid[#avoid + 1] = r end
    if g.hero then
        local x, y = g:worldToDesign(g.hero.x, g.hero.y)
        avoid[#avoid + 1] = { x = x - 30, y = y - 40, width = 60, height = 70 }
    end
    -- Wave banner and deed toasts (top center) while they show
    if g.banner or (g.deedToasts and #g.deedToasts > 0) then
        local cx = field.x + field.width / 2
        avoid[#avoid + 1] = { x = cx - 230, y = field.y, width = 460, height = 250 }
    end
    -- The spawn marker and its "They come from here" label
    local first = g.roadCells and g.roadCells[1]
    if first then
        local ts = g.tileSize
        local x, y = g:worldToDesign((first[1] - 0.5) * ts, (first[2] - 0.5) * ts)
        avoid[#avoid + 1] = { x = x - 40, y = y - 40, width = 200, height = 150 }
    end
    local best, bestD
    for _, c in ipairs(cands) do
        local r = { x = c.x, y = c.y, width = CARD_W, height = h }
        local clear = true
        for _, a in ipairs(avoid) do if overlaps(r, a, 16) then clear = false end end
        local d = 0
        if t then
            local dx = (r.x + r.width / 2) - (t.x + t.width / 2)
            local dy = (r.y + r.height / 2) - (t.y + t.height / 2)
            d = dx * dx + dy * dy
        end
        if not clear then d = d + 1e9 end
        if not bestD or d < bestD then best, bestD = r, d end
    end
    best.title, best.lines, best.gotIt, best.bodyFont = title, lines, gotIt, bodyFont
    local by = best.y + best.height - 14 - 30
    best.skipRect = { x = best.x + 18, y = by, width = 120, height = 30 }
    best.gotRect = gotIt and { x = best.x + best.width - 18 - 96, y = by, width = 96, height = 30 } or nil
    return best, targets
end

local function nearestPoint(r, px, py)
    return math.max(r.x, math.min(r.x + r.width, px)), math.max(r.y, math.min(r.y + r.height, py))
end

function Guide:drawTarget(r, pulse)
    local gold = Theme.colors.goldLight or { 1, 0.86, 0.45, 1 }
    love.graphics.setLineWidth(2.5)
    if r.round then
        local cx, cy = r.x + r.width / 2, r.y + r.height / 2
        Theme.setColor(gold, 0.35 + 0.5 * pulse)
        love.graphics.circle("line", cx, cy, r.width / 2 + 3 * pulse, 40)
    elseif r.spot then
        Theme.setColor(gold, 0.18 + 0.22 * pulse)
        love.graphics.rectangle("fill", r.x, r.y, r.width, r.height, 4, 4)
        Theme.setColor(gold, 0.6 + 0.4 * pulse)
        love.graphics.rectangle("line", r.x - 2 * pulse, r.y - 2 * pulse, r.width + 4 * pulse, r.height + 4 * pulse, 5, 5)
    else
        Theme.setColor(gold, 0.45 + 0.5 * pulse)
        love.graphics.rectangle("line", r.x, r.y, r.width, r.height, 10, 10)
    end
    love.graphics.setLineWidth(1)
end

function Guide:draw()
    if not self.active or self.hidden then return end
    local g = self.game
    if g.showKeys or g.isGameOver then return end
    local card, targets = self:layout()
    self.card = card
    local pulse = Theme.reduceMotion() and 0.6 or (0.5 + 0.5 * math.sin(self.t * 4))
    local mx, my = love.mouse.getPosition()
    mx, my = Theme.toDesign(mx, my)

    -- Arrow from the card to the first target
    local t = targets[1]
    if t then
        local cx, cy = card.x + card.width / 2, card.y + card.height / 2
        local tx, ty = nearestPoint(t, cx, cy)
        local sx, sy = nearestPoint(card, tx, ty)
        love.graphics.setColor(0.08, 0.05, 0.02, 0.55)
        love.graphics.setLineWidth(5)
        love.graphics.line(sx, sy, tx, ty)
        love.graphics.circle("fill", tx, ty, 6.5, 20)
        Theme.setColor(Theme.colors.goldLight)
        love.graphics.setLineWidth(2.2)
        love.graphics.line(sx, sy, tx, ty)
        love.graphics.circle("fill", tx, ty, 4.5, 20)
        love.graphics.setLineWidth(1)
    end
    for _, r in ipairs(targets) do self:drawTarget(r, pulse) end

    -- Card
    Theme.parchment(card.x, card.y, card.width, card.height, 14, { shadow = true })
    local x = card.x + 18
    local y = card.y + 16
    Theme.setColor(Theme.colors.inkMuted)
    local eyebrow = self.step == "done" and "TRAINING" or ("TRAINING · STEP " .. self:index() .. " OF " .. #ORDER)
    Theme.printTracked(eyebrow, x, y, Theme.font("caps", 11), 2, "left")
    y = y + 16
    Theme.setColor(Theme.colors.ink)
    Theme.print(card.title, x, y, Theme.font("caps", 17))
    y = y + 24
    Theme.setColor(Theme.hex("#4A3420"))
    for _, line in ipairs(card.lines) do
        Theme.print(line, x, y, card.bodyFont)
        y = y + 19
    end

    -- Footer: skip (Backspace) and Got it (Enter)
    local sr = card.skipRect
    local hf = Theme.font("body", 14)
    local label = self.step == "done" and "Close" or "Skip training"
    local kw = 0
    if Input.lastDevice ~= "gamepad" and Input.lastDevice ~= "touch" then
        kw = Theme.keycap(self.step == "done" and "ENTER" or "BKSP", sr.x, sr.y + 6, { light = true }) + 6
    end
    local hover = Theme.hit(sr, mx, my)
    Theme.setColor(hover and Theme.colors.ink or Theme.colors.inkMuted)
    Theme.print(label, sr.x + kw, sr.y + 15 - hf:getHeight() / 2 - 1, hf)
    sr.width = kw + hf:getWidth(label)
    if card.gotRect and self.step ~= "done" then
        Theme.giltButton(card.gotRect, "Got it", { size = 12, hover = Theme.hit(card.gotRect, mx, my) })
    end
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function Guide:gotIt()
    local s = self.step
    Sfx.play("click")
    if s == "hero" then self:go("ability")
    elseif s == "ability" then self:go(waveCleared(self.game) and "spend" or "watch")
    elseif s == "watch" then self.hidden = true
    elseif s == "spend" then self:go("done")
    else self:finish() end
end

function Guide:mousepressed(dx, dy)
    local c = self.card
    if not self.active or self.hidden or not c then return false end
    if not Theme.hit(c, dx, dy) then return false end
    if Theme.hit(c.skipRect, dx, dy) then
        if self.step == "done" then self:finish() else self:skip() end
    elseif c.gotRect and Theme.hit(c.gotRect, dx, dy) then
        self:gotIt()
    end
    return true
end

function Guide:keypressed(k)
    if not self.active then return false end
    if k == "backspace" then
        if self.step == "done" then self:finish() else self:skip() end
        return true
    end
    if k == "return" or k == "kpenter" then
        local _, _, gotIt = self:content()
        if gotIt and not self.hidden then self:gotIt(); return true end
    end
    return false
end

return Guide
