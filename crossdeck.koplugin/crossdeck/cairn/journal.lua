--[[--
The run's journal: one log that every Cairn tool writes to, so the game's
story is in one place. Each line has when it happened (the day and watch,
or the dungeon turn) and what kind of thing it was. The player's own notes
go in too.

The tools write with J.add; J.attach says which run is in play. A shared
run (cairn/share.lua) hears of each line through J.onAdd.
--]]--

local J = {}

J.MAX = 400

-- Kinds, each with a short mark shown before the line.
J.KINDS = {
    note = "Note", travel = "Road", time = "Time", event = "Event", oracle = "Oracle", combat = "Fight",
    character = "Party", dungeon = "Dungeon", magic = "Magic", dice = "Dice",
}

J.run = nil

function J.attach(run) J.run = run end

--- When, as the run's time tells it: "Day 3, afternoon" or "Day 3, turn 4".
function J.when(run)
    local t = run and run.time
    if not t then return "" end
    local T = require("crossdeck/cairn/time")
    local s = T.when(t)
    if t.mode == "dungeon" then s = "Day " .. t.day .. ", turn " .. t.turn end
    return s
end

--- Adds a line to the run in play (or to `run`). Returns the entry.
function J.add(text, kind, run)
    run = run or J.run
    if not run or type(text) ~= "string" or text == "" then return end
    if type(run.journal) ~= "table" then run.journal = {} end
    local e = { w = J.when(run), k = J.KINDS[kind] and kind or "note", t = text }
    table.insert(run.journal, e)
    while #run.journal > J.MAX do table.remove(run.journal, 1) end
    if J.onAdd then J.onAdd(run, e) end
    return e
end

function J.valid(j)
    if type(j) ~= "table" then return false end
    for _, e in ipairs(j) do
        if type(e) ~= "table" or type(e.t) ~= "string" or type(e.w) ~= "string" then return false end
    end
    return true
end

--- "Day 2, morning · Road: ..." for lists and exports.
function J.line(e)
    return (e.w ~= "" and (e.w .. " \u{00B7} ") or "") .. J.KINDS[e.k or "note"] .. ": " .. e.t
end

--- The whole journal as text, oldest first.
function J.text(run)
    local out = {}
    for _, e in ipairs(run.journal or {}) do table.insert(out, J.line(e)) end
    return table.concat(out, "\n\n")
end

return J
