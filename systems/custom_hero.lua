-- The player's own champion, made in states/hero_creator.lua and kept in the
-- campaign's profile: one per campaign, remade whenever the player likes.
--
--   Custom.ID                    its champion id, "custom"
--   Custom.get([profile])        the champion, a table like those in
--                                data/heroes.lua plus custom = true, figure and
--                                shade; nil when the campaign has none. The
--                                same table until its choices change
--   Custom.build(spec)           a champion from choices, or nil
--   Custom.options(class, slot)  the abilities offered on key 1..3
--   Custom.open(factionId)       may the creator be used in this campaign?
--   Custom.due(factionId)        open, and the player has not seen it yet
--   Custom.seen()                they have now
--   Custom.save(spec)            keeps the hero; false when it cannot
--   Custom.portrait(spec)        path of the painting for those choices
--   Custom.cleanName(text)
--
-- Profile fields: customHero = { name, faction, class, sex, look, hair,
-- shade, abilities = { id, id, id } }, creatorSeen. Experience, points and
-- partners are kept under "custom" as for any champion.
-- Heroes.get and Heroes.forFaction (data/heroes.lua) ask here, so every
-- screen and battle finds the hero without knowing it was made.

local Creator = require 'data.hero_creator'

local Custom = {}

Custom.ID = "custom"

local function Save() return require 'systems.save' end

local function has(list, id)
    for _, v in ipairs(list) do if v.id == id then return true end end
    return false
end

-- Ability texts speak of "him"; a woman's read "her"
local HERS = { him = "her", his = "her", he = "she", Him = "Her", His = "Her", He = "She" }
local function hers(text)
    return (text:gsub("%a+", HERS))
end

function Custom.cleanName(text)
    text = tostring(text or ""):gsub("[^%w '%-]", "")
    text = text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s%s+", " ")
    return (text:sub(1, Creator.MAX_NAME):gsub("%s+$", ""))
end

-- The abilities offered on a key; sex "f" for texts that say "her"
function Custom.options(class, slot, sex)
    local out = {}
    for _, o in ipairs(Creator.abilities[class] and Creator.abilities[class][slot] or {}) do
        local a, by = o, nil
        if o.from then
            local h = require('data.heroes').byId[o.from]
            a, by = h.abilities[slot], h
        end
        out[#out + 1] = {
            id = a.id, name = a.name, cooldown = a.cooldown, effects = a.effects, by = by and by.name,
            description = sex == "f" and hers(a.description) or a.description,
        }
    end
    return out
end

function Custom.looks(factionId, class)
    return Creator.looks[factionId] and Creator.looks[factionId][class]
end

-- Does the faction have any class ready?
function Custom.ready(factionId)
    return Creator.looks[factionId] ~= nil and next(Creator.looks[factionId]) ~= nil
end

function Custom.figure(spec)
    return ("%s_%s_%s%d"):format(spec.faction, spec.class, spec.sex, spec.look)
end

function Custom.portrait(spec)
    return ("assets/heroes/custom/%s_%s_%s.jpg"):format(Custom.figure(spec), spec.hair, spec.shade)
end

function Custom.build(spec)
    if type(spec) ~= "table" then return nil end
    local start, looks = Creator.start[spec.class], Custom.looks(spec.faction, spec.class)
    if not start or not looks or not looks[spec.look] or not has(Creator.sexes, spec.sex)
        or not has(Creator.hair, spec.hair) or not has(Creator.shades, spec.shade) then return nil end
    local abilities = {}
    for slot = 1, 3 do
        local options = Custom.options(spec.class, slot, spec.sex)
        abilities[slot] = options[1]
        for _, a in ipairs(options) do
            if type(spec.abilities) == "table" and spec.abilities[slot] == a.id then abilities[slot] = a end
        end
    end
    local name = Custom.cleanName(spec.name)
    local attack = {}
    for k, v in pairs(start.attack) do attack[k] = v end
    return {
        id = Custom.ID, custom = true, figure = Custom.figure(spec), look = spec.look, shade = spec.shade,
        portrait = Custom.portrait(spec),
        name = name ~= "" and name or looks[spec.look], role = looks[spec.look],
        description = "Your own champion. " .. start.text,
        class = spec.class, faction = spec.faction,
        health = start.health, hold = start.hold, attack = attack, color = start.color, strike = start.strike,
        abilities = abilities,
    }
end

local function key(spec)
    if type(spec) ~= "table" then return nil end
    local a = type(spec.abilities) == "table" and spec.abilities or {}
    return table.concat({ tostring(spec.name), tostring(spec.faction), tostring(spec.class), tostring(spec.sex),
        tostring(spec.look), tostring(spec.hair), tostring(spec.shade), tostring(a[1]), tostring(a[2]), tostring(a[3]) }, "|")
end

local lastKey, lastHero
function Custom.get(profile)
    if profile then return Custom.build(profile.customHero) end
    local p = Save().getCurrentProfile()
    local k = p and key(p.customHero)
    if k ~= lastKey then lastKey, lastHero = k, k and Custom.build(p.customHero) or nil end
    return lastHero
end

function Custom.open(factionId)
    if not Custom.ready(factionId) then return false end
    local mine = Custom.get()
    if mine and mine.faction == factionId then return true end
    local level = (require('data.levels').list(factionId) or {})[Creator.OPENS_AFTER]
    return level ~= nil and Save().isLevelCompleted(level.id)
end

function Custom.due(factionId)
    local p = Save().getCurrentProfile()
    return p ~= nil and not p.creatorSeen and p.customHero == nil and Custom.open(factionId)
end

function Custom.seen()
    local p = Save().getCurrentProfile()
    if not p or p.creatorSeen then return end
    p.creatorSeen = true
    Save().saveProfile(p, Save().activeSlot())
end

-- A new hero starts level with the faction's least experienced champion, so
-- it is of use at once; a remade one keeps its experience. Points placed for
-- another class are given back.
function Custom.save(spec)
    local p = Save().getCurrentProfile()
    if not p or not Custom.build(spec) then return false end
    local old = Custom.get()
    p.heroXp = type(p.heroXp) == "table" and p.heroXp or {}
    if not old or old.faction ~= spec.faction then
        local least
        for _, h in ipairs(require('data.heroes').list) do
            if h.faction == spec.faction then
                local xp = math.max(0, math.floor(tonumber(p.heroXp[h.id]) or 0))
                least = math.min(least or xp, xp)
            end
        end
        p.heroXp[Custom.ID] = least or 0
    end
    if old and old.class ~= spec.class and type(p.heroStats) == "table" then p.heroStats[Custom.ID] = nil end
    p.customHero = {
        name = Custom.cleanName(spec.name), faction = spec.faction, class = spec.class, sex = spec.sex,
        look = spec.look, hair = spec.hair, shade = spec.shade,
        abilities = { spec.abilities[1], spec.abilities[2], spec.abilities[3] },
    }
    p.creatorSeen = true
    p.timestamp = os.time()
    return Save().saveProfile(p, Save().activeSlot())
end

return Custom
