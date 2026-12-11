local Error = {}

-- Error types
Error.TYPES = {
    SYSTEM = "SYSTEM",
    INFO = "INFO",
    GAME = "GAME",
    UI = "UI",
    SAVE = "SAVE",
    LOAD = "LOAD",
    NETWORK = "NETWORK"
}

-- Error messages
Error.MESSAGES = {
    -- System errors
    [Error.TYPES.SYSTEM] = {
        MAP_LOAD_FAILED = "The battlefield could not be loaded: %s",
        INIT_FAILED = "Failed to initialize system: %s",
        RESOURCE_MISSING = "Required resource missing: %s",
        INVALID_STATE = "Invalid game state: %s",
        INVALID_OPERATION = "Invalid operation: %s"
    },
    
    -- Game errors
    [Error.TYPES.GAME] = {
        MISSING_FEATURE = "%s is not available yet",
        DEFAULT_FACTION = "No faction chosen, using a default",
        INCOMPLETE_FACTION = "Faction data incomplete, using its name",
        NO_SAVE_FOUND = "No saved game to continue",
        NO_LEVELS = "No battlefields found for %s",
        MISSING_FACTION = "Faction not found: %s",
        INVALID_TOWER = "Invalid tower type: %s",
        INVALID_ENEMY = "Invalid enemy type: %s",
        INVALID_WAVE = "Invalid wave configuration: %s",
        INVALID_MAP = "Invalid map configuration: %s",
        INSUFFICIENT_RESOURCES = "Insufficient resources for %s",
        INVALID_PLACEMENT = "Invalid tower placement at (%d, %d)",
        MISSING_TOWERS = "%s"
    },
    
    -- UI errors
    [Error.TYPES.UI] = {
        ELEMENT_NOT_FOUND = "UI element not found: %s",
        INVALID_INPUT = "Invalid input: %s",
        RENDER_FAILED = "Failed to render UI element: %s"
    },
    
    -- Save errors
    [Error.TYPES.SAVE] = {
        SETTINGS_SAVE_FAILED = "Settings could not be saved: %s",
        PROFILE_SAVE_FAILED = "Your progress could not be saved: %s",
        DIRECTORY_MISSING = "Save folder missing: %s",
        DELETE_FAILED = "Could not delete the save: %s",
        SAVE_FAILED = "Failed to save game: %s",
        INVALID_SAVE_DATA = "Invalid save data: %s",
        SAVE_CORRUPTED = "Save file corrupted: %s"
    },
    
    -- Load errors
    [Error.TYPES.LOAD] = {
        MISSING_FILE = "File not found: %s",
        SETTINGS_LOAD_FAILED = "Settings could not be loaded: %s",
        PROFILE_READ_FAILED = "Save slot %s could not be read",
        PROFILE_LOAD_FAILED = "Save slot %s could not be loaded",
        PROFILE_DECODE_FAILED = "Save slot %s is damaged",
        INVALID_DATA = "Invalid save data: %s",
        LOAD_FAILED = "Failed to load game: %s",
        FILE_NOT_FOUND = "Save file not found: %s",
        VERSION_MISMATCH = "Save file version mismatch: %s"
    },
    
    -- Network errors
    [Error.TYPES.NETWORK] = {
        CONNECTION_FAILED = "Failed to connect: %s",
        TIMEOUT = "Operation timed out: %s",
        INVALID_RESPONSE = "Invalid server response: %s"
    }
}

-- Error handling function
function Error.handle(errorType, message, ...)
    -- Unknown types or codes fall back to the raw message instead of crashing
    local template = (Error.MESSAGES[errorType] or {})[message] or tostring(message)
    local ok, formattedMessage = pcall(string.format, template, ...)
    if not ok then
        formattedMessage = tostring(message)
    end
    
    -- Log error
    print(string.format("[%s] %s", errorType, formattedMessage))
    
    -- Show error to user
    if love.graphics then
        -- Create error notification
        if not Error.notifications then
            Error.notifications = {}
        end
        
        table.insert(Error.notifications, {
            message = formattedMessage,
            type = errorType,
            time = 0,
            duration = 5 -- seconds
        })
    end
end

-- Assert function with error handling
function Error.assert(condition, errorType, message, ...)
    if not condition then
        Error.handle(errorType, message, ...)
        return false
    end
    return true
end

-- Calls f() safely. On failure the error is logged; it is shown to the
-- player only when a type and message code are given (one toast, never two:
-- callers that toast on their own pass neither).
--   local ok, result = Error.pcall(f [, errorType, code])
function Error.pcall(f, errorType, code)
    local success, result = pcall(f)
    if not success then
        print("[error] " .. tostring(result))
        if errorType and code then Error.handle(errorType, code, tostring(result)) end
        return false, result
    end
    return true, result
end

-- Update error notifications
function Error.update(dt)
    if not Error.notifications then return end
    
    for i = #Error.notifications, 1, -1 do
        local notification = Error.notifications[i]
        notification.time = notification.time + dt
        
        if notification.time >= notification.duration then
            table.remove(Error.notifications, i)
        end
    end
end

-- Draw notifications as glass toasts at the top center of the window.
local TYPE_COLORS = {
    SYSTEM  = { 1, 0.62, 0.56 },
    INFO    = { 0.93, 0.88, 0.76 },
    GAME    = { 0.96, 0.83, 0.47 },
    UI      = { 0.56, 0.88, 0.48 },
    SAVE    = { 0.6, 0.78, 1 },
    LOAD    = { 0.6, 0.78, 1 },
    NETWORK = { 0.85, 0.7, 1 },
}

-- Types that are notices, not problems
local NOTICE_TYPES = { INFO = true }

function Error.draw()
    if not Error.notifications or #Error.notifications == 0 then return end
    local Theme = require('systems.theme')
    local font = Theme.font("medium", 15)
    local maxW = math.min(620, love.graphics.getWidth() - 80)
    local cx = love.graphics.getWidth() / 2
    local y = 14

    for _, n in ipairs(Error.notifications) do
        local alpha = math.min(1, n.time / 0.2, (n.duration - n.time) / 1)
        alpha = math.max(0, alpha)
        local text = Theme.ellipsize(n.message, font, maxW - 56)
        local w = font:getWidth(text) + 56
        local h = 34
        local x = cx - w / 2
        local c = TYPE_COLORS[n.type] or TYPE_COLORS.SYSTEM

        Theme.solid(x, y, w, h, h / 2, { 0.12, 0.08, 0.05, 0.9 * alpha })
        Theme.outline(x, y, w, h, h / 2, { c[1], c[2], c[3], 0.55 * alpha }, 1)
        -- a problem gets a circled "!", a notice a plain dot (shape, not only color)
        love.graphics.setColor(c[1], c[2], c[3], alpha)
        if NOTICE_TYPES[n.type] then
            love.graphics.circle("fill", x + 20, y + h / 2, 4, 16)
        else
            local ix, iy = x + 20, y + h / 2
            love.graphics.setLineWidth(1.6)
            love.graphics.circle("line", ix, iy, 7, 20)
            love.graphics.line(ix, iy - 3.5, ix, iy + 1)
            love.graphics.circle("fill", ix, iy + 3.6, 1.1, 8)
            love.graphics.setLineWidth(1)
        end
        Theme.setColor(Theme.colors.textBright, alpha)
        Theme.print(text, x + 34, y + h / 2 - font:getHeight() / 2 - 1, font)

        y = y + h + 8
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Shows a plain message as a toast (type defaults to SYSTEM; INFO for
-- notices that are not failures).
function Error.show(message, errorType)
    errorType = errorType or Error.TYPES.SYSTEM
    local text = tostring(message)
    print(string.format("[%s] %s", errorType, text))
    if love.graphics then
        Error.notifications = Error.notifications or {}
        table.insert(Error.notifications, { message = text, type = errorType, time = 0, duration = 5 })
    end
end

return Error 