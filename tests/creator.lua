-- creator: the player's own champion (owner, 2026-12-25): what the creator
-- offers, when it opens, saving and remaking, and the hero in every place a
-- champion goes: the camp, a battle, a boss fight as lead and as partner.
-- Run with: love . --test creator
return function(T)
    local check, near = T.check, T.near
    local Gamestate = require 'libs.hump.gamestate'
    local Save = require 'systems.save'
    local Creator = require 'data.hero_creator'
    local Custom = require 'systems.custom_hero'
    local Heroes = require 'data.heroes'
    local Hero = require 'systems.hero'
    local HeroLevel = require 'systems.hero_level'
    local Party = require 'systems.party'
    local Selection = require 'utils.selection'
    local FactionArt = require 'data.faction_art'
    local Theme = require 'systems.theme'

    local function top() return getmetatable(Gamestate.current()) end
    local function fresh()
        Save.setCurrentSlot(1)
        Save.startProfile(1, { playerName = "Tester", currentLevel = 1, completedLevels = {}, levelResults = {}, towerUpgrades = {} })
        Save.updateFactionSelection("radiant")
        Save.updateHeroSelection("galahad")
    end
    local function win(n)
        Save.recordLevelResult(require('data.levels').list("radiant")[n].id, { victory = true, lives = 20, maxLives = 20, time = 60, kills = 5, sold = 0 })
    end
    local function spec(over)
        local s = { name = "Winifred", faction = "radiant", class = "tank", sex = "f", look = 2, hair = "long", shade = "light",
            abilities = { "shoulder_charge", "hold_the_gate", "last_stand" } }
        for k, v in pairs(over or {}) do s[k] = v end
        return s
    end

    -- What it offers: every painting, sheet and mask is there, for every look
    for faction, classes in pairs(Creator.looks) do
        for class, looks in pairs(classes) do
            check(#looks == 3 and Creator.start[class], faction .. " " .. class .. ": three looks and starting numbers")
            local missing, sheets = {}, 0
            for _, sex in ipairs(Creator.sexes) do
                for look = 1, #looks do
                    for _, hair in ipairs(Creator.hair) do
                        for _, shade in ipairs(Creator.shades) do
                            local path = Custom.portrait({ faction = faction, class = class, sex = sex.id, look = look, hair = hair.id, shade = shade.id })
                            if not love.filesystem.getInfo(path) then missing[#missing + 1] = path end
                        end
                    end
                    local fig = { figure = Custom.figure({ faction = faction, class = class, sex = sex.id, look = look }), shade = "medium" }
                    for _, folder in ipairs({ "", "fight/", "attack/", "fight/attack/" }) do
                        local large, attack = folder:find("fight") ~= nil, folder:find("attack") ~= nil
                        local sheet = attack and Hero.attackSheet(fig, large) or not attack and Hero.sheet(fig, large)
                        local mask = "sprites/heroes/hair/" .. folder .. fig.figure .. ".png"
                        if sheet and love.filesystem.getInfo(mask) then
                            local m = love.image.newImageData(mask)
                            if m:getWidth() == sheet.image:getWidth() and m:getHeight() == sheet.image:getHeight() then sheets = sheets + 1 end
                            m:release()
                        end
                    end
                end
            end
            check(#missing == 0, faction .. " " .. class .. ": a portrait for every look, length and shade " .. table.concat(missing, " "))
            check(sheets == 6 * 4, faction .. " " .. class .. ": walk, attack and fight sheets with hair masks of the same size: " .. sheets)
            local ids, doubled = {}, false
            for slot = 1, 3 do
                local options = Custom.options(class, slot)
                check(#options == 4, class .. " key " .. slot .. ": the three factions' abilities and a new one: " .. #options)
                for _, a in ipairs(options) do
                    if ids[a.id] or not a.effects or not a.cooldown then doubled = true end
                    ids[a.id] = true
                end
            end
            check(not doubled, class .. ": every ability once, with a cooldown and effects")
        end
    end
    check(Custom.options("tank", 2, "f")[4].description:find("^She takes 50%% less") and Custom.options("tank", 2, "m")[4].description:find("^He takes"),
        "ability texts speak of her or him")
    check(Heroes.byId.ossian.abilities[2].description:find("he takes"), "Ossian's own text is left alone")

    -- Hair shades: the hair changes, the rest does not
    do
        local Hair = require 'systems.hair'
        local key = "radiant_tank_m1"
        local base = love.graphics.newImage("sprites/heroes/" .. key .. ".png")
        check(Hair.tint(base, "sprites/heroes/hair/" .. key .. ".png", "medium") == base, "medium hair is the painted sheet")
        local function pixels(img)
            local c = love.graphics.newCanvas(img:getWidth(), img:getHeight())
            love.graphics.push("all"); love.graphics.reset(); love.graphics.setCanvas(c)
            love.graphics.setBlendMode("replace", "premultiplied"); love.graphics.draw(img); love.graphics.pop()
            local d = c:newImageData(); c:release()
            return d
        end
        local mask, plain = love.image.newImageData("sprites/heroes/hair/" .. key .. ".png"), pixels(base)
        local mean = {}
        for _, shade in ipairs({ "dark", "light" }) do
            local tinted = pixels(Hair.tint(base, "sprites/heroes/hair/" .. key .. ".png", shade))
            local hair, was, n, off = 0, 0, 0, 0
            for y = 0, mask:getHeight() - 1, 2 do
                for x = 0, mask:getWidth() - 1, 2 do
                    local m = mask:getPixel(x, y)
                    local r, g, b, a = tinted:getPixel(x, y)
                    local pr, pg, pb, pa = plain:getPixel(x, y)
                    if m > 0.95 and pa > 0.95 then hair, was, n = hair + r + g + b, was + pr + pg + pb, n + 1 end
                    if m == 0 and math.max(math.abs(r - pr), math.abs(g - pg), math.abs(b - pb), math.abs(a - pa)) > 0.02 then off = off + 1 end
                end
            end
            mean[shade] = { hair / n, was / n }
            check(n > 50 and off == 0, shade .. " hair leaves every other pixel alone: " .. off .. " of the rest changed")
        end
        check(mean.dark[1] < mean.dark[2] * 0.6 and mean.light[1] > mean.light[2] * 1.3,
            string.format("dark is darker and light lighter than the painted hair: %.2f, %.2f, %.2f", mean.dark[1], mean.dark[2], mean.light[1]))
        check(Hero.sheet({ figure = key, shade = "dark" }) ~= Hero.sheet({ figure = key, shade = "medium" }), "each shade keeps its own sheet")
    end

    -- When it opens
    fresh()
    check(Heroes.get("custom") == nil and #Heroes.forFaction("radiant") == 4, "no hero of one's own at first")
    win(1); win(2)
    check(not Custom.open("radiant") and not Custom.due("radiant"), "closed before the third map is won")
    win(3)
    check(Custom.open("radiant") and Custom.due("radiant"), "the third map opens it")
    check(not Custom.open("shadow") and not Custom.open("twilight"), "closed for the factions without a class ready")

    -- The Victory scroll leads there once; Later goes on where the button led
    local function victory(level)
        local g = require('states.game').new()
        g:setup(Selection.resolveFaction("radiant"), Save.getCurrentProfile().selectedHero, level or "sunlit_meadows")
        Gamestate.switch(g)
        g.wave, g.victory, g.isGameOver = 10, true, true
        require('systems.battle_results').prepare(g)
        return g
    end
    local function press(g, id)
        for _, b in ipairs(g.resultsData.buttons) do if b.id == id then b.action() end end
    end
    press(victory(), "hub")
    check(top() == require 'states.hero_creator', "the scroll's Hub button leads to the creator first")
    Gamestate.current():goBack()
    check(top() == require 'states.hub', "Later goes on to the camp")
    press(victory(), "hub")
    check(top() == require 'states.hub', "it does not open by itself a second time")

    -- The camp's champion screen: the fifth card, then the creator by keys
    local hs = require('states.hero_select').new(); hs:setup("radiant", "galahad", "new")
    check(not hs.createCard, "not offered while starting a campaign")
    hs = require('states.hero_select').new(); hs:setup("radiant", "galahad", "change"); Gamestate.switch(hs)
    check(hs.createCard and #hs.cards == 4 and hs.createCard.y + hs.createCard.height <= 620, "a fifth card opens the creator")
    hs.focus:setById("create"); hs:keypressed("return")
    local c = Gamestate.current()
    check(top() == require 'states.hero_creator' and not c.opts.later, "Enter on it opens the creator")
    check(c.focus:current().id == "name" and #c.spec.name > 0, "it starts on the name, with one suggested: " .. c.spec.name)
    local suggested = c.spec.name
    c:choose("sex", "f")
    check(c.spec.name ~= suggested, "a suggested name follows male or female")
    c.spec.name = ""
    c:textinput("  Ro_sa mund-O'Hara the Third")
    check(c.spec.name == "Rosa mund-O'Hara", "letters, digits, space, ' and - up to 16: " .. c.spec.name)
    c:choose("sex", "m")
    check(c.spec.name == "Rosa mund-O'Hara", "a typed name stays")
    for _ = 1, 20 do c:keypressed("backspace") end
    c:save()
    check(top() == require 'states.hero_creator' and c.error and Heroes.get("custom") == nil, "no name, no hero")
    c:textinput("Bertram")
    check(c.error == nil, "typing clears the complaint")
    c.focus:setById("look:3"); c:keypressed("return")
    c:textinput("x")
    check(c.spec.look == 3 and c.spec.name == "Bertram", "letters only count on the name field")
    c.focus:setById("ability:1:dusk_shift"); c:keypressed("return")
    check(c.spec.abilities[1] == "dusk_shift" and c.spec.abilities[2] == "aegis_of_dawn", "one ability for each key")
    for _, chip in ipairs(c.chips) do
        if chip.kind == "class" then check((chip.value == "tank") == not chip.disabled, chip.name .. (chip.disabled and " is not ready" or " is ready")) end
    end
    -- every text of every choice fits its column
    do
        local font, long = Theme.font("italic", 14), {}
        for _, o in ipairs(c.options) do
            local lines = #Theme.wrap(o.ability.description, font, o.width)
            if c.columns[o.slot].textY + lines * 17 > 612 then long[#long + 1] = o.ability.id end
        end
        check(#long == 0, "every ability text fits under its column " .. table.concat(long, " "))
    end
    Save.getCurrentProfile().heroXp = { galahad = 900, celestia = 700, seraphiel = 400, cassia = 500 }
    c:save()
    hs = Gamestate.current()
    check(top() == require 'states.hero_select' and hs.heroes[hs.selectedIndex].id == "custom" and not hs.createCard,
        "saving opens the champion screen on the new hero")
    check(HeroLevel.xp("custom") == 400, "a new hero starts with the least experienced champion's: " .. HeroLevel.xp("custom"))
    check(hs:canRemake(), "Remake is offered for the hero")
    hs:pick(1); check(not hs:canRemake(), "and not for Galahad")

    -- Remaking
    HeroLevel.bank("custom", 250)
    require('systems.stats').save("custom", { sta = 5 })
    hs:pick(5); hs.focus:setById("remake"); hs:keypressed("return")
    c = Gamestate.current()
    check(c.remake and c.spec.name == "Bertram" and c.spec.look == 3 and c.spec.abilities[1] == "dusk_shift", "it opens on the hero as it is")
    c:goBack()
    check(Gamestate.current().selectedIndex == 5 and Heroes.get("custom").name == "Bertram", "Back changes nothing")
    local before = Heroes.get("custom")
    check(before == Heroes.get("custom"), "the same table while nothing changes")
    check(Custom.save(spec()), "remade")
    local h = Heroes.get("custom")
    check(h ~= before and h.name == "Winifred" and h.figure == "radiant_tank_f2" and h.role == "Hammer knight", "a new name and look")
    check(HeroLevel.xp("custom") == 650 and require('systems.stats').spent("custom").sta == 5, "experience and points stay")
    check(h.abilities[1].id == "shoulder_charge" and h.abilities[3].id == "last_stand", "the new abilities are on their keys")
    local g0 = Heroes.byId.galahad
    check(h.health == g0.health and h.hold == g0.hold and h.attack.damage == g0.attack.damage and h.attack.range == g0.attack.range
        and h.attack.interval == g0.attack.interval, "starts from Galahad's numbers")
    check(Custom.build(spec({ look = 9 })) == nil and Custom.build(spec({ class = "bard" })) == nil and Custom.build(spec({ shade = "blue" })) == nil
        and not Custom.save(spec({ look = 9 })), "choices that do not exist make no hero")
    check(Custom.build(spec({ abilities = { "judgment", "nonsense", "last_stand" } })).abilities[1].id == "holy_light",
        "an unknown ability falls back to the first of its key")

    -- Everywhere a champion is looked up
    local saved = Save.readProfile(1)
    check(saved.customHero.name == "Winifred" and Custom.get(saved).abilities[2].id == "hold_the_gate", "kept in the campaign's file")
    check(FactionArt.portrait("custom") == h.portrait and FactionArt.portrait(h) == "assets/heroes/custom/radiant_tank_f2_long_light.jpg"
        and love.filesystem.getInfo(h.portrait), "its portrait is the chosen painting")
    check(Hero.sheet("custom") and Hero.attackSheet("custom", true) and Hero.sheet("custom") == Hero.sheet(h), "its sheets are the chosen figure")
    check(#Heroes.forFaction("radiant") == 5 and #Heroes.forFaction("shadow") == 4 and #Heroes.list == 12, "a fifth champion of its faction only")
    check(Selection.resolveHero(Selection.resolveFaction("radiant"), "custom") == h, "selections find it")
    check(Party.default("custom") == "celestia" and Party.default("celestia") == "galahad", "partners: its Healer; the others keep Galahad")
    Party.remember("galahad", "custom")
    check(Party.pick("galahad") == "custom" and Party.spec("custom").level == HeroLevel.level("custom"), "it can partner")
    Save.setCurrentSlot(2)
    check(Heroes.get("custom") == nil and #Heroes.forFaction("radiant") == 4, "another campaign does not have it")
    check(Selection.resolveHero(nil, "custom", saved) and Selection.resolveHero(nil, "custom", saved).name == "Winifred", "its slot still names it")
    Save.setCurrentSlot(1)

    -- A battle: moves, casts all three, banks experience, comes back from a save
    Save.updateHeroSelection("custom")
    require('systems.prefs').set("autoCallWaves", false)
    local g = require('states.game').new()
    g:setup(Selection.resolveFaction("radiant"), "custom", "sunlit_meadows")
    Gamestate.switch(g)
    local b = g.hero
    check(b and b.id == "custom" and b.name == "Winifred", "it takes the field")
    b.x, b.y = T.roadPoint(g, 0.5)
    local foes = {}
    for i = 1, 5 do
        g.waveEnemies = { "orc" }; g:spawnEnemy()
        local e = g.enemies[#g.enemies]
        e.health, e.maxHealth, e.speed = 5000, 5000, 0
        e.x, e.y = b.x + 12 * i, b.y
        foes[i] = e
    end
    local function lost() local n, sum = 0, 0; for _, e in ipairs(foes) do if e.health < 5000 then n = n + 1; sum = sum + 5000 - e.health end end return n, sum end
    b.attack = { damage = 0, range = 1, interval = 99 }
    check(b:cast(1), "Shoulder Charge")
    check((lost()) == 4, "it strikes the four nearest: " .. (lost()))
    for _, e in ipairs(foes) do e.health = 5000 end
    check(b:cast(2) and (lost()) == 5 and b.ward ~= nil, "Hold the Gate wards and strikes all around")
    g.lives = 10
    check(b:cast(3) and g.lives == 12, "Last Stand restores 2 lives: " .. g.lives)
    g:draw()
    local others = HeroLevel.xp("galahad")
    b.xpGained = 100
    g:bankHeroXp(false)
    check(HeroLevel.xp("custom") == 750 and HeroLevel.xp("galahad") > others, "experience goes to it, a share to the others")
    g.victory = true
    require('systems.battle_results').prepare(g)
    g:draw()
    check(g.resultsData.heroLine == nil, "no line on the faction's own maps")
    -- Maps 7 to 15: the approved lines of the faction's tanks, in its name;
    -- the Hammer knight, who has no shield, says "hammer" on maps 10 and 15
    local Story, Results = require 'data.story', require 'systems.battle_results'
    local wrong, worlds, swapped = {}, 0, 0
    local profile = Save.getCurrentProfile()
    local kept = profile.customHero.look
    for look = 1, 3 do
        profile.customHero.look = look
        for _, l in ipairs(require('data.levels').world()) do
            local w = require('states.game').new()
            w:setup(Selection.resolveFaction("radiant"), "custom", l.id)
            w.stats.bounty, w.stats.waveRewards, w.victory = 900, 200, true
            local want = Story.world.lines[l.map].radiant.tank
            if look == 2 then
                local n
                want, n = want:gsub("shield", "hammer")
                swapped = swapped + n
            end
            for _, size in ipairs({ "standard", "largest" }) do
                require('systems.prefs').set("textSize", size)
                Results.prepare(w)
                local d = w.resultsData
                if d.heroLine ~= "\"" .. want .. "\" · Winifred" or d.top < 0 or d.top + d.sheetH > 720 then
                    wrong[#wrong + 1] = look .. " " .. l.id .. " " .. size
                end
            end
            require('systems.prefs').set("textSize", "standard")
            w.victory = false
            Results.prepare(w)
            if w.resultsData.heroLine then wrong[#wrong + 1] = l.id .. " in defeat" end
            worlds = worlds + 1
        end
    end
    profile.customHero.look = kept
    check(worlds == 27 and #wrong == 0, "every look says the nine Radiant tank lines on maps 7 to 15: " .. table.concat(wrong, ", "))
    check(swapped == 2, "the Hammer knight says hammer for shield, twice: " .. swapped)
    check(g.resultsData.heroLine == nil, "it has no lines yet, so the scroll quotes none")

    -- The arrow keys (the gamepad sends the same) walk the creator
    do
        local s = require('states.hero_creator').new({ faction = "radiant" }); Gamestate.switch(s)
        local seen = {}
        for _, k in ipairs({ "down", "down", "down", "down", "down", "down", "down", "down", "down" }) do
            s:keypressed(k)
            seen[(s.focus:current().id or ""):match("^%a+")] = true
        end
        check(seen.hair and seen.ability and seen.save, "Down walks from the name to the save button")
    end

    -- Boss fights: as the lead, and as the partner
    for _, pair in ipairs({ { "custom", "celestia" }, { "galahad", "custom" } }) do
        for _, boss in ipairs({ "bone_colossus", "veil_matron", "hollow_king" }) do
            local ok, err = pcall(function()
                local s = require('states.boss_fight').new(nil, { boss = boss, hero = pair[1], level = 5, partner = pair[2], lives = 20,
                    towers = {}, towerPick = 0, faction = "radiant", seed = 3 })
                Gamestate.switch(s)
                assert(#s.portraits >= 2, "portraits")
                for i, m in ipairs(s.fight.party) do if m.kind == "hero" then assert(s.portraits[i], "portrait " .. i) end end
                for _ = 1, 600 do
                    s:update(1 / 20)
                    if s.keypressed and love.math.random() < 0.4 then s:keypressed("return") end
                end
                s:draw()
            end)
            check(ok, pair[1] .. " with " .. pair[2] .. " against " .. boss .. ": " .. tostring(ok or err))
        end
    end
end
