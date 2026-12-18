-- stats: the stat weights (owner approved, 2026-12-17). One point gives
-- about 1% of the one thing its stat drives; level 1 plays as before.
-- Run with: love . --test stats
return function(T)
    local check = T.check
    local Stats = require 'systems.stats'
    local Heroes = require 'data.heroes'
    local BossFight = require 'systems.boss_fight'
    local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end

    -- Level 1 is unchanged
    for _, h in ipairs(Heroes.list) do
        local e = Stats.effects(h, {})
        check(near(e.damage * (1 + e.crit * (Stats.CRIT_MULT - 1)), 1) and near(e.health, 1) and near(e.speed, 1),
            h.id .. ": a bare level 1 sheet keeps its damage, health and speed")
    end

    -- Main stats and Stamina
    local galahad, seraphiel = Heroes.get("galahad"), Heroes.get("seraphiel")
    local e = Stats.effects(galahad, { str = 10 })
    check(near(e.damage, 1.15 / 1.05), "10 STR on a Tank (base 5): damage x1.15/1.05: " .. e.damage)
    e = Stats.effects(galahad, { sta = 20 })
    check(near(e.health, 1.30 / 1.10), "Stamina is +1% health a point: " .. e.health)
    local a0, a20 = Stats.effects(seraphiel, {}), Stats.effects(seraphiel, { agi = 20 })
    check(near(a0.crit, a20.crit), "Agility adds no Crit: " .. a0.crit .. " " .. a20.crit)

    -- Armor and Ward: points / (points + 80)
    check(near(Stats.cut(0), 0) and near(Stats.cut(20), 0.2) and near(Stats.cut(120), 0.6), "0, 20 and 120 points cut 0%, 20% and 60%")
    check(near(Stats.cut(400), Stats.DEFENSE_CAP), "never past the 60% cap")
    local steps = {}
    for _, p in ipairs({ 0, 20, 60 }) do steps[#steps + 1] = (1 / (1 - Stats.cut(p + 1))) / (1 / (1 - Stats.cut(p))) end
    check(near(steps[1], 1.0125, 1e-4) and near(steps[2], 1 + 1 / 101, 1e-4) and near(steps[3], 1 + 1 / 141, 1e-4),
        "a point adds the same 1.25% of base effective health at any total")
    check(near(Stats.effects(galahad, {}).armor, 0.2), "a Tank's base 20 Armor still cuts 20%")
    check(near(Stats.effects(galahad, { armor = 20 }).armor, 1 / 3), "40 Armor cuts a third")

    -- Penetration, Mastery
    check(near(Stats.effects(galahad, { pen = 10 }).pen, 0.2), "10 Penetration ignores 20% of Armor and Ward")
    local celestia = Heroes.get("celestia")
    check(near(Stats.effects(celestia, {}).heal, 1.08), "Healer base 4 Mastery: healing x1.08")
    check(near(Stats.effects(celestia, { mastery = 10 }).heal, 1.28), "14 Mastery: healing x1.28")
    local malachi = Heroes.get("malachi")
    local m = Stats.effects(malachi, { mastery = 20 })
    check(near(m.far, 0.2) and near(m.range, 1.1), "Ranged: 20 Mastery is +20% damage beyond 100 and +10% range")
    check(near(Stats.effects(malachi, {}).far, 0) and near(Stats.effects(seraphiel, { mastery = 20 }).far, 0),
        "only Ranged Mastery adds damage at range")

    -- Points a level (owner, 2026-12-18) and Auto
    check(Stats.points(1) == 0 and Stats.points(2) == 10 and Stats.points(10) == 90, "10 points a level, 90 at level 10")
    for _, id in ipairs({ "lyra", "rowan" }) do
        local sp = Stats.autoSpend(Heroes.get(id), 10)
        check(sp.haste == 20 and sp.sta == 70 and Stats.total(sp) == 90,
            id .. ": Auto places Haste to its cap, the rest in Stamina: " .. tostring(sp.haste) .. "/" .. tostring(sp.sta))
    end
    local msp = Stats.autoSpend(Heroes.get("morgana"), 10)
    check((msp.int or 0) > 0 and not msp.haste, "Morgana is back on the plain build (owner, 2026-12-18)")
    local gsp = Stats.autoSpend(galahad, 10)
    check(Stats.total(gsp) == 90 and (gsp.str or 0) > (gsp.sta or 0) and (gsp.mastery or 0) <= Stats.SECONDARY_CAP,
        "others keep main, main, Stamina, Mastery, Crit")
    local g20 = Stats.autoSpend(galahad, 10)
    check((g20.crit or 0) <= Stats.SECONDARY_CAP and (g20.mastery or 0) <= Stats.SECONDARY_CAP, "Auto keeps under the caps")

    -- Boss fight
    local function fight(hero, spent)
        return BossFight.new({ boss = "grimtusk", hero = hero, level = 1, spent = spent,
            towers = {}, lives = 15, faction = Heroes.get(hero).faction, seed = 1 })
    end
    local f = fight("malachi", {})
    check(near(f.party[1].critAcc, 0.5), "the crit count starts half full")
    local plain = f:kindMult("magic", 1)
    local far = fight("malachi", { mastery = 20 }):kindMult("magic", 1)
    check(near(far / plain, 1.2), "Ranged Mastery counts in a boss fight: " .. far / plain)
    local cf = fight("malachi", { crit = 42 })
    local ev = {}
    cf:champHit(0, 10, ev, "Bolt", "magic", 1)
    local crit = false
    for _, x in ipairs(ev) do if (x.text or ""):find("critical") then crit = true end end
    check(crit, "a 50% Crit chance lands on the first hit")
end
