-- story: data/story.lua matches the game's ids and the project text rules.
-- Every home map has its card and after line, every built champion, faction
-- and ware has its lines, every foe type has a bestiary entry, and no line
-- holds an em dash or en dash.
-- Run with: love . --test story
return function(T)
    local check = T.check
    local Story = require 'data.story'
    local Levels = require 'data.levels'
    local Heroes = require 'data.heroes'
    local Factions = require 'data.factions'
    local Wares = require 'data.wares'
    local Enemy = require 'systems.enemy'
    Enemy.init()

    local function said(s) return type(s) == "string" and s:match("%S") ~= nil end

    -- Levels: every key is a real level; every home map (1 to 3) has both
    for id, text in pairs(Story.levels) do
        check(Levels.get(id) ~= nil, "story level " .. id .. " is in data/levels.lua")
        -- map 15's victory is the ending, which the owner has on hold
        local waits = id == "world_hollow_throne"
        check(said(text.before) and (waits and text.after == nil or not waits and said(text.after)),
            "story level " .. id .. " has a card and " .. (waits and "no after line yet" or "an after line"))
    end
    -- maps 1 to 6 have approved text (maps 5 and 6: owner, 2026-12-22)
    local home, count = 0, {}
    for _, level in ipairs(Levels.all()) do
        local f = level.faction
        if f == "radiant" or f == "shadow" or f == "twilight" then
            count[f] = (count[f] or 0) + 1
            if count[f] <= 6 then
                home = home + 1
                check(Story.levels[level.id] ~= nil, "faction map " .. level.id .. " has story text")
            end
        end
    end
    check(home == 18, "every faction map 1 to 6 has story text: 9 home maps and 9 road maps (" .. home .. ")")

    -- Factions
    for id, text in pairs(Story.factions) do
        check(Factions[id] ~= nil, "story faction " .. id .. " is in data/factions.lua")
        check(said(text.select) and said(text.victory) and said(text.defeat),
            "story faction " .. id .. " has select, victory and defeat lines")
    end
    for _, id in ipairs({ "radiant", "shadow", "twilight" }) do
        check(Story.factions[id] ~= nil, "faction " .. id .. " has story lines")
    end
    check(said(Story.world.victory) and said(Story.world.defeat), "world victory and defeat lines")

    -- Maps 7 to 15: a name and a card each, an after line on all but the
    -- last (it leads to the ending), no name used twice in the campaign, and
    -- the card short enough to read in a few seconds (4 lines)
    local Theme = require 'systems.theme'
    local names, twice, long = {}, {}, {}
    for _, level in ipairs(Levels.all()) do
        if level.faction ~= "default" then names[level.name] = true end
    end
    for n = 7, 15 do
        local m = Story.world.maps[n]
        check(m and said(m.name) and said(m.before) and (n == 15 or said(m.after)), "world map " .. n .. " has its name and text")
        local built = Levels.WORLD[n] and Levels.WORLD[n].name
        check(built == nil or built == m.name, "world map " .. n .. " goes by its approved name")
        if names[m.name] then twice[#twice + 1] = m.name end
        names[m.name] = true
        if #Theme.wrap(m.before, Theme.font("italic", 21), 620 - 96) > 4 then long[#long + 1] = m.name end
    end
    check(#twice == 0, "no campaign map name is used twice: " .. table.concat(twice, ", "))
    check(#long == 0, "every world card fits 4 lines: " .. table.concat(long, ", "))

    -- Champions: every key built, every built champion written
    local built = {}
    for _, h in ipairs(Heroes.list) do built[h.id] = true end
    for id, text in pairs(Story.heroes) do
        check(built[id], "story champion " .. id .. " is in data/heroes.lua")
        check(said(text.question) and said(text.battle) and said(text.victory) and said(text.defeat),
            "story champion " .. id .. " has question, battle, victory and defeat lines")
    end
    for id in pairs(built) do
        check(Story.heroes[id] ~= nil, "champion " .. id .. " has story lines")
    end

    -- Prestige and Quartermaster
    check(said(Story.prestige.screen) and said(Story.prestige.confirm), "prestige lines")
    check(said(Story.quartermaster.greeting), "Quartermaster greeting")
    for id, line in pairs(Story.quartermaster.wares) do
        check(Wares.get(id) ~= nil and said(line), "ware flavor " .. id .. " is a real ware")
    end
    for _, w in ipairs(Wares.list) do
        check(Story.quartermaster.wares[w.id] ~= nil, "ware " .. w.id .. " has flavor")
    end

    -- Bestiary: every key a foe type, every foe type written
    for id, line in pairs(Story.bestiary) do
        check(Enemy.types[id] ~= nil and said(line), "bestiary " .. id .. " is a foe type")
    end
    for id in pairs(Enemy.types) do
        check(Story.bestiary[id] ~= nil, "foe " .. id .. " has a bestiary entry")
    end

    -- Placements (owner, 2026-12-16)
    local Gamestate = require 'libs.hump.gamestate'
    local Save = require 'systems.save'
    local Selection = require 'utils.selection'
    local StoryCard = require 'states.story_card'
    local Results = require 'systems.battle_results'
    Save.setCurrentSlot(1)
    Save.updateFactionSelection("radiant")
    Save.updateHeroSelection("galahad")
    local p = Save.getCurrentProfile(); p.storySeen = nil
    check(StoryCard.due("sunlit_meadows"), "story card due on the first attempt")
    check(not StoryCard.due("training_grounds"), "no card for a map without story text")
    Save.markStorySeen("sunlit_meadows")
    check(not StoryCard.due("sunlit_meadows"), "story card not due once seen")

    local function battle(faction, hero, level, victory)
        local g = require('states.game').new()
        g:setup(Selection.resolveFaction(faction), hero, level)
        Gamestate.switch(g)
        local said
        for _, m in ipairs(g.errorMessages) do
            if m.message:find(Story.heroes[hero].battle, 1, true) then said = m end
        end
        check(said ~= nil and said.kind == "info", hero .. ": battle line shown as a notice")
        g:gameOver(victory)
        Results.prepare(g)
        return g.resultsData
    end
    local d = battle("radiant", "galahad", "sunlit_meadows", true)
    check(d.factionLine == "The dawn holds.", "Radiant victory line")
    check(d.afterLine == Story.levels.sunlit_meadows.after, "map after line on a win")
    check(d.heroLine == nil, "Galahad's victory line left out: same as the Radiant line")
    d = battle("shadow", "malachi", "haunted_forest", false)
    check(d.factionLine == Story.factions.shadow.defeat, "Shadow defeat line")
    check(d.afterLine == nil, "no after line on a defeat")
    check(d.heroLine ~= nil and d.heroLine:find("So. Now I owe.", 1, true) ~= nil, "Malachi's defeat line on the scroll")
    -- Unique map 3 lines: in place of the after line, on a win only
    for hero, hs in pairs(Story.heroes) do
        for levelId in pairs(hs.unique or {}) do
            local lv = Levels.get(levelId)
            check(lv ~= nil, hero .. ": unique line map " .. levelId .. " exists")
        end
    end
    d = battle("radiant", "celestia", "celestial_citadel", true)
    check(d.afterLine == "\"I knew their names. I will say every one of them tonight.\" · Lady Celestia",
        "Celestia's map 3 line replaces the after line")
    d = battle("radiant", "celestia", "celestial_citadel", false)
    check(d.afterLine == nil, "no unique line on a defeat")
    d = battle("radiant", "galahad", "celestial_citadel", true)
    check(d.afterLine == Story.levels.celestial_citadel.after, "Galahad keeps the map's after line on map 3")
    d = battle("shadow", "morgana", "necropolis", true)
    check(d.afterLine and d.afterLine:find("My words could not hold.", 1, true) ~= nil, "Morgana's map 3 line")
    d = battle("twilight", "lyra", "nexus_of_balance", true)
    check(d.afterLine and d.afterLine:find("Who took its song?", 1, true) ~= nil, "Lyra's map 3 line")

    -- World maps 7 to 15: every champion has the map's own last line, by
    -- faction and role, and the scroll with it fits at every text size
    local Prefs = require 'systems.prefs'
    local size0 = Prefs.get("textSize")
    local ROLE = { tank = "tank", healer = "support", bard = "support", melee = "damage", ranged = "damage" }
    local seen, count = {}, 0
    for n = 7, 15 do
        local id
        for _, l in ipairs(require('data.levels').world()) do if l.map == n then id = l.id end end
        local bad = {}
        for _, f in ipairs({ "radiant", "shadow", "twilight" }) do
            for _, r in ipairs({ "tank", "damage", "support" }) do
                local line = Story.world.lines[n][f][r]
                if not said(line) or seen[line] then bad[#bad + 1] = f .. " " .. r end
                seen[line or ""] = true; count = count + 1
            end
            for _, h in ipairs(Heroes.forFaction(f)) do
                local g = require('states.game').new()
                g:setup(Selection.resolveFaction(f), h.id, id)
                g.stats.bounty, g.stats.waveRewards = 900, 200
                g:gameOver(true)
                local want = "\"" .. Story.world.lines[n][f][ROLE[h.class]] .. "\" · " .. h.name
                for _, size in ipairs({ "standard", "large", "largest" }) do
                    Prefs.set("textSize", size)
                    Results.prepare(g)
                    d = g.resultsData
                    if d.heroLine ~= want then bad[#bad + 1] = h.id .. " says something else" end
                    if d.top < 0 or d.top + d.sheetH > 720 then bad[#bad + 1] = h.id .. " does not fit, " .. size .. " " .. math.floor(d.sheetH) end
                end
                Prefs.set("textSize", size0)
            end
        end
        check(#bad == 0, "map " .. n .. ": each champion's own last line, on a scroll that fits " .. table.concat(bad, ", "))
    end
    check(count == 81, "81 champion lines on the world maps")
    d = battle("radiant", "galahad", "world_ancient_ruins", false)
    check(d.heroLine ~= nil and d.heroLine:find(Story.heroes.galahad.defeat, 1, true) ~= nil, "a defeat there keeps the usual line")

    -- The ending: a line for every shot, a home line per faction
    for _, k in ipairs({ "king", "highcrown", "watch" }) do check(said(Story.ending[k]), "ending: " .. k .. " has its line") end
    for _, f in ipairs({ "radiant", "shadow", "twilight" }) do check(said(Story.ending.home[f]), "ending: " .. f .. " has its home line") end

    -- Boss dialog: a real boss, a narration line or the boss's own per moment,
    -- and lines only for that boss's faction's champions (a world boss meets all)
    local Bosses = require 'data.bosses'
    for id, set in pairs(Story.bosses or {}) do
        local def = Bosses.byId[id]
        check(def ~= nil, "boss dialog " .. id .. " is in data/bosses.lua")
        for moment, lines in pairs(set) do
            if moment ~= "partner" then
                check(said(lines[1]) or said(lines.boss), id .. " " .. moment .. " has its narration or the boss's line")
            end
            for who in pairs(lines) do
                if type(who) == "string" and who ~= "boss" then
                    local h = Heroes.get(who)
                    check(h ~= nil and def and (def.faction == "world" or h.faction == def.faction), id .. " " .. moment .. ": " .. who .. " is a " .. tostring(def and def.faction) .. " champion")
                end
            end
        end
        local extra = 0
        for k in pairs(set.defeat or {}) do if k ~= 1 then extra = extra + 1 end end
        check(extra == 0, id .. ": a defeat is narration only")
    end

    -- No em dash or en dash anywhere (project rule)
    local bad = {}
    local function walk(t, path)
        for k, v in pairs(t) do
            local p = path .. "." .. tostring(k)
            if type(v) == "table" then walk(v, p)
            elseif type(v) == "string" and (v:find("\226\128\148", 1, true) or v:find("\226\128\147", 1, true)) then
                bad[#bad + 1] = p
            end
        end
    end
    walk(Story, "story")
    check(#bad == 0, "no em or en dash in story text " .. table.concat(bad, ", "))
end
