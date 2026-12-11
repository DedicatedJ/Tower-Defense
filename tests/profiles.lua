-- profiles: the Save API (pure reads, the active slot), error toasts, and
-- onboarding writing a new campaign only once its name is confirmed.
-- Run with: love . --test profiles
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local check = T.check
    local Save = require 'systems.save'
    local Error = require 'utils.error'

    local function exists(slot) return love.filesystem.getInfo(string.format("save/profile_%d.json", slot)) ~= nil end
    local function cur() return Gamestate.current() end

    Save.saveProfile({ playerName = "Old", selectedFaction = "radiant", selectedHero = "galahad", levelResults = {}, timestamp = 1 }, 1)
    Save.saveProfile({ playerName = "Two", selectedFaction = "shadow", selectedHero = "malachi", levelResults = {}, timestamp = 2 }, 2)
    love.filesystem.write("save/battle_1.json", "{\"version\":1}")

    -- readProfile is pure; setActiveProfile switches
    Save.setActiveProfile(1)
    check(Save.getCurrentProfile().playerName == "Old", "active slot 1")
    local p2 = Save.readProfile(2)
    check(p2 and p2.playerName == "Two", "readProfile(2)")
    check(Save.activeSlot() == 1 and Save.getCurrentProfile().playerName == "Old", "readProfile leaves the active profile")
    check(#Save.getAllProfiles() == 2 and Save.getCurrentProfile().playerName == "Old", "getAllProfiles leaves the active profile")
    local p = Save.setActiveProfile(2)
    check(p and p.playerName == "Two" and Save.activeSlot() == 2, "setActiveProfile(2)")
    Save.updateHeroSelection("morgana")
    check(Save.readProfile(2).selectedHero == "morgana" and Save.readProfile(1).selectedHero == "galahad", "writes go to the active slot")
    check(Save.setActiveProfile(4) == nil and Save.getCurrentProfile() == nil, "empty slot active -> nil")
    love.filesystem.write("save/profile_5.json", "{damaged")
    Error.notifications = {}
    check(Save.readProfile(5, true) == nil and #Error.notifications == 0, "quiet read of a damaged slot: nil, no toast")
    check(Save.readProfile(5) == nil and #Error.notifications == 1, "loud read of a damaged slot: one toast")
    love.filesystem.remove("save/profile_5.json")
    Save.setActiveProfile(1)

    -- Error.pcall toasts once, and only with a code
    Error.notifications = {}
    local ok = Error.pcall(function() error("boom") end)
    check(not ok and #Error.notifications == 0, "Error.pcall silent without a code")
    Error.pcall(function() error("boom") end, Error.TYPES.SAVE, "SAVE_FAILED")
    check(#Error.notifications == 1, "Error.pcall one toast with a code")
    Error.show("hello", Error.TYPES.INFO)
    check(Error.notifications[2].message == "hello" and Error.notifications[2].type == "INFO", "Error.show raw message and type")
    Error.notifications = {}

    -- New campaign over slot 1, then Back: nothing written
    local lg = require('states.load_game').new()
    Gamestate.switch(lg)
    lg:createNewGame(1)
    local ob = cur()
    check(ob.nameText ~= nil and ob.step == 1, "onboarding name step")
    check(Save.readProfile(1).playerName == "Old", "slot 1 untouched before confirm")
    check(love.filesystem.getInfo("save/battle_1.json") ~= nil, "saved battle kept before confirm")
    ob:goBack()
    check(cur().createNewGame ~= nil, "back on load_game")
    check(Save.readProfile(1).playerName == "Old", "Back leaves slot 1 as it was")
    cur():createNewGame(3)
    cur():goBack()
    check(not exists(3), "Back on an empty slot writes nothing")

    -- Confirming the name writes the new campaign
    cur():createNewGame(1)
    ob = cur()
    ob.nameText = "Rowan"
    check(ob:submitName() == true, "name confirmed")
    check(Save.readProfile(1).playerName == "Rowan" and Save.readProfile(1).selectedFaction == nil, "slot 1 replaced by the new campaign")
    check(love.filesystem.getInfo("save/battle_1.json") == nil, "old saved battle cleared")
    check(Save.activeSlot() == 1 and Save.getCurrentProfile().playerName == "Rowan", "new profile active")
    ob:setStep(1)
    ob.nameText = "Rowan Vale"
    ob:submitName()
    check(Save.readProfile(1).playerName == "Rowan Vale", "renaming after Back rewrites the name")
    check(Save.readProfile(2).playerName == "Two", "slot 2 untouched")

    -- The training choice decides the guided first battle
    ob:choose("skip")
    check(Save.readProfile(1).guidedBattle == false, "'I know the way': no guided battle")
end
