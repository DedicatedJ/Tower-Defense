-- Victory / defeat scroll at the end of a battle (ResultsV2 artboard).
-- Drawn by states/game.lua in design space (1280 x 720, centered).
-- Shows only what really happened: stars from Save.recordLevelResult,
-- lives / kills / time, leaks, bounty earned in this battle, and a new
-- battlefield only when this was a first clear and a next level exists.

local Gamestate = require 'libs.hump.gamestate'
local Theme = require 'systems.theme'
local Fx = require 'systems.battle_fx'
local Focus = require 'systems.focus'
local Story = require 'data.story'

local Results = {}

local SHEET_W = 540
local CX = Theme.DESIGN_W / 2
local X0, CW = CX - 230, 460 -- content left edge and width

local function plural(name, n)
    if n == 1 then return name end
    return name .. "s"
end

local function enemyInfo(t)
    local Enemy = require 'systems.enemy'
    return Enemy.types and Enemy.types[t] or { name = t }
end

-- "What broke through": most-leaked foe and the wave it leaked most in.
local function brokeThrough(game)
    local st = game.stats
    if (st.totalLeaks or 0) == 0 then return nil end
    local top, topN
    for t, n in pairs(st.leaks) do
        if not topN or n > topN or (n == topN and t < top) then top, topN = t, n end
    end
    local wave, waveN
    for w, n in pairs(st.leakWaves[top] or {}) do
        if not waveN or n > waveN or (n == waveN and w > wave) then wave, waveN = w, n end
    end
    local info = enemyInfo(top)
    local name = info.name or top
    local L = st.totalLeaks
    local first
    if L == 1 then
        first = "One foe broke through: " .. (name:match("^[AEIOU]") and "an " or "a ") .. name .. " in wave " .. wave .. "."
    elseif topN == L then
        first = "All " .. L .. " leaks were " .. plural(name, 2) .. ", most in wave " .. wave .. "."
    else
        first = topN .. " of " .. L .. " leaks were " .. plural(name, topN) .. ", most in wave " .. wave .. "."
    end
    local second
    if info.health then
        local fastest = true
        for _, other in pairs(require('systems.enemy').types or {}) do
            if (other.speed or 0) > (info.speed or 0) then fastest = false end
        end
        local cost = info.damage or 1
        second = name .. ": " .. info.health .. " health, speed " .. (info.speed or "?") ..
            (fastest and " (the fastest foe)" or "") .. ", costs " .. cost .. (cost == 1 and " life" or " lives") .. " at the keep."
    end
    return { first = first, second = second }
end

-- Leaving the scroll after a win: the hero creator opens once, when the
-- faction's third map is won (owner, 2026-12-25); Later goes on to `go`
local function leaving(game, go)
    return function()
        local faction = game.factionKey and game:factionKey()
        if game.victory and faction and require('systems.custom_hero').due(faction) then
            Gamestate.switch(require('states.hero_creator').new({ faction = faction, later = go }))
        else
            go()
        end
    end
end

local function toHub(game)
    return leaving(game, function()
        local hub = require('states.hub').new()
        hub:setup(game.selectedFaction, game.selectedHero)
        Gamestate.switch(hub)
    end)
end

local function replay(game)
    return function()
        local GameState = require('states.game')
        local g = GameState.new()
        g:setup(game.selectedFaction, game.selectedHero, game.levelId, game.levelInfo)
        Gamestate.switch(g)
    end
end

-- Choose a Battlefield, or the World map: on maps 7 and later, and after a
-- win on map 6 (docs/DESIGN.md section 1). Also returns whether it is the
-- World map, for the button's label.
local function toBattlefields(game)
    local WorldMap = require('states.world_map')
    return leaving(game, function()
        Gamestate.switch((WorldMap.screenFor(game.levelId, game.selectedFaction, game.selectedHero, game.victory)))
    end), WorldMap.leadsToWorld(game.levelId, game.selectedFaction, game.victory)
end

-- The role a class speaks for in Story.world.lines; the others are "damage"
local WORLD_ROLE = { tank = "tank", healer = "support", bard = "support" }

-- Build the content and layout once, at game over.
function Results.prepare(game)
    local victory = game.victory
    local result = game.result or { stars = 0, earned = {} }
    local st = game.stats
    local d = {}
    d.victory = victory
    local eyebrow = game:levelName()
    if game.levelInfo and game.levelInfo.areaName then eyebrow = eyebrow .. " · " .. game.levelInfo.areaName end
    d.eyebrow = eyebrow:upper()
    d.headline = victory and "Victory" or "Defeat"
    if victory then
        d.line = (game.lives >= game.maxLives) and "Every wave broke upon your walls. Not one life was lost."
            or "Every wave broke upon your walls."
    else
        d.line = "The keep fell at wave " .. game.wave .. " of " .. game.maxWaves .. "."
    end
    -- Story lines (data/story.lua): the faction's line above the facts; on a
    -- win the map's after line below them (or the champion's unique line
    -- for that map); the champion's line last, left
    -- out when it says the same as the faction's
    local fs = Story.factions[game.factionKey and game:factionKey() or ""]
    d.factionLine = fs and (victory and fs.victory or fs.defeat) or nil
    local ls = game.level and Story.levels[game.level.id]
    d.afterLine = (victory and ls) and ls.after or nil
    local hd = game.hero and game.hero.data
    local hs = hd and Story.heroes[hd.id]
    -- a champion's unique line takes the after line's place on that map
    local own = victory and hs and hs.unique and game.level and hs.unique[game.level.id]
    if own then d.afterLine = "\"" .. own .. "\" · " .. (hd.name or "") end
    local said = hs and (victory and hs.victory or hs.defeat)
    -- on the world maps they speak of the map, by faction and role; the
    -- player's own champion only where the owner approved it
    local lines = victory and hd and game.level and game.level.faction == "world" and Story.world.lines[game.level.map]
    local approved = hd and hd.custom and require('data.hero_creator').worldLines[hd.faction]
    approved = approved and approved[hd.class]
    if lines and lines[hd.faction] and (not hd.custom or approved) then
        said = lines[hd.faction][WORLD_ROLE[hd.class] or "damage"] or said
        local look = approved and approved[hd.look]
        said = look and look[game.level.map] or said
    end
    if said and said ~= d.factionLine then
        d.heroLine = "\"" .. said .. "\" · " .. (hd.name or "")
    end
    d.stars, d.earned, d.newBest, d.unsaved = result.stars or 0, result.earned or {}, result.newBest, result.unsaved
    local fmt = require('states.game').fmtTime
    if victory then
        d.stats = {
            { math.max(0, game.lives) .. " / " .. game.maxLives, "Lives held" },
            { tostring(st.kills), "Foes slain" },
            { fmt(st.time), "Time" },
        }
    else
        d.stats = {
            { math.max(0, game.wave - 1) .. " / " .. game.maxWaves, "Waves held" },
            { tostring(st.kills), "Foes slain" },
            { fmt(st.time), "Time" },
        }
    end
    d.broke = (not victory) and brokeThrough(game) or nil
    -- Only real spoils; a battle with no bounty shows no spoils row at all
    d.spoils = {}
    local gold = (st.bounty or 0) + (st.waveRewards or 0)
    if gold > 0 then
        d.spoils[1] = { kind = "gold", title = "+" .. gold .. " gold",
            note = (st.waveRewards or 0) > 0 and "Bounty and wave rewards" or "Bounty earned in battle" }
    end
    -- Crowns paid into the campaign treasury (systems/treasury.lua)
    local pay = game.payout
    if pay and pay.total > 0 then
        local parts = {}
        for _, l in ipairs(pay.lines) do parts[#parts + 1] = l[2] end
        local note = table.concat(parts, ", ")
        if Theme.font("body", 13):getWidth(note) > (CW - 8) / 2 - 54 then note = "Into your treasury" end
        d.spoils[#d.spoils + 1] = { kind = "crowns", title = "+" .. pay.total .. " crowns", note = note }
    end
    -- Champion experience, banked into the profile (systems/hero_level.lua)
    local hr = game.heroReport
    if hr and hr.gained > 0 then
        local note
        if hr.level > hr.startLevel then
            note = hr.name .. " reached level " .. hr.level
        else
            note = hr.name .. " · level " .. hr.level
        end
        if Theme.font("body", 13):getWidth(note) > (CW - 8) / 2 - 54 then note = "Level " .. hr.level end
        d.spoils[#d.spoils + 1] = { kind = "hero", title = "+" .. hr.gained .. " experience", note = note,
            level = hr.level, up = hr.level > hr.startLevel }
    end
    -- the faction's other champions: a share each (HeroLevel.FACTION_SHARE)
    local ot = game.othersReport
    if ot and ot.gained > 0 and #ot.list > 0 then
        local ups, names = {}, {}
        for _, r in ipairs(ot.list) do
            names[#names + 1] = r.name
            if r.level and r.level > r.startLevel then ups[#ups + 1] = r.name .. " reached level " .. r.level end
        end
        local note = #ups > 0 and table.concat(ups, ", ") or table.concat(names, ", ")
        if Theme.font("body", 13):getWidth(note) > (CW - 8) / 2 - 54 then
            note = #ups > 0 and (#ups .. (#ups == 1 and " champion" or " champions") .. " leveled up")
                or ("The other " .. #ot.list .. (#ot.list == 1 and " champion" or " champions"))
        end
        -- the medallion: the champion's level, or how many champions
        d.spoils[#d.spoils + 1] = { kind = "hero", title = "+" .. ot.gained .. " experience each", note = note,
            level = #ot.list == 1 and (ot.list[1].level or "") or ("x" .. #ot.list), up = #ups > 0 }
    end
    if victory and game.unlockedLevel and game.unlockedLevel.name then
        local note = game.unlockedLevel.name .. " unlocked"
        if Theme.font("body", 13):getWidth(note) > (CW - 8) / 2 - 54 then note = game.unlockedLevel.name end
        d.spoils[#d.spoils + 1] = { kind = "unlock", title = "New battlefield", note = note }
    end

    -- Vertical layout, relative to the sheet top. A sheet taller than the
    -- screen (largest text with every line and spoil) is laid out once more
    -- with its gaps closed up; nothing is left out
    for pass = 1, 2 do
        local tight = pass == 2
        d.storyPitch = Theme.pitch(tight and 19 or 22, 16)
        d.chipPitch = tight and 49 or 54
        local y = 34
        d.eyebrowY = y; y = y + 18
        d.headY = y; y = y + (tight and 54 or 60)
        if d.factionLine then d.factionY = y - 4; y = y + Theme.pitch(28, 19) end
        d.lineY = y; y = y + Theme.pitch(26, 17)
        if d.afterLine then
            d.afterLines = Theme.wrap(d.afterLine, Theme.font("italic", 16), CW)
            d.afterY = y; y = y + #d.afterLines * d.storyPitch
        end
        if d.heroLine then
            d.heroLines = Theme.wrap(d.heroLine, Theme.font("italic", 16), CW)
            d.heroY = y; y = y + #d.heroLines * d.storyPitch
        end
        if victory then
            d.starsY = y + 20; y = y + (tight and 41 or 44)
            d.rulesY = y; y = y + Theme.pitch(26, 15)
            d.bonusText = require('data.objectives').text(game.levelId)
            d.bonus = result.bonus == true
            if d.bonusText then d.bonusY = y - 4; y = y + Theme.pitch(20, 14) end
        end
        d.statsY = y + 6; y = y + (tight and 74 or 76)
        if d.broke then
            local f = Theme.font("body", 16)
            d.brokeLines = Theme.wrap(d.broke.first, f, CW - 28)
            d.brokeLines2 = d.broke.second and Theme.wrap(d.broke.second, Theme.font("italic", 15), CW - 28) or {}
            d.brokeY = y
            d.brokeH = 34 + #d.brokeLines * Theme.pitch(19, 16) + #d.brokeLines2 * Theme.pitch(18, 15) + 8
            y = y + d.brokeH + 12
        end
        if #d.spoils > 0 then
            d.spoilsY = y; y = y + 24
            local rows = math.ceil(#d.spoils / 2)
            d.chipsY = y; y = y + rows * d.chipPitch
        end
        if d.unsaved then d.unsavedY = y; y = y + Theme.pitch(20, 14) end
        d.buttonsY = y + 6; y = y + 56
        d.sheetH = y + 32
        if d.sheetH <= Theme.DESIGN_H then break end
    end
    d.top = math.floor(Theme.DESIGN_H / 2 - d.sheetH / 2)

    -- Buttons (design coords)
    local by = d.top + d.buttonsY
    local buttons
    local onward, toWorld = toBattlefields(game)
    if victory then
        buttons = {
            { id = "next", label = toWorld and "World Map" or "Next Battlefield", x = X0, y = by, width = 240, height = 50, action = onward },
            { id = "replay", label = "Replay", x = X0 + 250, y = by, width = 110, height = 50, action = replay(game) },
            { id = "hub", label = "Hub", x = X0 + 370, y = by, width = 90, height = 50, action = toHub(game) },
        }
    else
        buttons = {
            { id = "retry", label = "Try Again", x = X0, y = by, width = 150, height = 50, action = replay(game) },
            { id = "battlefields", label = toWorld and "World Map" or "Choose a Battlefield", x = X0 + 160, y = by, width = 210, height = 50, action = onward },
            { id = "hub", label = "Hub", x = X0 + 380, y = by, width = 80, height = 50, action = toHub(game) },
        }
    end
    for _, b in ipairs(buttons) do b.activate = b.action end
    d.buttons = buttons
    game.resultsData = d
    game.resultFocus = Focus.new()
    game.resultFocus:setItems(buttons)
end

function Results.buttons(game)
    if not game.resultsData then Results.prepare(game) end
    return game.resultsData.buttons
end

local function drawCheck(x, y, ok)
    if ok then
        Theme.solid(x, y, 14, 14, 7, Theme.hex("#2E6A2A"))
        Theme.checkMark(x + 7, y + 7, 0.8, { 1, 1, 1, 1 })
    else
        love.graphics.setColor(0.42, 0.31, 0.2, 0.7)
        love.graphics.setLineWidth(1.4)
        love.graphics.circle("line", x + 7, y + 7, 6.3, 20)
        love.graphics.setLineWidth(1)
    end
end

function Results.draw(game)
    local d = game.resultsData
    if not d then Results.prepare(game); d = game.resultsData end
    local b = Theme.designBounds()
    love.graphics.setColor(0.06, 0.04, 0.03, 0.72)
    love.graphics.rectangle("fill", b.left, b.top, b.right - b.left, b.bottom - b.top)
    if d.victory then
        Theme.fill(b.left, b.top, b.right - b.left, b.bottom - b.top, 0,
            { { 1, 0.85, 0.45, 0.22 }, { 1, 0.85, 0.45, 0.05 }, { 0, 0, 0, 0 } },
            { mode = "radial", center = { 0.5, 0.45 } })
    end

    local top, sheetH = d.top, d.sheetH
    local sx = CX - SHEET_W / 2
    Theme.shadow(sx, top, SHEET_W, sheetH, 4, { alpha = 0.5, spread = 18, offsetY = 12 })
    Theme.fill(sx, top, SHEET_W, sheetH, 4, Theme.stops.parchment, {
        mode = "radial", center = { 0.5, 0.45 },
        edgeColor = { 0.47, 0.31, 0.12, 0.35 }, edgeSize = 22,
    })
    Theme.fill(sx, top, 26, sheetH, 0, { { 0.4, 0.27, 0.1, 0.18 }, { 0.4, 0.27, 0.1, 0 } }, { mode = "horizontal" })
    Theme.fill(sx + SHEET_W - 26, top, 26, sheetH, 0, { { 0.4, 0.27, 0.1, 0 }, { 0.4, 0.27, 0.1, 0.18 } }, { mode = "horizontal" })
    Theme.scrollRoll(CX, top, 640)
    Theme.scrollRoll(CX, top + sheetH, 640)

    -- Heading
    Theme.setColor(Theme.colors.inkMuted)
    Theme.printTracked(d.eyebrow, CX, top + d.eyebrowY, Theme.font("caps", 12), 3.6, "center")
    Theme.setColor(d.victory and Theme.hex("#7A5412") or Theme.hex("#8A2219"))
    Theme.print(d.headline, CX, top + d.headY, Theme.font("display", 46), "center")
    if d.factionLine then
        Theme.setColor(d.victory and Theme.hex("#7A5412") or Theme.hex("#8A2219"))
        Theme.print(d.factionLine, CX, top + d.factionY, Theme.font("italic", 19), "center")
    end
    Theme.setColor(Theme.colors.ink)
    Theme.print(d.line, CX, top + d.lineY, Theme.font("italic", 17), "center")
    Theme.setColor(Theme.colors.inkMuted)
    for i, line in ipairs(d.afterLines or {}) do
        Theme.print(line, CX, top + d.afterY + (i - 1) * d.storyPitch, Theme.font("italic", 16), "center")
    end
    for i, line in ipairs(d.heroLines or {}) do
        Theme.print(line, CX, top + d.heroY + (i - 1) * d.storyPitch, Theme.font("italic", 16), "center")
    end

    -- Stars and the three rules
    if d.victory then
        local n = d.bonusText and 4 or 3
        for i = 1, n do
            Fx.star(CX + (i - (n + 1) / 2) * 44, top + d.starsY, 17, i <= d.stars or i == 4 and d.bonus)
        end
        if d.newBest then
            local f = Theme.font("caps", 10)
            local w = Theme.trackedWidth("NEW BEST", f, 1.5) + 18
            local x = CX + (n == 4 and 102 or 80)
            Theme.fill(x, top + d.starsY - 10, w, 20, 10, Theme.stops.wax)
            Theme.setColor(Theme.colors.wax)
            Theme.printTracked("NEW BEST", x + w / 2, top + d.starsY - f:getHeight() / 2, f, 1.5, "center")
        end
        local rules = require('systems.save').STAR_RULES or {}
        local f = Theme.font("body", 14)
        local widths, total = {}, 0
        for i, r in ipairs(rules) do
            widths[i] = 18 + f:getWidth(r.text)
            total = total + widths[i] + (i > 1 and 18 or 0)
        end
        local x = CX - total / 2
        for i, r in ipairs(rules) do
            local ok = d.earned[r.id] == true
            drawCheck(x, top + d.rulesY + 2, ok)
            Theme.setColor(Theme.hex("#4A3420"), ok and 1 or 0.7)
            Theme.print(r.text, x + 18, top + d.rulesY - 1, f)
            x = x + widths[i] + 18
        end
        if d.bonusText then
            local text = "Bonus: " .. d.bonusText:sub(1, 1):lower() .. d.bonusText:sub(2)
            local bx = CX - (18 + f:getWidth(text)) / 2
            drawCheck(bx, top + d.bonusY + 2, d.bonus)
            Theme.setColor(Theme.hex("#4A3420"), d.bonus and 1 or 0.7)
            Theme.print(text, bx + 18, top + d.bonusY - 1, f)
        end
    end

    -- Stats
    local sy = top + d.statsY
    love.graphics.setColor(0.42, 0.31, 0.2, 0.3)
    love.graphics.line(X0, sy, X0 + CW, sy)
    love.graphics.line(X0, sy + 64, X0 + CW, sy + 64)
    local valueFont, labelFont = Theme.font("caps", 21), Theme.font("body", 14)
    for i, st in ipairs(d.stats) do
        local colX = X0 + CW * (i - 0.5) / 3
        Theme.setColor(Theme.colors.ink)
        Theme.print(st[1], colX, sy + 8, valueFont, "center")
        Theme.setColor(Theme.colors.inkMuted)
        Theme.print(st[2], colX, sy + 38, labelFont, "center")
    end

    -- What broke through (defeat)
    if d.broke then
        local y = top + d.brokeY
        Theme.solid(X0, y, CW, d.brokeH, 14, { 0.54, 0.13, 0.1, 0.08 })
        Theme.outline(X0, y, CW, d.brokeH, 14, { 0.54, 0.13, 0.1, 0.3 }, 1)
        Theme.setColor(Theme.hex("#8A2219"))
        Theme.printTracked("WHAT BROKE THROUGH", X0 + 14, y + 12, Theme.font("caps", 12), 2.4)
        Theme.setColor(Theme.colors.ink)
        local ly = y + 32
        for _, l in ipairs(d.brokeLines) do
            Theme.print(l, X0 + 14, ly, Theme.font("body", 16)); ly = ly + Theme.pitch(19, 16)
        end
        Theme.setColor(Theme.hex("#4A3420"))
        for _, l in ipairs(d.brokeLines2) do
            Theme.print(l, X0 + 14, ly, Theme.font("italic", 15)); ly = ly + Theme.pitch(18, 15)
        end
    end

    -- Spoils
    Theme.setColor(Theme.colors.inkMuted)
    if d.spoilsY then
        Theme.printTracked("SPOILS", X0, top + d.spoilsY, Theme.font("caps", 12), 2.4)
    end
    local chipW = (CW - 8) / 2
    for i, c in ipairs(d.spoils) do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local x, y = X0 + col * (chipW + 8), top + d.chipsY + row * d.chipPitch
        if c.kind == "unlock" then
            Theme.solid(x, y, chipW, 46, 14, { 0.94, 0.82, 0.48, 0.25 })
            Theme.outline(x, y, chipW, 46, 14, Theme.hex("#B08532"), 1.5)
            -- mountain glyph
            Theme.setColor(Theme.hex("#7A5618"))
            love.graphics.setLineWidth(2)
            love.graphics.setLineJoin("bevel")
            love.graphics.polygon("line", x + 12, y + 33, x + 19, y + 16, x + 24, y + 26, x + 28, y + 20, x + 35, y + 33)
            love.graphics.circle("line", x + 30, y + 13, 2.2, 10)
            love.graphics.setLineJoin("miter")
            love.graphics.setLineWidth(1)
        elseif c.kind == "hero" then
            Theme.solid(x, y, chipW, 46, 14, { 0.94, 0.82, 0.48, c.up and 0.25 or 0.14 })
            Theme.outline(x, y, chipW, 46, 14, Theme.hex("#B08532"), c.up and 1.5 or 1)
            -- level medallion
            love.graphics.setColor(0.29, 0.2, 0.06, 1)
            love.graphics.circle("fill", x + 24, y + 23, 13, 24)
            Theme.setColor(Theme.colors.goldLight)
            love.graphics.setLineWidth(1.5)
            love.graphics.circle("line", x + 24, y + 23, 13, 24)
            love.graphics.setLineWidth(1)
            Theme.print(tostring(c.level), x + 24, y + 13, Theme.font("medium", 16), "center")
        elseif c.kind == "crowns" then
            Theme.solid(x, y, chipW, 46, 14, { 0.94, 0.82, 0.48, 0.18 })
            Theme.outline(x, y, chipW, 46, 14, Theme.hex("#B08532"), 1)
            Theme.crown(x + 24, y + 24, 13)
        else
            Theme.solid(x, y, chipW, 46, 14, { 0.54, 0.42, 0.2, 0.12 })
            Theme.coin(x + 24, y + 23, 12)
        end
        Theme.setColor(Theme.colors.ink)
        Theme.print(c.title, x + 46, y + 5, Theme.font("caps", 15))
        Theme.setColor(Theme.colors.inkMuted)
        Theme.print(c.note, x + 46, y + 24, Theme.font("body", 13))
    end
    if d.unsaved then
        Theme.setColor(Theme.colors.inkMuted)
        Theme.print("No campaign is loaded, so this result was not saved.", CX, top + d.unsavedY, Theme.font("italic", 14), "center")
    end

    -- Buttons
    for i, btn in ipairs(d.buttons) do
        local hover = game:isMouseOver(btn)
        if i == 1 then
            Theme.giltButton(btn, btn.label, { hover = hover, size = 15 })
        else
            Theme.ghostButton(btn, btn.label, { hover = hover, size = 13, onLight = true })
        end
    end
    if game.resultFocus then game.resultFocus:draw() end
    love.graphics.setColor(1, 1, 1, 1)
end

return Results
