-- Champion levels: experience kept per hero in the active profile.
--
--   HeroLevel.xp(heroId)            experience banked in the profile
--   HeroLevel.level(heroId)         1..MAX from the banked experience
--   HeroLevel.fromXp(xp)            level, xp into it, xp the level needs
--                                   (need is 0 at MAX)
--   HeroLevel.killXp(enemy)         experience for a foe the champion fells
--   HeroLevel.bank(heroId, amount)  adds experience; returns before, after
--                                   levels (nil without a profile)
--
-- A battle earns experience as it goes (systems/hero.lua gainXp) and banks
-- it when the battle ends, win or lose. Levels survive prestige, like relics
-- and tower ranks. Profile field: heroXp = { heroId = xp }.

local Save = require 'systems.save'

local HeroLevel = {}

HeroLevel.MAX = 10
HeroLevel.STEP = 60            -- level L needs STEP * L to reach L + 1
-- A level grants stat points (systems/stats.lua); it no longer adds
-- health or damage by itself (owner, 2026-12-17)
HeroLevel.WAVE_XP = 10         -- each wave held with the champion on the field
HeroLevel.VICTORY_XP = 40
HeroLevel.KILL_SHARE = 0.5     -- of a foe's worth for the killing blow; the rest
                               -- is shared by damage dealt (GameState.killXp)
HeroLevel.KILL_XP = { zombie = 3, skeleton = 3, orc = 6, necromancer = 8, dragon = 25,
    banshee = 7, goblin = 2, shaman = 7, troll = 10,
    wisp = 1, golem = 9, shard = 2, harpy = 4 }
HeroLevel.RAISED_XP = 1        -- zombies raised by a necromancer
HeroLevel.FACTION_SHARE = 0.25 -- owner, 2026-12-17: after every battle each other
                               -- champion of the faction earns this share of
                               -- the lead's experience from it

function HeroLevel.need(level)
    if level >= HeroLevel.MAX then return 0 end
    return HeroLevel.STEP * level
end

-- Total experience to stand at the start of `level`
function HeroLevel.total(level)
    local t = 0
    for l = 1, math.min(level, HeroLevel.MAX) - 1 do t = t + HeroLevel.need(l) end
    return t
end

function HeroLevel.fromXp(xp)
    xp = math.max(0, math.floor(tonumber(xp) or 0))
    local level = 1
    while level < HeroLevel.MAX and xp >= HeroLevel.need(level) do
        xp = xp - HeroLevel.need(level)
        level = level + 1
    end
    if level >= HeroLevel.MAX then return HeroLevel.MAX, 0, 0 end
    return level, xp, HeroLevel.need(level)
end


function HeroLevel.killXp(enemy)
    if not enemy then return 0 end
    if enemy.raised then return HeroLevel.RAISED_XP end
    return HeroLevel.KILL_XP[enemy.type] or 3
end

local function profile()
    local p = Save.getCurrentProfile()
    if not p then return nil end
    if type(p.heroXp) ~= "table" then p.heroXp = {} end
    return p
end

function HeroLevel.xp(heroId)
    local p = profile()
    return p and math.max(0, math.floor(tonumber(p.heroXp[heroId]) or 0)) or 0
end

function HeroLevel.level(heroId)
    return (HeroLevel.fromXp(HeroLevel.xp(heroId)))
end

function HeroLevel.bank(heroId, amount)
    local p = profile()
    if not p or not heroId then return nil end
    amount = math.max(0, math.floor(amount or 0))
    local before = HeroLevel.fromXp(p.heroXp[heroId])
    if amount > 0 then
        p.heroXp[heroId] = math.max(0, math.floor(tonumber(p.heroXp[heroId]) or 0)) + amount
        p.timestamp = os.time()
        Save.saveProfile(p, Save.activeSlot())
    end
    return before, (HeroLevel.fromXp(p.heroXp[heroId]))
end

return HeroLevel
