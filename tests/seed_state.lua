-- Writes a busy CrossDeck state for screenshots: twelve rolled dice and an
-- oracle log ending on a long reading. Usage: luajit tests/seed_state.lua OUT
package.path = "crossdeck.koplugin/?.lua;" .. package.path
local Cards = require("crossdeck/cards")
local Clocks = require("crossdeck/clocks")
local Dice = require("crossdeck/dice")
local HP = require("crossdeck/hitpoints")
local Map = require("crossdeck/mapcrawl")
local Turns = require("crossdeck/turns")
local Oracle = require("crossdeck/oracle")
math.randomseed(3)
local d = Dice.new()
for k = 0, 6 do Dice.add(d, k) end
for _ = 1, 3 do Dice.add(d, 5) end
Dice.roll(d); Dice.roll(d); Dice.roll(d)
local o = Oracle.new()
for kind = 0, 9 do Oracle.consult(o, nil, kind) end
o.genre = Oracle.MYSTERY
Oracle.consult(o, nil, 3)
local cards = Cards.newPlaying()
for _ = 1, 4 do Cards.draw(cards.deck, 1, false) end
local tarot = Cards.newTarot()
tarot.spread = true
Cards.draw(tarot.deck, 3, true, true)
Cards.draw(tarot.deck, 3, true, true)
local hp = HP.new()
hp.shown = 2
HP.add(hp, 1, -3); HP.add(hp, 2, -11)
HP.rename(hp, 2, "Ogre chieftain")
local clocks = Clocks.new()
Clocks.add(clocks, "clock"); Clocks.tick(clocks[1], 1); Clocks.tick(clocks[1], 1)
Clocks.add(clocks, "track"); for _ = 1, 3 do Clocks.tick(clocks[2], 1) end
Clocks.add(clocks, "clock"); Clocks.cycleSize(clocks[3])
local turns = Turns.new()
for i, n in ipairs({ "Mira", "Wolf", "Goblin archer", "Brother Aldo", "Ogre chieftain" }) do
    Turns.add(turns, n, 8 + i * 2)
end
Turns.toggleOut(turns, 3); Turns.next(turns); Turns.next(turns)
local map = Map.new(0, 12345)
for _, step in ipairs({ { 3, 6 }, { 3, 5 }, { 3, 4 }, { 4, 4 }, { 2, 4 }, { 2, 3 }, { 2, 2 }, { 3, 2 } }) do
    Map.tapAt(map, step[1], step[2])
end
local function dump(v, ind)
    if type(v) ~= "table" then return type(v) == "string" and string.format("%q", v) or tostring(v) end
    local out = { "{\n" }
    for k, x in pairs(v) do
        local key = type(k) == "number" and "[" .. k .. "]" or '["' .. k .. '"]'
        table.insert(out, ind .. "    " .. key .. " = " .. dump(x, ind .. "    ") .. ",\n")
    end
    return table.concat(out) .. ind .. "}"
end
local f = assert(io.open(arg[1], "w"))
f:write("return " .. dump({ version = 1, dice = d, oracle = o, cards = cards, tarot = tarot, hp = hp, clocks = clocks,
    turns = turns, map = map }, "") .. "\n")
f:close()
