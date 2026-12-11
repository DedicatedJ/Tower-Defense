-- Main menu: a red banner hanging from a gold rod over the tower painting.
-- On the right: the campaign card (who is playing, stars, next
-- battlefield) above the prestige card.
--
-- Everything is drawn in design space (Theme.pushDesign). The banner keeps
-- its 1024 x 768 geometry and is shifted toward the window's left edge on
-- wide windows; the right column is anchored to the window's right and
-- bottom edges (Theme.designBounds), as in the WideMenu artboard.

local MenuState = {}
MenuState.__index = MenuState

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'
local Error = require 'utils.error'
local Save = require 'systems.save'
local Theme = require 'systems.theme'
local FactionArt = require 'data.faction_art'
local Selection = require 'utils.selection'
local Prestige = require 'systems.prestige'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'

local VERSION = "v0.1.0"

-- Banner geometry in banner-local design pixels. The whole banner (and its
-- buttons) is drawn translated by (self.dx, self.dy).
local BANNER = { x = 72, y = 26, w = 336, h = 690, notch = 50 }
local BANNER_LEFT, BANNER_RIGHT = 34, 446 -- rod knobs, in banner-local x

-- Width of the design view at which the widescreen layout kicks in.
local WIDE_AT = 1180

local INK = Theme.colors.ink
local INK_MUTED = Theme.colors.inkMuted

function MenuState.new()
    local self = setmetatable({}, MenuState)
    self.title = "Tower Defense"
    self.background = nil
    self.timer = Timer.new()
    self.items = {}
    self.focus = Focus.new()
    self.hoverTick = Sfx.hoverTracker()
    self.dx, self.dy = 0, 0
    return self
end

function MenuState:init()
    self.background = Theme.image("sprites/ui/backgrounds/menu.jpg")
        or Theme.image("sprites/ui/menu_background.png")
end

function MenuState:enter()
    -- Read the profile once; reading it every frame re-reports a missing save
    self.profile = Save.getCurrentProfile()
    self.campaign = self:campaignInfo()
    self:layout()
end

-- Back from a pushed overlay (settings, tutorial, confirm...): the window
-- size or the profile may have changed.
function MenuState:resume()
    self.profile = Save.getCurrentProfile()
    self.campaign = self:campaignInfo()
    self:layout()
end

function MenuState:resize()
    self:layout()
end

function MenuState:update(dt)
    self.timer:update(dt)
    local w, h = love.graphics.getDimensions()
    if w ~= self.layoutW or h ~= self.layoutH then self:layout() end
end

------------------------------------------------------------------------
-- Campaign data
------------------------------------------------------------------------

-- Short description of the saved campaign for the Continue button.
local function continueSubtitle(profile)
    local saved = require('systems.battle_save').read()
    if saved then return "Resume " .. require('systems.battle_save').describe(saved) end
    local faction = Selection.resolveFaction(profile.selectedFaction)
    if not faction then return "Resume your campaign" end
    local parts = { FactionArt.title(faction) }
    local hero = Selection.resolveHero(faction, profile.selectedHero)
    if hero and hero.name then parts[#parts + 1] = hero.name end
    if profile.currentLevel then parts[#parts + 1] = "Level " .. profile.currentLevel end
    return table.concat(parts, " · ")
end

-- The faction's battlefields (data/levels.lua).
local function factionLevels(faction)
    local id = faction and faction.id
    if not id then return nil end
    local list = require('data.levels').list(id)
    return (list and #list > 0) and list or nil
end

function MenuState:campaignInfo()
    local p = self.profile
    if not p or not p.selectedFaction then return nil end
    local faction = Selection.resolveFaction(p.selectedFaction)
    if not faction then return nil end
    local hero = Selection.resolveHero(faction, p.selectedHero)
    local info = {
        faction = faction,
        factionId = faction.id,
        hero = hero,
        player = p.playerName,
        title = FactionArt.title(faction),
    }
    local levels = factionLevels(faction)
    if levels then
        info.levelCount = #levels
        info.cleared, info.stars = 0, 0
        for i, level in ipairs(levels) do
            local r = Save.getLevelResult(level.id)
            if r and (r.wins or 0) > 0 then
                info.cleared = info.cleared + 1
            elseif not info.next then
                info.next, info.nextIndex = level, i
            end
            info.stars = info.stars + (r and r.stars or 0)
        end
    else
        info.stars = Save.totalStars()
    end
    return info
end

------------------------------------------------------------------------
-- Layout
------------------------------------------------------------------------

-- Builds the clickable items in banner-local design coordinates and the
-- right column rects in design coordinates.
function MenuState:layout()
    self.layoutW, self.layoutH = love.graphics.getDimensions()
    local b = Theme.designBounds()
    self.bounds = b
    self.wide = (b.right - b.left) >= WIDE_AT
    -- Banner: near the window's left edge when wide, else where it was
    self.dx = self.wide and math.floor(b.left + 88 - BANNER_LEFT) or 0
    self.dy = math.floor(b.top)

    local profile = self.profile
    local hasSave = profile ~= nil and profile.selectedFaction ~= nil
    local cx = BANNER.x + BANNER.w / 2
    local bx, bw = BANNER.x + 44, BANNER.w - 88
    local y = 252

    local items = {}
    if hasSave then
        items[#items + 1] = { id = "continue", label = "Continue", style = "gilt",
            sub = continueSubtitle(profile), x = bx, y = y, width = bw, height = 62,
            action = function() self:continueGame() end }
        y = y + 72
        items[#items + 1] = { id = "new", label = "New Game", style = "ghost",
            x = bx, y = y, width = bw, height = 46, action = function() self:startNewGame() end }
        y = y + 56
    else
        items[#items + 1] = { id = "new", label = "New Game", style = "gilt",
            x = bx, y = y, width = bw, height = 62, action = function() self:startNewGame() end }
        y = y + 72
    end
    items[#items + 1] = { id = "load", label = "Load Game", style = "ghost",
        x = bx, y = y, width = bw, height = 46, action = function() self:loadGame() end }
    y = y + 60

    -- Settings ◆ Tutorial / Achievements ◆ Credits (two rows fit the banner)
    local font = Theme.font("caps", 13)
    local rows = {
        {
            { id = "settings", label = "Settings", action = function() self:openSettings() end },
            { id = "tutorial", label = "Tutorial", action = function() self:openTutorial() end },
        },
        {
            { id = "achievements", label = "Achievements", action = function() self:openAchievements() end },
            { id = "credits", label = "Credits", action = function() self:openCredits() end },
        },
    }
    local gap = 36
    self.separators = {}
    for _, links in ipairs(rows) do
        local total = -gap
        for _, l in ipairs(links) do
            l.textW = Theme.trackedWidth(l.label:upper(), font, 1)
            total = total + l.textW + gap
        end
        local lx = cx - total / 2
        for i, l in ipairs(links) do
            items[#items + 1] = { id = l.id, label = l.label, style = "link", radius = 10,
                x = lx - 6, y = y + 5, width = l.textW + 12, height = 30, action = l.action }
            lx = lx + l.textW + gap
            if i < #links then
                self.separators[#self.separators + 1] = { x = lx - gap / 2, y = y + 20 }
            end
        end
        y = y + 40
    end

    -- Quit, at the foot of the banner
    local quitW = Theme.trackedWidth("QUIT", font, 2) + 32
    items[#items + 1] = { id = "quit", label = "Quit", style = "quit", radius = 12,
        x = cx - quitW / 2, y = 562, width = quitW, height = 40,
        action = function() self:quitGame() end }

    for _, item in ipairs(items) do
        local action = item.action
        item.activate = function()
            Sfx.play("click")
            action()
        end
    end
    self.items = items
    self.focus:setItems(items)

    self:layoutColumn()
    return items
end

-- Right column: prestige card at the bottom right, campaign card above it
-- when there is room for it.
function MenuState:layoutColumn()
    local b = self.bounds
    local wide = self.wide
    local margin = wide and 68 or 36
    local colW = wide and 372 or 338
    local right = b.right - margin
    local bottom = b.bottom - (wide and 68 or 38)
    local x = right - colW

    -- Prestige: taller on wide windows, where the boons list fits
    local boonCount = Prestige.MAX_LEVEL or 0
    local prestigeH = 95
    self.showBoons = false
    local level = self:prestigeLevel()
    if wide and level == 0 and boonCount > 0 then
        self.showBoons = true
        prestigeH = 95 + 18 + boonCount * 28 + 14
    end
    self.prestigeRect = { x = x, y = bottom - prestigeH, width = colW, height = prestigeH }

    self.campaignRect = nil
    if self.campaign then
        local h = wide and 214 or 184
        local cy = self.prestigeRect.y - (wide and 20 or 16) - h
        local bannerRight = self.dx + BANNER_RIGHT
        if cy >= b.top + 24 and x >= bannerRight + 20 then
            self.campaignRect = { x = x, y = cy, width = colW, height = h }
        end
    end
end

function MenuState:prestigeLevel()
    local profile = self.profile or Save.getCurrentProfile()
    return (profile and profile.prestigeLevel) or 0
end

-- Item under a design-space point (nil when none).
function MenuState:itemAtDesign(dx, dy)
    local lx, ly = dx - self.dx, dy - self.dy
    for _, item in ipairs(self.items) do
        if Theme.hit(item, lx, ly) then return item end
    end
    return nil
end

-- Item under a window point.
function MenuState:itemAt(x, y)
    return self:itemAtDesign(Theme.toDesign(x, y))
end

------------------------------------------------------------------------
-- Drawing: banner
------------------------------------------------------------------------

local function bannerOutline()
    local b = BANNER
    return {
        b.x, b.y,
        b.x + b.w, b.y,
        b.x + b.w, b.y + b.h,
        b.x + b.w / 2, b.y + b.h - b.notch,
        b.x, b.y + b.h,
    }
end

local function drawTassel(x, y)
    love.graphics.setColor(0.79, 0.64, 0.29, 1)
    love.graphics.setLineWidth(2)
    love.graphics.line(x, y, x, y + 8)
    Theme.circle(x, y + 13, 6, Theme.stops.goldKnob)
    Theme.setColor(Theme.colors.gold)
    love.graphics.polygon("fill", x - 6, y + 19, x + 6, y + 19, x + 9, y + 25, x - 9, y + 25)
    love.graphics.setColor(0.85, 0.69, 0.35, 1)
    love.graphics.setLineWidth(1.6)
    love.graphics.setLineStyle("smooth")
    local strands = { { -7, -10, 24 }, { -4, -5, 26 }, { -1, -1, 27 }, { 2, 3, 26 }, { 5, 7, 25 }, { 8, 11, 23 } }
    for _, s in ipairs(strands) do
        love.graphics.line(x + s[1], y + 25, x + s[2], y + 25 + s[3])
    end
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Dashed polyline (embroidery stitch).
local function dashedLine(points, dash, gap)
    for i = 1, #points - 3, 2 do
        local x1, y1, x2, y2 = points[i], points[i + 1], points[i + 2], points[i + 3]
        local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
        local dx, dy = (x2 - x1) / len, (y2 - y1) / len
        local d = 0
        while d < len do
            local e = math.min(d + dash, len)
            love.graphics.line(x1 + dx * d, y1 + dy * d, x1 + dx * e, y1 + dy * e)
            d = d + dash + gap
        end
    end
end

function MenuState:drawBanner()
    local b = BANNER
    local outline = bannerOutline()

    -- Fabric: lighter in the middle, darker toward the edges
    Theme.withMask(function()
        love.graphics.polygon("fill", outline)
    end, function()
        Theme.fill(b.x, b.y, b.w, b.h, 0,
            { Theme.hex("#6A2429"), Theme.hex("#5C1E23"), Theme.hex("#3E1216") }, { mode = "horizontal" })
        -- Embroidered diamond columns along both sides
        love.graphics.setColor(0.83, 0.67, 0.31, 0.75)
        for y = b.y + 2, b.y + b.h - 16, 14 do
            for _, cx in ipairs({ b.x + 8, b.x + b.w - 8 }) do
                love.graphics.polygon("fill", cx, y, cx + 4, y + 5, cx, y + 10, cx - 4, y + 5)
            end
        end
    end)

    -- Gold edge, inner trim and stitching
    love.graphics.setLineJoin("bevel")
    Theme.setColor(Theme.colors.gold)
    love.graphics.setLineWidth(3)
    love.graphics.polygon("line", outline)
    love.graphics.setLineWidth(1.5)
    love.graphics.line(b.x + 16, b.y, b.x + 16, b.y + 668, b.x + b.w / 2, b.y + 624,
        b.x + b.w - 16, b.y + 668, b.x + b.w - 16, b.y)
    love.graphics.setColor(0.94, 0.82, 0.48, 0.45)
    love.graphics.setLineWidth(1)
    dashedLine({ b.x + 24, b.y, b.x + 24, b.y + 656, b.x + b.w / 2, b.y + 614,
        b.x + b.w - 24, b.y + 656, b.x + b.w - 24, b.y }, 4, 4)
    love.graphics.setLineJoin("miter")

    -- Tassels at the two corners and the notch
    drawTassel(b.x, b.y + b.h)
    drawTassel(b.x + b.w, b.y + b.h)
    drawTassel(b.x + b.w / 2, b.y + b.h - b.notch)

    -- Hanging cord, ring and rod
    love.graphics.setColor(0.72, 0.6, 0.35, 1)
    love.graphics.setLineWidth(2)
    love.graphics.line(78, 28, 240, 4, 402, 28)
    Theme.setColor(Theme.colors.goldLight)
    love.graphics.setLineWidth(3)
    love.graphics.circle("line", 240, 5, 5, 24)
    love.graphics.setLineWidth(1)
    Theme.rod(52, 28.5, 376)
end

function MenuState:drawBannerContent(hovered)
    local cx = BANNER.x + BANNER.w / 2

    local eyebrow = Theme.font("caps", 11)
    Theme.setColor(Theme.colors.goldLight)
    Theme.printTracked("THREE FACTIONS · ONE KEEP", cx, 72, eyebrow, 3.3, "center")

    local display = Theme.font("display", 44)
    Theme.printShadowed("Tower", cx, 98, display, Theme.colors.textBright, "center")
    Theme.printShadowed("Defense", cx, 146, display, Theme.colors.textBright, "center")

    Theme.divider(cx, 224, 100)

    local linkFont = Theme.font("caps", 13)
    for _, item in ipairs(self.items) do
        local hover = hovered == item
        if item.style == "gilt" then
            Theme.giltButton(item, item.label, { hover = hover, size = 17, sub = item.sub })
        elseif item.style == "ghost" then
            Theme.ghostButton(item, item.label, { hover = hover, size = 15, semi = true })
        elseif item.style == "link" then
            Theme.setColor(hover and Theme.colors.goldPale or Theme.colors.text)
            Theme.printTracked(item.label:upper(), item.x + item.width / 2,
                item.y + (item.height - linkFont:getHeight()) / 2, linkFont, 1, "center")
        elseif item.style == "quit" then
            Theme.setColor(hover and Theme.colors.goldPale or Theme.hex("#E2C6AE"))
            Theme.printTracked("QUIT", item.x + item.width / 2,
                item.y + (item.height - linkFont:getHeight()) / 2, linkFont, 2, "center")
        end
    end
    for _, sep in ipairs(self.separators or {}) do
        Theme.diamond(sep.x, sep.y, 3.5, Theme.colors.gold)
    end

    Theme.setColor(Theme.hex("#CBAE98"))
    Theme.print(VERSION, cx, 606, Theme.font("italic", 13), "center")
end

------------------------------------------------------------------------
-- Drawing: right column
------------------------------------------------------------------------

-- Parchment card with the inset hairline the artboards use.
local function card(r, radius)
    Theme.parchment(r.x, r.y, r.width, r.height, radius, { hairline = false })
    Theme.outline(r.x, r.y, r.width, r.height, radius, { 0.54, 0.42, 0.2, 0.55 }, 1, 7)
end

local function fitText(text, font, width)
    if font:getWidth(text) <= width then return text end
    while #text > 1 and font:getWidth(text .. "...") > width do
        text = text:sub(1, -2)
    end
    return text .. "..."
end

function MenuState:drawCampaign()
    local r, info = self.campaignRect, self.campaign
    if not r or not info then return end
    local wide = self.wide
    local accent = Theme.colors.gold
    card(r, wide and 32 or 26)

    -- Portrait medallion
    local pr = wide and 36 or 30
    local px, py = r.x + 26 + pr, r.y + 24 + pr
    love.graphics.setColor(0, 0, 0, 0.25)
    love.graphics.circle("fill", px, py + 2, pr + 3, 48)
    Theme.withMask(function() love.graphics.circle("fill", px, py, pr, 48) end, function()
        love.graphics.setColor(0.2, 0.14, 0.08, 1)
        love.graphics.circle("fill", px, py, pr, 48)
        local img = Theme.image(FactionArt.portrait(info.hero))
        if img then
            Theme.drawCover(img, px - pr, py - pr, pr * 2, pr * 2, 0.5, 0.12)
        else
            local art = FactionArt.factions[info.factionId]
            Theme.shield(px, py + 2, pr * 1.2, art and art.sigil or "radiant", Theme.factionColors[info.factionId])
        end
    end)
    Theme.setColor(accent)
    love.graphics.setLineWidth(3)
    love.graphics.circle("line", px, py, pr + 1.5, 48)
    love.graphics.setLineWidth(1)

    -- Who and how far
    local tx = px + pr + 16
    local tw = r.x + r.width - 24 - tx
    local eyebrowFont = Theme.font("caps", 11)
    local titleFont = Theme.font("caps", wide and 23 or 20)
    local subFont = Theme.font("italic", wide and 17 or 15)
    local owner = info.player and (info.player:upper() .. "'S CAMPAIGN") or "YOUR CAMPAIGN"
    eyebrowFont = Theme.capsFontFor(owner, 11)
    local ty = py - (eyebrowFont:getHeight() + titleFont:getHeight() + subFont:getHeight() - 6) / 2
    Theme.setColor(INK_MUTED)
    Theme.printTracked(fitText(owner, eyebrowFont, tw - 30), tx, ty, eyebrowFont, 2.4)
    Theme.setColor(INK)
    Theme.print(fitText(info.title or "", titleFont, tw), tx, ty + eyebrowFont:getHeight(), titleFont)
    local parts = {}
    if info.hero and info.hero.name then parts[#parts + 1] = info.hero.name end
    if info.levelCount then
        parts[#parts + 1] = string.format("%d of %d stars", info.stars or 0, info.levelCount * 3)
    else
        parts[#parts + 1] = string.format("%d %s", info.stars or 0, info.stars == 1 and "star" or "stars")
    end
    Theme.setColor(INK_MUTED)
    Theme.print(fitText(table.concat(parts, " · "), subFont, tw), tx,
        ty + eyebrowFont:getHeight() + titleFont:getHeight() - 6, subFont)

    -- Next battlefield
    local bx, by = r.x + 18, py + pr + 16
    local bw, bh = r.width - 36, r.y + r.height - 18 - by
    Theme.solid(bx, by, bw, bh, 18, { 0.54, 0.42, 0.2, 0.13 })
    local thW, thH = wide and 120 or 86, bh - 20
    local thX, thY = bx + 10, by + 10
    local level = info.next
    -- ground plate in small (built once, outside the mask)
    local thumb = level and (level.thumbnail or require('systems.plate').thumbnail(level.id))
    Theme.withMask(function()
        love.graphics.rectangle("fill", thX, thY, thW, thH, 10, 10, 16)
    end, function()
        if thumb then
            Theme.drawCover(thumb, thX, thY, thW, thH)
        else
            local map = Theme.image("sprites/ui/backgrounds/faction_select.jpg")
            local focus = ({ { 0.2, 0.3 }, { 0.75, 0.35 }, { 0.5, 0.75 } })[info.nextIndex or 1] or { 0.5, 0.5 }
            if map then
                Theme.drawCover(map, thX, thY, thW, thH, focus[1], focus[2], 1, 2.4)
            else
                love.graphics.setColor(0.3, 0.45, 0.4, 1)
                love.graphics.rectangle("fill", thX, thY, thW, thH)
            end
        end
        if not level then
            love.graphics.setColor(0.05, 0.03, 0.02, 0.45)
            love.graphics.rectangle("fill", thX, thY, thW, thH)
        end
    end)
    Theme.outline(thX, thY, thW, thH, 10, { 0.48, 0.34, 0.09, 0.6 }, 1)

    local nx = thX + thW + 14
    local nw = bx + bw - 12 - nx
    local capsFont = Theme.font("caps", wide and 11 or 10)
    local nameFont = Theme.font("caps", wide and 19 or 16)
    local lineFont = Theme.font("body", wide and 16 or 14)
    local blockH = capsFont:getHeight() + nameFont:getHeight() + lineFont:getHeight() - 4
    local ny = by + (bh - blockH) / 2
    local eyebrow, name, line
    if level then
        eyebrow = "NEXT BATTLEFIELD"
        name = level.name or tostring(level.id)
        line = string.format("Battlefield %d of %d", info.nextIndex or 1, info.levelCount or 1)
    elseif info.levelCount then
        eyebrow = "CAMPAIGN"
        name = "All battlefields won"
        line = string.format("%d of %d cleared", info.cleared or 0, info.levelCount)
    else
        eyebrow = "CAMPAIGN"
        name = "Battlefields"
        line = "Continue to choose one"
    end
    Theme.setColor(INK_MUTED)
    Theme.printTracked(eyebrow, nx, ny, capsFont, 2)
    Theme.setColor(INK)
    Theme.print(fitText(name, nameFont, nw), nx, ny + capsFont:getHeight(), nameFont)
    Theme.setColor(INK_MUTED)
    Theme.print(fitText(line, lineFont, nw), nx, ny + capsFont:getHeight() + nameFont:getHeight() - 4, lineFont)
    love.graphics.setColor(1, 1, 1, 1)
end

function MenuState:drawPrestige()
    local r = self.prestigeRect
    local level = self:prestigeLevel()
    local x, y, w = r.x, r.y, r.width
    local h = 95
    card(r, self.showBoons and 30 or h / 2)

    local capsFont = Theme.font("caps", 11)
    local mainFont = Theme.font("medium", 18)
    local subFont = Theme.font("italic", 14)
    local tx = x + 95
    local blockH = capsFont:getHeight() + mainFont:getHeight() + subFont:getHeight() - 4
    local ty = y + (h - blockH) / 2

    local main, sub
    if level > 0 then
        local current = Prestige.getBonus(level)
        local nextBonus = Prestige.getBonus(level + 1)
        main = current and current.description:gsub("^%l", string.upper) or ("Prestige " .. Theme.roman(level))
        sub = nextBonus and ("Next boon: " .. nextBonus.description) or "Every boon earned"
        Theme.seal(x + 13 + 32, y + h / 2, 32, Theme.roman(level), Theme.font("display", 21))
    else
        -- Not prestiged yet: how far the campaign is from it
        Theme.orb(x + 13 + 32, y + h / 2, 28)
        Theme.crown(x + 13 + 32, y + h / 2, 12)
        local profile = self.profile
        local won, total = 0, 0
        if profile then won, total = Prestige.progress(profile) end
        if profile and total > 0 and won >= total then
            main = "Ready to prestige"
            sub = "Open the camp and press P"
        elseif profile and total > 0 then
            main = "Win every battlefield"
            sub = won .. " of " .. total .. " won, then restart stronger"
        else
            main = "Win every battlefield"
            sub = "Then restart the campaign stronger"
        end
    end

    Theme.setColor(INK_MUTED)
    Theme.printTracked("PRESTIGE", tx, ty, capsFont, 2.6, "left")
    Theme.setColor(INK)
    Theme.print(fitText(main, mainFont, w - 95 - 22), tx, ty + capsFont:getHeight() - 1, mainFont)
    Theme.setColor(INK_MUTED)
    Theme.print(fitText(sub, subFont, w - 95 - 22), tx, ty + capsFont:getHeight() + mainFont:getHeight() - 4, subFont)

    if self.showBoons then
        -- The boons prestige grants, one per level
        local ly = y + h + 4
        love.graphics.setColor(0.54, 0.42, 0.2, 0.35)
        love.graphics.line(x + 26, ly, x + w - 26, ly)
        local rowFont = Theme.font("body", 16)
        local numFont = Theme.font("caps", 11)
        for i = 1, Prestige.MAX_LEVEL do
            local bonus = Prestige.getBonus(i)
            local ry = ly + 14 + (i - 1) * 28
            local ccx = x + 45
            love.graphics.setColor(0.54, 0.42, 0.2, 0.7)
            love.graphics.setLineWidth(1.5)
            love.graphics.circle("line", ccx, ry + 10, 11, 32)
            love.graphics.setLineWidth(1)
            Theme.setColor(INK_MUTED)
            Theme.print(Theme.roman(i), ccx, ry + 10 - numFont:getHeight() / 2, numFont, "center")
            local text = bonus and bonus.description:gsub("^%l", string.upper) or ""
            Theme.print(fitText(text, rowFont, w - 95 - 22), tx, ry + 10 - rowFont:getHeight() / 2 - 1, rowFont)
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function MenuState:draw()
    Theme.background(self.background, {
        mode = "radial", center = { 0.7, 0.4 },
        stops = { { 0.03, 0.04, 0.07, 0 }, { 0.03, 0.04, 0.07, 0.5 }, { 0.03, 0.04, 0.07, 0.88 } },
    })

    local mx, my = Theme.toDesign(love.mouse.getPosition())
    local hovered = self:itemAtDesign(mx, my)
    Theme.pushDesign()

    love.graphics.push()
    love.graphics.translate(self.dx, self.dy)
    self:drawBanner()
    self:drawBannerContent(hovered)
    -- No ring while an overlay (settings, tutorial, confirm) is on top
    if Gamestate.current() == self then self.focus:draw() end
    love.graphics.pop()

    self:drawCampaign()
    self:drawPrestige()

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function MenuState:mousemoved(x, y)
    local item = self:itemAt(x, y)
    self.hoverTick(item and item.id)
    if item then self.focus:hover(item.id) end
end

function MenuState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local item = self:itemAt(x, y)
    if item then
        self.focus:hover(item.id)
        item.activate()
    end
end

-- The banner is a list: Up / Down go row by row (the two link rows keep
-- the column), Left / Right move inside a link row.
function MenuState:moveFocus(dRow, dCol)
    local cur = self.focus:current()
    if not cur then return end
    local rows, r, c = {}, nil, nil
    for _, item in ipairs(self.items) do
        local last = rows[#rows]
        if last and last[1].style == "link" and item.style == "link" and last[1].y == item.y then
            last[#last + 1] = item
        else
            rows[#rows + 1] = { item }
        end
        if item == cur then r, c = #rows, #rows[#rows] end
    end
    if not r then return end
    local target
    if dRow ~= 0 then
        local row = rows[r + dRow]
        if row then target = row[math.min(c, #row)] end
    else
        target = rows[r][c + dCol]
    end
    if target then
        self.focus:setById(target.id)
        Sfx.play("hover")
    end
end

function MenuState:keypressed(key)
    if key == "escape" then
        -- Back, from the root screen, means leaving the game: ask first
        self:quitGame()
    elseif key == "up" then self:moveFocus(-1, 0)
    elseif key == "down" then self:moveFocus(1, 0)
    elseif key == "left" then self:moveFocus(0, -1)
    elseif key == "right" then self:moveFocus(0, 1)
    else
        self.focus:keypressed(key)
    end
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

function MenuState:continueGame()
    local currentProfile = Save.getCurrentProfile()
    if not currentProfile then
        Error.handle(Error.TYPES.GAME, "NO_SAVE_FOUND", "No save game found to continue")
        return
    end

    -- A saved battle comes first: straight back into it
    local battle = require('systems.battle_save').resume()
    if battle then
        Gamestate.switch(battle)
        return
    end

    if currentProfile.selectedFaction and currentProfile.selectedHero then
        local hubState = require('states.hub').new()
        hubState:setup(currentProfile.selectedFaction, currentProfile.selectedHero)
        Gamestate.switch(hubState)
    else
        Gamestate.switch(require('states.faction_select').new())
    end
end

function MenuState:startNewGame()
    Gamestate.switch(require('states.load_game').new())
end

function MenuState:loadGame()
    Gamestate.switch(require('states.load_game').new())
end

function MenuState:openSettings()
    Gamestate.push(require('states.settings').new())
end

function MenuState:openTutorial()
    Gamestate.push(require('states.tutorial').new())
end

function MenuState:openAchievements()
    Gamestate.push(require('states.achievement').new())
end

function MenuState:openCredits()
    Gamestate.push(require('states.credits').new())
end

-- "Last saved today at 14:02" style text for a profile timestamp.
local function savedText(ts)
    if type(ts) ~= "number" then return nil end
    local now = os.time()
    local day = os.date("*t", ts)
    local today = os.date("*t", now)
    local yesterday = os.date("*t", now - 86400)
    local clock = os.date("%H:%M", ts)
    if day.year == today.year and day.yday == today.yday then
        return "Last saved today at " .. clock
    elseif day.year == yesterday.year and day.yday == yesterday.yday then
        return "Last saved yesterday at " .. clock
    end
    return "Last saved " .. os.date("%d %B %Y", ts):gsub("^0", "") .. " at " .. clock
end

function MenuState:quitGame()
    local profile = Save.getCurrentProfile()
    local facts = {}
    local saved = profile and savedText(profile.timestamp)
    if saved then
        facts[#facts + 1] = { text = saved, kind = "info" }
    else
        facts[#facts + 1] = { text = "No campaign has been saved yet", kind = "info" }
    end
    facts[#facts + 1] = { text = "Campaign progress is saved after every battle", kind = "keep" }
    Gamestate.push(require('states.confirm').new({
        eyebrow = "Leaving the keep",
        title = "Quit to desktop?",
        facts = facts,
        safe = "Stay", risky = "Quit Game",
        escHint = "stays",
        onConfirm = function() love.event.quit() end,
    }))
end

return MenuState
