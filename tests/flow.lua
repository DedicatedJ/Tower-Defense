-- flow: every route between screens, walked by calling what each button
-- calls, then checking which screen is on top and that it draws at 1280x720.
-- Mirrors the routes table on the screen flow board. Screens that are
-- designed but not built yet are listed at the end as "planned, not walked".
-- Run with: love . --test flow
return function(T)
    local check = T.check
    local Gamestate = require 'libs.hump.gamestate'
    local Save = require 'systems.save'
    local Selection = require 'utils.selection'
    Save.setCurrentSlot(1)
    Save.updateFactionSelection("radiant")
    Save.updateHeroSelection("galahad")
    local fac = Selection.resolveFaction("radiant")

    -- Screen module -> name
    local M = {}
    for _, n in ipairs({ "splash", "menu", "load_game", "onboarding", "faction_select", "hero_select", "hub",
        "level_select", "shop", "tower_upgrade", "prestige", "settings", "tutorial", "achievement", "credits",
        "confirm", "game", "pause", "story_card", "boss_fight" }) do
        M[require('states.' .. n)] = n
    end
    local function name() return M[getmetatable(Gamestate.current())] or "?" end
    local function tick(n)
        for _ = 1, n or 3 do
            local s = Gamestate.current()
            if s.update then s:update(1 / 60) end
        end
    end
    local canvas = love.graphics.newCanvas(1280, 720)
    local function draws()
        love.graphics.push("all")
        love.graphics.setCanvas({ canvas, stencil = true })
        local ok, err = pcall(function() Gamestate.current():draw() end)
        love.graphics.setCanvas()
        love.graphics.pop()
        return ok, err
    end
    local routes = 0
    -- from: makes the screen to start on (nil: stay on the current one)
    local function route(label, from, act, want)
        routes = routes + 1
        local ok, err = pcall(function()
            if from then Gamestate.switch(from()); tick() end
            act(Gamestate.current()); tick()
        end)
        local got = ok and name() or ("error: " .. tostring(err))
        local dok, derr = draws()
        check(ok and got == want and dok, string.format("%-44s -> %-14s got %s%s", label, want, got,
            dok and "" or (" draw: " .. tostring(derr))))
    end
    local function new(n, ...)
        local a = { ... }
        return function()
            local s = require('states.' .. n).new(a[3])
            if s.setup and #a > 0 then s:setup(a[1], a[2], a[4]) end
            return s
        end
    end
    local menu = new("menu")
    local hub = new("hub", fac, "galahad")
    local function game()
        local g = require('states.game').new()
        g:setup(fac, "galahad", "sunlit_meadows")
        return g
    end
    local function paused()
        local g = game()
        Gamestate.switch(g)
        tick()
        return require('states.pause').new(g)
    end

    -- Title and menu
    route("Splash: any key", function() return require('states.splash').new(require('states.menu').new()) end,
        function(s) s:keypressed("space"); tick(120) end, "menu")
    route("Menu: Continue (no saved battle)", menu, function(s) s:continueGame() end, "hub")
    route("Menu: New Game", menu, function(s) s:startNewGame() end, "load_game")
    route("Menu: Load Game", menu, function(s) s:loadGame() end, "load_game")
    for _, o in ipairs({ { "openSettings", "settings" }, { "openTutorial", "tutorial" },
        { "openAchievements", "achievement" }, { "openCredits", "credits" }, { "quitGame", "confirm" } }) do
        route("Menu: " .. o[1], menu, function(s) s[o[1]](s) end, o[2])
        route("  " .. o[2] .. ": Escape", nil, function(s) s:keypressed("escape"); tick(30) end, "menu")
    end

    -- New campaign
    route("Chronicle: Back", new("load_game"), function(s) s:goBack() end, "menu")
    route("Chronicle: load slot 1", new("load_game"), function(s) s:loadProfile(1) end, "hub")
    route("Chronicle: new campaign in slot 3", new("load_game"), function(s) s:createNewGame(3) end, "onboarding")
    local function onboarding() return require('states.onboarding').new({ slot = 3 }) end
    route("Onboarding: Back", onboarding, function(s) s:goBack() end, "load_game")
    route("Onboarding: training offer (ropes)", onboarding, function(s) s:choose("ropes") end, "tutorial")
    route("  Field manual closed", nil, function(s) s:keypressed("escape"); tick(30) end, "faction_select")
    route("Onboarding: skip training", onboarding, function(s) s:choose("skip") end, "faction_select")
    Save.setCurrentSlot(1)
    route("Faction Select: Back", new("faction_select"), function(s) s:goBack() end, "menu")
    route("Faction Select: Choose Champion", new("faction_select"), function(s) s:confirm() end, "hero_select")
    route("Champion (new): March", new("hero_select", fac, "galahad", nil, "new"), function(s) s:confirm() end, "hub")
    route("Champion (new): Back", new("hero_select", fac, "galahad", nil, "new"), function(s) s:goBack() end,
        "faction_select")
    route("Champion (change): Back", new("hero_select", fac, "galahad", nil, "change"), function(s) s:goBack() end,
        "hub")

    -- Hub
    route("Hub: March to Battle", hub, function(s) s:goToLevelSelect() end, "level_select")
    route("Hub: Tower Upgrades", hub, function(s) s:goToTowerUpgrades() end, "tower_upgrade")
    route("Hub: Shop", hub, function(s) s:goToShop() end, "shop")
    route("Hub: Prestige", hub, function(s) s:goToPrestige() end, "prestige")
    route("Hub: champion card", hub, function(s) s:goToChampion() end, "hero_select")
    route("Hub: settings gear", hub, function(s) s:openSettings() end, "settings")
    route("  Settings: Escape", nil, function(s) s:keypressed("escape"); tick(30) end, "hub")
    route("Hub: Back", hub, function(s) s:goBack() end, "menu")
    route("Battlefield: Back", new("level_select", fac, "galahad"), function(s) s:goBack() end, "hub")
    -- First attempt: the story card comes first; once seen, straight to battle
    local function forgetStory()
        local p = Save.getCurrentProfile()
        if p then p.storySeen = nil end
    end
    route("Battlefield: start (first attempt)", function()
        forgetStory(); return new("level_select", fac, "galahad")()
    end, function(s) s:startLevel() end, "story_card")
    route("  Story card: March", nil, function(s) s:keypressed("return") end, "game")
    route("Battlefield: start (card seen)", new("level_select", fac, "galahad"), function(s) s:startLevel() end, "game")
    route("Battlefield: start, Story card: Skip", function()
        forgetStory(); return new("level_select", fac, "galahad")()
    end, function(s) s:startLevel(); tick(); Gamestate.current():keypressed("escape") end, "game")
    route("Shop: Back", new("shop", fac, "galahad"), function(s) s:goBack() end, "hub")
    route("Tower Upgrades: Back", new("tower_upgrade", fac, "galahad"), function(s) s:goBack() end, "hub")
    route("Prestige: Back", new("prestige", fac, "galahad"), function(s) s:goBack() end, "hub")
    route("Prestige: Begin", new("prestige", fac, "galahad"), function(s) s.ready = true; s:begin() end, "confirm")
    route("  Prestige confirm: Stay (Escape)", nil, function(s) s:keypressed("escape") end, "prestige")

    -- Battle and pause
    route("Battle: Escape", game, function(s) s:keypressed("escape") end, "pause")
    route("  Pause: Resume", nil, function(s) s:resumeGame() end, "game")
    route("Battle: F1 key help", game, function(s)
        s:keypressed("f1")
        check(s.showKeys, "  key help card shown")
    end, "game")
    route("Pause: Settings", paused, function(s) s:openSettings() end, "settings")
    route("Pause: Save and Quit", paused, function(s) s:saveAndQuit() end, "menu")
    route("Menu: Continue (saved battle)", menu, function(s) s:continueGame() end, "game")
    local function pushPause(s)
        Gamestate.switch(s.previousState)
        Gamestate.push(s)
        s:confirmAbandon()
    end
    route("Pause: Abandon Battle", paused, pushPause, "confirm")
    route("  Abandon: Keep Fighting (default)", nil, function(s) s:keypressed("return") end, "pause")
    route("Pause: Abandon Battle, Abandon chosen", paused, function(s)
        pushPause(s)
        tick()
        Gamestate.current():choose(true)
    end, "level_select")

    -- Results
    local R = require 'systems.battle_results'
    for _, v in ipairs({ { true, "next", "level_select" }, { true, "replay", "game" }, { true, "hub", "hub" },
        { false, "retry", "game" }, { false, "battlefields", "level_select" }, { false, "hub", "hub" } }) do
        route((v[1] and "Victory: " or "Defeat: ") .. v[2], game, function(s)
            s:gameOver(v[1]); tick(200)
            local found = false
            for _, b in ipairs(R.buttons(s)) do
                if b.id == v[2] then found = true; b.action() end
            end
            assert(found, "no button " .. v[2])
        end, v[3])
    end

    -- Boss fight (map 3, Celestial Citadel)
    local function bossFight()
        local g = require('states.game').new()
        g:setup(fac, "galahad", "celestial_citadel")
        Gamestate.switch(g)
        g.wave = g.maxWaves
        g.waveInProgress = true
        g:waveCleared()
        return Gamestate.current()
    end
    -- the party picked with the defaults
    local function bossReady()
        local s = bossFight()
        s:pickDefaults()
        return s
    end
    route("Battle: last wave of Celestial Citadel", game, function() bossFight() end, "boss_fight")
    route("  Boss fight: Escape pauses", nil, function(s)
        s:keypressed("escape")
        check(s.mode == "pause", "  boss fight paused")
    end, "boss_fight")
    route("  Boss pause: Resume", nil, function(s) s:pauseChoice("resume") end, "boss_fight")
    route("  Boss pause: Save and Quit", nil, function(s) s:pauseChoice("quit") end, "menu")
    route("Menu: Continue (boss fight saved)", menu, function(s) s:continueGame() end, "boss_fight")
    route("Boss pause: Abandon", bossFight, function(s) s:pauseChoice("abandon") end, "confirm")
    route("  Abandon: Abandon chosen", nil, function(s) s:choose(true) end, "level_select")
    local function bossLost()
        local s = bossReady()
        -- the others already down, the lead at 1 health (a partner could heal it)
        for k, m in ipairs(s.fight.party) do
            if k == 1 then m.hp = 1 else m.hp, m.down = 0, true end
        end
        s.fight.shield = 0
        s.fight.boss.skip = false
        s.fight.boss.force = "quake"
        s:playRound({ kind = "attack", target = 0 })
        check(s.fight.result == "loss", "  the party falls")
        return s
    end
    route("Boss defeat: Fight Again", bossLost, function(s) s:fightAgain() end, "boss_fight")
    route("Boss defeat: Hub", bossLost, function(s) s:toHub() end, "hub")
    route("Boss victory: Continue (results scroll)", bossReady, function(s)
        s.fight.boss.hp = 1
        s:playRound({ kind = "attack", target = 0 })
        s:claimWin()
        check(Gamestate.current().isGameOver, "  results scroll after the boss")
    end, "game")
    require('systems.battle_save').clear()

    print(string.format("  %d routes walked", routes))
    -- Designed in docs/DESIGN.md, not built yet; walked once they exist
    for _, p in ipairs({
        "World map (homeland node, faction roads 4 to 6, maps 7 to 15, Back to Hub)",
        "Boss fights on maps 9, 12 and 15 (bosses not made yet)",
        "Story card between World map and Battle (maps 7 and later)",
        "Map 6 Victory -> World map with map 7 highlighted",
        "Abandon on maps 7 and later -> World map",
    }) do
        print("  planned, not walked: " .. p)
    end
end
