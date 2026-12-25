-- Tower workshop between battles: the faction's towers on the left, the
-- chosen tower's stats and upgrade tiers on the right. Laid out at
-- 1280 x 720 (Theme.designTransform scales it to the window).
--
-- Ranks II and III (data/tower_tiers.lua) are unlocked here once, for
-- crowns (systems/treasury.lua keeps them in profile.towerUpgrades). In
-- battle, a built tower is raised to an unlocked rank for battle gold.

local TowerUpgradeState = {}
TowerUpgradeState.__index = TowerUpgradeState

local Gamestate = require 'libs.hump.gamestate'
local Timer = require 'libs.hump.timer'
local Error = require 'utils.error'
local Theme = require 'systems.theme'
local FactionArt = require 'data.faction_art'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'
local Treasury = require 'systems.treasury'
local Tiers = require 'data.tower_tiers'

local LIST = { x = 88, y = 124, width = 340, height = 536 }
local DETAIL = { x = 452, y = 124, width = 740, height = 536 }
local ENTRY_H, ENTRY_PITCH, LIST_TOP = 80, 90, 56
local ROW_TOP, ROW_H, ROW_PITCH, FORK_H = 312, 56, 62, 154
local CARD_FILL = { 30 / 255, 22 / 255, 16 / 255, 0.84 }
local BODY = Theme.hex("#D6C4A4")

function TowerUpgradeState.new()
    local self = setmetatable({}, TowerUpgradeState)

    self.selectedFaction = nil
    self.selectedHero = nil
    self.title = "Tower Upgrades"
    self.towers = {}
    self.selectedTower = nil
    self.resources = Treasury.balance()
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
function TowerUpgradeState:init()
    if not self.isSetUp then
        self:setup()
    end
end

function TowerUpgradeState:setup(faction, hero)
    self.isSetUp = true
    -- Saved profiles pass ids, the selection screens pass tables
    local Selection = require("utils.selection")
    self.selectedFaction = Selection.resolveFaction(faction)
    self.selectedHero = Selection.resolveHero(self.selectedFaction, hero)

    self.background = Theme.image("assets/backgrounds/tower_upgrade.png")
        or Theme.image("sprites/ui/backgrounds/faction_select.jpg")

    -- Load available towers
    self:loadTowers()

    -- Create UI
    self:createUI()
end

function TowerUpgradeState:loadTowers()
    self.towers = {}
    self.resources = Treasury.balance()
    if not self.selectedFaction then
        Error.handle(Error.TYPES.GAME, "MISSING_FACTION", "Cannot load towers")
        return
    end

    -- The towers this faction builds in battle (same source as the hub and
    -- the game). Entries are copied: the battle reads the shared tables.
    local ok, set = pcall(function()
        return require('states.game').towersFor(self.selectedFaction)
    end)
    if not ok or type(set) ~= "table" then
        Error.handle(Error.TYPES.GAME, "MISSING_TOWERS", "Cannot load towers: " .. tostring(set))
        return
    end
    for id, data in pairs(set) do
        local tower = {}
        for k, v in pairs(data) do tower[k] = v end
        tower.id = tower.id or id
        for k, v in pairs(type(data.special) == "table" and data.special or {}) do
            if tower[k] == nil then tower[k] = v end
        end
        tower.upgrades = Tiers.get(tower.id)
        tower.maxLevel = #tower.upgrades + 1
        tower.upgradeLevel = math.min(tower.maxLevel, Treasury.towerRank(tower.id))
        -- Stats shown are those of the highest unlocked rank; rank III is
        -- one of two paths, so its row lists both and the stats stay rank II's
        Tiers.apply(tower, tower.id, 1, math.min(2, tower.upgradeLevel))

        -- Optional per-tower icon file (none ship today; Tower.drawIcon is used)
        local iconPath = "assets/towers/" .. tower.id .. ".png"
        if love.filesystem.getInfo(iconPath) then
            local loaded, img = pcall(love.graphics.newImage, iconPath)
            if loaded then tower.icon = img end
        end
        table.insert(self.towers, tower)
    end

    -- pairs() order is unspecified: give the list a stable order
    table.sort(self.towers, function(a, b)
        if (a.cost or 0) ~= (b.cost or 0) then return (a.cost or 0) < (b.cost or 0) end
        return tostring(a.id) < tostring(b.id)
    end)
end

function TowerUpgradeState:createUI()
    self.backRect = { x = 40, y = 30, width = 104, height = 44 }

    -- Tower list (left side)
    self.towerList = {
        x = LIST.x, y = LIST.y, width = LIST.width, height = LIST.height,
        towers = self.towers,
        scrollOffset = 0,
        maxScroll = math.max(0, #self.towers * ENTRY_PITCH - (LIST.height - LIST_TOP - 16)),
        selectedIndex = nil,
    }

    -- Tower details (right side)
    self.towerDetails = { x = DETAIL.x, y = DETAIL.y, width = DETAIL.width, height = DETAIL.height }

    local descFont = Theme.font("italic", 16)
    for _, tower in ipairs(self.towers) do
        tower.descLines = Theme.wrap(tower.description or "", descFont, DETAIL.width - 200)
    end
end

function TowerUpgradeState:goBack()
    local hubState = require('states.hub').new()
    hubState:setup(self.selectedFaction, self.selectedHero)
    Gamestate.switch(hubState)
end

function TowerUpgradeState:selectTower(index)
    self.towerList.selectedIndex = index
    self.selectedTower = self.towers[index]
    self:refreshFocus()
end

function TowerUpgradeState:anyTiers()
    for _, t in ipairs(self.towers) do
        if #t.upgrades > 0 then return true end
    end
    return false
end

-- Focus targets: back, each tower in the list, the next tier's Upgrade
-- button (only when the selected tower has tiers).
function TowerUpgradeState:refreshFocus()
    if not self.towerList then return end
    local items = {
        { id = "back", x = self.backRect.x, y = self.backRect.y, width = self.backRect.width,
          height = self.backRect.height, activate = function() Sfx.play("back"); self:goBack() end },
    }
    local list = self.towerList
    for i = 1, #self.towers do
        local r = self:entryRect(i)
        items[#items + 1] = { id = "tower:" .. i, index = i, x = r.x, y = r.y, width = r.width, height = r.height,
            radius = 16, activate = function() Sfx.play("select"); self:selectTower(i) end }
    end
    local t = self.selectedTower
    if t and t.upgradeLevel < t.maxLevel and t.upgrades[t.upgradeLevel] then
        local b = self:rowButtonRect(t.upgradeLevel)
        items[#items + 1] = { id = "upgrade", x = b.x, y = b.y, width = b.width, height = b.height,
            disabled = not self:canUpgrade(),
            activate = function() self:tryUpgrade() end }
    end
    self.focus:setItems(items)
end

function TowerUpgradeState:tryUpgrade()
    if self:canUpgrade() then
        Sfx.play("upgrade")
        self:upgradeTower()
        self:refreshFocus()
    else
        Sfx.play("error")
        local t = self.selectedTower
        if t and t.upgradeLevel < t.maxLevel then
            self.notice = {
                text = Treasury.hasProfile() and ("Need " .. (self:getUpgradeCost() - self.resources) .. " more crowns")
                    or "Start a campaign to unlock ranks",
                timer = 2.5,
            }
        end
    end
end

-- True when the selected tower has a next tier and the purse covers it.
function TowerUpgradeState:canUpgrade()
    local t = self.selectedTower
    return t ~= nil and t.upgradeLevel < t.maxLevel and t.upgrades[t.upgradeLevel] ~= nil
        and Treasury.hasProfile() and self.resources >= self:getUpgradeCost()
end

function TowerUpgradeState:getUpgradeCost()
    if not self.selectedTower or
       self.selectedTower.upgradeLevel >= self.selectedTower.maxLevel then
        return 0
    end

    local nextUpgrade = self.selectedTower.upgrades[self.selectedTower.upgradeLevel]
    if nextUpgrade then
        return nextUpgrade.crowns
    end

    return 0
end

function TowerUpgradeState:upgradeTower()
    local t = self.selectedTower
    if not t or t.upgradeLevel >= t.maxLevel then return end

    local ok, result = Treasury.unlockRank(t.id)
    self.resources = Treasury.balance()
    if not ok then
        self.notice = { text = result or "Cannot unlock", timer = 2.5 }
        return
    end
    local from = t.upgradeLevel
    t.upgradeLevel = from + 1
    Tiers.apply(t, t.id, from, math.min(2, t.upgradeLevel))
    self:playUpgradeAnimation()
    self.notice = {
        text = Tiers.title(t.id, result) .. " unlocked: raise " .. (t.name or "towers") .. "s in battle for " .. result.gold .. " gold",
        timer = 3.5,
    }
end

function TowerUpgradeState:playUpgradeAnimation()
    self.upgradeAnimation = {
        active = true,
        scale = 1.0,
        alpha = 1.0,
        rotation = 0
    }

    self.timer:tween(0.3, self.upgradeAnimation, {scale = 1.5}, 'out-quad', function()
        self.timer:tween(0.2, self.upgradeAnimation, {scale = 1.0}, 'in-out-quad')
    end)
    self.timer:tween(0.5, self.upgradeAnimation, {rotation = math.pi * 2}, 'linear')
    self.timer:after(0.4, function()
        self.timer:tween(0.3, self.upgradeAnimation, {alpha = 0}, 'in-quad', function()
            self.upgradeAnimation.active = false
        end)
    end)
end

function TowerUpgradeState:enter()
    self.timer:clear()

    -- Select first tower by default
    if #self.towers > 0 then
        self:selectTower(1)
        self.focus:setById("tower:1")
    else
        self:refreshFocus()
    end
end

function TowerUpgradeState:update(dt)
    self.timer:update(dt)
    if self.notice then
        self.notice.timer = self.notice.timer - dt
        if self.notice.timer <= 0 then self.notice = nil end
    end
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

function TowerUpgradeState:factionId()
    local f = self.selectedFaction
    return f and f.id and f.id:lower() or nil
end

function TowerUpgradeState:entryRect(i)
    local list = self.towerList
    return {
        x = list.x + 14,
        y = list.y + LIST_TOP + (i - 1) * ENTRY_PITCH - list.scrollOffset,
        width = list.width - 28,
        height = ENTRY_H,
    }
end

-- Rect of the tier row i in the detail panel, and of its button
function TowerUpgradeState:rowRect(i)
    local d = self.towerDetails
    -- the rank III row is taller: its two paths stand under its name
    return { x = d.x + 24, y = d.y + ROW_TOP + (i - 1) * ROW_PITCH, width = d.width - 48, height = i == 2 and FORK_H or ROW_H }
end

function TowerUpgradeState:rowButtonRect(i)
    local r = self:rowRect(i)
    return { x = r.x + r.width - 150, y = r.y + (ROW_H - 40) / 2, width = 138, height = 40 }
end

local function drawTowerIcon(tower, cx, cy, boxW, boxH)
    if tower.icon then
        local iw, ih = tower.icon:getDimensions()
        local s = math.min(boxW / iw, boxH / ih)
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(tower.icon, cx, cy, 0, s, s, iw / 2, ih / 2)
        return
    end
    if not require("systems.tower").drawIcon(tower.id, cx - boxW / 2, cy - boxH / 2 - 2, boxW, boxH) then
        Theme.diamond(cx, cy, boxW * 0.16, Theme.colors.goldDeep)
    end
end

local function selectedRing(r, accent, radius)
    love.graphics.setColor(accent[1], accent[2], accent[3], 0.14)
    love.graphics.setLineWidth(5)
    love.graphics.rectangle("line", r.x - 2.5, r.y - 2.5, r.width + 5, r.height + 5, radius + 2, radius + 2, 32)
    love.graphics.setLineWidth(1)
    Theme.outline(r.x, r.y, r.width, r.height, radius, accent, 1.5)
end

local function fmt(v)
    if type(v) ~= "number" then return "-" end
    if v == math.floor(v) then return tostring(v) end
    local text = string.format("%.2f", v):gsub("0+$", ""):gsub("%.$", "")
    return text
end

function TowerUpgradeState:drawTowerList(mx, my)
    local list = self.towerList
    local accent = Theme.factionColors[self:factionId()] or Theme.colors.goldLight
    Theme.glass(list.x, list.y, list.width, list.height, 20, { fill = CARD_FILL })
    Theme.setColor(Theme.colors.gold)
    Theme.printTracked("YOUR TOWERS", list.x + 22, list.y + 22, Theme.font("caps", 13), 2.6)

    if #list.towers == 0 then
        Theme.setColor(BODY)
        Theme.print("No towers for this faction", list.x + list.width / 2, list.y + 90, Theme.font("italic", 16), "center")
        return
    end

    local nameFont, rankFont = Theme.font("caps", 15), Theme.font("italic", 15)
    local function drawEntries()
        for i, tower in ipairs(list.towers) do
            local r = self:entryRect(i)
            local selected = i == list.selectedIndex
            local hover = Theme.hit(r, mx, my)
            Theme.solid(r.x, r.y, r.width, r.height, 16, selected and { 0.94, 0.82, 0.48, 0.08 } or { 0, 0, 0, 0.22 })
            if selected then
                selectedRing(r, accent, 16)
            else
                Theme.outline(r.x, r.y, r.width, r.height, 16, { 0.83, 0.67, 0.31, hover and 0.6 or 0.25 }, 1)
            end
            local cx, cy = r.x + 42, r.y + r.height / 2
            Theme.orb(cx, cy, 27, { ring = selected and accent or nil })
            drawTowerIcon(tower, cx, cy, 46, 50)
            Theme.setColor(selected and Theme.colors.textBright or Theme.colors.text)
            Theme.printTracked((tower.name or tower.id or "?"):upper(), r.x + 84, r.y + 18, nameFont, 0.8)
            Theme.setColor(Theme.colors.textMuted)
            local rank = #tower.upgrades == 0 and "No upgrade ranks"
                or ("Rank " .. Theme.roman(tower.upgradeLevel) .. " of " .. Theme.roman(tower.maxLevel))
            Theme.print(rank, r.x + 84, r.y + 42, rankFont)
        end
    end
    if list.maxScroll > 0 then
        Theme.withMask(function()
            love.graphics.rectangle("fill", list.x, list.y + LIST_TOP - 8, list.width, list.height - LIST_TOP)
        end, drawEntries)
    else
        drawEntries()
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function TowerUpgradeState:drawTowerDetails(mx, my)
    local d = self.towerDetails
    local accent = Theme.factionColors[self:factionId()] or Theme.colors.goldLight
    Theme.glass(d.x, d.y, d.width, d.height, 20, { fill = CARD_FILL })

    local tower = self.selectedTower
    if not tower then
        Theme.setColor(BODY)
        Theme.print("Choose a tower to see its upgrades", d.x + d.width / 2, d.y + d.height / 2 - 12,
            Theme.font("italic", 18), "center")
        return
    end

    -- Portrait orb, name, rank, description
    local ox, oy = d.x + 96, d.y + 100
    Theme.orb(ox, oy, 62, { glow = true, ring = accent, ringWidth = 2.5 })
    drawTowerIcon(tower, ox, oy, 104, 112)

    local tx = d.x + 184
    Theme.setColor(accent)
    Theme.printTracked("TOWER", tx, d.y + 34, Theme.font("caps", 11), 2.4)
    Theme.setColor(Theme.colors.textBright)
    Theme.printTracked((tower.name or tower.id or "?"):upper(), tx, d.y + 52, Theme.font("caps", 24), 1.2)
    Theme.setColor(Theme.colors.textMuted)
    local rank = #tower.upgrades == 0 and "Rank I  ·  no upgrade tiers"
        or tower.upgradeLevel == 1 and ("Rank I of " .. Theme.roman(tower.maxLevel) .. "  ·  no ranks unlocked yet")
        or ("Unlocked to rank " .. Theme.roman(tower.upgradeLevel) .. " of " .. Theme.roman(tower.maxLevel))
    Theme.print(rank, tx, d.y + 88, Theme.font("italic", 16))
    Theme.setColor(BODY)
    for i = 1, math.min(#(tower.descLines or {}), 2) do
        Theme.print(tower.descLines[i], tx, d.y + 114 + (i - 1) * Theme.pitch(20, 16), Theme.font("italic", 16))
    end

    -- Current stats, with the next tier's change
    local nextTier = tower.upgradeLevel == 1 and tower.upgrades[1] or nil
    local stats = {
        { "DAMAGE", tower.damage, nextTier and nextTier.damage, "" },
        { "RANGE", tower.range, nextTier and nextTier.range, "" },
        { "SPEED", tower.attackSpeed, nextTier and nextTier.attackSpeed, "s" },
    }
    local sp = Tiers.specialStat(tower)
    if sp then
        stats[4] = { sp.label, sp.value, Tiers.specialValue(sp, nextTier), sp.suffix, sp.prefix }
    end
    local sy = d.y + 178
    Theme.solid(d.x + 24, sy, d.width - 48, 84, 16, { 0, 0, 0, 0.22 })
    Theme.outline(d.x + 24, sy, d.width - 48, 84, 16, { 0.83, 0.67, 0.31, 0.25 }, 1)
    local colW = (d.width - 48) / #stats
    local num, label, delta = Theme.font("caps", 22), Theme.font("capsSemi", 10), Theme.font("medium", 15)
    for i, st in ipairs(stats) do
        local cx = d.x + 24 + colW * (i - 0.5)
        local valueText = (st[5] or "") .. fmt(st[2]) .. (type(st[2]) == "number" and st[4] or "")
        Theme.setColor(Theme.colors.textBright)
        local w = num:getWidth(valueText)
        local change = (type(st[3]) == "number" and type(st[2]) == "number") and (st[3] - st[2]) or 0
        local deltaText = change ~= 0 and ((change > 0 and "+" or "") .. fmt(change)) or nil
        -- the change gets a chevron (up better, down worse) so it reads
        -- without color: the sign alone does not, as lower speed is better
        local total = w + (deltaText and (8 + delta:getWidth(deltaText) + 12) or 0)
        Theme.print(valueText, cx - total / 2, sy + 14, num)
        if deltaText then
            -- Speed is the time between shots: lower is better
            local better = (i == 3) and change < 0 or (i ~= 3 and change > 0)
            local c = Theme.cv(better and "better" or "worse")
            local dx = cx - total / 2 + w + 8
            local my = sy + 20 + delta:getHeight() / 2
            Theme.setColor(c)
            if better then
                love.graphics.polygon("fill", dx, my + 3, dx + 8, my + 3, dx + 4, my - 4)
            else
                love.graphics.polygon("fill", dx, my - 3, dx + 8, my - 3, dx + 4, my + 4)
            end
            Theme.print(deltaText, dx + 12, sy + 20, delta)
        end
        Theme.setColor(Theme.colors.textMuted)
        Theme.printTracked(st[1], cx, sy + 54, label, 1.8, "center")
        if i > 1 then
            love.graphics.setColor(0.94, 0.82, 0.48, 0.18)
            love.graphics.line(d.x + 24 + colW * (i - 1), sy + 16, d.x + 24 + colW * (i - 1), sy + 68)
        end
    end

    -- Upgrade path
    Theme.setColor(Theme.colors.gold)
    Theme.printTracked("UPGRADE PATH", d.x + 28, d.y + 286, Theme.font("caps", 13), 2.6)
    local lineEnd = d.x + d.width - 28
    if #tower.upgrades == 0 then
        local f = Theme.font("italic", 16)
        Theme.setColor(Theme.colors.textMuted)
        Theme.print("None", lineEnd, d.y + 284, f, "right")
        lineEnd = lineEnd - f:getWidth("None") - 14
    elseif tower.upgradeLevel >= tower.maxLevel then
        local f = Theme.font("italic", 16)
        Theme.setColor(Theme.colors.goldPale)
        Theme.print("Highest rank reached", lineEnd, d.y + 284, f, "right")
        lineEnd = lineEnd - f:getWidth("Highest rank reached") - 14
    end
    love.graphics.setColor(0.94, 0.82, 0.48, 0.22)
    love.graphics.line(d.x + 190, d.y + 294, lineEnd, d.y + 294)

    if #tower.upgrades == 0 then
        -- A tower with no entry in data/tower_tiers.lua
        Theme.setColor(Theme.colors.textMuted)
        Theme.print("This tower has no upgrade ranks.", d.x + d.width / 2, self:rowRect(1).y + 14,
            Theme.font("italic", 16), "center")
        love.graphics.setColor(1, 1, 1, 1)
        return
    end

    local nameFont, infoFont = Theme.font("caps", 15), Theme.font("italic", 15)
    local costFont = Theme.font("caps", 16)
    for i, tier in ipairs(tower.upgrades) do
        local r = self:rowRect(i)
        local learned = tower.upgradeLevel > i
        local isNext = tower.upgradeLevel == i
        Theme.solid(r.x, r.y, r.width, r.height, 16, isNext and { 0.94, 0.82, 0.48, 0.07 } or { 0, 0, 0, 0.22 })
        Theme.outline(r.x, r.y, r.width, r.height, 16,
            isNext and { accent[1], accent[2], accent[3], 0.7 } or { 0.83, 0.67, 0.31, 0.22 }, isNext and 1.5 or 1)

        local cy = r.y + ROW_H / 2
        Theme.seal(r.x + 34, cy, 18, Theme.roman(tier.level or (i + 1)), Theme.font("caps", 13))
        local alpha = (learned or isNext) and 1 or 0.6
        Theme.setColor(Theme.colors.textBright, alpha)
        local paths = tier.rank == 3 and Tiers.paths(tower.id)
        local name = (paths and "Two paths" or tier.name or ("Tier " .. i)):upper()
        Theme.printTracked(name, r.x + 66, r.y + 10, nameFont, 0.8)
        -- Battle price beside the name, shortened to clear the crown price
        local nameW = Theme.trackedWidth(name, nameFont, 0.8)
        local noteFont, noteX = Theme.font("italic", 14), r.x + 66 + nameW + 10
        local room = self:rowButtonRect(i).x - 90 - noteX
        local note = "·  " .. tier.gold .. " gold in battle"
        if noteFont:getWidth(note) > room then note = "·  " .. tier.gold .. " gold" end
        Theme.setColor(Theme.colors.textMuted, alpha)
        Theme.print(note, noteX, r.y + 10, noteFont)
        Theme.setColor(BODY, alpha)
        if paths then
            Theme.print("Unlocks both. You pick one for each tower in battle.", r.x + 66, r.y + 31, infoFont)
            self:drawPaths(paths, r, alpha)
        else
            local special = Tiers.special(tier)
            Theme.print("Damage " .. fmt(tier.damage) .. "  ·  Range " .. fmt(tier.range) .. "  ·  "
                .. (special or ("Speed " .. fmt(tier.attackSpeed) .. "s")), r.x + 66, r.y + 31, infoFont)
        end

        local b = self:rowButtonRect(i)
        if learned then
            Theme.setColor(Theme.colors.success)
            love.graphics.setLineWidth(2.5)
            love.graphics.line(b.x + 30, cy, b.x + 36, cy + 6, b.x + 47, cy - 6)
            love.graphics.setLineWidth(1)
            Theme.printTracked("UNLOCKED", b.x + 56, cy - Theme.font("capsSemi", 12):getHeight() / 2, Theme.font("capsSemi", 12), 1.6)
        else
            -- Cost, then the button (or lock)
            local costText = tostring(tier.crowns or 0)
            local cw = costFont:getWidth(costText)
            local afford = self.resources >= (tier.crowns or 0)
            local costX = b.x - 18 - cw
            Theme.crown(costX - 14, cy, 9)
            Theme.setColor(afford and Theme.colors.goldPale or Theme.colors.danger, alpha)
            Theme.print(costText, costX, cy - costFont:getHeight() / 2 - 1, costFont)
            if isNext then
                if afford then
                    Theme.giltButton(b, "Unlock", { hover = Theme.hit(b, mx, my), size = 13 })
                else
                    Theme.giltButton(b, "Can't afford", { disabled = true, size = 12 })
                end
            else
                Theme.ghostButton(b, "", { disabled = true })
                Theme.padlock(b.x + 34, cy - 2, 16, Theme.colors.textMuted)
                Theme.setColor(Theme.colors.textMuted)
                local lf = Theme.font("capsSemi", 12)
                Theme.printTracked("LOCKED", b.x + 50, cy - lf:getHeight() / 2, lf, 1.6)
            end
        end
    end

    love.graphics.setColor(1, 1, 1, 1)
end

function TowerUpgradeState:draw()
    Theme.background(self.background, {
        stops = { { 0.055, 0.04, 0.03, 0.62 }, { 0.055, 0.04, 0.03, 0.84 } },
    })

    local mx, my = Theme.toDesign(love.mouse.getPosition())
    Theme.pushDesign()

    Theme.backButton(self.backRect, "Camp", Theme.hit(self.backRect, mx, my))
    local title = FactionArt.title(self.selectedFaction)
    Theme.header(Theme.DESIGN_W / 2, (title and (title .. " · ") or "") .. "Workshop", "Tower Upgrades")
    Theme.crownPurse(self.resources)

    self:drawTowerList(mx, my)
    self:drawTowerDetails(mx, my)
    self.focus:draw()

    if self.upgradeAnimation and self.upgradeAnimation.active then
        self:drawUpgradeAnimation()
    end

    local cx = Theme.DESIGN_W / 2
    if self.notice then
        Theme.setColor(Theme.colors.goldPale, math.min(1, self.notice.timer))
        Theme.printTracked(self.notice.text:upper(), cx, 676, Theme.font("caps", 15), 1.6, "center")
    else
        Theme.setColor(Theme.colors.textMuted)
        local hint = self:anyTiers() and "Arrows choose   ·   Enter selects   ·   U  unlock   ·   Esc  camp"
            or "Arrows choose a tower   ·   Esc  camp"
        Theme.print(hint, cx, 676, Theme.font("italic", 15), "center")
    end
    if self:anyTiers() then
        Theme.setColor(Theme.colors.textMuted)
        Theme.print("Towers are built at rank I. In battle, select one and Upgrade it to any unlocked rank for gold.",
            cx, 697, Theme.font("italic", 14), "center")
    end

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

-- The two rank III paths side by side in their row
function TowerUpgradeState:drawPaths(paths, r, alpha)
    local w = (r.width - 36) / 2
    for i, p in ipairs(paths) do
        local x, y = r.x + 12 + (i - 1) * (w + 12), r.y + ROW_H
        Theme.solid(x, y, w, FORK_H - ROW_H - 8, 10, { 0, 0, 0, 0.28 })
        Theme.outline(x, y, w, FORK_H - ROW_H - 8, 10, { 0.83, 0.67, 0.31, 0.25 }, 1)
        Theme.setColor(Theme.colors.goldPale, alpha)
        Theme.printTracked(p.name:upper(), x + 12, y + 7, Theme.font("caps", 13), 0.8)
        Theme.setColor(BODY, alpha)
        local f = Theme.font("body", 14)
        local _, lines = f:getWrap(p.text, w - 24)
        for k = 1, math.min(3, #lines) do Theme.print(lines[k], x + 12, y + 26 + (k - 1) * 18, f) end
    end
end

function TowerUpgradeState:drawUpgradeAnimation()
    if not self.selectedTower or not self.upgradeAnimation then return end
    local anim = self.upgradeAnimation
    local d = self.towerDetails

    love.graphics.push()
    love.graphics.translate(d.x + 96, d.y + 100)
    love.graphics.rotate(anim.rotation)
    love.graphics.scale(anim.scale)
    Theme.setColor(Theme.colors.goldLight, anim.alpha)
    local size = 50
    for i = 1, 5 do
        local angle = (i - 1) * math.pi * 2 / 5 - math.pi / 2
        local nextAngle = angle + math.pi * 2 / 10
        love.graphics.polygon("fill",
            0, 0,
            math.cos(angle) * size, math.sin(angle) * size,
            math.cos(nextAngle) * (size * 0.4), math.sin(nextAngle) * (size * 0.4)
        )
    end
    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

-- Focus target under a window point (list entries only where visible).
function TowerUpgradeState:targetAt(x, y)
    local mx, my = Theme.toDesign(x, y)
    local list = self.towerList
    for _, it in ipairs(self.focus.items) do
        if not it.disabled and Theme.hit(it, mx, my) then
            if not it.index or my >= list.y + LIST_TOP - 8 then return it end
        end
    end
end

function TowerUpgradeState:mousemoved(x, y)
    local it = self:targetAt(x, y)
    self.hoverTick(it and it.id)
    if it then self.focus:hover(it.id) end
end

function TowerUpgradeState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local it = self:targetAt(x, y)
    if it then
        self.focus:hover(it.id)
        it.activate()
    end
end

function TowerUpgradeState:wheelmoved(x, y)
    local list = self.towerList
    if y ~= 0 and list.maxScroll > 0 then
        local mx, my = Theme.toDesign(love.mouse.getPosition())
        if Theme.hit(list, mx, my) then
            list.scrollOffset = math.max(0, math.min(list.maxScroll, list.scrollOffset - y * 30))
            self:refreshFocus()
        end
    end
end

-- Keep the selected entry inside the visible part of the list
function TowerUpgradeState:scrollToSelected()
    local list = self.towerList
    local i = list.selectedIndex
    if not i or list.maxScroll <= 0 then return end
    local top = (i - 1) * ENTRY_PITCH
    local visible = list.height - LIST_TOP - 16
    if top < list.scrollOffset then
        list.scrollOffset = top
    elseif top + ENTRY_H > list.scrollOffset + visible then
        list.scrollOffset = math.min(list.maxScroll, top + ENTRY_H - visible)
    end
end

function TowerUpgradeState:keypressed(key)
    if key == "escape" then
        Sfx.play("back")
        self:goBack()
        return
    end
    if key == "u" then
        self:tryUpgrade()
        return
    end
    local before = self.focus:current()
    self.focus:keypressed(key)
    -- Moving the focus onto a tower selects it (the details follow)
    local cur = self.focus:current()
    if cur and cur ~= before and cur.index and cur.index ~= self.towerList.selectedIndex then
        local id = cur.id
        self:selectTower(cur.index)
        self:scrollToSelected()
        self:refreshFocus()
        self.focus:setById(id)
    end
end

return TowerUpgradeState
