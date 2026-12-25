-- The ending: a painted cutscene after the Hollow King falls (docs/DESIGN.md
-- section 7; approved by the owner, 2026-12-25). Five shots, each one
-- painting with a slow camera move and its line of Story.ending underneath;
-- the fourth is the faction's own, the last is words on black. It plays on
-- a faction's first win of map 15, after the win is saved and before the
-- Victory scroll, so leaving the game here loses nothing.
--
--   if Ending.due(levelId) then Gamestate.switch(Ending.new(factionKey, onDone)) end
--
-- Enter, Space or a click shows the next shot; Escape skips the rest.

local Theme = require 'systems.theme'
local Sfx = require 'systems.sfx'
local Save = require 'systems.save'
local Story = require 'data.story'

-- The victory track is a short flourish: it opens the scroll after the ending
local Ending = { music = "menu" }
Ending.__index = Ending

local LEVEL = "world_hollow_throne"
local FADE = 0.7          -- seconds one shot takes to dissolve into the next
local SHOT = 6            -- seconds a shot stays
local READ = 17           -- characters read in a second; a long line stays longer
local LINE_W = 940

-- from and to: the point of the painting (0 to 1) the camera looks at and
-- how close it is (1: the whole painting)
local function shots(faction)
    local home = Story.ending.home[faction] and faction or "radiant"
    return {
        -- the fight's own backdrop with the king's fallen robe on it
        { image = "sprites/bosses/scenes/hollow_king.jpg", king = "sprites/bosses/hollow_king/down.png",
          line = Story.ending.king, from = { 0.5, 0.5, 1 }, to = { 0.5, 0.55, 1.22 } },
        { image = "sprites/ending/highcrown.jpg",
          line = Story.ending.highcrown, from = { 0.54, 0.2, 1.3 }, to = { 0.5, 0.5, 1 } },
        { image = "sprites/ending/watch.jpg",
          line = Story.ending.watch, from = { 0.1, 0.4, 1.16 }, to = { 0.9, 0.4, 1.16 } },
        { image = "sprites/ending/" .. home .. ".jpg",
          line = Story.ending.home[home], from = { 0.5, 0.5, 1 }, to = { 0.5, 0.45, 1.15 } },
        { line = Story.prestige.screen },
    }
end

function Ending.due(levelId)
    return levelId == LEVEL and Save.getCurrentProfile() ~= nil and not Save.storySeen("ending:" .. Ending.key())
end

-- Once per faction, as the results of the world maps
function Ending.key()
    local profile = Save.getCurrentProfile()
    return tostring(profile and profile.selectedFaction or "none")
end

function Ending.new(faction, onDone)
    local self = setmetatable({}, Ending)
    self.shots = shots(faction)
    self.onDone = onDone
    self.n, self.t, self.age = 1, 0, 0
    for _, s in ipairs(self.shots) do
        s.time = math.max(SHOT, #s.line / READ)
        for _, k in ipairs({ "image", "king" }) do
            if s[k] then
                local ok, img = pcall(love.graphics.newImage, s[k])
                if ok then img:setFilter("linear", "linear") else print("Ending: cannot load " .. s[k]) end
                s[k] = ok and img or nil
            end
        end
    end
    return self
end

function Ending:enter()
    Save.markStorySeen("ending:" .. Ending.key())
end

function Ending:next()
    if self.done then return end
    if self.n >= #self.shots then return self:finish() end
    self.last, self.lastT = self.n, self.t
    self.n, self.t = self.n + 1, 0
end

function Ending:finish()
    if self.done then return end
    self.done = true
    if self.onDone then self.onDone() end
end

function Ending:update(dt)
    if self.done then return end
    self.t, self.age = self.t + dt, self.age + dt
    if self.last then
        self.lastT = self.lastT + dt
        if self.t >= FADE then self.last = nil end
    end
    if self.t >= self.shots[self.n].time + FADE then self:next() end
end

local function drawShot(s, t, alpha, b)
    local w, h = b.right - b.left, b.bottom - b.top
    love.graphics.setColor(0, 0, 0, alpha)
    love.graphics.rectangle("fill", b.left, b.top, w, h)
    if not s.image then return end
    local k = math.min(1, t / (s.time + FADE * 2))
    k = k * k * (3 - 2 * k)
    if Theme.reduceMotion() then k = 1 end
    local a, z = s.from, s.to
    local fx, fy, zoom = a[1] + (z[1] - a[1]) * k, a[2] + (z[2] - a[2]) * k, a[3] + (z[3] - a[3]) * k
    local iw, ih = s.image:getDimensions()
    local scale = math.max(w / iw, h / ih) * zoom
    -- the camera never leaves the painting: 0 is its left (top) edge, 1 its right
    local x, y = b.left - (iw * scale - w) * fx, b.top - (ih * scale - h) * fy
    love.graphics.setColor(1, 1, 1, alpha)
    love.graphics.draw(s.image, x, y, 0, scale, scale)
    if s.king then
        local kw, kh = s.king:getDimensions()
        local ks = iw * 0.25 / kw * scale
        love.graphics.draw(s.king, x + iw * scale * 0.5, y + ih * scale * 0.64, 0, ks, ks, kw / 2, kh * 0.75)
    end
end

function Ending:draw()
    Theme.pushDesign()
    local b = Theme.designBounds()
    love.graphics.setColor(0, 0, 0, 1)
    love.graphics.rectangle("fill", b.left, b.top, b.right - b.left, b.bottom - b.top)
    local s = self.shots[self.n]
    local into = math.min(1, self.t / FADE)
    if self.last then drawShot(self.shots[self.last], self.lastT, 1, b) end
    drawShot(s, self.t, into, b)

    local cx = Theme.DESIGN_W / 2
    local font = Theme.font("italic", 24)
    local lines, pitch = Theme.wrap(s.line, font, LINE_W), Theme.pitch(34, 24)
    local y
    if s.image then
        y = 612 - (#lines - 1) * pitch / 2
        local top = y - 70
        Theme.fill(b.left, top, b.right - b.left, b.bottom - top, 0,
            { { 0.03, 0.02, 0.02, 0 }, { 0.03, 0.02, 0.02, 0.72 }, { 0.03, 0.02, 0.02, 0.9 } })
    else
        y = Theme.DESIGN_H / 2 - #lines * pitch / 2
    end
    for i, line in ipairs(lines) do
        Theme.setColor(Theme.colors.goldLight, into)
        Theme.print(line, cx, y + (i - 1) * pitch, font, "center")
    end
    Theme.keyHints({ { "ENTER", "next" }, { "ESC", "skip" } }, cx, 686, { font = Theme.font("body", 14), alpha = 0.8 })
    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

function Ending:keypressed(key)
    if key == "escape" then Sfx.play("back"); self:finish()
    elseif key == "return" or key == "kpenter" or key == "space" then self:next() end
end

function Ending:mousepressed(_, _, button)
    if button == 1 then self:next() end
end

return Ending
