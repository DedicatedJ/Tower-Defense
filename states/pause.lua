-- Pause: a small scroll over the dimmed battlefield. The battle is frozen
-- while this state is on top (the game state is drawn, not updated).
--
--   Gamestate.push(PauseState.new(gameState))                      -- Esc / pause button
--   Gamestate.push(PauseState.new(gameState, { reason = "focus" }))  -- window lost focus
--
-- With reason "focus" a small glass card explains why the battle stopped
-- ("Battle Paused"); its Pause Menu button opens the regular scroll.
-- Laid out at 1280 x 720 in design space (Theme.pushDesign scales it).

local PauseState = {}
PauseState.__index = PauseState

local Gamestate = require 'libs.hump.gamestate'
local Error = require 'utils.error'
local Save = require 'systems.save'
local Theme = require 'systems.theme'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'
local Input = require 'systems.input'
local BattleSave = require 'systems.battle_save'

local SHEET_W, SHEET_H = 360, 520
local CARD_W = 380
local FOCUS_BODY = "The window lost focus, so the battle stopped. Your towers hold their fire until you return."

function PauseState.new(previousState, opts)
    local self = setmetatable({}, PauseState)
    self.previousState = previousState
    self.opts = opts or {}
    self.mode = self.opts.reason == "focus" and "focus" or "menu"
    self.focus = Focus.new()
    self.hoverTick = Sfx.hoverTracker()
    self.t = 0
    self:layout()
    return self
end

------------------------------------------------------------------------
-- Layout (design space)
------------------------------------------------------------------------

function PauseState:sheetTop()
    return math.floor(Theme.DESIGN_H / 2 - SHEET_H / 2)
end

function PauseState:layout()
    local cx = Theme.DESIGN_W / 2
    self.buttons = {}
    if self.mode == "focus" then
        local bodyFont = Theme.font("body", 17)
        self.bodyLines = Theme.wrap(FOCUS_BODY, bodyFont, CARD_W - 60)
        -- orb 52 + gaps, title, body, buttons, hint
        local h = 26 + 52 + 10 + 28 + 10 + #self.bodyLines * 23 + 18 + 46 + 10 + 20 + 22
        self.card = { x = cx - CARD_W / 2, y = math.floor(Theme.DESIGN_H / 2 - h / 2), width = CARD_W, height = h }
        local by = self.card.y + h - 22 - 20 - 10 - 46
        local menuW = 150
        self.buttons = {
            { id = "resume", text = "Resume", primary = true, x = self.card.x + 30, y = by,
              width = CARD_W - 60 - menuW - 10, height = 46, action = function() self:resumeGame() end },
            { id = "menu", text = "Pause Menu", x = self.card.x + CARD_W - 30 - menuW, y = by,
              width = menuW, height = 46, action = function() self:showMenu() end },
        }
    else
        local top = self:sheetTop()
        local options = {
            { id = "resume", text = "Resume", primary = true, action = function() self:resumeGame() end },
            { id = "save", text = "Save Game", action = function() self:saveGame() end },
            { id = "savequit", text = "Save and Quit", action = function() self:saveAndQuit() end },
            { id = "settings", text = "Settings", action = function() self:openSettings() end },
            { id = "abandon", text = "Abandon Battle", action = function() self:confirmAbandon() end },
        }
        -- During the guided first battle (systems/battle_guide.lua)
        local guide = self.previousState and self.previousState.guide
        if guide and guide.active then
            table.insert(options, 5, { id = "skiptraining", text = "Skip Training", action = function()
                guide:skip()
                self:resumeGame()
            end })
        end
        local tight = #options > 5
        local gap = tight and 8 or 12
        local y = top + 144
        for i, option in ipairs(options) do
            local h = option.primary and 50 or (tight and 40 or 44)
            self.buttons[i] = {
                id = option.id, text = option.text, primary = option.primary,
                x = cx - 120, y = y, width = 240, height = h, action = option.action,
            }
            y = y + h + gap
        end
    end
    for _, b in ipairs(self.buttons) do
        b.activate = function() self:press(b) end
    end
    self.focus:setItems(self.buttons)
end

function PauseState:enter(previous)
    -- The state underneath is the battle (or whatever pushed us)
    if previous and previous ~= self then self.previousState = previous end
    self.t = 0
    self:refreshSaveLine()
    self:layout()
    self.focus:setById("resume")
    Sfx.play("select")
end

-- "Last save: wave 4 of 10 cleared", from the file itself
function PauseState:refreshSaveLine()
    local g = self.previousState
    local snap = BattleSave.read()
    if snap and g and snap.levelId == g.levelId then
        local d = BattleSave.describe(snap)
        self.saveLine = "Last save: " .. (d:match("· (.+)$") or d)
    else
        self.saveLine = "Not saved yet; it saves itself after each wave"
    end
end

function PauseState:resume()
    -- back from Settings or the confirm dialog
    self:layout()
end

function PauseState:resize(w, h)
    self:layout()
    -- the battle underneath lays out its HUD text too
    local g = self.previousState
    if g and g.resize then g:resize(w, h) end
end

function PauseState:update(dt)
    self.t = self.t + dt
    if self.notice then
        self.notice.timer = self.notice.timer - dt
        if self.notice.timer <= 0 then self.notice = nil end
    end
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

local function pauseBars(cx, cy, color)
    Theme.setColor(color)
    love.graphics.rectangle("fill", cx - 6, cy - 8, 4.5, 16, 2, 2)
    love.graphics.rectangle("fill", cx + 1.5, cy - 8, 4.5, 16, 2, 2)
    love.graphics.setColor(1, 1, 1, 1)
end

function PauseState:drawScroll(mx, my)
    local cx, top = Theme.DESIGN_W / 2, self:sheetTop()
    local sx = cx - SHEET_W / 2

    -- Paper between two rolls
    Theme.shadow(sx, top, SHEET_W, SHEET_H, 4, { alpha = 0.5, spread = 18, offsetY = 12 })
    Theme.fill(sx, top, SHEET_W, SHEET_H, 4, Theme.stops.parchment, {
        mode = "radial", center = { 0.5, 0.45 },
        edgeColor = { 0.47, 0.31, 0.12, 0.35 }, edgeSize = 20,
    })
    Theme.fill(sx, top, 22, SHEET_H, 0, { { 0.4, 0.27, 0.1, 0.18 }, { 0.4, 0.27, 0.1, 0 } }, { mode = "horizontal" })
    Theme.fill(sx + SHEET_W - 22, top, 22, SHEET_H, 0, { { 0.4, 0.27, 0.1, 0 }, { 0.4, 0.27, 0.1, 0.18 } }, { mode = "horizontal" })
    Theme.scrollRoll(cx, top, SHEET_W + 90)
    Theme.scrollRoll(cx, top + SHEET_H, SHEET_W + 90)

    Theme.setColor(Theme.colors.inkMuted)
    Theme.printTracked("THE BATTLE WAITS", cx, top + 36, Theme.font("caps", 12), 3, "center")
    Theme.setColor(Theme.hex("#7A5412"))
    Theme.print("Paused", cx, top + 52, Theme.font("display", 44), "center")
    Theme.divider(cx, top + 122, 110, Theme.colors.goldDeep)

    for _, b in ipairs(self.buttons) do
        local hover = Theme.hit(b, mx, my)
        if b.primary then
            Theme.giltButton(b, b.text, { hover = hover, size = 15 })
        else
            Theme.ghostButton(b, b.text, { hover = hover, size = 14, onLight = true })
        end
    end

    local last = self.buttons[#self.buttons]
    local hy = last.y + last.height + 12
    if self.notice then
        Theme.setColor(Theme.colors.goldDeep, math.min(1, self.notice.timer))
        Theme.print(self.notice.text, cx, hy, Theme.font("medium", 15), "center")
    else
        -- "[Esc] to resume"
        Theme.keyHints({ { "ESC", "to resume" } }, cx, hy, { color = Theme.colors.inkMuted, light = true })
    end
    if self.saveLine then
        Theme.setColor(Theme.colors.inkMuted)
        Theme.print(self.saveLine, cx, hy + 26, Theme.font("italic", 14), "center")
    end
end

function PauseState:drawFocusCard(mx, my)
    local c = self.card
    local cx = c.x + c.width / 2
    Theme.glass(c.x, c.y, c.width, c.height, 26, { fill = { 40 / 255, 30 / 255, 22 / 255, 0.9 } })

    -- stone medallion with pause bars
    local oy = c.y + 26 + 26
    Theme.orb(cx, oy, 26, { ringWidth = 2 })
    pauseBars(cx, oy, Theme.hex("#6A4628"))

    local ty = c.y + 26 + 52 + 10
    Theme.printShadowed("Battle Paused", cx, ty, Theme.font("caps", 22), Theme.hex("#FBE7A6"), "center")
    ty = ty + 28 + 10
    local bodyFont = Theme.font("body", 17)
    Theme.setColor(Theme.hex("#E9DCC0"))
    for _, line in ipairs(self.bodyLines) do
        Theme.print(line, cx, ty, bodyFont, "center")
        ty = ty + 23
    end

    for _, b in ipairs(self.buttons) do
        local hover = Theme.hit(b, mx, my)
        if b.primary then
            Theme.giltButton(b, b.text, { hover = hover, size = 14 })
        else
            Theme.ghostButton(b, b.text, { hover = hover, size = 13, semi = true })
        end
    end

    local b = self.buttons[1]
    Theme.setColor(Theme.colors.textMuted)
    Theme.print("Space or Enter to resume", cx, b.y + b.height + 10, Theme.font("italic", 14), "center")
end

function PauseState:draw()
    if self.previousState and self.previousState.draw then
        self.previousState:draw()
    end

    local W, H = love.graphics.getDimensions()
    local fade = Theme.reduceMotion() and 1 or math.min(1, self.t / 0.15)
    love.graphics.setColor(0.055, 0.04, 0.025, (self.mode == "focus" and 0.6 or 0.7) * fade)
    love.graphics.rectangle("fill", 0, 0, W, H)

    local mx, my = Theme.toDesign(love.mouse.getPosition())
    Theme.pushDesign()
    if self.mode == "focus" then
        self:drawFocusCard(mx, my)
    else
        self:drawScroll(mx, my)
    end
    self.focus:draw()
    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function PauseState:buttonAt(x, y)
    local mx, my = Theme.toDesign(x, y)
    for _, b in ipairs(self.buttons) do
        if Theme.hit(b, mx, my) then return b end
    end
end

function PauseState:press(b)
    if b.id == "resume" or b.id == "menu" then Sfx.play("click") end
    b.action()
end

function PauseState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local b = self:buttonAt(x, y)
    if b then self:press(b) end
end

function PauseState:mousemoved(x, y, dx, dy)
    if dx == 0 and dy == 0 then return end -- synthetic move: keep the keyboard focus
    local b = self:buttonAt(x, y)
    self.hoverTick(b and b.id)
    if b then self.focus:hover(b.id) end
end

function PauseState:keypressed(key)
    if key == "escape" or key == "p" or Input.is(key, "pause") then
        Sfx.play("back")
        self:resumeGame()
        return
    end
    if self.mode == "focus" and (key == "space" or key == "return" or key == "kpenter") then
        local cur = self.focus:current()
        if key == "space" or not cur or cur.id == "resume" then
            Sfx.play("click")
            self:resumeGame()
            return
        end
    end
    self.focus:keypressed(key)
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

function PauseState:resumeGame()
    Gamestate.pop()
end

-- Focus-lost card -> the full pause scroll.
function PauseState:showMenu()
    self.mode = "menu"
    self:layout()
    self.focus:setById("resume")
end

-- Saves the campaign profile and the battle itself (systems/battle_save.lua);
-- Continue on the main menu picks the battle up again.
function PauseState:saveGame()
    local g = self.previousState
    local profile = Save.getCurrentProfile()
    local ok, err = false, "no battle to save"
    if profile and g and g.levelId and not g.isGameOver then
        Save.saveProfile(profile)
        ok, err = BattleSave.write(g)
    end
    if ok then
        Sfx.play("select")
        self:refreshSaveLine()
        self.notice = { text = "Battle saved", timer = 2.5 }
    else
        Sfx.play("error")
        Error.handle(Error.TYPES.SAVE, "SAVE_FAILED", tostring(err))
    end
    return ok
end

function PauseState:saveAndQuit()
    if self:saveGame() then self:returnToMenu() end
end

function PauseState:openSettings()
    Sfx.play("click")
    local settingsState = require('states.settings').new()
    Gamestate.push(settingsState)
end

-- Facts for the "Abandon this battle?" dialog, read from the real battle.
function PauseState:battleFacts()
    local g = self.previousState or {}
    local wave = tonumber(g.wave) or 0
    local maxWaves = tonumber(g.maxWaves)
    local eyebrow
    if wave <= 0 then
        eyebrow = "Before the first wave"
    elseif maxWaves then
        eyebrow = "Wave " .. wave .. " of " .. maxWaves .. (g.waveInProgress and " in progress" or " cleared")
    else
        eyebrow = "Wave " .. wave
    end

    local losses = {}
    local gold = tonumber(g.resources)
    if gold then losses[#losses + 1] = gold .. " gold in hand" end
    local towers = type(g.towers) == "table" and #g.towers or 0
    if towers > 0 then losses[#losses + 1] = towers .. (towers == 1 and " tower built" or " towers built") end
    local kills = tonumber(g.kills)
    if kills and kills > 0 then losses[#losses + 1] = kills .. (kills == 1 and " kill" or " kills") end
    local h = type(g.hero) == "table" and g.hero or nil
    if h and (tonumber(h.xpGained) or 0) > 0 then
        losses[#losses + 1] = h.xpGained .. " experience for " .. (h.name or "the champion")
    end

    local facts = {}
    if #losses > 0 then
        local text
        if #losses == 1 then text = losses[1]
        else text = table.concat(losses, ", ", 1, #losses - 1) .. " and " .. losses[#losses] end
        facts[#facts + 1] = { text = "Lose the " .. text .. " from this fight", kind = "loss" }
    end
    if BattleSave.exists() then
        facts[#facts + 1] = { text = "The saved copy of this battle is discarded", kind = "loss" }
    end
    facts[#facts + 1] = { text = "Stars and best results from earlier battles are kept", kind = "keep" }
    return eyebrow, facts
end

-- Ask first; then pop back to the battle and replace it with Choose a
-- Battlefield, on maps 7 and later the World map (owner, 2026-12-16). Switching from the pushed pause state
-- would leave the abandoned battle on the state stack.
function PauseState:confirmAbandon()
    local eyebrow, facts = self:battleFacts()
    local world = self.previousState and require('data.levels').isWorld(self.previousState.levelId)
    Gamestate.push(require('states.confirm').new({
        eyebrow = eyebrow,
        title = "Abandon this battle?",
        body = "You return to " .. (world and "the World map" or "Choose a Battlefield") .. ". The campaign keeps everything earned before this battle began.",
        facts = facts,
        safe = "Keep Fighting", risky = "Abandon",
        escHint = "keeps fighting",
        onConfirm = function()
            BattleSave.clear()
            self:returnToBattlefields()
        end,
    }))
end

function PauseState:returnToBattlefields()
    if Gamestate.current() == self then Gamestate.pop() end
    local game = self.previousState
    Gamestate.switch((require('states.world_map').screenFor(game and game.levelId,
        game and game.selectedFaction, game and game.selectedHero)))
end

function PauseState:returnToMenu()
    if Gamestate.current() == self then Gamestate.pop() end
    Gamestate.switch(require('states.menu').new())
end

return PauseState
