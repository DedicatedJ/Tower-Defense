local Tower = {
    types = {}
}

-- Dependencies
local Timer = require 'libs.hump.timer'

-- Tower class
local TowerInstance = {}
TowerInstance.__index = TowerInstance

-- Initialize the tower data
function Tower.init()
    if Tower.initialized then return end
    
    -- Initialize tower data by faction
    Tower.HUMAN = {
        archer_tower = {
            id = "archer_tower",
            name = "Archer Tower",
            description = "Basic tower with arrows",
            faction = "human",
            cost = 100,
            damage = 15,
            range = 150,
            attackSpeed = 1.0,
            projectileType = "arrow",
            sprite = "sprites/towers/archer.png"
        },
        cannon_tower = {
            id = "cannon_tower",
            name = "Cannon Tower",
            description = "Slow but powerful tower",
            faction = "human",
            cost = 150,
            damage = 40,
            range = 120,
            attackSpeed = 2.0,
            projectileType = "cannonball",
            sprite = "sprites/towers/cannon.png"
        },
        -- Radiant faction towers
        holy_guardian = {
            id = "holy_guardian",
            name = "Holy Guardian",
            description = "Blesses nearby towers: +15% damage, and sappers disable them half as long",
            faction = "human",
            cost = 175,
            damage = 14,
            range = 130,
            attackSpeed = 1.1,
            projectileType = "holy",
            sprite = "sprites/towers/holy_guardian.png",
            special = { aura = 0.15, auraRange = 120 }
        },
        light_bringer = {
            id = "light_bringer",
            name = "Light Bringer",
            description = "Long sight; every 4th shot smites. Sees hidden foes",
            faction = "human",
            cost = 160,
            damage = 18,
            range = 210,
            attackSpeed = 1.1,
            projectileType = "light",
            sprite = "sprites/towers/light_bringer.png",
            special = { smiteEvery = 4, smiteMult = 2.5, detects = true }
        }
    }
    
    Tower.ELF = {
        magic_tower = {
            id = "magic_tower",
            name = "Magic Tower",
            description = "Deals magic damage to enemies",
            faction = "elf",
            cost = 125,
            damage = 20,
            range = 180,
            attackSpeed = 1.2,
            projectileType = "magic",
            sprite = "sprites/towers/magic.png"
        },
        frost_tower = {
            id = "frost_tower", 
            name = "Frost Tower",
            description = "Slows enemies with frost magic",
            faction = "elf",
            cost = 175,
            damage = 10,
            range = 150,
            attackSpeed = 1.0,
            projectileType = "frost",
            sprite = "sprites/towers/frost.png",
            special = {
                slowAmount = 0.5,
                slowDuration = 3.0
            }
        },
        -- Shadow faction towers
        soul_harvester = {
            id = "soul_harvester",
            name = "Soul Harvester",
            description = "Foes slain in its reach pay +2 gold. Sees hidden foes",
            faction = "elf",
            cost = 150,
            damage = 12,
            range = 140,
            attackSpeed = 0.9,
            projectileType = "soul",
            sprite = "sprites/towers/soul_harvester.png",
            special = { soulBounty = 2, detects = true }
        },
        void_walker = {
            id = "void_walker",
            name = "Void Walker",
            description = "Blights foes and slows them",
            faction = "elf",
            cost = 200,
            damage = 14,
            range = 160,
            attackSpeed = 1.2,
            projectileType = "void",
            sprite = "sprites/towers/void_walker.png",
            special = { dotDamage = 6, dotDuration = 3, slowAmount = 0.25, slowDuration = 1.5 }
        }
    }
    
    Tower.DWARF = {
        crossbow_tower = {
            id = "crossbow_tower",
            name = "Crossbow Tower",
            description = "Rapid fire tower",
            faction = "dwarf",
            cost = 125,
            damage = 8,
            range = 130,
            attackSpeed = 0.5,
            projectileType = "bolt",
            sprite = "sprites/towers/crossbow.png"
        },
        bombard_tower = {
            id = "bombard_tower",
            name = "Bombard Tower",
            description = "Area damage tower",
            faction = "dwarf",
            cost = 200,
            damage = 35,
            range = 120,
            attackSpeed = 2.5,
            projectileType = "bomb",
            sprite = "sprites/towers/bombard.png",
            special = {
                aoeRadius = 60,
                aoeDamageMultiplier = 0.5
            }
        },
        -- Twilight faction towers
        balance_keeper = {
            id = "balance_keeper",
            name = "Balance Keeper",
            description = "Double damage to foes above 70% health. Sees hidden foes",
            faction = "dwarf",
            cost = 190,
            damage = 18,
            range = 150,
            attackSpeed = 1.0,
            projectileType = "balance",
            sprite = "sprites/towers/balance_keeper.png",
            special = { healthyMult = 2, healthyAt = 0.7, detects = true }
        },
        harmony_weaver = {
            id = "harmony_weaver",
            name = "Harmony Weaver",
            description = "Shots chain to 2 more foes",
            faction = "dwarf",
            cost = 220,
            damage = 14,
            range = 160,
            attackSpeed = 1.1,
            projectileType = "harmony",
            sprite = "sprites/towers/harmony_weaver.png",
            special = { chain = 2, chainRange = 90, chainFalloff = 0.7 }
        }
    }
    
    -- Create default sprites for towers without images
    Tower.sprites = {}
    for _, faction in pairs({Tower.HUMAN, Tower.ELF, Tower.DWARF}) do
        for id, tower in pairs(faction) do
            Tower.sprites[id] = Tower.createDefaultSprite(tower)
        end
    end

    -- Painted sprites (see art/README.md), loaded once and shared by every
    -- instance. Towers without a file keep the generated default above.
    Tower.images = {}
    for _, faction in pairs({Tower.HUMAN, Tower.ELF, Tower.DWARF}) do
        for id, tower in pairs(faction) do
            if type(tower.sprite) == "string" and love.filesystem.getInfo(tower.sprite) then
                local ok, img = pcall(love.graphics.newImage, tower.sprite, { mipmaps = true })
                if ok then
                    img:setFilter("linear", "linear")
                    img:setMipmapFilter("linear")
                    Tower.images[id] = img
                else
                    print("WARNING: Failed to load tower sprite: " .. tower.sprite)
                end
            end
        end
    end

    Tower.initialized = true
end

-- Create a default sprite for a tower
function Tower.createDefaultSprite(tower)
    -- Create a new canvas for the tower sprite
    local size = 32
    local canvas = love.graphics.newCanvas(size, size)
    
    -- Set color based on tower faction
    local color = {0.5, 0.5, 0.5} -- Default gray
    if tower.faction == "human" then
        color = {0.9, 0.7, 0.4} -- Gold/brown for human
    elseif tower.faction == "elf" then
        color = {0, 0.8, 0.5} -- Green for elf
    elseif tower.faction == "dwarf" then
        color = {0.6, 0.4, 0.2} -- Brown for dwarf
    end
    
    -- Draw to canvas
    love.graphics.setCanvas(canvas)
    love.graphics.clear(0, 0, 0, 0)
    
    -- Base
    love.graphics.setColor(color[1] * 0.7, color[2] * 0.7, color[3] * 0.7)
    love.graphics.rectangle("fill", 4, 4, 24, 24)
    
    -- Tower top
    love.graphics.setColor(color)
    love.graphics.rectangle("fill", 8, 0, 16, 16)
    
    -- Outline
    love.graphics.setColor(0, 0, 0)
    love.graphics.rectangle("line", 4, 4, 24, 24)
    love.graphics.rectangle("line", 8, 0, 16, 16)
    
    -- Identifier based on attack type
    if tower.projectileType == "arrow" or tower.projectileType == "bolt" then
        -- Draw bow-like shape
        love.graphics.setColor(0.8, 0.6, 0.3)
        love.graphics.line(14, 4, 18, 4)
        love.graphics.line(14, 4, 14, 12)
        love.graphics.line(18, 4, 18, 12)
    elseif tower.projectileType == "cannonball" or tower.projectileType == "bomb" then
        -- Draw cannon-like shape
        love.graphics.setColor(0.3, 0.3, 0.3)
        love.graphics.rectangle("fill", 10, 8, 12, 8)
    elseif tower.projectileType == "magic" or tower.projectileType == "frost" then
        -- Draw crystal-like shape
        love.graphics.setColor(0.8, 0.8, 1.0)
        love.graphics.polygon("fill", 16, 4, 12, 10, 20, 10)
    end
    
    -- Reset canvas
    love.graphics.setCanvas()
    
    return canvas
end

-- Create a new tower instance standing at (x, y), world px (its center)
function Tower.create(towerType, x, y)
    if not Tower.initialized then
        Tower.init()
    end
    
    print(("Creating tower: %s at %d,%d"):format(tostring(towerType), x, y))
    
    -- Find tower data
    local towerData = nil
    
    -- Search through all factions
    for _, faction in pairs({Tower.HUMAN, Tower.ELF, Tower.DWARF}) do
        for id, tower in pairs(faction) do
            if id == towerType or tower.id == towerType then
                towerData = tower
                break
            end
        end
        if towerData then break end
    end
    
    if not towerData then
        print("ERROR: Invalid tower type: " .. tostring(towerType))
        -- Use basic archer as fallback
        towerData = Tower.HUMAN.archer_tower
    end
    
    -- Clone the tower data
    local instance = {}
    for k, v in pairs(towerData) do
        instance[k] = v
    end
    
    -- Set instance-specific properties
    instance.x = x
    instance.y = y
    instance.level = 1
    instance.aim = "first"   -- targeting priority (Tower.AIMS)
    instance.target = nil
    instance.cooldown = 0

    -- Runtime state used by TowerInstance:update/attack/getInfo
    instance.timer = Timer.new()
    instance.attackTimer = 0
    instance.appliedUpgrades = {}
    instance.buffs = {}
    instance.upgradeLevel = 0
    instance.projectileSpeed = instance.projectileSpeed or 300

    -- Flatten `special` (slow, AOE, ...) into the fields projectiles read
    if type(towerData.special) == "table" then
        for k, v in pairs(towerData.special) do
            if instance[k] == nil then
                instance[k] = v
            end
        end
    end

    -- Painted sprite if one was loaded in Tower.init, else the generated default
    instance.painted = Tower.images and Tower.images[instance.id] ~= nil
    instance.spriteImg = (Tower.images and Tower.images[instance.id])
        or (Tower.sprites and Tower.sprites[instance.id])
    
    -- Mix in tower instance methods
    for k, v in pairs(TowerInstance) do
        instance[k] = v
    end
    
    print("Tower created successfully")
    return instance
end

-- Tower instance methods

-- Where the tower stands (world px)
function TowerInstance:getCenter()
    return self.x, self.y
end

-- Update tower logic.
-- gameState must provide: towers, enemies, projectiles, effects (lists).
-- Enemies must provide: x, y (center), radius, dead, reachedEnd,
-- takeDamage(amount), applySlow(amount, duration), applyDot(damage, duration).
function TowerInstance:update(dt, gameState)
    -- Update timer
    self.timer:update(dt)

    if self.shotAge then
        self.shotAge = self.shotAge + dt
        if self.shotAge >= Tower.SHOT_TIME then self.shotAge = nil end
    end

    -- Get world position
    local x, y = self:getCenter()
    
    -- Calculate total stats with upgrades and buffs
    local totalDamage = self.damage
    local totalRange = self.range
    local totalAttackSpeed = self.attackSpeed
    
    -- Apply upgrades
    for _, upgrade in ipairs(self.appliedUpgrades) do
        if upgrade.damageMod then
            totalDamage = totalDamage * upgrade.damageMod
        end
        if upgrade.rangeMod then
            totalRange = totalRange * upgrade.rangeMod
        end
        if upgrade.attackSpeedMod then
            totalAttackSpeed = totalAttackSpeed / upgrade.attackSpeedMod
        end
    end
    
    -- Apply buffs
    for _, buff in pairs(self.buffs) do
        if buff.damageMod then
            totalDamage = totalDamage * buff.damageMod
        end
        if buff.rangeMod then
            totalRange = totalRange * buff.rangeMod
        end
        if buff.attackSpeedMod then
            totalAttackSpeed = totalAttackSpeed / buff.attackSpeedMod
        end
    end
    
    -- Support towers give buffs to nearby towers
    if self.supportType then
        local buffRange = self.buffRange
        
        -- Apply upgrade modifiers to buff range
        for _, upgrade in ipairs(self.appliedUpgrades) do
            if upgrade.buffRangeMod then
                buffRange = buffRange * upgrade.buffRangeMod
            end
        end
        
        -- Calculate buff amount
        local buffAmount = self.buffAmount
        for _, upgrade in ipairs(self.appliedUpgrades) do
            if upgrade.buffMod then
                buffAmount = buffAmount * upgrade.buffMod
            end
        end
        
        -- Apply buffs to nearby towers
        for _, tower in ipairs(gameState.towers) do
            if tower ~= self then
                local towerX, towerY = tower:getCenter()
                
                local dist = math.sqrt((x - towerX)^2 + (y - towerY)^2)
                if dist <= buffRange then
                    -- Apply buff
                    tower.buffs["buff:" .. self.id .. ":" .. self.x .. ":" .. self.y] = {
                        source = self,
                        damageMod = 1 + buffAmount,
                        duration = 0.5  -- Refresh every 0.5 seconds
                    }
                end
            end
        end
        
        return -- Support towers don't attack
    end
    
    -- Holy Guardian: towers in reach deal more damage while it stands
    if self.aura and self.aura > 0 then
        local reach = self.auraRange or 120
        for _, tower in ipairs(gameState.towers or {}) do
            if tower ~= self and tower.buffs then
                local tx, ty = tower:getCenter()
                if (x - tx)^2 + (y - ty)^2 <= reach * reach then
                    tower.buffs["aura:" .. self.x .. ":" .. self.y] = {
                        source = self, aura = true,
                        damageMod = 1 + self.aura,
                        duration = 0.5
                    }
                end
            end
        end
    end

    self:shareAura(gameState, x, y)

    -- Update attack timer
    self.attackTimer = self.attackTimer - dt
    
    -- Clean up expired buffs
    for id, buff in pairs(self.buffs) do
        buff.duration = buff.duration - dt
        if buff.duration <= 0 then
            self.buffs[id] = nil
        end
    end
    
    -- Reach with upgrades and buffs (detection reads it: GameState:updateStealth)
    self.currentRange = totalRange

    -- Pick a target every frame by this tower's aim (Tower.AIMS)
    self.target = self:pickTarget(gameState.enemies, x, y, totalRange)

    -- Scorched by dragon fire or sapped by a Rift Sapper: no shots until
    -- it passes (both clocks run at once)
    local silenced = (self.scorched or 0) > 0 or (self.sapped or 0) > 0
    if (self.scorched or 0) > 0 then self.scorched = math.max(0, self.scorched - dt) end
    if (self.sapped or 0) > 0 then self.sapped = math.max(0, self.sapped - dt) end
    if silenced then return end

    -- Attack if we have a target and the timer is up
    if self.target and self.attackTimer <= 0 then
        self:attack(gameState)
        self.attackTimer = totalAttackSpeed
    end
end

-- What a rank III path spreads around the tower (data/tower_tiers.lua):
-- Bastion's ward, Beacon's reach, Sanctuary's slow. Two of the same path
-- count once
function TowerInstance:shareAura(gameState, x, y)
    if not (self.ward or self.rangeAura or self.auraSlow) then return end
    local reach2 = (self.auraRange or 120) ^ 2
    if self.ward or self.rangeAura then
        for _, tower in ipairs(gameState.towers or {}) do
            local tx, ty = tower:getCenter()
            if tower.buffs and (x - tx)^2 + (y - ty)^2 <= reach2 then
                if self.ward then tower.buffs.ward = { source = self, duration = 0.5 } end
                if self.rangeAura and tower ~= self then
                    tower.buffs.beacon = { source = self, rangeMod = 1 + self.rangeAura, duration = 0.5 }
                end
            end
        end
    end
    if self.auraSlow then
        for _, e in ipairs(gameState.enemies or {}) do
            if e.applyDrag and not e.dead and not e.reachedEnd and (x - e.x)^2 + (y - e.y)^2 <= reach2 then
                e:applyDrag("sanctuary", self.auraSlow, 0.3)
            end
        end
    end
end

-- Inside a Bastion's aura: cannot be sapped or silenced
function TowerInstance:isWarded()
    return self.buffs ~= nil and self.buffs.ward ~= nil
end

-- Targeting priority. First is the foe nearest the keep along its road.
Tower.AIMS = { "first", "last", "strong", "close" }
Tower.AIM_NAMES = { first = "First", last = "Last", strong = "Strongest", close = "Closest" }
Tower.AIM_HELP = {
    first = "the foe closest to the keep",
    last = "the foe furthest from the keep",
    strong = "the foe with the most health",
    close = "the foe nearest this tower",
}

-- The foe this tower should shoot, or nil. Hidden (stealthed, not yet
-- revealed) foes cannot be picked. `skip`: foes already taken, { [foe] = true }
function TowerInstance:pickTarget(enemies, x, y, range, skip)
    local aim = self.aim or "first"
    local best, bestScore = nil, nil
    local r2 = range * range
    for _, e in ipairs(enemies or {}) do
        if not e.dead and not e.reachedEnd and not e.hidden and not (skip and skip[e]) then
            local d2 = (x - e.x)^2 + (y - e.y)^2
            if d2 <= r2 then
                local left = e.remaining and e:remaining() or 0
                local score
                if aim == "last" then score = left
                elseif aim == "strong" then score = (e.health or 0) * 1e6 - left
                elseif aim == "close" then score = -d2
                else score = -left end
                if not bestScore or score > bestScore then best, bestScore = e, score end
            end
        end
    end
    return best
end

-- Tower attacks its current target
function TowerInstance:attack(gameState)
    -- Skip if no target
    if not self.target then return end

    -- Buffs (hero rallies, support towers) raise the shot's damage;
    -- upgrades are applied when it lands (damageEnemy)
    local damage = self.damage
    for _, buff in pairs(self.buffs or {}) do
        if buff.damageMod then damage = damage * buff.damageMod end
    end

    -- Light Bringer: every Nth shot smites
    local smite = false
    if self.smiteEvery and self.smiteMult then
        self.shotCount = (self.shotCount or 0) + 1
        if self.shotCount >= self.smiteEvery then
            self.shotCount = 0
            smite = true
            damage = damage * self.smiteMult
        end
    end

    -- The kick and the flash (drawing only: the shot flies as before)
    local x, y = self:getCenter()
    self.shotAge, self.shotAngle = 0, math.atan2(self.target.y - y, self.target.x - x)

    self:shoot(gameState, self.target, damage, smite)
    -- Ranger Volley: the other arrows go to other foes, by the same aim
    local taken = { [self.target] = true }
    for _ = 2, self.volley or 1 do
        local other = self:pickTarget(gameState.enemies, x, y, self.currentRange or self.range, taken)
        if not other then break end
        taken[other] = true
        self:shoot(gameState, other, damage, smite)
    end

    -- Firing sound by projectile type (throttled in Sfx)
    require('systems.sfx').shot(self.projectileType)
end

-- One shot at `target`
function TowerInstance:shoot(gameState, target, damage, smite)
    local x, y = self:getCenter()
    local dx, dy = target.x - x, target.y - y
    local angle = math.atan2(dy, dx)

    -- Create projectile
    local projectile = {
        -- drawn from the tower's mouth, sinking to its true path on the way
        lift = self.painted and Tower.mouthHeight(self.id, self.spriteImg, Tower.DRAW_WIDTH) or 0,
        reach = math.max(1, math.sqrt(dx * dx + dy * dy)),
        flown = 0,
        seenAt = Tower.shotSeenAt,
        x = x,
        y = y,
        angle = angle,
        speed = self.projectileSpeed,
        damage = damage,
        type = self.projectileType,
        source = self,
        target = target,
        rallied = self.buffs and self.buffs.hero ~= nil,
        destroyed = false,
        
        -- Special properties
        aoeRadius = self.aoeRadius,
        aoeDamageMultiplier = self.aoeDamageMultiplier,
        slowAmount = self.slowAmount,
        slowDuration = self.slowDuration,
        dotDamage = self.dotDamage,
        dotDuration = self.dotDuration,
        smite = smite,
        healthyMult = self.healthyMult,
        healthyAt = self.healthyAt,
        chain = self.chain,
        chainRange = self.chainRange,
        chainFalloff = self.chainFalloff,
        
        -- Apply upgrades to projectile
        appliedUpgrades = self.appliedUpgrades,
        
        -- Update projectile logic
        update = function(self, dt, gameState)
            if self.cone then self:burst(gameState); return end

            -- Home in on the target while it is alive, so moving enemies
            -- can't sidestep a shot that was aimed at their old position.
            -- A piercing shot flies straight on once it is through its target
            local t = self.target
            if t and not t.dead and not t.reachedEnd and not (self.struck and self.struck[t]) then
                self.angle = math.atan2(t.y - self.y, t.x - self.x)
            end

            -- Move projectile
            self.x = self.x + math.cos(self.angle) * self.speed * dt
            self.y = self.y + math.sin(self.angle) * self.speed * dt
            self.flown = self.flown + self.speed * dt
            
            -- Gone once it leaves the map (world coordinates, any window size)
            local map = gameState.map
            if map then
                local m = 32
                if self.x < -m or self.x > map.width + m or
                   self.y < -m or self.y > map.height + m then
                    self.destroyed = true
                    return
                end
            end
            
            -- An arrow of a volley passes the others by while its own foe lives
            local own = self.source.volley and t and not t.dead and not t.reachedEnd and not t.hidden

            -- Check for collision with enemies (hidden foes are not there
            -- for towers: shots, chains and splash pass them by)
            for _, enemy in ipairs(gameState.enemies) do
                if not enemy.dead and not enemy.reachedEnd and not enemy.hidden
                    and not (self.struck and self.struck[enemy]) and not (own and enemy ~= t) then
                    local dist = math.sqrt((self.x - enemy.x)^2 + (self.y - enemy.y)^2)
                    if dist < (enemy.radius or 12) then
                        -- Hit enemy
                        self:damageEnemy(enemy, gameState)
                        self:leaveField(enemy, gameState)

                        if self.pierce then
                            self.struck[enemy] = true
                        else
                            self.destroyed = true
                        end

                        -- AOE damage
                        if self.aoeRadius then
                            self:damageEnemiesInRadius(enemy.x, enemy.y, gameState, enemy)
                        end
                        if self.destroyed then break end
                    end
                end
            end
            if self.pierce and self.flown >= self.pierce then self.destroyed = true end
        end,

        -- Grapeshot: every foe in reach inside the cone takes the hit
        burst = function(self, gameState)
            self.destroyed = true
            local hits = {}
            for _, e in ipairs(gameState.enemies) do
                if not e.dead and not e.reachedEnd and not e.hidden then
                    local ex, ey = e.x - self.x, e.y - self.y
                    local off = math.abs((math.atan2(ey, ex) - self.angle + math.pi) % (2 * math.pi) - math.pi)
                    if ex * ex + ey * ey <= self.coneReach ^ 2 and off <= self.cone then hits[#hits + 1] = e end
                end
            end
            for _, e in ipairs(hits) do self:damageEnemy(e, gameState) end
            if gameState.effects then
                table.insert(gameState.effects, Tower.coneEffect(self.x, self.y - 6, self.angle, self.cone, self.coneReach))
            end
        end,

        -- Blizzard's ice, one patch per tower at a time; Firestorm's burning
        -- ground, under every hit (GameState:updateFields)
        leaveField = function(self, enemy, gameState)
            local f = self.source.field
            if not f or enemy.flying or not gameState.fields then return end
            local mine = self.source.laid
            if f.kind == "ice" and mine and mine.left > 0 then return end
            self.source.laid = { kind = f.kind, x = enemy.x, y = enemy.y, radius = f.radius, slow = f.slow, dps = f.dps,
                time = f.time, left = f.time, source = self.source }
            table.insert(gameState.fields, self.source.laid)
        end,

        -- Draw projectile (systems/shots.lua: each tower's own)
        draw = function(self)
            local Shots = require('systems.shots')
            local x, y = self:seenAt()
            local age = self.flown / self.speed
            local f = self.flown / self.reach
            local dy = math.sin(self.angle)
            if f < 1 then
                -- it points along the path it is seen on: down from the mouth, over the lob
                dy = dy + self.lift / self.reach - (Shots.lob(self.type, 1, f + 0.01) - Shots.lob(self.type, 1, f)) / 0.01
                Shots.shadow(self.type, self.x, self.y)
            end
            Shots.drawTrail(self.type, self._trail, age, 1, self.smite)
            Shots.draw(self.type, x, y, math.atan2(dy, math.cos(self.angle)), age, 1, self.smite)
        end,

        -- Damage a single enemy
        -- `scale` (splash) reduces the hit; nil means a full hit
        damageEnemy = function(self, enemy, gameState, scale)
            -- Calculate total damage with upgrades
            local totalDamage = self.damage * (scale or 1)
            for _, upgrade in ipairs(self.appliedUpgrades) do
                if upgrade.damageMod then
                    totalDamage = totalDamage * upgrade.damageMod
                end
            end
            
            -- Balance Keeper: bonus against foes still near full health, and
            -- the Equalizer's against shieldbearers (the better one counts)
            local s = self.source or {}
            local mult = 1
            if self.healthyMult and enemy.maxHealth and enemy.maxHealth > 0
               and enemy.health / enemy.maxHealth >= (self.healthyAt or 0.7) then
                mult = self.healthyMult
            end
            if s.shieldMult and enemy.shieldMax then mult = math.max(mult, s.shieldMult) end
            totalDamage = totalDamage * mult
            local blocked = (enemy.shield or 0) > 0

            -- Apply damage (armor and magic resistance read the kind)
            -- A shot from a tower the champion rallied, or at a foe it
            -- weakened, counts half as the champion's (experience)
            local hero = gameState and gameState.hero
            local credit = (hero and (self.rallied or (hero.marked and hero:marked(enemy)))) and 0.5 or 0
            self.credit = credit
            enemy:takeDamage(totalDamage, require('systems.enemy').damageKind(self.type),
                { credit = credit, pen = s.pen })
            if s.path and not blocked and not enemy.dead then Tower.pathHit(s, enemy, gameState, credit) end

            -- Harmony Weaver: the shot leaps on to nearby foes, weaker
            -- each time (only the first hit chains)
            if self.chain and self.chain > 0 and not self.chained then
                self:chainFrom(enemy, gameState)
            end
            
            -- Apply DoT effect
            if self.dotDamage and self.dotDuration then
                local dotDamage = self.dotDamage
                local dotDuration = self.dotDuration
                
                -- Apply upgrades to DoT
                for _, upgrade in ipairs(self.appliedUpgrades) do
                    if upgrade.dotDamageMod then
                        dotDamage = dotDamage * upgrade.dotDamageMod
                    end
                    if upgrade.dotDurationMod then
                        dotDuration = dotDuration * upgrade.dotDurationMod
                    end
                end
                
                enemy:applyDot(dotDamage, dotDuration, nil, self.credit)
                local dot = enemy.effects and enemy.effects.dot
                if s.plague and dot then dot.plague, dot.plagueRange, dot.source = s.plague, s.plagueRange, s end
            end
            
            -- Apply slow effect
            if self.slowAmount and self.slowDuration then
                local slowAmount = self.slowAmount
                local slowDuration = self.slowDuration
                
                -- Apply upgrades to slow
                for _, upgrade in ipairs(self.appliedUpgrades) do
                    if upgrade.slowMod then
                        slowAmount = slowAmount * upgrade.slowMod
                    end
                    if upgrade.slowDurationMod then
                        slowDuration = slowDuration * upgrade.slowDurationMod
                    end
                end
                
                enemy:applySlow(slowAmount, slowDuration)
            end
        end,
        
        -- Leap from `first` to up to `chain` more foes, nearest unhit first
        chainFrom = function(self, first, gameState)
            local hit = { [first] = true }
            local from = first
            local dmg = self.damage
            local points = { { first.x, first.y } }
            local reach = self.chainRange or 90
            for _ = 1, self.chain do
                local best, bestD = nil, reach * reach
                for _, e in ipairs(gameState.enemies or {}) do
                    if not hit[e] and not e.dead and not e.reachedEnd and not e.hidden then
                        local d = (e.x - from.x)^2 + (e.y - from.y)^2
                        if d <= bestD then best, bestD = e, d end
                    end
                end
                if not best then break end
                hit[best] = true
                dmg = dmg * (self.chainFalloff or 0.7)
                local saved = self.damage
                self.damage, self.chained = dmg, true
                self:damageEnemy(best, gameState)
                self.damage, self.chained = saved, nil
                table.insert(points, { best.x, best.y })
                from = best
            end
            if #points > 1 and gameState.effects then
                table.insert(gameState.effects, Tower.chainEffect(points))
            end
        end,

        -- Damage enemies in radius (for AOE attacks)
        -- Splash around the impact. The struck foe (`primary`) already took
        -- the full hit; others take aoeDamageMultiplier of it, falling from
        -- that at the center to half of it at the edge.
        damageEnemiesInRadius = function(self, centerX, centerY, gameState, primary)
            -- Calculate total AOE radius with upgrades
            local totalRadius = self.aoeRadius
            for _, upgrade in ipairs(self.appliedUpgrades) do
                if upgrade.aoeRadiusMod then
                    totalRadius = totalRadius * upgrade.aoeRadiusMod
                end
            end
            
            local mult = self.aoeDamageMultiplier or 0.5
            for _, enemy in ipairs(gameState.enemies) do
                if enemy ~= primary and not enemy.dead and not enemy.reachedEnd and not enemy.hidden then
                    local dist = math.sqrt((centerX - enemy.x)^2 + (centerY - enemy.y)^2)
                    if dist <= totalRadius then
                        local falloff = 1 - 0.5 * (dist / totalRadius)
                        self:damageEnemy(enemy, gameState, mult * falloff)
                    end
                end
            end
            
            -- Visual effect for AOE
            local effect = {
                x = centerX,
                y = centerY,
                radius = 5,
                maxRadius = totalRadius,
                duration = 0.5,
                currentTime = 0,
                
                update = function(self, dt)
                    self.currentTime = self.currentTime + dt
                    self.radius = (self.currentTime / self.duration) * self.maxRadius
                    if self.currentTime >= self.duration then
                        self.done = true
                    end
                    return self.done == true
                end,
                
                draw = function(self)
                    love.graphics.setColor(1, 0.5, 0, 0.5 * (1 - self.currentTime / self.duration))
                    love.graphics.circle("fill", self.x, self.y, self.radius)
                    love.graphics.setColor(1, 0.7, 0, 0.7 * (1 - self.currentTime / self.duration))
                    love.graphics.circle("line", self.x, self.y, self.radius)
                end
            }
            
            -- Add effect to game state
            if gameState.effects then
                table.insert(gameState.effects, effect)
            end
        end
    }
    
    -- Sunspear pierces with its smite, the Ballista with every bolt
    if self.pierce and (smite or not self.smiteEvery) then
        projectile.pierce, projectile.struck = self.pierce, {}
    end
    -- Grapeshot: no flight, every foe in the cone at once
    if self.cone then
        projectile.cone, projectile.coneReach = math.rad(self.cone) / 2, self.currentRange or self.range
    end

    -- Add projectile to game state
    table.insert(gameState.projectiles, projectile)
end

-- What a rank III path's hit does to a foe that lived through it
function Tower.pathHit(s, enemy, gameState, credit)
    if s.execute and enemy.health < enemy.maxHealth * s.execute then
        enemy:takeDamage(enemy.health * 2, nil, { credit = credit })
        return
    end
    if s.frail then enemy:makeFrail(s.frail, s.frailTime) end
    if s.rend and enemy.armor then enemy:rendArmor(s.rend, s.rendTime) end
    if s.stun then enemy:hold("stun", s.stun, s.stun + s.stunRest) end
    if s.freezeChance and love.math.random() < s.freezeChance then
        enemy:hold("freeze", s.freezeTime, s.freezeTime + s.freezeRest)
    end
    if s.limp and enemy.health < enemy.maxHealth * s.limpAt then enemy:applyDrag("limp", s.limp, s.limpTime) end
    if s.throwChance and love.math.random() < s.throwChance then
        local fx, fy = enemy.x, enemy.y
        local thrown = enemy:throwBack(s.throwBack, s.throwRest)
        if thrown then require('systems.sfx').play("rift_open") end
        if thrown and gameState and gameState.effects then
            table.insert(gameState.effects, Tower.chainEffect({ { fx, fy }, { enemy.x, enemy.y } }, { 0.65, 0.35, 0.98 }))
        end
    end
end

-- The flash of a Grapeshot: a cone of smoke and shot
function Tower.coneEffect(x, y, angle, half, reach)
    return {
        t = 0, life = 0.28, done = false,
        update = function(self, dt)
            self.t = self.t + dt
            self.done = self.t >= self.life
            return self.done
        end,
        draw = function(self)
            local k = self.t / self.life
            local a = 1 - k
            love.graphics.setColor(1, 0.72, 0.35, 0.3 * a)
            love.graphics.arc("fill", x, y, reach * (0.4 + 0.6 * math.min(1, k * 2)), angle - half, angle + half, 16)
            love.graphics.setColor(0.16, 0.14, 0.13, 0.9 * a)
            for i = 0, 8 do
                local at = angle - half + 2 * half * i / 8
                local d = reach * math.min(1, k * 1.6) * (0.75 + 0.25 * ((i * 5) % 3) / 2)
                love.graphics.circle("fill", x + math.cos(at) * d, y + math.sin(at) * d, 2.2, 8)
            end
            love.graphics.setColor(1, 1, 1, 1)
        end,
    }
end

-- Short arc of light along a chain of hits (Harmony Weaver, or in `color`)
function Tower.chainEffect(points, color)
    local c = color or { 0.35, 0.9, 0.85 }
    return {
        points = points, t = 0, life = 0.25,
        update = function(self, dt)
            self.t = self.t + dt
            self.done = self.t >= self.life
            return self.done
        end,
        draw = function(self)
            local a = 1 - self.t / self.life
            love.graphics.setLineWidth(3)
            love.graphics.setColor(c[1], c[2], c[3], 0.35 * a)
            for i = 1, #self.points - 1 do
                local p, q = self.points[i], self.points[i + 1]
                love.graphics.line(p[1], p[2], q[1], q[2])
            end
            love.graphics.setLineWidth(1.5)
            love.graphics.setColor(0.85, 1, 0.97, 0.9 * a)
            for i = 1, #self.points - 1 do
                local p, q = self.points[i], self.points[i + 1]
                local mx = (p[1] + q[1]) / 2 + (q[2] - p[2]) * 0.12
                local my = (p[2] + q[2]) / 2 - (q[1] - p[1]) * 0.12
                love.graphics.line(p[1], p[2], mx, my, q[1], q[2])
            end
            love.graphics.setLineWidth(1)
            love.graphics.setColor(1, 1, 1, 1)
        end,
    }
end

-- On-map width of a painted tower in pixels, a little wider than one
-- 32 px cell so the base reads as filling it.
Tower.DRAW_WIDTH = 44

-- Draw a painted tower image standing on the cell centered at (cx, cy).
-- Painted towers sit on a diamond base that spans the image width; in this
-- three-quarter view the diamond is half as tall as it is wide, so its
-- center is a quarter of the width above the bottom edge. That point goes
-- on the cell center. No per-asset numbers needed.
-- `kick` (optional): { lean, squash } from Tower.kick, about the cell center.
function Tower.drawPainted(img, cx, cy, drawWidth, alpha, shadow, kick)
    local w, h = img:getDimensions()
    local s = drawWidth / w
    if shadow then
        -- Light comes from the upper left, so the shadow falls down-right
        love.graphics.setColor(0, 0, 0, 0.28 * (alpha or 1))
        love.graphics.ellipse("fill", cx + drawWidth * 0.08, cy + drawWidth * 0.06,
            drawWidth * 0.46, drawWidth * 0.22)
    end
    love.graphics.setColor(1, 1, 1, alpha or 1)
    local oy = h - w / 4
    if kick then
        love.graphics.draw(img, cx, cy, 0, s, s * kick.squash, w / 2, oy, -kick.lean / (s * oy), 0)
    else
        love.graphics.draw(img, cx, cy, 0, s, s, w / 2, oy)
    end
end

-- A tower's shot as it is seen (mine; drawing only). Each tower leans away
-- from what it shoots and settles back within SHOT_TIME game seconds.
--   mouth  where the shot leaves the picture, as a share of its height
--   kind   Fx.muzzle: powder, string or glow
--   kick   how far the top leans, in map pixels
--   fx     its shot in a boss fight (systems/shots.lua)
Tower.SHOT_TIME = 0.3
Tower.MOUTHS = {
    archer_tower = { mouth = 0.24, kind = "string", kick = 1.8, fx = "arrow", color = { 1, 0.97, 0.88 } },
    cannon_tower = { mouth = 0.06, kind = "powder", kick = 4, fx = "cannonball", color = { 1, 0.7, 0.35 } },
    crossbow_tower = { mouth = 0.33, kind = "string", kick = 2.2, fx = "bolt", color = { 1, 0.97, 0.88 } },
    bombard_tower = { mouth = 0.06, kind = "powder", kick = 5, fx = "bomb", color = { 1, 0.6, 0.3 } },
    holy_guardian = { mouth = 0.15, kind = "glow", kick = 1.5, fx = "holy", color = { 1, 0.86, 0.4 } },
    light_bringer = { mouth = 0.3, kind = "glow", kick = 1.5, fx = "light", color = { 1, 0.93, 0.6 } },
    magic_tower = { mouth = 0.14, kind = "glow", kick = 1.5, fx = "magic", color = { 0.72, 0.4, 1 } },
    frost_tower = { mouth = 0.18, kind = "glow", kick = 1.5, fx = "frost", color = { 0.45, 0.8, 1 } },
    soul_harvester = { mouth = 0.27, kind = "glow", kick = 1.5, fx = "soul", color = { 0.45, 0.95, 0.55 } },
    void_walker = { mouth = 0.19, kind = "glow", kick = 1.5, fx = "void", color = { 0.65, 0.35, 0.98 } },
    balance_keeper = { mouth = 0.2, kind = "glow", kick = 1.5, fx = "balance", color = { 1, 0.9, 0.62 } },
    harmony_weaver = { mouth = 0.18, kind = "glow", kick = 1.5, fx = "harmony", color = { 0.35, 0.9, 0.85 } },
}

-- How high above the cell center the mouth is, drawn `drawWidth` wide
function Tower.mouthHeight(id, img, drawWidth)
    local m = Tower.MOUTHS[id]
    if not m then return 0 end
    local w, h = img:getDimensions()
    return (h - w / 4 - m.mouth * h) * drawWidth / w
end

-- The lean and squash t (0..1) into a shot at `angle`; size 1 on the map
function Tower.kick(id, angle, t, size)
    local m = Tower.MOUTHS[id]
    if not m or require('systems.theme').reduceMotion() then return nil end
    local k = t < 0.2 and t / 0.2 or ((1 - t) / 0.8) ^ 2
    return { lean = -math.cos(angle) * m.kick * k * (size or 1), squash = 1 - m.kick * 0.012 * k }
end

-- Where a shot is seen: it leaves the mouth, sinks to its true path and
-- rises over it when it is lobbed
function Tower.shotSeenAt(p)
    local f = math.min(1, p.flown / p.reach)
    return p.x, p.y - p.lift * (1 - f) - require('systems.shots').lob(p.type, p.reach, f)
end

-- Draw a tower type as an icon fitted inside a box (UI panels)
function Tower.drawIcon(id, x, y, boxW, boxH)
    local img = Tower.images and Tower.images[id]
    if img then
        local w, h = img:getDimensions()
        local s = math.min(boxW / w, boxH / h)
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(img, x + boxW / 2, y + boxH / 2, 0, s, s, w / 2, h / 2)
        return true
    end
    local sprite = Tower.sprites and Tower.sprites[id]
    if sprite then
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(sprite, x + boxW / 2, y + boxH / 2, 0, 1, 1,
            sprite:getWidth() / 2, sprite:getHeight() / 2)
        return true
    end
    return false
end

-- True while a Holy Guardian's aura covers this tower
function TowerInstance:isBlessed()
    for _, buff in pairs(self.buffs or {}) do
        if buff.aura then return true end
    end
    return false
end

-- Draw the tower
function TowerInstance:draw()
    -- Top-left corner of a 32 px square around the tower (drawing below is
    -- relative to it)
    local ts = 32
    local x = self.x - ts / 2
    local y = self.y - ts / 2

    -- Draw tower sprite or fallback shape
    if self.painted then
        local cx, cy = self:getCenter()
        local t = self.shotAge and self.shotAge / Tower.SHOT_TIME
        local kick = t and Tower.kick(self.id, self.shotAngle, t)
        Tower.drawPainted(self.spriteImg, cx, cy, Tower.DRAW_WIDTH, 1, true, kick)
        local m = t and Tower.MOUTHS[self.id]
        if m then
            require('systems.battle_fx').muzzle(m.kind, cx + (kick and kick.lean or 0),
                cy - Tower.mouthHeight(self.id, self.spriteImg, Tower.DRAW_WIDTH), 11, self.shotAngle, t, m.color)
        end
    elseif self.spriteImg then
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(
            self.spriteImg,
            x + ts / 2, y + ts / 2,
            0, 1, 1, 
            self.spriteImg:getWidth() / 2, 
            self.spriteImg:getHeight() / 2
        )
    else
        -- Draw fallback shape
        love.graphics.setColor(0.3, 0.6, 0.9, 1)
        love.graphics.rectangle("fill", x + 4, y + 4, 24, 24)
        love.graphics.setColor(0.1, 0.3, 0.5, 1)
        love.graphics.rectangle("line", x + 4, y + 4, 24, 24)
    end
    
    -- Rank II and III: gold chevrons stacked at the tower's base
    if self.level and self.level > 1 then
        local cx, cy = self:getCenter()
        love.graphics.setLineJoin("miter")
        for i = 1, self.level - 1 do
            local by = cy + 13 - (i - 1) * 5
            love.graphics.setColor(0.17, 0.11, 0.06, 0.9)
            love.graphics.setLineWidth(4.5)
            love.graphics.line(cx - 7, by - 3, cx, by + 1.5, cx + 7, by - 3)
            love.graphics.setColor(1, 0.86, 0.45, 1)
            love.graphics.setLineWidth(2.2)
            love.graphics.line(cx - 7, by - 3, cx, by + 1.5, cx + 7, by - 3)
        end
        love.graphics.setLineWidth(1)
    end
    
    -- Reset color
    love.graphics.setColor(1, 1, 1, 1)
end

-- Return the module
return Tower 