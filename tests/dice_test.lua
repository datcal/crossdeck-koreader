-- Dice: adding, removing, rolling, the earlier totals. Usage: luajit tests/dice_test.lua
package.path = "crossdeck.koplugin/?.lua;" .. package.path
local Dice = require("crossdeck/dice")
local d = Dice.new()
assert(Dice.formula(d) == "2d6" and not d.rolled)
assert(Dice.add(d, 5) and Dice.formula(d) == "2d6 + 1d20")
for _ = 1, 9 do Dice.add(d, 0) end
assert(#d.pick == 12 and not Dice.add(d, 0), "twelve at most")
for _ = 1, 200 do
    Dice.roll(d)
    for i, k in ipairs(d.pick) do assert(d.value[i] >= 1 and d.value[i] <= Dice.SIDES[k + 1]) end
end
assert(#d.totals == Dice.HISTORY, "six earlier totals")
Dice.remove(d, 1)
assert(#d.pick == 11 and #d.value == 11 and d.rolled)
Dice.clear(d)
assert(#d.pick == 0 and not d.rolled)
Dice.roll(d)
assert(not d.rolled, "nothing to roll")
assert(Dice.valid(Dice.new()) and not Dice.valid({ pick = { 9 }, value = {}, totals = {} }))
print("dice: ok")
