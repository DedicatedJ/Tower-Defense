-- Onboarding: the steps after starting a new campaign in a save slot.
--   1 Name      commander name (typed, or the dice suggests one)
--   2 Training  the field manual (states/tutorial.lua) and a guided first
--               battle (systems/battle_guide.lua), or neither
--   3 Faction   states/faction_select.lua (its own screen)
-- Switched to by states/load_game.lua with the fresh profile, unsaved:
--   Gamestate.switch(require('states.onboarding').new({ slot = 2, profile = p }))
-- Confirming the name writes it into the slot (replacing any old campaign)
-- and makes it the active one; Back before that leaves the slot untouched.
-- Laid out at 1024 x 768 (Theme.pushDesign scales it to the window).

local OnboardingState = {}
OnboardingState.__index = OnboardingState

local Gamestate = require 'libs.hump.gamestate'
local Theme = require 'systems.theme'
local Save = require 'systems.save'
local Prefs = require 'systems.prefs'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'

local MAX_NAME = 16
local CARD_W = 560
local INNER_W = CARD_W - 80
local INK_SOFT = Theme.hex("#4A3420")
local INK_ERROR = Theme.hex("#8A2219")

-- Suggestions for the dice button
local NAMES = {
    "Aldric", "Rowena", "Theron", "Isolde", "Garrick", "Elowen", "Corwin", "Maelis",
    "Bram Ashford", "Seren", "Oswin", "Lyria", "Tamsin", "Edric Vale", "Wren", "Halvard",
    "Ysolde", "Roderick", "Aveline", "Torin", "Mirela", "Gareth Stone", "Brannoc", "Sabine",
}

function OnboardingState.new(opts)
    local self = setmetatable({}, OnboardingState)
    self.opts = opts or {}
    self.slot = self.opts.slot or Save.activeSlot()
    self.step = 1
    self.nameText = ""
    self.error = nil
    self.choice = "ropes"
    self.t = 0
    self.focus = Focus.new()
    self.hoverTick = Sfx.hoverTracker()
    return self
end

function OnboardingState:init()
    self.background = Theme.image("assets/backgrounds/level_select.png")
        or Theme.image("assets/backgrounds/hub_background.png")
end

function OnboardingState:enter()
    local profile = self.opts.profile or Save.getCurrentProfile()
    local current = profile and profile.playerName
    if type(current) == "string" and current ~= "" and not current:match("^Player%d*$") then
        self.nameText = current:sub(1, MAX_NAME)
    else
        self.nameText = self:suggestName()
    end
    self.keyRepeat = love.keyboard.hasKeyRepeat()
    love.keyboard.setKeyRepeat(true)
    if love.keyboard.setTextInput then love.keyboard.setTextInput(true) end
    self:setStep(1)
end

function OnboardingState:leave()
    love.keyboard.setKeyRepeat(self.keyRepeat or false)
end

-- Back from the field manual: on to faction select.
function OnboardingState:resume()
    if self.afterTutorial then
        self.afterTutorial = false
        self:goFactionSelect()
    end
end

function OnboardingState:resize()
    self:layout()
end

function OnboardingState:update(dt)
    self.t = self.t + dt
end

------------------------------------------------------------------------
-- Name helpers
------------------------------------------------------------------------

function OnboardingState:suggestName()
    local pick
    for _ = 1, 8 do
        pick = NAMES[love.math.random(#NAMES)]
        if pick ~= self.nameText then break end
    end
    return pick
end

local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s%s+", " "))
end

-- Letters, digits, space, apostrophe and hyphen; up to 16 characters.
function OnboardingState:textinput(text)
    if self.step ~= 1 then return end
    local changed = false
    for ch in text:gmatch(".") do
        if #self.nameText < MAX_NAME and ch:match("^[%a%d '%-]$") then
            if not (ch == " " and (self.nameText == "" or self.nameText:sub(-1) == " ")) then
                self.nameText = self.nameText .. ch
                changed = true
            end
        end
    end
    if changed then
        self.error = nil
        self.focus:setById("name")
    end
end

------------------------------------------------------------------------
-- Layout (design space)
------------------------------------------------------------------------

function OnboardingState:setStep(step)
    self.step = step
    self.error = nil
    self:layout()
    if step == 1 then
        self.focus:setById("name")
    else
        self.focus:setById(self.choice)
    end
end

function OnboardingState:layout()
    local cardH = self.step == 1 and 334 or 404
    local groupH = 30 + 20 + cardH
    local top = math.floor((Theme.DESIGN_H - groupH) / 2)
    self.indicatorY = top
    self.card = { x = (Theme.DESIGN_W - CARD_W) / 2, y = top + 50, width = CARD_W, height = cardH }
    local x, y = self.card.x + 40, self.card.y

    -- Title: shrink until it fits one line
    self.titleText = self.step == 1 and "Who commands the keep?" or "First time holding a keep?"
    self.titleSize = 32
    while self.titleSize > 22 and Theme.font("display", self.titleSize):getWidth(self.titleText) > INNER_W do
        self.titleSize = self.titleSize - 1
    end

    local items = {}
    if self.step == 1 then
        self.field = { id = "name", x = x, y = y + 146, width = INNER_W - 58, height = 50, radius = 14,
            activate = function() self:submitName() end }
        self.dice = { id = "dice", x = x + INNER_W - 50, y = y + 146, width = 50, height = 50, radius = 14,
            activate = function() self:rollName() end }
        self.backRect = { id = "back", x = x, y = y + 256, width = 120, height = 50,
            activate = function() self:goBack() end }
        self.goRect = { id = "continue", x = x + 132, y = y + 256, width = INNER_W - 132, height = 50,
            activate = function() self:submitName() end }
        items = { self.field, self.dice, self.backRect, self.goRect }
    else
        local cw = (INNER_W - 12) / 2
        local descFont = Theme.font("body", 15)
        self.options = {
            { id = "ropes", title = "Show me the ropes", tag = "SUGGESTED", icon = "book",
              desc = "Read the field manual, then a guided first battle." },
            { id = "skip", title = "I know the way", icon = "arrow",
              desc = "Go straight to choosing a faction; no guided battle." },
        }
        for i, o in ipairs(self.options) do
            o.x, o.y, o.width, o.height, o.radius = x + (i - 1) * (cw + 12), y + 122, cw, 152, 18
            o.lines = Theme.wrap(o.desc, descFont, cw - 32)
            o.activate = function() self:choose(o.id) end
            items[#items + 1] = o
        end
        self.backRect = { id = "back", x = x, y = y + 326, width = 120, height = 50,
            activate = function() self:setStep(1) end }
        self.goRect = { id = "go", x = x + 132, y = y + 326, width = INNER_W - 132, height = 50,
            activate = function() self:choose(self.choice) end }
        items[#items + 1] = self.backRect
        items[#items + 1] = self.goRect
    end
    self.focus:setItems(items)
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

function OnboardingState:drawIndicator()
    local steps = { "1 · NAME", "2 · TRAINING", "3 · FACTION" }
    local font = Theme.font("caps", 12)
    local widths, total = {}, 0
    for i, s in ipairs(steps) do
        widths[i] = Theme.trackedWidth(s, font, 1.9) + 24
        total = total + widths[i]
    end
    total = total + 2 * (28 + 20)
    local x, y, h = (Theme.DESIGN_W - total) / 2, self.indicatorY, 30
    for i, s in ipairs(steps) do
        local w = widths[i]
        local state = (i == self.step) and "on" or (i < self.step and "done" or "off")
        if state == "on" then
            Theme.fill(x, y, w, h, h / 2, { Theme.hex("#F6E09A"), Theme.hex("#B08532") })
            Theme.setColor(Theme.colors.inkButton)
        elseif state == "done" then
            Theme.solid(x, y, w, h, h / 2, { 0.06, 0.04, 0.03, 0.45 })
            Theme.outline(x, y, w, h, h / 2, Theme.colors.goldLight, 1)
            Theme.setColor(Theme.colors.goldPale)
        else
            Theme.solid(x, y, w, h, h / 2, { 0.06, 0.04, 0.03, 0.45 })
            Theme.outline(x, y, w, h, h / 2, { 0.94, 0.82, 0.48, 0.35 }, 1)
            Theme.setColor(Theme.colors.textMuted)
        end
        Theme.printTracked(s, x + w / 2, y + (h - font:getHeight()) / 2, font, 1.9, "center")
        x = x + w
        if i < #steps then
            love.graphics.setColor(0.94, 0.82, 0.48, 0.5)
            love.graphics.line(x + 10, y + h / 2, x + 38, y + h / 2)
            x = x + 48
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

local function dice(cx, cy, color)
    Theme.setColor(color)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", cx - 8, cy - 8, 16, 16, 3, 3)
    love.graphics.setLineWidth(1)
    for _, p in ipairs({ { -3.5, -3.5 }, { 3.5, 3.5 }, { 3.5, -3.5 }, { -3.5, 3.5 } }) do
        love.graphics.circle("fill", cx + p[1], cy + p[2], 1.4, 10)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

local function bookIcon(x, y, color)
    Theme.setColor(color)
    love.graphics.setLineWidth(2)
    love.graphics.setLineJoin("bevel")
    love.graphics.polygon("line", x + 2, y + 5, x + 10, y + 5, x + 14, y + 9, x + 14, y + 24, x + 11, y + 22, x + 2, y + 22)
    love.graphics.polygon("line", x + 26, y + 5, x + 18, y + 5, x + 14, y + 9, x + 14, y + 24, x + 17, y + 22, x + 26, y + 22)
    love.graphics.setLineJoin("miter")
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

local function arrowIcon(x, y, color)
    Theme.setColor(color)
    love.graphics.setLineWidth(2)
    love.graphics.line(x + 6, y + 22, x + 22, y + 6)
    love.graphics.line(x + 15, y + 6, x + 22, y + 6, x + 22, y + 13)
    love.graphics.line(x + 6, y + 17, x + 6, y + 22, x + 11, y + 22)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

local function tag(text, x, y)
    local font = Theme.font("caps", 10)
    local w, h = Theme.trackedWidth(text, font, 1.2) + 16, 18
    x = x - w
    Theme.fill(x, y, w, h, h / 2, Theme.stops.gilt)
    Theme.outline(x, y, w, h, h / 2, Theme.colors.goldEdge, 1)
    Theme.setColor(Theme.colors.inkButton)
    Theme.printTracked(text, x + w / 2, y + (h - font:getHeight()) / 2, font, 1.2, "center")
    love.graphics.setColor(1, 1, 1, 1)
end

function OnboardingState:drawHead(eyebrow)
    local c = self.card
    local cx = c.x + c.width / 2
    Theme.setColor(Theme.colors.inkMuted)
    Theme.printTracked(eyebrow:upper(), cx, c.y + 34, Theme.font("caps", 11), 3.3, "center")
    local tf = Theme.font("display", self.titleSize)
    Theme.setColor(Theme.colors.ink)
    Theme.print(self.titleText, cx, c.y + 54 + (32 - self.titleSize) / 2, tf, "center")
    Theme.divider(cx, c.y + 106, 80, Theme.hex("#8A6A32"))
end

function OnboardingState:drawNameStep(mx, my)
    local c = self.card
    local x = c.x + 40
    self:drawHead("A new campaign · Slot " .. Theme.roman(self.slot or 1))

    Theme.setColor(INK_SOFT)
    Theme.printTracked("COMMANDER NAME", x, c.y + 124, Theme.font("caps", 12), 1.9, "left")

    -- Text field
    local f = self.field
    local focused = self.focus:current() == f
    Theme.solid(f.x, f.y, f.width, f.height, 14, Theme.hex("#FFFBF0"))
    Theme.outline(f.x, f.y, f.width, f.height, 14, Theme.hex("#8A6A32"), 1.5)
    local font = Theme.font("body", 20)
    local ty = f.y + (f.height - font:getHeight()) / 2
    if self.nameText == "" then
        Theme.setColor(Theme.colors.inkMuted, 0.6)
        Theme.print("Your commander's name", f.x + 16, ty, Theme.font("italic", 20))
    end
    Theme.setColor(Theme.colors.ink)
    local tw = Theme.print(self.nameText, f.x + 16, ty, font)
    if focused and (Theme.reduceMotion() or (self.t % 1) < 0.6) then
        love.graphics.setColor(0.16, 0.12, 0.07, 1)
        love.graphics.rectangle("fill", f.x + 16 + tw + 1, f.y + 13, 1.5, f.height - 26)
    end
    -- Character count
    Theme.setColor(Theme.colors.inkMuted, 0.8)
    Theme.print(#self.nameText .. " / " .. MAX_NAME, f.x + f.width - 14, ty + 3, Theme.font("body", 14), "right")

    -- Dice
    local d = self.dice
    local dh = Theme.hit(d, mx, my)
    if dh then Theme.solid(d.x, d.y, d.width, d.height, 14, { 0.54, 0.42, 0.2, 0.14 }) end
    Theme.outline(d.x, d.y, d.width, d.height, 14, { 0.42, 0.31, 0.2, 0.6 }, 1.5)
    dice(d.x + d.width / 2, d.y + d.height / 2, INK_SOFT)

    -- Help or error
    local hy = c.y + 206
    if self.error then
        Theme.setColor(INK_ERROR)
        Theme.print(self.error, x, hy, Theme.font("medium", 15))
    else
        Theme.setColor(Theme.colors.inkMuted)
        Theme.print("Shown on your save slot. Letters, numbers, spaces, ' and -, up to 16.", x, hy, Theme.font("body", 15))
    end
    Theme.setColor(Theme.colors.inkMuted)
    Theme.print("The dice suggests a name.", x, hy + 20, Theme.font("italic", 15))

    Theme.ghostButton(self.backRect, "Back", { onLight = true, size = 13, semi = true, hover = Theme.hit(self.backRect, mx, my) })
    Theme.giltButton(self.goRect, "Continue", { size = 15, hover = Theme.hit(self.goRect, mx, my) })
end

function OnboardingState:drawTrainingStep(mx, my)
    local c = self.card
    local name = trim(self.nameText)
    self:drawHead("Well met, " .. (name ~= "" and name or "commander"))

    local iconColor = Theme.hex("#7A5618")
    for _, o in ipairs(self.options) do
        local chosen = self.choice == o.id
        local hover = Theme.hit(o, mx, my)
        if chosen then
            Theme.solid(o.x, o.y, o.width, o.height, 18, { 0.94, 0.82, 0.48, 0.3 })
            Theme.outline(o.x, o.y, o.width, o.height, 18, Theme.hex("#B08532"), 2)
        else
            Theme.solid(o.x, o.y, o.width, o.height, 18, { 0.54, 0.42, 0.2, hover and 0.16 or 0.1 })
            Theme.outline(o.x, o.y, o.width, o.height, 18, { 0.54, 0.42, 0.2, hover and 0.7 or 0.45 }, 1.5)
        end
        if o.icon == "book" then bookIcon(o.x + 16, o.y + 14, iconColor) else arrowIcon(o.x + 16, o.y + 14, iconColor) end
        if o.tag then tag(o.tag, o.x + o.width - 16, o.y + 19) end
        Theme.setColor(Theme.colors.ink)
        Theme.print(o.title, o.x + 16, o.y + 54, Theme.font("caps", 17))
        Theme.setColor(INK_SOFT)
        for i, line in ipairs(o.lines) do
            Theme.print(line, o.x + 16, o.y + 82 + (i - 1) * 20, Theme.font("body", 15))
        end
    end

    Theme.setColor(Theme.colors.inkMuted)
    Theme.print("The manual stays on the main menu (Tutorial) if you change your mind.",
        c.x + c.width / 2, c.y + 290, Theme.font("italic", 15), "center")

    Theme.ghostButton(self.backRect, "Back", { onLight = true, size = 13, semi = true, hover = Theme.hit(self.backRect, mx, my) })
    Theme.giltButton(self.goRect, self.choice == "ropes" and "Begin Training" or "Choose Faction",
        { size = 15, hover = Theme.hit(self.goRect, mx, my) })
end

function OnboardingState:drawHints()
    local parts = { { "TAB", "next" }, { "ENTER", self.step == 1 and "continues" or "chooses" }, { "ESC", "back" } }
    local f = Theme.font("italic", 15)
    local total = 0
    for _, p in ipairs(parts) do
        p.kw = Theme.keycapWidth(p[1])
        total = total + p.kw + 6 + f:getWidth(p[2]) + 18
    end
    local x = (Theme.DESIGN_W - (total - 18)) / 2
    local y = self.card.y + self.card.height + 22
    for _, p in ipairs(parts) do
        Theme.keycap(p[1], x, y + 1)
        Theme.setColor(Theme.colors.textMuted)
        Theme.print(p[2], x + p.kw + 6, y, f)
        x = x + p.kw + 6 + f:getWidth(p[2]) + 18
    end
end

function OnboardingState:draw()
    Theme.background(self.background, {
        stops = { { 0.03, 0.025, 0.015, 0.35 }, { 0.03, 0.025, 0.015, 0.6 }, { 0.03, 0.025, 0.015, 0.88 } },
        mode = "radial", center = { 0.5, 0.5 },
    })
    local mx, my = Theme.toDesign(love.mouse.getPosition())
    Theme.pushDesign()

    self:drawIndicator()
    local c = self.card
    Theme.shadow(c.x, c.y, c.width, c.height, 28, { alpha = 0.6, spread = 26, offsetY = 18 })
    Theme.parchment(c.x, c.y, c.width, c.height, 28, { shadow = false })
    if self.step == 1 then self:drawNameStep(mx, my) else self:drawTrainingStep(mx, my) end
    self:drawHints()

    -- Focus: the name field always shows its ring while it has the caret
    local cur = self.focus:current()
    if self.step == 1 and cur == self.field then
        Theme.focusRing(self.field, 14)
    else
        self.focus:draw()
    end

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function OnboardingState:itemAt(x, y)
    local mx, my = Theme.toDesign(x, y)
    for _, it in ipairs(self.focus.items) do
        if Theme.hit(it, mx, my) then return it end
    end
end

function OnboardingState:mousemoved(x, y, dx, dy)
    if dx == 0 and dy == 0 then return end -- synthetic move: keep the keyboard focus
    local it = self:itemAt(x, y)
    self.hoverTick(it and it.id ~= "name" and it.id or nil)
end

function OnboardingState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local it = self:itemAt(x, y)
    if not it then return end
    self.focus:setById(it.id)
    if it.id == "name" then return end
    if it.id == "ropes" or it.id == "skip" then
        if self.choice ~= it.id then Sfx.play("select") end
        self.choice = it.id
        return
    end
    it.activate()
end

function OnboardingState:keypressed(key)
    if key == "escape" then
        if self.step == 2 then Sfx.play("back"); self:setStep(1) else self:goBack() end
        return
    end
    if self.step == 1 and key == "backspace" then
        if #self.nameText > 0 then self.nameText = self.nameText:sub(1, -2) end
        self.error = nil
        self.focus:setById("name")
        return
    end
    -- In the name field, Left/Right would be expected to move a caret;
    -- the caret always sits at the end, so only Up/Down/Tab leave it.
    local cur = self.focus:current()
    if self.step == 1 and cur == self.field and (key == "left" or key == "right") then return end
    if self.focus:keypressed(key) then
        cur = self.focus:current()
        if self.step == 2 and cur and (cur.id == "ropes" or cur.id == "skip") then self.choice = cur.id end
    end
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

function OnboardingState:rollName()
    Sfx.play("select")
    self.nameText = self:suggestName()
    self.error = nil
end

function OnboardingState:submitName()
    local name = trim(self.nameText)
    if name == "" then
        Sfx.play("error")
        self.error = "Your commander needs a name."
        self.focus:setById("name")
        return false
    end
    self.nameText = name
    local fresh = self.opts.profile
    if fresh and not self.written then
        fresh.playerName = name
        fresh.timestamp = os.time()
        if not Save.startProfile(self.slot, fresh) then
            Sfx.play("error")
            self.error = "This campaign could not be saved."
            return false
        end
        self.written = true
    else
        Save.setPlayerName(name)
    end
    Sfx.play("click")
    self:setStep(2)
    return true
end

function OnboardingState:choose(kind)
    self.choice = kind
    Prefs.set("onboarded", true)
    Prefs.save()
    -- The guided first battle (systems/battle_guide.lua) follows this choice
    local profile = Save.getCurrentProfile()
    if profile then
        profile.guidedBattle = kind == "ropes"
        Save.saveProfile(profile)
    end
    Sfx.play("click")
    if kind == "ropes" then
        -- The manual pops itself when closed; resume() then moves on
        self.afterTutorial = true
        Gamestate.push(require('states.tutorial').new({ back = "Continue" }))
    else
        self:goFactionSelect()
    end
end

function OnboardingState:goFactionSelect()
    Gamestate.switch(require('states.faction_select').new())
end

function OnboardingState:goBack()
    Sfx.play("back")
    Gamestate.switch(require('states.load_game').new())
end

return OnboardingState
