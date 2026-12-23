-- Settings v2: a parchment dialog pushed over the main menu or the pause
-- scroll. The state underneath is drawn (not updated) and dimmed.
--
--   Gamestate.push(require('states.settings').new())
--
-- Four tabs in a left column (Display, Audio, Controls, Accessibility).
-- Every control writes to systems/prefs.lua right away (audio and most
-- display options preview live); window mode, resolution and VSync take
-- effect on Apply. Apply saves to disk, Cancel / Esc puts back the values
-- from when the dialog opened (or from the last Apply) and closes.
--
-- Keyboard / pad: up/down move between rows, left/right change the value
-- (pressing past the end of a value goes back to the tab column), Enter
-- toggles or activates, Tab cycles every control. On the tab column up/down
-- switch tabs.
--
-- Laid out at 1280 x 720 in design space (Theme.designTransform scales it).

local SettingsState = {}
SettingsState.__index = SettingsState

local Gamestate = require 'libs.hump.gamestate'
local Theme = require 'systems.theme'
local Prefs = require 'systems.prefs'
local Input = require 'systems.input'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'
local Web = require 'systems.web'

------------------------------------------------------------------------
-- Layout constants (design space)
------------------------------------------------------------------------

local DW, DH = 960, 640
local DX, DY = (Theme.DESIGN_W - DW) / 2, 40 -- dialog
local NAV_W = 196                              -- tab column
local FOOT_H = 82
local FOOT_Y = DY + DH - FOOT_H                -- footer top line
local CX0, CX1 = DX + NAV_W + 32, DX + DW - 32 -- content left / right
local CY0, CY1 = DY + 26, FOOT_Y - 10          -- content top / bottom
local BIND_H = 44                              -- controls table row

local INK = Theme.hex("#2A1E12")
local INK2 = Theme.hex("#4A3420")
local INK_BTN = Theme.hex("#2A1A08")
local MUTED = Theme.hex("#6A4F33")
local LINK = Theme.hex("#7A5412")
local WARN = Theme.hex("#8A2219")
local BLUE = Theme.hex("#2F6DB0")
local PAPER = Theme.hex("#FFFBF0")
local EDGE = Theme.hex("#8A6A32")
local LINE = { 106 / 255, 79 / 255, 51 / 255 }
local SEG_ON = { Theme.hex("#F6E09A"), Theme.hex("#D9B158"), Theme.hex("#B08532") }
local SWITCH_ON = { Theme.hex("#C99C45"), Theme.hex("#B08532"), Theme.hex("#9C7428") }
local SWITCH_ON_HOVER = { Theme.hex("#D6A94E"), Theme.hex("#BC913A"), Theme.hex("#A67C2E") }

local TABS = {
    { id = "display", name = "Display" },
    { id = "audio", name = "Audio" },
    { id = "controls", name = "Controls" },
    { id = "accessibility", name = "Accessibility" },
}

-- Prefs groups shown on each tab (Gameplay lives on the Accessibility tab).
local TAB_GROUPS = {
    display = { "display" },
    audio = { "audio" },
    controls = { "controls" },
    accessibility = { "accessibility", "gameplay" },
}

-- Window settings only change the window when Apply is pressed.
local WINDOW_KEYS = { "windowMode", "resolution", "vsync" }

------------------------------------------------------------------------
-- Small helpers
------------------------------------------------------------------------

local function lineColor(a)
    love.graphics.setColor(LINE[1], LINE[2], LINE[3], a)
end

local function same(a, b)
    if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 1e-4 end
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

local function roundTo(v, step)
    local n = math.floor(v / step + 0.5)
    -- n / (1/step) keeps 0.6 == 60/100 exactly
    return n / math.floor(1 / step + 0.5)
end

local function percent(v) return math.floor((v or 0) * 100 + 0.5) .. "%" end

-- Window sizes that fit this display, smallest first; desktop size is "(native)".
local function resolutionOptions()
    local dw, dh = 1920, 1080
    if love.window and love.window.getDesktopDimensions then
        local ok, w, h = pcall(love.window.getDesktopDimensions)
        if ok and w and w > 0 then dw, dh = w, h end
    end
    local seen, list = {}, {}
    local function add(w, h)
        if not w or not h or w < 960 or h < 540 or w > dw or h > dh then return end
        local k = w .. "x" .. h
        if seen[k] then return end
        seen[k] = true
        list[#list + 1] = { w, h }
    end
    local ok, modes = pcall(love.window.getFullscreenModes)
    if ok and type(modes) == "table" then
        for _, m in ipairs(modes) do add(m.width, m.height) end
    end
    add(1024, 768)
    add(1280, 720)
    add(dw, dh)
    local cur = Prefs.get("resolution")
    if type(cur) == "table" then add(cur[1], cur[2]) end
    table.sort(list, function(a, b)
        if a[1] * a[2] ~= b[1] * b[2] then return a[1] * a[2] < b[1] * b[2] end
        return a[1] < b[1]
    end)
    local opts = {}
    for _, r in ipairs(list) do
        local label = r[1] .. " × " .. r[2]
        if r[1] == dw and r[2] == dh then label = label .. " (native)" end
        opts[#opts + 1] = { value = { r[1], r[2] }, label = label }
    end
    return opts
end

local function refuseText(key)
    if key == "f11" then return "F11 switches the window mode. Pick another key." end
    return Input.keyName(key) .. " is kept for menus. Pick another key."
end

------------------------------------------------------------------------
-- Row definitions per tab
------------------------------------------------------------------------

local VOLUME_CUES = { masterVolume = "click", effectsVolume = "coin", interfaceVolume = "click" }

local function rowDefs(tab, self)
    if tab == "display" then
        return {
            { id = "windowMode", kind = "seg", label = "Window", note = "Borderless fills the screen without changing mode",
              options = { { value = "windowed", label = "Windowed" }, { value = "borderless", label = "Borderless" },
                          { value = "fullscreen", label = "Fullscreen" } } },
            { id = "resolution", kind = "stepper", label = "Resolution", note = "Window size; the native size is marked",
              options = self.resOptions, width = 230,
              disabledNote = "Borderless and fullscreen use the desktop size",
              disabled = function() return Prefs.get("windowMode") ~= "windowed" end },
            { id = "uiScale", kind = "slider", label = "Interface scale", note = "Menus and HUD grow up to this size",
              min = 0.75, max = 2, step = 0.05, keyStep = 0.05 },
            { id = "frameCap", kind = "seg", label = "Frame cap", note = "Lower caps save battery on laptops",
              options = { { value = 60, label = "60" }, { value = 120, label = "120" }, { value = 144, label = "144" },
                          { value = 0, label = "Off" } } },
            { id = "vsync", kind = "toggle", label = "VSync", note = "Stops screen tearing" },
            { id = "pauseOnFocusLoss", kind = "toggle", label = "Pause when unfocused", note = "Battle stops if you switch windows" },
        }, 62
    elseif tab == "audio" then
        return {
            { id = "masterVolume", kind = "volume", label = "Master", note = "Everything at once" },
            { id = "musicVolume", kind = "volume", label = "Music", note = "Battle and menu themes" },
            { id = "effectsVolume", kind = "volume", label = "Effects", note = "Towers, foes, spells" },
            { id = "interfaceVolume", kind = "volume", label = "Interface", note = "Clicks, banners, coins" },
            { id = "vintageSound", kind = "toggle", label = "Vintage sounds", note = "Plays the game's original music and effects" },
            { id = "muteInBackground", kind = "toggle", label = "Mute in background", note = "Silence when the window is not in front" },
            { id = "testSound", kind = "button", label = "Test sound", note = "Plays the war horn at current levels",
              button = "Play", action = function() Sfx.play("horn") end },
        }, 62
    elseif tab == "accessibility" then
        return {
            { id = "textSize", kind = "seg", label = "Text size", note = "Grows reading text; titles and labels stay put",
              options = { { value = "standard", label = "Standard" }, { value = "large", label = "Large" },
                          { value = "largest", label = "Largest" } } },
            { id = "colorVision", kind = "stepper", label = "Color vision", note = "Recolors health, range and placement",
              swatches = true, h = 112, width = 250,
              options = { { value = "standard", label = "Standard" }, { value = "deutan", label = "Red-green (deutan)" },
                          { value = "protan", label = "Red-green (protan)" }, { value = "tritan", label = "Blue-yellow (tritan)" } } },
            { id = "reduceMotion", kind = "toggle", label = "Reduce motion", note = "No screen shake, softer banners" },
            { id = "showBuildGrid", kind = "toggle", label = "Always show build grid", note = "Outlines every spot a tower can stand" },
            { id = "holdToSell", kind = "toggle", label = "Hold to sell", note = "Prevents selling a tower by accident" },
            { id = "focusOutline", kind = "seg", label = "Focus outline", note = "Shows which control the keys are on",
              options = { { value = "keyboard", label = "When navigating" }, { value = "always", label = "Always" } } },
            { id = "gameplayHeading", kind = "heading", label = "Gameplay", h = 34 },
            { id = "autoCallWaves", kind = "toggle", label = "Auto-call next wave", note = "Next wave starts 12 s after a wave is cleared" },
            { id = "showTutorial", kind = "toggle", label = "Show tutorial", note = "Build tips, and the guided first battle for a new campaign" },
        }, 52
    end
    return {}, 56
end

------------------------------------------------------------------------
-- State
------------------------------------------------------------------------

function SettingsState.new()
    local self = setmetatable({}, SettingsState)
    self.tab = "display"
    self.focus = Focus.new()
    self.hoverTick = Sfx.hoverTracker()
    self.scroll = 0
    self.notes = {}        -- controls tab: actionId -> { text, kind }
    self.muteMemory = {}   -- volume key -> value before muting
    self.t = 0
    self.snapshot = Prefs.snapshot()
    self:layout()
    self.focus:setById("tab:display")
    return self
end

function SettingsState:init() end

-- HUMP passes the state we were pushed over.
function SettingsState:enter(previous)
    self.previousState = previous
    self.snapshot = Prefs.snapshot()
    self.openTextSize = Prefs.get("textSize")
    self.resOptions = resolutionOptions()
    self.t = 0
    self.listening = nil
    self.drag = nil
    self.frozen = nil
    self:layout()
    self.focus:setById("tab:" .. self.tab)
end

function SettingsState:resize()
    self.frozen = nil
    self:layout()
end

function SettingsState:update(dt)
    self.t = self.t + dt
    if self.notice then
        self.notice.t = self.notice.t - dt
        if self.notice.t <= 0 then self.notice = nil end
    end
    self:layout()
end

------------------------------------------------------------------------
-- Values
------------------------------------------------------------------------

function SettingsState:get(row) return Prefs.get(row.id) end

function SettingsState:set(row, value)
    Prefs.set(row.id, value)
    if row.kind == "volume" then Prefs.applyAudio() end
end

local function optionIndex(row, value)
    for i, o in ipairs(row.options) do
        if same(o.value, value) then return i end
    end
    return 0
end

function SettingsState:isDisabled(row)
    return row.disabled and row.disabled() or false
end

-- Changes compared with the values when the dialog opened (or last Apply).
function SettingsState:changesIn(tabId)
    local n = 0
    for _, g in ipairs(TAB_GROUPS[tabId]) do
        if g == "controls" then
            local old = (self.snapshot and self.snapshot.keybinds) or {}
            for _, a in ipairs(Input.actions) do
                if Input.keyFor(a.id) ~= (old[a.id] or a.key) then n = n + 1 end
            end
        else
            for _, k in ipairs(Prefs.groups[g] or {}) do
                if not same(Prefs.get(k), self.snapshot[k]) then n = n + 1 end
            end
        end
    end
    return n
end

function SettingsState:changeCount()
    local n = 0
    for _, t in ipairs(TABS) do n = n + self:changesIn(t.id) end
    return n
end

function SettingsState:windowPending(key)
    if key then return not same(Prefs.get(key), self.snapshot[key]) end
    for _, k in ipairs(WINDOW_KEYS) do
        if not same(Prefs.get(k), self.snapshot[k]) then return true end
    end
    return false
end

-- Move a row's value by dir (-1 / 1). Returns true when it changed.
function SettingsState:adjust(row, dir, fromKeys)
    if self:isDisabled(row) then return false end
    local k = row.kind
    if k == "seg" or k == "stepper" then
        local i = optionIndex(row, self:get(row))
        local j = clamp((i == 0 and (dir > 0 and 1 or #row.options)) or i + dir, 1, #row.options)
        if j == i then return false end
        self:set(row, row.options[j].value)
        Sfx.play("click")
        return true
    elseif k == "toggle" then
        local want = dir > 0
        if (self:get(row) and true or false) == want then return false end
        self:set(row, want)
        Sfx.play("click")
        return true
    elseif k == "slider" or k == "volume" then
        local min, max = row.min or 0, row.max or 1
        local step = row.keyStep or 0.05
        local v = self:get(row) or 0
        local nv = clamp(roundTo(v + dir * step, step), min, max)
        if same(nv, v) then return false end
        self:set(row, nv)
        if k == "volume" then
            self.muteMemory[row.id] = nil
            if fromKeys and VOLUME_CUES[row.id] then Sfx.play(VOLUME_CUES[row.id]) end
        else
            Sfx.play("hover")
        end
        return true
    end
    return false
end

-- Enter / A on a row.
function SettingsState:activateRow(row)
    if self:isDisabled(row) then return end
    local k = row.kind
    if k == "seg" or k == "stepper" then
        local i = optionIndex(row, self:get(row))
        self:set(row, row.options[i % #row.options + 1].value)
        Sfx.play("click")
    elseif k == "toggle" then
        self:set(row, not self:get(row))
        Sfx.play("click")
    elseif k == "volume" then
        self:toggleMute(row)
    elseif k == "button" then
        if row.action then row.action() end
    end
end

function SettingsState:toggleMute(row)
    local v = self:get(row) or 0
    if v > 0 then
        self.muteMemory[row.id] = v
        self:set(row, 0)
    else
        self:set(row, self.muteMemory[row.id] or Prefs.defaults[row.id] or 0.5)
        self.muteMemory[row.id] = nil
    end
    Sfx.play("click")
end

------------------------------------------------------------------------
-- Layout
------------------------------------------------------------------------

function SettingsState:layout()
    -- Tab column
    self.tabRects = {}
    for i, t in ipairs(TABS) do
        self.tabRects[i] = { id = t.id, name = t.name, x = DX + 14, y = DY + 84 + (i - 1) * 50, width = NAV_W - 28, height = 46 }
    end

    -- Footer
    local resetFont = Theme.font("capsSemi", 12)
    local resetW = Theme.trackedWidth("RESET THIS TAB", resetFont, 1) + 12
    local count = self:changeCount()
    self.footer = {
        { id = "foot:reset", x = DX + 204, y = FOOT_Y + 16, width = resetW, height = 44, label = "Reset this tab",
          action = function() self:resetTab() end },
        { id = "foot:cancel", x = DX + DW - 28 - 130 - 10 - 124, y = FOOT_Y + 15, width = 124, height = 46,
          label = count > 0 and "Cancel" or "Close", action = function() self:cancel() end },
        { id = "foot:apply", x = DX + DW - 28 - 130, y = FOOT_Y + 15, width = 130, height = 46, label = "Apply",
          disabled = count == 0, action = function() self:apply() end },
    }

    if self.tab == "controls" then
        self:layoutControls()
    else
        self:layoutRows()
    end

    -- Focus items: tabs, rows, footer
    local items = {}
    for _, t in ipairs(self.tabRects) do
        items[#items + 1] = { id = "tab:" .. t.id, x = t.x, y = t.y, width = t.width, height = t.height, radius = 23,
            isTab = true, activate = function() self:setTab(t.id, true) end }
    end
    for _, r in ipairs(self.rows) do
        if r.focus then items[#items + 1] = r.focus end
    end
    for _, b in ipairs(self.footer) do
        items[#items + 1] = { id = b.id, x = b.x, y = b.y, width = b.width, height = b.height,
            radius = b.id == "foot:reset" and 10 or nil, disabled = b.disabled,
            activate = function() Sfx.play("click"); b.action() end }
    end
    self.focus:setItems(items)
end

function SettingsState:layoutRows()
    if not self.resOptions then self.resOptions = resolutionOptions() end
    local defs, rowH = rowDefs(self.tab, self)
    -- The browser build keeps a fixed 16:9 frame: no window rows there
    if Web.isBrowser() then
        local kept = {}
        for _, d in ipairs(defs) do
            if d.id ~= "windowMode" and d.id ~= "resolution" and d.id ~= "vsync" then kept[#kept + 1] = d end
        end
        defs = kept
    end
    self.rows = {}
    local y = CY0
    local segFont = Theme.font("capsSemi", 12)
    for _, d in ipairs(defs) do
        local r = d
        r.y, r.h = y, d.h or rowH
        r.rect = { x = CX0 - 10, y = r.y, width = CX1 - CX0 + 20, height = r.h }
        r.cy = r.swatches and (r.y + 30) or (r.y + r.h / 2)
        local k = r.kind
        if k == "toggle" then
            r.ctrl = { x = CX1 - 52, y = r.cy - 15, width = 52, height = 30 }
        elseif k == "seg" then
            local total, segs = 6, {}
            for i, o in ipairs(r.options) do
                local w = Theme.trackedWidth(o.label, segFont, 0.5) + 26
                segs[i] = w
                total = total + w + (i > 1 and 2 or 0)
            end
            local x = CX1 - total
            r.ctrl = { x = x, y = r.cy - 20, width = total, height = 40 }
            r.segRects = {}
            local sx = x + 3
            for i, w in ipairs(segs) do
                r.segRects[i] = { x = sx, y = r.cy - 17, width = w, height = 34 }
                sx = sx + w + 2
            end
        elseif k == "slider" then
            r.track = { x = CX1 - 54 - 200, y = r.cy - 14, width = 200, height = 28 }
            r.ctrl = { x = r.track.x - 12, y = r.cy - 16, width = CX1 - r.track.x + 12, height = 32 }
        elseif k == "volume" then
            r.track = { x = CX1 - 54 - 200, y = r.cy - 14, width = 200, height = 28 }
            r.mute = { x = r.track.x - 12 - 36, y = r.cy - 18, width = 36, height = 36 }
            r.ctrl = { x = r.mute.x, y = r.cy - 18, width = CX1 - r.mute.x, height = 36 }
        elseif k == "stepper" then
            local w = r.width or 240
            r.ctrl = { x = CX1 - w, y = r.cy - 20, width = w, height = 40 }
        elseif k == "button" then
            r.ctrl = { x = CX1 - 104, y = r.cy - 20, width = 104, height = 40 }
        end
        if k ~= "heading" then
            local row = r
            r.focus = { id = "row:" .. r.id, x = CX0 - 10, y = r.y + 4, width = CX1 - CX0 + 20, height = r.h - 8, radius = 12,
                disabled = self:isDisabled(r), row = r,
                adjust = (k ~= "button") and function(dir) return self:adjust(row, dir, true) end or nil,
                activate = function() self:activateRow(row) end }
        end
        self.rows[#self.rows + 1] = r
        y = y + r.h
    end
end

function SettingsState:layoutControls()
    self.viewTop = CY0 + 32
    self.viewBot = CY1 - 30
    local viewH = self.viewBot - self.viewTop
    self.maxScroll = math.max(0, #Input.actions * BIND_H - viewH)
    self.scroll = clamp(self.scroll or 0, 0, self.maxScroll)
    self.rows = {}
    for i, a in ipairs(Input.actions) do
        local y = self.viewTop + (i - 1) * BIND_H - self.scroll
        local r = { id = a.id, kind = "bind", action = a, y = y, h = BIND_H }
        r.rect = { x = CX0 - 10, y = y, width = CX1 - CX0 + 20, height = BIND_H }
        r.btn = { x = CX1 - 84, y = y + 5, width = 84, height = 34 }
        r.keyRect = { x = CX0 + 316, y = y + 8, width = 100, height = 28 }
        local row = r
        r.focus = { id = "bind:" .. a.id, x = CX0 - 10, y = y + 2, width = CX1 - CX0 + 20, height = BIND_H - 4, radius = 12,
            row = r, clip = true, activate = function() self:startListening(row.action.id) end }
        self.rows[#self.rows + 1] = r
    end
end

-- Keep the focused controls row inside the scrolling view.
function SettingsState:scrollIntoView(row)
    if not row or row.kind ~= "bind" then return end
    local top = row.y + self.scroll - self.viewTop
    local viewH = self.viewBot - self.viewTop
    if top < self.scroll then
        self.scroll = top
    elseif top + BIND_H > self.scroll + viewH then
        self.scroll = top + BIND_H - viewH
    end
    self.scroll = clamp(self.scroll, 0, self.maxScroll or 0)
    self:layout()
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

function SettingsState:setTab(id, fromKeys)
    if self.tab == id then return end
    self.tab = id
    self.listening = nil
    self.drag = nil
    self.scroll = 0
    Sfx.play(fromKeys and "hover" or "click")
    self:layout()
end

function SettingsState:resetTab()
    local tab = self.tab
    if tab == "controls" then
        Input.resetAll()
        self.notes = {}
        self.listening = nil
    else
        for _, g in ipairs(TAB_GROUPS[tab]) do Prefs.resetGroup(g) end
        if tab == "audio" then
            self.muteMemory = {}
            Prefs.applyAudio()
        end
    end
    self:layout()
end

function SettingsState:apply()
    if self:changeCount() == 0 then return end
    local windowChanged = self:windowPending()
    Prefs.save()
    if windowChanged then
        Prefs.apply()
    else
        Prefs.applyAudio()
    end
    self.snapshot = Prefs.snapshot()
    self.frozen = nil
    self.notice = { text = windowChanged and "Saved · window updated" or "Saved", t = 2.5 }
    Sfx.play("select")
    self:layout()
end

-- Put back the values from when the dialog opened (or the last Apply) and close.
function SettingsState:cancel()
    Prefs.restore(self.snapshot)
    -- Window options only reach the window on Apply, so the window already
    -- matches the restored values unless it was toggled from outside (F11).
    local _, _, flags = love.window.getMode()
    if (flags.fullscreen and true or false) ~= (Prefs.get("windowMode") ~= "windowed") then
        Prefs.apply()
    else
        Prefs.applyAudio()
    end
    self.listening = nil
    Sfx.play("back")
    Gamestate.pop()
    -- The screen underneath measured its text at the old size: lay it out again
    local prev = self.previousState
    if Prefs.get("textSize") ~= self.openTextSize and prev and prev.resize then
        prev:resize(love.graphics.getDimensions())
    end
end

function SettingsState:startListening(actionId)
    self.listening = actionId
    self.notes[actionId] = nil
    Sfx.play("click")
end

function SettingsState:stopListening()
    self.listening = nil
    Sfx.play("back")
end

-- A key arrives while a row is listening.
function SettingsState:bindKey(key)
    local id = self.listening
    local other = Input.bind(id, key)
    if other == false then
        self.notes[id] = { text = refuseText(key), kind = "warn" }
        Sfx.play("error")
        return
    end
    self.notes = {}
    if other then
        self.notes[id] = { text = "Swapped with " .. Input.name(other), kind = "info" }
        self.notes[other] = { text = "Swapped with " .. Input.name(id) .. ", now " .. Input.label(other), kind = "info" }
    end
    self.listening = nil
    Sfx.play("select")
    self:layout()
end

------------------------------------------------------------------------
-- Drawing helpers
------------------------------------------------------------------------

local function drawToggle(rect, on, hover, alpha)
    alpha = alpha or 1
    local x, y, w, h = rect.x, rect.y, rect.width, rect.height
    local r = h / 2
    if on then
        Theme.fill(x, y, w, h, r, hover and SWITCH_ON_HOVER or SWITCH_ON, { alpha = alpha })
        Theme.outline(x, y, w, h, r, { Theme.colors.goldEdge[1], Theme.colors.goldEdge[2], Theme.colors.goldEdge[3], alpha }, 1)
    else
        Theme.solid(x, y, w, h, r, { LINE[1], LINE[2], LINE[3], (hover and 0.45 or 0.35) * alpha })
    end
    local kx = on and (x + w - 27) or (x + 3)
    love.graphics.setColor(0, 0, 0, 0.3 * alpha)
    love.graphics.circle("fill", kx + 12, y + 16.5, 12, 32)
    Theme.solid(kx, y + 3, 24, 24, 12, PAPER, alpha)
    -- On / Off word so the state is not shown by color alone
    Theme.setColor(MUTED, alpha)
    Theme.print(on and "On" or "Off", x - 10, y + (h - Theme.font("italic", 15):getHeight()) / 2, Theme.font("italic", 15), "right")
    love.graphics.setColor(1, 1, 1, 1)
end

local function drawSeg(row, selectedIndex, hoverIndex, alpha)
    alpha = alpha or 1
    local c = row.ctrl
    Theme.outline(c.x, c.y, c.width, c.height, c.height / 2, { LINE[1], LINE[2], LINE[3], 0.5 * alpha }, 1.5)
    local font = Theme.font("capsSemi", 12)
    for i, s in ipairs(row.segRects) do
        local o = row.options[i]
        if i == selectedIndex then
            Theme.fill(s.x, s.y, s.width, s.height, s.height / 2, SEG_ON, { alpha = alpha })
            Theme.outline(s.x, s.y, s.width, s.height, s.height / 2, { Theme.colors.goldEdge[1], Theme.colors.goldEdge[2], Theme.colors.goldEdge[3], alpha }, 1)
            Theme.setColor(INK_BTN, alpha)
        else
            if i == hoverIndex then Theme.solid(s.x, s.y, s.width, s.height, s.height / 2, { 0.54, 0.42, 0.2, 0.16 * alpha }) end
            Theme.setColor(INK2, alpha)
        end
        Theme.printTracked(o.label, s.x + s.width / 2, s.y + (s.height - font:getHeight()) / 2, font, 0.5, "center")
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Track centered on cy, value 0..1.
local function drawTrack(track, cy, t, hover, dragging, alpha)
    alpha = alpha or 1
    local x, w = track.x, track.width
    Theme.solid(x, cy - 3, w, 6, 3, { LINE[1], LINE[2], LINE[3], 0.28 * alpha })
    if t > 0 then
        Theme.fill(x, cy - 3, math.max(6, w * t), 6, 3, Theme.stops.gilt, { alpha = alpha })
    end
    local kx = x + w * t
    if hover or dragging then
        love.graphics.setColor(0.83, 0.67, 0.31, 0.3 * alpha)
        love.graphics.circle("fill", kx, cy, 15, 40)
    end
    love.graphics.setColor(0.16, 0.1, 0.04, 0.35 * alpha)
    love.graphics.circle("fill", kx, cy + 2, 9, 32)
    Theme.circle(kx, cy, 9, Theme.stops.goldKnob, { alpha = alpha })
    love.graphics.setColor(0.48, 0.34, 0.09, 0.9 * alpha)
    love.graphics.setLineWidth(1)
    love.graphics.circle("line", kx, cy, 9, 32)
    love.graphics.setColor(1, 1, 1, 1)
end

local function drawSpeaker(cx, cy, muted, hover)
    if hover then Theme.solid(cx - 18, cy - 18, 36, 36, 18, { 0.54, 0.42, 0.2, 0.16 }) end
    Theme.outline(cx - 18, cy - 18, 36, 36, 18, { LINE[1], LINE[2], LINE[3], 0.6 }, 1.5)
    local s = 16 / 24
    local ox, oy = cx - 12 * s, cy - 12 * s
    local function p(x, y) return ox + x * s, oy + y * s end
    Theme.setColor(muted and WARN or INK2)
    love.graphics.setLineWidth(2 * s)
    love.graphics.setLineJoin("bevel")
    local a, b = p(4, 9); local c, d = p(8, 9); local e, f = p(13, 5); local g, h = p(13, 19); local i, j = p(8, 15); local k, l = p(4, 15)
    love.graphics.polygon("line", a, b, c, d, e, f, g, h, i, j, k, l)
    if muted then
        local x1, y1 = p(16, 9); local x2, y2 = p(22, 15)
        love.graphics.line(x1, y1, x2, y2)
        love.graphics.line(x1, y2, x2, y1)
    else
        local acx, acy = p(13, 12)
        love.graphics.arc("line", "open", acx, acy, 4.5, -math.pi / 3.2, math.pi / 3.2, 10)
        love.graphics.arc("line", "open", acx, acy, 8, -math.pi / 3.2, math.pi / 3.2, 12)
    end
    love.graphics.setLineJoin("miter")
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

local function chevron(cx, cy, dir, alpha)
    Theme.setColor(INK2, alpha)
    love.graphics.setLineWidth(2)
    love.graphics.line(cx - 3 * dir, cy - 6, cx + 3 * dir, cy, cx - 3 * dir, cy + 6)
    love.graphics.setLineWidth(1)
end

local function drawStepper(row, label, atStart, atEnd, hoverSide, alpha)
    alpha = alpha or 1
    local c = row.ctrl
    Theme.solid(c.x, c.y, c.width, c.height, 12, PAPER, alpha)
    if hoverSide then
        local hx = hoverSide < 0 and c.x or (c.x + c.width / 2)
        Theme.withMask(function()
            love.graphics.rectangle("fill", c.x, c.y, c.width, c.height, 12, 12)
        end, function()
            love.graphics.setColor(0.54, 0.42, 0.2, 0.1)
            love.graphics.rectangle("fill", hx, c.y, c.width / 2, c.height)
        end)
    end
    Theme.outline(c.x, c.y, c.width, c.height, 12, { EDGE[1], EDGE[2], EDGE[3], alpha }, 1.5)
    chevron(c.x + 18, c.y + c.height / 2, -1, (atStart and 0.25 or 1) * alpha)
    chevron(c.x + c.width - 18, c.y + c.height / 2, 1, (atEnd and 0.25 or 1) * alpha)
    local font = Theme.font("medium", 16)
    Theme.setColor(INK, alpha)
    Theme.print(label, c.x + c.width / 2, c.y + (c.height - font:getHeight()) / 2 - 1, font, "center")
    love.graphics.setColor(1, 1, 1, 1)
end

local SWATCHES = {
    { key = "healthy", label = "Healthy" }, { key = "hurt", label = "Hurt" }, { key = "critical", label = "Critical" },
    { key = "boss", label = "Boss" }, { key = "valid", label = "Can build" }, { key = "blocked", label = "Blocked" },
}

local function drawSwatches(y)
    local gap = 8
    local w = (CX1 - CX0 - gap * (#SWATCHES - 1)) / #SWATCHES
    local font = Theme.font("italic", 14)
    for i, s in ipairs(SWATCHES) do
        local x = CX0 + (i - 1) * (w + gap)
        Theme.solid(x, y, w, 20, 6, Theme.cv(s.key))
        Theme.outline(x, y, w, 20, 6, { 0.2, 0.13, 0.06, 0.35 }, 1)
        Theme.setColor(MUTED)
        Theme.print(s.label, x + w / 2, y + 22, font, "center")
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Paper key cap like the spec's <kbd>. Returns the width.
local function drawKeycap(label, x, y, h, size)
    return Theme.keycap(label, x, y, { paper = true, height = h, size = size or 12, minWidth = h })
end

-- Label (Cinzel) with an italic note under it, vertically centered on cy.
local function drawLabel(label, note, cy, alpha, noteColor, maxW)
    local lf, nf = Theme.font("caps", 15), Theme.font("italic", 15)
    Theme.setColor(INK, alpha)
    Theme.print(label, CX0, cy - 20, lf, "left")
    if note then
        Theme.setColor(noteColor or MUTED, alpha)
        local lines = Theme.wrap(note, nf, maxW or 300)
        Theme.print(lines[1] or note, CX0, cy + 1, nf, "left")
    end
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

function SettingsState:transform()
    if self.frozen then return self.frozen[1], self.frozen[2], self.frozen[3] end
    return Theme.designTransform()
end

function SettingsState:toDesign(x, y)
    local s, ox, oy = self:transform()
    return (x - ox) / s, (y - oy) / s
end

function SettingsState:draw()
    if self.previousState and self.previousState.draw then
        self.previousState:draw()
    end

    local W, H = love.graphics.getDimensions()
    local ease = 1
    if not Theme.reduceMotion() then
        local t = math.min(1, self.t / 0.18)
        ease = 1 - (1 - t) ^ 3
    end
    love.graphics.setColor(0.055, 0.04, 0.025, 0.72 * ease)
    love.graphics.rectangle("fill", 0, 0, W, H)

    local s, ox, oy = self:transform()
    Theme.setFontScale(s)
    love.graphics.push()
    love.graphics.translate(ox, oy + (1 - ease) * 14 * s)
    love.graphics.scale(s, s)

    local mx, my = self:toDesign(love.mouse.getPosition())
    local hit = (not self.drag) and self:hitAt(mx, my) or nil

    self:drawFrame(hit)
    if self.tab == "controls" then
        self:drawControls(hit)
    else
        self:drawRows(hit)
    end
    self:drawFooter(hit)
    self:drawFocus()

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

function SettingsState:drawFrame(hit)
    Theme.shadow(DX, DY, DW, DH, 26, { alpha = 0.6, spread = 26, offsetY = 18 })
    Theme.parchment(DX, DY, DW, DH, 26, { shadow = false, hairlineInset = 8,
        hairlineColor = { EDGE[1], EDGE[2], EDGE[3], 0.5 } })

    -- Tab column tint, clipped to the dialog's rounded corner
    Theme.withMask(function()
        love.graphics.rectangle("fill", DX + 1, DY + 1, DW - 2, DH - 2, 25, 25)
    end, function()
        love.graphics.setColor(138 / 255, 106 / 255, 50 / 255, 0.1)
        love.graphics.rectangle("fill", DX, DY, NAV_W, FOOT_Y - DY)
    end)
    lineColor(0.25)
    love.graphics.line(DX + NAV_W, DY + 10, DX + NAV_W, FOOT_Y)
    love.graphics.line(DX + 10, FOOT_Y, DX + DW - 10, FOOT_Y)

    Theme.setColor(INK)
    Theme.print("Settings", DX + 28, DY + 30, Theme.font("display", 24), "left")

    local font = Theme.font("capsSemi", 14)
    for _, t in ipairs(self.tabRects) do
        local selected = t.id == self.tab
        local hover = hit and hit.id == "tab:" .. t.id
        if selected then
            Theme.solid(t.x, t.y, t.width, t.height, 23, { 240 / 255, 210 / 255, 122 / 255, 0.45 })
            Theme.outline(t.x, t.y, t.width, t.height, 23, SEG_ON[3], 1.5)
        elseif hover then
            Theme.solid(t.x, t.y, t.width, t.height, 23, { 0.54, 0.42, 0.2, 0.12 })
        end
        Theme.setColor(selected and INK_BTN or INK2)
        Theme.printTracked(t.name, t.x + 16, t.y + (t.height - font:getHeight()) / 2, font, 0.6, "left")
        -- Diamond marks a tab with unsaved changes
        if self:changesIn(t.id) > 0 then
            Theme.diamond(t.x + t.width - 18, t.y + t.height / 2, 4, LINK)
        end
    end

    -- Key hints at the bottom of the tab column
    local hy = FOOT_Y - 64
    local hf = Theme.font("italic", 14)
    local w = drawKeycap("Esc", DX + 28, hy, 22, 11)
    Theme.setColor(MUTED)
    Theme.print("Cancel", DX + 28 + w + 8, hy + 1, hf, "left")
    w = drawKeycap("Enter", DX + 28, hy + 28, 22, 11)
    Theme.setColor(MUTED)
    Theme.print("Change", DX + 28 + w + 8, hy + 29, hf, "left")
    love.graphics.setColor(1, 1, 1, 1)
end

function SettingsState:drawRows(hit)
    local hoverRow = hit and hit.row
    for i, r in ipairs(self.rows) do
        local disabled = self:isDisabled(r)
        local alpha = disabled and 0.45 or 1
        local hover = hoverRow == r and not disabled
        local k = r.kind
        if k == "heading" then
            Theme.setColor(MUTED)
            Theme.printTracked("GAMEPLAY", CX0, r.y + 14, Theme.font("caps", 11), 2.2, "left")
            lineColor(0.35)
            love.graphics.line(CX0 + 96, r.y + 21, CX1, r.y + 21)
        else
            local note, noteColor = r.note, nil
            if disabled and r.disabledNote then
                note = r.disabledNote
            elseif r.id == "windowMode" or r.id == "resolution" or r.id == "vsync" then
                if self:windowPending(r.id) then note, noteColor = "Takes effect when you press Apply", LINK end
            end
            local maxW = (r.ctrl and r.ctrl.x or CX1) - CX0 - 18
            if r.kind == "toggle" then maxW = maxW - 30 end
            drawLabel(r.label, note, r.cy, disabled and 0.6 or 1, noteColor, maxW)

            local v = self:get(r)
            if k == "toggle" then
                drawToggle(r.ctrl, v and true or false, hover, alpha)
            elseif k == "seg" then
                drawSeg(r, optionIndex(r, v), hover and hit.part == "seg" and hit.index or nil, alpha)
            elseif k == "slider" then
                local t = (clamp(v or r.min, r.min, r.max) - r.min) / (r.max - r.min)
                drawTrack(r.track, r.cy, t, hover and hit.part == "track", self.drag and self.drag.row == r, alpha)
                Theme.setColor(INK, alpha)
                Theme.print(percent(v), CX1, r.cy - 10, Theme.font("caps", 14), "right")
            elseif k == "volume" then
                local muted = (v or 0) <= 0
                drawSpeaker(r.mute.x + 18, r.cy, muted, hover and hit.part == "mute")
                drawTrack(r.track, r.cy, clamp(v or 0, 0, 1), hover and hit.part == "track", self.drag and self.drag.row == r, muted and 0.6 or 1)
                Theme.setColor(INK)
                Theme.print(muted and "Off" or percent(v), CX1, r.cy - 10, Theme.font("caps", 14), "right")
            elseif k == "stepper" then
                local idx = optionIndex(r, v)
                local label = idx > 0 and r.options[idx].label
                if not label then
                    label = type(v) == "table" and ((v[1] or "?") .. " × " .. (v[2] or "?")) or tostring(v)
                end
                local side = hover and (hit.part == "prev" and -1 or hit.part == "next" and 1) or nil
                drawStepper(r, label, idx <= 1, idx >= #r.options, side, alpha)
                if r.swatches then drawSwatches(r.y + 62) end
            elseif k == "button" then
                Theme.ghostButton(r.ctrl, r.button, { onLight = true, size = 12, hover = hover and hit.part == "button" })
            end

            -- Hairline between rows
            local nxt = self.rows[i + 1]
            if nxt and nxt.kind ~= "heading" then
                lineColor(0.2)
                love.graphics.line(CX0, r.y + r.h, CX1, r.y + r.h)
            end
        end
    end
end

function SettingsState:drawControls(hit)
    -- Column heads
    local hf = Theme.font("caps", 11)
    Theme.setColor(MUTED)
    Theme.printTracked("ACTION", CX0, CY0 + 6, hf, 1.8, "left")
    Theme.printTracked("KEY", CX0 + 316, CY0 + 6, hf, 1.8, "left")
    Theme.printTracked("GAMEPAD", CX0 + 426, CY0 + 6, hf, 1.8, "left")
    lineColor(0.35)
    love.graphics.line(CX0, CY0 + 26, CX1, CY0 + 26)

    -- Scrolling rows, clipped to the view
    local sx1, sy1 = love.graphics.transformPoint(CX0 - 14, self.viewTop)
    local sx2, sy2 = love.graphics.transformPoint(CX1 + 20, self.viewBot)
    love.graphics.setScissor(math.floor(sx1), math.floor(sy1), math.ceil(sx2 - sx1), math.ceil(sy2 - sy1))

    local nameFont, noteFont, padFont = Theme.font("medium", 17), Theme.font("body", 14), Theme.font("medium", 15)
    for i, r in ipairs(self.rows) do
        if r.y + r.h >= self.viewTop and r.y <= self.viewBot then
            local id = r.action.id
            local listening = self.listening == id
            local hover = hit and hit.row == r
            if listening then
                Theme.solid(r.rect.x, r.y + 1, r.rect.width, r.h - 2, 12, { BLUE[1], BLUE[2], BLUE[3], 0.1 })
            elseif hover then
                Theme.solid(r.rect.x, r.y + 1, r.rect.width, r.h - 2, 12, { 0.54, 0.42, 0.2, 0.07 })
            end
            local note = self.notes[id]
            Theme.setColor(INK)
            Theme.print(r.action.name, CX0, r.y + (note and 3 or (r.h - nameFont:getHeight()) / 2), nameFont, "left")
            if note then
                Theme.setColor(note.kind == "warn" and WARN or LINK)
                Theme.print(note.text, CX0, r.y + 23, noteFont, "left")
            end
            -- Key cap
            local ky = r.y + 8
            if listening then
                local kf = Theme.font("caps", 12)
                local text = "Press a key"
                local kw = kf:getWidth(text) + 18
                Theme.outline(CX0 + 316 - 3, ky - 3, kw + 6, 34, 10, { BLUE[1], BLUE[2], BLUE[3], 0.35 }, 3)
                Theme.solid(CX0 + 316, ky, kw, 28, 7, BLUE)
                love.graphics.setColor(1, 1, 1, 1)
                Theme.print(text, CX0 + 316 + kw / 2, ky + (28 - kf:getHeight()) / 2, kf, "center")
            else
                drawKeycap(Input.label(id), CX0 + 316, ky, 28)
            end
            Theme.setColor(INK2)
            Theme.print(Input.padLabel(id), CX0 + 426, r.y + (r.h - padFont:getHeight()) / 2, padFont, "left")
            Theme.ghostButton(r.btn, listening and "Cancel" or "Rebind",
                { onLight = true, size = 11, hover = hover and hit.part == "btn" })
            if i < #self.rows then
                lineColor(0.2)
                love.graphics.line(CX0, r.y + r.h, CX1, r.y + r.h)
            end
        end
    end
    love.graphics.setScissor()

    -- Scroll bar
    if self.maxScroll > 0 then
        local viewH = self.viewBot - self.viewTop
        local total = viewH + self.maxScroll
        local th = math.max(30, viewH * viewH / total)
        local ty = self.viewTop + (viewH - th) * (self.scroll / self.maxScroll)
        Theme.solid(CX1 + 14, self.viewTop, 4, viewH, 2, { LINE[1], LINE[2], LINE[3], 0.15 })
        Theme.solid(CX1 + 14, ty, 4, th, 2, { LINE[1], LINE[2], LINE[3], 0.55 })
        -- soft fade where rows continue
        if self.scroll < self.maxScroll then
            Theme.fill(CX0 - 10, self.viewBot - 16, CX1 - CX0 + 20, 16, 0,
                { { 0.91, 0.84, 0.68, 0 }, { 0.91, 0.84, 0.68, 0.85 } })
        end
    end

    -- Footer line
    local ff = Theme.font("italic", 15)
    if self.listening then
        Theme.setColor(BLUE)
        Theme.print("Press the new key for " .. Input.name(self.listening) .. ". Esc cancels.", CX0, CY1 - 22, ff, "left")
    else
        Theme.setColor(MUTED)
        Theme.print("Press F1 in battle to see every key. Gamepad buttons follow the controller you use.", CX0, CY1 - 22, ff, "left")
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function SettingsState:drawFooter(hit)
    local reset, cancel, apply = self.footer[1], self.footer[2], self.footer[3]
    local rf = Theme.font("capsSemi", 12)
    local hoverReset = hit and hit.id == reset.id
    Theme.setColor(hoverReset and Theme.hex("#4A3210") or LINK)
    local tw = Theme.printTracked("RESET THIS TAB", reset.x + 6, reset.y + (reset.height - rf:getHeight()) / 2, rf, 1, "left")
    love.graphics.setLineWidth(1)
    love.graphics.line(reset.x + 6, reset.y + reset.height / 2 + 9, reset.x + 6 + tw, reset.y + reset.height / 2 + 9)

    local text
    if self.notice then
        Theme.setColor(LINK, math.min(1, self.notice.t))
        text = self.notice.text
    else
        local n = self:changeCount()
        Theme.setColor(MUTED)
        text = n == 0 and "No unsaved changes" or (n == 1 and "1 unsaved change" or (n .. " unsaved changes"))
    end
    Theme.print(text, cancel.x - 16, cancel.y + 12, Theme.font("italic", 16), "right")

    Theme.ghostButton(cancel, cancel.label, { onLight = true, size = 13, semi = true, hover = hit and hit.id == cancel.id })
    Theme.giltButton(apply, apply.label, { size = 13, disabled = apply.disabled, hover = hit and hit.id == apply.id and not apply.disabled })
    love.graphics.setColor(1, 1, 1, 1)
end

function SettingsState:drawFocus()
    if not Input.navigating() then return end
    local it = self.focus:current()
    if not it or it.disabled then return end
    if it.clip then
        local sx1, sy1 = love.graphics.transformPoint(CX0 - 20, self.viewTop - 6)
        local sx2, sy2 = love.graphics.transformPoint(CX1 + 20, self.viewBot + 6)
        love.graphics.setScissor(math.floor(sx1), math.floor(sy1), math.ceil(sx2 - sx1), math.ceil(sy2 - sy1))
        Theme.focusRing(it, it.radius)
        love.graphics.setScissor()
    else
        Theme.focusRing(it, it.radius)
    end
end

------------------------------------------------------------------------
-- Hit testing
------------------------------------------------------------------------

-- What is under a design-space point: { id, kind, row, part, index } or nil.
function SettingsState:hitAt(x, y)
    for _, t in ipairs(self.tabRects) do
        if Theme.hit(t, x, y) then return { id = "tab:" .. t.id, kind = "tab", tab = t.id } end
    end
    for _, b in ipairs(self.footer) do
        if Theme.hit(b, x, y) then return { id = b.id, kind = "foot", button = b } end
    end
    if self.tab == "controls" then
        if y < self.viewTop or y > self.viewBot then return nil end
        for _, r in ipairs(self.rows) do
            if Theme.hit(r.btn, x, y) or Theme.hit(r.keyRect, x, y) then
                return { id = r.focus.id, kind = "bind", row = r, part = "btn", tick = r.focus.id .. ":btn" }
            end
            if Theme.hit(r.rect, x, y) then return { id = r.focus.id, kind = "bind", row = r } end
        end
        return nil
    end
    for _, r in ipairs(self.rows) do
        if r.kind ~= "heading" and Theme.hit(r.rect, x, y) then
            local h = { id = r.focus.id, kind = "row", row = r }
            local k = r.kind
            if k == "seg" then
                for i, s in ipairs(r.segRects) do
                    if Theme.hit(s, x, y) then h.part, h.index = "seg", i end
                end
            elseif k == "slider" then
                if Theme.hit(r.ctrl, x, y) then h.part = "track" end
            elseif k == "volume" then
                if Theme.hit(r.mute, x, y) then h.part = "mute"
                elseif x >= r.track.x - 12 and x <= r.track.x + r.track.width + 12 and math.abs(y - r.cy) <= 16 then h.part = "track" end
            elseif k == "stepper" then
                if Theme.hit(r.ctrl, x, y) then h.part = (x < r.ctrl.x + r.ctrl.width / 2) and "prev" or "next" end
            elseif k == "button" then
                if Theme.hit(r.ctrl, x, y) then h.part = "button" end
            elseif k == "toggle" then
                h.part = "toggle"
            end
            h.tick = h.id .. ":" .. tostring(h.part) .. ":" .. tostring(h.index)
            return h
        end
    end
    return nil
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function SettingsState:setSliderFromX(row, x)
    local t = clamp((x - row.track.x) / row.track.width, 0, 1)
    local min, max = row.min or 0, row.max or 1
    local step = row.step or 0.01
    local v = clamp(roundTo(min + t * (max - min), step), min, max)
    if not same(v, self:get(row)) then
        self:set(row, v)
        if row.kind == "volume" then self.muteMemory[row.id] = nil end
    end
end

function SettingsState:mousepressed(x, y, button)
    if button ~= 1 then return end
    x, y = self:toDesign(x, y)
    local h = self:hitAt(x, y)

    if self.listening then
        -- Clicking anywhere (including Cancel on the row) stops listening
        self:stopListening()
        return
    end
    if not h then return end
    if h.kind == "tab" then
        self:setTab(h.tab)
        self.focus:setById(h.id)
        return
    end
    if h.kind == "foot" then
        if h.button.disabled then Sfx.play("error"); return end
        Sfx.play("click")
        h.button.action()
        return
    end
    local r = h.row
    if h.kind == "bind" then
        self.focus:setById(h.id)
        if h.part == "btn" then self:startListening(r.action.id) end
        return
    end
    if self:isDisabled(r) then return end
    self.focus:setById(h.id)
    local k = r.kind
    if k == "seg" and h.index then
        if not same(self:get(r), r.options[h.index].value) then
            self:set(r, r.options[h.index].value)
        end
        Sfx.play("click")
    elseif k == "toggle" then
        self:activateRow(r)
    elseif (k == "slider" or k == "volume") and h.part == "track" then
        self.drag = { row = r }
        if r.id == "uiScale" then
            -- Hold the dialog still while its own scale changes under the mouse
            local s, ox, oy = Theme.designTransform()
            self.frozen = { s, ox, oy }
        end
        self:setSliderFromX(r, x)
    elseif k == "volume" and h.part == "mute" then
        self:toggleMute(r)
    elseif k == "stepper" and h.part then
        self:adjust(r, h.part == "prev" and -1 or 1)
    elseif k == "button" and h.part == "button" then
        self:activateRow(r)
    end
    self:layout()
end

function SettingsState:mousereleased(x, y, button)
    if button ~= 1 or not self.drag then return end
    local r = self.drag.row
    self.drag = nil
    self.frozen = nil
    if r.kind == "volume" then
        if VOLUME_CUES[r.id] then Sfx.play(VOLUME_CUES[r.id]) end
    else
        Sfx.play("click")
    end
    self:layout()
end

function SettingsState:mousemoved(x, y, dx, dy)
    x, y = self:toDesign(x, y)
    if self.drag then
        self:setSliderFromX(self.drag.row, x)
        return
    end
    if dx == 0 and dy == 0 then return end
    local h = self:hitAt(x, y)
    self.hoverTick(h and (h.tick or h.id) or nil)
    if h and not self.listening then self.focus:hover(h.id) end
end

function SettingsState:wheelmoved(_, wy)
    if self.tab ~= "controls" or (self.maxScroll or 0) <= 0 then return end
    self.scroll = clamp(self.scroll - wy * BIND_H, 0, self.maxScroll)
    self:layout()
end

function SettingsState:focusTab()
    self.focus:setById("tab:" .. self.tab)
    Sfx.play("hover")
end

function SettingsState:keypressed(key)
    if self.listening then
        if key == "escape" then
            self:stopListening()
        else
            self:bindKey(key)
        end
        return
    end

    if key == "escape" then
        self:cancel()
        return
    end

    local cur = self.focus:current()
    if cur and (key == "left" or key == "right") then
        local dir = key == "left" and -1 or 1
        if cur.isTab then
            if dir > 0 then
                -- Into the tab's first row
                for _, r in ipairs(self.rows) do
                    if r.focus and not r.focus.disabled then
                        self.focus:setById(r.focus.id)
                        self:scrollIntoView(r)
                        Sfx.play("hover")
                        break
                    end
                end
            end
            return
        end
        if cur.row then
            if cur.adjust and cur.adjust(dir) then
                self:layout()
                return
            end
            -- Nothing further to change that way: left goes back to the tabs
            if dir < 0 then self:focusTab() end
            return
        end
    end

    local before = cur
    if self.focus:keypressed(key) then
        local now = self.focus:current()
        -- Up/down along the tab column switches tabs
        if now and now.isTab and before and before.isTab and now ~= before and (key == "up" or key == "down") then
            self:setTab(now.id:sub(5), true)
            self.focus:setById(now.id)
        end
        if now and now.row then self:scrollIntoView(now.row) end
        self:layout()
    end
end

return SettingsState
