-- The boss fight screen (docs/DESIGN.md section 6). The rules live in
-- systems/boss_fight.lua; this file draws the fight and takes the player's
-- choices.
--
--   Gamestate.switch(BossFightState.new(game, carry, snapshot))
--     game      the GameState whose last wave just fell (kept as it was)
--     carry     what the fight starts from (GameState:bossCarry)
--     snapshot  optional: a fight in progress (systems/battle_save.lua)
--
-- The party (owner, 2026-12-17): before the first round the player picks
-- the partner (systems/party.lua: the default is marked) and one standing
-- tower, or none. The picks stay in the carry, so Fight Again and Continue
-- keep them. Each round the player gives every living member a command in
-- party order; a partner or the tower can be put on Auto (it acts on its
-- own until its card is clicked, or 2 or 3 is pressed). With the lead down,
-- Auto is ignored: the player commands who stands.
--
-- The fight saves itself after every round: Continue comes back here. A win
-- switches back to the battle and calls game:gameOver(true, boss), which
-- shows the results scroll. A loss offers Fight again (a fresh fight from
-- the same carry-over) or Hub (the save stays, so Continue starts a fresh
-- fight). Supplies used here are spent from the satchel as they are used.
--
-- Keys: arrows/Tab and Enter pick from the menu; Q, W, E use the
-- abilities, A attacks, I opens the satchel, G guards, V fires the Volley;
-- Esc goes back to the previous member, or pauses.

local Gamestate = require 'libs.hump.gamestate'
local Theme = require 'systems.theme'
local Focus = require 'systems.focus'
local Sfx = require 'systems.sfx'
local BossFight = require 'systems.boss_fight'
local Party = require 'systems.party'
local Heroes = require 'data.heroes'
local Bosses = require 'data.bosses'
local Levels = require 'data.levels'

local BossFightState = {}
BossFightState.__index = BossFightState
BossFightState.music = "boss_home"
local FALL_CUE = 1.2 -- seconds from the boss's fall to its own last sound (fallCue)

local LOG_LINES = 7
local KIND_COLOR = {
    hurt = Theme.colors.text,
    fall = Theme.colors.goldLight,
    struck = Theme.colors.danger,
    down = Theme.colors.danger,
    warn = Theme.hex("#FF7A66"),
    phase = Theme.colors.goldLight,
    heal = Theme.colors.success,
    guard = Theme.colors.goldPale,
    extra = Theme.colors.goldPale,
    limit = Theme.colors.goldLight,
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
    self.mode = "menu"       -- setup | menu | target | item | pause | over
    if snapshot then
        self.fight = BossFight.restore(snapshot)
    else
        self:newFight()
        -- the party is picked before the first round
        if carry.towerPick == nil then
            self.mode = "setup"
            self.setupStep = #Party.candidates(carry.hero) > 0 and "partner" or "tower"
        end
    end
    self.def = Bosses.byId[self.fight.bossId]
    self.music = self.def.music or BossFightState.music
    -- the console RPG layout (states/boss_fight_jrpg.lua), boss by boss
    self.jrpg = self.def.style == "jrpg"
    if self.jrpg then self:jVeilUpdate(0) end
    self.level = Levels.get(game and game.levelId or self.def.level)
    self.focus = Focus.new()
    self.log = {}
    self.popups = {}
    self.flash = { boss = 0, members = {}, adds = {} }
    self.t = 0
    self:startRound()
    if snapshot then
        self:addLog({ { text = "The fight resumes: round " .. self.fight.round, kind = "info" } })
    else
        self:addLog({ { text = self.def.name .. " rises over " .. (self.level and self.level.name or "the field"), kind = "warn" } })
        if self.mode ~= "setup" then self:beginDialog() end
    end
    return self
end

-- A fight from the carry, with this attempt's seed
function BossFightState:buildFight()
    local c = self.carry
    local pick = c.towerPick
    self.fight = BossFight.new({
        boss = c.boss, hero = c.hero, level = c.level, spent = c.spent or {},
        partner = c.partner and Party.spec(c.partner) or nil,
        lives = c.lives, towers = c.towers, towerPick = (pick and pick > 0) and pick or nil,
        faction = c.faction, supplies = supplies(), seed = (c.seed or 1) + math.max(1, self.attempt) - 1,
    })
    self:loadArt()
end

function BossFightState:newFight()
    self.attempt = self.attempt + 1
    self:buildFight()
end

-- Portraits: a champion's painting, a tower's sprite
function BossFightState:loadArt()
    self.portraits = {}
    for i, m in ipairs(self.fight.party) do
        if m.kind == "hero" then
            self.portraits[i] = Theme.image(require('data.faction_art').portrait(m.heroId))
        else
            self.portraits[i] = Theme.image(m.sprite)
        end
    end
end

function BossFightState:enter()
    local ok, Plate = pcall(require, 'systems.plate')
    if ok and self.level then
        local okImg, img = pcall(Plate.get, self.level.id)
        if okImg then self.backdrop = img end
    end
    self.scene = self.def.scene and Theme.image(self.def.scene) or nil
    self.bossImg = Theme.image(self.def.image)
    -- each kind of add: a walk sheet (tools/artcut), drawn by its
    -- front-facing standing frame
    self.addArt = {}
    for id, add in pairs(self.def.adds or {}) do
        local art = { img = Theme.image(add.sprite) }
        local metaPath = add.sprite:gsub("%.png$", ".lua")
        if art.img and love.filesystem.getInfo(metaPath) then
            local ok2, meta = pcall(function() return love.filesystem.load(metaPath)() end)
            if ok2 and type(meta) == "table" and meta.frameW then
                local iw, ih = art.img:getDimensions()
                art.quad = love.graphics.newQuad(math.min(1, (meta.cols or 1) - 1) * meta.frameW, 0, meta.frameW, meta.frameH, iw, ih)
                art.size = { meta.frameW, meta.frameH }
            end
        end
        self.addArt[id] = art
    end
    self:loadArt()
    self:layout()
    if self.mode == "setup" then self:focusSetup() end
    if self.fight.result then self:finish() end
    self:save()
end

------------------------------------------------------------------------
-- Layout

local MENU = { x = 40, y = 474, w = 620, h = 222 }
local LOG = { x = 690, y = 474, w = 550, h = 222 }
local PARTY = { x = 40, y = 24, w = 620, h = 300 }
local ROW_H, ROW_GAP = 76, 4
local BOSSBAR = { x = 690, y = 24, w = 550, h = 104 }
local BOSSIMG = { x = 920, y = 132, w = 320, h = 330 }
local COLS, CELL_W, CELL_H, CELL_GAP = 4, 139, 64, 10
local CELLS = 8
BossFightState.CELL_W = CELL_W

-- Member i's row on the party panel (the status window's row in the JRPG
-- layout)
function BossFightState:memberRect(i)
    if self.jrpg then
        local S = BossFightState.JRPG.STATUS
        return { x = S.x + 10, y = S.y + 10 + (i - 1) * 36, w = S.w - 20, h = 32 }
    end
    return { x = PARTY.x + 8, y = PARTY.y + 10 + (i - 1) * (ROW_H + ROW_GAP), w = PARTY.w - 16, h = ROW_H }
end

-- Menu slot i: x, y, width, height (the JRPG layout lists them down its
-- command window, states/boss_fight_jrpg.lua)
local function gridCell(i)
    local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
    return MENU.x + 16 + col * (CELL_W + CELL_GAP), MENU.y + 16 + row * (CELL_H + CELL_GAP), CELL_W, CELL_H
end
BossFightState.gridCell = gridCell

function BossFightState:cell(i)
    if self.jrpg then return self:jCell(i) end
    return gridCell(i)
end

-- Standing towers grouped by kind, rank and damage, strongest first; the
-- menu shows the first CELLS - 1 (mine)
function BossFightState:towerGroups()
    local groups, byKey = {}, {}
    for i, t in ipairs(self.carry.towers or {}) do
        local key = (t.name or "Tower") .. "|" .. (t.rank or 1) .. "|" .. math.floor((t.dps or 0) + 0.5)
        local g = byKey[key]
        if g then
            g.count = g.count + 1
        else
            g = { index = i, t = t, count = 1 }
            byKey[key] = g
            groups[#groups + 1] = g
        end
    end
    table.sort(groups, function(a, b)
        local va, vb = (a.t.dps or 0) * (a.t.rank or 1), (b.t.dps or 0) * (b.t.rank or 1)
        if va ~= vb then return va > vb end
        return a.index < b.index
    end)
    while #groups > CELLS - 1 do table.remove(groups) end
    return groups
end

-- The current member's menu: its options, Auto for a partner or the tower
function BossFightState:menuOptions()
    local f, i = self.fight, self.actor or 1
    local opts = f:options(i)
    if i > 1 then
        opts[#opts + 1] = { id = "auto", kind = "auto", label = "Auto", ok = true,
            text = "acts on its own from now on; click its card to command it again" }
    end
    return opts
end

-- Supplies another member already took this round
function BossFightState:pickedSupply(id)
    local n = 0
    for _, a in pairs(self.choices or {}) do
        if a and a.kind == "item" and a.id == id then n = n + 1 end
    end
    return n
end

function BossFightState:layout()
    local f = self.fight
    local items = {}
    local cell = function(i) return self:cell(i) end
    local function back(activate)
        -- jrpg: Back follows the list instead of sitting in the last slot
        local x, y, CELL_W, CELL_H = cell(self.jrpg and math.min(#items + 1, CELLS) or CELLS)
        items[#items + 1] = { id = "back", x = x, y = y, width = CELL_W, height = CELL_H, back = true, activate = activate }
    end
    if self.mode == "setup" then
        if self.setupStep == "partner" then
            local def = Party.default(self.carry.hero)
            for k, id in ipairs(Party.candidates(self.carry.hero)) do
                if k < CELLS then
                    local h = Heroes.get(id)
                    local spec = Party.spec(id)
                    local x, y, CELL_W, CELL_H = cell(k)
                    items[#items + 1] = { id = "p:" .. id, x = x, y = y, width = CELL_W, height = CELL_H,
                        label = h.name, sub = "Level " .. spec.level .. (id == def and " · default" or ""),
                        text = h.name .. ", " .. (h.role or h.class) .. ", level " .. spec.level
                            .. (id == def and ": the default partner for " .. Heroes.get(self.carry.hero).name or ""),
                        activate = function() self:pickPartner(id) end }
                end
            end
        else
            for k, g in ipairs(self:towerGroups()) do
                local t = g.t
                local x, y, CELL_W, CELL_H = cell(k)
                local hp = BossFight.TOWER_HP_BASE + BossFight.TOWER_HP_RANK * (t.rank or 1)
                items[#items + 1] = { id = "t:" .. g.index, x = x, y = y, width = CELL_W, height = CELL_H,
                    label = (t.name or "Tower") .. (g.count > 1 and (" x" .. g.count) or ""),
                    sub = "Rank " .. (t.rank or 1) .. " · " .. math.floor((t.dps or 0) + 0.5) .. " a second",
                    text = (t.name or "Tower") .. ", rank " .. (t.rank or 1) .. ": " .. math.floor((t.dps or 0) + 0.5)
                        .. " " .. (t.kind or "magic") .. " damage a second, " .. hp .. " health in the fight"
                        .. (BossFight.SPECIALS[t.type or ""] and ("; special: " .. BossFight.SPECIALS[t.type].name) or ""),
                    activate = function() self:pickTower(g.index) end }
            end
            local x, y, CELL_W, CELL_H = cell(#items + 1)
            items[#items + 1] = { id = "none", x = x, y = y, width = CELL_W, height = CELL_H,
                label = "No tower", sub = "all fill the Volley",
                text = "No tower in the party: every standing tower fills the Volley gauge",
                activate = function() self:pickTower(0) end }
            if #Party.candidates(self.carry.hero) > 0 then
                back(function() self.setupStep = "partner"; self:layout(); self:focusSetup() end)
            end
        end
    elseif self.mode == "menu" then
        for k, o in ipairs(self:menuOptions()) do
            local x, y, CELL_W, CELL_H = cell(k)
            items[#items + 1] = { id = o.id, x = x, y = y, width = CELL_W, height = CELL_H, opt = o,
                disabled = not o.ok, activate = function() self:choose(o) end }
        end
        if self:prevActor(self.actor) then back(function() self:back() end) end
    elseif self.mode == "target" then
        for k, t in ipairs(f:targets()) do
            if k < CELLS then
                local x, y, CELL_W, CELL_H = cell(k)
                items[#items + 1] = { id = "t" .. t.index, x = x, y = y, width = CELL_W, height = CELL_H, tgt = t,
                    activate = function() self:play(self.pending, t.index) end }
            end
        end
        back(function() self:setMode("menu") end)
    elseif self.mode == "item" then
        for k, it in ipairs(f:items()) do
            local x, y, CELL_W, CELL_H = cell(k)
            local entry = { id = it.id, name = it.name, stock = it.stock - self:pickedSupply(it.id),
                ok = it.ok, reason = it.reason, text = it.text }
            if entry.ok and entry.stock <= 0 then
                entry.ok, entry.reason = false, "another member uses the last one"
            end
            items[#items + 1] = { id = it.id, x = x, y = y, width = CELL_W, height = CELL_H, item = entry,
                disabled = not entry.ok, activate = function() self:play({ kind = "item", id = it.id }) end }
        end
        back(function() self:setMode("menu") end)
    elseif self.mode == "pause" then
        local cx = Theme.DESIGN_W / 2
        local labels = { { "resume", "Resume" }, { "quit", "Save and Quit" }, { "abandon", "Abandon" } }
        for k, l in ipairs(labels) do
            items[#items + 1] = { id = l[1], label = l[2], x = cx - 130, y = 322 + (k - 1) * 60, width = 260, height = 50,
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
-- Picking the party

function BossFightState:focusSetup()
    if self.setupStep == "partner" then
        self.focus:setById("p:" .. tostring(self.carry.partner))
    else
        local first = self.items[1]
        if first then self.focus:setById(first.id) end
    end
end

function BossFightState:pickPartner(id)
    Sfx.play("select")
    self.carry.partner = id
    pcall(Party.remember, self.carry.hero, id)
    self:buildFight()
    self.setupStep = "tower"
    self:layout()
    self:focusSetup()
end

-- index into carry.towers, or 0 for no tower: the fight begins
function BossFightState:pickTower(index)
    Sfx.play("select")
    self.carry.towerPick = index
    self:buildFight()
    local names = {}
    for _, m in ipairs(self.fight.party) do names[#names + 1] = m.name end
    local text = #names == 1 and (names[1] .. " fights alone")
        or (table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names] .. " stand together")
    self:addLog({ { text = text, kind = "guard" } })
    self:startRound()
    self:setMode("menu", "attack")
    self:beginDialog()
    self:save()
end

-- The defaults, as if the player pressed Enter twice (tests)
function BossFightState:pickDefaults()
    if self.mode ~= "setup" then return end
    if self.setupStep == "partner" then self:pickPartner(Party.pick(self.carry.hero)) end
    local g = self:towerGroups()[1]
    self:pickTower(g and g.index or 0)
end

------------------------------------------------------------------------
-- Commands: one per living member, then the round plays

function BossFightState:isAuto(i)
    for _, s in ipairs(self.carry.auto or {}) do if s == i then return true end end
    return false
end

function BossFightState:setAuto(i, on)
    local list = {}
    for _, s in ipairs(self.carry.auto or {}) do if s ~= i then list[#list + 1] = s end end
    if on then list[#list + 1] = i end
    self.carry.auto = list
end

-- The player commands member i: it stands and is not on Auto (Auto holds
-- only while the lead stands)
function BossFightState:commands(i)
    local f = self.fight
    return f:alive(i) and (i == 1 or not f:alive(1) or not self:isAuto(i))
end

function BossFightState:nextActor(after)
    for i = (after or 0) + 1, #self.fight.party do
        if self:commands(i) then return i end
    end
    return nil
end

function BossFightState:prevActor(before)
    for i = (before or 1) - 1, 1, -1 do
        if self:commands(i) then return i end
    end
    return nil
end

function BossFightState:startRound()
    self.choices = {}
    self.actor = self:nextActor(0) or 1
end

function BossFightState:back()
    local j = self:prevActor(self.actor)
    if not j then return end
    Sfx.play("back")
    self.choices[j] = nil
    self.actor = j
    self:setMode("menu", "attack")
end

function BossFightState:choose(o)
    if not o.ok then
        Sfx.play("error")
        return
    end
    Sfx.play("select")
    if o.kind == "auto" then
        self:setAuto(self.actor, true)
        self:commit(nil)
        return
    end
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

-- The current member's command
function BossFightState:play(action, target)
    local f = self.fight
    if f.result then return end
    action.target = target
    local ok, why = f:allowed(action, self.actor)
    if not ok then
        Sfx.play("error")
        self:addLog({ { text = why or "cannot do that", kind = "refused" } })
        return
    end
    self:commit(action)
end

-- Record the current member's command (nil: on its own) and move to the
-- next member, or play the round
function BossFightState:commit(action)
    self.choices[self.actor] = action
    self.pending = nil
    local nxt = self:nextActor(self.actor)
    if nxt then
        self.actor = nxt
        self:setMode("menu", "attack")
        return
    end
    self:playRound(self.choices)
end

-- Plays a round: actions per member ({ [i] = action }, or one action for
-- the lead); members without one act on their own
function BossFightState:playRound(actions)
    local f = self.fight
    if f.result then return end
    local before = {}
    for k, v in pairs(f.supplies) do before[k] = v end
    local shown = { members = {}, boss = f.boss.hp, shield = f.shield, thralls = f.thralls }
    for i, m in ipairs(f.party) do shown.members[i] = m.hp end
    local events, ok = f:act(actions)
    if ok == false then
        Sfx.play("error")
        self:addLog(events)
        self:startRound()
        self:setMode("menu", "attack")
        return
    end
    events = self:withDialog(events)
    -- supplies used come out of the satchel
    local okT, Treasury = pcall(require, 'systems.treasury')
    if okT then
        for k, v in pairs(before) do
            for _ = 1, v - (f.supplies[k] or 0) do Treasury.useSupply(k) end
        end
    end
    local lead = actions and (actions.kind and actions or actions[1])
    local kind = lead and lead.kind or "attack"
    -- blows sound as they land (react); before 2026-12-25 the order did
    local blow = (kind == "attack" or kind == "limit") and require('systems.prefs').get("vintageSound")
    Sfx.play(kind == "ability" and "cast" or blow and "shot_heavy" or "click")
    self:addLog(events)
    if self.jrpg then self:jStartPlayback(events, shown) else self:react(events) end
    self:startRound()
    self.mode = "menu"
    self:layout()
    self.focus:setById("attack")
    if f.result then self:finish() end
    self:save()
end

function BossFightState:addLog(events)
    for _, e in ipairs(events) do
        self.log[#self.log + 1] = { text = e.text, kind = e.kind, age = 0 }
    end
    while #self.log > 40 do table.remove(self.log, 1) end
end

-- The sounds of what just happened, each once: one blow of the party on the
-- boss and one of the boss on the party, however many numbers they show. A
-- move with a sound of its own lands with that one.
function BossFightState:sounds(events)
    local heard, lands, volley = {}, false, false
    local function play(cue, loud)
        if cue and not heard[cue] then heard[cue] = true; Sfx.play(cue, loud) end
    end
    for _, e in ipairs(events) do
        lands, volley = lands or e.lands, volley or e.kind == "limit"
    end
    for _, e in ipairs(events) do
        if e.kind == "hurt" and e.amount and e.act and (e.target or 0) == 0 then
            if not volley then play("party_hit") end
        elseif e.kind == "struck" then
            if e.actor == "boss" and not e.add and not lands then play("boss_hit") end
        elseif e.kind == "limit" then play("limit_break")
        elseif e.kind == "heal" and e.amount and not e.boss then play("heal")
        elseif e.kind == "guard" and not e.thrall then play("guard")
        elseif e.kind == "down" then
            local m = self.fight.party[e.member or 1]
            if m and m.kind == "hero" then play("hero_fall") end
        elseif e.kind == "warn" then play("boss_warn")
        elseif e.kind == "raise" then play("boss_raise")
        elseif e.kind == "devour" then play("ward_devour")
        elseif e.kind == "phase" and e.phase then play("boss_phase")
        elseif e.kind == "win" and self.def.fallCue then
            self.later = { cue = self.def.fallCue, t = FALL_CUE }
        end
        play(e.cue)
    end
end

-- Sounds, hit flashes and floating numbers for what just happened
function BossFightState:react(events)
    self:sounds(events)
    local n = 0
    for _, e in ipairs(events) do
        if e.kind == "hurt" and e.amount then
            n = n + 1
            local x, y = self:targetPos(e.target or 0)
            self.popups[#self.popups + 1] = { x = x, y = y, text = "-" .. e.amount, color = Theme.colors.goldLight, age = -0.08 * n }
            if (e.target or 0) == 0 then self.flash.boss = 0.25 else self.flash.adds[e.target] = 0.25 end
        elseif e.kind == "struck" then
            n = n + 1
            local px, py
            if self.jrpg then px, py = self:jMemberPos(e.member or 1)
            else
                local r = self:memberRect(e.member or 1)
                px, py = r.x + 46, r.y + 26
            end
            self.popups[#self.popups + 1] = { x = px, y = py, text = "-" .. e.amount,
                color = Theme.colors.danger, age = -0.08 * n }
            self.flash.members[e.member or 1] = 0.3
        elseif e.kind == "heal" and e.amount and e.boss then
            local hx, hy = self:targetPos(0)
            self.popups[#self.popups + 1] = { x = hx, y = hy - 20, text = "+" .. e.amount,
                color = Theme.colors.success, age = 0 }
        end
    end
end

-- Screen position of the boss (0) or add i, for numbers
function BossFightState:targetPos(index)
    if self.jrpg then
        if index == 0 then return self:jBossPos() end
        local r = self:jAddRect(index)
        return r.x + r.w / 2, r.y + 10
    end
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
    -- sounds with the result box, once the round has played out
    self.overCue = self.fight.result == "win" and "fanfare" or "error"
    self.overAge = 0
    self:setMode("over")
end

------------------------------------------------------------------------
-- Dialog (data/story.lua Story.bosses; owner approved, 2026-12-18): on the
-- first attempt at a boss only. A narration line, then the boss's own (the
-- Veil Matron speaks; the Colossus and the Riftbreaker are silent), then the
-- lead's line (and the partner's at the start). What the boss does as it
-- appears (BossFight.intro) plays on every attempt, after the narration. Mid-fight moments play
-- once, when they first happen; a defeat gets the narration only. The fight
-- keeps dialog and said, so Continue goes on where it left off.

local function storyLines(bossId)
    local ok, Story = pcall(require, 'data.story')
    return ok and Story.bosses and Story.bosses[bossId] or nil
end

function BossFightState:beginDialog()
    local f = self.fight
    if not self.jrpg then return end
    local intro, lines, said = f.intro or {}, {}, {}
    f.intro = nil
    if storyLines(f.bossId) then
        local Save = require 'systems.save'
        -- a world boss waits on every faction's map: once per faction (mine)
        local key = "boss:" .. f.bossId .. (self.def.faction == "world" and ("@" .. tostring(f.faction)) or "")
        if not Save.storySeen(key) then
            Save.markStorySeen(key)
            f.dialog, f.said = true, {}
            said = self:dialogFor("start")
        end
    end
    for _, e in ipairs(said) do
        -- with no other tower standing there was no ward to swallow
        if e.narration and not (self.def.swallow and #intro == 0) then lines[#lines + 1] = e end
    end
    for _, e in ipairs(intro) do lines[#lines + 1] = e end
    for _, e in ipairs(said) do if not e.narration then lines[#lines + 1] = e end end
    if #lines == 0 then return end
    self:addLog(lines)
    self:jStartPlayback(lines, nil)
end

-- The lines for a moment, once per fight: { text, kind = "say", actor }
function BossFightState:dialogFor(moment)
    local f = self.fight
    local lines = storyLines(f.bossId)
    local set = lines and lines[moment]
    if not f.dialog or not set then return {} end
    f.said = f.said or {}
    if f.said[moment] then return {} end
    f.said[moment] = true
    local out = {}
    local function add(text, narration)
        self.sayN = (self.sayN or 0) + 1
        out[#out + 1] = { text = text, kind = "say", actor = "say" .. self.sayN, narration = narration }
    end
    if set[1] then add(set[1], true) end
    if set.boss then add(self.def.name .. ": " .. set.boss) end
    local lead = f.party[1]
    if lead and lead.kind == "hero" and set[lead.heroId] then add(lead.name .. ": " .. set[lead.heroId]) end
    local p = f.party[2]
    if moment == "start" and p and p.kind == "hero" and lines.partner and lines.partner[p.heroId] then
        add(p.name .. ": " .. lines.partner[p.heroId])
    end
    return out
end

-- A round's events with the dialog of the moments in it, each after the
-- event that brings it; the ending's lines last
function BossFightState:withDialog(events)
    local f = self.fight
    if not f.dialog then return events end
    local out = {}
    local function put(list) for _, x in ipairs(list) do out[#out + 1] = x end end
    for _, e in ipairs(events) do
        out[#out + 1] = e
        if e.kind == "raise" then put(self:dialogFor("raise"))
        elseif e.kind == "warn" and e.move then put(self:dialogFor("warn"))
        elseif e.kind == "phase" and e.phase == 2 then put(self:dialogFor("phase2"))
        elseif e.kind == "phase" and e.phase == 3 then put(self:dialogFor("phase3"))
        elseif e.kind == "phase" and e.phase == 4 then put(self:dialogFor("phase4")) end
    end
    if f.result == "win" then put(self:dialogFor("victory"))
    elseif f.result == "loss" then put(self:dialogFor("defeat")) end
    return out
end

------------------------------------------------------------------------
-- Saving and leaving

function BossFightState:save()
    local g = self.game
    if not g then return end
    -- while the party is picked there is no fight to keep: Continue picks again
    g.bossPending = g.bossPending or { carry = self.carry }
    g.bossPending.carry = self.carry
    -- a finished fight leaves nothing to resume: Continue starts a fresh one
    g.bossPending.fight = (not self.fight.result and self.mode ~= "setup"
        and not (self.mode == "pause" and self.resumeMode == "setup"))
        and self.fight:snapshot() or nil
    local ok, err = require('systems.battle_save').write(g)
    if not ok then print("Boss fight save failed: " .. tostring(err)) end
end

function BossFightState:claimWin()
    local g = self.game
    Sfx.play("click")
    g.bossPending = nil
    -- The last battle: the win is saved, the ending plays, and the Victory
    -- scroll opens after it
    local Ending = require 'states.ending'
    if Ending.due(g.levelId) then
        g:gameOver(true, self.def)
        Gamestate.switch(Ending.new(g:factionKey(), function()
            g.resultsAge = 0
            Gamestate.switch(g)
            require('systems.music').play("victory")
        end))
        return
    end
    Gamestate.switch(g)
    g:gameOver(true, self.def)
end

function BossFightState:fightAgain()
    Sfx.play("click")
    self:newFight()
    self.log = {}
    self.popups = {}
    self:addLog({ { text = self.def.name .. " rises again", kind = "warn" } })
    self:startRound()
    self:setMode("menu", "attack")
    self:beginDialog()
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
            body = "You return to " .. (require('data.levels').isWorld(self.game and self.game.levelId) and "the World map"
                or "Choose a Battlefield") .. ". The campaign keeps everything earned before this battle began.",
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
                Gamestate.switch((require('states.world_map').screenFor(g and g.levelId,
                    g and g.selectedFaction, g and g.selectedHero)))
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
    for i, v in pairs(self.flash.members) do self.flash.members[i] = math.max(0, v - dt) end
    for i, v in pairs(self.flash.adds) do self.flash.adds[i] = math.max(0, v - dt) end
    if self.jrpg then self:jUpdate(dt) end
    if self.later then
        self.later.t = self.later.t - dt
        if self.later.t <= 0 then Sfx.play(self.later.cue); self.later = nil end
    end
    if self.overCue and self.mode == "over" and not (self.jrpg and self:jPlaying()) then
        Sfx.play(self.overCue)
        self.overCue = nil
    end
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
    local back = self.scene or self.backdrop
    if back then
        Theme.drawCover(back, b.left, b.top, b.right - b.left, b.bottom - b.top, 0.5, 0.5, 1)
    end
    -- a scene is painted for the fight and only takes a light tint (mine);
    -- the map plate is dimmed until the fighters stand out
    love.graphics.setColor(0.04, 0.03, 0.02, self.scene and 0.2 or 0.62)
    love.graphics.rectangle("fill", b.left, b.top, b.right - b.left, b.bottom - b.top)

    if self.jrpg then
        self:jDraw()
    else
        self:drawParty()
        self:drawBoss()
        self:drawAdds()
        self:drawTelegraph()
        self:drawMenu()
        self:drawLog()
        self:drawPopups()
    end
    if self.mode == "pause" then self:drawPause() end
    -- the result card waits for the round to finish playing out
    if self.mode == "over" and not (self.jrpg and self:jPlaying()) then self:drawOver() end

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

-- The party: a row per member, then the shared shield and the Volley gauge
function BossFightState:drawParty()
    local f = self.fight
    local p = PARTY
    Theme.glass(p.x, p.y, p.w, p.h, 18)
    local bsp = f:bossSpeed()
    local commanding = self.mode == "menu" or self.mode == "target" or self.mode == "item"
    for i, m in ipairs(f.party) do
        local r = self:memberRect(i)
        local active = commanding and self.actor == i
        if active then
            Theme.solid(r.x, r.y, r.w, r.h, 12, { 0.83, 0.67, 0.31, 0.14 })
            Theme.outline(r.x, r.y, r.w, r.h, 12, { 0.94, 0.82, 0.48, 0.85 }, 1.5)
        end
        -- portrait
        local px, py, pw, ph = r.x + 6, r.y + 6, 64, 64
        local img = self.portraits and self.portraits[i]
        if img then
            Theme.withMask(function() love.graphics.rectangle("fill", px, py, pw, ph, 10, 10) end, function()
                Theme.drawCover(img, px, py, pw, ph, 0.5, 0.3, 1)
            end)
        else
            -- no painting yet: the faction's sigil
            Theme.solid(px, py, pw, ph, 10, { 0.2, 0.14, 0.1, 1 })
            local art = require('data.faction_art').factions[f.faction]
            Theme.shield(px + pw / 2, py + ph / 2, 40, art and art.sigil or "radiant", Theme.factionColors[f.faction])
        end
        local fl = self.flash.members[i] or 0
        if fl > 0 then
            love.graphics.setColor(0.9, 0.2, 0.15, fl * 1.6)
            love.graphics.rectangle("fill", px, py, pw, ph, 10, 10)
        end
        Theme.outline(px, py, pw, ph, 10, { 0.94, 0.82, 0.48, 0.55 }, 1.2)

        local tx = px + pw + 14
        local right = r.x + r.w - 10
        local nameFont = Theme.font("caps", 19)
        Theme.setColor(m.down and Theme.colors.textMuted or Theme.colors.textBright)
        Theme.print(m.name, tx, r.y + 4, nameFont, "left")
        -- status chips after the name
        local cx, cy = tx + nameFont:getWidth(m.name) + 10, r.y + 6
        if not m.down then
            if m.guard then cx = cx + chip("GUARD UP", cx, cy, Theme.colors.goldPale) + 6 end
            if m.burn then cx = cx + chip("BURNING " .. m.burn.turns .. "T", cx, cy, Theme.hex("#FFB36B")) + 6 end
            for _, buff in pairs(m.buffs or {}) do
                cx = cx + chip(("x" .. string.format("%.2g", buff.mult or 1) .. " " .. buff.turns .. "T"), cx, cy, Theme.colors.success) + 6
            end
        end
        -- what it does this round
        local tag, tagColor
        if m.down then tag, tagColor = (m.kind == "tower" and "DESTROYED" or "DOWN"), Theme.colors.danger
        elseif not self:commands(i) then tag, tagColor = "AUTO", Theme.colors.textMuted
        elseif active then tag, tagColor = "YOUR COMMAND", Theme.colors.goldLight
        elseif self.choices and self.choices[i] then
            local a = self.choices[i]
            local label = a.kind
            for _, o in ipairs(f:options(i)) do
                if o.kind == a.kind and (o.slot == nil or o.slot == a.slot) then label = o.label end
            end
            if a.kind == "item" then
                for _, it in ipairs(f:items()) do if it.id == a.id then label = it.name end end
            end
            tag, tagColor = label:upper(), Theme.colors.goldPale
        end
        if tag then
            Theme.setColor(tagColor)
            Theme.printTracked(tag, right, r.y + 9, Theme.font("capsSemi", 11), 1, "right")
        end
        -- level and role, or the tower's rank and kind; its Speed
        local sub
        if m.kind == "hero" then
            local h = Heroes.get(m.heroId)
            sub = "Level " .. m.level .. " · " .. (h.role or h.class or "")
        else
            sub = "Rank " .. (m.rank or 1) .. " tower · " .. (m.dmgKind or "magic")
        end
        Theme.setColor(Theme.factionColors[f.faction] or Theme.colors.textMuted)
        Theme.printTracked(sub:upper(), tx, r.y + 31, Theme.font("caps", 10), 2, "left")
        if not m.down then
            local sp = f:speed(i)
            Theme.setColor(Theme.colors.textMuted)
            Theme.print("Speed " .. string.format("%.2f", sp) .. (sp >= bsp and " · before the boss" or " · after the boss"),
                right, r.y + 27, Theme.font("body", 13), "right")
        end
        -- health
        local font = Theme.font("body", 13)
        local hpText = m.hp .. " / " .. m.maxHp
        local bw = right - tx - font:getWidth("0000 / 0000") - 12
        bar(tx, r.y + 54, bw, 10, m.hp / math.max(1, m.maxHp), Theme.hex("#C8433A"))
        Theme.setColor(Theme.colors.text)
        Theme.print(hpText, right, r.y + 50, font, "right")
        if m.down then
            love.graphics.setColor(0.04, 0.03, 0.02, 0.45)
            love.graphics.rectangle("fill", r.x, r.y, r.w, r.h, 12, 12)
        end
    end

    -- shared: the shield (lives left) and the Volley gauge
    local y = p.y + p.h - 46
    local half = (p.w - 48) / 2
    local font = Theme.font("body", 14)
    local x1, x2 = p.x + 16, p.x + 32 + half
    local shieldMax = math.max(f.shield, f.lives * BossFight.SHIELD_PER_LIFE, 1)
    Theme.setColor(Theme.colors.textMuted)
    Theme.print("Shield", x1, y, font, "left")
    Theme.setColor(Theme.colors.text)
    Theme.print(f.shield .. " · " .. f.lives .. (f.lives == 1 and " life" or " lives")
        .. ((f.thralls or 0) > 0 and (" · " .. f.thralls .. (f.thralls == 1 and " thrall" or " thralls")) or ""), x1 + half, y, font, "right")
    bar(x1, y + 22, half, 10, f.shield / shieldMax, Theme.hex("#5DA6D8"))
    Theme.setColor(Theme.colors.textMuted)
    Theme.print("Volley", x2, y, font, "left")
    local ready = f:limitReady()
    local n = #f.towers
    local right = n == 0 and "no other tower"
        or (math.floor(f.gauge * 100 + 0.5) .. "% · " .. n .. (n == 1 and " tower" or " towers") .. (ready and " · ready" or ""))
    Theme.setColor(ready and Theme.colors.goldLight or Theme.colors.text)
    Theme.print(right, x2 + half, y, font, "right")
    local pulse = (ready and not Theme.reduceMotion()) and (0.8 + 0.2 * math.sin(self.t * 6)) or 1
    local gold = Theme.colors.gold
    bar(x2, y + 22, half, 10, n == 0 and 0 or f.gauge, { gold[1], gold[2], gold[3], pulse })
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
    if o.kind == "ability" or o.kind == "special" then
        return "cooldown " .. o.cooldown .. (o.cooldown == 1 and " turn" or " turns")
    end
    return o.text or ""
end

-- A command's name in a cell, never cut: one line at 13 or 12, else two
-- lines at 12 (broken at spaces). Returns the lines and the font.
local LABEL_TRACK = 0.5
function BossFightState.fitLabel(text, width)
    for _, size in ipairs({ 13, 12 }) do
        local f = Theme.font("capsSemi", size)
        if Theme.trackedWidth(text, f, LABEL_TRACK) <= width then return { text }, f end
    end
    local f = Theme.font("capsSemi", 12)
    local words, lines, cur = {}, {}, nil
    for w in text:gmatch("%S+") do words[#words + 1] = w end
    for _, w in ipairs(words) do
        local try = cur and (cur .. " " .. w) or w
        if cur and Theme.trackedWidth(try, f, LABEL_TRACK) > width then
            lines[#lines + 1] = cur
            cur = w
        else
            cur = try
        end
    end
    if cur then lines[#lines + 1] = cur end
    return lines, f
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
            if it.opt.kind == "attack" then key = "A" elseif it.opt.kind == "item" then key = "I"
            elseif it.opt.kind == "guard" then key = "G" elseif it.opt.kind == "limit" then key = "V" end
        elseif it.tgt then
            label, sub = it.tgt.name, it.tgt.hp .. " / " .. it.tgt.maxHp
        elseif it.item then
            label, sub = it.item.name .. " (" .. it.item.stock .. ")", it.item.ok and it.item.text or (it.item.reason or "")
        elseif it.back then
            label, sub, key = "Back", "", "ESC"
        else
            label, sub = it.label or "", it.sub or ""
        end
        if it.disabled then
            Theme.solid(it.x, it.y, it.width, it.height, 12, { 0, 0, 0, 0.35 })
            Theme.outline(it.x, it.y, it.width, it.height, 12, { 0.94, 0.82, 0.48, 0.18 }, 1)
        else
            Theme.solid(it.x, it.y, it.width, it.height, 12, hover and { 0.83, 0.67, 0.31, 0.28 } or { 0.83, 0.67, 0.31, 0.12 })
            Theme.outline(it.x, it.y, it.width, it.height, 12, { 0.94, 0.82, 0.48, hover and 0.85 or 0.5 }, 1.2)
        end
        -- the name gets the cell's width; the key sits in the lower corner
        local lines, lf = BossFightState.fitLabel(label:upper(), it.width - 20)
        Theme.setColor(it.disabled and Theme.colors.textMuted or Theme.colors.textBright)
        local ly = #lines > 1 and it.y + 6 or it.y + 12
        for k, ln in ipairs(lines) do
            Theme.printTracked(ln, it.x + 10, ly + (k - 1) * (lf:getHeight() - 2), lf, 0.5, "left")
        end
        local kw = 0
        local sy = #lines > 1 and it.y + 41 or it.y + 37
        if key then
            kw = Theme.keycapWidth(key, { size = 11 }) + 6
            Theme.keycap(key, it.x + it.width - 10 - kw + 6, sy - 1, { size = 11 })
        end
        Theme.setColor(it.disabled and Theme.colors.danger or Theme.colors.textMuted, it.disabled and 0.8 or 1)
        Theme.print(Theme.ellipsize(sub, Theme.font("body", 13), it.width - 20 - kw), it.x + 10, sy, Theme.font("body", 13), "left")
    end
    if not busy then self.focus:draw() end

    -- the focused choice in full
    local cur = (not busy) and self.focus:current()
    local line
    local who = self.fight.party[self.actor or 1]
    who = who and who.name or ""
    if self.mode == "setup" then
        if cur and cur.text then line = cur.text
        elseif self.setupStep == "partner" then line = "Pick a partner for the fight"
        else line = "Pick a tower to fight beside the party" end
    elseif self.mode == "target" then line = who .. ": pick a foe for the strike"
    elseif self.mode == "item" then line = who .. ": pick a supply from the satchel"
    elseif cur and cur.opt then line = who .. " · " .. cur.opt.label .. ": " .. (cur.opt.text or "")
    elseif cur and cur.back then line = "Back to " .. ((self.fight.party[self:prevActor(self.actor) or 1] or {}).name or "") end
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
            -- full strength for the first half, then it fades; a dark rim keeps
            -- it readable on bone and pale stone
            local a = math.max(0, math.min(1, (1.1 - pop.age) / 0.55))
            local x, y = pop.x, pop.y - (Theme.reduceMotion() and 0 or pop.age * 40)
            love.graphics.setColor(0.05, 0.03, 0.02, 0.45 * a)
            for k = 0, 7 do
                local r = k * math.pi / 4
                Theme.print(pop.text, x + math.cos(r) * 2, y + math.sin(r) * 2, font, "center")
            end
            love.graphics.setColor(pop.color[1], pop.color[2], pop.color[3], a)
            Theme.print(pop.text, x, y, font, "center")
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
        local heroes = 0
        for _, m in ipairs(f.party) do if m.kind == "hero" then heroes = heroes + 1 end end
        self:drawCard("Defeat · round " .. f.round, heroes > 1 and "The party falls" or (f:heroDef().name .. " falls"),
            "The battle stays saved at the boss: fight again now, or later from Continue. Supplies used in this fight stay spent.", 320)
    end
    self:drawButtons()
end

------------------------------------------------------------------------
-- Input

local SHORTCUT = { a = "attack", q = "ability1", w = "ability2", e = "ability3", i = "item", g = "guard", v = "limit" }
-- a tower's special sits on Q too
local SHORTCUT_ALT = { q = "special" }

-- Command member i again (it was on Auto)
function BossFightState:takeCommand(i)
    if not self:isAuto(i) then return end
    Sfx.play("select")
    self:setAuto(i, false)
    self:addLog({ { text = self.fight.party[i].name .. " takes your commands"
        .. ((self.actor or 1) > i and " from the next round" or ""), kind = "info" } })
    self:layout()
    self:save()
end

function BossFightState:keypressed(key)
    -- a round playing out: a key moves on (a dialog line at a time),
    -- Escape skips the rest
    if self.jrpg and self:jPlaying() then self:jKey(key); return end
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
        elseif self.mode == "setup" and self.setupStep == "tower" and #Party.candidates(self.carry.hero) > 0 then
            Sfx.play("back")
            self.setupStep = "partner"
            self:layout()
            self:focusSetup()
        elseif self.mode == "menu" and self:prevActor(self.actor) then
            self:back()
        else
            Sfx.play("select")
            self.resumeMode = self.mode
            self:setMode("pause", "resume")
        end
        return
    end
    if self.mode == "menu" and (key == "2" or key == "3") then
        self:takeCommand(tonumber(key))
        return
    end
    if self.mode == "menu" and SHORTCUT[key] then
        for _, it in ipairs(self.items) do
            if it.id == SHORTCUT[key] or it.id == SHORTCUT_ALT[key] then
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
    if self.jrpg and self:jPlaying() then self:jKey("click"); return end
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
    -- a click on a member on Auto takes it back
    if self.mode == "menu" then
        for i = 2, #self.fight.party do
            local r = self:memberRect(i)
            if mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h then
                self:takeCommand(i)
                return
            end
        end
    end
end

function BossFightState:focusLost()
    if self.mode == "menu" or self.mode == "target" or self.mode == "item" or self.mode == "setup" then
        self.resumeMode = self.mode
        self:setMode("pause", "resume")
    end
end

require('states.boss_fight_jrpg')(BossFightState)

return BossFightState
