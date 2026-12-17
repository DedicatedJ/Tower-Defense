-- The boss fight party (docs/DESIGN.md section 6, owner 2026-12-17): the
-- lead champion, a partner and one standing tower.
--
--   Party.candidates(leadId)  champions who can partner the lead: the lead's
--                             faction, the lead left out (mine)
--   Party.default(leadId)     the default partner: a Tank lead gets the
--                             faction's Healer, else its Bard; any other lead
--                             gets the faction's Tank; with none of those,
--                             the first other faction champion
--   Party.pick(leadId)        the partner the player picked last for this lead
--                             (profile: partners), else the default
--   Party.remember(leadId, partnerId)
--   Party.spec(heroId)        { hero, level, spent } for BossFight.new: the
--                             champion's own level; Auto (Stats.isAuto) fights
--                             with a plain build for it, else its placed points

local Heroes = require 'data.heroes'
local HeroLevel = require 'systems.hero_level'
local Stats = require 'systems.stats'

local Party = {}

local function profile()
    local ok, Save = pcall(require, 'systems.save')
    if not ok then return nil, nil end
    return Save.getCurrentProfile and Save.getCurrentProfile(), Save
end

function Party.candidates(leadId)
    local lead = Heroes.get(leadId)
    if not lead then return {} end
    local out = {}
    for _, h in ipairs(Heroes.forFaction(lead.faction)) do
        if h.id ~= lead.id then out[#out + 1] = h.id end
    end
    return out
end

function Party.default(leadId)
    local lead = Heroes.get(leadId)
    if not lead then return nil end
    local list = Party.candidates(leadId)
    local want = lead.class == "tank" and { "healer", "bard" } or { "tank" }
    for _, class in ipairs(want) do
        for _, id in ipairs(list) do
            if Heroes.get(id).class == class then return id end
        end
    end
    return list[1]
end

function Party.pick(leadId)
    local p = profile()
    local saved = p and type(p.partners) == "table" and p.partners[leadId]
    if saved then
        for _, id in ipairs(Party.candidates(leadId)) do
            if id == saved then return saved end
        end
    end
    return Party.default(leadId)
end

function Party.remember(leadId, partnerId)
    local p, Save = profile()
    if not p then return false end
    if type(p.partners) ~= "table" then p.partners = {} end
    p.partners[leadId] = partnerId
    p.timestamp = os.time()
    Save.saveProfile(p, Save.activeSlot())
    return true
end

function Party.spec(heroId)
    local hero = Heroes.get(heroId)
    if not hero then return nil end
    local level = HeroLevel.level(heroId)
    local spent
    if Stats.isAuto(heroId) then
        spent = Stats.autoSpend(hero, level)
    else
        spent = Stats.spent(heroId)
        if Stats.total(spent) > Stats.points(level) then spent = Stats.autoSpend(hero, level) end
    end
    return { hero = heroId, level = level, spent = spent }
end

return Party
