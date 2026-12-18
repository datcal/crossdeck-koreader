--[[--
Hit points: one counter, two or three (you and up to two foes). Each starts
at its own value; the first keeps its last eight changes. Ported from
CrossDeck's TabletopCore.
--]]--

local HP = {}

HP.COUNTERS = 3
HP.NAME_BYTES = 16
HP.CHANGES = 8
HP.MAX = 999
HP.NAMES = { "YOU", "FOE", "FOE 2" }
-- The usual starting values, in turn.
HP.STARTS = { 10, 15, 20, 21, 25, 30, 40, 50 }

function HP.new()
    return { value = { 20, 20, 20 }, start = { 20, 20, 20 }, shown = 1, change = {}, name = { "", "", "" } }
end

function HP.valid(h)
    if type(h) ~= "table" or type(h.value) ~= "table" or type(h.start) ~= "table" or type(h.change) ~= "table"
        or type(h.name) ~= "table" or type(h.shown) ~= "number" or h.shown < 1 or h.shown > HP.COUNTERS then
        return false
    end
    for i = 1, HP.COUNTERS do
        if type(h.value[i]) ~= "number" or type(h.start[i]) ~= "number" or type(h.name[i]) ~= "string" then
            return false
        end
    end
    return true
end

--- which counts from 1.
function HP.add(h, which, delta)
    if which < 1 or which > HP.COUNTERS or delta == 0 then return end
    local v = math.max(-HP.MAX, math.min(HP.MAX, h.value[which] + delta))
    local moved = v - h.value[which]
    h.value[which] = v
    if which ~= 1 or moved == 0 then return end
    table.insert(h.change, moved)
    while #h.change > HP.CHANGES do table.remove(h.change, 1) end
end

function HP.reset(h)
    for i = 1, HP.COUNTERS do h.value[i] = h.start[i] end
    h.change = {}
end

--- Back to its start; the first's changes go too.
function HP.resetOne(h, which)
    h.value[which] = h.start[which]
    if which == 1 then h.change = {} end
end

function HP.setStart(h, which, start)
    if start < 1 or start > HP.MAX then return end
    h.start[which] = start
    h.value[which] = start
    if which == 1 then h.change = {} end
end

--- The next of the usual starting values.
function HP.nextStart(h, which)
    local next = 1
    for i, v in ipairs(HP.STARTS) do
        if v == h.start[which] then next = i % #HP.STARTS + 1 end
    end
    HP.setStart(h, which, HP.STARTS[next])
end

--- Renames a counter: printable characters only, cut to sixteen bytes
-- without splitting a character, "" for the default.
function HP.rename(h, which, name)
    name = (name or ""):gsub("[%c]", "")
    if #name > HP.NAME_BYTES then
        name = name:sub(1, HP.NAME_BYTES)
        -- Never end on part of a multi-byte character.
        local lead = #name
        while lead > 1 and name:byte(lead) >= 0x80 and name:byte(lead) < 0xC0 do lead = lead - 1 end
        local b = name:byte(lead)
        local need = b >= 0xF0 and 4 or b >= 0xE0 and 3 or b >= 0xC0 and 2 or 1
        if #name - lead + 1 < need then name = name:sub(1, lead - 1) end
    end
    h.name[which] = (name:gsub("%s+$", ""))
end

function HP.nameOf(h, which)
    return h.name[which] ~= "" and h.name[which] or HP.NAMES[which]
end

--- "-3  -1  +5", newest last.
function HP.changesLine(h)
    if #h.change == 0 then return "No changes yet" end
    local parts = {}
    for _, d in ipairs(h.change) do table.insert(parts, string.format("%+d", d)) end
    return table.concat(parts, "  ")
end

return HP
