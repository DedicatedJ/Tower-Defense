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
        "confirm", "game", "pause", "story_card", "boss_fight", "world_map", "bestiary", "hero_creator" }) do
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

    -- The hero creator (needs the faction's map 3 won)
    local third = require('data.levels').list("radiant")[3].id
    Save.recordLevelResult(third, { victory = true, lives = 20, maxLives = 20, time = 60, kills = 1, sold = 0 })
    route("Champion (change): Create your own", new("hero_select", fac, "galahad", nil, "change"),
        function(s) s.focus:setById("create"); s:keypressed("return") end, "hero_creator")
    route("  Creator: Back", nil, function(s) s:keypressed("escape") end, "hero_select")
    route("  Creator: Create Champion", function() return require('states.hero_creator').new({ faction = "radiant" }) end,
        function(s) s.focus:setById("save"); s:keypressed("return") end, "hero_select")
    route("  Champion (change): Remake", nil, function(s) s.focus:setById("remake"); s:keypressed("return") end, "hero_creator")
    do  -- the rest of the walk is a campaign without one
        local p = Save.getCurrentProfile()
        p.customHero, p.levelResults[third], p.completedLevels, p.currentLevel = nil, nil, {}, 1
        Save.saveProfile(p, 1)
    end

    -- Hub
    route("Hub: March to Battle", hub, function(s) s:goToLevelSelect() end, "level_select")
    route("Hub: Tower Upgrades", hub, function(s) s:goToTowerUpgrades() end, "tower_upgrade")
    route("Hub: Shop", hub, function(s) s:goToShop() end, "shop")
    route("Hub: Bestiary", hub, function(s) s:goToBestiary() end, "bestiary")
    route("Hub: Bestiary (B)", hub, function(s) s:keypressed("b") end, "bestiary")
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
    route("Bestiary: Back", new("bestiary", fac, "galahad"), function(s) s:goBack() end, "hub")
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

    -- World map: closed until map 6 is won, then maps 7 to 15 one by one
    local Levels = require 'data.levels'
    local WorldMap = require 'states.world_map'
    local worldMap = new("world_map", fac, "galahad")
    local function win(id) Save.recordLevelResult(id, { victory = true, lives = 20, time = 60 }) end
    local function results(levelId, victory, id)
        return function()
            local g = require('states.game').new()
            g:setup(fac, "galahad", levelId)
            Gamestate.switch(g)
            g:gameOver(victory); tick(200)
            for _, b in ipairs(R.buttons(g)) do
                if b.id == id then b.action(); return b.label end
            end
            error("no button " .. id)
        end
    end
    for _, l in ipairs(Levels.list("radiant")) do if l.index <= 5 then win(l.id) end end
    route("Hub: World map closed before map 6", hub, function(s) s:keypressed("w") end, "hub")
    check(not Gamestate.current().worldRect, "  no World Map button before map 6 is won")
    route("Victory on map 6: World Map", game, results("ashen_causeway", true, "next"), "world_map")
    local s = Gamestate.current()
    check(s.selectedLevel.map == 7 and s.selectedLevel.isNew and s:canBegin(), "  map 7 is highlighted and open")
    check(not s.levels[2].unlocked and s.levels[2].lockReason == "Win Ancient Ruins first", "  map 8 waits for map 7")
    route("Hub: World Map", hub, function(st) st:keypressed("w") end, "world_map")
    route("World map: Back", worldMap, function(st) st:goBack() end, "hub")
    route("World map: homeland", worldMap, function(st) st.focus:setById("home"); st:keypressed("return") end, "level_select")
    route("World map: map 13 is locked", worldMap, function(st)
        for i, l in ipairs(st.levels) do check(l.built, "  map " .. 6 + i .. " can be played") end
        check(st.levels[4].lockReason == "Win The Veiled Heights first", "  map 10 waits for map 9")
        st:selectLevel(st.levels[7], true)
        check(st.levels[7].lockReason == "Win The Broken Wardline first", "  map 13 waits for map 12")
        st:tryStart()
    end, "world_map")
    route("World map: start (first attempt)", function() forgetStory(); return worldMap() end,
        function(st) st:startLevel() end, "story_card")
    route("  Story card: March to map 7", nil, function(st) st:keypressed("return") end, "game")
    check(Gamestate.current().levelId == "world_ancient_ruins", "  the battle is map 7")
    route("Pause on map 7: Abandon chosen", function()
        local g = require('states.game').new()
        g:setup(fac, "galahad", "world_ancient_ruins")
        Gamestate.switch(g); tick()
        return require('states.pause').new(g)
    end, function(st)
        pushPause(st); tick()
        check(Gamestate.current().opts.body:find("the World map", 1, true) ~= nil, "  the dialog names the World map")
        Gamestate.current():choose(true)
    end, "world_map")
    route("Defeat on map 7: World Map", game, function()
        check(results("world_ancient_ruins", false, "battlefields")() == "World Map", "  the button says World Map")
    end, "world_map")
    route("Victory on map 7: World Map", game, results("world_ancient_ruins", true, "next"), "world_map")
    check(Gamestate.current().selectedLevel.map == 8, "  map 8 is next")
    route("Victory on map 15: World Map", game, results("world_hollow_throne", true, "next"), "world_map")

    -- Results on the shared maps are kept per faction, their story cards too
    check(Save.isLevelCompleted("world_ancient_ruins"), "Radiant has won map 7")
    Save.updateFactionSelection("shadow")
    check(not Save.isLevelCompleted("world_ancient_ruins") and Save.getLevelResult("world_ancient_ruins") == nil,
        "the same map is not won for Shadow")
    check(not Save.storySeen("world_ancient_ruins"), "nor its story card seen")
    check(not WorldMap.isOpen("shadow"), "Shadow's World map waits for its own map 6")
    for _, l in ipairs(Levels.list("shadow")) do win(l.id) end
    local sh = new("world_map", "shadow", "malachi")()
    check(WorldMap.isOpen("shadow") and sh.levels[1].isNew and not sh.levels[2].unlocked, "Shadow starts the world at map 7")
    Save.updateFactionSelection("radiant")
    check(Save.isLevelCompleted("world_ancient_ruins") and Save.isLevelCompleted("sunlit_meadows"), "Radiant's results are still there")

    -- A saved world battle: a map of the homeland asks before discarding it
    local saved = require('states.game').new()
    saved:setup(fac, "galahad", "world_wilderness")
    Gamestate.switch(saved)
    require('systems.battle_save').write(saved)
    route("Battlefield: start with a world battle saved", new("level_select", fac, "galahad"),
        function(st) st:startLevel() end, "confirm")
    route("World map: resume the saved battle", worldMap, function(st)
        check(st.selectedLevel.id == "world_wilderness", "  the World map starts on the saved map")
        st:startLevel()
    end, "game")
    require('systems.battle_save').clear()

    print(string.format("  %d routes walked", routes))
end
