-- The boss fight screen (docs/DESIGN.md section 6). The rules live in
-- systems/boss_fight.lua; this file draws the fight and takes the player's
-- choices.
--
--   Gamestate.switch(BossFightState.new(game, carry, snapshot))
--     game      the GameState whose last wave just fell (kept as it was)
--     carry     what the fight starts from (GameState:bossCarry)
--     snapshot  optional: a fight in progress (systems/battle_save.lua)
--
-- The fight saves itself after every turn: Continue comes back here. A win
-- switches back to the battle and calls game:gameOver(true, boss), which
-- shows the results scroll. A loss offers Fight again (a fresh fight from
-- the same carry-over) or Hub (the save stays, so Continue starts a fresh
-- fight). Supplies used here are spent from the satchel as they are used.
--
-- Keys: arrows/Tab and Enter pick from the menu; Q, W, E use the
-- abilities, A attacks, I opens the satchel, G guards; Esc pauses.

local Gamestate = require 'libs.hump.gamestate'
local Theme = require 'systems.theme'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'
local BossFight = require 'systems.boss_fight'
local Bosses = require 'data.bosses'
local Levels = require 'data.levels'

local BossFightState = {}
BossFightState.__index = BossFightState
BossFightState.music = "game"

local LOG_LINES = 7
local KIND_COLOR = {
    hurt = Theme.colors.text,
    fall = Theme.colors.goldLight,
    struck = Theme.colors.danger,
    warn = Theme.hex("#FF7A66"),
    phase = Theme.colors.goldLight,
    heal = Theme.colors.success,
    guard = Theme.colors.goldPale,
    extra = Theme.colors.goldPale,
    stun = Theme.hex("#9ED8FF"),
    effect = Theme.hex("#9ED8FF"),
    raise = Theme.colors.danger,
    win = Theme.colors.success,
    loss = Theme.colors.danger,
    refused = Theme.colors.textMuted,
}

local function supplies()
    local ok, Treasury = pcall(require, 'systems.treasury')
    if not ok then return {} end
    return { repair_kit = Treasury.stock("repair_kit"), freeze_potion = Treasury.stock("freeze_potion") }
end

function BossFightState.new(game, carry, snapshot)
    local self = setmetatable({}, BossFightState)
    self.game = game
    self.carry = carry
    self.attempt = 0
    if snapshot then
        self.fight = BossFight.restore(snapshot)
    else
        self:newFight()
    end
    self.def = Bosses.byId[self.fight.bossId]
    self.level = Levels.get(game and game.levelId or self.def.level)
    self.focus = Focus.new()
    self.mode = "menu"       -- menu | target | item | pause | over
    self.log = {}
    self.popups = {}
    self.flash = { boss = 0, champ = 0, adds = {} }
    self.t = 0
    if snapshot then
        self:addLog({ { text = "The fight resumes: round " .. self.fight.round, kind = "info" } })
    else
        self:addLog({ { text = self.def.name .. " rises over " .. (self.level and self.level.name or "the field"), kind = "warn" } })
    end
    return self
end

function BossFightState:newFight()
    local c = self.carry
    self.attempt = self.attempt + 1
    self.fight = BossFight.new({
        boss = c.boss, hero = c.hero, level = c.level, spent = c.spent or {}, lives = c.lives, towers = c.towers,
        faction = c.faction, supplies = supplies(), seed = (c.seed or 1) + self.attempt - 1,
    })
end

function BossFightState:enter()
    local ok, Plate = pcall(require, 'systems.plate')
    if ok and self.level then
        local okImg, img = pcall(Plate.get, self.level.id)
        if okImg then self.backdrop = img end
    end
    self.bossImg = Theme.image(self.def.image)
    -- each kind of add: a walk sheet (tools/artcut), drawn by its
    -- front-facing standing frame
    self.addArt = {}
    for id, add in pairs(self.def.adds or {}) do
        local art = { img = Theme.image(add.sprite) }
        local metaPath = add.sprite:gsub("%.png$", ".lua")
        if art.img and love.filesystem.getInfo(metaPath) then
            local ok, meta = pcall(function() return love.filesystem.load(metaPath)() end)
            if ok and type(meta) == "table" and meta.frameW then
                local iw, ih = art.img:getDimensions()
                art.quad = love.graphics.newQuad(math.min(1, (meta.cols or 1) - 1) * meta.frameW, 0, meta.frameW, meta.frameH, iw, ih)
                art.size = { meta.frameW, meta.frameH }
            end
        end
        self.addArt[id] = art
    end
    self.portrait = Theme.image("assets/heroes/" .. self.fight.heroId .. ".jpg")
    self:layout()
    if self.fight.result then self:finish() end
    self:save()
end

------------------------------------------------------------------------
-- Layout

local MENU = { x = 40, y = 474, w = 620, h = 222 }
local LOG = { x = 690, y = 474, w = 550, h = 222 }
local CHAMP = { x = 40, y = 24, w = 480, h = 196 }
local CARRY = { x = 40, y = 232, w = 480, h = 92 }
local BOSSBAR = { x = 690, y = 24, w = 550, h = 104 }
local BOSSIMG = { x = 920, y = 132, w = 320, h = 330 }

function BossFightState:layout()
    local f = self.fight
    local items = {}
    local bw, bh, gap = 192, 64, 12
    local x0, y0 = MENU.x + 16, MENU.y + 16
    local function cell(i)
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        return x0 + col * (bw + gap), y0 + row * (bh + gap)
    end
    if self.mode == "menu" then
        for i, o in ipairs(f:options()) do
            local x, y = cell(i)
            items[#items + 1] = { id = o.id, x = x, y = y, width = bw, height = bh, opt = o,
                disabled = not o.ok, activate = function() self:choose(o) end }
        end
    elseif self.mode == "target" then
        for i, t in ipairs(f:targets()) do
            local x, y = cell(i)
            items[#items + 1] = { id = "t" .. t.index, x = x, y = y, width = bw, height = bh, tgt = t,
                activate = function() self:play(self.pending, t.index) end }
        end
        local x, y = cell(6)
        items[#items + 1] = { id = "back", x = x, y = y, width = bw, height = bh, back = true,
            activate = function() self:setMode("menu") end }
    elseif self.mode == "item" then
        for i, it in ipairs(f:items()) do
            local x, y = cell(i)
            items[#items + 1] = { id = it.id, x = x, y = y, width = bw, height = bh, item = it,
                disabled = not it.ok, activate = function() self:play({ kind = "item", id = it.id }) end }
        end
        local x, y = cell(6)
        items[#items + 1] = { id = "back", x = x, y = y, width = bw, height = bh, back = true,
            activate = function() self:setMode("menu") end }
    elseif self.mode == "pause" then
        local cx = Theme.DESIGN_W / 2
        local labels = { { "resume", "Resume" }, { "quit", "Save and Quit" }, { "abandon", "Abandon" } }
        for i, l in ipairs(labels) do
            items[#items + 1] = { id = l[1], label = l[2], x = cx - 130, y = 322 + (i - 1) * 60, width = 260, height = 50,
                activate = function() self:pauseChoice(l[1]) end }
        end
    elseif self.mode == "over" then
        local cx = Theme.DESIGN_W / 2
        if f.result == "win" then
            items[#items + 1] = { id = "continue", label = "Continue", x = cx - 120, y = 420, width = 240, height = 50,
                activate = function() self:claimWin() end }
        else
            items[#items + 1] = { id = "again", label = "Fight Again", x = cx - 230, y = 420, width = 220, height = 50,
                activate = function() self:fightAgain() end }
            items[#items + 1] = { id = "hub", label = "Hub", x = cx + 10, y = 420, width = 220, height = 50,
                activate = function() self:toHub() end }
        end
    end
    self.items = items
    self.focus:setItems(items)
end

function BossFightState:setMode(mode, focusId)
    self.mode = mode
    self:layout()
    if focusId then self.focus:setById(focusId) end
end

function BossFightState:resize() self:layout() end

------------------------------------------------------------------------
-- Choices

function BossFightState:choose(o)
    if not o.ok then
        Sfx.play("error")
        return
    end
    Sfx.play("select")
    if o.kind == "item" then
        self:setMode("item")
        return
    end
    local action = { kind = o.kind, slot = o.slot }
    -- a single-target action picks a foe when adds stand; otherwise the boss
    if o.target and #self.fight:targets() > 1 then
        self.pending = action
        self:setMode("target")
        return
    end
    self:play(action, 0)
end

function BossFightState:play(action, target)
    local f = self.fight
    if f.result then return end
    action.target = target
    local events, ok = f:act(action)
    if ok == false then
        Sfx.play("error")
        self:addLog(events)
        return
    end
    if action.kind == "item" then
        local okT, Treasury = pcall(require, 'systems.treasury')
        if okT then Treasury.useSupply(action.id) end
    end
    Sfx.play(action.kind == "ability" and "cast" or (action.kind == "attack" and "shot_heavy" or "click"))
    self:addLog(events)
    self:react(events)
    self.pending = nil
    self.mode = "menu"
    self:layout()
    local back = action.kind == "ability" and ("ability" .. action.slot) or action.kind
    self.focus:setById(back)
    if self.focus:current() and self.focus:current().disabled then self.focus:setById("attack") end
    if f.result then self:finish() end
    self:save()
end

function BossFightState:addLog(events)
    for _, e in ipairs(events) do
        self.log[#self.log + 1] = { text = e.text, kind = e.kind, age = 0 }
    end
    while #self.log > 40 do table.remove(self.log, 1) end
end

-- Hit flashes and floating numbers for what just happened
function BossFightState:react(events)
    local n = 0
    for _, e in ipairs(events) do
        if e.kind == "hurt" and e.amount then
            n = n + 1
            local x, y = self:targetPos(e.target or 0)
            self.popups[#self.popups + 1] = { x = x, y = y, text = "-" .. e.amount, color = Theme.colors.goldLight, age = -0.08 * n }
            if (e.target or 0) == 0 then self.flash.boss = 0.25 else self.flash.adds[e.target] = 0.25 end
        elseif e.kind == "struck" then
            n = n + 1
            self.popups[#self.popups + 1] = { x = CHAMP.x + 100, y = CHAMP.y + 90, text = "-" .. e.amount,
                color = Theme.colors.danger, age = -0.08 * n }
            self.flash.champ = 0.3
        elseif e.kind == "heal" and e.amount and e.boss then
            self.popups[#self.popups + 1] = { x = BOSSIMG.x + BOSSIMG.w / 2, y = BOSSIMG.y + 60, text = "+" .. e.amount,
                color = Theme.colors.success, age = 0 }
        elseif e.kind == "warn" then
            Sfx.play("horn")
        end
    end
end

-- Screen position of the boss (0) or add i, for numbers
function BossFightState:targetPos(index)
    if index == 0 then return BOSSIMG.x + BOSSIMG.w / 2, BOSSIMG.y + 80 end
    local r = self:addRect(index)
    return r.x + r.w / 2, r.y + 10
end

function BossFightState:addRect(i)
    -- up to 4 adds: two columns; more (the Wisp Swarm): three smaller
    -- columns, so the rows stay clear of the Next pill and the log
    if #self.fight.adds > 4 then
        local col = (i - 1) % 3
        local row = math.floor((i - 1) / 3)
        return { x = 704 + col * 70, y = 196 + row * 110, w = 58, h = 76 }
    end
    local w, h = 74, 96
    local col = (i - 1) % 2
    local row = math.floor((i - 1) / 2)
    return { x = 720 + col * 96, y = 200 + row * 132, w = w, h = h }
end

function BossFightState:finish()
    if self.fight.result == "win" then
        Sfx.play("fanfare")
    else
        Sfx.play("error")
    end
    self.overAge = 0
    self:setMode("over")
end

------------------------------------------------------------------------
-- Saving and leaving

function BossFightState:save()
    local g = self.game
    if not g then return end
    g.bossPending = g.bossPending or { carry = self.carry }
    g.bossPending.carry = self.carry
    -- a finished fight leaves nothing to resume: Continue starts a fresh one
    g.bossPending.fight = (not self.fight.result) and self.fight:snapshot() or nil
    local ok, err = require('systems.battle_save').write(g)
    if not ok then print("Boss fight save failed: " .. tostring(err)) end
end

function BossFightState:claimWin()
    local g = self.game
    Sfx.play("click")
    g.bossPending = nil
    Gamestate.switch(g)
    g:gameOver(true, self.def)
end

function BossFightState:fightAgain()
    Sfx.play("click")
    self:newFight()
    self.log = {}
    self.popups = {}
    self:addLog({ { text = self.def.name .. " rises again", kind = "warn" } })
    self:setMode("menu", "attack")
    self:save()
end

function BossFightState:toHub()
    Sfx.play("back")
    local g = self.game
    local hub = require('states.hub').new()
    hub:setup(g.selectedFaction, g.selectedHero)
    Gamestate.switch(hub)
end

function BossFightState:pauseChoice(id)
    if id == "resume" then
        Sfx.play("back")
        self:setMode(self.resumeMode or "menu")
    elseif id == "quit" then
        Sfx.play("click")
        self:save()
        Gamestate.switch(require('states.menu').new())
    elseif id == "abandon" then
        local BattleSave = require 'systems.battle_save'
        Gamestate.push(require('states.confirm').new({
            eyebrow = "Boss fight · round " .. self.fight.round,
            title = "Abandon this battle?",
            body = "You return to Choose a Battlefield. The campaign keeps everything earned before this battle began.",
            facts = {
                { text = "Lose this battle's win: no stars, crowns or experience from it", kind = "loss" },
                { text = "The saved copy of this battle is discarded", kind = "loss" },
                { text = "Supplies used in the fight stay spent", kind = "loss" },
                { text = "Stars and best results from earlier battles are kept", kind = "keep" },
            },
            safe = "Keep Fighting", risky = "Abandon",
            escHint = "keeps fighting",
            onConfirm = function()
                BattleSave.clear()
                local g = self.game
                local ls = require('states.level_select').new()
                ls:setup(g and g.selectedFaction, g and g.selectedHero)
                Gamestate.switch(ls)
            end,
        }))
    end
end

------------------------------------------------------------------------
-- Update

function BossFightState:update(dt)
    self.t = self.t + dt
    if self.overAge then self.overAge = self.overAge + dt end
    for _, l in ipairs(self.log) do l.age = l.age + dt end
    local keep = {}
    for _, p in ipairs(self.popups) do
        p.age = p.age + dt
        if p.age < 1.1 then keep[#keep + 1] = p end
    end
    self.popups = keep
    self.flash.boss = math.max(0, self.flash.boss - dt)
    self.flash.champ = math.max(0, self.flash.champ - dt)
    for i, v in pairs(self.flash.adds) do self.flash.adds[i] = math.max(0, v - dt) end
end

------------------------------------------------------------------------
-- Drawing

local function bar(x, y, w, h, frac, color, back)
    Theme.solid(x, y, w, h, h / 2, back or { 0, 0, 0, 0.45 })
    frac = math.max(0, math.min(1, frac))
    if frac > 0 then Theme.solid(x, y, math.max(h, w * frac), h, h / 2, color) end
    Theme.outline(x, y, w, h, h / 2, { 0.94, 0.82, 0.48, 0.35 }, 1)
end

local function chip(text, x, y, color)
    local font = Theme.font("capsSemi", 11)
    local w = Theme.trackedWidth(text, font, 1) + 20
    Theme.solid(x, y, w, 22, 11, { color[1], color[2], color[3], 0.18 })
    Theme.outline(x, y, w, 22, 11, { color[1], color[2], color[3], 0.6 }, 1)
    Theme.setColor(color)
    Theme.printTracked(text, x + 10, y + (22 - font:getHeight()) / 2, font, 1, "left")
    return w
end

function BossFightState:draw()
    Theme.pushDesign()
    local b = Theme.designBounds()
    love.graphics.setColor(0.06, 0.05, 0.04, 1)
    love.graphics.rectangle("fill", b.left, b.top, b.right - b.left, b.bottom - b.top)
    if self.backdrop then
        Theme.drawCover(self.backdrop, b.left, b.top, b.right - b.left, b.bottom - b.top, 0.5, 0.5, 1)
    end
    love.graphics.setColor(0.04, 0.03, 0.02, 0.62)
    love.graphics.rectangle("fill", b.left, b.top, b.right - b.left, b.bottom - b.top)

    self:drawChampion()
    self:drawCarry()
    self:drawBoss()
    self:drawAdds()
    self:drawTelegraph()
    self:drawMenu()
    self:drawLog()
    self:drawPopups()
    if self.mode == "pause" then self:drawPause() end
    if self.mode == "over" then self:drawOver() end

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

function BossFightState:drawChampion()
    local f, c = self.fight, self.fight.champ
    local p = CHAMP
    Theme.glass(p.x, p.y, p.w, p.h, 18)
    local px, py, pw, ph = p.x + 16, p.y + 16, 150, 112
    if self.portrait then
        Theme.withMask(function() love.graphics.rectangle("fill", px, py, pw, ph, 12, 12) end, function()
            Theme.drawCover(self.portrait, px, py, pw, ph, 0.5, 0.3, 1)
        end)
    end
    if self.flash.champ > 0 then
        love.graphics.setColor(0.9, 0.2, 0.15, self.flash.champ * 1.6)
        love.graphics.rectangle("fill", px, py, pw, ph, 12, 12)
    end
    Theme.outline(px, py, pw, ph, 12, { 0.94, 0.82, 0.48, 0.55 }, 1.5)

    local hero = f:heroDef()
    local tx = px + pw + 18
    local tw = p.x + p.w - 16 - tx
    Theme.setColor(Theme.colors.textBright)
    Theme.print(hero.name, tx, p.y + 14, Theme.font("caps", 22), "left")
    Theme.setColor(Theme.factionColors[f.faction] or Theme.colors.textMuted)
    Theme.printTracked(("Level " .. f.level .. " · " .. (hero.role or "")):upper(), tx, p.y + 44,
        Theme.font("caps", 10), 2, "left")

    local font = Theme.font("body", 14)
    local function row(label, value, y, frac, color)
        Theme.setColor(Theme.colors.textMuted)
        Theme.print(label, tx, y, font, "left")
        Theme.setColor(Theme.colors.text)
        Theme.print(value, tx + tw, y, font, "right")
        bar(tx, y + 20, tw, 10, frac, color)
    end
    row("Health", c.hp .. " / " .. c.maxHp, p.y + 64, c.hp / c.maxHp, Theme.hex("#C8433A"))
    local shieldMax = math.max(c.shield, f.lives * BossFight.SHIELD_PER_LIFE, 1)
    row("Shield", tostring(c.shield), p.y + 98, c.shield / shieldMax, Theme.hex("#5DA6D8"))
    -- Speed against the boss's: the faster side acts first (Guard and items always do)
    local sp, bsp = f:speed(), f:bossSpeed()
    row("Speed", string.format("%.2f", sp) .. (sp >= bsp and " · moves first" or " · moves second"), p.y + 132,
        sp / math.max(sp, bsp, 0.01), Theme.colors.gold)

    -- status chips under the portrait
    local cx, cy = px, p.y + p.h - 34
    if c.guard then cx = cx + chip("GUARD UP", cx, cy, Theme.colors.goldPale) + 6 end
    if c.burn then cx = cx + chip("BURNING " .. c.burn.turns .. "T", cx, cy, Theme.hex("#FFB36B")) + 6 end
    for _, buff in pairs(c.buffs) do
        cx = cx + chip(("x" .. string.format("%.2g", buff.mult or 1) .. " " .. buff.turns .. "T"), cx, cy, Theme.colors.success) + 6
    end
end

function BossFightState:drawCarry()
    local f = self.fight
    local p = CARRY
    Theme.glass(p.x, p.y, p.w, p.h, 16)
    Theme.setColor(Theme.colors.goldLight)
    Theme.printTracked("FROM THE BATTLE", p.x + 18, p.y + 14, Theme.font("caps", 11), 2, "left")
    local font = Theme.font("body", 15)
    Theme.setColor(Theme.colors.text)
    local towers = #f.towers
    local lives = f.lives .. (f.lives == 1 and " life left: " or " lives left: ") .. (f.lives * BossFight.SHIELD_PER_LIFE) .. " shield"
    Theme.print(lives, p.x + 18, p.y + 36, font, "left")
    local volley = towers == 0 and "No towers standing: no volley"
        or (towers .. (towers == 1 and " tower" or " towers") .. ": volley about " .. math.floor(f:volley() + 0.5) .. " a turn")
    Theme.print(volley, p.x + 18, p.y + 60, font, "left")
end

function BossFightState:drawBoss()
    local f, bs = self.fight, self.fight.boss
    local p = BOSSBAR
    Theme.glass(p.x, p.y, p.w, p.h, 18)
    Theme.setColor(Theme.colors.textBright)
    Theme.print(self.def.name, p.x + 18, p.y + 12, Theme.font("caps", 24), "left")
    local phases = #self.def.phases
    Theme.setColor(Theme.colors.goldLight)
    Theme.printTracked(("Phase " .. bs.phase .. " of " .. phases .. " · round " .. f.round):upper(),
        p.x + p.w - 18, p.y + 20, Theme.font("caps", 11), 2, "right")
    bar(p.x + 18, p.y + 48, p.w - 36, 14, bs.hp / bs.maxHp, Theme.hex("#B0362C"))
    -- phase marks on the bar
    for i = 2, phases do
        local mx = p.x + 18 + (p.w - 36) * self.def.phases[i].below
        love.graphics.setColor(0.96, 0.87, 0.6, 0.85)
        love.graphics.rectangle("fill", mx - 1, p.y + 45, 2, 20)
    end
    Theme.setColor(Theme.colors.text)
    Theme.print(bs.hp .. " / " .. bs.maxHp, p.x + p.w - 18, p.y + 68, Theme.font("body", 13), "right")
    local cx, cy = p.x + 18, p.y + 72
    local blue = Theme.hex("#9ED8FF")
    local ph = f:phaseDef()
    if f:wallUp() then cx = cx + chip("SHIELD WALL", cx, cy, Theme.colors.goldPale) + 6
    elseif ph.wall and (bs.wallDown or 0) > 0 then
        cx = cx + chip("WALL BROKEN " .. bs.wallDown .. "T", cx, cy, Theme.colors.success) + 6
    end
    if ph.chip then cx = cx + chip(ph.chip, cx, cy, Theme.hex("#FF8A6B")) + 6 end
    if bs.skip then cx = cx + chip("LOSES NEXT TURN", cx, cy, blue) + 6 end
    if bs.immune > 0 then cx = cx + chip("SHRUGS OFF STUNS " .. bs.immune .. "T", cx, cy, Theme.colors.textMuted) + 6 end
    if bs.hex then cx = cx + chip("HEXED " .. bs.hex.turns .. "T", cx, cy, Theme.hex("#D9A6FF")) + 6 end
    if bs.burn then cx = cx + chip("BURNING " .. bs.burn.turns .. "T", cx, cy, Theme.hex("#FFB36B")) + 6 end
    if bs.slow then cx = cx + chip("SLOWED " .. bs.slow.turns .. "T", cx, cy, blue) + 6 end

    -- the boss itself
    local img = self.bossImg
    if img then
        local r = BOSSIMG
        local s = math.min(r.w / img:getWidth(), r.h / img:getHeight())
        local w, h = img:getWidth() * s, img:getHeight() * s
        local bob = Theme.reduceMotion() and 0 or math.sin(self.t * 1.6) * 3
        local x, y = r.x + (r.w - w) / 2, r.y + r.h - h + bob
        love.graphics.setColor(0, 0, 0, 0.35)
        love.graphics.ellipse("fill", r.x + r.w / 2, r.y + r.h - 4, w * 0.42, 14)
        if bs.hp <= 0 then love.graphics.setColor(1, 1, 1, 0.35)
        elseif self.flash.boss > 0 then love.graphics.setColor(1, 0.55, 0.5, 1)
        else love.graphics.setColor(1, 1, 1, 1) end
        love.graphics.draw(img, x, y, 0, s, s)
    end
end

function BossFightState:drawAdds()
    for i, a in ipairs(self.fight.adds) do
        if a.hp > 0 then
            local r = self:addRect(i)
            local art = self.addArt[a.id] or {}
            local img = art.img
            if img then
                local iw, ih = img:getWidth(), img:getHeight()
                if art.size then iw, ih = art.size[1], art.size[2] end
                local s = math.min(r.w / iw, r.h / ih)
                local w, h = iw * s, ih * s
                love.graphics.setColor(0, 0, 0, 0.3)
                love.graphics.ellipse("fill", r.x + r.w / 2, r.y + r.h - 4, w * 0.32, 6)
                if (self.flash.adds[i] or 0) > 0 then love.graphics.setColor(1, 0.55, 0.5, 1)
                else love.graphics.setColor(1, 1, 1, 1) end
                if art.quad then
                    love.graphics.draw(img, art.quad, r.x + (r.w - w) / 2, r.y + r.h - h, 0, s, s)
                else
                    love.graphics.draw(img, r.x + (r.w - w) / 2, r.y + r.h - h, 0, s, s)
                end
            end
            bar(r.x, r.y + r.h + 6, r.w, 7, a.hp / a.maxHp, Theme.hex("#B0362C"))
            Theme.setColor(Theme.colors.textMuted)
            Theme.print(a.hp .. "", r.x + r.w / 2, r.y + r.h + 15, Theme.font("body", 12), "center")
        end
    end
end

-- What the boss does next; a big move gets the warning banner
function BossFightState:drawTelegraph()
    local f = self.fight
    if f.result then return end
    local id = f:nextMove()
    local move = self.def.moves[id or ""]
    local x, y, w = 690, 420, 210
    if move then
        local pulse = Theme.reduceMotion() and 1 or (0.75 + 0.25 * math.sin(self.t * 6))
        local bw, bh = 520, 46
        local bx, by = (Theme.DESIGN_W - bw) / 2 - 40, 340
        Theme.solid(bx, by, bw, bh, 23, { 0.45, 0.08, 0.06, 0.88 })
        Theme.outline(bx, by, bw, bh, 23, { 1, 0.5, 0.4, pulse }, 2)
        Theme.setColor(Theme.colors.textBright)
        local text = (move.name .. " next turn · Guard halves it"):upper()
        local font = Theme.font("capsSemi", 15)
        Theme.printTracked(text, bx + bw / 2, by + (bh - font:getHeight()) / 2, font, 2, "center")
        return
    end
    -- other moves are picked in secret (turn rules A)
    local label = f.boss.skip and "Next: loses its turn"
        or ("Speed " .. string.format("%.2f", f:bossSpeed()) .. (f.boss.slow and " (slowed)" or ""))
    Theme.solid(x, y, w, 34, 17, { 0, 0, 0, 0.45 })
    Theme.setColor(Theme.colors.textMuted)
    Theme.print(label, x + 16, y + 8, Theme.font("body", 15), "left")
end

local function optionSub(o)
    if not o.ok then return o.reason or "" end
    if o.kind == "ability" then
        return "cooldown " .. o.cooldown .. (o.cooldown == 1 and " turn" or " turns")
    end
    return o.text or ""
end

function BossFightState:drawMenu()
    local p = MENU
    Theme.glass(p.x, p.y, p.w, p.h, 18)
    local mx, my = Theme.toDesign(love.mouse.getPosition())
    local busy = self.mode == "pause" or self.mode == "over"
    local menuItems = busy and (self.lastMenu or {}) or self.items
    if not busy then self.lastMenu = self.items end
    for _, it in ipairs(menuItems or {}) do
        local hover = not busy and Theme.hit(it, mx, my)
        local label, sub, key
        if it.opt then
            label, sub, key = it.opt.label, optionSub(it.opt), it.opt.key
            if it.opt.kind == "attack" then key = "A" elseif it.opt.kind == "item" then key = "I" elseif it.opt.kind == "guard" then key = "G" end
        elseif it.tgt then
            label, sub = it.tgt.name, it.tgt.hp .. " / " .. it.tgt.maxHp
        elseif it.item then
            label, sub = it.item.name .. " (" .. it.item.stock .. ")", it.item.ok and it.item.text or (it.item.reason or "")
        elseif it.back then
            label, sub, key = "Back", "", "ESC"
        else
            label, sub = it.label or "", ""
        end
        if it.disabled then
            Theme.solid(it.x, it.y, it.width, it.height, 12, { 0, 0, 0, 0.35 })
            Theme.outline(it.x, it.y, it.width, it.height, 12, { 0.94, 0.82, 0.48, 0.18 }, 1)
        else
            Theme.solid(it.x, it.y, it.width, it.height, 12, hover and { 0.83, 0.67, 0.31, 0.28 } or { 0.83, 0.67, 0.31, 0.12 })
            Theme.outline(it.x, it.y, it.width, it.height, 12, { 0.94, 0.82, 0.48, hover and 0.85 or 0.5 }, 1.2)
        end
        local lf = Theme.font("capsSemi", 14)
        Theme.setColor(it.disabled and Theme.colors.textMuted or Theme.colors.textBright)
        local ty = it.y + 12
        local text = Theme.ellipsize(label:upper(), lf, it.width - (key and 52 or 24))
        Theme.printTracked(text, it.x + 12, ty, lf, 1, "left")
        if key then
            Theme.keycap(key, it.x + it.width - 12 - Theme.keycapWidth(key, { size = 11 }), it.y + 10, { size = 11 })
        end
        Theme.setColor(it.disabled and Theme.colors.danger or Theme.colors.textMuted, it.disabled and 0.8 or 1)
        Theme.print(Theme.ellipsize(sub, Theme.font("body", 13), it.width - 24), it.x + 12, it.y + 36, Theme.font("body", 13), "left")
    end
    if not busy then self.focus:draw() end

    -- the focused choice in full
    local cur = (not busy) and self.focus:current()
    local line
    if self.mode == "target" then line = "Pick a foe for the strike"
    elseif self.mode == "item" then line = "Pick a supply from the satchel"
    elseif cur and cur.opt then line = cur.opt.label .. ": " .. (cur.opt.text or "") end
    if line then
        Theme.setColor(Theme.colors.text)
        Theme.print(Theme.ellipsize(line, Theme.font("body", 15), p.w - 32), p.x + 16, p.y + p.h - 30, Theme.font("body", 15), "left")
    end
end

function BossFightState:drawLog()
    local p = LOG
    Theme.glass(p.x, p.y, p.w, p.h, 18)
    Theme.setColor(Theme.colors.goldLight)
    Theme.printTracked("THE FIGHT", p.x + 18, p.y + 14, Theme.font("caps", 11), 2, "left")
    local font = Theme.font("body", 15)
    local first = math.max(1, #self.log - LOG_LINES + 1)
    local y = p.y + 38
    for i = first, #self.log do
        local l = self.log[i]
        local c = KIND_COLOR[l.kind] or Theme.colors.text
        local fade = math.min(1, 0.55 + l.age * 2)
        Theme.setColor(c, (i == #self.log) and fade or 0.85)
        Theme.print(Theme.ellipsize(l.text, font, p.w - 36), p.x + 18, y, font, "left")
        y = y + 24
    end
end

function BossFightState:drawPopups()
    local font = Theme.font("capsSemi", 22)
    for _, pop in ipairs(self.popups) do
        if pop.age >= 0 then
            local a = math.max(0, 1 - pop.age / 1.1)
            local rise = Theme.reduceMotion() and 0 or pop.age * 40
            Theme.printShadowed(pop.text, pop.x, pop.y - rise, font, { pop.color[1], pop.color[2], pop.color[3], a }, "center")
        end
    end
end

function BossFightState:drawCard(eyebrow, title, body, h)
    local sw, sh = Theme.DESIGN_W, Theme.DESIGN_H
    local b = Theme.designBounds()
    love.graphics.setColor(0.055, 0.04, 0.025, 0.72)
    love.graphics.rectangle("fill", b.left, b.top, b.right - b.left, b.bottom - b.top)
    local W = 560
    local x, y = (sw - W) / 2, 170
    Theme.shadow(x, y, W, h, 26, { alpha = 0.6, spread = 24, offsetY = 16 })
    Theme.parchment(x, y, W, h, 26)
    local cx = sw / 2
    Theme.setColor(Theme.colors.inkMuted)
    Theme.printTracked(eyebrow:upper(), cx, y + 36, Theme.font("caps", 11), 3, "center")
    Theme.setColor(Theme.colors.ink)
    Theme.print(title, cx, y + 54, Theme.font("caps", 28), "center")
    Theme.divider(cx, y + 104, 90, Theme.colors.goldDeep)
    local font = Theme.font("body", 17)
    local ty = y + 120
    Theme.setColor(Theme.colors.ink)
    for _, line in ipairs(Theme.wrap(body or "", font, W - 90)) do
        Theme.print(line, cx, ty, font, "center")
        ty = ty + 24
    end
    local _ = sh
end

function BossFightState:drawButtons()
    local mx, my = Theme.toDesign(love.mouse.getPosition())
    for i, it in ipairs(self.items) do
        if i == 1 then
            Theme.giltButton(it, it.label, { hover = Theme.hit(it, mx, my), size = 14 })
        else
            Theme.ghostButton(it, it.label, { hover = Theme.hit(it, mx, my), onLight = true, size = 14 })
        end
    end
    self.focus:draw(true)
end

function BossFightState:drawPause()
    self:drawCard("Boss fight · round " .. self.fight.round, "Paused",
        "The fight saves after every turn.", 344)
    self:drawButtons()
end

function BossFightState:drawOver()
    local f = self.fight
    if f.result == "win" then
        local r = self.def.reward or {}
        self:drawCard("Victory · round " .. f.round, self.def.name .. " falls",
            "The battle's victory is yours, with " .. (r.crowns or 0) .. " crowns and " .. (r.xp or 0)
            .. " experience from the fight on top.", 320)
    else
        self:drawCard("Defeat · round " .. f.round, f:heroDef().name .. " falls",
            "The battle stays saved at the boss: fight again now, or later from Continue. Supplies used in this fight stay spent.", 320)
    end
    self:drawButtons()
end

------------------------------------------------------------------------
-- Input

local SHORTCUT = { a = "attack", q = "ability1", w = "ability2", e = "ability3", i = "item", g = "guard" }

function BossFightState:keypressed(key)
    if self.mode == "over" then
        self.focus:keypressed(key)
        return
    end
    if self.mode == "pause" then
        if key == "escape" then self:pauseChoice("resume"); return end
        self.focus:keypressed(key)
        return
    end
    if key == "escape" then
        if self.mode == "target" or self.mode == "item" then
            Sfx.play("back")
            self:setMode("menu")
        else
            Sfx.play("select")
            self.resumeMode = self.mode
            self:setMode("pause", "resume")
        end
        return
    end
    if self.mode == "menu" and SHORTCUT[key] then
        for _, it in ipairs(self.items) do
            if it.id == SHORTCUT[key] then
                self.focus:setById(it.id)
                self:choose(it.opt)
                return
            end
        end
    end
    self.focus:keypressed(key)
end

function BossFightState:mousemoved(x, y)
    local mx, my = Theme.toDesign(x, y)
    for _, it in ipairs(self.items or {}) do
        if Theme.hit(it, mx, my) and not it.disabled then self.focus:hover(it.id) end
    end
end

function BossFightState:mousepressed(x, y, button)
    if button ~= 1 then return end
    local mx, my = Theme.toDesign(x, y)
    for _, it in ipairs(self.items) do
        if Theme.hit(it, mx, my) then
            if it.opt and it.disabled then
                Sfx.play("error")
            elseif not it.disabled then
                it.activate()
            end
            return
        end
    end
end

function BossFightState:focusLost()
    if self.mode == "menu" or self.mode == "target" or self.mode == "item" then
        self.resumeMode = self.mode
        self:setMode("pause", "resume")
    end
end

return BossFightState
