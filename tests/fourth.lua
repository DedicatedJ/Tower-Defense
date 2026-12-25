-- fourth: the fourth champions, Cassia and Torren (owner approved,
-- 2026-12-24): their abilities in battle and in a boss fight, and that every
-- faction now offers four.
-- Run with: love . --test fourth
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check
    local Heroes = require 'data.heroes'
    local Selection = require 'utils.selection'
    local BossFight = require 'systems.boss_fight'
    local FactionArt = require 'data.faction_art'
    local Hero = require 'systems.hero'
    local Party = require 'systems.party'
    local Story = require 'data.story'

    for _, faction in ipairs({ "radiant", "shadow", "twilight" }) do
        check(#Heroes.forFaction(faction) == 4, faction .. " offers four champions: " .. #Heroes.forFaction(faction))
    end
    for _, id in ipairs({ "cassia", "torren" }) do
        local path = FactionArt.portrait(id)
        check(path and love.filesystem.getInfo(path) and Hero.sheet(id) and Hero.sheet(id, true)
            and Hero.attackSheet(id) and Hero.attackSheet(id, true), id .. " has a portrait, walk and attack sheets")
        local s = Story.heroes[id]
        check(s and s.question and s.battle and s.victory and s.defeat, id .. " has a question and three lines")
    end
    -- Every champion of the faction speaks at its own boss (as lead and as
    -- partner), and every line fits the message window
    local Theme, BossState = require 'systems.theme', require 'states.boss_fight'
    local font = Theme.font("body", 18)
    for id, faction in pairs({ bone_colossus = "radiant", grimtusk = "shadow", elder_dragon = "twilight" }) do
        local def = require('data.bosses').byId[id]
        local moments = { "start", "partner", "raise", "warn", "victory", "defeat" }
        for n = 2, #def.phases do moments[#moments + 1] = "phase" .. n end
        for _, moment in ipairs(moments) do
            local set, bad = Story.bosses[id][moment] or {}, {}
            if moment ~= "partner" and not set[1] then bad[#bad + 1] = "narration" end
            for _, h in ipairs(Heroes.forFaction(faction)) do
                local line = set[h.id]
                if moment ~= "defeat" and not line then bad[#bad + 1] = h.id end
                if line and font:getWidth(h.name .. ": " .. line) > BossState.jHelpWidth() then bad[#bad + 1] = h.id .. " too long" end
            end
            if set[1] and font:getWidth(set[1]) > BossState.jHelpWidth() then bad[#bad + 1] = "narration too long" end
            if set.boss and font:getWidth(def.name .. ": " .. set.boss) > BossState.jHelpWidth() then bad[#bad + 1] = "boss too long" end
            check(#bad == 0, id .. ", " .. moment .. ": narration and every champion's line " .. table.concat(bad, " "))
        end
    end
    check(Party.default("cassia") == "galahad" and Party.default("torren") == "zephyr", "both get their faction's Tank")

    -- A battle with sturdy foes that stand still, `list` = { dx, dy } from the champion
    local function battle(id, list)
        require('systems.prefs').set("autoCallWaves", false)
        require('systems.input').resetAll()
        local g = require('states.game').new()
        g:setup(Selection.resolveFaction(Heroes.get(id).faction), id, "sunlit_meadows", nil)
        Gamestate.switch(g)
        local h, foes = g.hero, {}
        h.x, h.y, h.tx = T.roadPoint(g, 0.5)
        h.tx = nil
        for i, d in ipairs(list) do
            g.waveEnemies = { "orc" }
            g:spawnEnemy()
            local e = g.enemies[#g.enemies]
            e.x, e.y, e.health, e.maxHealth = h.x + d[1], h.y + (d[2] or 0), 5000 - i, 5000
            foes[i] = e
        end
        return g, h, foes
    end
    local function hurt(e, i) return e.health < 5000 - i end

    -- Cassia
    local _, h, f = battle("cassia", { { 40 }, { 90 }, { 150 }, { 190 } })
    check(h:cast(1) and hurt(f[1], 1) and hurt(f[2], 2) and hurt(f[3], 3) and not hurt(f[4], 4),
        "Sunpiercer strikes the 3 nearest foes, not the 4th")
    _, h, f = battle("cassia", { { 60 }, { 200 } })
    f[2].stealth, f[2].hidden, f[2].revealed = { linger = 0.2 }, true, 0
    check(h:cast(2) and not f[2].hidden and f[2].revealed > 7.5, "Beacon Arrow shows a stealthed foe for 8 seconds")
    check(f[1].effects.dot and f[1].effects.dot.duration == 4 and not f[2].effects.dot, "and burns foes near her, not that far one")
    local g
    g, h, f = battle("cassia", { { 60 }, { 120 } })
    local before = f[1].health
    check(h:cast(3) and (f[1].hexUntil or 0) > h.time + 7.5 and not f[2].hexUntil, "High Noon marks the toughest foe only")
    local marked = before - f[1].health
    g, h, f = battle("cassia", { { 60 }, { 120 } })
    before = f[1].health
    h:hit(f[1], 240)
    check(math.abs(marked / (before - f[1].health) - 1.3) < 0.02, "and its shot lands 30% harder for the mark")

    -- Torren
    local arc = Heroes.get("torren").abilities[1].effects[1]
    _, h, f = battle("torren", { { arc.radius - 20 }, { 20 - arc.radius }, { arc.radius + 40 } })
    check(h:cast(1) and hurt(f[1], 1) and hurt(f[2], 2) and not hurt(f[3], 3), "Rending Arc strikes all close foes, no others")
    local slowed = f[1].effects.slowed
    check(slowed and math.abs(slowed.amount - 0.4) < 1e-6 and not f[3].effects.slowed, "and slows them 40%, no others")
    check(h.hold == 1, "Torren holds one foe")
    _, h = battle("torren", { { 40 } })
    check(h:cast(2) and h.empower and h.empower.damage == 1.8 and h.empower.rate == 1.2, "Thornblood: 80% harder, 20% faster")
    _, h, f = battle("torren", { { 40 }, { 60 } })
    check(h:cast(3) and hurt(f[1], 1) and not hurt(f[2], 2) and f[1].effects.slowed and f[1].effects.slowed.amount >= 1,
        "Duskfall strikes the toughest foe and stuns it")

    -- Boss fights
    local function bf(lead, partner, faction)
        return BossFight.new({ boss = "bone_colossus", hero = lead, level = 1, spent = {}, lives = 15, faction = faction,
            partner = { hero = partner, level = 1, spent = {} }, towers = {}, supplies = {}, seed = 3 })
    end
    local function said(ev, text)
        for _, x in ipairs(ev) do if x.text and x.text:find(text, 1, true) then return true end end
        return false
    end
    local function cast(lead, partner, faction, slot)
        local fight = bf(lead, partner, faction)
        local hp = fight.boss.hp
        return fight:act({ [1] = { kind = "ability", slot = slot }, [2] = { kind = "guard" } }), hp - fight.boss.hp
    end
    local ev, dealt = cast("cassia", "galahad", "radiant", 3)
    check(said(ev, "High Noon: Bone Colossus takes 30% more") and dealt > 0, "High Noon marks the boss, then strikes it")
    ev = cast("cassia", "galahad", "radiant", 2)
    check(said(ev, "Beacon Arrow: Bone Colossus burns"), "Beacon Arrow burns the boss")
    ev, dealt = cast("torren", "zephyr", "twilight", 3)
    check(said(ev, "will lose its next turn") and dealt > 0, "Duskfall strikes the boss and costs it a turn")

    -- The Elder Dragon's moments, on the boss screen: Torren leads, Zephyr answers
    local Save = require 'systems.save'
    Save.setCurrentSlot(1)
    Save.saveProfile({ playerName = "T", selectedFaction = "twilight", selectedHero = "torren", levelResults = {}, timestamp = 1 }, 1)
    local s = BossState.new(nil, { boss = "elder_dragon", hero = "torren", partner = "zephyr", level = 6, lives = 15,
        towers = {}, towerPick = 1, faction = "twilight" })
    s:enter()
    local L, f = Story.bosses.elder_dragon, s.fight
    local opening = {}
    for _, e in ipairs(s.log) do opening[#opening + 1] = e.text or e end
    opening = table.concat(opening, " / ")
    check(f.dialog and opening:find(L.start[1], 1, true) and opening:find("Torren: " .. L.start.torren, 1, true)
        and opening:find("Zephyr: " .. L.partner.zephyr, 1, true), "the first attempt opens with its lines")
    local heard = {}
    local function round(force)
        for _, m in ipairs(f.party) do m.hp = m.maxHp end
        f.boss.force = force
        for _, e in ipairs(s:withDialog(f:act({ { kind = "guard" }, { kind = "guard" } }))) do heard[e.text or ""] = true end
    end
    f.boss.hp = math.floor(f.boss.maxHp * 0.64)
    round()
    round("breath")
    f.boss.hp = math.floor(f.boss.maxHp * 0.29)
    round()
    round("swarm")
    f.boss.hp = 1
    for _, e in ipairs(s:withDialog(f:act({ { kind = "attack", target = 0 }, { kind = "attack", target = 0 } }))) do heard[e.text or ""] = true end
    for _, moment in ipairs({ "phase2", "warn", "phase3", "raise", "victory" }) do
        check(heard[L[moment][1]] and heard["Torren: " .. L[moment].torren], "Elder Dragon, " .. moment .. ": the narration, then Torren")
    end

    -- Grimtusk's moments: Vesper leads, Ossian answers, and he speaks himself
    Save.saveProfile({ playerName = "T", selectedFaction = "shadow", selectedHero = "vesper", levelResults = {}, timestamp = 1 }, 1)
    s = BossState.new(nil, { boss = "grimtusk", hero = "vesper", partner = "ossian", level = 6, lives = 15,
        towers = {}, towerPick = 1, faction = "shadow" })
    s:enter()
    L, f, opening, heard = Story.bosses.grimtusk, s.fight, {}, {}
    for _, e in ipairs(s.log) do opening[#opening + 1] = e.text or e end
    opening = table.concat(opening, " / ")
    local at = 0
    for _, line in ipairs({ L.start[1], "Warlord Grimtusk: " .. L.start.boss, "Vesper: " .. L.start.vesper, "Ossian: " .. L.partner.ossian }) do
        at = at and opening:find(line, at + 1, true)
    end
    check(f.dialog and at, "Grimtusk opens: narration, his own line, the lead, then the partner")
    round("warcry")
    f.boss.hp = math.floor(f.boss.maxHp * 0.49)
    round()
    round("call")
    f.boss.hp = 1
    for _ = 1, 3 do
        if f.result then break end
        for _, m in ipairs(f.party) do m.hp = m.maxHp end
        for _, e in ipairs(s:withDialog(f:act({ { kind = "attack", target = 0 }, { kind = "attack", target = 0 } }))) do heard[e.text or ""] = true end
    end
    for _, moment in ipairs({ "warn", "phase2", "raise", "victory" }) do
        check(heard[L[moment][1]] and heard["Vesper: " .. L[moment].vesper], "Grimtusk, " .. moment .. ": the narration, then Vesper")
    end
    check(heard["Warlord Grimtusk: " .. L.victory.boss], "  and his last words")
end
