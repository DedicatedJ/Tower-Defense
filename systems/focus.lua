-- Keyboard / gamepad focus for menu-style screens.
--
--   self.focus = Focus.new()
--   self.focus:setItems({ {id="play", x=..., y=..., width=..., height=..., activate=function() ... end}, ... })
--   in keypressed:  if self.focus:keypressed(key) then return end
--   in mousemoved:  self.focus:hover(idUnderMouse)      (optional, keeps them in sync)
--   in draw (design space, after the buttons): self.focus:draw()
--
-- Arrow keys / d-pad move spatially to the nearest item in that direction,
-- Tab / Shift+Tab cycle in list order, Enter activates. Items with
-- disabled = true are skipped. The ring only shows while the player is
-- navigating with keys or a pad (or always, per Settings > Accessibility).

local Input = require 'systems.input'

local Focus = {}
Focus.__index = Focus

function Focus.new(opts)
    opts = opts or {}
    return setmetatable({ items = {}, index = opts.start or 1, radius = opts.radius }, Focus)
end

local function usable(it) return it and not it.disabled end

function Focus:setItems(items)
    local keep = self:current()
    self.items = items or {}
    self.index = 1
    if keep then
        for i, it in ipairs(self.items) do
            if it.id ~= nil and it.id == keep.id then self.index = i; break end
        end
    end
    if not usable(self.items[self.index]) then self:step(1) end
end

function Focus:current()
    return self.items[self.index]
end

function Focus:setById(id)
    for i, it in ipairs(self.items) do
        if it.id == id then self.index = i; return true end
    end
    return false
end

function Focus:hover(id)
    if id ~= nil then self:setById(id) end
end

function Focus:step(dir)
    local n = #self.items
    if n == 0 then return end
    for _ = 1, n do
        self.index = (self.index - 1 + dir) % n + 1
        if usable(self.items[self.index]) then return end
    end
end

local function center(it)
    return it.x + it.width / 2, it.y + it.height / 2
end

function Focus:move(dx, dy)
    local cur = self:current()
    if not cur then return end
    local cx, cy = center(cur)
    local best, bestScore
    for i, it in ipairs(self.items) do
        if i ~= self.index and usable(it) then
            local x, y = center(it)
            local ox, oy = x - cx, y - cy
            local along = ox * dx + oy * dy
            if along > 4 then
                local across = math.abs(ox * dy) + math.abs(oy * dx)
                local score = along + across * 2.5
                if not bestScore or score < bestScore then best, bestScore = i, score end
            end
        end
    end
    if best then self.index = best end
end

-- Returns true when the key was used.
function Focus:keypressed(key)
    if #self.items == 0 then return false end
    if key == "up" then self:move(0, -1)
    elseif key == "down" then self:move(0, 1)
    elseif key == "left" then self:move(-1, 0)
    elseif key == "right" then self:move(1, 0)
    elseif key == "tab" then
        local back = love.keyboard.isDown("lshift", "rshift")
        self:step(back and -1 or 1)
    elseif key == "return" or key == "kpenter" then
        local it = self:current()
        if usable(it) and it.activate then it.activate(it); return true end
        return false
    else
        return false
    end
    local ok, Sfx = pcall(require, 'systems.sfx')
    if ok then Sfx.play("hover") end
    return true
end

-- Draw the ring around the focused item (call in the same space as the items).
function Focus:draw(force)
    if not force and not Input.navigating() then return end
    local it = self:current()
    if not usable(it) then return end
    local Theme = require 'systems.theme'
    Theme.focusRing(it, it.radius or self.radius)
end

return Focus
