-- stat_tab: the Stats tab of the champion screen (systems/stat_panel.lua),
-- driven through the real mouse, keyboard and gamepad handlers.
-- Run with: love . --test stat_tab
return function(T)
    local check = T.check
    local Gamestate = require 'libs.hump.gamestate'
    local Save = require 'systems.save'
    local Stats = require 'systems.stats'
    local Heroes = require 'data.heroes'
    local HeroLevel = require 'systems.hero_level'
    local Theme = require 'systems.theme'
    local StatPanel = require 'systems.stat_panel'

    Save.setCurrentSlot(1)
    Save.updateFactionSelection("radiant")
    Save.updateHeroSelection("galahad")
    local function profile() return Save.getCurrentProfile() end
    profile().heroXp = { galahad = HeroLevel.total(5), celestia = HeroLevel.total(3) }
    profile().pointsRate = Stats.POINTS_PER_LEVEL

    local function open(faction, id, mode)
        local s = require('states.hero_select').new()
        s:setup(faction or "radiant", id or "galahad", mode or "change")
        Gamestate.switch(s)
        return s
    end
    -- Design point to window pixels, the reverse of Theme.toDesign
    local x0, y0 = Theme.toDesign(0, 0)
    local x1, y1 = Theme.toDesign(100, 100)
    local function px(rect)
        return (rect.x + rect.width / 2 - x0) * 100 / (x1 - x0), (rect.y + rect.height / 2 - y0) * 100 / (y1 - y0)
    end
    local function item(s, id)
        for _, it in ipairs(s.focus.items) do if it.id == id then return it end end
    end
    local function down(s, id) local x, y = px(assert(item(s, id), "no button " .. id)); love.mousepressed(x, y, 1) end
    local function up(s, id) local x, y = px(assert(item(s, id), "no button " .. id)); love.mousereleased(x, y, 1) end
    local function click(s, id) down(s, id); if item(s, id) then up(s, id) else love.mousereleased(0, 0, 1) end end
    local function frames(s, t) for _ = 1, math.floor(t * 60 + 0.5) do s:update(1 / 60) end end
    local function onDisk() return Save.readProfile(1) end

    -- 1. opens on Overview; the tab shows Auto's build without plus or minus
    local s = open()
    check(s.tab == "overview" and not item(s, "stat:auto"), "opens on Overview")
    click(s, "tab:stats")
    local p = s.panel
    check(s.tab == "stats" and p.auto and Stats.total(p.spent) == 40, "Stats: Auto on, 40 points placed at level 5")
    check(not item(s, "stat:plus:sta") and not item(s, "stat:clear"), "Auto on: no plus, minus or Take back all")
    check(p:pointsText() == "40 points, placed for you", p:pointsText())
    frames(s, 2)
    check(profile().heroStats == nil and profile().heroAuto == nil, "looking changes nothing in the save")

    -- 2. Auto off keeps its build; Take back all; plus, minus
    click(s, "stat:auto")
    check(not p.auto and Stats.total(p.spent) == 40 and p.spent.str == 16, "Auto off starts from Auto's build")
    click(s, "stat:clear")
    check(Stats.total(p.spent) == 0 and p:pointsText() == "40 of 40 points to place", "Take back all: " .. p:pointsText())
    click(s, "stat:plus:sta")
    check(p.spent.sta == 1 and p:unspent() == 39, "plus places one point")
    click(s, "stat:minus:sta"); click(s, "stat:minus:sta")
    check(p.spent.sta == nil and p:unspent() == 40, "minus takes it back, and stops at none")

    -- 3. holding repeats, stops on release, and stops at the cap
    down(s, "stat:plus:haste")
    frames(s, StatPanel.HOLD_DELAY - 0.1)
    check(p.spent.haste == 1, "no repeat before the delay")
    frames(s, 0.5)
    local held = p.spent.haste
    check(held > 4 and held < 12, "a held plus repeats: " .. held)
    up(s, "stat:plus:haste"); frames(s, 0.5)
    check(p.spent.haste == held, "and stops on release")
    down(s, "stat:plus:haste"); frames(s, 3)
    check(p.spent.haste == Stats.SECONDARY_CAP and p.held == nil, "Haste stops at " .. Stats.SECONDARY_CAP)
    up(s, "stat:plus:haste")
    down(s, "stat:plus:crit")
    local ax, ay = px(item(s, "stat:plus:ward"))
    love.mousemoved(ax, ay, 0, 0); frames(s, 1)
    check(p.spent.crit == 1, "sliding off a held button lets go")
    love.mousereleased(ax, ay, 1)
    local isDown = love.keyboard.isDown
    love.keyboard.isDown = function(...) for _, k in ipairs({ ... }) do if k == "lshift" then return true end end return false end
    click(s, "stat:plus:sta")
    check(p.spent.sta == 5, "Shift places 5")
    for _ = 1, 4 do click(s, "stat:plus:sta") end
    check(p.spent.sta == 19 and p:unspent() == 0, "never more than the points there are: " .. p.spent.sta)
    love.keyboard.isDown = isDown
    check(p:pointsText() == "All 40 points placed", p:pointsText())

    -- 4. saved when idle, used in battle, kept while Auto is on
    frames(s, StatPanel.SAVE_AFTER + 0.1)
    local d = onDisk()
    check(d and d.heroStats and d.heroStats.galahad.sta == 19 and d.heroAuto.galahad == false, "saved a moment after the last change")
    local g = require('states.game').new()
    g:setup(require('utils.selection').resolveFaction("radiant"), "galahad", "sunlit_meadows")
    check(g.hero.spent.sta == 19 and g.hero.spent.haste == 20, "the next battle uses the build")
    click(s, "stat:auto")
    check(p.auto and p.spent.str == 16, "Auto on again: Auto's build")
    click(s, "stat:auto")
    check(not p.auto and p.spent.sta == 19 and p.spent.haste == 20, "Auto off again: the player's build is back")

    -- 5. every way out saves: another champion, the other tab, leaving
    click(s, "stat:minus:sta")
    click(s, "hero:2")
    check(profile().heroStats.galahad.sta == 18 and p.hero.id == "celestia" and p.auto and p.level == 3, "switching champion saves and loads theirs")
    click(s, "hero:1"); click(s, "stat:minus:sta"); click(s, "tab:overview")
    check(profile().heroStats.galahad.sta == 17 and s.text.unspent == 2, "back to Overview saves")
    check((s.text.strikeNote or ""):find("2 stat points to place in Stats") ~= nil, tostring(s.text.strikeNote))
    click(s, "tab:stats"); click(s, "stat:minus:sta")
    s:goBack()
    check(onDisk().heroStats.galahad.sta == 16, "Back saves")

    -- 6. Show all: the other main stats, by class
    local function rowsOf(panel) local out = {}; for _, l in ipairs(panel.lines) do out[l.stat] = true end; return out, #panel.lines end
    s = open(); click(s, "tab:stats"); p = s.panel
    local r, n = rowsOf(p)
    check(n == 9 and r.str and not r.agi and not r.int, "a Tank's nine stats")
    click(s, "stat:all")
    r, n = rowsOf(p)
    check(n == 11 and r.agi and r.int, "Show all: all eleven")
    local fx = Stats.effects(p.hero, p.spent)
    check(p:line("int", fx) == "+1% healing, no damage", "Intellect heals for Galahad: " .. p:line("int", fx))
    check(p:line("agi", fx) == "No effect; damage comes from Strength", p:line("agi", fx))
    click(s, "stat:plus:agi")
    check(p.spent.agi == nil, "a stat with no effect takes no points")
    click(s, "stat:plus:int"); click(s, "stat:all")
    r, n = rowsOf(p)
    check(p.spent.int == 1 and n == 10 and r.int, "a stat with points in it stays in view")
    s:goBack()
    local works = {}
    for _, f in ipairs({ "radiant", "shadow", "twilight" }) do
        for _, h in ipairs(Heroes.forFaction(f)) do
            for _, k in ipairs({ "str", "agi", "int" }) do
                if k ~= Stats.main(h) then
                    local a, b = Stats.effects(h, {}), Stats.effects(h, { [k] = 10 })
                    check(math.abs(a.damage - b.damage) < 1e-9, h.id .. ": " .. k .. " adds no damage")
                    if Stats.helps(h, k) then works[#works + 1] = h.id .. ":" .. k end
                end
            end
        end
    end
    check(table.concat(works, " ") == "galahad:int", "only Galahad gains from another main stat: " .. table.concat(works, " "))

    -- 7. keyboard: reach and press; Enter held repeats
    s = open(); p = s.panel
    s.focus:setById("tab:stats"); love.keypressed("return"); love.keyreleased("return")
    check(s.tab == "stats", "Enter opens the tab")
    love.keypressed("down")
    check(s.focus:current().id:find("^stat:") ~= nil, "Down goes into the tab: " .. s.focus:current().id)
    s.focus:setById("stat:minus:haste"); love.keypressed("right")
    check(s.focus:current().id == "stat:plus:haste", "Right: minus to plus")
    love.keypressed("down")
    check(s.focus:current().id == "stat:plus:mastery", "Down: the next stat: " .. s.focus:current().id)
    local before = p.spent.mastery or 0
    love.keypressed("return"); frames(s, 0.6); love.keyreleased("return")
    local after = p.spent.mastery or 0
    frames(s, 0.5)
    check(after > before + 1 and (p.spent.mastery or 0) == after, "Enter held repeats and lets go: " .. before .. " to " .. after)

    -- 8. gamepad: A presses, held repeats
    s.focus:setById("stat:minus:mastery")
    love.gamepadpressed(nil, "a"); frames(s, 0.6); love.gamepadreleased(nil, "a")
    local low = p.spent.mastery or 0
    frames(s, 0.5)
    check(low < after - 1 and (p.spent.mastery or 0) == low, "A held takes points back: " .. after .. " to " .. low)
    love.keypressed("escape")
    check(Gamestate.current() ~= s, "Escape leaves")

    -- 9. a new campaign's level 1 champion, every champion drawn both ways
    s = open("shadow", "malachi", "new"); click(s, "tab:stats")
    check(s.panel:pointsText() == "10 points with each new level", s.panel:pointsText())
    click(s, "stat:auto"); click(s, "stat:plus:sta")
    check(Stats.total(s.panel.spent) == 0, "level 1 has nothing to place")
    local W, H = love.graphics.getDimensions()
    local canvas = love.graphics.newCanvas(W, H)
    for _, f in ipairs({ "radiant", "shadow", "twilight" }) do
        s = open(f)
        click(s, "tab:stats"); click(s, "stat:all")
        for i, h in ipairs(s.heroes) do
            s:pick(i)
            local ok, err = pcall(function()
                love.graphics.setCanvas({ canvas, stencil = true })
                s:draw(); s:mousemoved(W / 2, H / 2)
            end)
            love.graphics.setCanvas()
            check(ok, h.id .. ": the tab draws" .. (ok and "" or ": " .. tostring(err)))
        end
    end
end
