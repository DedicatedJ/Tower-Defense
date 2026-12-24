-- Bestiary: which foes a campaign has met. A foe is met the first time it
-- shows up in a battle (GameState:noteFoe); campaigns from before this count
-- the foes of every battlefield they have won. Kept through a prestige.
-- Profile field: foesMet = { [type] = true }. Screen: states/bestiary.lua;
-- the entries are Story.bestiary, the powers Enemy.powers.
--
--   Bestiary.GROUPS             { { id, name, raids, foes = { type, ... } }, ... }
--   Bestiary.met(type)          true once met by the active campaign
--   Bestiary.count()            met, total
--   Bestiary.note(type)         a foe showed up: remember it
--   Bestiary.sync()             add what older battles show it has met

local Save = require 'systems.save'
local Campaign = require 'data.campaign'

local Bestiary = {}

Bestiary.GROUPS = {
    { id = "radiant", name = "The Restless Dead", raids = "They raid the Radiant lands.",
      foes = Campaign.ROSTERS.radiant },
    { id = "shadow", name = "The Iron Warband", raids = "They march on the Shadow lands.",
      foes = Campaign.ROSTERS.shadow },
    { id = "twilight", name = "The Feral Wilds", raids = "They roam the Twilight lands.",
      foes = Campaign.ROSTERS.twilight },
    { id = "unbound", name = "The Unbound", raids = "They come out of the Rift, from map IV on.",
      foes = Campaign.ROSTERS.unbound },
}

local function metList()
    local p = Save.getCurrentProfile()
    return p and p.foesMet or nil
end

function Bestiary.met(typeId)
    local m = metList()
    return m ~= nil and m[typeId] == true
end

function Bestiary.count()
    local n, total = 0, 0
    for _, g in ipairs(Bestiary.GROUPS) do
        for _, t in ipairs(g.foes) do
            total = total + 1
            if Bestiary.met(t) then n = n + 1 end
        end
    end
    return n, total
end

function Bestiary.note(typeId)
    local p = Save.getCurrentProfile()
    if not p or Bestiary.met(typeId) then return end
    p.foesMet = p.foesMet or {}
    p.foesMet[typeId] = true
    Save.saveProfile(p, Save.activeSlot())
end

-- The foes on every battlefield won so far, with those they raise or break into
function Bestiary.sync()
    local p = Save.getCurrentProfile()
    if not p then return end
    local Waves, Enemy = require 'data.waves', require 'systems.enemy'
    Enemy.init()
    local met, new = p.foesMet or {}, false
    local function add(t)
        if t and not met[t] then met[t], new = true, true end
    end
    for key, r in pairs(p.levelResults or {}) do
        local id = tostring(key):match("^[^@]+")
        if (r.wins or 0) > 0 and Waves.hasScript(id) then
            for w = 1, Waves.count(id) do
                for _, t in ipairs(Waves.types(id, w)) do
                    local e = Enemy.types[t]
                    add(t)
                    add(e and e.split and e.split.type)
                    add(e and e.summon and e.summon.type)
                end
            end
        end
    end
    if new then
        p.foesMet = met
        Save.saveProfile(p, Save.activeSlot())
    end
end

return Bestiary
