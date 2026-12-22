-- The Stats tab of the champion screen (states/hero_select.lua): the stat
-- sheet, points to place, free respec and the Auto switch.
--
--   local p = StatPanel.new(rect, onChange)   rect: the details panel;
--                                  onChange(): its buttons moved or changed
--   p:setHero(hero, level)         saves the last champion, loads this one
--   p:items()                      focus items (systems/focus.lua)
--   p:hit(mx, my)                  the button under the mouse, or nil
--   p:press(id)                    presses a button and starts a hold
--   p:release()                    ends the hold
--   p:update(dt)                   repeats a held button, saves when idle
--   p:save()                       writes the changes to the profile
--   p:draw(accent, mx, my)
--
-- Changes work on a draft, saved SAVE_AFTER seconds after the last one and
-- when the screen moves on. Auto shows Auto's build and hides the plus and
-- minus buttons; the player's own build is kept for when Auto goes off.
-- The rows are the stats that serve the champion's class; Show all adds the
-- other main stats (owner, 2026-12-22). Any stat with points in it shows.

local Theme = require 'systems.theme'
local Stats = require 'systems.stats'
local Sfx = require 'systems.sfx'

local StatPanel = {}
StatPanel.__index = StatPanel

StatPanel.SAVE_AFTER = 0.8
StatPanel.HOLD_DELAY = 0.4     -- before a held button repeats
StatPanel.HOLD_EVERY = 0.06
StatPanel.BIG_STEP = 5         -- with Shift

local BODY = Theme.hex("#D6C4A4")
local BRIGHT = Theme.hex("#FBE7A6")
local ROWS_H, ROW_MAX = 252, 28

local function num(v)
    if math.abs(v - math.floor(v + 0.5)) < 0.05 then return tostring(math.floor(v + 0.5)) end
    return string.format("%.1f", v)
end
local function pct(v) return math.floor(v * 100 + 0.5) .. "%" end

function StatPanel.new(rect, onChange)
    return setmetatable({ rect = rect, onChange = onChange or function() end, spent = {}, auto = true,
        showAll = false }, StatPanel)
end

------------------------------------------------------------------------
-- The build
------------------------------------------------------------------------

function StatPanel:setHero(hero, level)
    if self.hero then self:save() end
    self.hero, self.level, self.held = hero, level, nil
    self.auto = Stats.isAuto(hero.id)
    self.spent = Stats.build(hero, level)
    self:layout()
end

function StatPanel:unspent()
    return Stats.unspent(self.hero, self.level, self.spent)
end

function StatPanel:changed()
    self.dirty, self.idle = true, 0
    self:layout()
end

function StatPanel:save()
    if not self.dirty then return end
    self.dirty = false
    -- on Auto the player's own build stays as it was saved
    if not self.auto then Stats.save(self.hero.id, self.spent) end
    if Stats.isAuto(self.hero.id) ~= self.auto then Stats.setAuto(self.hero.id, self.auto) end
end

-- Off for the first time starts from Auto's build, so the champion loses
-- nothing; after that, from the player's own build
function StatPanel:toggleAuto()
    if self.auto then
        self.auto = false
        if Stats.hasBuild(self.hero.id) and Stats.total(Stats.spent(self.hero.id)) <= Stats.points(self.level) then
            self.spent = Stats.spent(self.hero.id)
        end
    else
        self:save()
        self.auto = true
        self.spent = Stats.autoSpend(self.hero, self.level)
    end
    self:changed()
end

function StatPanel:canStep(stat, dir)
    if self.auto then return false end
    if dir < 0 then return (self.spent[stat] or 0) > 0 end
    return Stats.helps(self.hero, stat) and Stats.canAdd(self.hero, self.level, self.spent, stat) == nil
end

-- Moves up to n points; returns how many moved
function StatPanel:step(stat, dir, n)
    local moved = 0
    for _ = 1, n or 1 do
        if not self:canStep(stat, dir) then break end
        local v = (self.spent[stat] or 0) + dir
        self.spent[stat] = v > 0 and v or nil
        moved = moved + 1
    end
    if moved > 0 then self:changed() end
    return moved
end

function StatPanel:rows()
    local main = Stats.main(self.hero)
    local out = { main }
    for _, k in ipairs({ "str", "agi", "int" }) do
        if k ~= main and (self.showAll or (self.spent[k] or 0) > 0) then out[#out + 1] = k end
    end
    for _, k in ipairs({ "sta", "crit", "haste", "mastery", "vers", "pen", "armor", "ward" }) do out[#out + 1] = k end
    return out
end

-- What a stat does for this champion
function StatPanel:line(stat, fx)
    local info = Stats.info[stat]
    if info.kind == "main" and stat ~= Stats.main(self.hero) then
        if Stats.helps(self.hero, stat) then return "+1% healing, no damage" end
        return "No effect; damage comes from " .. Stats.info[Stats.main(self.hero)].name
    end
    if stat == "mastery" then return Stats.class(self.hero).each end
    if stat == "armor" then return "Physical damage taken cut by " .. pct(fx.armor) end
    if stat == "ward" then return "Magic damage taken cut by " .. pct(fx.ward) end
    local text = info.text:gsub(" %(main stat%)", ""):gsub("^%l", string.upper)
    return text
end

------------------------------------------------------------------------
-- Layout and presses
------------------------------------------------------------------------

function StatPanel:layout()
    local r = self.rect
    local x, right = r.x + 24, r.x + r.width - 24
    local y = r.y + 118
    local b = {}
    b[#b + 1] = { id = "stat:auto", x = right - 46, y = y + 3, width = 46, height = 22, radius = 11 }
    b[#b + 1] = { id = "stat:all", x = right - 46 - 58 - 100, y = y + 1, width = 100, height = 26, radius = 13 }
    if not self.auto then
        b[#b + 1] = { id = "stat:clear", x = right - 46 - 58 - 100 - 8 - 124, y = y + 1, width = 124, height = 26, radius = 13 }
    end
    y = y + 34
    local rows = self:rows()
    local rh = math.min(ROW_MAX, math.floor(ROWS_H / #rows))
    self.lines = {}
    for i, k in ipairs(rows) do
        self.lines[i] = { stat = k, x = x, y = y + (i - 1) * rh, height = rh }
        if not self.auto then
            for d = 1, 2 do
                b[#b + 1] = { id = (d == 1 and "stat:minus:" or "stat:plus:") .. k, stat = k, dir = d == 1 and -1 or 1,
                    x = right - 58 + (d - 1) * 32, y = y + (i - 1) * rh + math.floor((rh - math.min(22, rh - 3)) / 2),
                    width = 26, height = math.min(22, rh - 3), radius = 7 }
            end
        end
    end
    self.rowsBox = { x = r.x + 16, y = y - 2, width = r.width - 32, height = rh * #rows + 4 }
    self.tilesY = y + ROWS_H + 10
    self.buttons = b
    self.onChange()
end

function StatPanel:items()
    local out = {}
    for _, b in ipairs(self.buttons) do
        out[#out + 1] = { id = b.id, x = b.x, y = b.y, width = b.width, height = b.height, radius = b.radius,
            activate = function() self:press(b.id) end }
    end
    return out
end

function StatPanel:button(id)
    for _, b in ipairs(self.buttons) do if b.id == id then return b end end
end

-- Plus and minus take presses a little outside their frame
function StatPanel:hit(mx, my)
    for _, b in ipairs(self.buttons) do
        local px, py = b.stat and 3 or 0, b.stat and 1 or 2
        if mx >= b.x - px and mx < b.x + b.width + px and my >= b.y - py and my < b.y + b.height + py then return b end
    end
end

function StatPanel:press(id)
    local b = self:button(id)
    if not b then return end
    self.held = nil
    if id == "stat:auto" then
        Sfx.play("click")
        self:toggleAuto()
    elseif id == "stat:all" then
        Sfx.play("click")
        self.showAll = not self.showAll
        self:layout()
    elseif id == "stat:clear" then
        if Stats.total(self.spent) == 0 then return Sfx.play("error") end
        Sfx.play("back")
        self.spent = {}
        self:changed()
    elseif b.stat then
        if self:step(b.stat, b.dir, self:stepSize()) == 0 then return Sfx.play("error") end
        Sfx.play("select")
        self.held = { id = id, stat = b.stat, dir = b.dir, t = StatPanel.HOLD_DELAY }
    end
end

function StatPanel:stepSize()
    return love.keyboard.isDown("lshift", "rshift") and StatPanel.BIG_STEP or 1
end

function StatPanel:release()
    self.held = nil
end

function StatPanel:update(dt)
    local h = self.held
    if h then
        h.t = h.t - dt
        while h.t <= 0 do
            h.t = h.t + StatPanel.HOLD_EVERY
            if self:step(h.stat, h.dir, self:stepSize()) == 0 then
                self.held = nil
                break
            end
        end
    end
    if self.dirty and not self.held then
        self.idle = self.idle + dt
        if self.idle >= StatPanel.SAVE_AFTER then self:save() end
    end
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

local function pill(b, label, hover)
    Theme.solid(b.x, b.y, b.width, b.height, b.radius, hover and { 0.94, 0.82, 0.48, 0.14 } or { 0.08, 0.055, 0.035, 0.5 })
    Theme.outline(b.x, b.y, b.width, b.height, b.radius, { 0.83, 0.67, 0.31, hover and 0.8 or 0.45 }, 1)
    local font = Theme.font("italic", 14)
    Theme.setColor(hover and Theme.colors.textBright or BODY)
    Theme.print(label, b.x + b.width / 2, b.y + (b.height - font:getHeight()) / 2, font, "center")
end

function StatPanel:pointsText()
    local all, left = Stats.points(self.level), self:unspent()
    if all == 0 then return Stats.POINTS_PER_LEVEL .. " points with each new level" end
    if self.auto then return all .. " points, placed for you" end
    if left > 0 then return left .. " of " .. all .. " points to place" end
    return "All " .. all .. " points placed"
end

function StatPanel:drawStep(b, hover)
    local on = self:canStep(b.stat, b.dir)
    hover = hover and on
    Theme.solid(b.x, b.y, b.width, b.height, 7, hover and { 0.42, 0.31, 0.16, 0.95 } or { 0.2, 0.14, 0.08, on and 0.95 or 0.3 })
    Theme.outline(b.x, b.y, b.width, b.height, 7, { 0.94, 0.82, 0.48, on and (hover and 1 or 0.7) or 0.15 }, 1)
    love.graphics.setColor(1, 0.93, 0.75, on and 1 or 0.25)
    love.graphics.setLineWidth(2)
    local cx, cy = b.x + b.width / 2, b.y + b.height / 2
    love.graphics.line(cx - 5, cy, cx + 5, cy)
    if b.dir > 0 then love.graphics.line(cx, cy - 5, cx, cy + 5) end
    love.graphics.setLineWidth(1)
end

function StatPanel:draw(accent, mx, my)
    local r, hero, spent, auto = self.rect, self.hero, self.spent, self.auto
    local x, inner, right = r.x + 24, r.width - 48, r.x + r.width - 24
    local over = self:hit(mx, my)
    over = over and over.id

    -- Points, take back, show all, Auto
    Theme.setColor(not auto and self:unspent() > 0 and BRIGHT or Theme.colors.textBright)
    Theme.print(self:pointsText(), x, r.y + 121, Theme.font("caps", 17))
    local sw = self:button("stat:auto")
    Theme.solid(sw.x, sw.y, sw.width, sw.height, 11, auto and { accent[1], accent[2], accent[3], 0.55 } or { 0.08, 0.055, 0.035, 0.7 })
    Theme.outline(sw.x, sw.y, sw.width, sw.height, 11, { 0.94, 0.82, 0.48, over == "stat:auto" and 0.9 or 0.5 }, 1)
    Theme.setColor(Theme.colors.textBright)
    love.graphics.circle("fill", auto and sw.x + sw.width - 11 or sw.x + 11, sw.y + 11, 7)
    local af = Theme.font("italic", 16)
    Theme.setColor(auto and Theme.colors.textBright or Theme.colors.textMuted)
    Theme.print("Auto", sw.x - 10, sw.y + (sw.height - af:getHeight()) / 2, af, "right")
    pill(self:button("stat:all"), self.showAll and "Show fewer" or "Show all", over == "stat:all")
    if not auto then pill(self:button("stat:clear"), "Take back all", over == "stat:clear") end

    -- One row a stat: value, what it does, points placed
    local fx, sheet = Stats.effects(hero, spent), Stats.sheet(hero, spent)
    local box = self.rowsBox
    Theme.solid(box.x, box.y, box.width, box.height, 12, { 0.08, 0.055, 0.035, 0.45 })
    Theme.outline(box.x, box.y, box.width, box.height, 12, { 0.94, 0.82, 0.48, 0.3 }, 1)
    local nameFont, valueFont, lineFont = Theme.font("caps", 14), Theme.font("caps", 16), Theme.font("italic", 15)
    local main = Stats.main(hero)
    for i, l in ipairs(self.lines) do
        local k, n = l.stat, spent[l.stat] or 0
        local helps = Stats.helps(hero, k)
        local function mid(font) return l.y + (l.height - font:getHeight()) / 2 end
        if i > 1 then
            love.graphics.setColor(0.94, 0.82, 0.48, 0.1)
            love.graphics.line(x, l.y, right, l.y)
        end
        Theme.setColor(k == main and accent or (helps and Theme.colors.textBright or Theme.colors.textMuted))
        Theme.print(Stats.info[k].name, x + 4, mid(nameFont), nameFont)
        Theme.setColor(helps and Theme.colors.textBright or Theme.colors.textMuted)
        Theme.print(tostring(sheet[k]), x + 150, mid(valueFont), valueFont, "right")
        local capped = Stats.isSecondary(k) and n >= Stats.SECONDARY_CAP
        local placed = capped and (Stats.SECONDARY_CAP .. " max") or (n > 0 and "+" .. n or "0")
        local px = right - (auto and 8 or 70)
        Theme.setColor(n > 0 and Theme.colors.goldLight or Theme.colors.textMuted)
        Theme.print(placed, px, mid(lineFont), lineFont, "right")
        Theme.setColor(helps and BODY or Theme.colors.textMuted)
        Theme.print(Theme.ellipsize(self:line(k, fx), lineFont, px - 60 - (x + 170)), x + 170, mid(lineFont), lineFont)
    end
    for _, b in ipairs(self.buttons) do
        if b.stat then self:drawStep(b, over == b.id) end
    end

    -- What the sheet makes of the champion
    local atk, d = hero.attack or {}, Stats.dealt(fx, Stats.strikeKind(hero))
    local tiles = {
        { num(math.floor((hero.health or 0) * fx.health + 0.5)), "Health" },
        { num((atk.damage or 0) * d), "Strike damage" },
        { num((atk.damage or 0) * d * fx.speed / math.max(0.01, atk.interval or 1)), "Damage a second" },
        { pct(fx.crit), "Crit chance" },
        { pct(math.max(0, 1 - fx.cooldown)), "Shorter cooldowns" },
    }
    local y, tw = self.tilesY, (inner - 8 * (#tiles - 1)) / #tiles
    for i, t in ipairs(tiles) do
        local tx = x + (i - 1) * (tw + 8)
        Theme.solid(tx, y, tw, 50, 10, { 0.08, 0.055, 0.035, 0.5 })
        Theme.outline(tx, y, tw, 50, 10, { 0.94, 0.82, 0.48, 0.22 }, 1)
        Theme.setColor(Theme.colors.textBright)
        Theme.print(t[1], tx + tw / 2, y + 4, Theme.font("caps", 19), "center")
        Theme.setColor(Theme.colors.textMuted)
        Theme.print(t[2], tx + tw / 2, y + 29, Theme.font("italic", 13), "center")
    end
    Theme.setColor(Theme.colors.textMuted)
    Theme.print(auto and "Auto places every point, now and as levels come. Turn it off to place them yourself."
        or "Hold a button to keep going   ·   Shift for " .. StatPanel.BIG_STEP .. "   ·   Changes are free outside a battle",
        r.x + r.width / 2, y + 54, Theme.font("italic", 13), "center")
end

return StatPanel
