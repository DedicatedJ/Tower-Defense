-- Chronicles: the save slot screen. First screen a new player sees (main.lua
-- switches here when there is no profile) and the target of the main menu's
-- New Game and Load Game. Each slot holds one campaign profile
-- (save/profile_N.json, written by Save.saveProfile). A filled slot continues
-- that campaign, an empty one starts a new chronicle in it (then the
-- onboarding steps: name, training, faction). A filled slot can also be
-- deleted or overwritten with a new campaign; both ask first.
-- Laid out at 1024 x 768 (Theme.designTransform scales it to the window).

local LoadGameState = {}
LoadGameState.__index = LoadGameState

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'
local Error = require 'utils.error'
local Save = require 'systems.save'
local Theme = require 'systems.theme'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'
local FactionArt = require 'data.faction_art'
local Selection = require 'utils.selection'
local json = require 'utils.json'

local CARD_X, CARD_W, CARD_H, CARD_GAP, CARDS_Y = 192, 640, 78, 12, 146
local BODY = Theme.hex("#D6C4A4")

function LoadGameState.new()
    local self = setmetatable({}, LoadGameState)
    self.title = "Choose Your Chronicle"
    self.slots = {}
    self.selected = 1
    self.canGoBack = false
    self.timer = Timer.new()
    self.focus = Focus.new()
    self.hoverTick = Sfx.hoverTracker()
    return self
end

function LoadGameState:init()
    self.background = Theme.image("assets/backgrounds/hub_background.png")
        or Theme.image("sprites/ui/backgrounds/menu.jpg")
end

------------------------------------------------------------------------
-- Data
------------------------------------------------------------------------

-- Reads a profile file without touching the save system's current profile
-- (Save.loadProfile makes the slot it reads the active one).
local function readProfile(slot)
    local path = string.format("save/profile_%d.json", slot)
    if not love.filesystem.getInfo(path) then return nil end
    local content = love.filesystem.read(path)
    if not content then return nil end
    local ok, data = pcall(json.decode, content)
    if ok and type(data) == "table" then return data end
    return nil
end

local function countEntries(t)
    local n = 0
    if type(t) == "table" then
        for _ in pairs(t) do n = n + 1 end
    end
    return n
end

-- Stars over every recorded level result.
local function profileStars(profile)
    local n = 0
    for _, r in pairs(type(profile.levelResults) == "table" and profile.levelResults or {}) do
        n = n + (tonumber(r.stars) or 0)
    end
    return n
end

-- One line describing a profile's campaign: "Radiant Order · Paladin · 2 levels cleared".
local function describe(profile)
    local faction = Selection.resolveFaction(profile.selectedFaction)
    local parts = {}
    local factionTitle, accent
    if faction then
        factionTitle = FactionArt.title(faction)
        accent = Theme.factionColors[faction.id and faction.id:lower() or ""]
        local hero = Selection.resolveHero(faction, profile.selectedHero)
        if hero and hero.name then parts[#parts + 1] = hero.name end
    else
        parts[#parts + 1] = "No faction chosen yet"
    end
    local won = countEntries(profile.completedLevels)
    if won > 0 then
        parts[#parts + 1] = won .. (won == 1 and " level cleared" or " levels cleared")
    elseif faction then
        parts[#parts + 1] = "No battles won yet"
    end
    return factionTitle, accent, table.concat(parts, " · "), won
end

function LoadGameState:refreshSlots()
    self.slots = {}
    self.filledCount = 0
    local defs = Save:getSaveSlots()
    for i, def in ipairs(defs) do
        local profile = readProfile(def.id)
        local slot = { id = def.id, index = i, profile = profile, empty = profile == nil }
        if profile then
            self.filledCount = self.filledCount + 1
            slot.name = tostring(profile.playerName or ("Player" .. def.id))
            slot.factionTitle, slot.accent, slot.detail, slot.cleared = describe(profile)
            slot.stars = profileStars(profile)
            if tonumber(profile.timestamp) then
                slot.date = os.date("%d %b %Y", tonumber(profile.timestamp))
            end
        end
        self.slots[i] = slot
    end
end

-- Selects the active profile's slot, else the first filled slot, else slot 1.
function LoadGameState:defaultSelection()
    -- The save system does not expose its current slot number (the module's
    -- getCurrentSlot reads an instance field), so match the active profile.
    local active = Save.getCurrentProfile()
    if active then
        for i, slot in ipairs(self.slots) do
            local p = slot.profile
            if p and p.playerName == active.playerName and p.timestamp == active.timestamp then
                return i
            end
        end
    end
    for i, slot in ipairs(self.slots) do
        if not slot.empty then return i end
    end
    return 1
end

------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------

function LoadGameState:enter(previous)
    self:refreshSlots()
    self.selected = self:defaultSelection()
    -- There is a menu to go back to when we came from one, or when a profile
    -- exists (the menu works with any profile). At first launch there is not.
    -- (HUMP's placeholder state errors on any field read, hence rawget plus
    -- the metatable check: real states get theirs from setmetatable)
    local fromState = type(previous) == "table" and getmetatable(previous) ~= nil
        and rawget(getmetatable(previous), "__index") ~= nil
        and type(getmetatable(previous).__index) == "table"
    self.canGoBack = fromState or self.filledCount > 0
    self:layout()
    self:syncFocus()
end

-- Back from a confirm dialog: the slots may have changed.
function LoadGameState:resume()
    self:refreshSlots()
    self.selected = math.min(self.selected, #self.slots)
    self:layout()
    self:syncFocus()
end

function LoadGameState:resize()
    self:layout()
end

function LoadGameState:layout()
    self.backRect = { x = 40, y = 30, width = 104, height = 44 }
    for i, slot in ipairs(self.slots) do
        slot.rect = { x = CARD_X, y = CARDS_Y + (i - 1) * (CARD_H + CARD_GAP), width = CARD_W, height = CARD_H }
    end
    local last = self.slots[#self.slots]
    local by = (last and last.rect.y + last.rect.height or 560) + 30
    local sideW, gap = 150, 20
    self.primaryRect = { x = 512 - 160, y = by, width = 320, height = 60 }
    self.deleteRect = { x = self.primaryRect.x - gap - sideW, y = by + 6, width = sideW, height = 48 }
    self.newRect = { x = self.primaryRect.x + self.primaryRect.width + gap, y = by + 6, width = sideW, height = 48 }

    local items = {}
    for i, slot in ipairs(self.slots) do
        local r = slot.rect
        items[#items + 1] = { id = "slot" .. i, x = r.x, y = r.y, width = r.width, height = r.height, radius = 20,
            slotIndex = i, activate = function() self.selected = i; Sfx.play("click"); self:activate() end }
    end
    local sel = self.slots[self.selected]
    local filled = sel and not sel.empty
    items[#items + 1] = { id = "delete", x = self.deleteRect.x, y = self.deleteRect.y, width = sideW, height = 48,
        disabled = not filled, activate = function() self:confirmDelete() end }
    items[#items + 1] = { id = "primary", x = self.primaryRect.x, y = self.primaryRect.y, width = 320, height = 60,
        activate = function() Sfx.play("click"); self:activate() end }
    items[#items + 1] = { id = "new", x = self.newRect.x, y = self.newRect.y, width = sideW, height = 48,
        disabled = not filled, activate = function() self:confirmOverwrite() end }
    if self.canGoBack then
        items[#items + 1] = { id = "back", x = 40, y = 30, width = 104, height = 44,
            activate = function() Sfx.play("back"); self:goBack() end }
    end
    self.focus:setItems(items)
end

-- Put the focus ring on the selected slot card.
function LoadGameState:syncFocus()
    self:layout()
    self.focus:setById("slot" .. self.selected)
end

-- Selected slot changed: Delete / New Campaign follow it.
function LoadGameState:select(i)
    if i == self.selected then return end
    self.selected = i
    local keep = self.focus:current() and self.focus:current().id
    self:layout()
    if keep then self.focus:setById(keep) end
end

function LoadGameState:update(dt)
    self.timer:update(dt)
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

-- Dashed rounded rectangle outline (empty slots).
local function dashedRoundRect(x, y, w, h, r, color, dash, gap)
    dash, gap = dash or 7, gap or 5
    local pts = {}
    local function arc(cx, cy, a0)
        for i = 0, 8 do
            local a = a0 + i * (math.pi / 2) / 8
            pts[#pts + 1] = { cx + math.cos(a) * r, cy + math.sin(a) * r }
        end
    end
    arc(x + w - r, y + r, -math.pi / 2)
    arc(x + w - r, y + h - r, 0)
    arc(x + r, y + h - r, math.pi / 2)
    arc(x + r, y + r, math.pi)
    pts[#pts + 1] = pts[1]

    Theme.setColor(color)
    love.graphics.setLineWidth(1.2)
    local on, left = true, dash
    for i = 1, #pts - 1 do
        local ax, ay = pts[i][1], pts[i][2]
        local bx, by = pts[i + 1][1], pts[i + 1][2]
        local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
        local pos = 0
        while pos < len do
            local step = math.min(left, len - pos)
            if on then
                local t0, t1 = pos / len, (pos + step) / len
                love.graphics.line(ax + (bx - ax) * t0, ay + (by - ay) * t0, ax + (bx - ax) * t1, ay + (by - ay) * t1)
            end
            pos = pos + step
            left = left - step
            if left <= 0 then
                on = not on
                left = on and dash or gap
            end
        end
    end
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Filled five-pointed star (fan of triangles: the shape is concave).
local function star(cx, cy, r, color)
    local pts = {}
    for i = 0, 9 do
        local a = -math.pi / 2 + i * math.pi / 5
        local rr = (i % 2 == 0) and r or r * 0.45
        pts[#pts + 1] = cx + math.cos(a) * rr
        pts[#pts + 1] = cy + math.sin(a) * rr
    end
    Theme.setColor(color)
    for i = 1, 10 do
        local j = i % 10 + 1
        love.graphics.polygon("fill", cx, cy, pts[i * 2 - 1], pts[i * 2], pts[j * 2 - 1], pts[j * 2])
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function LoadGameState:drawFilledCard(slot, selected, hover)
    local r = slot.rect
    local accent = slot.accent or Theme.colors.goldLight
    if selected then
        Theme.shadow(r.x, r.y, r.width, r.height, 20, { alpha = 0.5, spread = 16, offsetY = 10 })
        love.graphics.setColor(accent[1], accent[2], accent[3], 0.16)
        love.graphics.setLineWidth(5)
        love.graphics.rectangle("line", r.x - 2.5, r.y - 2.5, r.width + 5, r.height + 5, 22, 22, 32)
        love.graphics.setLineWidth(1)
    else
        Theme.shadow(r.x, r.y, r.width, r.height, 20, { alpha = 0.3, spread = 12, offsetY = 6 })
    end
    Theme.solid(r.x, r.y, r.width, r.height, 20,
        hover and not selected and { 40 / 255, 30 / 255, 21 / 255, 0.88 } or { 30 / 255, 22 / 255, 16 / 255, 0.84 })
    if selected then
        Theme.outline(r.x, r.y, r.width, r.height, 20, accent, 1.5)
    else
        Theme.outline(r.x, r.y, r.width, r.height, 20, { 0.83, 0.67, 0.31, hover and 0.6 or 0.3 }, 1)
    end

    local cy = r.y + r.height / 2
    Theme.seal(r.x + 46, cy, 23, Theme.roman(slot.id), Theme.font("caps", 15))

    -- Name, then faction · hero · level
    local tx = r.x + 88
    local nameFont = Theme.capsFontFor(slot.name, 18)
    Theme.setColor(Theme.colors.textBright)
    Theme.printTracked(slot.name:upper(), tx, r.y + 14, nameFont, 1.4, "left")

    local lineY = r.y + 43
    local x = tx
    if slot.factionTitle then
        local capsFont = Theme.font("capsSemi", 12)
        Theme.setColor(accent)
        x = x + Theme.printTracked(slot.factionTitle:upper(), x, lineY + 3, capsFont, 1.6, "left")
        Theme.setColor(Theme.colors.gold, 0.8)
        x = x + Theme.print("  ·  ", x, lineY, Theme.font("body", 16), "left")
    end
    Theme.setColor(BODY)
    Theme.print(slot.detail, x, lineY, Theme.font("italic", 16), "left")

    -- Stars and saved date on the right
    local rx = r.x + r.width - 28
    if slot.date then
        Theme.setColor(Theme.colors.textMuted, 0.8)
        Theme.printTracked("LAST SAVED", rx, r.y + 20, Theme.font("caps", 10), 2, "right")
        Theme.setColor(Theme.colors.text)
        Theme.print(slot.date, rx, r.y + 38, Theme.font("medium", 16), "right")
        rx = rx - 118
    end
    if slot.cleared and slot.cleared > 0 then
        Theme.setColor(Theme.colors.textMuted, 0.8)
        Theme.printTracked("STARS", rx, r.y + 20, Theme.font("caps", 10), 2, "right")
        local numFont = Theme.font("caps", 16)
        local num = tostring(slot.stars or 0)
        Theme.setColor(Theme.colors.text)
        Theme.print(num, rx, r.y + 37, numFont, "right")
        star(rx - numFont:getWidth(num) - 13, r.y + 47, 8, Theme.hex("#D9B158"))
    end
end

function LoadGameState:drawEmptyCard(slot, selected, hover)
    local r = slot.rect
    local gold = Theme.colors.goldLight
    if selected then
        love.graphics.setColor(gold[1], gold[2], gold[3], 0.12)
        love.graphics.setLineWidth(5)
        love.graphics.rectangle("line", r.x - 2.5, r.y - 2.5, r.width + 5, r.height + 5, 22, 22, 32)
        love.graphics.setLineWidth(1)
    end
    Theme.solid(r.x, r.y, r.width, r.height, 20,
        { 20 / 255, 14 / 255, 10 / 255, (selected or hover) and 0.62 or 0.46 })
    if selected then
        Theme.outline(r.x, r.y, r.width, r.height, 20, { 0.94, 0.82, 0.48, 0.85 }, 1.5)
    else
        dashedRoundRect(r.x + 0.5, r.y + 0.5, r.width - 1, r.height - 1, 20,
            { 0.94, 0.82, 0.48, hover and 0.7 or 0.42 })
    end

    -- Ghost seal: dashed ring with the slot numeral
    local cx, cy = r.x + 46, r.y + r.height / 2
    local a = (selected or hover) and 0.85 or 0.55
    love.graphics.setColor(0.94, 0.82, 0.48, a * 0.6)
    love.graphics.setLineWidth(1.2)
    for i = 0, 15 do
        local a0 = i * math.pi / 8
        love.graphics.arc("line", "open", cx, cy, 22, a0, a0 + math.pi / 14, 6)
    end
    love.graphics.setLineWidth(1)
    local numFont = Theme.font("caps", 15)
    Theme.setColor(Theme.colors.goldLight, a)
    Theme.print(Theme.roman(slot.id), cx, cy - numFont:getHeight() / 2, numFont, "center")

    local tx = r.x + 88
    Theme.setColor(Theme.colors.textMuted, (selected or hover) and 1 or 0.85)
    Theme.printTracked("EMPTY SLOT", tx, r.y + 17, Theme.font("caps", 15), 2, "left")
    Theme.setColor(BODY, (selected or hover) and 1 or 0.75)
    Theme.print("Begin a new chronicle", tx, r.y + 41, Theme.font("italic", 16), "left")

    -- "+" mark on the right
    local px, py = r.x + r.width - 46, r.y + r.height / 2
    Theme.setColor(Theme.colors.goldLight, a)
    love.graphics.setLineWidth(1.6)
    love.graphics.line(px - 7, py, px + 7, py)
    love.graphics.line(px, py - 7, px, py + 7)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

function LoadGameState:primaryLabel()
    local slot = self.slots[self.selected]
    if not slot then return "Begin Chronicle", nil end
    if slot.empty then
        return "Begin Chronicle", "In slot " .. Theme.roman(slot.id)
    end
    return "Continue", slot.name .. " · Slot " .. Theme.roman(slot.id)
end

function LoadGameState:draw()
    Theme.background(self.background, {
        stops = { { 0.055, 0.04, 0.03, 0.62 }, { 0.055, 0.04, 0.03, 0.86 } },
    })

    Theme.pushDesign()
    local mx, my = Theme.toDesign(love.mouse.getPosition())

    if self.canGoBack then
        Theme.backButton(self.backRect, "Menu", Theme.hit(self.backRect, mx, my))
    end

    Theme.header(512, "Chronicles", self.title)
    local intro = self.filledCount > 0
        and "Pick up a campaign where you left it, or begin a new one in an empty slot."
        or "No chronicle has been written yet. Choose a slot and begin your campaign."
    Theme.setColor(BODY)
    Theme.print(intro, 512, 112, Theme.font("italic", 17), "center")

    for i, slot in ipairs(self.slots) do
        local hover = Theme.hit(slot.rect, mx, my)
        if slot.empty then
            self:drawEmptyCard(slot, i == self.selected, hover)
        else
            self:drawFilledCard(slot, i == self.selected, hover)
        end
    end

    local label, sub = self:primaryLabel()
    Theme.giltButton(self.primaryRect, label, { hover = Theme.hit(self.primaryRect, mx, my), size = 16, sub = sub })
    local slot = self.slots[self.selected]
    local filled = slot and not slot.empty
    Theme.ghostButton(self.deleteRect, "Delete", { size = 13, disabled = not filled,
        hover = filled and Theme.hit(self.deleteRect, mx, my), textColor = Theme.colors.danger })
    Theme.ghostButton(self.newRect, "New Campaign", { size = 13, disabled = not filled,
        hover = filled and Theme.hit(self.newRect, mx, my) })

    self.focus:draw()

    -- Key hints
    local f = Theme.font("italic", 15)
    local parts = { { "UP / DOWN", "choose" }, { "ENTER", "confirms" } }
    if self.canGoBack then parts[#parts + 1] = { "ESC", "menu" } end
    local total = 0
    for _, part in ipairs(parts) do
        part.kw = Theme.font("caps", 10):getWidth(part[1]) + 10
        total = total + part.kw + 6 + f:getWidth(part[2]) + 18
    end
    local hx = 512 - (total - 18) / 2
    local hy = self.primaryRect.y + self.primaryRect.height + 16
    for _, part in ipairs(parts) do
        Theme.keycap(part[1], hx, hy + 1)
        Theme.setColor(Theme.colors.textMuted, 0.85)
        Theme.print(part[2], hx + part.kw + 6, hy, f)
        hx = hx + part.kw + 6 + f:getWidth(part[2]) + 18
    end

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function LoadGameState:itemAt(x, y)
    local mx, my = Theme.toDesign(x, y)
    if self.canGoBack and Theme.hit(self.backRect, mx, my) then return "back" end
    for i, slot in ipairs(self.slots) do
        if Theme.hit(slot.rect, mx, my) then return "slot" .. i, i end
    end
    if Theme.hit(self.primaryRect, mx, my) then return "primary" end
    local slot = self.slots[self.selected]
    if slot and not slot.empty then
        if Theme.hit(self.deleteRect, mx, my) then return "delete" end
        if Theme.hit(self.newRect, mx, my) then return "new" end
    end
end

function LoadGameState:mousemoved(x, y, dx, dy)
    if dx == 0 and dy == 0 then return end -- synthetic move: keep the keyboard focus
    local id = self:itemAt(x, y)
    self.hoverTick(id)
    if id then self.focus:hover(id) end
end

function LoadGameState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local id, index = self:itemAt(x, y)
    if not id then return end
    if id == "back" then
        Sfx.play("back")
        self:goBack()
    elseif index then
        if self.selected == index then
            -- Second click on the chosen slot opens it
            Sfx.play("click")
            self:activate()
        else
            Sfx.play("select")
            self:select(index)
        end
    elseif id == "primary" then
        Sfx.play("click")
        self:activate()
    elseif id == "delete" then
        self:confirmDelete()
    elseif id == "new" then
        self:confirmOverwrite()
    end
end

function LoadGameState:keypressed(key)
    if key == "escape" then
        if self.canGoBack then
            Sfx.play("back")
            self:goBack()
        end
        return
    end
    if key == "delete" then
        self:confirmDelete()
        return
    end
    if self.focus:keypressed(key) then
        local cur = self.focus:current()
        if cur and cur.slotIndex then self:select(cur.slotIndex) end
    end
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

function LoadGameState:goBack()
    -- This screen is switched to (not pushed), so there is nothing to pop
    Gamestate.switch(require('states.menu').new())
end

function LoadGameState:activate()
    local slot = self.slots[self.selected]
    if not slot then return end
    if slot.empty then
        self:createNewGame(slot.id)
    else
        self:loadProfile(slot.id)
    end
end

-- "Aldric of the Radiant Order", or just the name before a faction is chosen.
local function whoIs(slot)
    if slot.factionTitle then
        return slot.name .. " of the " .. slot.factionTitle
    end
    return slot.name
end

-- What the slot's campaign would lose (facts for the confirm dialog).
function LoadGameState:lossFacts(slot)
    local cleared, stars = slot.cleared or 0, slot.stars or 0
    local facts = {}
    if cleared > 0 then
        facts[#facts + 1] = { kind = "loss", text = cleared .. (cleared == 1 and " level cleared" or " levels cleared")
            .. " and " .. stars .. (stars == 1 and " star" or " stars") .. " will be lost" }
    else
        facts[#facts + 1] = { kind = "loss", text = "No battles won yet, so no stars are lost" }
    end
    if slot.date then
        facts[#facts + 1] = { kind = "info", text = "Last saved " .. slot.date }
    end
    return facts
end

function LoadGameState:confirmDelete()
    local slot = self.slots[self.selected]
    if not slot or slot.empty then Sfx.play("error"); return end
    local numeral = Theme.roman(slot.id)
    Gamestate.push(require('states.confirm').new({
        eyebrow = "Slot " .. numeral,
        title = "Delete this campaign?",
        body = "Slot " .. numeral .. " holds " .. whoIs(slot) .. ". This cannot be undone.",
        facts = self:lossFacts(slot),
        safe = "Keep Campaign", risky = "Delete",
        escHint = "keeps it",
        onConfirm = function()
            Save.deleteProfile(slot.id)
            self:refreshSlots()
            self:layout()
            self:syncFocus()
        end,
    }))
end

-- Empty slots other than the given one, as "Slots III and IV are empty".
function LoadGameState:emptySlotsFact(exceptId)
    local names = {}
    for _, s in ipairs(self.slots) do
        if s.empty and s.id ~= exceptId then names[#names + 1] = Theme.roman(s.id) end
    end
    if #names == 0 then return nil end
    if #names == 1 then return "Slot " .. names[1] .. " is empty" end
    return "Slots " .. table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names] .. " are empty"
end

function LoadGameState:confirmOverwrite()
    local slot = self.slots[self.selected]
    if not slot or slot.empty then Sfx.play("error"); return end
    local numeral = Theme.roman(slot.id)
    local facts = self:lossFacts(slot)
    local empty = self:emptySlotsFact(slot.id)
    if empty then facts[#facts] = { kind = "info", text = empty } end
    Gamestate.push(require('states.confirm').new({
        eyebrow = "Slot " .. numeral,
        title = "Overwrite this campaign?",
        body = "Slot " .. numeral .. " holds " .. whoIs(slot) .. ". This cannot be undone.",
        facts = facts,
        safe = "Pick Another Slot", risky = "Overwrite",
        escHint = "goes back",
        onConfirm = function() self:createNewGame(slot.id) end,
    }))
end

-- Makes the slot's profile the active one and resumes its campaign the same
-- way the main menu's Continue does: hub when faction and hero are chosen,
-- faction select otherwise.
function LoadGameState:loadProfile(slotId)
    Save.setCurrentSlot(slotId)
    local profile = Save.loadProfile(slotId)
    if not profile then
        Error.handle(Error.TYPES.LOAD, "PROFILE_LOAD_FAILED", slotId)
        self:refreshSlots()
        self:layout()
        return
    end

    if profile.selectedFaction and profile.selectedHero then
        local hubState = require('states.hub').new()
        hubState:setup(profile.selectedFaction, profile.selectedHero)
        Gamestate.switch(hubState)
    else
        Gamestate.switch(require('states.faction_select').new())
    end
end

-- Writes a fresh profile into the slot (replacing any old one) and starts
-- the onboarding steps: commander name, training offer, then faction select.
function LoadGameState:createNewGame(slotId)
    local profile = {
        playerName = "Player" .. slotId,
        selectedFaction = nil, -- Will be chosen in faction select
        selectedHero = nil,    -- Will be chosen in hero select
        currentLevel = 1,
        completedLevels = {},
        levelResults = {},
        towerUpgrades = {},
        resources = 200,
        timestamp = os.time()
    }

    Save.saveProfile(profile, slotId)
    Save.setCurrentSlot(slotId)
    -- Make the new profile the active one, so the next screens write into
    -- it rather than into whichever profile was loaded before
    Save.loadProfile(slotId)

    Gamestate.switch(require('states.onboarding').new({ slot = slotId }))
end

return LoadGameState
