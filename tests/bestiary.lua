-- bestiary: which foes a campaign has met (systems/bestiary.lua) and the
-- screen that shows them (states/bestiary.lua).
-- Run with: love . --test bestiary
return function(T)
    local check = T.check
    local Save = require 'systems.save'
    local Bestiary = require 'systems.bestiary'
    local BestiaryState = require 'states.bestiary'
    local Enemy = require 'systems.enemy'
    local Story = require 'data.story'
    local Prefs = require 'systems.prefs'
    local Selection = require 'utils.selection'

    Save.setCurrentSlot(1)
    Save.updateFactionSelection("radiant")
    Save.updateHeroSelection("galahad")
    Enemy.init()

    -- Every foe type is in one group, once
    local seen, n = {}, 0
    for _, g in ipairs(Bestiary.GROUPS) do
        for _, t in ipairs(g.foes) do
            check(Enemy.types[t] and Story.bestiary[t] and not seen[t], t .. " has a type and an entry, in one group")
            seen[t], n = true, n + 1
        end
    end
    for t in pairs(Enemy.types) do check(seen[t], t .. " is in the bestiary") end

    -- Met in battle, once, and saved
    local met, total = Bestiary.count()
    check(met == 0 and total == n, "a new campaign has met none of " .. n)
    local g = require('states.game').new()
    g:setup(Selection.resolveFaction("radiant"), "galahad", "sunlit_meadows")
    local writes, save = 0, Save.saveProfile
    Save.saveProfile = function(...) writes = writes + 1; return save(...) end
    g.waveEnemies = { "zombie", "zombie", "zombie" }
    for _ = 1, 3 do g:spawnEnemy() end
    Save.saveProfile = save
    check(Bestiary.met("zombie") and not Bestiary.met("skeleton"), "a zombie on the field is met")
    check(writes == 1, "saved once, not for every zombie (" .. writes .. ")")
    check(Save.readProfile(1).foesMet.zombie == true, "and it is in the save file")

    -- A campaign from before the bestiary: the foes of the battles it has won
    local p = Save.getCurrentProfile()
    p.foesMet = nil
    p.levelResults = { sunlit_meadows = { wins = 1 }, haunted_forest = { wins = 0 }, retired_map = { wins = 2 } }
    Bestiary.sync()
    check(Bestiary.met("zombie") and not Bestiary.met("orc"), "won battles count, lost ones do not")
    p.levelResults = {}
    Bestiary.sync()
    check(Bestiary.met("zombie"), "a prestige keeps what was met")

    -- The screen: nothing about an unmet foe, every page fits at every text size
    local canvas = love.graphics.newCanvas(1280, 720)
    local function draw(s)
        love.graphics.setCanvas({ canvas, stencil = true })
        local ok, err = pcall(s.draw, s)
        love.graphics.reset()
        return ok, tostring(err)
    end
    local Theme = require 'systems.theme'
    local function printed(s)
        local out, print, tracked = {}, Theme.print, Theme.printTracked
        Theme.print = function(t, ...) out[#out + 1] = tostring(t); return print(t, ...) end
        Theme.printTracked = function(t, ...) out[#out + 1] = tostring(t); return tracked(t, ...) end
        draw(s)
        Theme.print, Theme.printTracked = print, tracked
        return table.concat(out, "\n")
    end
    local s = BestiaryState.new()
    s:setup("radiant", "galahad")
    check(s.chosen.met and s.chosen.group.id == "radiant", "it opens on a foe of their own that is met")
    for _, c in ipairs(s.cells) do if c.id == "orc" then s:choose(c) end end
    local text = printed(s)
    check(not text:find(Enemy.types.orc.name, 1, true) and not text:find("HEALTH", 1, true) and text:find("Not met yet", 1, true),
        "an unmet foe shows no name and no numbers")

    p.foesMet = {}
    for t in pairs(Enemy.types) do p.foesMet[t] = true end
    local was = Prefs.get("textSize")
    for _, size in ipairs({ "standard", "large", "largest" }) do
        Prefs.set("textSize", size)
        s = BestiaryState.new()
        s:setup("radiant", "galahad")
        local long = {}
        for _, c in ipairs(s.cells) do
            s:choose(c)
            local ok, err = draw(s)
            if not ok or s.pageBottom > BestiaryState.pageLimit() then
                long[#long + 1] = c.id .. " " .. (ok and math.ceil(s.pageBottom - BestiaryState.pageLimit()) or err)
            end
        end
        check(#long == 0, "every page fits, text " .. size .. ": " .. table.concat(long, ", "))
    end
    Prefs.set("textSize", was)

    -- Keys: the arrows turn the page, Escape goes back to the camp
    local Gamestate = require 'libs.hump.gamestate'
    s = BestiaryState.new()
    s:setup("radiant", "galahad")
    Gamestate.switch(s)
    local first = s.chosen
    s:keypressed("right")
    check(s.chosen ~= first, "an arrow chooses the next foe")
    s:keypressed("escape")
    check(getmetatable(Gamestate.current()) == require('states.hub'), "Escape goes back to the camp")
end
