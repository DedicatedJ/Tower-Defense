-- Role bonus objectives (docs/DESIGN.md section 5): one optional task on some
-- battlefields. It pays a fourth star and extra crowns and never blocks a
-- win. Rules: systems/objective.lua. The maps are the lore bible's suggested
-- placement (2, 5, 8, 10, 11, 13, 14; none on boss maps, no Damage task
-- before map 10); the numbers are first drafts (mine), tuned with the bot.
--
--   mark  the first `foe` of wave `wave` comes with `health` times its
--         health; kill it before it reaches the keep        (Damage)
--   ally  a wardkeeper with `health` stands at the road's edge; foes strike
--         them in passing; be alive at the victory           (Healer, Bard)
--         Between waves they may be sent a few units along the road; the
--         health is set for the best post in that range
--   gate  from wave `wave` on, a clock runs to `seconds`: at full speed
--         while the champion holds a foe at the gate, four times slower in
--         a wave of which nobody on foot has got past it yet. It never
--         runs back                                          (Tank)
-- at = units of road left to the keep, measured along road `road` (1).
-- side = 1 or -1: which edge of the road the ally stands at.

local Objectives = {}

Objectives.CROWNS = 30 -- on top of the star's own crowns (Treasury.PER_STAR)

Objectives.ROLES = { mark = "Damage", ally = "Healer or Bard", gate = "Tank" }

Objectives.list = {
    crystal_spires = { kind = "ally", at = 13, side = 1, health = 800 },
    cinder_flats = { kind = "gate", at = 12, wave = 8, seconds = 60 },

    obsidian_caves = { kind = "ally", at = 21, side = 1, health = 250 },
    fenwatch_crossing = { kind = "gate", at = 14, wave = 8, seconds = 60 },

    ethereal_ruins = { kind = "ally", at = 13, side = 1, health = 550 },
    rimeglass_ford = { kind = "gate", at = 14, wave = 8, seconds = 60 },

    world_wilderness = { kind = "gate", at = 14, wave = 8, seconds = 60 },
    world_cinder_fields = { kind = "mark", wave = 11, foe = "voidplate", health = 4 },
    world_cairn_of_kings = { kind = "ally", at = 26, side = 1, health = 250 },
    world_reedwater_causeway = { kind = "ally", at = 10, side = 1, health = 600 },
    world_drowned_streets = { kind = "mark", wave = 13, foe = "brood_mother", health = 4 },
}

function Objectives.get(levelId)
    return Objectives.list[tostring(levelId)]
end

-- One line for the battlefield card and the Victory scroll
function Objectives.text(levelId)
    local o = Objectives.get(levelId)
    if not o then return nil end
    if o.kind == "mark" then
        return "Slay the marked " .. require('systems.enemy').types[o.foe].name .. " of wave " .. o.wave
    elseif o.kind == "ally" then
        return "Keep the wardkeeper alive"
    end
    return "From wave " .. o.wave .. ", hold the gate " .. o.seconds .. " seconds"
end

return Objectives
