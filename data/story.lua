-- Story text (docs/DESIGN.md section 7). Only text the owner approved goes
-- here, copied as written from the lore bible (approved 2026-12-16):
-- faction select lines, maps 1 to 3 cards and after lines, the questions and
-- lines of the six built champions, victory and defeat lines, prestige
-- wording, Quartermaster flavor and the bestiary entries for the 13 home foes
-- plus Wraith and Rift Sapper.
--
-- Map 4 names, cards and after lines approved as written (owner, 2026-12-17).
-- Map 5 and 6 names, cards and after lines approved (owner, 2026-12-22): from
-- the bible where the painting fits it, reworked where it does not.
-- The other six Unbound entries and the Mite approved (owner, 2026-12-23).
--
-- Map 7 to 15 names, cards and after lines approved (owner, 2026-12-23).
--
-- The champions' lines on maps 7 to 15 approved (owner, 2026-12-25).
--
-- The ending approved (owner, 2026-12-25).
--
-- Not here until approved: the biome boss tie-ins, Rowan's story and anything marked ON HOLD or OPEN.
--
-- Keys are the ids in data/levels.lua, data/heroes.lua, data/factions.lua,
-- data/wares.lua and systems/enemy.lua (tests/story.lua checks them).
--
-- Owner fixes (2026-12-16): Power Core and Rift Sapper lines match what the
-- code does; the young dragon stays "Dragon" (the bible's "Drake" is not
-- used); champion world lines are three per faction (DESIGN.md).
--
-- Where each line shows (owner, 2026-12-16):
--   levels.before      the story card before a map's first attempt (states/story_card.lua)
--   levels.after       the Victory scroll, under the facts line
--   heroes.unique      in place of levels.after for that champion on that map
--   factions.select    Choose Your Allegiance (placement still open)
--   factions.victory / defeat   the Victory or Defeat scroll, above the facts line
--   heroes.question    Choose Your Champion, above the champion's story
--   heroes.battle      a notice when a battle starts
--   heroes.victory / defeat     the scroll, last line, left out when it repeats the faction's
--   world.lines        in place of heroes.victory on world maps 7 to 15
--   ending             the cutscene after a faction's first win of map 15 (states/ending.lua)
--   prestige.screen    under the Prestige title; prestige.confirm the confirm body
--   quartermaster      greeting under the shop title, flavor under each ware's effect
--   bestiary           the bestiary screen, once the foe has been met

local Story = {}

-- before: the card before the battle; after: the one line after it
Story.levels = {
    -- Radiant
    sunlit_meadows = {
        before = "The dead are walking out of the barrows toward the Dawn Keep. Hold the meadow road.",
        after = "The barrows are empty. They should not be.",
    },
    crystal_spires = {
        before = "Two columns of the dead come from the west, and they know the old roads. They meet below the spires.",
        after = "Among the fallen lies a knight in Citadel colors, buried last spring.",
    },
    celestial_citadel = {
        before = "Something huge is climbing out of the catacombs beneath the Citadel. Every bell in the city is ringing.",
        after = "The Colossus is still. The Rift that woke it is not. North, toward the old kingdom.",
    },
    dawnward_pass = {
        before = "For the first time in thirty years, a Radiant company marches out. The dead follow, and with them come shapes that never lived.",
        after = "Some of today's foes had no faces at all.",
    },
    cinder_flats = {
        before = "The old pilgrim road runs through open ash now, and the embers still glow. Fewer of our dead now; more of the Rift's own.",
        after = "The roots here are black, burned from beneath.",
    },
    ashen_causeway = {
        before = "The meadows are gone, and so are our dead. Only the Rift's creatures walk this burned road north.",
        after = "Ahead, smoke from other fires. Someone else is marching on the ruins.",
    },
    -- Shadow
    haunted_forest = {
        before = "Iron drums in the forest: the Warband has turned its spears inward. Hold the trail.",
        after = "Their banners still carry our covenant's mark, cut through.",
    },
    obsidian_caves = {
        before = "The Warband pushes through the caves, where there is little room to build and less gold. Spend carefully.",
        after = "A dying goblin said one word in the dark: \"Free.\"",
    },
    necropolis = {
        before = "Warlord Grimtusk marches on the Necropolis, portal to portal around the chasm. The dead here are tougher, and so is he.",
        after = "Grimtusk has fallen, and the covenant is gone for good. North, to whatever broke it.",
    },
    ossuary_road = {
        before = "The road north runs past our oldest tombs. The Warband follows us out, and with it come shapes that belong to no army.",
        after = "The covenant-keepers count the fallen and come up short. Some were never alive.",
    },
    fenwatch_crossing = {
        before = "Black water and an old causeway. The Warband thins; the Rift's own thicken.",
        after = "Our bargains mean nothing out here. The Rift does not trade.",
    },
    drowned_road = {
        before = "The fen has taken the last graves on this road. The Warband is gone; only the Rift's creatures walk here.",
        after = "Banners on the horizon: the gold of the dawn, the green of the Veilwood. Neither is a friend.",
    },
    -- Twilight
    misty_borderlands = {
        before = "The wisps are leading the wild out of the fog toward the keep. They used to lead travelers home.",
        after = "The fog is full of silence where songs should be.",
    },
    ethereal_ruins = {
        before = "Stone guardians wake in the ruins and walk. They are ours: we made them to keep these roads.",
        after = "We sang to a golem to calm it. It did not hear.",
    },
    nexus_of_balance = {
        before = "The Elder Dragon comes down on the Nexus, where the Radiant and Shadow roads meet. It has not left its mountain in a hundred years.",
        after = "Its last sound was almost a song. North, to find who stole it.",
    },
    thornveil_hollow = {
        before = "The Veilwood thins into frosted thorn on the road north. The wild still follows, and now the Rift's own come too.",
        after = "A warden found tracks in the frost that leave no prints.",
    },
    rimeglass_ford = {
        before = "Two old roads meet beside a frozen pond. Fewer of our wild; more of the Rift.",
        after = "The ice cracked from below. No one was on it.",
    },
    whiteveil_pass = {
        before = "No birds, no wind, no song: only snow and the Rift's creatures.",
        after = "Two armies are camped at the ruins ahead. We have stood between them before.",
    },
}

-- select: the line on Choose Your Allegiance
Story.factions = {
    radiant = {
        select = "Keepers of the dawn. Their vows hold the line; their dead are rising against them.",
        victory = "The dawn holds.",
        defeat = "The light gutters. It is not out.",
    },
    shadow = {
        select = "Keepers of endings. Their covenants bound an army; that army has broken free.",
        victory = "The debt is paid.",
        defeat = "The ending came early. Rewrite it.",
    },
    twilight = {
        select = "Keepers of the balance. Their songs calmed the wild; the wild has gone silent and savage.",
        victory = "The balance holds.",
        defeat = "The song breaks. Begin again.",
    },
}

-- World maps (7 and later): no world map is built yet
Story.world = {
    victory = "The line holds.",
    defeat = "The line breaks. Hold it again.",
}

-- Names, cards and after lines of maps 7 to 15 (approved by the owner,
-- 2026-12-23), by map number. Maps that can be played are in Story.levels
-- too, under their level id (below this table). Not under the ids ancient_ruins and
-- wilderness yet, those are still the old practice fields. Map 15 leads to
-- the ending (Story.ending), so it has no after line.
Story.world.maps = {
    -- Frostmarch
    [7] = {
        name = "Ancient Ruins",
        before = "Three armies reach the ruins of the old kingdom at once. Each believes another opened the Rift; the Unbound do not wait for them to decide.",
        after = "They held the same line by accident. Tomorrow they must do it on purpose.",
    },
    [8] = {
        name = "Wilderness",
        before = "North of the ruins the road climbs through open snowfield, and the Unbound hold every mile of it.",
        after = "Three banners flew over one keep tonight. No one spoke of it.",
    },
    [9] = {
        name = "The Veiled Heights",
        before = "White veils hang over the high passes, and no one who went up has come back. Something up there is keeping them.",
        after = "The snow settles. Beyond the passes, the sky glows red.",
    },
    -- Emberwaste
    [10] = {
        name = "The Cinder Fields",
        before = "The snow ends at a line of ash. Past it the plains are burned black, and the Unbound walk out of the smoke.",
        after = "The ground is warm, like something breathing.",
    },
    [11] = {
        name = "The Cairn of Kings",
        before = "The royal tombs of Eldreth, sealed in black stone that would not burn. Every king is said to lie here.",
        after = "The last king's tomb is empty. It was always empty.",
    },
    [12] = {
        name = "The Broken Wardline",
        before = "The old kingdom's last line of wardstones crosses the Emberwaste, and something is eating them one by one.",
        after = "The Riftbreaker is cold stone now. North, the land sinks into black water.",
    },
    -- Mirefen
    [13] = {
        name = "Reedwater Causeway",
        before = "A half-sunk causeway is the only road north over the black water. The Unbound come at it from both sides.",
        after = "Under the water, rooftops. Highcrown is down there.",
    },
    [14] = {
        name = "The Drowned Streets",
        before = "Highcrown's streets climb out of the black water toward the palace. The Unbound are thicker here than anywhere in the world.",
        after = "At the top of the streets stands a throne. Someone is sitting on it.",
    },
    [15] = {
        name = "The Hollow Throne",
        before = "The last king of Eldreth waits at the edge of the Rift. He wants back what he lost.",
    },
}
-- The world maps that can be played show their card and after line like the
-- rest (states/story_card.lua, systems/battle_results.lua)
Story.levels.world_ancient_ruins = Story.world.maps[7]
Story.levels.world_wilderness = Story.world.maps[8]
Story.levels.world_veiled_heights = Story.world.maps[9]
Story.levels.world_cinder_fields = Story.world.maps[10]
Story.levels.world_cairn_of_kings = Story.world.maps[11]
Story.levels.world_broken_wardline = Story.world.maps[12]
Story.levels.world_reedwater_causeway = Story.world.maps[13]
Story.levels.world_drowned_streets = Story.world.maps[14]
Story.levels.world_hollow_throne = Story.world.maps[15]

-- What the champion says on the Victory scroll of world maps 7 to 15, in the
-- place of heroes.victory: one line per faction and role (support: healers
-- and bards). 28 are the lore bible's words; all 81 approved as written
-- (owner, 2026-12-25).
Story.world.lines = {
    [7] = { -- Ancient Ruins
        radiant = {
            tank = "I came to guard my own. The line is longer than I thought.",
            damage = "Their shots fell beside mine. None of them fell on us.",
            support = "They are not our friends. Heal them anyway.",
        },
        shadow = {
            tank = "The living flinched from my dead. They stood beside them all the same.",
            damage = "Three armies and one enemy. Fine.",
            support = "Two strangers hummed along tonight. Neither will admit it.",
        },
        twilight = {
            tank = "I never stopped moving. For once, someone covered where I had been.",
            damage = "Too many boots on this trail. At least they point the same way.",
            support = "Three drums, three beats. By the end they were almost one.",
        },
    },
    [8] = { -- Wilderness
        radiant = {
            tank = "A stranger's tower covered my flank today. I will remember it.",
            damage = "Open snow and clear sight. Nothing crossed it twice.",
            support = "I mended a soldier of another land today. She thanked me in words I almost knew.",
        },
        shadow = {
            tank = "My dead chose to serve. Theirs did not. That is the whole difference.",
            damage = "They fall faster when someone else holds them still.",
            support = "Snow swallows every sound. I made mine anyway.",
        },
        twilight = {
            tank = "Wide ground. Good. They ran out of breath before I did.",
            damage = "These tracks begin nowhere. Nothing alive made them.",
            support = "No birds up here. I sang their part.",
        },
    },
    [9] = { -- The Veiled Heights
        radiant = {
            tank = "She kept her watch too long. I hope I would know when to stop.",
            damage = "Strike what you can see. Then what the snow hides.",
            support = "The cold had her for so long. I hope it is warm where she went.",
        },
        shadow = {
            tank = "She stayed at her post after everyone left. I know that kind of tired.",
            damage = "Even she was owed an ending. She has it now.",
            support = "She wanted someone to sing her home. I hope someone did.",
        },
        twilight = {
            tank = "The snow hid every step but hers. She was not running.",
            damage = "The snow lies flat again. Something up here can sleep.",
            support = "The pass is quiet now. The good kind of quiet.",
        },
    },
    [10] = { -- The Cinder Fields
        radiant = {
            tank = "Heat makes the shield heavy. Carry it anyway.",
            damage = "My hands are burned. My aim is not.",
            support = "Every cup of water went to someone else first. That is how we got through.",
        },
        shadow = {
            tank = "Ash on every face. You could not tell my dead from the living.",
            damage = "This land has paid too much already. I took nothing from it.",
            support = "Keep water close, and each other closer.",
        },
        twilight = {
            tank = "Stand still here and your boots burn. I was made for this.",
            damage = "Nothing grows here. I looked.",
            support = "The ground hums, low and wrong. I would not sing over it.",
        },
    },
    [11] = { -- The Cairn of Kings
        radiant = {
            tank = "Kings were buried here with guards at their feet. I understand those guards.",
            damage = "An empty tomb. The last king never died. That changes the target.",
            support = "I said a blessing at every tomb. At the empty one I did not know which.",
        },
        shadow = {
            tank = "I asked the old kings for help. They said they were finished. Fair.",
            damage = "Every king here settled his account. One never did.",
            support = "So many crowns, and every one of them alone.",
        },
        twilight = {
            tank = "All that stone, and not one door out. I would not last a day as a king.",
            damage = "One grave with no trail to it at all. Nobody was ever in it.",
            support = "Their names are carved so deep. No one has sung them in an age.",
        },
    },
    [12] = { -- The Broken Wardline
        radiant = {
            tank = "It ate our wards. It did not eat our nerve.",
            damage = "The towers went dark. I did not need the light.",
            support = "When the towers went quiet, we held each other up.",
        },
        shadow = {
            tank = "The stones broke. My friends did not.",
            damage = "It fought like it had nothing left. Neither did I.",
            support = "It had no voice at all. I have never sung against a thing so empty.",
        },
        twilight = {
            tank = "It broke every wall it met. I am not a wall.",
            damage = "Big, slow and hungry. It never looked behind it.",
            support = "Every ward had its own note. I will keep them until the stones stand again.",
        },
    },
    [13] = { -- Reedwater Causeway
        radiant = {
            tank = "Stand closer. The ground is not to be trusted.",
            damage = "They came from both sides. So did we.",
            support = "Grief makes the water deep. Remembering makes it shallow.",
        },
        shadow = {
            tank = "There are many dead under this road. They let us pass.",
            damage = "Close now. I can feel it.",
            support = "A bell still rings down there when the water moves.",
        },
        twilight = {
            tank = "Half the road was gone. I used the other half twice.",
            damage = "Black water keeps no tracks. I watched the reeds instead.",
            support = "The reeds were singing. I did not like the words.",
        },
    },
    [14] = { -- The Drowned Streets
        radiant = {
            tank = "Every street, more of them. Every street, we held.",
            damage = "Count later. Keep cutting.",
            support = "One more street. One more.",
        },
        shadow = {
            tank = "These were homes. I told my friends to wipe their feet.",
            damage = "So much owed in one city, and no one left to collect it for.",
            support = "I sang in the square. Something in the water went still to listen.",
        },
        twilight = {
            tank = "Left, right, left again. They never learned which street I would take.",
            damage = "Every trail in this city climbs to one door.",
            support = "This city must have been loud once. I tried to hear it.",
        },
    },
    [15] = { -- The Hollow Throne
        radiant = {
            tank = "It is over. Rest the shield.",
            damage = "The light found him at last. It was not unkind.",
            support = "We carried it together. That was the answer.",
        },
        shadow = {
            tank = "He can lie down now. So can we, for a while.",
            damage = "Done. Truly done.",
            support = "The last verse was his. I let him finish it.",
        },
        twilight = {
            tank = "I have stopped moving. Listen to that. Nothing is chasing us.",
            damage = "The trail ends here. I will walk home slowly.",
            support = "It is quiet, and nothing in the quiet is waiting.",
        },
    },
}

-- question: the one the campaign answers for them; unique: a line that
-- replaces the map's after line on a win there (owner approved the three
-- map 3 lines, 2026-12-16)
Story.heroes = {
    galahad = {
        question = "Is a vow to a place, or to the people it shelters?",
        battle = "Stand behind me. That is what I am for.",
        victory = "The dawn holds.",
        defeat = "I have failed the gate. I will not fail it twice.",
    },
    celestia = {
        question = "How do you honor the dead when the dead come for you?",
        battle = "Be at rest.",
        victory = "I remember you. Sleep.",
        defeat = "Not yet. Light, not yet.",
        unique = { celestial_citadel = "I knew their names. I will say every one of them tonight." },
    },
    seraphiel = {
        question = "If the light chooses whom to save, who chooses for the light?",
        battle = "Wings up. Lances down.",
        victory = "Dawn, as promised.",
        defeat = "I fell. Light, let me rise.",
    },
    cassia = {
        question = "How far off can you stand and still call it courage?",
        battle = "I see them. Loose.",
        victory = "Clear skies.",
        defeat = "The light went. I'll wait for it.",
    },
    malachi = {
        question = "When does collecting what is owed become simple hunger?",
        battle = "Your debt is due.",
        victory = "Paid in full.",
        defeat = "So. Now I owe.",
    },
    morgana = {
        question = "Was the covenant a promise or a chain?",
        battle = "Be still.",
        victory = "Bound, and done.",
        defeat = "The knot slips. Tie it tighter.",
        unique = { necropolis = "My words bound them. My words could not hold." },
    },
    vesper = {
        question = "Who sings for the ones the covenant forgot?",
        battle = "Listen. This is your ending.",
        victory = "The last verse is sung.",
        defeat = "The song is not finished.",
    },
    ossian = {
        question = "Do the dead owe us their rest, or do we owe them ours?",
        battle = "Up. All of you. One more night.",
        victory = "Lie down. You've earned it.",
        defeat = "Even the dead tire.",
    },
    zephyr = {
        question = "What does keeping a secret cost the people you kept it from?",
        battle = "Come on, then. Catch me.",
        victory = "Still standing. Told you.",
        defeat = "Too slow. Again.",
    },
    lyra = {
        question = "Can a song hold back silence, or only fill it for a while?",
        battle = "Listen.",
        victory = "There. Hear it?",
        defeat = "The song breaks. Breathe, and begin again.",
        unique = { nexus_of_balance = "At the end, it sang. Who took its song?" },
    },
    rowan = {
        question = "Who keeps the wild when the wardens are gone?",
        battle = "Quiet now. Let them come.",
        victory = "Tracks end here.",
        defeat = "Back to the trees. We go again.",
    },
    torren = {
        question = "What do you guard when the wood no longer knows you?",
        battle = "Close enough.",
        victory = "The wood can breathe.",
        defeat = "Roots hold. I'll be back.",
    },
}

-- The ending (states/ending.lua): the lore bible's words, Shadow's home line
-- chosen by the owner (all approved 2026-12-25). It closes on prestige.screen.
Story.ending = {
    king = "The Hollow King is gone, and the Rift is quiet. Not closed: quiet.",
    highcrown = "Three banners stand over the ruins of Highcrown, and for the first time since the Sundering, no one has asked whose ground it is.",
    watch = "The keepers of light, endings and balance agree on one thing: the next watch will be kept together.",
    home = {
        radiant = "The Dawn Keep's gate stands open, for the first time in thirty years.",
        shadow = "The Necropolis closes its oldest account. The last king has his ending.",
        twilight = "In the Veilwood, the wild is singing again.",
    },
}

Story.prestige = {
    screen = "The Rift stirs again. Begin a new chronicle, stronger than the last.",
    confirm = "Start a new chronicle? Your battlefields reset. Your champions remember.",
}

-- Boss fight dialog (owner approved as written, 2026-12-18; docs/DESIGN.md
-- section 6). The boss is silent: [1] is the narration, then one line per
-- lead champion (by role). partner: one line, after the lead's at the start.
-- Shown on the first attempt at each boss only (Save.storySeen("boss:<id>"));
-- mid-fight moments play once, when they first happen. Defeat: narration only.
Story.bosses = {
    bone_colossus = {
        start = {
            "The Colossus climbs out of the catacombs on a thousand borrowed bones. The bells stop.",
            galahad = "Those are Citadel bones. I will give them back to the ground.",
            seraphiel = "Something wears our dead like armor. Strip it.",
            celestia = "Each of these was someone's. Forgive us for what we must do.",
            cassia = "I could shoot from the far wall. For this one, I stand here.",
        },
        partner = {
            galahad = "I have the front. Go.",
            seraphiel = "From above, then. Keep its eyes on you.",
            celestia = "I will keep you standing. Do not look at their faces.",
            cassia = "I have the long shot. Keep it busy.",
        },
        raise = {
            "It calls, and the catacombs answer.",
            galahad = "More of ours. Put them down quickly.",
            seraphiel = "Clear the risen, then the giant.",
            celestia = "Rest. All of you, rest.",
            cassia = "More of them, low and left. Drop those first.",
        },
        warn = {
            "The Colossus lifts both fists. The floor groans.",
            galahad = "Brace! Shields up!",
            seraphiel = "It is winding up. Guard!",
            celestia = "Hold together. Guard yourselves!",
            cassia = "Fists up! Guard, now!",
        },
        phase2 = {
            "Its bone plating cracks and falls away. It is weaker now, and angrier.",
            galahad = "It is open. Press it!",
            seraphiel = "There is the gap. Lances in!",
            celestia = "It is breaking. Do not let it break you first.",
            cassia = "I can see daylight through it. Aim there.",
        },
        phase3 = {
            "The fallen bones crawl back toward it.",
            galahad = "It is pulling itself together. Kill the dead first!",
            seraphiel = "It feeds on the risen. Cut them off!",
            celestia = "It mends itself with them. Free them first.",
            cassia = "It is pulling the bones back in. Shoot the risen first!",
        },
        victory = {
            "The Colossus comes apart. The bones lie still, and the bells ring once more.",
            galahad = "Back to the ground. Rest well.",
            seraphiel = "Fall, and stay fallen.",
            celestia = "Sleep now. I will carry your names.",
            cassia = "There is the sky again. Sleep under it.",
        },
        defeat = {
            "The Colossus stands over the broken line.",
        },
    },
    -- Grimtusk's own two lines are the lore bible's; all 32 approved as
    -- written, owner 2026-12-25. Nobody says who was right about the covenant.
    grimtusk = {
        start = {
            "Grimtusk walks out of the iron smoke, the covenant's mark cut through on his chest.",
            boss = "Forty years we bled for your bargains. Now you bleed.",
            malachi = "Forty years, counted. Come and settle it.",
            morgana = "I wrote the words that held you. I came to hear yours.",
            vesper = "There is a song for every oath. Yours ends tonight.",
            ossian = "My dead have no quarrel with you. Turn back, old soldier.",
        },
        partner = {
            malachi = "Break that shield. I will collect the rest.",
            morgana = "One strong blow opens him. I will wait for it.",
            vesper = "I will keep the time. Strike on it.",
            ossian = "I stand in front. My friends stand with me.",
        },
        raise = {
            "An Orc Shaman answers him and takes up the Warband's war song.",
            malachi = "The shaman mends him. Cut that debt short.",
            morgana = "That song closes his wounds. Silence the shaman first.",
            vesper = "A rival singer. End the song, then the warlord.",
            ossian = "The healer first. Then him.",
        },
        warn = {
            "Grimtusk fills his chest and roars. The whole Warband goes quiet to hear it.",
            malachi = "He means to collect. Guard!",
            morgana = "That cry has a blow behind it. Guard!",
            vesper = "I know that verse. Guard, all of you!",
            ossian = "The axe is coming down. Guard!",
        },
        phase2 = {
            "Grimtusk throws down his shield. The light in his war paint burns brighter.",
            malachi = "No wall now. Spend everything.",
            morgana = "He has cast off the shield too. Nothing holds him now.",
            vesper = "He is faster now. Stay on the beat.",
            ossian = "He has stopped guarding himself. Do not do the same.",
        },
        victory = {
            "The axe falls first. Grimtusk goes down after it, slowly, like a gate.",
            boss = "No master... at the end. Good.",
            malachi = "The account is closed.",
            morgana = "No master. I heard you.",
            vesper = "I will sing his name with the others.",
            ossian = "Rest, soldier. No one will wake you.",
        },
        defeat = {
            "Grimtusk stands over the broken line, and the Warband beats its shields.",
        },
    },
    -- The Elder Dragon has no words; approved as written, owner 2026-12-24.
    -- Every Twilight champion answers it.
    elder_dragon = {
        start = {
            "The oldest guardian of the Veilwood comes down on the Nexus. Where its song should be, there is nothing.",
            zephyr = "You came a long way down. Look at me, not at them.",
            lyra = "You sang with us once. Listen. Please.",
            rowan = "I hoped these tracks led somewhere else.",
            torren = "I swore to guard your wood. I will guard it from you.",
        },
        partner = {
            zephyr = "It will chase me. Let it.",
            lyra = "I will hold the tune. You hold the line.",
            rowan = "I will mark it. Keep its eyes on you.",
            torren = "I go in close. Do not wait for me.",
        },
        raise = {
            "Wisps pour out of the dusk and circle their guardian.",
            zephyr = "Sparks everywhere. Swat them, then the dragon.",
            lyra = "The wisps still follow it. Quiet them first.",
            rowan = "Wisps. Clear them before they gather.",
            torren = "Lights in its shadow. Cut them down first.",
        },
        warn = {
            "The dragon draws a breath, and the forest stops making any sound.",
            zephyr = "Fire next. Guard, all of you!",
            lyra = "The sound is gone. Guard yourselves!",
            rowan = "Breathing in. Guard, and keep low!",
            torren = "I know that breath. Guard!",
        },
        phase2 = {
            "The dragon beats its wings and leaves the ground. Few blades will reach it there.",
            zephyr = "Up there, is it? Then spend what you saved.",
            lyra = "A blade falls short up there. Hold nothing back.",
            rowan = "On the wing. Strikes will only sting it. Use the rest.",
            torren = "Out of my reach. Then I use more than the blade.",
        },
        phase3 = {
            "The dragon crashes back to the stone. It will not fly again, and it knows it.",
            zephyr = "It is down, and it is angry. Good. So am I.",
            lyra = "It is hurt and furious. Stay in time with me.",
            rowan = "It is grounded. It will not run now, and neither will we.",
            torren = "Down where I can reach it. Finish this.",
        },
        victory = {
            "The roar breaks into one clear note, as if remembering a song. Then the dragon lies still.",
            zephyr = "Still standing. I wish it was.",
            lyra = "One note. It remembered.",
            rowan = "Easy now. The trail is over.",
            torren = "The wood will remember you better than this.",
        },
        defeat = {
            "The dragon stands over the broken line, and the wood makes no sound.",
        },
    },
    -- The Matron speaks (boss = her own line); approved as written, owner
    -- 2026-12-24. Lyra answers her as the lead.
    veil_matron = {
        start = {
            boss = "Hush, child. The snow will keep you.",
        },
        warn = {
            "The Matron lifts her veils. The snow begins to fall upward.",
        },
        victory = {
            boss = "I kept the watch... so long. Sing me home.",
            lyra = "We sing your name in the Veilwood still.",
        },
    },
    -- The Riftbreaker has no voice; approved as written, owner 2026-12-24.
    -- Its armor wears the gate of a lost Radiant fortress.
    riftbreaker = {
        start = {
            "The Riftbreaker swallows a ward. Your towers fall silent.",
            galahad = "That is our gate it wears. Then I will take it back.",
        },
        warn = {
            "The Riftbreaker's chest flares white. Every ward on the field flickers.",
        },
    },
    hollow_king = {
        start = {
            boss = "You carry what was mine.",
            ossian = "Your ending is overdue, King. We kept it for you.",
        },
        warn = {
            "The King opens his hands. Everything around you begins to fade.",
        },
        phase4 = {
            boss = "Give it back. I only want to be whole.",
        },
        victory = {
            boss = "It was too heavy... for one.",
        },
    },
}

Story.quartermaster = {
    greeting = "Crowns of the old kingdom spend the same as ever. What do you need?",
    wares = {
        power_core = "A heartstone from a Highcrown war engine. Every tower hits harder.",
        tower_crystal = "Ground from the same dawn-crystal as the Light Bringer's lens.",
        agility_shard = "A splinter of an old kingdom's clockwork, still ticking.",
        gold_potion = "The Quartermaster calls it an advance on your wages.",
        repair_kit = "Mortar, ward-chalk and a prayer. Mends a cracked ward.",
        freeze_potion = "Bottled Frostmarch air. Do not open indoors.",
        heroic_sword = "Forged from the blade of a knight who held a gate alone.",
        sage_amulet = "Worn by the last king's advisors, who warned him and were not heard.",
        swiftness_boots = "Courier boots from the old roads of Eldreth.",
    },
}

-- Keyed by foe type in systems/enemy.lua; the power lines stay the code's
Story.bestiary = {
    -- The Restless Dead
    zombie = "The honored dead of the Dawnreach, pulled from their rest. They walk the road they were carried down.",
    skeleton = "The long dead, light and quick, with nothing left to slow them but bone.",
    necromancer = "A Rift-touched grave-tender who thinks it is bringing the dead home. Kill it before the road fills.",
    banshee = "A mourner who never stopped grieving. Her wail drifts straight over the walls to the keep, and spells slide off her sorrow.",
    -- The Iron Warband
    orc = "The covenant's old soldiers, in the iron the Shadow paid for. Wound one and it remembers every year of service.",
    goblin = "The Warband's camp-runners, fast and spiteful, first through any gap.",
    shaman = "Keeper of the Warband's war songs. Every few breaths it mends the soldiers around it. Focus it first.",
    troll = "The Warband's living gate, behind a shield of riveted cart iron. Fast-firing towers wear it down.",
    -- The Feral Wilds
    wisp = "Lights of the Veilwood that used to guide lost travelers home. Now they lead the wild to the keep, in great numbers.",
    golem = "One of the Veilwood's ancient stone guardians, its song gone silent. Break it and it walks on in pieces.",
    shard = "A fragment of a fallen golem, still marching on habit.",
    harpy = "Cliff-dwellers that nested above the Ethereal Ruins, now screaming over the walls.",
    dragon = "The Elder Dragon's young. Its breath scorches a tower so it cannot fire.",
    -- The Unbound
    wraith = "What is left of a citizen of Highcrown: a shape you see only when a detector's light falls on it.",
    rift_sapper = "A thing of the Rift that eats wards. It crawls to a tower beside the road and gnaws until it goes dark.",
    -- Approved 2026-12-23: the bible's lines, Rift Hound and Brood Mother
    -- reworded to fit their art and powers, Mite new
    husk = "The plainest of the Unbound: a body the Rift has emptied and set walking. There are always more.",
    rift_hound = "A lean, dark shape with Rift crystal growing from its back. It hunts in packs, following the scent of wards down the road.",
    voidplate = "Old kingdom armor with nothing inside it. It still remembers how to march in step.",
    shardwing = "A splinter of the Rift's broken sky, given wings and a hunger for high places.",
    brood_mother = "Swollen with what the Rift has not finished making. Where she falls, the ground keeps moving.",
    mite = "One of the things she was carrying: not quite finished, already walking.",
    hollow_priest = "Once a priest of the One Crown's court. He still speaks the old rites, and the Unbound around him answer.",
}

return Story
