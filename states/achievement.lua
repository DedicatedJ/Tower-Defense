-- Achievements: a grid of dark glass cards, each with the achievement's
-- medallion (dimmed with a padlock while locked), name and description.
-- Opened from the main menu (Achievements link), pushed over the menu.
--
-- Data comes from systems/achievement.lua: definitions, earned flags and
-- progress counters. Deeds are earned in battle and pay crowns.
-- Laid out at 1280 x 720 (Theme.designTransform scales it to the window).

local AchievementState = {}
AchievementState.__index = AchievementState

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'
local Theme = require 'systems.theme'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'

local GRID = { x = 64, y = 156, width = 1152, height = 510 }
local COLS = 3
local CARD_H = 112
local GAP_X, GAP_Y = 24, 18
local SCROLL_STEP = 48

function AchievementState.new()
    local self = setmetatable({}, AchievementState)

    self.title = "Achievements"
    self.achievements = {}
    self.scrollY = 0
    self.maxScrollY = 0
    self.scrollSpeed = SCROLL_STEP
    self.backRect = { x = 40, y = 30, width = 104, height = 44 }
    self.timer = Timer.new() -- Create timer instance for this state
    self.focus = Focus.new()
    self.hoverTick = Sfx.hoverTracker()
    local b = self.backRect
    self.focus:setItems({ { id = "back", x = b.x, y = b.y, width = b.width, height = b.height,
        activate = function() self:goBack() end } })

    self:loadAchievements()

    return self
end

function AchievementState:init()
    self.background = Theme.image("sprites/ui/backgrounds/menu.jpg")
end

-- Builds the display list from systems/achievement.lua, easiest first.
function AchievementState:loadAchievements()
    self.achievements = {}
    local ok, err = pcall(function()
        local Achievement = require('systems.achievement')
        for _, d in ipairs(Achievement.list()) do
            local value, target = Achievement.progress(d.id)
            table.insert(self.achievements, {
                id = d.id,
                title = d.title,
                description = d.description,
                reward = d.crowns,
                iconPath = d.icon,
                unlocked = Achievement.isEarned(d.id),
                progress = value,
                maxProgress = target,
            })
        end
    end)
    if not ok then
        print("Achievements: could not read systems/achievement.lua: " .. tostring(err))
    end

    local descFont = Theme.font("italic", 16)
    for _, a in ipairs(self.achievements) do
        a.icon = Theme.image(a.iconPath or ("sprites/ui/achievements/" .. a.id .. ".png"))
        a.lines = Theme.wrap(a.description, descFont, self:cardWidth() - 136)
    end

    local rows = math.ceil(#self.achievements / COLS)
    local contentH = rows * CARD_H + math.max(0, rows - 1) * GAP_Y
    self.maxScrollY = math.max(0, contentH - GRID.height + 10)
end

function AchievementState:cardWidth()
    return (GRID.width - GAP_X * (COLS - 1)) / COLS
end

function AchievementState:enter(previous)
    self.previousState = previous
    self.scrollY = 0
    Sfx.play("select")
end

function AchievementState:update(dt)
    self.timer:update(dt)
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

function AchievementState:cardRect(i)
    local col = (i - 1) % COLS
    local row = math.floor((i - 1) / COLS)
    local w = self:cardWidth()
    return {
        x = GRID.x + col * (w + GAP_X),
        y = GRID.y + 6 + row * (CARD_H + GAP_Y) - self.scrollY,
        width = w,
        height = CARD_H,
    }
end

local function drawMedallion(a, cx, cy, r)
    local unlocked = a.unlocked
    -- soft ring behind
    if unlocked then
        love.graphics.setColor(0.94, 0.82, 0.48, 0.22)
        love.graphics.setLineWidth(5)
        love.graphics.circle("line", cx, cy, r + 5, 48)
        love.graphics.setLineWidth(1)
    end
    love.graphics.setColor(0, 0, 0, 0.4)
    love.graphics.circle("fill", cx, cy + 3, r + 1, 48)
    if a.icon then
        Theme.withMask(function()
            love.graphics.circle("fill", cx, cy, r, 48)
        end, function()
            local iw = a.icon:getWidth()
            local s = (r * 2 + 4) / iw
            love.graphics.setColor(1, 1, 1, unlocked and 1 or 0.42)
            love.graphics.draw(a.icon, cx, cy, 0, s, s, iw / 2, a.icon:getHeight() / 2)
            if not unlocked then
                love.graphics.setColor(0.08, 0.06, 0.04, 0.45)
                love.graphics.circle("fill", cx, cy, r, 48)
            end
        end)
    else
        Theme.orb(cx, cy, r, { alpha = unlocked and 1 or 0.45 })
        Theme.diamond(cx, cy, r * 0.28, Theme.colors.goldDeep)
    end
    local ring = unlocked and Theme.colors.gold or { 0.83, 0.67, 0.31, 0.5 }
    Theme.setColor(ring)
    love.graphics.setLineWidth(1.5)
    love.graphics.circle("line", cx, cy, r + 0.5, 48)
    love.graphics.setLineWidth(1)
    if a.hidden and not unlocked then
        -- Hidden: a secret, revealed when earned
        love.graphics.setColor(0.12, 0.09, 0.06, 0.8)
        love.graphics.circle("fill", cx, cy, r, 48)
        Theme.setColor(Theme.colors.goldLight)
        love.graphics.setLineWidth(1.5)
        love.graphics.circle("line", cx, cy, r * 0.55, 40)
        love.graphics.setLineWidth(1)
        local f = Theme.font("caps", 22)
        Theme.print("?", cx, cy - f:getHeight() / 2, f, "center")
    elseif not unlocked then
        Theme.padlock(cx, cy - 2, 30, Theme.colors.goldLight)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function AchievementState:drawCard(a, r, hover)
    local accent = Theme.colors.goldLight
    if a.unlocked then
        Theme.shadow(r.x, r.y, r.width, r.height, 20, { alpha = 0.45, spread = 16, offsetY = 10 })
        love.graphics.setColor(accent[1], accent[2], accent[3], 0.14)
        love.graphics.setLineWidth(5)
        love.graphics.rectangle("line", r.x - 2.5, r.y - 2.5, r.width + 5, r.height + 5, 22, 22, 32)
        love.graphics.setLineWidth(1)
    else
        Theme.shadow(r.x, r.y, r.width, r.height, 20, { alpha = 0.3, spread = 12, offsetY = 6 })
    end
    Theme.solid(r.x, r.y, r.width, r.height, 20, { 30 / 255, 22 / 255, 16 / 255, a.unlocked and 0.88 or 0.8 })
    if a.unlocked then
        Theme.outline(r.x, r.y, r.width, r.height, 20, accent, 1.5)
    else
        Theme.outline(r.x, r.y, r.width, r.height, 20, { 0.83, 0.67, 0.31, hover and 0.5 or 0.24 }, 1)
    end

    drawMedallion(a, r.x + 62, r.y + r.height / 2, 38)

    local tx = r.x + 120
    local nameFont = Theme.font("caps", 16)
    local secret = a.hidden and not a.unlocked
    local name = secret and "HIDDEN DEED" or a.title:upper()
    Theme.setColor(a.unlocked and Theme.colors.textBright or Theme.colors.textMuted)
    local textTop = r.y + (#a.lines > 1 and 22 or 30)
    Theme.printTracked(name, tx, textTop, nameFont, 1.4)

    -- Top right: the crown reward (gold once earned)
    local rewardFont = Theme.font("caps", 15)
    local rewardText = tostring(a.reward)
    local rx = r.x + r.width - 20
    Theme.setColor(a.unlocked and Theme.colors.goldPale or Theme.colors.textMuted)
    Theme.print(rewardText, rx, textTop - 1, rewardFont, "right")
    local cw = rewardFont:getWidth(rewardText)
    Theme.crown(rx - cw - 12, textTop + rewardFont:getHeight() / 2 - 1, 8)


    local descFont = Theme.font("italic", 16)
    Theme.setColor(Theme.hex("#D6C4A4"), a.unlocked and 1 or 0.8)
    local lines = secret and { "Keep playing to reveal" } or a.lines
    for i = 1, math.min(#lines, 2) do
        Theme.print(lines[i], tx, textTop + 26 + (i - 1) * Theme.pitch(19, 16), descFont)
    end

    -- Progress bar, only when the data has a target
    if not a.unlocked and a.progress and a.maxProgress and a.maxProgress > 0 then
        local bw = r.width - 136 - 70
        local by = r.y + r.height - 22
        local t = math.max(0, math.min(1, a.progress / a.maxProgress))
        Theme.solid(tx, by, bw, 6, 3, { 0, 0, 0, 0.45 })
        if t > 0 then Theme.fill(tx, by, math.max(6, bw * t), 6, 3, Theme.stops.gilt) end
        Theme.setColor(Theme.colors.textMuted)
        Theme.print(a.progress .. " / " .. a.maxProgress, r.x + r.width - 20, by - 7, Theme.font("medium", 14), "right")
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function AchievementState:draw()
    Theme.background(self.background, {
        stops = { { 0.055, 0.04, 0.03, 0.66 }, { 0.055, 0.04, 0.03, 0.88 } },
    })

    local mx, my = Theme.toDesign(love.mouse.getPosition())
    Theme.pushDesign()

    Theme.backButton(self.backRect, "Back", Theme.hit(self.backRect, mx, my))
    Theme.header(Theme.DESIGN_W / 2, "Hall of Deeds", self.title)

    local unlocked = 0
    for _, a in ipairs(self.achievements) do
        if a.unlocked then unlocked = unlocked + 1 end
    end
    local cx = Theme.DESIGN_W / 2
    if #self.achievements == 0 then
        Theme.setColor(Theme.colors.textMuted)
        Theme.print("No achievements are defined yet", cx, 300, Theme.font("italic", 18), "center")
    else
        Theme.setColor(Theme.hex("#D6C4A4"))
        Theme.print(string.format("%d of %d earned   ·   deeds are won in battle and pay crowns", unlocked, #self.achievements),
            cx, 116, Theme.font("italic", 17), "center")
    end

    Theme.withMask(function()
        love.graphics.rectangle("fill", GRID.x - 16, GRID.y - 6, GRID.width + 32, GRID.height + 22)
    end, function()
        for i, a in ipairs(self.achievements) do
            local r = self:cardRect(i)
            if r.y + r.height > GRID.y - 20 and r.y < GRID.y + GRID.height + 20 then
                local inView = my >= GRID.y and my <= GRID.y + GRID.height
                self:drawCard(a, r, inView and Theme.hit(r, mx, my))
            end
        end
    end)

    self.focus:draw()

    Theme.setColor(Theme.colors.textMuted)
    local hint = self.maxScrollY > 0 and "Up / Down or the wheel scroll   ·   Esc to go back" or "Esc to go back"
    Theme.print(hint, cx, 690, Theme.font("italic", 15), "center")

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

-- Pops back when pushed; falls back to the main menu when this state was
-- switched to (nothing underneath to pop to).
function AchievementState:goBack()
    Sfx.play("back")
    if not pcall(Gamestate.pop) then
        Gamestate.switch(require('states.menu').new())
    end
end

function AchievementState:mousemoved(x, y)
    local mx, my = Theme.toDesign(x, y)
    self.hoverTick(Theme.hit(self.backRect, mx, my) and "back" or nil)
end

function AchievementState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local mx, my = Theme.toDesign(x, y)
    if Theme.hit(self.backRect, mx, my) then
        self:goBack()
    end
end

function AchievementState:wheelmoved(x, y)
    self.scrollY = math.max(0, math.min(self.maxScrollY, self.scrollY - y * self.scrollSpeed))
end

function AchievementState:keypressed(key)
    if key == "escape" or key == "backspace" then
        self:goBack()
    elseif key == "down" then
        self:wheelmoved(0, -1)
    elseif key == "up" then
        self:wheelmoved(0, 1)
    else
        self.focus:keypressed(key)
    end
end

return AchievementState
