-- A plain boss fight player for tests/boss.lua and the balance bot (not a
-- suite): guard or stun the telegraphed big move, clear adds, use the
-- strongest ready ability, use a Repair Kit when low, fire the Volley when
-- the gauge is full. Plays the lead; other members act on their own
-- (BossFight:autoAction).

local BossFight = require 'systems.boss_fight'
local HeroLevel = require 'systems.hero_level'

local Policy = {}

function Policy.choose(f)
    local c, b = f.champ, f.boss
    local hero = f:heroDef()
    local opts = f:options()
    local function ready(slot)
        for _, o in ipairs(opts) do if o.slot == slot and o.ok then return true end end
        return false
    end
    if c.hp < c.maxHp * 0.35 and (f.supplies.repair_kit or 0) > 0 then return { kind = "item", id = "repair_kit" } end
    -- the Volley (limit break) when the gauge is full, unless a Shield Wall
    -- would halve it
    if f:limitReady() and not f:wallUp() then return { kind = "limit" } end
    local adds = f:aliveAdds()
    local atk = f:attackOn(0)
    if f:wallUp() then atk = atk * 0.5 end
    local lv = f:kindMult("magic")
    local m = f:damageMult()
    -- each ability's worth right now, in damage
    local function value(slot)
        local v, stun = 0, false
        for _, e in ipairs(hero.abilities[slot].effects) do
            if e.kind == "nova" then v = v + e.damage * m * (1 + adds)
            elseif e.kind == "smite" then v = v + e.damage * m; stun = stun or e.stun
            elseif e.kind == "strike" then v = v + e.damage * m * math.min(e.count, 1 + adds)
            elseif e.kind == "burn" then v = v + e.dps * 10 * lv * BossFight.turnsOf(e.time)
            elseif e.kind == "hex" then v = v + (e.mult - 1) * (atk + f:volley()) * 2
            elseif (e.kind == "rally" or e.kind == "empower") and not c.buffs[e.kind] then
                v = v + ((e.damage or 1) * (e.rate or 1) - 1) * (atk + f:volley()) * 2
            elseif e.kind == "mend" then
                if c.hp < c.maxHp * 0.7 then v = v + e.lives * BossFight.MEND_PER_LIFE * c.maxHp * 1.5 end
            elseif e.kind == "stun" then stun = true
                if e.adds then v = v + f:addStunWorth() end
            elseif e.kind == "slow" then v = v + e.amount * 100
            elseif e.kind == "snare" then v = v + e.damage * m * math.min(e.count, 1 + adds)
            elseif e.kind == "mark" then v = v + (e.mult - 1) * (atk + f:volley()) * 2
            elseif e.kind == "thralls" then
                local room = BossFight.MAX_THRALLS - (f.thralls or 0)
                v = v + f.hit * BossFight.THRALL_BLOCK * math.max(0, math.min(e.bossCount or e.count, room))
            elseif e.kind == "ward" and not c.buffs.ward then v = v + f:wardWorth(e.cut) end
            if e.kind == "smite" and e.splash then v = v + e.splash * m * adds end
        end
        return v, stun
    end
    -- a Shield Wall halves everything: break it with a stun first
    if f:wallUp() then
        for s = 1, 3 do
            local _, st = value(s)
            if st and ready(s) then return { kind = "ability", slot = s, target = 0 } end
        end
    end
    -- out of sight before the big move: a mend that is needed, else Guard
    if b.telegraph and not f:seen(0) then
        for s = 1, 3 do
            if ready(s) and c.hp < c.maxHp * 0.7 then
                for _, e in ipairs(hero.abilities[s].effects) do
                    if e.kind == "mend" then return { kind = "ability", slot = s, target = 0 } end
                end
            end
        end
        if not c.guard then return { kind = "guard" } end
    end
    if b.telegraph then
        for s = 1, 3 do
            local _, st = value(s)
            if st and ready(s) and b.immune <= 0 and not b.skip then return { kind = "ability", slot = s, target = 0 } end
        end
        if not b.skip and not c.guard then return { kind = "guard" } end
    end
    if adds > 0 then
        for s = 1, 3 do
            for _, e in ipairs(hero.abilities[s].effects) do
                if (e.kind == "nova" or (e.kind == "strike" and e.count > adds)) and ready(s)
                    and e.damage * m * 0.9 >= 50 and adds >= 2 then
                    return { kind = "ability", slot = s }
                end
            end
        end
        for i, a in ipairs(f.adds) do if a.hp > 0 and f:seen(i) then return { kind = "attack", target = i } end end
    end
    local best, bestV = nil, atk
    for s = 1, 3 do
        if ready(s) then
            local v = value(s)
            if v > bestV then best, bestV = s, v end
        end
    end
    if best then return { kind = "ability", slot = best, target = 0 } end
    return { kind = "attack", target = 0 }
end

-- Plays a fight to its end (at most `limit` actions); returns the result
function Policy.play(f, limit)
    local n = 0
    while not f.result and n < (limit or 80) do
        f:act(Policy.choose(f))
        n = n + 1
    end
    return f.result
end

return Policy
