-- Key bindings and input device tracking.
--
--   Input.is(key, "callWave")     true when key is bound to that action
--   Input.keyFor("callWave")      bound key (string)
--   Input.label("callWave")       key as shown to players ("Space")
--   Input.bind(action, key)       rebinds; returns the action that already
--                                 used the key (it is swapped), or nil
--   Input.resetAll()
--   Input.lastDevice              "mouse" | "keyboard" | "gamepad"
--   Input.navigating()            true when the focus ring should show
--
-- Bindings persist through systems/prefs.lua ("keybinds").

local Prefs = require 'systems.prefs'

local Input = {}

-- Order is the order shown in Settings > Controls.
Input.actions = {
    { id = "pause",     name = "Pause",                 key = "escape", pad = "Start" },
    { id = "callWave",  name = "Call next wave",        key = "space",  pad = "Y" },
    { id = "speed",     name = "Game speed",            key = "f",      pad = "RB" },
    { id = "ability1",  name = "Hero ability 1",        key = "q",      pad = "LB" },
    { id = "ability2",  name = "Hero ability 2",        key = "w",      pad = "Not mapped" },
    { id = "ability3",  name = "Hero ability 3",        key = "e",      pad = "Not mapped" },
    { id = "hero",      name = "Select champion",       key = "h",      pad = "Not mapped" },
    { id = "supply1",   name = "Use Repair Kit",        key = "r",      pad = "Not mapped" },
    { id = "supply2",   name = "Use Freeze Potion",     key = "t",      pad = "Not mapped" },
    { id = "upgrade",   name = "Upgrade tower",         key = "u",      pad = "Not mapped" },
    { id = "sell",      name = "Sell tower",            key = "s",      pad = "X" },
    { id = "nextTower", name = "Next tower on the map", key = "tab",    pad = "RS" },
    { id = "keyHelp",   name = "Key reference",         key = "f1",     pad = "Back" },
    { id = "tower1",    name = "Armory slot 1",         key = "1",      pad = "Not mapped" },
    { id = "tower2",    name = "Armory slot 2",         key = "2",      pad = "Not mapped" },
    { id = "tower3",    name = "Armory slot 3",         key = "3",      pad = "Not mapped" },
    { id = "tower4",    name = "Armory slot 4",         key = "4",      pad = "Not mapped" },
    { id = "tower5",    name = "Armory slot 5",         key = "5",      pad = "Not mapped" },
    { id = "tower6",    name = "Armory slot 6",         key = "6",      pad = "Not mapped" },
}

local byId = {}
for _, a in ipairs(Input.actions) do byId[a.id] = a end

-- Keys that can never be rebound (menus rely on them).
Input.reserved = { ["return"] = true, kpenter = true, f11 = true, up = true, down = true, left = true, right = true }

Input.lastDevice = "mouse"

local function binds()
    local b = Prefs.get("keybinds")
    if type(b) ~= "table" then b = {}; Prefs.set("keybinds", b) end
    return b
end

function Input.keyFor(action)
    local b = binds()
    return b[action] or (byId[action] and byId[action].key)
end

function Input.is(key, action)
    return key ~= nil and Input.keyFor(action) == key
end

-- Which action uses this key (nil if none).
function Input.actionFor(key)
    for _, a in ipairs(Input.actions) do
        if Input.keyFor(a.id) == key then return a.id end
    end
end

local NAMES = {
    escape = "Esc", space = "Space", ["return"] = "Enter", tab = "Tab", backspace = "Backspace",
    lshift = "Shift", rshift = "Shift", lctrl = "Ctrl", rctrl = "Ctrl", lalt = "Alt", ralt = "Alt",
    up = "Up", down = "Down", left = "Left", right = "Right",
}

function Input.keyName(key)
    if not key then return "" end
    if NAMES[key] then return NAMES[key] end
    if key:match("^f%d+$") then return key:upper() end
    if key:match("^kp") then return "Num " .. key:sub(3) end
    if #key == 1 then return key:upper() end
    return key:sub(1, 1):upper() .. key:sub(2)
end

function Input.label(action)
    return Input.keyName(Input.keyFor(action))
end

function Input.padLabel(action)
    return byId[action] and byId[action].pad or ""
end

function Input.name(action)
    return byId[action] and byId[action].name or action
end

-- Rebind. If another action had the key, it takes this action's old key.
-- Returns the swapped action id (or nil). Refuses reserved keys (returns false).
function Input.bind(action, key)
    if Input.reserved[key] then return false end
    local b = binds()
    local old = Input.keyFor(action)
    local other = Input.actionFor(key)
    if other and other ~= action then b[other] = old end
    b[action] = key
    Prefs.set("keybinds", b)
    return other ~= action and other or nil
end

function Input.resetAll()
    Prefs.set("keybinds", {})
end

-- Device tracking (main.lua calls these).
function Input.noteKey() Input.lastDevice = "keyboard" end
-- Touch screens drive the mouse handlers too; Input.touch says the last
-- press came from a finger (no hover, so screens show what a hover would).
-- Mouse events the system makes from a touch arrive right after it and do
-- not clear the flag.
Input.touch = false
local lastTouch = -1
local function now() return love.timer and love.timer.getTime() or 0 end
function Input.noteMouse()
    Input.lastDevice = "mouse"
    if Input.touch and now() - lastTouch > 0.6 then Input.touch = false end
end
function Input.noteTouch()
    Input.lastDevice = "mouse"
    Input.touch = true
    lastTouch = now()
end
function Input.notePad() Input.lastDevice = "gamepad" end

-- Should a focus ring be drawn?
function Input.navigating()
    return Prefs.get("focusOutline") == "always" or Input.lastDevice ~= "mouse"
end

-- Gamepad buttons are translated to keys so every screen works with a pad.
-- "@action" means "whatever key that action is bound to".
Input.padToKey = {
    a = "return", b = "escape", x = "@sell", y = "@callWave",
    start = "@pause", back = "@keyHelp",
    dpup = "up", dpdown = "down", dpleft = "left", dpright = "right",
    leftshoulder = "@ability1", rightshoulder = "@speed",
    rightstick = "@nextTower",
}

function Input.keyForPad(button)
    local k = Input.padToKey[button]
    if not k then return nil end
    if k:sub(1, 1) == "@" then return Input.keyFor(k:sub(2)) end
    return k
end

return Input
