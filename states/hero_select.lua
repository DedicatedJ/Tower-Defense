-- Champion select: the faction's heroes on the left, everything about the
-- highlighted one on the right (role, story, strike numbers and the three
-- abilities with keys and cooldowns), then March. The Stats tab swaps the
-- details for the stat sheet and its points (systems/stat_panel.lua).
--
-- Two ways in:
--   "new"    from Choose Your Allegiance; Back returns there, March saves
--            faction and champion and opens the camp.
--   "change" from the camp's champion card; Back and March both return to
--            the camp (March saves the new champion).
-- In "change" mode the player's own champion is made here too, once the
-- faction's map 3 is won: a last card opens the hero creator
-- (states/hero_creator.lua), and Remake opens it again for that champion.
-- Numbers come straight from data/heroes.lua. Laid out at 1280 x 720.

local HeroSelectState = {}
HeroSelectState.__index = HeroSelectState

local Gamestate = require 'libs.hump.gamestate'
local Story = require 'data.story'
local Theme = require 'systems.theme'
local FactionArt = require 'data.faction_art'
local Heroes = require 'data.heroes'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'
local StatPanel = require 'systems.stat_panel'
local Input = require 'systems.input'
local Custom = require 'systems.custom_hero'

local LEFT = { x = 88, y = 120, width = 340, height = 500 }
local RIGHT = { x = 448, y = 120, width = 744, height = 500 }
local BODY = Theme.hex("#D6C4A4")
local GAP = 16
local CELL = 32 -- one map tile in battle pixels
local TABS = {
    { id = "tab:overview", tab = "overview", name = "Overview" },
    { id = "tab:stats", tab = "stats", name = "Stats" },
}
for i, t in ipairs(TABS) do
    t.width, t.height, t.radius = 92, 26, 13
    t.x, t.y = RIGHT.x + RIGHT.width - 24 - t.width - (#TABS - i) * (t.width + 6), RIGHT.y + 82
end

-- Left of the tabs, with the player's own champion selected
local REMAKE = { id = "remake", x = TABS[1].x - 98, y = TABS[1].y, width = 92, height = 26, radius = 13 }

function HeroSelectState.new()
    local self = setmetatable({}, HeroSelectState)
    self.backRect = { x = 40, y = 30, width = 104, height = 44 }
    self.focus = Focus.new()
    self.hoverTick = Sfx.hoverTracker()
    self.mode = "new"
    self.selectedIndex = 1
    self.heroes = {}
    self.tab = "overview"
    self.panel = StatPanel.new(RIGHT, function() self:setFocusItems() end)
    return self
end

-- faction: id or table; hero: id or table to start on; mode: "new" or "change"
function HeroSelectState:setup(faction, hero, mode)
    self.isSetUp = true
    local Selection = require('utils.selection')
    self.selectedFaction = Selection.resolveFaction(faction)
    self.factionId = self.selectedFaction and self.selectedFaction.id or "radiant"
    self.mode = mode or "new"
    self.backRect.width = self.mode == "change" and 104 or 132
    self.heroes = Heroes.forFaction(self.factionId)
    self.canCreate = self.mode == "change" and Custom.open(self.factionId)
    self.selectedIndex = 1
    local want = type(hero) == "table" and hero.id or hero
    want = Heroes.legacy and Heroes.legacy[want] or want
    for i, h in ipairs(self.heroes) do
        if h.id == want then self.selectedIndex = i end
    end
    self.rateNote = require('systems.stats').rateNotice()
    self.background = Theme.image("sprites/ui/backgrounds/faction_select.jpg")
        or Theme.image("assets/backgrounds/hub_background.png")
    self:layout()
end

function HeroSelectState:init()
    if not self.isSetUp then self:setup() end
end

function HeroSelectState:update(dt)
    if self.tab == "stats" then self.panel:update(dt) end
end

-- Points placed are kept however the screen is left
function HeroSelectState:leave()
    self.panel:release()
    self.panel:save()
end

function HeroSelectState:resize()
    self:layout()
end

------------------------------------------------------------------------
-- Layout
------------------------------------------------------------------------

function HeroSelectState:layout()
    local own = false
    for _, h in ipairs(self.heroes) do own = own or h.custom end
    local extra = self.canCreate and not own
    local n = math.max(1, #self.heroes + (extra and 1 or 0))
    local gap = n > 4 and 10 or GAP
    local cardH = math.floor((LEFT.height - gap * (n - 1)) / n)
    self.cards = {}
    local function card(i) return { x = LEFT.x, y = LEFT.y + (i - 1) * (cardH + gap), width = LEFT.width, height = cardH } end
    for i = 1, #self.heroes do self.cards[i] = card(i) end
    self.createCard = extra and card(n) or nil

    local btnW = 440
    self.marchRect = { x = (Theme.DESIGN_W - btnW) / 2, y = 634, width = btnW, height = 52 }

    self:setFocusItems()
    self.focus:setById("hero:" .. self.selectedIndex)
    self:prepareText()
end

-- What the keys and the gamepad can reach: champions, tabs, the Stats tab's
-- buttons, March, Back
function HeroSelectState:setFocusItems()
    local items = {}
    for i, c in ipairs(self.cards) do
        items[#items + 1] = { id = "hero:" .. i, hero = i, x = c.x, y = c.y, width = c.width, height = c.height,
            radius = 18, activate = function()
                self:pick(i)
                self.focus:setById("march")
            end }
    end
    local cc = self.createCard
    if cc then
        items[#items + 1] = { id = "create", x = cc.x, y = cc.y, width = cc.width, height = cc.height, radius = 18,
            activate = function() self:openCreator() end }
    end
    if self:canRemake() then
        items[#items + 1] = { id = REMAKE.id, x = REMAKE.x, y = REMAKE.y, width = REMAKE.width, height = REMAKE.height,
            radius = REMAKE.radius, activate = function() self:openCreator() end }
    end
    if #self.heroes > 0 then
        for _, t in ipairs(TABS) do
            items[#items + 1] = { id = t.id, x = t.x, y = t.y, width = t.width, height = t.height, radius = t.radius,
                activate = function() self:setTab(t.tab) end }
        end
        if self.tab == "stats" then
            for _, it in ipairs(self.panel:items()) do items[#items + 1] = it end
        end
    end
    local m, b = self.marchRect, self.backRect
    items[#items + 1] = { id = "march", x = m.x, y = m.y, width = m.width, height = m.height,
        activate = function() self:confirm() end }
    items[#items + 1] = { id = "back", x = b.x, y = b.y, width = b.width, height = b.height,
        activate = function() self:goBack() end }
    self.focus:setItems(items)
end

function HeroSelectState:setTab(tab)
    if tab == self.tab or not self.text then return end
    Sfx.play("select")
    self.panel:release()
    self.panel:save()
    self.tab = tab
    if tab == "stats" then
        self.panel:setHero(self.heroes[self.selectedIndex], self.text.level)
    else
        self:prepareText()
        self:setFocusItems()
    end
end

-- Wrapped text for the highlighted champion (changes only on pick)
function HeroSelectState:prepareText()
    local hero = self.heroes[self.selectedIndex]
    self.text = nil
    if not hero then return end
    local inner = RIGHT.width - 48
    local t = {
        desc = Theme.wrap(hero.description or "", Theme.font("italic", 17), inner),
        -- the one question the campaign answers for them (data/story.lua)
        question = Story.heroes[hero.id] and Theme.wrap(Story.heroes[hero.id].question, Theme.font("italic", 17), inner) or {},
        abilities = {},
    }
    local descFont = Theme.font("italic", 15)
    for _, a in ipairs(hero.abilities or {}) do
        t.abilities[#t.abilities + 1] = {
            name = a.name or "?",
            cooldown = a.cooldown,
            lines = Theme.wrap(a.description or "", descFont, inner - 70),
        }
    end
    -- The hero's own strike, as numbers
    local atk = hero.attack or {}
    local function num(v)
        if math.abs(v - math.floor(v + 0.5)) < 0.05 then return tostring(math.floor(v + 0.5)) end
        return string.format("%.1f", v)
    end
    -- Level from this campaign's banked experience; numbers shown at it
    local HeroLevel = require 'systems.hero_level'
    local okXp, xp = pcall(HeroLevel.xp, hero.id)
    local level, into, need = HeroLevel.fromXp(okXp and xp or 0)
    -- Stats from Auto or the points placed (systems/stats.lua)
    local Stats = require 'systems.stats'
    local spent = Stats.build(hero, level)
    local fx = Stats.effects(hero, spent)
    local kind = Stats.strikeKind(hero)
    local hpMult, dmgMult = fx.health, Stats.dealt(fx, kind)
    t.stats, t.spent, t.fx = Stats.sheet(hero, spent), spent, fx
    t.unspent = Stats.unspent(hero, level, spent)
    t.auto = Stats.isAuto(hero.id)
    t.className = Stats.class(hero).name
    t.strikeKind = kind
    t.level, t.into, t.need = level, into, need
    t.levelText = need > 0 and ("Level " .. level .. " · " .. into .. " / " .. need .. " experience")
        or ("Level " .. level .. " · highest level")
    t.tiles = {}
    if hero.health then t.tiles[#t.tiles + 1] = { num(math.floor(hero.health * hpMult + 0.5)), "Health" } end
    if atk.damage then t.tiles[#t.tiles + 1] = { num(atk.damage * dmgMult), "Strike damage" } end
    if atk.damage and atk.interval and atk.interval > 0 then
        t.tiles[#t.tiles + 1] = { num(atk.damage * dmgMult * fx.speed / atk.interval), "Damage a second" }
    end
    if atk.range then t.tiles[#t.tiles + 1] = { num(atk.range * fx.range / CELL), "Reach in tiles" } end
    if hero.hold then
        local held = hero.hold + (fx.extraHold or 0)
        t.tiles[#t.tiles + 1] = { num(held), held == 1 and "Foe held" or "Foes held" }
    end
    if atk.slow then
        t.strikeNote = "Each strike slows the foe " .. math.floor(atk.slow * 100 + 0.5) .. "% for "
            .. num(atk.slowTime or 1) .. " seconds."
    end
    local lvNote
    if t.auto and Stats.points(level) > 0 then
        lvNote = Stats.points(level) .. " stat points, placed by Auto."
    elseif t.unspent > 0 then
        lvNote = t.unspent .. " stat point" .. (t.unspent == 1 and "" or "s") .. " to place in Stats."
        if self.rateNote then lvNote = self.rateNote .. " " .. lvNote end
    end
    if lvNote then
        t.strikeNote = t.strikeNote and (t.strikeNote .. " " .. lvNote) or lvNote
    end
    self.text = t
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

function HeroSelectState:canRemake()
    local hero = self.heroes[self.selectedIndex]
    return self.mode == "change" and hero ~= nil and hero.custom == true
end

function HeroSelectState:openCreator()
    Sfx.play("click")
    self.panel:save()
    Gamestate.switch(require('states.hero_creator').new({ faction = self.factionId }))
end

function HeroSelectState:pick(i)
    if not self.heroes[i] then return end
    if i ~= self.selectedIndex then
        Sfx.play("select")
        self.panel:release()
        self.panel:save()
        self.selectedIndex = i
        self:prepareText()
        if self.tab == "stats" then self.panel:setHero(self.heroes[i], self.text.level) end
        self:setFocusItems()
    end
end

function HeroSelectState:confirm()
    local hero = self.heroes[self.selectedIndex]
    if not hero then
        Sfx.play("error")
        return
    end
    Sfx.play("click")
    self.panel:save()
    local Save = require('systems.save')
    if self.mode == "new" then Save.updateFactionSelection(self.factionId) end
    Save.updateHeroSelection(hero.id)
    local hub = require('states.hub').new()
    hub:setup(self.factionId, hero.id)
    Gamestate.switch(hub)
end

function HeroSelectState:goBack()
    Sfx.play("back")
    self.panel:save()
    if self.mode == "change" then
        local Save = require('systems.save')
        local p = Save.getCurrentProfile()
        local hub = require('states.hub').new()
        hub:setup(self.factionId, p and p.selectedHero)
        Gamestate.switch(hub)
    else
        local fs = require('states.faction_select').new()
        local hero = self.heroes[self.selectedIndex]
        fs.preset = { faction = self.factionId, hero = hero and hero.id }
        Gamestate.switch(fs)
    end
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

function HeroSelectState:accent()
    return Theme.factionColors[self.factionId] or Theme.colors.goldLight
end

function HeroSelectState:drawPortrait(hero, x, y, w, h, on)
    local accent = self:accent()
    local pts = Theme.archPoints(x, y, w, h, 12)
    if on then
        love.graphics.setColor(accent[1], accent[2], accent[3], 0.3)
        love.graphics.setLineWidth(7)
        love.graphics.polygon("line", pts)
        love.graphics.setLineWidth(1)
    end
    Theme.withMask(function() love.graphics.polygon("fill", pts) end, function()
        love.graphics.setColor(0, 0, 0, 0.4)
        love.graphics.rectangle("fill", x, y, w, h)
        local img = Theme.image(FactionArt.portrait(hero))
        if img then
            Theme.drawCover(img, x, y, w, h, 0.5, 0.12)
        else
            local art = FactionArt.factions[self.factionId]
            Theme.shield(x + w / 2, y + h / 2, 56, art and art.sigil or "radiant", accent)
        end
    end)
    if on then
        Theme.setColor(accent)
        love.graphics.setLineWidth(1.5)
    else
        love.graphics.setColor(0.83, 0.67, 0.31, 0.4)
        love.graphics.setLineWidth(1)
    end
    love.graphics.polygon("line", pts)
    love.graphics.setLineWidth(1)
end

function HeroSelectState:drawCard(i, mx, my)
    local hero, c = self.heroes[i], self.cards[i]
    local on = i == self.selectedIndex
    local hover = Theme.hit(c, mx, my)
    local accent = self:accent()

    Theme.shadow(c.x, c.y, c.width, c.height, 18, { alpha = on and 0.5 or 0.3, spread = 14, offsetY = 10 })
    Theme.solid(c.x, c.y, c.width, c.height, 18, { 30 / 255, 22 / 255, 16 / 255, 0.84 })
    if on then
        Theme.outline(c.x, c.y, c.width, c.height, 18, accent, 1.5)
    else
        Theme.outline(c.x, c.y, c.width, c.height, 18, { 0.83, 0.67, 0.31, hover and 0.5 or 0.28 }, 1)
    end

    -- Five in the list: smaller margins, one line for the name
    local compact = c.height < 100
    local pad, pw = compact and 11 or 18, compact and 104 or 128
    self:drawPortrait(hero, c.x + pad, c.y + pad, pw, c.height - 2 * pad, on)

    local tx, tw = c.x + pad + pw + 16, c.width - pw - pad - 16 - 14
    local y = c.y + (compact and 14 or 26)
    Theme.setColor(on and accent or Theme.colors.gold)
    Theme.printTracked(on and "SELECTED" or ("CHAMPION " .. Theme.roman(i)), tx, y, Theme.font("caps", 10), 2.2)
    y = y + (compact and 17 or 22)
    local size = 19
    while compact and size > 12 and Theme.font("caps", size):getWidth(hero.name or "?") > tw do size = size - 1 end
    local nameFont = Theme.font("caps", size)
    for _, line in ipairs(compact and { hero.name or "?" } or Theme.wrap(hero.name or "?", nameFont, tw)) do
        Theme.setColor(Theme.colors.textBright)
        Theme.print(line, tx, y, nameFont)
        y = y + 25
    end
    y = y + (compact and 0 or 4)
    local roleFont = Theme.font("italic", 15)
    Theme.setColor(Theme.colors.textMuted)
    for _, line in ipairs(Theme.wrap(hero.role or "", roleFont, tw)) do
        Theme.print(line, tx, y, roleFont)
        y = y + Theme.pitch(19, 15)
    end

    -- Ability keys along the card's foot, when the card is tall enough (with
    -- three champions a faction the details panel lists them instead)
    local ky = c.y + c.height - 46
    local abilityFont = Theme.font("italic", 13)
    local roomy = ky - (#(hero.abilities or {}) - 1) * 22 >= y + 4
    for k, a in ipairs(roomy and hero.abilities or {}) do
        local yy = ky - (#hero.abilities - k) * 22
        Theme.keycap(Input.label("ability" .. k), tx, yy, { size = 9, height = 16, minWidth = 16 })
        Theme.setColor(BODY)
        Theme.print(a.name or "?", tx + 22, yy, abilityFont)
    end

    if not on and hover then
        love.graphics.setColor(1, 0.95, 0.8, 0.05)
        love.graphics.rectangle("fill", c.x, c.y, c.width, c.height, 18, 18)
    end
end

function HeroSelectState:drawCreateCard(mx, my)
    local c = self.createCard
    if not c then return end
    local hover = Theme.hit(c, mx, my)
    Theme.solid(c.x, c.y, c.width, c.height, 18, { 30 / 255, 22 / 255, 16 / 255, hover and 0.92 or 0.7 })
    Theme.outline(c.x, c.y, c.width, c.height, 18, { 0.94, 0.82, 0.48, hover and 0.9 or 0.55 }, 1.5)
    local px, py = c.x + 11 + 52, c.y + c.height / 2
    Theme.setColor(Theme.colors.goldLight)
    love.graphics.setLineWidth(1.5)
    love.graphics.circle("line", px, py, 24, 40)
    love.graphics.setLineWidth(2.5)
    love.graphics.line(px - 10, py, px + 10, py)
    love.graphics.line(px, py - 10, px, py + 10)
    love.graphics.setLineWidth(1)
    local tx = c.x + 11 + 104 + 16
    Theme.setColor(Theme.colors.textBright)
    Theme.print("Create your own", tx, c.y + c.height / 2 - 25, Theme.font("caps", 17))
    Theme.setColor(Theme.colors.textMuted)
    Theme.print("Name, looks and abilities", tx, c.y + c.height / 2 + 2, Theme.font("italic", 15))
end

function HeroSelectState:drawTabs(accent, mx, my)
    if self:canRemake() then
        Theme.ghostButton(REMAKE, "Remake", { size = 11, hover = Theme.hit(REMAKE, mx, my) })
    end
    local font = Theme.font("italic", 14)
    for _, t in ipairs(TABS) do
        local on, hover = t.tab == self.tab, Theme.hit(t, mx, my)
        Theme.solid(t.x, t.y, t.width, t.height, t.radius, on and { accent[1], accent[2], accent[3], 0.22 } or { 0.08, 0.055, 0.035, 0.5 })
        Theme.outline(t.x, t.y, t.width, t.height, t.radius, on and accent or { 0.83, 0.67, 0.31, hover and 0.7 or 0.35 }, on and 1.5 or 1)
        Theme.setColor((on or hover) and Theme.colors.textBright or Theme.colors.textMuted)
        Theme.print(t.name, t.x + t.width / 2, t.y + (t.height - font:getHeight()) / 2, font, "center")
    end
end

function HeroSelectState:drawDetails(mx, my)
    local r = RIGHT
    local hero = self.heroes[self.selectedIndex]
    local accent = self:accent()
    Theme.glass(r.x, r.y, r.width, r.height, 20, { fill = { 30 / 255, 22 / 255, 16 / 255, 0.84 } })
    if not hero or not self.text then
        Theme.setColor(Theme.colors.textMuted)
        Theme.print("This faction has no champions yet", r.x + r.width / 2, r.y + 240, Theme.font("italic", 18), "center")
        return
    end
    local t = self.text
    local x, inner = r.x + 24, r.width - 48

    Theme.setColor(accent)
    Theme.printTracked(("Champion · " .. (hero.role or "")):upper(), x, r.y + 22, Theme.font("caps", 11), 2.4)
    Theme.printShadowed(hero.name or "?", x, r.y + 38, Theme.font("caps", 30), Theme.hex("#FBE7A6"))
    Theme.setColor(Theme.colors.textMuted)
    Theme.print("of the " .. (FactionArt.title(self.selectedFaction) or ""), x, r.y + 78, Theme.font("italic", 16))
    -- Level and experience toward the next one
    local lx = r.x + r.width - 24
    Theme.setColor(Theme.colors.goldLight)
    Theme.print(t.levelText, lx, r.y + 46, Theme.font("italic", 15), "right")
    local barW = 150
    love.graphics.setColor(0.08, 0.055, 0.035, 0.8)
    love.graphics.rectangle("fill", lx - barW, r.y + 70, barW, 5, 2, 2)
    Theme.setColor(Theme.colors.goldLight)
    local fill = t.need > 0 and barW * t.into / t.need or barW
    if fill > 0 then love.graphics.rectangle("fill", lx - barW, r.y + 70, fill, 5, 2, 2) end

    self:drawTabs(accent, mx, my)
    if self.tab == "stats" then return self.panel:draw(accent, mx, my) end

    local y = r.y + 108
    local descFont = Theme.font("italic", 17)
    Theme.setColor(Theme.colors.goldLight)
    for i = 1, math.min(#t.question, 2) do
        Theme.print(t.question[i], x, y, descFont)
        y = y + 22
    end
    if #t.question > 0 then y = y + 4 end
    Theme.setColor(BODY)
    for i = 1, math.min(#t.desc, 3) do
        Theme.print(t.desc[i], x, y, descFont)
        y = y + 22
    end
    y = math.max(y + 10, r.y + 160)

    -- Strike numbers
    local n = #t.tiles
    if n > 0 then
        local tw = (inner - 8 * (n - 1)) / n
        for i, tile in ipairs(t.tiles) do
            local tx = x + (i - 1) * (tw + 8)
            Theme.solid(tx, y, tw, 54, 10, { 0.08, 0.055, 0.035, 0.5 })
            Theme.outline(tx, y, tw, 54, 10, { 0.94, 0.82, 0.48, 0.22 }, 1)
            Theme.setColor(Theme.colors.textBright)
            Theme.print(tile[1], tx + tw / 2, y + 6, Theme.font("caps", 20), "center")
            Theme.setColor(Theme.colors.textMuted)
            Theme.print(tile[2], tx + tw / 2, y + 32, Theme.font("italic", 13), "center")
        end
        y = y + 54
    end
    if t.strikeNote then
        Theme.setColor(BODY)
        local nf = Theme.font("italic", 14)
        local lines = Theme.wrap(t.strikeNote, nf, inner)
        local used = Theme.printLines(lines, x, y + 6, nf, { size = 14, pitch = 19, maxLines = 2, width = inner })
        y = y + math.max(used, math.min(#lines, 2) * 19) + 3
    end

    -- Abilities, with the keys that cast them in battle
    y = y + 16
    Theme.setColor(Theme.colors.gold)
    Theme.printTracked("ABILITIES", x, y, Theme.font("capsSemi", 12), 2.4)
    Theme.setColor(Theme.colors.textMuted)
    Theme.print("Cast in battle; each recharges on its own", r.x + r.width - 24, y - 3, Theme.font("italic", 14), "right")
    y = y + 22
    local bx, bw = r.x + 16, r.width - 32
    local bh = r.y + r.height - 16 - y
    Theme.solid(bx, y, bw, bh, 14, { 0.08, 0.055, 0.035, 0.45 })
    Theme.outline(bx, y, bw, bh, 14, { 0.94, 0.82, 0.48, 0.3 }, 1.5)
    local nameFont, lineFont = Theme.font("caps", 15), Theme.font("italic", 15)
    local count = math.max(1, #t.abilities)
    local rowH = (bh - 16) / count
    for i, a in ipairs(t.abilities) do
        local ry = y + 10 + (i - 1) * rowH
        local ky = ry + 4
        Theme.keycap(Input.label("ability" .. i), bx + 14, ky, { size = 11, height = 22, minWidth = 22 })
        Theme.setColor(Theme.colors.textBright)
        Theme.printTracked(a.name:upper(), bx + 50, ry + 4, nameFont, 0.8)
        if a.cooldown then
            Theme.setColor(Theme.colors.textMuted)
            Theme.print(a.cooldown .. "s cooldown", bx + bw - 16, ry + 4, Theme.font("italic", 14), "right")
        end
        Theme.setColor(BODY)
        Theme.printLines(a.lines, bx + 50, ry + 25, lineFont,
            { size = 15, pitch = 18, maxLines = 2, room = rowH - 30, width = bw - 66 })
        if i < #t.abilities then
            love.graphics.setColor(0.94, 0.82, 0.48, 0.12)
            love.graphics.line(bx + 50, ry + rowH - 2, bx + bw - 16, ry + rowH - 2)
        end
    end
end

function HeroSelectState:draw()
    Theme.background(self.background, {
        stops = { { 0.055, 0.04, 0.03, 0.8 }, { 0.055, 0.04, 0.03, 0.9 } },
    })
    local mx, my = Theme.toDesign(love.mouse.getPosition())
    Theme.pushDesign()

    Theme.backButton(self.backRect, self.mode == "change" and "Camp" or "Factions", Theme.hit(self.backRect, mx, my))
    local title = FactionArt.title(self.selectedFaction)
    Theme.header(Theme.DESIGN_W / 2, (title and (title .. " · ") or "")
        .. (self.mode == "change" and "War Camp" or "New Campaign"), "Choose Your Champion")

    for i = 1, #self.heroes do self:drawCard(i, mx, my) end
    self:drawCreateCard(mx, my)
    self:drawDetails(mx, my)

    local hero = self.heroes[self.selectedIndex]
    local m = self.marchRect
    Theme.giltButton(m, "", { hover = Theme.hit(m, mx, my) })
    local size, subFont = 16, Theme.font("italic", 13)
    local font = Theme.font("caps", size)
    local label = ((self.mode == "change" and "Lead with " or "March with ") .. (hero and hero.name or "")):upper()
    while size > 11 and Theme.trackedWidth(label, font, 1.8) > m.width - 40 do
        size = size - 1
        font = Theme.font("caps", size)
    end
    local ty = m.y + (m.height - (font:getHeight() + subFont:getHeight() - 4)) / 2
    Theme.setColor(Theme.colors.inkButton)
    Theme.printTracked(label, m.x + m.width / 2, ty, font, 1.8, "center")
    love.graphics.setColor(0.29, 0.2, 0.06, 1)
    Theme.print(self.mode == "change" and "Back to camp" or "Begin the campaign",
        m.x + m.width / 2, ty + font:getHeight() - 4, subFont, "center")

    self.focus:draw()

    Theme.setColor(Theme.colors.textMuted)
    Theme.print((self.tab == "stats" and "Arrows move   ·   Enter presses   ·   Space marches" or "Arrows choose   ·   Enter marches")
        .. "   ·   Esc " .. (self.mode == "change" and "camp" or "factions"),
        Theme.DESIGN_W / 2, 698, Theme.font("italic", 14), "center")

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

function HeroSelectState:mousemoved(x, y)
    local mx, my = Theme.toDesign(x, y)
    local id
    for _, it in ipairs(self.focus.items) do
        if Theme.hit(it, mx, my) then id = it.id end
    end
    self.hoverTick(id)
    if id then self.focus:hover(id) end
    -- sliding off a held plus or minus lets go of it
    local held = self.panel.held
    if held and Input.lastDevice == "mouse" then
        local b = self.panel:hit(mx, my)
        if not b or b.id ~= held.id then self.panel:release() end
    end
end

function HeroSelectState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local mx, my = Theme.toDesign(x, y)
    if Theme.hit(self.backRect, mx, my) then return self:goBack() end
    if Theme.hit(self.marchRect, mx, my) then return self:confirm() end
    if self.createCard and Theme.hit(self.createCard, mx, my) then return self:openCreator() end
    if self:canRemake() and Theme.hit(REMAKE, mx, my) then return self:openCreator() end
    if self.text then
        for _, t in ipairs(TABS) do
            if Theme.hit(t, mx, my) then
                self:setTab(t.tab)
                self.focus:hover(t.id)
                return
            end
        end
        local b = self.tab == "stats" and self.panel:hit(mx, my)
        if b then
            self.panel:press(b.id)
            self.focus:hover(b.id)
            return
        end
    end
    for i, c in ipairs(self.cards) do
        if Theme.hit(c, mx, my) then
            self:pick(i)
            self.focus:hover("hero:" .. i)
            return
        end
    end
end

function HeroSelectState:mousereleased()
    self.panel:release()
end

function HeroSelectState:keyreleased(key)
    if key == "return" or key == "kpenter" then self.panel:release() end
end

function HeroSelectState:keypressed(key)
    if key ~= "return" and key ~= "kpenter" and not key:find("shift") then self.panel:release() end
    if key == "escape" then return self:goBack() end
    if key == "space" then return self:confirm() end
    self.focus:keypressed(key)
    -- Moving the focus onto a card picks that champion
    local cur = self.focus:current()
    if cur and cur.hero and key ~= "return" and key ~= "kpenter" then
        self:pick(cur.hero)
    end
end

return HeroSelectState
