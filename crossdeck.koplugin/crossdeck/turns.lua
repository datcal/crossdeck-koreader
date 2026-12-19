--[[--
Turns: who acts next in a fight or a scene. Everyone has an initiative; the
list stays highest first (ties in the order they were added), one entry has
the turn, and passing the turn on from the last one starts the next round.
Ported from CrossDeck's story/TurnsCore.
--]]--

local Turns = {}

Turns.MAX = 10
Turns.NAME_BYTES = 16
Turns.INIT_MIN, Turns.INIT_MAX = -9, 99

function Turns.new() return { e = {}, round = 1, current = 0, nextSeq = 0 } end -- current 0: nobody's turn yet

function Turns.valid(t)
    if type(t) ~= "table" or type(t.e) ~= "table" or #t.e > Turns.MAX or type(t.round) ~= "number"
        or type(t.current) ~= "number" or t.current < 0 or t.current > #t.e or type(t.nextSeq) ~= "number" then
        return false
    end
    for _, e in ipairs(t.e) do
        if type(e) ~= "table" or type(e.name) ~= "string" or type(e.init) ~= "number" or type(e.seq) ~= "number" then
            return false
        end
    end
    return true
end

-- Printable characters only, sixteen bytes at most, not half a character.
local function cleanName(name)
    name = (name or ""):gsub("%c", "")
    if #name > Turns.NAME_BYTES then
        name = name:sub(1, Turns.NAME_BYTES)
        local lead = #name
        while lead > 1 and name:byte(lead) >= 0x80 and name:byte(lead) < 0xC0 do lead = lead - 1 end
        local b = name:byte(lead)
        local need = b >= 0xF0 and 4 or b >= 0xE0 and 3 or b >= 0xC0 and 2 or 1
        if #name - lead + 1 < need then name = name:sub(1, lead - 1) end
    end
    return (name:gsub("%s+$", ""))
end

local function clampInit(v) return math.max(Turns.INIT_MIN, math.min(Turns.INIT_MAX, v)) end

local function before(a, b)
    if a.init ~= b.init then return a.init > b.init end
    return a.seq < b.seq
end

-- Sorts, keeping `current` on the same entry. Returns where entry `track` went.
local function sortKeeping(t, track)
    local cur = t.e[t.current]
    local tracked = t.e[track]
    table.sort(t.e, before)
    local moved
    for i, e in ipairs(t.e) do
        if e == cur then t.current = i end
        if e == tracked then moved = i end
    end
    return moved
end

local function anyIn(t)
    for _, e in ipairs(t.e) do
        if not e.out then return true end
    end
    return false
end

--- Adds someone; returns their place, or nil when the list is full.
function Turns.add(t, name, init)
    if #t.e >= Turns.MAX then return nil end
    table.insert(t.e, { name = cleanName(name), init = clampInit(init), out = false, seq = t.nextSeq })
    t.nextSeq = t.nextSeq + 1
    return sortKeeping(t, #t.e)
end

function Turns.next(t)
    if not anyIn(t) then return end
    if t.current == 0 then
        t.current = 1
        while t.e[t.current].out do t.current = t.current + 1 end
        return
    end
    repeat
        t.current = t.current + 1
        if t.current > #t.e then
            t.current = 1
            t.round = t.round + 1
        end
    until not t.e[t.current].out
end

--- The turn goes back one; before the first, to the end of the last round.
function Turns.previous(t)
    if not anyIn(t) or t.current == 0 then return end
    repeat
        t.current = t.current - 1
        if t.current < 1 then
            if t.round <= 1 then
                -- Before the first turn of the first round: nobody's turn yet.
                t.current = 0
                t.round = 1
                return
            end
            t.current = #t.e
            t.round = t.round - 1
        end
    until not t.e[t.current].out
end

function Turns.remove(t, i)
    if i < 1 or i > #t.e then return end
    table.remove(t.e, i)
    if #t.e == 0 then
        t.current = 0
    elseif t.current > i then
        t.current = t.current - 1
    elseif t.current == i then
        -- The turn goes to whoever was next, or round the table.
        if t.current > #t.e then
            t.current = 1
            t.round = t.round + 1
        end
        if t.e[t.current].out and anyIn(t) then
            t.current = t.current - 1
            if t.current < 1 then t.current = #t.e end
            Turns.next(t)
        end
    end
end

function Turns.rename(t, i, name) t.e[i].name = cleanName(name) end

--- Changes an initiative and re-sorts; returns where entry `i` is now.
function Turns.setInit(t, i, init)
    t.e[i].init = clampInit(init)
    return sortKeeping(t, i)
end

function Turns.toggleOut(t, i) t.e[i].out = not t.e[i].out end

--- A new fight with the same people: round 1, nobody's turn, everyone in.
function Turns.restart(t)
    t.round = 1
    t.current = 0
    for _, e in ipairs(t.e) do e.out = false end
end

function Turns.clear(t)
    t.e = {}
    t.round = 1
    t.current = 0
    t.nextSeq = 0
end

return Turns
