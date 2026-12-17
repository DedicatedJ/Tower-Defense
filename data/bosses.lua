-- Boss fights (docs/DESIGN.md section 6): which map ends in a boss, and the
-- boss's numbers. systems/boss_fight.lua runs the fight from this table;
-- states/boss_fight.lua draws it.
--
-- The Bone Colossus numbers were tuned by the tests and approved by the
-- owner (2026-12-17). A turn is about 10 seconds of battle.
--
--   level       data/levels.lua id the boss ends
--   health      boss health
--   hitShare    a normal hit, as a share of the fighting champion's health
--               at level 5 (owner: "about 15% of a mid-level champion's
--               health"; read per champion, so a level 1 champion feels it
--               more and a level 10 one less)
--   bigMult     the big move, times a normal hit (Guard halves it)
--   phases      list, from full health down: { below = fraction, ... }
--               the phase starts when health drops under `below` of max
--               health (phase 1 is 1.0)
--     cycle     the boss's turns in order, repeated: move ids
--     takenMult damage the boss takes, times
--     reassemble heal this fraction of max health each boss turn while
--               any add lives
--   moves       id = { name, kind, ... }
--     hit       one normal hit (mult times a normal hit)
--     double    two normal hits
--     raise     `count` adds join (at most `cap` alive)
--     warn      a normal hit, and the big move is shown for next turn;
--               the boss's next turn is that big move, whatever its cycle
--               or phase (a stun or freeze only puts it off)
--     big       the big move (bigMult times a hit; Guard halves it)
--   add         the adds: { name, sprite, health, hitShare (as above) }
--   reward      on top of the map's normal victory payout (owner,
--               2026-12-17): { crowns, xp }; the stars come from the
--               tower defense result and are granted on the boss win

local Bosses = {}

Bosses.list = {
    {
        id = "bone_colossus",
        name = "Bone Colossus",
        level = "celestial_citadel",
        faction = "radiant",
        image = "sprites/bosses/bone_colossus.png",
        health = 3000,
        hitShare = 0.12,
        bigMult = 2.5,
        reward = { crowns = 100, xp = 150 },
        phases = {
            { below = 1.0, cycle = { "slam", "raise", "slam", "warn" } },
            -- Sheds bone plating: takes 25% more damage, two hits every third turn
            { below = 0.6, takenMult = 1.25, cycle = { "slam", "slam", "double", "raise", "warn" },
              enter = "sheds its bone plating" },
            -- Reassemble while a Zombie lives (no new ones: it feeds on the
            -- adds left standing); Grave Quake every 3 turns
            { below = 0.25, takenMult = 1.25, reassemble = 0.10, cycle = { "slam", "warn" },
              enter = "starts to reassemble" },
        },
        moves = {
            slam = { name = "Bone Slam", kind = "hit", mult = 1 },
            double = { name = "Bone Slam", kind = "double" },
            raise = { name = "Raise Dead", kind = "raise", count = 2, cap = 4 },
            warn = { name = "Bone Slam", kind = "warn", big = "quake" },
            quake = { name = "Grave Quake", kind = "big" },   -- only after a warn
        },
        add = { id = "zombie", name = "Zombie", sprite = "sprites/enemies/zombie.png", health = 50, hitShare = 0.02 },
    },
}

Bosses.byId, Bosses.byLevel = {}, {}
for _, b in ipairs(Bosses.list) do
    Bosses.byId[b.id] = b
    Bosses.byLevel[b.level] = b
end

-- The boss that ends this level, or nil
function Bosses.forLevel(levelId)
    return levelId and Bosses.byLevel[levelId] or nil
end

return Bosses
