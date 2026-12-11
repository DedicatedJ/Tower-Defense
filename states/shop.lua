-- Merchant between battles: pill tabs per category, one glass card per
-- ware, the purse in a capsule top-right. Laid out at 1024 x 768
-- (Theme.designTransform scales it to the window).
--
-- NOTE: the purse (self.resources) is a placeholder and purchases only live
-- in this screen instance: nothing is read from or written to the profile,
-- and item effects are never applied (see purchaseItem). Hero gear is shown
-- as Coming soon (gear effects need the economy update, see SOON_CATEGORIES).

local ShopState = {}
ShopState.__index = ShopState

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'
local Error = require 'utils.error'
local Theme = require 'systems.theme'
local FactionArt = require 'data.faction_art'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'

local GRID = { x = 56, y = 184, width = 912, height = 404, columns = 3, spacing = 24, itemHeight = 380 }
local CARD_FILL = { 30 / 255, 22 / 255, 16 / 255, 0.84 }
local BODY = Theme.hex("#D6C4A4")

-- Categories whose wares cannot do anything yet: shown with the Coming soon
-- treatment (hatch + SOON seal, no price, never buyable). The value is the
-- reason shown on each card. Remove an entry when its effects exist.
local SOON_CATEGORIES = {
    Heroes = "Arrives with the economy update",
}
local TAB_LABELS = { Heroes = "Hero Gear" }

function ShopState.new()
    local self = setmetatable({}, ShopState)

    self.selectedFaction = nil
    self.selectedHero = nil
    self.title = "Shop"
    self.items = {}
    self.selectedItem = nil
    -- Wares that work first; hero gear (Coming soon) last
    self.categories = {"Towers", "Consumables", "Heroes"}
    self.selectedCategory = "Towers"
    self.resources = 1000 -- Placeholder for player's resources
    self.notice = nil
    self.focus = Focus.new()
    self.hoverTick = Sfx.hoverTracker()

    -- Timer for animations
    self.timer = Timer.new()

    return self
end

-- HUMP calls init() with no arguments the first time a state is switched to.
-- Callers that have real data call setup(...) before switching; init() only
-- fills in defaults when that didn't happen.
function ShopState:init()
    if not self.isSetUp then
        self:setup()
    end
end

function ShopState:setup(faction, hero)
    self.isSetUp = true
    -- Saved profiles pass ids, the selection screens pass tables
    local Selection = require("utils.selection")
    self.selectedFaction = Selection.resolveFaction(faction)
    self.selectedHero = Selection.resolveHero(self.selectedFaction, hero)

    self.background = Theme.image("assets/backgrounds/shop.png")
        or Theme.image("sprites/ui/backgrounds/faction_select.jpg")

    -- Load available items
    self:loadItems()

    -- Create UI
    self:createUI()
end

function ShopState:loadItems()
    -- Hero items
    local heroItems = {
        {
            id = "heroic_sword",
            name = "Heroic Sword",
            description = "Increases hero damage by 15%",
            cost = 200,
            category = "Heroes",
            icon = "hero_sword.png",
            effect = "damage_boost",
            effectValue = 0.15
        },
        {
            id = "heavy_armor",
            name = "Heavy Armor",
            description = "Increases hero health by 20%",
            cost = 250,
            category = "Heroes",
            icon = "hero_armor.png",
            effect = "health_boost",
            effectValue = 0.2
        },
        {
            id = "swiftness_boots",
            name = "Swiftness Boots",
            description = "Increases hero movement speed by 10%",
            cost = 180,
            category = "Heroes",
            icon = "hero_boots.png",
            effect = "speed_boost",
            effectValue = 0.1
        }
    }
    
    -- Tower items
    local towerItems = {
        {
            id = "tower_crystal",
            name = "Focus Crystal",
            description = "Increases all tower range by 5%",
            cost = 300,
            category = "Towers",
            icon = "tower_crystal.png",
            effect = "range_boost",
            effectValue = 0.05
        },
        {
            id = "power_core",
            name = "Power Core",
            description = "Increases all tower damage by 10%",
            cost = 350,
            category = "Towers",
            icon = "tower_core.png",
            effect = "damage_boost",
            effectValue = 0.1
        },
        {
            id = "agility_shard",
            name = "Agility Shard",
            description = "Increases all tower attack speed by 8%",
            cost = 320,
            category = "Towers",
            icon = "tower_shard.png",
            effect = "speed_boost",
            effectValue = 0.08
        }
    }
    
    -- Consumable items
    local consumableItems = {
        {
            id = "repair_kit",
            name = "Repair Kit",
            description = "Restores 5 lives during a game",
            cost = 150,
            category = "Consumables",
            icon = "consumable_repair.png",
            effect = "restore_lives",
            effectValue = 5,
            usableInGame = true
        },
        {
            id = "gold_potion",
            name = "Gold Potion",
            description = "Grants 100 bonus resources at the start of a game",
            cost = 200,
            category = "Consumables",
            icon = "consumable_gold.png",
            effect = "bonus_resources",
            effectValue = 100,
            usableInGame = false
        },
        {
            id = "freeze_potion",
            name = "Freeze Potion",
            description = "Freezes all enemies for 3 seconds",
            cost = 250,
            category = "Consumables",
            icon = "consumable_freeze.png",
            effect = "freeze_enemies",
            effectValue = 3,
            usableInGame = true
        }
    }
    
    -- Combine all items
    self.items = {}
    for _, item in ipairs(heroItems) do table.insert(self.items, item) end
    for _, item in ipairs(towerItems) do table.insert(self.items, item) end
    for _, item in ipairs(consumableItems) do table.insert(self.items, item) end
    
    -- Load item icons
    for _, item in ipairs(self.items) do
        local iconPath = "assets/items/" .. item.icon
        
        -- Load item image if available
        if love.filesystem.getInfo(iconPath) then
            local success, result = Error.pcall(function()
                item.iconImage = love.graphics.newImage(iconPath)
            end)
            
            if not success then
                item.iconImage = nil
            end
        end
        
        -- Set owned status (placeholder - would come from player data)
        item.owned = false
    end
end

function ShopState:createUI()
    self.backRect = { x = 40, y = 30, width = 104, height = 44 }

    -- Category pill tabs, centered under the header
    self.tabs = {}
    local tabW, tabH, gap = 156, 36, 12
    local startX = (Theme.DESIGN_W - (#self.categories * tabW + (#self.categories - 1) * gap)) / 2
    for i, category in ipairs(self.categories) do
        table.insert(self.tabs, {
            category = category,
            x = startX + (i - 1) * (tabW + gap), y = 124, width = tabW, height = tabH,
        })
    end

    -- Item grid
    self.itemGrid = {
        x = GRID.x, y = GRID.y, width = GRID.width, height = GRID.height,
        columns = GRID.columns, spacing = GRID.spacing,
        items = {}, scrollOffset = 0, maxScroll = 0,
    }
    local availableWidth = self.itemGrid.width - (self.itemGrid.columns - 1) * self.itemGrid.spacing
    self.itemGrid.itemWidth = availableWidth / self.itemGrid.columns
    self.itemGrid.itemHeight = GRID.itemHeight

    -- Wrapped descriptions (fixed text, wrap once)
    local descFont = Theme.font("italic", 16)
    for _, item in ipairs(self.items) do
        item.descLines = Theme.wrap(item.description or "", descFont, self.itemGrid.itemWidth - 48)
    end

    -- Update the item grid for the current category
    self:updateItemGrid()
end

function ShopState:updateItemGrid()
    -- Filter items by category
    self.itemGrid.items = {}
    for _, item in ipairs(self.items) do
        if item.category == self.selectedCategory then
            table.insert(self.itemGrid.items, item)
        end
    end

    -- Calculate max scroll
    local rows = math.ceil(#self.itemGrid.items / self.itemGrid.columns)
    local contentHeight = rows * (self.itemGrid.itemHeight + self.itemGrid.spacing) - self.itemGrid.spacing
    self.itemGrid.maxScroll = math.max(0, contentHeight - self.itemGrid.height)

    -- Reset scroll position and selection
    self.itemGrid.scrollOffset = 0
    self.selectedItem = nil
end

-- Card rect for the i-th item of the current category (design space)
function ShopState:cardRect(i)
    local grid = self.itemGrid
    local n = #grid.items
    local column = (i - 1) % grid.columns + 1
    local row = math.ceil(i / grid.columns)
    -- Center a short last row
    local inRow = math.min(grid.columns, n - (row - 1) * grid.columns)
    local rowW = inRow * grid.itemWidth + (inRow - 1) * grid.spacing
    local x0 = grid.x + (grid.width - rowW) / 2
    return {
        x = x0 + (column - 1) * (grid.itemWidth + grid.spacing),
        y = grid.y + (row - 1) * (grid.itemHeight + grid.spacing) - grid.scrollOffset,
        width = grid.itemWidth,
        height = grid.itemHeight,
    }
end

function ShopState:buyRect(card)
    local w = 176
    return { x = card.x + (card.width - w) / 2, y = card.y + card.height - 70, width = w, height = 44 }
end

function ShopState:isSoon(item)
    return item ~= nil and SOON_CATEGORIES[item.category] ~= nil
end

function ShopState:canBuy(item)
    return item ~= nil and not self:isSoon(item) and not item.owned and self.resources >= item.cost
end

-- Focus targets: back, the category tabs, then each ware's Buy button.
-- Coming soon wares are not focusable (never clickable).
function ShopState:refreshFocus()
    if not self.itemGrid then return end
    local items = {
        { id = "back", x = self.backRect.x, y = self.backRect.y, width = self.backRect.width,
          height = self.backRect.height, activate = function() Sfx.play("back"); self:goBack() end },
    }
    for _, tab in ipairs(self.tabs) do
        items[#items + 1] = { id = "tab:" .. tab.category, x = tab.x, y = tab.y, width = tab.width, height = tab.height,
            activate = function()
                Sfx.play("click")
                self:selectCategory(tab.category)
            end }
    end
    for i, item in ipairs(self.itemGrid.items) do
        local b = self:buyRect(self:cardRect(i))
        items[#items + 1] = { id = "buy:" .. item.id, item = item, x = b.x, y = b.y, width = b.width, height = b.height,
            disabled = self:isSoon(item),
            activate = function() self:tryBuy(item) end }
    end
    self.focus:setItems(items)
end

function ShopState:tryBuy(item)
    self:selectItem(item)
    if self:canBuy(item) then
        Sfx.play("coin")
        self:purchaseItem()
    else
        Sfx.play("error")
    end
end

function ShopState:goBack()
    local hubState = require('states.hub').new()
    hubState:setup(self.selectedFaction, self.selectedHero)
    Gamestate.switch(hubState)
end

function ShopState:selectCategory(category)
    if self.selectedCategory ~= category then
        self.selectedCategory = category
        self:updateItemGrid()
    end
    self:refreshFocus()
end

function ShopState:selectItem(item)
    self.selectedItem = item
end

function ShopState:purchaseItem()
    if not self.selectedItem or self.selectedItem.owned or self.resources < self.selectedItem.cost then
        return
    end

    -- Deduct resources
    self.resources = self.resources - self.selectedItem.cost

    -- Mark as owned
    self.selectedItem.owned = true

    -- Show purchase animation
    self:playPurchaseAnimation()
    self.notice = { text = self.selectedItem.name .. " purchased", timer = 2.5 }

    -- TODO: Actually apply the item effects to the player's data
end

function ShopState:playPurchaseAnimation()
    self.purchaseAnimation = {
        active = true,
        alpha = 1.0,
        scale = 1.0,
        y = 0,
        item = self.selectedItem,
    }

    self.timer:tween(0.3, self.purchaseAnimation, {scale = 1.3}, 'out-quad', function()
        self.timer:tween(0.2, self.purchaseAnimation, {scale = 1.0}, 'in-out-quad')
    end)
    self.timer:tween(0.8, self.purchaseAnimation, {y = -40}, 'out-quad')
    self.timer:after(0.5, function()
        self.timer:tween(0.3, self.purchaseAnimation, {alpha = 0}, 'in-quad', function()
            self.purchaseAnimation.active = false
        end)
    end)
end

function ShopState:enter()
    self.timer:clear()

    -- Select first category by default, focus its first ware
    self:selectCategory(self.categories[1])
    local first = self.itemGrid.items[1]
    if first and not self:isSoon(first) then
        self.focus:setById("buy:" .. first.id)
        self:selectItem(first)
    end
end

function ShopState:update(dt)
    self.timer:update(dt)
    if self.notice then
        self.notice.timer = self.notice.timer - dt
        if self.notice.timer <= 0 then self.notice = nil end
    end
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

function ShopState:factionId()
    local f = self.selectedFaction
    return f and f.id and f.id:lower() or nil
end

-- Purse capsule, same look as the battle top bar's gold readout.
local function drawPurse(amount)
    local num = Theme.font("caps", 17)
    local label = Theme.font("capsSemi", 10)
    local text = tostring(amount)
    local w = 68 + num:getWidth(text) + Theme.trackedWidth("PURSE", label, 1.6)
    local h = 44
    local x, y = Theme.DESIGN_W - 40 - w, 30
    Theme.glass(x, y, w, h, h / 2)
    local cy = y + h / 2
    Theme.coin(x + 24, cy, 9)
    Theme.setColor(Theme.colors.goldPale)
    Theme.print(text, x + 40, cy - num:getHeight() / 2 - 1, num)
    Theme.setColor(Theme.colors.textMuted)
    Theme.printTracked("PURSE", x + w - 18, cy - label:getHeight() / 2, label, 1.6, "right")
    love.graphics.setColor(1, 1, 1, 1)
end

-- Small vector glyph for an item effect, drawn inside the stone orb.
local function drawGlyph(item, cx, cy)
    local ink = { 0.42, 0.29, 0.1, 1 }
    love.graphics.push()
    love.graphics.translate(cx, cy)
    love.graphics.scale(1.4, 1.4)
    cx, cy = 0, 0
    Theme.setColor(ink)
    love.graphics.setLineWidth(3)
    love.graphics.setLineJoin("bevel")
    local effect = item.effect
    if effect == "restore_lives" or effect == "health_boost" then
        Theme.heart(cx, cy + 1, 24, Theme.hex("#C9483A"))
        if effect == "health_boost" then
            Theme.setColor(Theme.colors.wax)
            love.graphics.setLineWidth(2.5)
            love.graphics.line(cx - 5, cy, cx + 5, cy)
            love.graphics.line(cx, cy - 5, cx, cy + 5)
        end
    elseif effect == "bonus_resources" then
        Theme.coin(cx - 6, cy + 5, 11)
        Theme.coin(cx + 7, cy - 4, 11)
    elseif effect == "range_boost" then
        love.graphics.circle("line", cx, cy, 15, 32)
        love.graphics.setLineWidth(2)
        love.graphics.circle("line", cx, cy, 7, 24)
        love.graphics.circle("fill", cx, cy, 2.5, 12)
    elseif effect == "freeze_enemies" then
        Theme.setColor(Theme.hex("#3E6E96"))
        love.graphics.setLineWidth(2.5)
        for k = 0, 2 do
            local a = k * math.pi / 3
            local dx, dy = math.cos(a) * 16, math.sin(a) * 16
            love.graphics.line(cx - dx, cy - dy, cx + dx, cy + dy)
        end
        love.graphics.circle("fill", cx, cy, 3, 12)
    elseif effect == "speed_boost" then
        for k = 0, 1 do
            local ox = cx - 8 + k * 12
            love.graphics.line(ox - 6, cy - 12, ox + 6, cy, ox - 6, cy + 12)
        end
    elseif effect == "damage_boost" and item.category == "Towers" then
        -- Power core: faceted gem
        love.graphics.polygon("line", cx, cy - 16, cx + 12, cy - 4, cx, cy + 16, cx - 12, cy - 4)
        love.graphics.setLineWidth(1.5)
        love.graphics.line(cx - 12, cy - 4, cx + 12, cy - 4)
        love.graphics.line(cx, cy - 16, cx, cy + 16)
    else
        -- Sword
        love.graphics.line(cx - 12, cy + 12, cx + 12, cy - 12)
        love.graphics.line(cx - 13, cy + 3, cx - 3, cy + 13)
        love.graphics.setLineWidth(3.5)
        love.graphics.line(cx - 13, cy + 13, cx - 16, cy + 16)
    end
    love.graphics.pop()
    love.graphics.setLineWidth(1)
    love.graphics.setLineJoin("miter")
    love.graphics.setColor(1, 1, 1, 1)
end

-- Coming soon ware (ComingSoon artboard "Relics" card): hatched, no fill,
-- inset gold line, SOON seal on the corner, greyed icon, reason instead of
-- a price. Never clickable.
function ShopState:drawSoonCard(item, r)
    Theme.solid(r.x, r.y, r.width, r.height, 20, { 30 / 255, 22 / 255, 16 / 255, 0.55 })
    Theme.hatch(r.x, r.y, r.width, r.height, 20)
    Theme.outline(r.x, r.y, r.width, r.height, 20, { 0.94, 0.82, 0.48, 0.35 }, 1.5)

    local cx = r.x + r.width / 2
    local oy = r.y + 74
    Theme.orb(cx, oy, 44, { alpha = 0.45 })
    if item.iconImage then
        local iw, ih = item.iconImage:getDimensions()
        local s = math.min(60 / iw, 60 / ih)
        love.graphics.setColor(1, 1, 1, 0.45)
        love.graphics.draw(item.iconImage, cx, oy, 0, s, s, iw / 2, ih / 2)
    else
        drawGlyph(item, cx, oy)
        love.graphics.setColor(0.12, 0.09, 0.06, 0.45)
        love.graphics.circle("fill", cx, oy, 44, 48)
    end

    Theme.setColor(Theme.colors.textMuted)
    Theme.printTracked((item.name or "?"):upper(), cx, r.y + 140, Theme.font("caps", 17), 1.2, "center")
    local descFont = Theme.font("italic", 16)
    Theme.setColor(BODY, 0.6)
    for i = 1, math.min(#(item.descLines or {}), 3) do
        Theme.print(item.descLines[i], cx, r.y + 170 + (i - 1) * 20, descFont, "center")
    end

    Theme.divider(cx, r.y + 248, 90, { 0.83, 0.67, 0.31, 0.3 })
    Theme.setColor(Theme.colors.textMuted)
    Theme.printTracked("COMING SOON", cx, r.y + 272, Theme.font("capsSemi", 13), 2.4, "center")
    local reasonFont = Theme.font("italic", 15)
    for i, line in ipairs(Theme.wrap(SOON_CATEGORIES[item.category] or "Arrives in a later update", reasonFont, r.width - 48)) do
        Theme.print(line, cx, r.y + 298 + (i - 1) * 19, reasonFont, "center")
    end

    Theme.soonSeal(r.x + r.width - 10, r.y + 10, 19)
    love.graphics.setColor(1, 1, 1, 1)
end

function ShopState:drawCard(item, r, hover, buyHover)
    if self:isSoon(item) then return self:drawSoonCard(item, r) end
    local selected = item == self.selectedItem
    local accent = Theme.factionColors[self:factionId()] or Theme.colors.goldLight

    if selected then
        Theme.shadow(r.x, r.y, r.width, r.height, 20, { alpha = 0.5, spread = 18, offsetY = 12 })
        love.graphics.setColor(accent[1], accent[2], accent[3], 0.14)
        love.graphics.setLineWidth(5)
        love.graphics.rectangle("line", r.x - 2.5, r.y - 2.5, r.width + 5, r.height + 5, 22, 22, 32)
        love.graphics.setLineWidth(1)
    else
        Theme.shadow(r.x, r.y, r.width, r.height, 20, { alpha = 0.35, spread = 14, offsetY = 10 })
    end
    Theme.solid(r.x, r.y, r.width, r.height, 20, CARD_FILL)
    if selected then
        Theme.outline(r.x, r.y, r.width, r.height, 20, accent, 1.5)
    else
        Theme.outline(r.x, r.y, r.width, r.height, 20, { 0.83, 0.67, 0.31, hover and 0.6 or 0.28 }, 1)
    end

    local cx = r.x + r.width / 2

    -- Icon: the item's own sprite when it has one, else a glyph in an orb
    local oy = r.y + 74
    Theme.orb(cx, oy, 44, { glow = selected or hover, ring = selected and accent or nil })
    if item.iconImage then
        local iw, ih = item.iconImage:getDimensions()
        local s = math.min(60 / iw, 60 / ih)
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(item.iconImage, cx, oy, 0, s, s, iw / 2, ih / 2)
    else
        drawGlyph(item, cx, oy)
    end
    if item.owned then
        Theme.seal(cx + 34, oy + 30, 14)
        Theme.setColor(Theme.colors.wax)
        love.graphics.setLineWidth(2.5)
        love.graphics.line(cx + 28, oy + 30, cx + 32, oy + 35, cx + 41, oy + 25)
        love.graphics.setLineWidth(1)
    end

    -- Name and description
    Theme.setColor(Theme.colors.textBright)
    Theme.printTracked((item.name or "?"):upper(), cx, r.y + 140, Theme.font("caps", 17), 1.2, "center")
    local descFont = Theme.font("italic", 16)
    Theme.setColor(BODY)
    for i = 1, math.min(#(item.descLines or {}), 3) do
        Theme.print(item.descLines[i], cx, r.y + 170 + (i - 1) * 20, descFont, "center")
    end

    -- Price
    Theme.divider(cx, r.y + 248, 90, { 0.83, 0.67, 0.31, 0.55 })
    local costFont = Theme.font("caps", 20)
    local costText = tostring(item.cost)
    local w = 24 + costFont:getWidth(costText)
    local afford = self.resources >= item.cost
    Theme.coin(cx - w / 2 + 9, r.y + 280, 9)
    Theme.setColor((item.owned or afford) and Theme.colors.goldPale or Theme.colors.danger)
    Theme.print(costText, cx - w / 2 + 24, r.y + 280 - costFont:getHeight() / 2 - 1, costFont)

    -- Buy / Owned / Can't afford
    local b = self:buyRect(r)
    if item.owned then
        Theme.ghostButton(b, "Owned", { disabled = true, size = 13 })
    elseif not afford then
        Theme.giltButton(b, "Can't afford", { disabled = true, size = 13 })
    else
        Theme.giltButton(b, "Buy", { hover = buyHover, size = 14 })
    end

    if not selected and not hover then
        Theme.solid(r.x, r.y, r.width, r.height, 20, { 0.05, 0.03, 0.02, 0.14 })
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function ShopState:draw()
    Theme.background(self.background, {
        stops = { { 0.055, 0.04, 0.03, 0.62 }, { 0.055, 0.04, 0.03, 0.84 } },
    })

    local mx, my = Theme.toDesign(love.mouse.getPosition())
    Theme.pushDesign()

    Theme.backButton(self.backRect, "Camp", Theme.hit(self.backRect, mx, my))
    local title = FactionArt.title(self.selectedFaction)
    Theme.header(Theme.DESIGN_W / 2, (title and (title .. " · ") or "") .. "Merchant", "The Quartermaster")
    drawPurse(self.resources)

    -- Category tabs
    for _, tab in ipairs(self.tabs) do
        local active = tab.category == self.selectedCategory
        if active then
            Theme.giltButton(tab, TAB_LABELS[tab.category] or tab.category, { size = 13 })
        else
            Theme.ghostButton(tab, TAB_LABELS[tab.category] or tab.category, { hover = Theme.hit(tab, mx, my), size = 13 })
        end
    end

    -- Item cards, clipped to the grid area
    local grid = self.itemGrid
    local inGrid = Theme.hit(grid, mx, my)
    local function drawCards()
        for i, item in ipairs(grid.items) do
            local r = self:cardRect(i)
            if r.y + r.height >= grid.y - 20 and r.y <= grid.y + grid.height + 20 then
                local hover = inGrid and Theme.hit(r, mx, my)
                self:drawCard(item, r, hover, hover and Theme.hit(self:buyRect(r), mx, my))
            end
        end
    end
    if grid.maxScroll > 0 then
        Theme.withMask(function()
            love.graphics.rectangle("fill", grid.x - 24, grid.y - 12, grid.width + 48, grid.height + 24)
        end, drawCards)
        -- Scroll hints
        local cx = grid.x + grid.width / 2
        if grid.scrollOffset > 0 then Theme.diamond(cx, grid.y - 6, 5, Theme.colors.goldLight) end
        if grid.scrollOffset < grid.maxScroll then Theme.diamond(cx, grid.y + grid.height + 6, 5, Theme.colors.goldLight) end
    else
        drawCards()
    end
    if #grid.items == 0 then
        Theme.setColor(BODY)
        Theme.print("Nothing on the shelves here yet", Theme.DESIGN_W / 2, grid.y + 120, Theme.font("italic", 18), "center")
    end

    -- Purchase animation over the bought card
    if self.purchaseAnimation and self.purchaseAnimation.active then
        self:drawPurchaseAnimation()
    end

    self.focus:draw()

    -- Status line: notice after a purchase, else the selected ware
    local cx = Theme.DESIGN_W / 2
    local soonReason = SOON_CATEGORIES[self.selectedCategory]
    if self.notice then
        Theme.setColor(Theme.colors.goldPale, math.min(1, self.notice.timer))
        Theme.printTracked(self.notice.text:upper(), cx, 618, Theme.font("caps", 15), 1.6, "center")
    elseif soonReason then
        Theme.setColor(BODY)
        Theme.print("Hero gear is coming soon: heroes do not join battles yet", cx, 616, Theme.font("italic", 17), "center")
    elseif self.selectedItem then
        local item = self.selectedItem
        local state = item.owned and "Owned" or (self:canBuy(item) and "Enter to buy" or "Not enough in your purse")
        Theme.setColor(BODY)
        Theme.print(item.name .. "  ·  " .. state, cx, 616, Theme.font("italic", 17), "center")
    else
        Theme.setColor(BODY)
        Theme.print("Choose a ware", cx, 616, Theme.font("italic", 17), "center")
    end

    Theme.setColor(Theme.colors.textMuted)
    Theme.print("Arrows choose   ·   Enter buys or opens a tab   ·   Esc  camp",
        cx, 690, Theme.font("italic", 15), "center")
    Theme.print("Purchases are not kept after you leave the shop yet, and have no effect in battle",
        cx, 712, Theme.font("italic", 14), "center")

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

function ShopState:drawPurchaseAnimation()
    local anim = self.purchaseAnimation
    local index = 0
    for i, gridItem in ipairs(self.itemGrid.items) do
        if gridItem == anim.item then index = i break end
    end
    if index == 0 then return end
    local r = self:cardRect(index)
    local x, y = r.x + r.width / 2, r.y + 74

    love.graphics.push()
    love.graphics.translate(x, y + anim.y)
    love.graphics.scale(anim.scale)
    Theme.setColor(Theme.colors.goldLight, anim.alpha)
    love.graphics.setLineWidth(5)
    love.graphics.setLineJoin("bevel")
    love.graphics.line(-20, 0, -5, 15, 20, -12)
    love.graphics.setLineJoin("miter")
    love.graphics.setLineWidth(1)
    Theme.printTracked("PURCHASED", 0, 22, Theme.font("caps", 14), 2, "center")
    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

-- Focus target under a window point.
function ShopState:targetAt(x, y)
    local mx, my = Theme.toDesign(x, y)
    for _, it in ipairs(self.focus.items) do
        if not it.disabled and Theme.hit(it, mx, my) then
            if not it.item or Theme.hit(self.itemGrid, mx, my) then return it end
        end
    end
end

function ShopState:mousemoved(x, y)
    local it = self:targetAt(x, y)
    self.hoverTick(it and it.id)
    if it then self.focus:hover(it.id) end
end

function ShopState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local mx, my = Theme.toDesign(x, y)

    if Theme.hit(self.backRect, mx, my) then
        Sfx.play("back")
        self:goBack()
        return
    end

    for _, tab in ipairs(self.tabs) do
        if Theme.hit(tab, mx, my) then
            Sfx.play("click")
            self:selectCategory(tab.category)
            return
        end
    end

    local grid = self.itemGrid
    if Theme.hit(grid, mx, my) then
        for i, item in ipairs(grid.items) do
            local r = self:cardRect(i)
            if Theme.hit(r, mx, my) and not self:isSoon(item) then
                self:selectItem(item)
                self.focus:setById("buy:" .. item.id)
                if Theme.hit(self:buyRect(r), mx, my) then
                    self:tryBuy(item)
                else
                    Sfx.play("select")
                end
                return
            end
        end
    end
end

function ShopState:wheelmoved(x, y)
    local grid = self.itemGrid
    if y ~= 0 and grid.maxScroll > 0 then
        local mx, my = Theme.toDesign(love.mouse.getPosition())
        if Theme.hit(grid, mx, my) then
            grid.scrollOffset = math.max(0, math.min(grid.maxScroll, grid.scrollOffset - y * 30))
            self:refreshFocus()
        end
    end
end

function ShopState:keypressed(key)
    if key == "escape" then
        Sfx.play("back")
        self:goBack()
        return
    end
    self.focus:keypressed(key)
    -- The ware under the focus ring is the selected one
    local cur = self.focus:current()
    if cur and cur.item then self:selectItem(cur.item) end
end

return ShopState
