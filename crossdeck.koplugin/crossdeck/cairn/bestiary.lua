--[[--
Cairn's bestiary: the Warden's Guide's monsters with their stats and
attacks, by name, at random, or from one of its d20 monster groups.

Cairn second edition by Yochai Gal, CC BY-SA 4.0.
--]]--

local D = require("crossdeck/cairn/data")

local B = {}

function B.find(name)
    for _, m in ipairs(D.monsters) do
        if m.name == name then return m end
    end
end

--- The monster groups, in the d20 table's order, each with its monsters.
function B.groups()
    if B._groups then return B._groups end
    local list, by = {}, {}
    for _, m in ipairs(D.monsters) do
        for _, g in ipairs(m.groups) do
            if not by[g] then
                by[g] = { name = g, monsters = {} }
                table.insert(list, by[g])
            end
            table.insert(by[g].monsters, m)
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    B._groups = list
    return list
end

--- "d8+d8" for an attack.
function B.dice(a)
    local parts = {}
    for _, d in ipairs(a.dice) do table.insert(parts, "d" .. d) end
    return table.concat(parts, "+")
end

function B.attackText(a)
    local extra = (a.blast and ", blast" or "") .. (a.pierce and ", ignores armor" or "")
    return a.name .. " (" .. B.dice(a) .. extra .. ")"
end

--- "6 HP, 1 Armor, 12 STR, 14 DEX, 8 WIL, spear (d8)"
function B.statLine(m)
    local parts = { m.hp .. " HP" }
    if m.armor > 0 then table.insert(parts, m.armor .. " Armor") end
    table.insert(parts, m.str .. " STR")
    table.insert(parts, m.dex .. " DEX")
    table.insert(parts, m.wil .. " WIL")
    for _, a in ipairs(m.attacks) do table.insert(parts, B.attackText(a)) end
    if m.detachment then table.insert(parts, "detachment") end
    return table.concat(parts, ", ")
end

function B.text(m)
    return B.statLine(m) .. ". " .. table.concat(m.notes, " ")
end

return B
