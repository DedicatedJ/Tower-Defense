-- screens: every screen in states/ opens, updates, draws something and
-- closes again (Escape, or Return where Escape does nothing), and the screen
-- it lands on draws too. Catches a screen that errors on open, on its first
-- frames or on the way out.
-- Run with: love . --test screens
return function(T)
    local check = T.check
    local Gamestate = require 'libs.hump.gamestate'
    local Save = require 'systems.save'
    local Selection = require 'utils.selection'

    -- A campaign with a faction and champion picked, as after onboarding
    Save.setCurrentSlot(1)
    Save.updateFactionSelection("radiant")
    Save.updateHeroSelection("galahad")

    local W, H = love.graphics.getDimensions()
    local canvas = love.graphics.newCanvas(W, H)

    -- Draws the current screen into a cleared canvas; returns ok, err and
    -- whether any pixel was drawn
    local function drawCurrent()
        local st = Gamestate.current()
        love.graphics.push("all")
        love.graphics.setCanvas({ canvas, stencil = true })
        love.graphics.clear(0, 0, 0, 0)
        local ok, err = xpcall(function() st:draw() end, debug.traceback)
        love.graphics.setCanvas()
        love.graphics.pop()
        if not ok then return false, err, false end
        local data = canvas:newImageData()
        local drawn = false
        for y = 0, H - 1, 16 do
            for x = 0, W - 1, 16 do
                local _, _, _, a = data:getPixel(x, y)
                if a > 0 then drawn = true break end
            end
            if drawn then break end
        end
        data:release()
        return true, nil, drawn
    end

    local function tick(n)
        for _ = 1, n or 5 do
            local st = Gamestate.current()
            if st.update then st:update(1 / 60) end
        end
    end

    local function newBattle()
        local g = require('states.game').new()
        g:setup(Selection.resolveFaction("radiant"), "galahad", "sunlit_meadows")
        return g
    end

    -- name, how to open it (returns the state), push (overlay) or switch
    local SCREENS = {
        { "splash",         function() return require('states.splash').new(require('states.menu').new()) end },
        { "menu",           function() return require('states.menu').new() end },
        { "load_game",      function() return require('states.load_game').new() end },
        { "onboarding",     function() return require('states.onboarding').new({ slot = 1 }) end },
        { "faction_select", function() return require('states.faction_select').new() end },
        { "hero_select",    function() return require('states.hero_select').new() end },
        { "hub",            function() return require('states.hub').new() end },
        { "level_select",   function() return require('states.level_select').new() end },
        { "shop",           function() return require('states.shop').new() end },
        { "tower_upgrade",  function() return require('states.tower_upgrade').new() end },
        { "achievement",    function() return require('states.achievement').new() end },
        { "prestige",       function() return require('states.prestige').new() end },
        { "credits",        function() return require('states.credits').new() end, true },
        { "settings",       function() return require('states.settings').new() end, true },
        { "tutorial",       function() return require('states.tutorial').new({}) end, true },
        { "confirm",        function() return require('states.confirm').new({
                                title = "Test", message = "Are you sure?", confirmLabel = "Yes", cancelLabel = "No",
                                onConfirm = function() end }) end, true },
        { "game",           newBattle },
        { "pause",          function() return require('states.pause').new(Gamestate.current()) end, true },
    }

    local menu = require('states.menu').new()
    for _, s in ipairs(SCREENS) do
        local name, open, overlay = s[1], s[2], s[3]
        -- Overlays open over the menu (pause over a battle)
        local ok, err = xpcall(function()
            if name == "pause" then Gamestate.switch(newBattle()) elseif overlay then Gamestate.switch(menu) end
            local st = open()
            if overlay then Gamestate.push(st) else Gamestate.switch(st) end
            tick(5)
        end, debug.traceback)
        check(ok, name .. ": opens and updates" .. (ok and "" or (": " .. tostring(err))))
        if ok then
            local screen = Gamestate.current()
            local dok, derr, drawn = drawCurrent()
            check(dok, name .. ": draws without error" .. (dok and "" or (": " .. tostring(derr))))
            check(drawn, name .. ": draws something")

            -- Close: Escape; a screen that stays (splash waits for any key)
            -- gets Return as well
            local cok, cerr = xpcall(function()
                screen:keypressed("escape")
                tick(2)
                if Gamestate.current() == screen then screen:keypressed("return"); tick(2) end
            end, debug.traceback)
            check(cok, name .. ": closes without error" .. (cok and "" or (": " .. tostring(cerr))))
            check(Gamestate.current() ~= screen, name .. ": Escape leaves it")
            local aok, aerr = drawCurrent()
            check(aok, name .. ": the screen after it draws" .. (aok and "" or (": " .. tostring(aerr))))
        end
    end
    -- Leave no battle running for the next suite
    Gamestate.switch(require('states.menu').new())
end
