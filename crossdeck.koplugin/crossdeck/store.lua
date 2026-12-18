--[[--
Where CrossDeck keeps its state: settings/crossdeck.lua in KOReader's
settings folder. Each tool's part is checked when it is read, so a file from
another version starts that tool afresh instead of breaking it.
--]]--

local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local Dice = require("crossdeck/dice")
local Oracle = require("crossdeck/oracle")

local Store = {}

Store.VERSION = 1

function Store.open()
    local settings = LuaSettings:open(DataStorage:getSettingsDir() .. "/crossdeck.lua")
    local state = {}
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
    return settings, state
end

function Store.save(settings, state)
    settings:saveSetting("version", Store.VERSION)
    settings:saveSetting("dice", state.dice)
    settings:saveSetting("oracle", state.oracle)
    settings:flush()
end

return Store
