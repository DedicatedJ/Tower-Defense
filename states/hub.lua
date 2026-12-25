-- War camp hub between battles: champion card on the left; faction,
-- campaign progress, actions (the World map once map 6 is won) and the faction's Armory on the right.
-- Laid out at 1280 x 720 (Theme.designTransform scales it to the window).

local HubState = {}
HubState.__index = HubState

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'
local Error = require 'utils.error'
local Theme = require 'systems.theme'
local FactionArt = require 'data.faction_art'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'
local Save = require 'systems.save'

local LEFT = { x = 104, y = 124, width = 440, height = 528 }
local RIGHT_X, RIGHT_W = 572, 604

function HubState.new()
    local self = setmetatable({}, HubState)
    self.selectedFaction = nil
    self.selectedHero = nil
    self.timer = Timer.new()
    self.focus = Focus.new()
    self.hoverTick = Sfx.hoverTracker()
    return self
end

-- HUMP calls init() with no arguments the first time a state is switched to.
-- Callers that have real data call setup(...) before switching; init() only
-- fills in defaults when that didn't happen.
function HubState:init()
    if not self.isSetUp then
        self:setup()
    end
end

function HubState:setup(faction, hero)
    self.isSetUp = true
    -- Saved profiles pass ids, the selection screens pass tables
    local Selection = require("utils.selection")
    self.selectedFaction = Selection.resolveFaction(faction)
    self.selectedHero = Selection.resolveHero(self.selectedFaction, hero)

    self.background = Theme.image("assets/backgrounds/hub_background.png")
        or Theme.image("sprites/ui/backgrounds/faction_select.jpg")

    self:layout()
end

function HubState:layout()
    self.backRect = { x = 40, y = 30, width = 104, height = 44 }
    self.factionRect = { x = RIGHT_X, y = 124, width = RIGHT_W, height = 196 }
    self.battleRect = { x = RIGHT_X, y = 334, width = RIGHT_W, height = 64 }
    local half = (RIGHT_W - 16) / 2
    -- Once map 6 is won the World map takes half of the March row
    self.worldOpen = require('states.world_map').isOpen(self.selectedFaction)
    if self.worldOpen then
        self.battleRect.width = half
        self.worldRect = { x = RIGHT_X + half + 16, y = 334, width = half, height = 64 }
    end
    local third = (RIGHT_W - 32) / 3
    self.upgradeRect = { x = RIGHT_X, y = 410, width = third, height = 50 }
    self.shopRect = { x = RIGHT_X + third + 16, y = 410, width = third, height = 50 }
    self.bestiaryRect = { x = RIGHT_X + (third + 16) * 2, y = 410, width = third, height = 50 }
    self.armoryRect = { x = RIGHT_X, y = 474, width = RIGHT_W, height = 178 }
    -- The PRESTIGE stat on the faction card opens the Prestige screen
    local colW = RIGHT_W / 4
    self.prestigeRect = { x = RIGHT_X + colW * 3 + 6, y = 124 + 116, width = colW - 12, height = 64 }
    -- Settings gear, left of the crowns capsule (owner, 2026-12-16)
    local purseW = Theme.crownPurseWidth(require('systems.treasury').balance())
    self.gearRect = { x = Theme.DESIGN_W - 40 - purseW - 12 - 44, y = 30, width = 44, height = 44 }

    -- Keyboard / pad focus (March to Battle first)
    self.targets = {
        { id = "battle", rect = self.battleRect, action = self.goToLevelSelect },
        { id = "upgrade", rect = self.upgradeRect, action = self.goToTowerUpgrades },
        { id = "shop", rect = self.shopRect, action = self.goToShop },
        { id = "bestiary", rect = self.bestiaryRect, action = self.goToBestiary },
        { id = "prestige", rect = self.prestigeRect, action = self.goToPrestige },
        { id = "champion", rect = LEFT, action = self.goToChampion },
        { id = "settings", rect = self.gearRect, action = self.openSettings },
        { id = "back", rect = self.backRect, action = self.goBack, back = true },
    }
    if self.worldOpen then
        table.insert(self.targets, 2, { id = "world", rect = self.worldRect, action = self.goToWorldMap })
    end
    local items = {}
    for _, t in ipairs(self.targets) do
        local r = t.rect
        items[#items + 1] = { id = t.id, x = r.x, y = r.y, width = r.width, height = r.height,
            activate = function() self:activate(t) end }
    end
    self.focus:setItems(items)
    self.focus:setById(self.worldOpen and "world" or "battle")

    -- Champion text that only changes with the selection
    local hero = self.selectedHero
    self.heroLines = {}
    self.abilities = {}
    if hero then
        self.heroLines = Theme.wrap(hero.description or "", Theme.font("italic", 15), 226)
        local descFont = Theme.font("italic", 15)
        for _, ability in ipairs(hero.abilities or {}) do
            table.insert(self.abilities, {
                name = ability.name or "?",
                cooldown = ability.cooldown,
                lines = Theme.wrap(ability.description or "", descFont, 358),
            })
        end
    end
    local art = self:factionArt()
    self.blurbLines = Theme.wrap(art and art.blurb or (self.selectedFaction and self.selectedFaction.description or ""),
        Theme.font("italic", 15), 496)

    -- Towers this faction builds in battle, cheapest first
    self.towers = {}
    local ok, set = pcall(function()
        return require('states.game').towersFor(self.selectedFaction)
    end)
    if ok and set then
        for id, data in pairs(set) do
            table.insert(self.towers, { id = id, data = data })
        end
        table.sort(self.towers, function(a, b)
            if a.data.cost ~= b.data.cost then return a.data.cost < b.data.cost end
            return a.id < b.id
        end)
    end
end

function HubState:factionId()
    local f = self.selectedFaction
    return f and f.id and f.id:lower() or nil
end

function HubState:factionArt()
    local id = self:factionId()
    return id and FactionArt.factions[id] or nil
end

------------------------------------------------------------------------
-- Navigation (unchanged behavior)
------------------------------------------------------------------------

function HubState:goToLevelSelect()
    local LevelSelectState = require('states.level_select')
    if LevelSelectState then
        local levelSelect = LevelSelectState.new()

        -- Ensure faction data is valid before passing it
        if not self.selectedFaction then
            self.selectedFaction = {
                id = "default",
                name = "Default Faction",
                description = "Default faction for players"
            }
            Error.handle(Error.TYPES.GAME, "DEFAULT_FACTION", "Using default faction")
        elseif not self.selectedFaction.id then
            if self.selectedFaction.name then
                self.selectedFaction.id = string.lower(self.selectedFaction.name)
            else
                self.selectedFaction.id = "default"
            end
            Error.handle(Error.TYPES.GAME, "INCOMPLETE_FACTION", "Faction data incomplete, using name as ID")
        end

        if not self.selectedHero then
            self.selectedHero = {
                id = "default_hero",
                name = "Default Hero",
                description = "A basic hero"
            }
        end

        levelSelect:setup(self.selectedFaction, self.selectedHero)
        Gamestate.switch(levelSelect)
    else
        Error.handle(Error.TYPES.GAME, "MISSING_FEATURE", "Level Select")
    end
end

-- Maps 7 to 15; opens once map 6 is won
function HubState:goToWorldMap()
    if not self.worldOpen then return end
    local wm = require('states.world_map').new()
    wm:setup(self.selectedFaction, self.selectedHero)
    Gamestate.switch(wm)
end

function HubState:goToTowerUpgrades()
    local TowerUpgradeState = require('states.tower_upgrade')
    if TowerUpgradeState then
        local towerUpgrade = TowerUpgradeState.new()
        towerUpgrade:setup(self.selectedFaction, self.selectedHero)
        Gamestate.switch(towerUpgrade)
    else
        Error.handle(Error.TYPES.GAME, "MISSING_FEATURE", "Tower Upgrades")
    end
end

function HubState:goToShop()
    local ShopState = require('states.shop')
    if ShopState then
        local shop = ShopState.new()
        shop:setup(self.selectedFaction, self.selectedHero)
        Gamestate.switch(shop)
    else
        Error.handle(Error.TYPES.GAME, "MISSING_FEATURE", "Shop")
    end
end

function HubState:goToBestiary()
    local state = require('states.bestiary').new()
    state:setup(self.selectedFaction, self.selectedHero)
    Gamestate.switch(state)
end

function HubState:goToPrestige()
    local state = require('states.prestige').new()
    state:setup(self.selectedFaction, self.selectedHero)
    Gamestate.switch(state)
end

-- The champion card opens the champion screen to compare or switch heroes
function HubState:goToChampion()
    local state = require('states.hero_select').new()
    state:setup(self.selectedFaction, self.selectedHero, "change")
    Gamestate.switch(state)
end

function HubState:activate(t)
    Sfx.play(t.back and "back" or "click")
    t.action(self)
end

-- Settings opens over the Hub and returns to it
function HubState:openSettings()
    Gamestate.push(require('states.settings').new())
end

function HubState:goBack()
    local MenuState = require('states.menu')
    Gamestate.switch(MenuState.new())
end

function HubState:enter()
    self.timer:clear()
    self.profile = Save.getCurrentProfile()
    self.stars = Save.totalStars()
    self.prestigeReady = require('systems.prestige').canAscend(self.profile)
    local BattleSave = require('systems.battle_save')
    local snap = BattleSave.read()
    self.savedLine = BattleSave.describe(snap)
    self.savedInWorld = snap ~= nil and require('data.levels').isWorld(snap.levelId)
end

function HubState:update(dt)
    self.timer:update(dt)
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

local function countEntries(t)
    local n = 0
    if type(t) == "table" then
        for _ in pairs(t) do n = n + 1 end
    end
    return n
end

function HubState:drawChampion()
    local r = LEFT
    local hero = self.selectedHero
    local accent = Theme.factionColors[self:factionId()] or Theme.colors.goldLight
    Theme.glass(r.x, r.y, r.width, r.height, 20, { fill = { 30 / 255, 22 / 255, 16 / 255, 0.82 } })

    -- Portrait
    local px, py, pw, ph = r.x + 24, r.y + 24, 150, 200
    local pts = Theme.archPoints(px, py, pw, ph, 14)
    love.graphics.setColor(accent[1], accent[2], accent[3], 0.25)
    love.graphics.setLineWidth(8)
    love.graphics.polygon("line", pts)
    love.graphics.setLineWidth(1)
    Theme.withMask(function() love.graphics.polygon("fill", pts) end, function()
        love.graphics.setColor(0, 0, 0, 0.4)
        love.graphics.rectangle("fill", px, py, pw, ph)
        local img = Theme.image(FactionArt.portrait(hero))
        if img then
            Theme.drawCover(img, px, py, pw, ph, 0.5, 0.12)
        else
            local art = self:factionArt()
            Theme.shield(px + pw / 2, py + ph / 2 + 10, 64, art and art.sigil or "radiant", accent)
        end
    end)
    Theme.setColor(accent)
    love.graphics.setLineWidth(1.5)
    love.graphics.polygon("line", pts)
    love.graphics.setLineWidth(1)

    -- Level pill and experience bar on the portrait
    if hero then
        local okL, HeroLevel = pcall(require, 'systems.hero_level')
        local okX, xp = false, 0
        if okL then okX, xp = pcall(HeroLevel.xp, hero.id) end
        if okX then
            local level, into, need = HeroLevel.fromXp(xp)
            local lw, lh = 96, 30
            local lx, ly = px + (pw - lw) / 2, py + ph - lh - 8
            Theme.solid(lx, ly, lw, lh, 10, { 0.08, 0.055, 0.035, 0.88 })
            Theme.outline(lx, ly, lw, lh, 10, { 0.94, 0.82, 0.48, 0.55 }, 1)
            Theme.setColor(Theme.colors.goldLight)
            Theme.print("Level " .. level, lx + lw / 2, ly + 3, Theme.font("italic", 15), "center")
            love.graphics.setColor(0.25, 0.18, 0.1, 1)
            love.graphics.rectangle("fill", lx + 10, ly + lh - 8, lw - 20, 3, 1, 1)
            Theme.setColor(Theme.colors.goldLight)
            love.graphics.rectangle("fill", lx + 10, ly + lh - 8, need > 0 and (lw - 20) * into / need or lw - 20, 3, 1, 1)
        end
    end

    -- Name and description
    local tx = px + pw + 20
    Theme.setColor(accent)
    Theme.printTracked("CHAMPION", tx, py + 10, Theme.font("caps", 11), 2.4)
    -- The whole card opens the champion screen
    local cur = self.focus:current()
    local on = cur and cur.id == "champion"
    Theme.setColor(on and Theme.colors.goldLight or Theme.colors.textMuted)
    Theme.printTracked("CHANGE", r.x + r.width - 24, py + 11, Theme.font("capsSemi", 10), 1.8, "right")
    if not hero then
        Theme.setColor(Theme.colors.textMuted)
        Theme.print("No champion chosen", tx, py + 32, Theme.font("italic", 17))
        return
    end
    local nameFont = Theme.font("caps", 22)
    local y = py + 30
    for _, line in ipairs(Theme.wrap(hero.name or "Champion", nameFont, 226)) do
        Theme.setColor(Theme.colors.textBright)
        Theme.print(line, tx, y, nameFont)
        y = y + 28
    end
    Theme.setColor(Theme.colors.textMuted)
    Theme.print(FactionArt.title(self.selectedFaction) or "", tx, y, Theme.font("italic", 16))
    y = y + 30
    local descFont = Theme.font("italic", 15)
    Theme.setColor(Theme.hex("#D6C4A4"))
    Theme.printLines(self.heroLines, tx, y, descFont,
        { size = 15, pitch = 19, maxLines = 6, room = r.y + 238 - y, width = 226 })

    -- Abilities, cast in battle with their keys
    local cx = r.x + r.width / 2
    Theme.divider(cx, r.y + 248, 150, { 0.83, 0.67, 0.31, 0.7 })
    Theme.setColor(Theme.colors.gold)
    Theme.printTracked("ABILITIES", r.x + 24, r.y + 266, Theme.font("capsSemi", 12), 2.4)
    Theme.setColor(Theme.colors.textMuted)
    Theme.print(hero.role or "", r.x + r.width - 24, r.y + 263, Theme.font("italic", 15), "right")

    local bx, by, bw, bh = r.x + 16, r.y + 292, r.width - 32, r.height - 292 - 16
    Theme.solid(bx, by, bw, bh, 14, { 0.08, 0.055, 0.035, 0.45 })
    Theme.outline(bx, by, bw, bh, 14, { 0.94, 0.82, 0.48, 0.3 }, 1.5)
    local abilityFont = Theme.font("caps", 14)
    local Input = require 'systems.input'
    y = by + 14
    for i, ability in ipairs(self.abilities) do
        Theme.keycap(Input.label("ability" .. i), bx + 12, y + 1, { size = 10, height = 18, minWidth = 18 })
        Theme.setColor(Theme.colors.textBright)
        Theme.printTracked(ability.name:upper(), bx + 38, y, abilityFont, 0.8)
        if ability.cooldown then
            Theme.setColor(Theme.colors.textMuted)
            Theme.print(ability.cooldown .. "s cooldown", bx + bw - 14, y, Theme.font("italic", 14), "right")
        end
        Theme.setColor(Theme.hex("#D6C4A4"))
        Theme.printLines(ability.lines, bx + 38, y + 20, descFont,
            { size = 15, pitch = 18, maxLines = 2, room = math.min(52, by + bh - 10 - (y + 20)), width = 358 })
        y = y + 68
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function HubState:drawFactionCard()
    local r = self.factionRect
    local id = self:factionId()
    local art = self:factionArt()
    local accent = Theme.factionColors[id] or Theme.colors.goldLight
    Theme.glass(r.x, r.y, r.width, r.height, 20, { fill = { 30 / 255, 22 / 255, 16 / 255, 0.82 } })

    Theme.shield(r.x + 46, r.y + 52, 50, art and art.sigil or "radiant", accent)
    Theme.setColor(accent)
    Theme.printTracked((FactionArt.title(self.selectedFaction) or "No faction"):upper(),
        r.x + 86, r.y + 22, Theme.font("caps", 20), 1.4)
    Theme.setColor(Theme.hex("#D6C4A4"))
    for i = 1, math.min(#self.blurbLines, 2) do
        Theme.print(self.blurbLines[i], r.x + 86, r.y + 52 + (i - 1) * Theme.pitch(19, 15), Theme.font("italic", 15))
    end

    love.graphics.setColor(0.94, 0.82, 0.48, 0.22)
    love.graphics.line(r.x + 20, r.y + 112, r.x + r.width - 20, r.y + 112)

    local p = self.profile or {}
    local prestige = p.prestigeLevel or 0
    local stats = {
        { tostring(p.currentLevel or 1), "LEVEL" },
        { tostring(countEntries(p.completedLevels)), "VICTORIES" },
        { tostring(self.stars or 0), "STARS" },
        { prestige > 0 and Theme.roman(prestige) or "0", "PRESTIGE" },
    }
    local colW = r.width / #stats
    for i, st in ipairs(stats) do
        local cx = r.x + colW * (i - 0.5)
        Theme.setColor(Theme.colors.textBright)
        if i == 4 and self.prestigeReady then
            -- Ready to prestige: a pulsing gold seal instead of the number
            local pulse = Theme.reduceMotion() and 1 or (0.75 + 0.25 * math.sin(love.timer.getTime() * 3))
            love.graphics.setColor(0.94, 0.82, 0.48, 0.35 * pulse)
            love.graphics.setLineWidth(4)
            love.graphics.circle("line", cx, r.y + 139, 19, 40)
            love.graphics.setLineWidth(1)
            Theme.orb(cx, r.y + 139, 15)
            Theme.crown(cx, r.y + 139, 8)
        else
            Theme.print(st[1], cx, r.y + 124, Theme.font("caps", 22), "center")
        end
        Theme.setColor(Theme.colors.textMuted)
        if i == 4 then
            -- clickable: label in gold, READY when a prestige is waiting
            local hover = self.focus:current() and self.focus:current().id == "prestige"
            Theme.setColor((self.prestigeReady or hover) and Theme.colors.goldLight or Theme.colors.textMuted)
            Theme.printTracked(self.prestigeReady and "READY" or st[2], cx, r.y + 158,
                Theme.font("capsSemi", 10), 1.8, "center")
        else
            Theme.printTracked(st[2], cx, r.y + 158, Theme.font("capsSemi", 10), 1.8, "center")
        end
        if i > 1 then
            love.graphics.setColor(0.94, 0.82, 0.48, 0.18)
            love.graphics.line(r.x + colW * (i - 1), r.y + 126, r.x + colW * (i - 1), r.y + 172)
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function HubState:drawArmory()
    local r = self.armoryRect
    Theme.glass(r.x, r.y, r.width, r.height, 20, { fill = { 30 / 255, 22 / 255, 16 / 255, 0.82 } })
    Theme.setColor(Theme.colors.gold)
    Theme.printTracked("ARMORY", r.x + 20, r.y + 16, Theme.font("caps", 13), 2.6)
    Theme.setColor(Theme.colors.textMuted)
    Theme.print("Towers you can raise in battle", r.x + r.width - 20, r.y + 14, Theme.font("italic", 15), "right")

    local Tower = require("systems.tower")
    local n = #self.towers
    if n == 0 then return end
    local colW = math.min(150, (r.width - 40) / n)
    local startX = r.x + (r.width - colW * n) / 2
    local nameFont, costFont = Theme.font("capsSemi", 12), Theme.font("medium", 15)
    for i, t in ipairs(self.towers) do
        local cx = startX + colW * (i - 0.5)
        local cy = r.y + 74
        Theme.orb(cx, cy, 26)
        if not Tower.drawIcon(t.id, cx - 24, cy - 28, 48, 52) then
            Theme.diamond(cx, cy, 8, Theme.colors.goldDeep)
        end
        local name = (t.data.name or t.id):gsub("%s+Tower$", "")
        Theme.setColor(Theme.colors.textBright)
        -- Two-word names that would touch the next column stack on two lines
        local first, second = name:upper():match("^(%S+)%s+(.+)$")
        if first and Theme.trackedWidth(name:upper(), nameFont, 1) > colW - 10 then
            Theme.printTracked(first, cx, r.y + 101, nameFont, 1, "center")
            Theme.printTracked(second, cx, r.y + 115, nameFont, 1, "center")
        else
            Theme.printTracked(name:upper(), cx, r.y + 108, nameFont, 1, "center")
        end
        -- Battle price, with the Prestige II discount when earned
        local cost = t.data.cost or 0
        local disc = require('systems.prestige').bonuses().towerCost
        if disc > 0 then cost = math.floor(cost * (1 - disc) / 5 + 0.5) * 5 end
        local costText = tostring(cost)
        local w = 16 + costFont:getWidth(costText)
        Theme.coin(cx - w / 2 + 6, r.y + 138, 6)
        Theme.setColor(Theme.colors.goldPale)
        Theme.print(costText, cx - w / 2 + 16, r.y + 138 - costFont:getHeight() / 2 - 1, costFont)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

local function drawSwords(cx, cy, color)
    Theme.setColor(color)
    love.graphics.setLineWidth(2)
    love.graphics.line(cx - 7, cy - 7, cx + 6, cy + 6)
    love.graphics.line(cx + 7, cy - 7, cx - 6, cy + 6)
    love.graphics.line(cx + 2, cy + 7, cx + 7, cy + 2)
    love.graphics.line(cx - 2, cy + 7, cx - 7, cy + 2)
    love.graphics.line(cx + 6, cy + 6, cx + 9, cy + 9)
    love.graphics.line(cx - 6, cy + 6, cx - 9, cy + 9)
    love.graphics.setLineWidth(1)
end

function HubState:draw()
    Theme.background(self.background, {
        stops = { { 0.055, 0.04, 0.03, 0.62 }, { 0.055, 0.04, 0.03, 0.84 } },
    })

    local mx, my = Theme.toDesign(love.mouse.getPosition())
    Theme.pushDesign()

    Theme.backButton(self.backRect, "Menu", Theme.hit(self.backRect, mx, my))
    local title = FactionArt.title(self.selectedFaction)
    Theme.header(Theme.DESIGN_W / 2, (title and (title .. " · ") or "") .. "War Camp", "Muster Your Forces")
    Theme.crownPurse(require('systems.treasury').balance())
    local g = self.gearRect
    local ghover = Theme.hit(g, mx, my)
    Theme.glass(g.x, g.y, g.width, g.height, g.height / 2)
    if ghover then
        Theme.solid(g.x + 2, g.y + 2, g.width - 4, g.height - 4, (g.height - 4) / 2, { 0.94, 0.82, 0.48, 0.14 })
    end
    Theme.gear(g.x + g.width / 2, g.y + g.height / 2, 13, ghover and Theme.colors.goldPale or Theme.colors.text)

    self:drawChampion()
    self:drawFactionCard()

    -- Actions
    local b = self.battleRect
    local saved = self.savedLine and ("Saved battle: " .. self.savedLine) or nil
    if self.worldOpen then
        Theme.giltButton(self.worldRect, "World Map", { hover = Theme.hit(self.worldRect, mx, my), size = 17,
            sub = self.savedInWorld and saved or "Maps VII to XV" })
    end
    Theme.giltButton(b, "", { hover = Theme.hit(b, mx, my) })
    local font, subFont = Theme.font("caps", 17), Theme.font("italic", 14)
    local label = "MARCH TO BATTLE"
    local textW = Theme.trackedWidth(label, font, 2)
    local gx = b.x + (b.width - (textW + 30)) / 2
    local ty = b.y + (b.height - (font:getHeight() + subFont:getHeight() - 4)) / 2
    drawSwords(gx + 9, ty + font:getHeight() / 2, Theme.colors.inkButton)
    Theme.setColor(Theme.colors.inkButton)
    Theme.printTracked(label, gx + 30, ty, font, 2)
    love.graphics.setColor(0.29, 0.2, 0.06, 1)
    Theme.print(Theme.ellipsize(saved and not (self.worldOpen and self.savedInWorld) and saved or "Choose a battlefield", subFont, b.width - 24),
        b.x + b.width / 2, ty + font:getHeight() - 4, subFont, "center")

    Theme.ghostButton(self.upgradeRect, "Tower Upgrades", { hover = Theme.hit(self.upgradeRect, mx, my), size = 14 })
    Theme.ghostButton(self.shopRect, "Shop", { hover = Theme.hit(self.shopRect, mx, my), size = 14 })
    Theme.ghostButton(self.bestiaryRect, "Bestiary", { hover = Theme.hit(self.bestiaryRect, mx, my), size = 14 })

    self:drawArmory()
    self.focus:draw()

    Theme.setColor(Theme.colors.textMuted)
    Theme.print("Arrows choose  ·  Enter opens  ·  " .. (self.worldOpen and "W  world map  ·  " or "") .. "C  champion  ·  U  upgrades  ·  S  shop  ·  B  bestiary  ·  P  prestige  ·  Esc  menu",
        Theme.DESIGN_W / 2, 686, Theme.font("italic", 15), "center")

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function HubState:targetAt(x, y)
    local mx, my = Theme.toDesign(x, y)
    for _, t in ipairs(self.targets or {}) do
        if Theme.hit(t.rect, mx, my) then return t end
    end
end

function HubState:mousemoved(x, y)
    local t = self:targetAt(x, y)
    self.hoverTick(t and t.id)
    if t then self.focus:hover(t.id) end
end

function HubState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local t = self:targetAt(x, y)
    if t then
        self.focus:hover(t.id)
        self:activate(t)
    end
end

function HubState:keypressed(key)
    if key == "escape" then
        Sfx.play("back")
        self:goBack()
    elseif key == "space" then
        Sfx.play("click")
        self:goToLevelSelect()
    elseif key == "w" and self.worldOpen then
        Sfx.play("click")
        self:goToWorldMap()
    elseif key == "u" then
        Sfx.play("click")
        self:goToTowerUpgrades()
    elseif key == "s" then
        Sfx.play("click")
        self:goToShop()
    elseif key == "b" then
        Sfx.play("click")
        self:goToBestiary()
    elseif key == "p" then
        Sfx.play("click")
        self:goToPrestige()
    elseif key == "c" then
        Sfx.play("click")
        self:goToChampion()
    else
        self.focus:keypressed(key)
    end
end

return HubState
