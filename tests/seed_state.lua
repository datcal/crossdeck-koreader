-- Writes a busy CrossDeck state for screenshots: twelve rolled dice and an
-- oracle log ending on a long reading. Usage: luajit tests/seed_state.lua OUT
package.path = "crossdeck.koplugin/?.lua;" .. package.path
local Dice = require("crossdeck/dice")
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
f:write("return " .. dump({ version = 1, dice = d, oracle = o }, "") .. "\n")
f:close()
