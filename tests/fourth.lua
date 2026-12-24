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
    -- Every Radiant champion speaks at the Bone Colossus (as lead and as partner)
    for moment, set in pairs(Story.bosses.bone_colossus) do
        if moment ~= "defeat" then
            local mute = {}
            for _, h in ipairs(Heroes.forFaction("radiant")) do if not set[h.id] then mute[#mute + 1] = h.id end end
            check(#mute == 0, "Bone Colossus, " .. moment .. ": every Radiant champion has a line " .. table.concat(mute, " "))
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
end
