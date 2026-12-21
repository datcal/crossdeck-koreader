--[[--
Where CrossDeck keeps its state: settings/crossdeck.lua in KOReader's
settings folder. Each tool's part is checked when it is read, so a file from
another version starts that tool afresh instead of breaking it.
--]]--

local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local Cards = require("crossdeck/cards")
local Clocks = require("crossdeck/clocks")
local Dice = require("crossdeck/dice")
local HP = require("crossdeck/hitpoints")
local Map = require("crossdeck/mapcrawl")
local Oracle = require("crossdeck/oracle")
local Prompts = require("crossdeck/prompts")
local Turns = require("crossdeck/turns")

local Store = {}

Store.VERSION = 1

function Store.open()
    local settings = LuaSettings:open(DataStorage:getSettingsDir() .. "/crossdeck.lua")
    local state = {}
    local cards = settings:readSetting("cards")
    state.cards = type(cards) == "table" and Cards.validDeck(cards.deck, Cards.PLAYING + Cards.JOKERS)
        and cards or Cards.newPlaying()
    local tarot = settings:readSetting("tarot")
    if type(tarot) == "table" and Cards.validDeck(tarot.deck, Cards.TAROT)
        and (tarot.arcana == 0 or tarot.arcana == 1 or tarot.arcana == 2) then
        state.tarot = tarot
    else
        state.tarot = Cards.newTarot()
    end
    local hp = settings:readSetting("hp")
    state.hp = HP.valid(hp) and hp or HP.new()
    local clocks = settings:readSetting("clocks")
    state.clocks = Clocks.valid(clocks) and clocks or Clocks.new()
    local turns = settings:readSetting("turns")
    state.turns = Turns.valid(turns) and turns or Turns.new()
    local map = settings:readSetting("map")
    state.map = Map.valid(map) and map or Map.new(0)
    local prompts = settings:readSetting("prompts")
    state.prompts = Prompts.valid(prompts) and prompts or Prompts.new()
    local lastTool = settings:readSetting("lastTool")
    state.lastTool = type(lastTool) == "string" and lastTool or nil
    local dice = settings:readSetting("dice")
    state.dice = Dice.valid(dice) and dice or Dice.new()
    local oracle = settings:readSetting("oracle")
    if type(oracle) == "table" and type(oracle.log) == "table" then
        local log = {}
        for _, r in ipairs(oracle.log) do
            if Oracle.valid(r) then table.insert(log, r) end
        end
        oracle.log = log
        if type(oracle.odds) ~= "number" or oracle.odds < 0 or oracle.odds > 4 then oracle.odds = 2 end
        if type(oracle.genre) ~= "number" or oracle.genre < 0 or oracle.genre > 4 then oracle.genre = 0 end
    else
        oracle = Oracle.new()
    end
    state.oracle = oracle
    -- The package the menu shows, and the parts each package keeps.
    -- This device, to a shared run's main (cairn/sync.lua).
    local device = settings:readSetting("device")
    state.deviceId = type(device) == "string" and device ~= "" and device or nil
    local package = settings:readSetting("package")
    state.package = type(package) == "string" and package or nil
    local Packages = require("crossdeck/packages")
    local function read(key) return settings:readSetting(key) end
    for _, part in ipairs(Packages.stateParts()) do
        state[part.key] = part.load(settings:readSetting(part.key), read)
    end
    Packages.attach(state)
    return settings, state
end

--- Starts the nine shared tools afresh (the Standalone package's RESET).
function Store.resetCore(state)
    state.cards, state.tarot = Cards.newPlaying(), Cards.newTarot()
    state.dice, state.oracle, state.hp = Dice.new(), Oracle.new(), HP.new()
    state.clocks, state.turns, state.map = Clocks.new(), Turns.new(), Map.new(0)
    -- Where each prompt deck was is forgotten; the decks themselves stay.
    state.prompts = Prompts.new()
    state.lastTool = nil
end

function Store.save(settings, state)
    settings:saveSetting("version", Store.VERSION)
    settings:saveSetting("cards", state.cards)
    settings:saveSetting("tarot", state.tarot)
    settings:saveSetting("dice", state.dice)
    settings:saveSetting("lastTool", state.lastTool)
    settings:saveSetting("hp", state.hp)
    settings:saveSetting("clocks", state.clocks)
    settings:saveSetting("turns", state.turns)
    settings:saveSetting("map", state.map)
    settings:saveSetting("prompts", state.prompts)
    settings:saveSetting("oracle", state.oracle)
    settings:saveSetting("package", state.package)
    if state.deviceId then settings:saveSetting("device", state.deviceId) end
    for _, part in ipairs(require("crossdeck/packages").stateParts()) do
        settings:saveSetting(part.key, state[part.key])
        if part.replaces then settings:delSetting(part.replaces) end
    end
    settings:flush()
end

return Store
