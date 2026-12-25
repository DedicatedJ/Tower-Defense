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
        { "hero_creator",   function() return require('states.hero_creator').new({ faction = "radiant" }) end },
        { "hub",            function() return require('states.hub').new() end },
        { "level_select",   function() return require('states.level_select').new() end },
        { "world_map",      function() return require('states.world_map').new() end },
        { "shop",           function() return require('states.shop').new() end },
        { "tower_upgrade",  function() return require('states.tower_upgrade').new() end },
        { "achievement",    function() return require('states.achievement').new() end },
        { "prestige",       function() return require('states.prestige').new() end },
        { "bestiary",       function() local b = require('states.bestiary').new(); b:setup("radiant", "galahad"); return b end },
        { "credits",        function() return require('states.credits').new() end, true },
        { "settings",       function() return require('states.settings').new() end, true },
        { "tutorial",       function() return require('states.tutorial').new({}) end, true },
        { "confirm",        function() return require('states.confirm').new({
                                title = "Test", message = "Are you sure?", confirmLabel = "Yes", cancelLabel = "No",
                                onConfirm = function() end }) end, true },
        { "ending",         function()
                                local g = newBattle()
                                return require('states.ending').new("radiant", function() Gamestate.switch(g) end)
                            end },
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
    -- Choose a Battlefield, every faction map at every text size: the name shows
    -- whole on its card, the panel's best result stays clear of the key hints
    -- and the March button, and every foe has its plural name (not its id)
    do
        local LevelSelect = require 'states.level_select'
        local Prefs = require 'systems.prefs'
        local Theme = require 'systems.theme'
        local Waves = require 'data.waves'
        local was = Prefs.get("textSize")
        for _, size in ipairs({ "standard", "large", "largest" }) do
            Prefs.set("textSize", size)
            for _, f in ipairs({ "radiant", "shadow", "twilight" }) do
                local st = LevelSelect.new()
                st:setup(f)
                Gamestate.switch(st)
                check(#st.levelCards == 6, f .. ": six battlefield cards (" .. #st.levelCards .. ")")
                for _, card in ipairs(st.levelCards) do
                    local l = card.level
                    st:selectLevel(l, true)
                    local ok, err = drawCurrent()
                    local limit = st:panelLimit(st.panelNoHints)
                    check(ok and st.panelBottom <= limit, l.name .. " panel fits, text " .. size .. " ("
                        .. tostring(ok and st.panelBottom or err) .. " of " .. limit .. ")")
                    if size ~= "largest" then check(st.panelCut == 0, l.name .. ": every foe's powers show, text " .. size) end
                    check(LevelSelect.DIFFICULTY_WORDS[l.difficulty or 1] ~= nil, l.name .. " has a difficulty word")
                    local room = st:cardRect(card).width - 28 - 6
                        - Theme.font("caps", 13):getWidth(Theme.roman(l.index) .. ".")
                    check(LevelSelect.nameFont(l.name, room, 16, 14):getWidth(l.name) <= room, l.name .. " fits its card")
                    for _, foe in ipairs(size == "standard" and Waves.roster(l.id, l.waves) or {}) do
                        check(LevelSelect.FOE_STYLE[foe.type] ~= nil, l.name .. ": " .. foe.type .. " has a panel name")
                    end
                end
            end
        end
        -- The World map: labels clear of each other and inside the painting,
        -- and the panel fits, on every map at every text size
        for _, size in ipairs({ "standard", "large", "largest" }) do
            Prefs.set("textSize", size)
            local st = require('states.world_map').new()
            st:setup("radiant")
            Gamestate.switch(st)
            check(#st.levelCards == 9, "world map: nine maps (" .. #st.levelCards .. ")")
            for i, card in ipairs(st.levelCards) do
                st:selectLevel(card.level, true)
                local ok, err = drawCurrent()
                check(ok and st.panelBottom <= st:panelLimit(st.panelNoHints), card.level.name .. " panel fits, text " .. size
                    .. " (" .. tostring(ok and st.panelBottom or err) .. ")")
                for j = i + 1, #st.levelCards do
                    local a, b = card.label, st.levelCards[j].label
                    check(a and b and not (a.x < b.x + b.width and b.x < a.x + a.width and a.y < b.y + b.height and b.y < a.y + a.height),
                        card.level.name .. " and " .. st.levelCards[j].level.name .. ": labels apart, text " .. size)
                end
                check(card.label.x >= 40 and card.label.x + card.label.width <= 840, card.level.name .. " label inside the map")
            end
        end
        Prefs.set("textSize", was)
    end

    -- Battle HUD hover: the mouse rests on every HUD box for a frame and the
    -- battle draws. Hover-only text (the next-wave chip's foe names, cards)
    -- runs only here; a bad call in it used to crash the game on hover.
    do
        local g = newBattle()
        Gamestate.switch(g)
        tick(2)
        local ok, err = drawCurrent()
        check(ok, "battle hover: first frame draws" .. (ok and "" or (": " .. tostring(err))))
        local names = {}
        for name, r in pairs(g.ui or {}) do
            if type(r) == "table" and type(r.x) == "number" and type(r.width) == "number" then
                names[#names + 1] = name
            end
        end
        table.sort(names)
        check(#names > 0, "battle hover: the HUD has boxes")
        local hasNext = false
        for _, name in ipairs(names) do hasNext = hasNext or name == "next" end
        check(hasNext, "battle hover: the next-wave chip is among them")
        local realMouse = g.mouseDesign
        for _, name in ipairs(names) do
            local r = g.ui[name]
            if r and type(r.x) == "number" then
                local cx, cy = r.x + r.width / 2, r.y + (r.height or 0) / 2
                g.mouseDesign = function() return cx, cy end
                local hok, herr = xpcall(function() tick(1) end, debug.traceback)
                local dok, derr = drawCurrent()
                local fine = hok and dok
                check(fine, "battle hover: " .. name .. (fine and "" or (": " .. tostring(herr or derr))))
            end
        end
        g.mouseDesign = realMouse
    end

    -- Leave no battle running for the next suite
    Gamestate.switch(require('states.menu').new())
end
