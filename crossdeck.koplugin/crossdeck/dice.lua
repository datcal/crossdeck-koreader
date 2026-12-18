--[[--
A bag of up to twelve dice: d4, d6, d8, d10, d12, d20 and d100. Roll them
all, keep the last six totals. Ported from CrossDeck's TabletopCore.
--]]--

local Dice = {}

Dice.NAMES = { "d4", "d6", "d8", "d10", "d12", "d20", "d100" }
Dice.SIDES = { 4, 6, 8, 10, 12, 20, 100 }
Dice.MAX = 12
Dice.HISTORY = 6

--- A fresh bag: two six-sided dice, as CrossDeck starts.
function Dice.new()
    return { pick = { 1, 1 }, value = {}, rolled = false, totals = {} }
end

--- Whether a saved bag is one this version can read.
function Dice.valid(d)
    if type(d) ~= "table" or type(d.pick) ~= "table" or type(d.value) ~= "table" or type(d.totals) ~= "table" then
        return false
    end
    if #d.pick > Dice.MAX then return false end
    for _, k in ipairs(d.pick) do
        if type(k) ~= "number" or k < 0 or k >= #Dice.NAMES then return false end
    end
    return true
end

function Dice.add(d, kind)
    if #d.pick >= Dice.MAX then return false end
    table.insert(d.pick, kind)
    d.value = {}
    d.rolled = false
    return true
end

function Dice.remove(d, slot)
    if slot < 1 or slot > #d.pick then return end
    table.remove(d.pick, slot)
    table.remove(d.value, slot)
    if #d.pick == 0 then d.rolled = false end
end

function Dice.clear(d)
    d.pick = {}
    d.value = {}
    d.rolled = false
end

function Dice.total(d)
    local sum = 0
    for i = 1, #d.pick do sum = sum + (d.value[i] or 0) end
    return sum
end

--- rng(n) gives 0..n-1.
function Dice.roll(d, rng)
    if #d.pick == 0 then return end
    rng = rng or function(n) return math.random(0, n - 1) end
    if d.rolled then
        -- The last result joins the earlier totals before the new one replaces it.
        table.insert(d.totals, Dice.total(d))
        while #d.totals > Dice.HISTORY do table.remove(d.totals, 1) end
    end
    for i, kind in ipairs(d.pick) do
        d.value[i] = 1 + rng(Dice.SIDES[kind + 1])
    end
    d.rolled = true
end

--- How many of each kind: counts[kind] for kind 0..6.
function Dice.counts(d)
    local counts = {}
    for k = 0, #Dice.NAMES - 1 do counts[k] = 0 end
    for _, k in ipairs(d.pick) do counts[k] = counts[k] + 1 end
    return counts
end

--- "2d6 + 1d20"
function Dice.formula(d)
    local counts = Dice.counts(d)
    local parts = {}
    for k = 0, #Dice.NAMES - 1 do
        if counts[k] > 0 then table.insert(parts, counts[k] .. Dice.NAMES[k + 1]) end
    end
    return table.concat(parts, " + ")
end

return Dice
