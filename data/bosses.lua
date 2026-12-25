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
--   speed       acts before a champion with fewer strikes per second
--               (ties to the champion; a slow cuts it)
--   armor, ward share of physical and of magic damage the boss shrugs off
--               (owner, 2026-12-17: Colossus and Grimtusk armored, the
--               Dragon warded; pick the towers to suit)
--   scene       the painted backdrop of the fight, 16:9, its floor from about
--               a third down (party feet: states/boss_fight_jrpg.lua FEET);
--               without one the map's plate stands in, darkened
--   phases      list, from full health down: { below = fraction, ... }
--               the phase starts when health drops under `below` of max
--               health (phase 1 is 1.0)
--     pool      the moves the boss picks from in secret each turn, a weighted
--               roll: a move listed twice is twice as likely (turn rules A,
--               owner 2026-12-17)
--     takenMult damage the boss takes, times
--     hitMult   the boss's hits, times
--     attackTaken the champion's Attack on the boss, times (Airborne)
--     wall      Shield Wall: the boss takes half damage until a stun or a
--               single hit of `wallBreak` or more breaks it for 2 turns
--     chip      a status the boss card shows in this phase
--     devour    entering the phase it swallows a ward (swallow)
--     heat      { from, step }: from the phase's round `from` on, its hits
--               grow by `step` of a normal one each round
--     muster    entering the phase, the adds that stand fade and this raise
--               move's adds join
--     alone     entering the phase, the adds that stand fade
--     first     the move it opens the phase with (a warned big move first)
--     cue       the sound as the phase starts, with the shared one
--     reassemble heal this fraction of max health each boss turn while
--               any add lives
--   moves       id = { name, kind, ... }
--     hit       one normal hit (mult times a normal hit)
--     double    two normal hits
--     raise     `count` adds of type `add` join (at most `cap` alive);
--               alsoHit: the boss also strikes with move `hit`
--     warn      a normal hit (none with noHit), and the big move is shown
--               for next turn (warnText: what the log says he does);
--               the boss's next turn is that big move, whatever its pool
--               or phase (a stun or freeze only puts it off)
--     open      (warn) its chest opens until the big move lands (swallow)
--     hide      (warn) the boss vanishes: hidden for the whole next round,
--               so only a standing detecting tower (BossFight.DETECTS) lets
--               anything reach it; what already burns on it burns on
--     chill     (warn) { amount, turns }: the party's Speed is cut
--     cue       the sound played as the move lands (systems/sfx.lua), in place
--               of the plain blow; a warning's cue is not its blow, unless
--               blowCue
--     target    "all": the move hits every living party member (first
--               drafts, mine: Grave Quake and Firestorm); else one member at
--               random, and a Tank on Guard covers the others
--     dmg       "magic" for a magic move (default physical): the
--               champion's Ward cuts it, else its Armor
--     big       the big move (mult, else bigMult, times a hit; Guard
--               halves it); burn: { share of a hit each turn, turns } on
--               the champion after it; empties: it also takes that share
--               of the Limit gauge and every thrall
--     drain     (hit) the member hit is drained: its next ability or tower
--               special takes one turn more to come back
--     echo      the lead's last ability, turned on the party by the boss's
--               `echo` numbers; `hit` is the move used when there is none
--   adds        id = { name, sprite, health, hitShare (as above), dmg, heal:
--               a share of the boss's max health it mends each boss turn,
--               hidden: single hits need a detecting tower, area effects do not }
--   swallow     { cap, chest, cracked }: a boss that swallows wards silences
--               one tower type for at most `cap` of the Volley; `chest` of its
--               max health in damage while the chest is open frees the ward,
--               and the big move then lands at `cracked` of its damage
--   hiddenText  what an attack finds where the hidden boss was
--   music       the fight's track (systems/music.lua; default boss_home)
--   fallCue     a sound of its own a moment after it falls
--   reward      on top of the map's normal victory payout (owner,
--               2026-12-17): { crowns, xp }; the stars come from the
--               tower defense result and are granted on the boss win

local Bosses = {}

-- A world boss's pose set: { rest = ".../rest.png", ... } plus the down pose
local function set(id, names, suffix)
    local t = { down = "sprites/bosses/" .. id .. "/down.png" }
    for _, n in ipairs(names) do t[n] = "sprites/bosses/" .. id .. "/" .. n .. suffix .. ".png" end
    return t
end
local KING = set("hollow_king", { "rest", "warn", "slam", "big", "hurt", "raise" }, "")
local RIFT = set("riftbreaker", { "rest", "warn", "slam", "big", "hurt", "devour" }, "")
local MATRON = set("veil_matron", { "rest", "warn", "slam", "big", "hurt", "raise" }, "")

Bosses.list = {
    {
        id = "bone_colossus",
        name = "Bone Colossus",
        level = "celestial_citadel",
        faction = "radiant",
        image = "sprites/bosses/bone_colossus.png",
        scene = "sprites/bosses/scenes/bone_colossus.jpg",
        style = "jrpg",   -- the console RPG layout (owner, 2026-12-17)
        -- Poses on the JRPG screen (owner, 2026-12-18): one set per phase, a
        -- later phase uses the last set at or below it. All share one canvas,
        -- so they draw at one scale. rest: between moves; warn: held until
        -- the big move lands; slam: hits and the big move; raise; hurt: a
        -- short flash when struck; mend: Reassemble and the phase 3 entrance;
        -- down: the fight won
        poses = {
            { rest = "sprites/bosses/bone_colossus/idle.png", warn = "sprites/bosses/bone_colossus/warn.png",
              slam = "sprites/bosses/bone_colossus/slam.png", raise = "sprites/bosses/bone_colossus/raise.png",
              hurt = "sprites/bosses/bone_colossus/hurt.png", mend = "sprites/bosses/bone_colossus/mend.png",
              down = "sprites/bosses/bone_colossus/down.png" },
            -- plating shed
            { rest = "sprites/bosses/bone_colossus/idle2.png", warn = "sprites/bosses/bone_colossus/warn2.png",
              slam = "sprites/bosses/bone_colossus/slam2.png", raise = "sprites/bosses/bone_colossus/raise2.png",
              hurt = "sprites/bosses/bone_colossus/hurt2.png", mend = "sprites/bosses/bone_colossus/mend.png",
              down = "sprites/bosses/bone_colossus/down.png" },
        },
        -- arrival-party balance (owner, 2026-12-18): 1650 x1.25; the default
        -- party at arrival (L4/L2) wins in 6 to 8 rounds of an average battle
        health = 2063,
        hitShare = 0.18,
        bigMult = 2.5,
        speed = 0.9,
        armor = 0.4, ward = 0.1,
        reward = { crowns = 100, xp = 150 },
        phases = {
            { below = 1.0, pool = { "slam", "raise", "slam", "warn" } },
            -- Sheds bone plating: takes 25% more damage, two hits every third turn
            { below = 0.6, takenMult = 1.25, pool = { "slam", "slam", "double", "raise", "warn" },
              enter = "sheds its bone plating" },
            -- Reassemble while a Zombie lives (no new ones: it feeds on the
            -- adds left standing); Grave Quake every 3 turns
            { below = 0.25, takenMult = 1.25, reassemble = 0.10, pool = { "slam", "warn" },
              enter = "starts to reassemble" },
        },
        moves = {
            slam = { name = "Bone Slam", kind = "hit", mult = 1, cue = "bone_slam" },
            double = { name = "Bone Slam", kind = "double", cue = "bone_slam" },
            raise = { name = "Raise Dead", kind = "raise", add = "zombie", count = 2, cap = 4 },
            warn = { name = "Bone Slam", kind = "warn", big = "quake", cue = "bone_slam", blowCue = true },
            quake = { name = "Grave Quake", kind = "big", target = "all", cue = "boss_slam" },   -- only after a warn
        },
        adds = { zombie = { name = "Zombie", sprite = "sprites/enemies/zombie.png", health = 50, hitShare = 0.03 } },
    },
    {
        id = "grimtusk",
        name = "Warlord Grimtusk",
        level = "necropolis",
        faction = "shadow",
        image = "sprites/bosses/grimtusk.png",
        scene = "sprites/bosses/scenes/grimtusk.jpg",
        style = "jrpg",
        -- Poses (owner, 2026-12-18): with the Shield Wall, then berserk with
        -- no shield. Cleave shows the Axe Blow pose
        poses = {
            { rest = "sprites/bosses/grimtusk/rest.png", warn = "sprites/bosses/grimtusk/warn.png",
              slam = "sprites/bosses/grimtusk/slam.png", hurt = "sprites/bosses/grimtusk/hurt.png",
              down = "sprites/bosses/grimtusk/down.png" },
            { rest = "sprites/bosses/grimtusk/rest2.png", warn = "sprites/bosses/grimtusk/warn2.png",
              slam = "sprites/bosses/grimtusk/slam2.png", raise = "sprites/bosses/grimtusk/raise2.png",
              hurt = "sprites/bosses/grimtusk/hurt2.png", down = "sprites/bosses/grimtusk/down.png" },
        },
        health = 1064,   -- 950 x1.12, arrival-party balance (owner, 2026-12-18)
        hitShare = 0.33,
        bigMult = 2,
        speed = 1.35,
        armor = 0.35, ward = 0.1,
        wallBreak = 150,
        reward = { crowns = 100, xp = 150 },
        phases = {
            -- Shield Wall up; War Cry every third turn
            { below = 1.0, wall = true, pool = { "axe", "axe", "warcry" } },
            -- Berserk: no shield, harder hits, calls a Shaman who mends him
            { below = 0.5, hitMult = 1.3, chip = "BERSERK", pool = { "call", "axe", "axe", "warcry" },
              enter = "goes berserk and throws down his shield" },
        },
        moves = {
            axe = { name = "Axe Blow", kind = "hit", mult = 1 },
            warcry = { name = "War Cry", kind = "warn", noHit = true, big = "cleave", warnText = "lets out a War Cry",
                       cue = "orc_roar" },
            cleave = { name = "Cleave", kind = "big", mult = 2, cue = "boss_slam" },   -- only after a War Cry: his next hit deals double
            call = { name = "Call the Shaman", kind = "raise", add = "shaman", count = 1, cap = 1, alsoHit = true,
                     hit = "axe", verb = "answers" },
        },
        adds = { shaman = { name = "Orc Shaman", sprite = "sprites/enemies/shaman.png", health = 80, hitShare = 0.055, dmg = "magic",
                            heal = 0.03 } },
    },
    {
        id = "elder_dragon",
        name = "Elder Dragon",
        level = "nexus_of_balance",
        faction = "twilight",
        image = "sprites/bosses/elder_dragon.png",
        scene = "sprites/bosses/scenes/elder_dragon.jpg",
        style = "jrpg",
        -- Poses (owner, 2026-12-18): on the ground, airborne, landed and
        -- enraged. Claw and Tail Sweep show the slam pose; Firestorm its own
        poses = {
            { rest = "sprites/bosses/elder_dragon/rest.png", slam = "sprites/bosses/elder_dragon/slam.png",
              hurt = "sprites/bosses/elder_dragon/hurt.png", down = "sprites/bosses/elder_dragon/down.png" },
            { rest = "sprites/bosses/elder_dragon/rest2.png", warn = "sprites/bosses/elder_dragon/warn2.png",
              slam = "sprites/bosses/elder_dragon/slam2.png", big = "sprites/bosses/elder_dragon/big2.png",
              hurt = "sprites/bosses/elder_dragon/hurt2.png", down = "sprites/bosses/elder_dragon/down.png" },
            { rest = "sprites/bosses/elder_dragon/rest3.png", slam = "sprites/bosses/elder_dragon/slam3.png",
              raise = "sprites/bosses/elder_dragon/raise3.png", hurt = "sprites/bosses/elder_dragon/hurt3.png",
              down = "sprites/bosses/elder_dragon/down.png" },
        },
        -- Twilight raised through the dragon's numbers (owner, 2026-12-17)
        -- 1225 x1.25, arrival-party balance (owner, 2026-12-18); 1225 after the
        -- stat weights, 1200 before (owner, 2026-12-17)
        health = 1531,
        hitShare = 0.15,
        bigMult = 2.5,
        speed = 1.6,
        armor = 0.1, ward = 0.4,
        reward = { crowns = 100, xp = 150 },
        phases = {
            { below = 1.0, pool = { "claw", "claw", "sweep" } },
            -- Airborne: Attack deals half; Firestorm every third turn
            { below = 0.65, attackTaken = 0.5, chip = "AIRBORNE", pool = { "claw", "breath" }, enter = "takes to the air",
              cue = "dragon_roar" },
            -- Lands, enraged: harder hits; Wisps swarm in every 2 turns
            { below = 0.30, hitMult = 1.25, chip = "ENRAGED", pool = { "swarm", "claw" }, enter = "lands, enraged",
              cue = "dragon_roar" },
        },
        moves = {
            claw = { name = "Claw", kind = "hit", mult = 1 },
            sweep = { name = "Tail Sweep", kind = "hit", mult = 1.4 },
            breath = { name = "Draws Breath", kind = "warn", noHit = true, big = "firestorm", warnText = "draws breath" },
            firestorm = { name = "Firestorm", kind = "big", target = "all", dmg = "magic", burn = { share = 0.25, turns = 2 },
                          cue = "dragon_fire" },
            swarm = { name = "Wisp Swarm", kind = "raise", add = "wisp", count = 3, cap = 6, alsoHit = true,
                      hit = "claw", verb = "swarm in" },
        },
        adds = { wisp = { name = "Wisp", sprite = "sprites/enemies/wisp.png", health = 30, hitShare = 0.015, dmg = "magic" } },
    },
    {
        -- Map 9 for every faction (moves owner, 2026-12-16; numbers owner,
        -- 2026-12-24: tuned by tests/matron.lua at L10/L5 with 32 towers).
        -- Ward stays 0: Shadow's whole armory is magic.
        id = "veil_matron",
        name = "Veil Matron",
        level = "world_veiled_heights",
        faction = "world",
        image = "sprites/bosses/veil_matron.png",
        scene = "sprites/bosses/scenes/veil_matron.jpg",
        style = "jrpg",
        music = "boss_world",
        poses = { MATRON, MATRON, set("veil_matron", { "rest", "warn", "slam", "big", "hurt" }, "3") },
        health = 3800,
        hitShare = 0.22,
        bigMult = 2.5,
        speed = 1.2,
        armor = 0.4,
        ward = 0,
        hiddenText = "only snow",
        reward = { crowns = 200, xp = 300 },
        phases = {
            { below = 1.0, pool = { "lash", "lash", "shroud" } },
            { below = 0.6, pool = { "lash", "call", "shroud" }, enter = "calls her lost company" },
            { below = 0.3, hitMult = 1.75, pool = { "chill" }, chip = "Torn veils", enter = "tears her veils" },
        },
        moves = {
            lash = { name = "Veil Lash", kind = "hit", mult = 1 },
            shroud = { name = "Shroud", kind = "warn", noHit = true, hide = true, big = "embrace",
                       warnText = "fades into the snow", cue = "veil_fade" },
            chill = { name = "Chill", kind = "warn", hide = true, chill = { amount = 0.4, turns = 2 }, dmg = "magic",
                      big = "embrace", warnText = "fades into the snow", cue = "veil_fade" },
            embrace = { name = "Frost Embrace", kind = "big", dmg = "magic", cue = "ice_strike" },
            call = { name = "Call the Company", kind = "raise", add = "wraith", count = 2, cap = 2, hit = "lash",
                     verb = "answer" },
        },
        adds = { wraith = { name = "Wraith", sprite = "sprites/enemies/wraith.png", health = 100, hitShare = 0.03,
                            dmg = "magic", hidden = true } },
    },
    {
        -- Map 12 for every faction (each phase shuts off part of the Volley:
        -- owner, 2026-12-16; moves and numbers owner, 2026-12-24: tuned by
        -- tests/riftbreaker.lua at L10/L6 with 50 towers). Ward stays 0:
        -- Shadow's whole armory is magic.
        id = "riftbreaker",
        name = "Riftbreaker",
        level = "world_broken_wardline",
        faction = "world",
        image = "sprites/bosses/riftbreaker.png",
        scene = "sprites/bosses/scenes/riftbreaker.jpg",
        style = "jrpg",
        music = "boss_world",
        poses = { RIFT, RIFT, set("riftbreaker", { "rest", "warn", "slam", "big", "hurt" }, "3") },
        health = 4300,
        hitShare = 0.19,
        bigMult = 1.6,
        speed = 0.7,
        armor = 0.4,
        ward = 0,
        swallow = { cap = 0.5, chest = 0.08, cracked = 0.5 },
        reward = { crowns = 250, xp = 400 },
        phases = {
            { below = 1.0, devour = true, pool = { "ram", "ram", "flare" } },
            { below = 0.6, devour = true, pool = { "ram", "twin", "flare" }, enter = "burns hotter" },
            { below = 0.3, devour = true, hitMult = 1.1, heat = { from = 4, step = 0.5 },
              pool = { "ram", "twin", "flare", "flare" }, chip = "White-hot", enter = "burns white-hot" },
        },
        moves = {
            ram = { name = "Ram", kind = "hit", mult = 1 },
            twin = { name = "Twin Rams", kind = "double" },
            flare = { name = "Flare", kind = "warn", noHit = true, open = true, big = "wardbreak",
                      warnText = "flares white", cue = "furnace_flare" },
            wardbreak = { name = "Wardbreak", kind = "big", target = "all", cue = "boss_slam" },
        },
        adds = {},
    },
    {
        -- Map 15 for every faction (moves and lines from the lore bible,
        -- numbers and the Echo's effects drafted; owner, 2026-12-24: tuned by
        -- tests/hollow_king.lua at L10/L7 with 55 towers). Ward stays 0:
        -- Shadow's whole armory is magic.
        id = "hollow_king",
        name = "Hollow King",
        level = "world_hollow_throne",
        faction = "world",
        image = "sprites/bosses/hollow_king.png",
        scene = "sprites/bosses/scenes/hollow_king.jpg",
        style = "jrpg",
        music = "boss_king",
        fallCue = "crown_drop",
        poses = { KING, KING, KING, set("hollow_king", { "rest", "warn", "slam", "big", "hurt" }, "4") },
        health = 4600,
        hitShare = 0.17,
        bigMult = 2.3,
        speed = 1.0,
        armor = 0.4,
        ward = 0,
        -- the Echo, times a hit: `all` on everyone for area and multi-target
        -- damage, `one` on a member for a single big hit, `burn` a turn; slow
        -- cuts the party's Speed, exposed is what it takes, rage his hits,
        -- mend a share of his health, ward what he shrugs off; again: the
        -- same ability twice running
        echo = { all = 0.6, one = 1.4, burn = 0.15, slow = 0.3, exposed = 1.25, rage = 1.25, mend = 0.04, ward = 0.3,
                 again = 2, thrall = "zombie" },
        reward = { crowns = 300, xp = 500 },
        phases = {
            { below = 1.0, muster = "dead", pool = { "touch", "touch", "dead", "open" }, chip = "The Dead" },
            { below = 0.8, muster = "warband", pool = { "touch", "touch", "warband", "open" }, chip = "The Warband",
              enter = "calls the Iron Warband" },
            { below = 0.6, muster = "wild", pool = { "touch", "touch", "wild", "open" }, chip = "The Wild",
              enter = "calls the Feral Wilds" },
            { below = 0.4, alone = true, first = "echo", hitMult = 1.1, pool = { "echo", "echo", "echo", "open" },
              chip = "The Hollow", enter = "stands alone" },
        },
        moves = {
            touch = { name = "Hollow Touch", kind = "hit", dmg = "magic", drain = true },
            dead = { name = "Call the Dead", kind = "raise", add = "zombie", count = 2, cap = 3, hit = "touch" },
            warband = { name = "Call the Warband", kind = "raise", add = "shaman", count = 1, cap = 2, hit = "touch",
                        verb = "answer" },
            wild = { name = "Call the Wild", kind = "raise", add = "wisp", count = 3, cap = 6, hit = "touch",
                     verb = "swarm in" },
            open = { name = "Opens His Hands", kind = "warn", noHit = true, big = "emptying", warnText = "opens his hands",
                     cue = "veil_fade" },
            emptying = { name = "The Emptying", kind = "big", target = "all", dmg = "magic", empties = 0.5, cue = "void_pull" },
            echo = { name = "Echo", kind = "echo", dmg = "magic", hit = "touch" },
        },
        adds = {
            zombie = { name = "Zombie", sprite = "sprites/enemies/zombie.png", health = 110, hitShare = 0.04 },
            shaman = { name = "Orc Shaman", sprite = "sprites/enemies/shaman.png", health = 160, hitShare = 0.05, dmg = "magic",
                       heal = 0.02 },
            wisp = { name = "Wisp", sprite = "sprites/enemies/wisp.png", health = 60, hitShare = 0.02, dmg = "magic" },
        },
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
