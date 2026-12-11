-- How to Play: a parchment "field manual" scroll over the dimmed main menu.
-- Pushed from the menu (Gamestate.push), so closing pops back to it.
-- Laid out at 1024 x 768 (Theme.designTransform scales it to the window).

local TutorialState = {}
TutorialState.__index = TutorialState

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'
local Theme = require 'systems.theme'
local FactionArt = require 'data.faction_art'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'
local Input = require 'systems.input'

-- Paper sheet between two scroll rolls (design pixels)
local SHEET = { x = 172, y = 100, width = 680, height = 560 }
local BODY_W = 540
local ILLO_Y, ILLO_H = 222, 150 -- illustration band

local INK_TITLE = Theme.hex("#5A3A10")
local INK_BODY = Theme.hex("#3A2A18")

-- Darker faction accents that read on parchment
local FACTION_INK = {
    radiant = Theme.hex("#F4D98A"),
    shadow = Theme.hex("#C2B4FF"),
    twilight = Theme.hex("#F4B0EC"),
}

-- opts.back: label of the back pill ("Menu" by default; onboarding passes
-- "Continue" since closing moves on to faction select)
function TutorialState.new(opts)
    local self = setmetatable({}, TutorialState)
    self.backLabel = (opts and opts.back) or "Menu"

    self.title = "How to Play"
    self.currentPage = 1
    -- Content follows the game as it plays today: towers are bought in the
    -- Armory, waves are called by the player, ranks are unlocked in the
    -- Workshop for crowns and raised in battle for gold.
    self.pages = {
        {
            title = "Welcome to Tower Defense",
            content = "This field manual covers the basics of defending your realm. Use the arrow keys or the buttons below to turn the pages.",
            illustration = "welcome",
        },
        {
            title = "Select Your Faction",
            content = "Each faction raises its own towers. Choose the one that fits your playstyle: Radiant, Shadow or Twilight.",
            illustration = "factions",
        },
        {
            title = "Choose Your Hero",
            content = "Every faction has two heroes. Your champion fights beside the towers: press H or click it to move it, and cast its three abilities with Q, W and E. Standing on the road, it holds foes back but takes their blows; if it falls, it returns to the keep. Battles give it experience and levels.",
            illustration = "heroes",
        },
        {
            title = "Building Towers",
            content = "Towers are bought in the Armory panel on the right. Pick one with a click or keys 1-6, then click open ground to raise it. Right-click or Esc cancels placement.",
            illustration = "towers",
        },
        {
            title = "Enemy Waves",
            content = "Enemies come in waves, and each wave is harder than the last. Press " .. Input.label("callWave") .. " or Call Wave when you are ready for the next one. Orcs shrug off arrows, necromancers raise the dead, and dragons fly straight at the keep along a marked line. Survive every wave to win.",
            illustration = "waves",
        },
        {
            title = "Gold and Lives",
            content = "Defeat enemies and clear waves to earn gold, and spend it on towers and upgrades. Every enemy that reaches the end of the road costs lives; lose them all and the battle is lost.",
            illustration = "resources",
        },
        {
            title = "Between Battles",
            content = "Battles pay crowns. In the War Camp, spend them in the Shop or unlock tower ranks in Tower Upgrades. In battle, click a tower, then Upgrade (" .. Input.label("upgrade") .. ") or Sell it.",
            illustration = "camp",
        },
        {
            title = "Battle Controls",
            content = Input.label("pause") .. " pauses the battle at any time. " .. Input.label("keyHelp")
                .. " shows every key, and Settings > Controls changes them.",
            illustration = "controls",
        },
        {
            title = "Ready to Play!",
            content = "You're now ready to defend your territory! Good luck and have fun!",
            illustration = "ready",
        },
    }

    self.previousState = nil
    self.timer = Timer.new()
    self.focus = Focus.new()
    self.hoverTick = Sfx.hoverTracker()
    self:layout()
    return self
end

function TutorialState:init()
    self:loadImages()
end

-- Optional painted illustrations (sprites/ui/tutorial/tutorial_N.png); when
-- one exists it replaces the drawn illustration for that page.
function TutorialState:loadImages()
    for i, page in ipairs(self.pages) do
        page.image = Theme.image("sprites/ui/tutorial/tutorial_" .. i .. ".png")
    end
end

function TutorialState:layout()
    local cx = SHEET.x + SHEET.width / 2
    local by = SHEET.y + 440
    local backW = Theme.trackedWidth(self.backLabel:upper(), Theme.font("capsSemi", 12), 1) + 36 + 20
    self.backRect = { x = 40, y = 30, width = math.max(104, math.ceil(backW)), height = 44 }
    self.prevRect = { x = cx - 170, y = by, width = 150, height = 44 }
    self.nextRect = { x = cx + 20, y = by, width = 150, height = 44 }

    -- Page dots (clickable)
    self.dots = {}
    local n = #self.pages
    local gap = 22
    local x0 = cx - (n - 1) * gap / 2
    for i = 1, n do
        self.dots[i] = { x = x0 + (i - 1) * gap - 9, y = SHEET.y + 404, width = 18, height = 18, cx = x0 + (i - 1) * gap }
    end

    local font = Theme.font("italic", 19)
    for _, page in ipairs(self.pages) do
        page.lines = Theme.wrap(page.content, font, BODY_W)
    end
    self:refreshFocus()
end

-- Focus: Next (Close on the last page), Previous, Back. Left / Right
-- always turn pages; Up / Down / Tab move the ring; Enter presses it.
function TutorialState:refreshFocus()
    local function item(id, r, fn, disabled)
        return { id = id, x = r.x, y = r.y, width = r.width, height = r.height, activate = fn, disabled = disabled }
    end
    self.focus:setItems({
        item("next", self.nextRect, function() self:nextPage() end),
        item("prev", self.prevRect, function() self:prevPage() end, self.currentPage == 1),
        item("back", self.backRect, function() self:close() end),
    })
end

function TutorialState:enter(previous)
    self.previousState = previous
    self.currentPage = 1
    self.towers = nil
    self:refreshFocus()
    self.focus:setById("next")
    Sfx.play("select")
end

function TutorialState:update(dt)
    self.timer:update(dt)
end

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

-- Current profile's faction id, else radiant (used to pick which towers
-- and sigil the pictures show).
local function profileFaction()
    local ok, profile = pcall(function() return require('systems.save').getCurrentProfile() end)
    local f = ok and profile and profile.selectedFaction
    if type(f) == "table" then f = f.id end
    f = type(f) == "string" and f:lower() or nil
    if f and FactionArt.factions[f] then return f end
    return "radiant"
end

function TutorialState:towerList()
    if self.towers then return self.towers end
    self.towers = {}
    local ok, set = pcall(function()
        return require('states.game').towersFor(profileFaction())
    end)
    if ok and set then
        for id, data in pairs(set) do
            table.insert(self.towers, { id = id, data = data })
        end
        table.sort(self.towers, function(a, b)
            if a.data.cost ~= b.data.cost then return a.data.cost < b.data.cost end
            return a.id < b.id
        end)
    end
    return self.towers
end

-- Small key cap: rounded outline with a caps label. Returns its width.
local function drawKey(label, x, cy, align)
    local font = Theme.font("caps", 13)
    local w = math.max(34, Theme.trackedWidth(label, font, 1) + 22)
    if align == "right" then x = x - w end
    Theme.shadow(x, cy - 15, w, 30, 7, { alpha = 0.18, spread = 4, offsetY = 2 })
    Theme.fill(x, cy - 15, w, 30, 7, { Theme.hex("#FFF8E6"), Theme.hex("#EADBB6"), Theme.hex("#D2BC8C") })
    Theme.outline(x, cy - 15, w, 30, 7, { 0.42, 0.31, 0.2, 0.7 }, 1)
    Theme.setColor(Theme.colors.ink)
    Theme.printTracked(label, x + w / 2, cy - font:getHeight() / 2 - 1, font, 1, "center")
    love.graphics.setColor(1, 1, 1, 1)
    return w
end

local function drawTowerOrb(t, cx, cy, radius)
    Theme.orb(cx, cy, radius)
    local Tower = require("systems.tower")
    if not Tower.drawIcon(t.id, cx - radius + 2, cy - radius - 2, radius * 2 - 4, radius * 2) then
        Theme.diamond(cx, cy, radius * 0.3, Theme.colors.goldDeep)
    end
end

local function caption(text, cx, y, color)
    Theme.setColor(color or Theme.colors.inkMuted)
    Theme.printTracked(text:upper(), cx, y, Theme.font("capsSemi", 11), 1.6, "center")
end

------------------------------------------------------------------------
-- Illustrations (cx = page center, top/h = illustration band)
------------------------------------------------------------------------

local Illustrations = {}

function Illustrations.welcome(self, cx, top, h)
    local cy = top + h / 2 - 6
    Theme.divider(cx, cy, 190, Theme.colors.goldDeep)
    local towers = self:towerList()
    if towers[1] then
        drawTowerOrb(towers[1], cx, cy, 46)
    else
        Theme.orb(cx, cy, 46)
    end
    Theme.coin(cx - 120, cy, 14)
    Theme.heart(cx + 120, cy + 1, 28)
end

function Illustrations.factions(self, cx, top, h)
    local gap = 170
    for i, id in ipairs(FactionArt.order) do
        local x = cx + (i - 2) * gap
        local art = FactionArt.factions[id]
        Theme.shield(x, top + 58, 72, art.sigil, FACTION_INK[id])
        caption(art.title, x, top + 112)
    end
end

function Illustrations.heroes(self, cx, top, h)
    local heroes = {
        { id = "galahad", faction = "radiant" },
        { id = "malachi", faction = "shadow" },
        { id = "lyra", faction = "twilight" },
    }
    local pw, ph, gap = 86, 112, 176
    for i, hero in ipairs(heroes) do
        local x = cx + (i - 2) * gap - pw / 2
        local y = top + 4
        local pts = Theme.archPoints(x, y, pw, ph, 10)
        Theme.shadow(x, y, pw, ph, 12, { alpha = 0.3, spread = 8, offsetY = 5 })
        Theme.withMask(function() love.graphics.polygon("fill", pts) end, function()
            love.graphics.setColor(0.2, 0.14, 0.08, 1)
            love.graphics.rectangle("fill", x, y, pw, ph)
            local img = Theme.image(FactionArt.portrait(hero.id))
            if img then
                Theme.drawCover(img, x, y, pw, ph, 0.5, 0.12)
            else
                Theme.shield(x + pw / 2, y + ph / 2, 44, FactionArt.factions[hero.faction].sigil)
            end
        end)
        Theme.setColor(Theme.colors.goldDeep)
        love.graphics.setLineWidth(1.5)
        love.graphics.polygon("line", pts)
        love.graphics.setLineWidth(1)
        caption(FactionArt.factions[hero.faction].title, x + pw / 2, top + ph + 14)
    end
end

function Illustrations.towers(self, cx, top, h)
    local towers = self:towerList()
    local n = math.min(#towers, 4)
    if n == 0 then return end
    local gap = 130
    local costFont = Theme.font("medium", 16)
    for i = 1, n do
        local t = towers[i]
        local x = cx + (i - (n + 1) / 2) * gap
        drawTowerOrb(t, x, top + 44, 36)
        drawKey(tostring(i), x + 24, top + 14)
        local name = (t.data.name or t.id):gsub("%s+Tower$", "")
        caption(name, x, top + 92, Theme.colors.ink)
        local costText = tostring(t.data.cost or 0)
        local w = 18 + costFont:getWidth(costText)
        Theme.coin(x - w / 2 + 7, top + 124, 7)
        Theme.setColor(Theme.colors.inkMuted)
        Theme.print(costText, x - w / 2 + 18, top + 124 - costFont:getHeight() / 2 - 1, costFont)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function Illustrations.waves(self, cx, top, h)
    local cy = top + 52
    local sizes = { 18, 23, 28, 34 }
    local sealGap, keyGap = 18, 34
    local callKey = Input.label("callWave"):upper()
    local keyW = Theme.trackedWidth(callKey, Theme.font("caps", 13), 1) + 22
    local total = (#sizes - 1) * sealGap + keyGap + keyW
    for _, r in ipairs(sizes) do total = total + r * 2 end
    local x = cx - total / 2
    for i, r in ipairs(sizes) do
        Theme.seal(x + r, cy, r, Theme.roman(i), Theme.font("caps", math.floor(10 + r * 0.25)))
        x = x + r * 2
        if i < #sizes then
            Theme.diamond(x + sealGap / 2, cy, 3, Theme.colors.goldDeep)
            x = x + sealGap
        end
    end
    -- The "Space" key calls the next wave
    drawKey(callKey, x + keyGap, cy)
    caption("Call the next wave", cx, top + 118)
    love.graphics.setColor(1, 1, 1, 1)
end

function Illustrations.resources(self, cx, top, h)
    local cy = top + 54
    local numFont = Theme.font("caps", 30)
    -- Gold
    Theme.coin(cx - 150, cy, 24)
    Theme.setColor(Theme.colors.ink)
    Theme.print("200", cx - 114, cy - numFont:getHeight() / 2 - 2, numFont)
    caption("Starting gold", cx - 112, top + 110)
    -- Lives
    Theme.heart(cx + 66, cy + 2, 44)
    Theme.setColor(Theme.colors.ink)
    Theme.print("20", cx + 102, cy - numFont:getHeight() / 2 - 2, numFont)
    caption("Lives", cx + 100, top + 110)
    love.graphics.setColor(1, 1, 1, 1)
end

function Illustrations.camp(self, cx, top, h)
    -- A miniature of the War Camp actions, framed like a picture
    local fw, fh = 330, 122
    local fx, fy = cx - fw / 2, top + 6
    Theme.glass(fx, fy, fw, fh, 14, { fill = { 30 / 255, 22 / 255, 16 / 255, 0.92 } })
    Theme.setColor(Theme.colors.gold)
    Theme.printTracked("WAR CAMP", cx, fy + 12, Theme.font("caps", 10), 2.6, "center")
    Theme.giltButton({ x = fx + 24, y = fy + 34, width = fw - 48, height = 36 }, "March to Battle", { size = 12 })
    local half = (fw - 48 - 12) / 2
    Theme.ghostButton({ x = fx + 24, y = fy + 78, width = half, height = 30 }, "Tower Upgrades", { size = 10 })
    Theme.ghostButton({ x = fx + 36 + half, y = fy + 78, width = half, height = 30 }, "Shop", { size = 10 })
end

local CONTROL_ROWS = {
    { keys = { "@callWave" }, text = "Call the next wave" },
    { keys = { "1-6" }, text = "Pick a tower from the Armory" },
    { keys = { "CLICK" }, text = "Build on open ground" },
    { keys = { "RIGHT-CLICK", "ESC" }, text = "Cancel placement" },
}

function Illustrations.controls(self, cx, top, h)
    local font = Theme.font("italic", 19)
    local keyRight = cx - 12
    for i, row in ipairs(CONTROL_ROWS) do
        local cy = top + 10 + (i - 1) * 38
        local x = keyRight
        for k = #row.keys, 1, -1 do
            local label = row.keys[k]
            if label:sub(1, 1) == "@" then label = Input.label(label:sub(2)):upper() end
            local w = drawKey(label, x, cy, "right")
            x = x - w
            if k > 1 then
                Theme.setColor(Theme.colors.inkMuted)
                Theme.print("or", x - 6, cy - font:getHeight() / 2 - 1, Theme.font("italic", 15), "right")
                x = x - 6 - Theme.font("italic", 15):getWidth("or") - 6
            end
        end
        Theme.setColor(INK_BODY)
        Theme.print(row.text, cx + 12, cy - font:getHeight() / 2 - 1, font)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function Illustrations.ready(self, cx, top, h)
    local id = profileFaction()
    local art = FactionArt.factions[id]
    -- Rule on each side of the shield (the shield is see-through)
    Theme.setColor(Theme.colors.goldDeep)
    love.graphics.line(cx - 200, top + 60, cx - 64, top + 60)
    love.graphics.line(cx + 64, top + 60, cx + 200, top + 60)
    Theme.diamond(cx - 204, top + 60, 4, Theme.colors.goldDeep)
    Theme.diamond(cx + 204, top + 60, 4, Theme.colors.goldDeep)
    Theme.shield(cx, top + 58, 84, art.sigil, FACTION_INK[id])
    caption(art.title, cx, top + 118)
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

function TutorialState:drawSheet()
    local s = SHEET
    local cx = s.x + s.width / 2
    Theme.shadow(s.x, s.y, s.width, s.height, 4, { alpha = 0.5, spread = 18, offsetY = 12 })
    Theme.fill(s.x, s.y, s.width, s.height, 4, Theme.stops.parchment, {
        mode = "radial", center = { 0.5, 0.45 },
        edgeColor = { 0.47, 0.31, 0.12, 0.35 }, edgeSize = 22,
    })
    Theme.fill(s.x, s.y, 24, s.height, 0, { { 0.4, 0.27, 0.1, 0.18 }, { 0.4, 0.27, 0.1, 0 } }, { mode = "horizontal" })
    Theme.fill(s.x + s.width - 24, s.y, 24, s.height, 0, { { 0.4, 0.27, 0.1, 0 }, { 0.4, 0.27, 0.1, 0.18 } }, { mode = "horizontal" })
    Theme.scrollRoll(cx, s.y, s.width + 90)
    Theme.scrollRoll(cx, s.y + s.height, s.width + 90)
end

function TutorialState:draw()
    if self.previousState and self.previousState.draw then
        self.previousState:draw()
    end
    local W, H = love.graphics.getDimensions()
    love.graphics.setColor(0.06, 0.04, 0.03, 0.74)
    love.graphics.rectangle("fill", 0, 0, W, H)

    local mx, my = Theme.toDesign(love.mouse.getPosition())
    Theme.pushDesign()

    Theme.backButton(self.backRect, self.backLabel, Theme.hit(self.backRect, mx, my))
    self:drawSheet()

    local page = self.pages[self.currentPage]
    local n = #self.pages
    local cx = SHEET.x + SHEET.width / 2
    local top = SHEET.y

    -- Eyebrow, title, divider
    Theme.setColor(Theme.colors.inkMuted)
    Theme.printTracked(("Field Manual  ·  Page " .. self.currentPage .. " of " .. n):upper(),
        cx, top + 36, Theme.font("caps", 12), 3, "center")
    local titleFont = Theme.font("caps", 28)
    local title = page.title:upper()
    local tracking = 2
    if Theme.trackedWidth(title, titleFont, tracking) > SHEET.width - 100 then tracking = 0.5 end
    Theme.setColor(INK_TITLE)
    Theme.printTracked(title, cx, top + 54, titleFont, tracking, "center")
    Theme.divider(cx, top + 106, 120, Theme.colors.goldDeep)

    -- Illustration
    if page.image then
        local iw = 360
        Theme.withMask(function()
            love.graphics.rectangle("fill", cx - iw / 2, ILLO_Y, iw, ILLO_H, 12, 12, 24)
        end, function()
            Theme.drawCover(page.image, cx - iw / 2, ILLO_Y, iw, ILLO_H)
        end)
        Theme.outline(cx - iw / 2, ILLO_Y, iw, ILLO_H, 12, { 0.48, 0.34, 0.09, 0.6 }, 1)
    elseif page.illustration and Illustrations[page.illustration] then
        Illustrations[page.illustration](self, cx, ILLO_Y, ILLO_H)
    end

    -- Body
    local bodyFont = Theme.font("italic", 19)
    local lh = 25
    local bodyTop = ILLO_Y + ILLO_H + 14
    if page.illustration == "controls" then bodyTop = ILLO_Y + 4 * 38 + 6 end
    Theme.setColor(INK_BODY)
    for i, line in ipairs(page.lines) do
        Theme.print(line, cx, bodyTop + (i - 1) * lh, bodyFont, "center")
    end

    -- Page dots
    for i, d in ipairs(self.dots) do
        local dcy = d.y + d.height / 2
        if i == self.currentPage then
            Theme.diamond(d.cx, dcy, 6, Theme.colors.goldDeep)
        else
            local hover = Theme.hit(d, mx, my)
            Theme.diamond(d.cx, dcy, 3.5, { 0.42, 0.31, 0.2, hover and 0.9 or 0.45 })
        end
    end

    -- Prev / Next (Close on the last page)
    local first, last = self.currentPage == 1, self.currentPage == n
    Theme.ghostButton(self.prevRect, "Previous", {
        onLight = true, size = 14, disabled = first,
        hover = not first and Theme.hit(self.prevRect, mx, my),
    })
    Theme.giltButton(self.nextRect, last and "Close" or "Next", {
        size = 15, hover = Theme.hit(self.nextRect, mx, my),
    })

    self.focus:draw()

    -- Hint under the scroll
    Theme.setColor(Theme.colors.textMuted)
    Theme.print("Left / Right turn pages   ·   Esc closes the manual",
        Theme.DESIGN_W / 2, 712, Theme.font("italic", 15), "center")

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function TutorialState:goToPage(i)
    i = math.max(1, math.min(#self.pages, i))
    if i ~= self.currentPage then
        self.currentPage = i
        Sfx.play("click")
        self:refreshFocus()
    end
end

function TutorialState:nextPage()
    if self.currentPage < #self.pages then
        self:goToPage(self.currentPage + 1)
    else
        self:close()
    end
end

function TutorialState:prevPage()
    self:goToPage(self.currentPage - 1)
end

-- Pushed from the menu: pop back to it. If the state was switched to
-- instead (nothing underneath), fall back to the main menu.
function TutorialState:close()
    Sfx.play("back")
    if not pcall(Gamestate.pop) then
        Gamestate.switch(require('states.menu').new())
    end
end

function TutorialState:mousemoved(x, y)
    local mx, my = Theme.toDesign(x, y)
    local id
    for _, it in ipairs(self.focus.items) do
        if not it.disabled and Theme.hit(it, mx, my) then id = it.id end
    end
    for i, d in ipairs(self.dots) do
        if not id and Theme.hit(d, mx, my) and i ~= self.currentPage then id = "dot" .. i end
    end
    self.hoverTick(id)
    if id then self.focus:hover(id) end
end

function TutorialState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local mx, my = Theme.toDesign(x, y)
    if Theme.hit(self.backRect, mx, my) then
        self:close()
    elseif Theme.hit(self.prevRect, mx, my) then
        self:prevPage()
    elseif Theme.hit(self.nextRect, mx, my) then
        self:nextPage()
    else
        for i, d in ipairs(self.dots) do
            if Theme.hit(d, mx, my) then
                self:goToPage(i)
                return
            end
        end
    end
end

function TutorialState:keypressed(key)
    if key == "escape" then
        self:close()
    elseif key == "left" or key == "a" then
        self:prevPage()
    elseif key == "right" or key == "d" then
        if self.currentPage < #self.pages then self:nextPage() end
    else
        self.focus:keypressed(key)
    end
end

return TutorialState
