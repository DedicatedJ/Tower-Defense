local Factions = {
    radiant = {
        name = "Radiant",
        description = "The forces of light and order",
        color = {1, 1, 0.5},
        towers = {
            {
                id = "holy_guardian",
                name = "Holy Guardian",
                description = "A powerful defensive tower that protects nearby allies",
                cost = 200,
                damage = 15,
                range = 150,
                attackSpeed = 1.0,
                sprite = "sprites/towers/magic/holy_guardian.png",
                abilities = {
                    {
                        name = "Divine Shield",
                        description = "Creates a protective shield around nearby towers",
                        cooldown = 15,
                        duration = 5,
                        range = 100
                    }
                },
                upgradePaths = {
                    {
                        name = "Enhanced Protection",
                        cost = 150,
                        effects = {
                            damage = 1.2,
                            range = 1.1,
                            abilityRange = 1.2
                        }
                    },
                    {
                        name = "Divine Blessing",
                        cost = 200,
                        effects = {
                            damage = 1.1,
                            abilityDuration = 1.5
                        }
                    }
                }
            },
            {
                id = "light_bringer",
                name = "Light Bringer",
                description = "A ranged tower that deals holy damage",
                cost = 150,
                damage = 20,
                range = 200,
                attackSpeed = 0.8,
                sprite = "sprites/towers/magic/light_bringer.png",
                abilities = {
                    {
                        name = "Holy Light",
                        description = "Deals massive holy damage to a single target",
                        cooldown = 10,
                        damageMultiplier = 2.0
                    }
                },
                upgradePaths = {
                    {
                        name = "Enhanced Light",
                        cost = 120,
                        effects = {
                            damage = 1.3,
                            range = 1.1
                        }
                    },
                    {
                        name = "Divine Wrath",
                        cost = 180,
                        effects = {
                            damage = 1.2,
                            abilityDamage = 1.5
                        }
                    }
                }
            }
        }

    },
    
    shadow = {
        name = "Shadow",
        description = "The forces of darkness and chaos",
        color = {0.5, 0.5, 1},
        towers = {
            {
                id = "soul_harvester",
                name = "Soul Harvester",
                description = "A tower that steals life from enemies",
                cost = 180,
                damage = 12,
                range = 150,
                attackSpeed = 1.2,
                sprite = "sprites/towers/magic/soul_harvester.png",
                abilities = {
                    {
                        name = "Soul Drain",
                        description = "Steals life from enemies and heals nearby towers",
                        cooldown = 12,
                        range = 100,
                        lifeSteal = 0.3
                    }
                },
                upgradePaths = {
                    {
                        name = "Enhanced Harvesting",
                        cost = 140,
                        effects = {
                            damage = 1.2,
                            lifeSteal = 1.2
                        }
                    },
                    {
                        name = "Soul Explosion",
                        cost = 160,
                        effects = {
                            damage = 1.1,
                            abilityRange = 1.5
                        }
                    }
                }
            },
            {
                id = "void_walker",
                name = "Void Walker",
                description = "A tower that creates void portals",
                cost = 250,
                damage = 25,
                range = 180,
                attackSpeed = 0.9,
                sprite = "sprites/towers/magic/void_walker.png",
                abilities = {
                    {
                        name = "Void Portal",
                        description = "Creates a portal that slows enemies",
                        cooldown = 15,
                        range = 120,
                        slowAmount = 0.5,
                        duration = 5
                    }
                },
                upgradePaths = {
                    {
                        name = "Enhanced Void",
                        cost = 200,
                        effects = {
                            damage = 1.3,
                            slowAmount = 1.2
                        }
                    },
                    {
                        name = "Void Explosion",
                        cost = 250,
                        effects = {
                            damage = 1.2,
                            abilityRange = 1.5
                        }
                    }
                }
            }
        }

    },
    
    twilight = {
        name = "Twilight",
        description = "The forces of balance and harmony",
        color = {1, 0.5, 1},
        towers = {
            {
                id = "balance_keeper",
                name = "Balance Keeper",
                description = "A tower that maintains equilibrium",
                cost = 220,
                damage = 18,
                range = 160,
                attackSpeed = 1.0,
                sprite = "sprites/towers/magic/balance_keeper.png",
                abilities = {
                    {
                        name = "Balance Field",
                        description = "Creates a field that balances damage",
                        cooldown = 18,
                        range = 130,
                        duration = 6,
                        damageReduction = 0.3
                    }
                },
                upgradePaths = {
                    {
                        name = "Enhanced Balance",
                        cost = 170,
                        effects = {
                            damage = 1.2,
                            abilityDuration = 1.3
                        }
                    },
                    {
                        name = "Harmony Field",
                        cost = 220,
                        effects = {
                            damage = 1.1,
                            abilityRange = 1.4
                        }
                    }
                }
            },
            {
                id = "harmony_weaver",
                name = "Harmony Weaver",
                description = "A tower that weaves magical harmony",
                cost = 280,
                damage = 22,
                range = 170,
                attackSpeed = 0.9,
                sprite = "sprites/towers/magic/harmony_weaver.png",
                abilities = {
                    {
                        name = "Harmony Wave",
                        description = "Creates a wave of harmony that buffs allies",
                        cooldown = 20,
                        range = 140,
                        duration = 8,
                        damageBoost = 1.3
                    }
                },
                upgradePaths = {
                    {
                        name = "Enhanced Harmony",
                        cost = 220,
                        effects = {
                            damage = 1.3,
                            abilityDuration = 1.2
                        }
                    },
                    {
                        name = "Harmony Burst",
                        cost = 280,
                        effects = {
                            damage = 1.2,
                            abilityRange = 1.5
                        }
                    }
                }
            }
        }

    }
}

-- Heroes live in data/heroes.lua (two per faction); each faction lists its own.
local Heroes = require('data.heroes')
for id, faction in pairs(Factions) do
    faction.heroes = Heroes.forFaction(id)
end

return Factions 