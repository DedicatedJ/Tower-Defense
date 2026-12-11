-- Prestige screen ("Rite of Renewal"), opened from the camp (hub).
--
-- Left: the current prestige seal, the territory's battlefields (all must
-- be won) and how tough foes are now and after the next prestige.
-- Right: the five boons (earned, next, later), what carries over and what
-- restarts, and the Prestige button (confirmed in a dialog).
-- Rules live in systems/prestige.lua. Laid out at 1024 x 768.

local Gamestate = require 'libs.hump.gamestate'
local Theme = require 'systems.theme'
local FactionArt = require 'data.faction_art'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'
local Save = require 'systems.save'
local Levels = require 'data.levels'
local Prestige = require 'systems.prestige'
local Treasury = require 'systems.treasury'

local PrestigeState = {}
PrestigeState.__index = PrestigeState

local LEFT = { x = 40, y = 136, width = 340, height = 540 }
local RIGHT = { x = 400, y = 136, width = 584, height = 540 }
local BODY = Theme.hex("#D6C4A4")

function PrestigeState.new()
    local self = setmetatable({}, PrestigeState)
    self.backRect = { x = 40, y = 30, width = 104, height = 44 }
    self.actionRect = { x = RIGHT.x + 24, y = RIGHT.y + RIGHT.height - 72, width = RIGHT.width - 48, height = 52 }
    self.focus = Focus.new()
    self.hoverTick = Sfx.hoverTracker()
    self.age = 0
    return self
end

function PrestigeState:setup(faction, hero)
    local Selection = require('utils.selection')
    self.selectedFaction = Selection.resolveFaction(faction)
    self.selectedHero = Selection.resolveHero(self.selectedFaction, hero)
    self.background = Theme.image("assets/backgrounds/hub_background.png")
        or Theme.image("sprites/ui/backgrounds/menu.jpg")
    self:refresh()
    local items = {
        { id = "act", x = self.actionRect.x, y = self.actionRect.y, width = self.actionRect.width,
          height = self.actionRect.height, activate = function() self:begin() end },
        { id = "back", x = self.backRect.x, y = self.backRect.y, width = self.backRect.width,
          height = self.backRect.height, activate = function() self:goBack() end },
    }
    self.focus:setItems(items)
    self.focus:setById(self.ready and "act" or "back")
end

function PrestigeState:init()
    if not self.selectedFaction then self:setup() end
end

-- Re-read the profile: level, battlefields won, readiness
function PrestigeState:refresh()
    self.profile = Save.getCurrentProfile()
    self.level = Prestige.level(self.profile)
    self.ready, self.reason = Prestige.canAscend(self.profile)
    self.won, self.total = Prestige.progress(self.profile)
    self.fields = {}
    for _, l in ipairs(Levels.list(self.profile and self.profile.selectedFaction or self.selectedFaction) or {}) do
        local r = self.profile and self.profile.levelResults and self.profile.levelResults[l.id]
        self.fields[#self.fields + 1] = { name = l.name, won = r and (r.wins or 0) > 0, stars = r and r.stars or 0 }
    end
    self.crowns = Treasury.balance()
end

function PrestigeState:enter()
    self.age = 0
end

function PrestigeState:update(dt)
    self.age = self.age + dt
    if self.flash then
        self.flash.age = self.flash.age + dt
        if self.flash.age > 4 then self.flash = nil end
    end
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

function PrestigeState:goBack()
    Sfx.play("back")
    local hub = require('states.hub').new()
    hub:setup(self.selectedFaction, self.selectedHero)
    Gamestate.switch(hub)
end

function PrestigeState:begin()
    if not self.ready then
        Sfx.play("error")
        return
    end
    local nextLevel = self.level + 1
    local boon = Prestige.getBonus(nextLevel)
    local grant = Prestige.GRANT * nextLevel
    Gamestate.push(require('states.confirm').new({
        eyebrow = "Rite of Renewal",
        title = "Begin Prestige " .. Theme.roman(nextLevel) .. "?",
        body = "Your battlefields restart, to be won again against tougher foes.",
        facts = {
            { text = "Boon: " .. boon.name .. ", " .. boon.description:lower(), kind = "keep" },
            { text = "+" .. grant .. " crowns now", kind = "keep" },
            { text = "Crowns, relics, supplies, tower ranks, champion levels and deeds are kept", kind = "keep" },
            { text = "Battlefield wins and stars restart", kind = "loss" },
            { text = "Foes have " .. math.floor(Prestige.HEALTH_STEP * nextLevel * 100 + 0.5) .. "% more health", kind = "loss" },
        },
        safe = "Not Yet", risky = "Prestige",
        onConfirm = function() self:ascend() end,
    }))
end

function PrestigeState:ascend()
    local ok, info = Prestige.ascend()
    if not ok then
        Sfx.play("error")
        self.flash = { age = 0, text = tostring(info), bad = true }
        return
    end
    Sfx.play("fanfare")
    self.flash = { age = 0, text = "Prestige " .. Theme.roman(info.level) .. ": " .. info.boon.name
        .. " earned · +" .. info.grant .. " crowns" }
    self:refresh()
    self.focus:setById("back")
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

local function panel(r)
    Theme.glass(r.x, r.y, r.width, r.height, 20, { fill = { 30 / 255, 22 / 255, 16 / 255, 0.84 } })
end

local function check(cx, cy, color)
    Theme.setColor(color)
    love.graphics.setLineWidth(2.5)
    love.graphics.line(cx - 6, cy, cx - 2, cy + 4, cx + 6, cy - 5)
    love.graphics.setLineWidth(1)
end

local function pct(v) return math.floor(v * 100 + 0.5) .. "%" end

function PrestigeState:drawLeft()
    local r = LEFT
    panel(r)
    local cx = r.x + r.width / 2

    -- Current level seal
    local level = self.level
    if level > 0 then
        Theme.seal(cx, r.y + 78, 46, Theme.roman(level), Theme.font("display", 30))
    else
        Theme.orb(cx, r.y + 78, 44, { alpha = 0.7 })
        Theme.crown(cx, r.y + 78, 18)
    end
    Theme.setColor(Theme.colors.textBright)
    local headline = level == 0 and "Not yet prestiged"
        or ("Prestige " .. Theme.roman(level) .. " of " .. Theme.roman(Prestige.MAX_LEVEL))
    Theme.print(headline, cx, r.y + 136, Theme.font("caps", 18), "center")

    -- Battlefields of the territory
    local y = r.y + 182
    Theme.setColor(Theme.colors.gold)
    Theme.printTracked("BATTLEFIELDS", r.x + 24, y, Theme.font("caps", 11), 2.4)
    Theme.setColor(Theme.colors.textMuted)
    Theme.print(self.won .. " of " .. self.total .. " won", r.x + r.width - 24, y - 2, Theme.font("italic", 15), "right")
    y = y + 26
    for _, f in ipairs(self.fields) do
        Theme.solid(r.x + 20, y, r.width - 40, 40, 12, { 0, 0, 0, 0.22 })
        local mx = r.x + 42
        if f.won then
            love.graphics.setColor(0.3, 0.55, 0.28, 0.9)
            love.graphics.circle("fill", mx, y + 20, 10, 24)
            check(mx, y + 20, { 1, 1, 1, 1 })
        else
            love.graphics.setColor(0.94, 0.82, 0.48, 0.5)
            love.graphics.setLineWidth(1.5)
            love.graphics.circle("line", mx, y + 20, 9.5, 24)
            love.graphics.setLineWidth(1)
        end
        Theme.setColor(f.won and Theme.colors.textBright or BODY)
        Theme.print(f.name, mx + 20, y + 20 - 10, Theme.font("medium", 16))
        if f.won then
            Theme.setColor(Theme.colors.goldPale)
            Theme.print(f.stars .. " / 3", r.x + r.width - 34, y + 10, Theme.font("caps", 14), "right")
        end
        y = y + 48
    end

    -- Foe toughness now and next
    y = r.y + r.height - 132
    love.graphics.setColor(0.94, 0.82, 0.48, 0.2)
    love.graphics.line(r.x + 24, y - 14, r.x + r.width - 24, y - 14)
    Theme.setColor(Theme.colors.gold)
    Theme.printTracked("FOE HEALTH", r.x + 24, y, Theme.font("caps", 11), 2.4)
    local now = Prestige.healthMult(level) - 1
    local cols = { { now > 0 and ("+" .. pct(now)) or "Normal", "Now" } }
    if level < Prestige.MAX_LEVEL then
        cols[2] = { "+" .. pct(Prestige.healthMult(level + 1) - 1), "After Prestige " .. Theme.roman(level + 1) }
    end
    local cw = (r.width - 48) / #cols
    for i, c in ipairs(cols) do
        local x = r.x + 24 + cw * (i - 0.5)
        Theme.setColor(i == 1 and Theme.colors.textBright or Theme.colors.danger)
        Theme.print(c[1], x, y + 26, Theme.font("caps", 24), "center")
        Theme.setColor(Theme.colors.textMuted)
        Theme.print(c[2], x, y + 60, Theme.font("italic", 14), "center")
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function PrestigeState:drawRight(mx, my)
    local r = RIGHT
    panel(r)
    Theme.setColor(Theme.colors.gold)
    Theme.printTracked("BOONS", r.x + 24, r.y + 22, Theme.font("caps", 11), 2.4)
    Theme.setColor(Theme.colors.textMuted)
    Theme.print("Earned one per prestige, kept for good", r.x + r.width - 24, r.y + 20, Theme.font("italic", 15), "right")

    local y = r.y + 50
    for i = 1, Prestige.MAX_LEVEL do
        local b = Prestige.getBonus(i)
        local earned, nextOne = i <= self.level, i == self.level + 1
        local row = { x = r.x + 20, y = y, width = r.width - 40, height = 46 }
        Theme.solid(row.x, row.y, row.width, row.height, 14, { 0, 0, 0, earned and 0.3 or 0.18 })
        if nextOne then Theme.outline(row.x, row.y, row.width, row.height, 14, Theme.colors.goldLight, 1.5) end
        local ccx = row.x + 28
        if earned then
            Theme.seal(ccx, y + 23, 15, Theme.roman(i), Theme.font("caps", 11))
        else
            love.graphics.setColor(0.94, 0.82, 0.48, nextOne and 0.9 or 0.45)
            love.graphics.setLineWidth(1.5)
            love.graphics.circle("line", ccx, y + 23, 14, 32)
            love.graphics.setLineWidth(1)
            Theme.print(Theme.roman(i), ccx, y + 23 - 7, Theme.font("caps", 11), "center")
        end
        local alpha = (earned or nextOne) and 1 or 0.6
        Theme.setColor(Theme.colors.textBright, alpha)
        Theme.printTracked(b.name:upper(), row.x + 56, y + 6, Theme.font("caps", 13), 1.2)
        Theme.setColor(BODY, alpha)
        Theme.print(b.description, row.x + 56, y + 23, Theme.font("italic", 15))
        local tag = earned and "EARNED" or (nextOne and "NEXT" or nil)
        if tag then
            Theme.setColor(earned and Theme.colors.success or Theme.colors.goldLight)
            Theme.printTracked(tag, row.x + row.width - 16, y + 16, Theme.font("caps", 10), 1.8, "right")
        end
        y = y + 54
    end

    -- What carries over
    y = y + 8
    local half = (r.width - 48) / 2
    local blocks = {
        { "KEPT", "Crowns, relics, supplies, tower ranks, champion levels and deeds", Theme.colors.success },
        { "RESTARTS", "Battlefield wins and stars; foes grow tougher", Theme.colors.danger },
    }
    local f = Theme.font("italic", 15)
    for i, bl in ipairs(blocks) do
        local x = r.x + 24 + (i - 1) * (half + 0)
        Theme.setColor(bl[3])
        Theme.printTracked(bl[1], x, y, Theme.font("caps", 10), 1.8)
        Theme.setColor(BODY)
        for j, line in ipairs(Theme.wrap(bl[2], f, half - 16)) do
            if j <= 2 then Theme.print(line, x, y + 16 + (j - 1) * 18, f) end
        end
    end

    -- Action
    local a = self.actionRect
    local hover = Theme.hit(a, mx, my)
    if self.ready then
        local n = self.level + 1
        Theme.giltButton(a, "Prestige to " .. Theme.roman(n) .. "  ·  +" .. (Prestige.GRANT * n) .. " crowns",
            { hover = hover, size = 15 })
    else
        Theme.ghostButton(a, "", { disabled = true })
        Theme.setColor(Theme.colors.textMuted)
        local top = self.level >= Prestige.MAX_LEVEL
        Theme.printTracked(top and "EVERY BOON EARNED" or ("PRESTIGE " .. Theme.roman(self.level + 1)),
            a.x + a.width / 2, a.y + 9, Theme.font("caps", 12), 1.8, "center")
        Theme.print(self.reason or "", a.x + a.width / 2, a.y + 27, Theme.font("italic", 14), "center")
    end
end

function PrestigeState:draw()
    Theme.background(self.background, {
        stops = { { 0.055, 0.04, 0.03, 0.66 }, { 0.055, 0.04, 0.03, 0.88 } },
    })
    local mx, my = Theme.toDesign(love.mouse.getPosition())
    Theme.pushDesign()

    Theme.backButton(self.backRect, "Camp", Theme.hit(self.backRect, mx, my))
    local title = FactionArt.title(self.selectedFaction)
    Theme.header(Theme.DESIGN_W / 2, (title and (title .. " · ") or "") .. "Rite of Renewal", "Prestige")
    Theme.crownPurse(self.crowns)

    self:drawLeft()
    self:drawRight(mx, my)
    if Gamestate.current() == self then self.focus:draw() end

    -- Notice after a prestige (or a failure)
    if self.flash then
        local a = math.min(1, (4 - self.flash.age) / 0.6)
        local font = Theme.font("medium", 16)
        local w = font:getWidth(self.flash.text) + 48
        local x, y = Theme.DESIGN_W / 2 - w / 2, 112
        Theme.solid(x, y, w, 30, 15, { 0.12, 0.08, 0.05, 0.94 * a })
        Theme.outline(x, y, w, 30, 15, self.flash.bad and Theme.colors.danger or Theme.colors.goldLight, 1.5)
        Theme.setColor(Theme.colors.textBright, a)
        Theme.print(self.flash.text, Theme.DESIGN_W / 2, y + 15 - font:getHeight() / 2 - 1, font, "center")
    end

    Theme.setColor(Theme.colors.textMuted)
    Theme.print(self.ready and "Enter prestiges  ·  Esc camp" or "Esc camp", Theme.DESIGN_W / 2, 712, Theme.font("italic", 15), "center")
    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function PrestigeState:mousemoved(x, y)
    local mx, my = Theme.toDesign(x, y)
    local id = Theme.hit(self.backRect, mx, my) and "back" or (Theme.hit(self.actionRect, mx, my) and "act") or nil
    self.hoverTick(id)
    if id then self.focus:hover(id) end
end

function PrestigeState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local mx, my = Theme.toDesign(x, y)
    if Theme.hit(self.backRect, mx, my) then
        self:goBack()
    elseif Theme.hit(self.actionRect, mx, my) then
        Sfx.play(self.ready and "click" or "error")
        if self.ready then self:begin() end
    end
end

function PrestigeState:keypressed(key)
    if key == "escape" or key == "backspace" then
        self:goBack()
    else
        self.focus:keypressed(key)
    end
end

return PrestigeState
