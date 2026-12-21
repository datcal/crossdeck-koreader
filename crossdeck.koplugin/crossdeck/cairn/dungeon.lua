--[[--
A Cairn dungeon, made the way the Warden's Guide's Dungeon Seeds build one:
its history and denizens (Purpose, Construction, Ruination, Traits,
Agendas), then 6 to 20 rooms dropped on the map, each a Monster, Lore,
Special or Trap room by the Dungeon Die Drop Table and stocked from its
table; the room nearest the map's edge is the entrance, and rooms are
numbered from it. Paths join the rooms: standard, hidden or conditional.

It is played by the Player's Guide's Dungeon Exploration, a turn at a time:
- Moving to the next room takes a turn. A room never entered before is a
  new area: roll on the Dungeon Events table. An unwitting party springs a
  trap room's trap on a 2-in-6 (damage to STR or DEX, not HP).
- Searching takes a turn and reveals the room's hidden paths and its trap;
  a second turn spent in the same room calls for a Dungeon Events roll.
- Resting takes a turn, needs light and safety, and restores all HP; it
  calls for a roll, and an Encounter cuts it short. It removes no Fatigue.
- Light: a torch can be lit 3 times, a lantern burns a use of an Oil Can
  (6 uses), a Candle Helmet one of its 6; a Loss event puts the light out.
  Moving in the dark, each must pass a WIL save or panic (0 HP, no act in
  the first round of a fight, attacks impaired) until a light is lit or a
  WIL save, taken as an action, calms them.
- Time passing in place (the Time tool's NEXT TURN) counts as a turn in
  the room; its EVENT is a roll for noise or haste.
- The party can leave the way it came in: every dungeon's way out is its
  entrance, room 1, and from deeper in it walks back there, a turn a room.

A dungeon is kept on its point of the region, so it is the same when the
party comes back. The party knows only the rooms it has been in and the
doors it has seen from them.

Cairn second edition by Yochai Gal, CC BY-SA 4.0.
--]]--

local C = require("crossdeck/cairn/character")
local J = require("crossdeck/cairn/journal")
local O = require("crossdeck/cairn/oracle")
local R = require("crossdeck/cairn/region")
local T = require("crossdeck/cairn/time")

local Dg = {}

Dg.TYPES = { "monster", "lore", "lore", "special", "trap", "trap" } -- the Dungeon Die Drop Table
Dg.LETTERS = { monster = "M", lore = "L", special = "S", trap = "T" }
Dg.TABLES = { monster = "dungeon_monster", lore = "dungeon_lore", special = "dungeon_special", trap = "dungeon_trap" }
-- What blocks a conditional path: the plugin's, after Cairn's Doors.
Dg.CONDITIONS = { "A locked door", "A stuck door", "Blocked by rubble", "A climb: needs rope or climbing gear",
                  "A narrow gap: nothing bulky passes", "A hidden lever opens it", "Flooded: wade or swim",
                  "A rickety bridge" }

local function pick(rng, list) return list[rng(#list) + 1] end

--- A new dungeon called `name`.
function Dg.new(rng, name)
    rng = rng or O.defaultRng
    local count = 6 + rng(15) -- 6-20 rooms
    local pts = R.scatter(rng, count, count > 14 and 0.13 or 0.16, 0.07)
    -- The entrance is the room nearest the edge; number the rest from it, nearest first.
    local entrance, best = 1, 2
    for i, p in ipairs(pts) do
        local _, d = R.nearestSide(p)
        if d < best then entrance, best = i, d end
    end
    local paths = R.connect(pts, rng, function(_, _, _, tree)
        local k = rng(6)
        local p = { kind = k == 4 and not tree and "hidden" or k == 5 and "conditional" or "standard" }
        if p.kind == "conditional" then p.condition = pick(rng, Dg.CONDITIONS) end
        return p
    end, 4)
    -- Breadth first from the entrance gives the rooms their numbers.
    local order, seen, queue = {}, { [entrance] = true }, { entrance }
    while #queue > 0 do
        local i = table.remove(queue, 1)
        table.insert(order, i)
        local next_ = {}
        for _, p in ipairs(paths) do
            local j = p.a == i and p.b or p.b == i and p.a or nil
            if j and not seen[j] then
                seen[j] = true
                table.insert(next_, j)
            end
        end
        table.sort(next_, function(a, b) return R.dist(pts[i], pts[a]) < R.dist(pts[i], pts[b]) end)
        for _, j in ipairs(next_) do table.insert(queue, j) end
    end
    local number = {}
    for n, i in ipairs(order) do number[i] = n end
    local rooms = {}
    for n, i in ipairs(order) do
        local type_ = Dg.TYPES[rng(6) + 1]
        local r = O.roll(Dg.TABLES[type_], rng)
        rooms[n] = { x = pts[i].x, y = pts[i].y, type = type_, t = r.t, b = r.b }
    end
    for _, p in ipairs(paths) do p.a, p.b = number[p.a], number[p.b] end
    local seed = O.roll("dungeon_seed", rng)
    local d = { name = name or "The dungeon", rooms = rooms, paths = paths, at = 1, seed = seed.b, lit = false }
    rooms[1].entrance = true
    return d
end

function Dg.valid(d)
    if type(d) ~= "table" or type(d.rooms) ~= "table" or type(d.paths) ~= "table" or #d.rooms < 2
        or type(d.at) ~= "number" or not d.rooms[d.at] then return false end
    for _, r in ipairs(d.rooms) do
        if type(r) ~= "table" or type(r.x) ~= "number" or type(r.y) ~= "number" or not Dg.LETTERS[r.type] then
            return false
        end
        -- Text and counts broken in a save are given back, not trusted.
        if type(r.t) ~= "string" then r.t = "" end
        if type(r.b) ~= "string" then r.b = "" end
        if r.turns ~= nil and type(r.turns) ~= "number" then r.turns = 0 end
    end
    for _, p in ipairs(d.paths) do
        if type(p) ~= "table" or not (d.rooms[p.a] and d.rooms[p.b]) then return false end
        if p.kind == "conditional" and type(p.condition) ~= "string" then p.condition = Dg.CONDITIONS[1] end
    end
    if type(d.name) ~= "string" then d.name = "The dungeon" end
    if d.turns ~= nil and type(d.turns) ~= "number" then d.turns = 0 end
    if type(d.event) ~= "table" then d.event = nil end
    return true
end

--- Whether the run's party is inside a dungeon that is really there.
function Dg.validInside(run)
    local g = run.realm and run.realm[run.at]
    local p = g and type(run.inside) == "number" and g.points[run.inside]
    return p and p.dungeon and Dg.valid(p.dungeon) or false
end

--- The dungeon the party is in, or nil.
function Dg.current(run)
    if not run.inside then return nil end
    local g = run.realm[run.at]
    local p = g and g.points[run.inside]
    return p and p.dungeon
end

function Dg.pathBetween(d, i, j)
    for _, p in ipairs(d.paths) do
        if (p.a == i and p.b == j) or (p.a == j and p.b == i) then return p end
    end
end

function Dg.known(p) return p.kind ~= "hidden" or p.found end

--- The rooms the party knows of: those visited, and those through a known
-- door from them.
function Dg.seen(d, i)
    local r = d.rooms[i]
    if r.visited then return true end
    for _, p in ipairs(d.paths) do
        if Dg.known(p) and ((p.a == i and d.rooms[p.b].visited) or (p.b == i and d.rooms[p.a].visited)) then
            return true
        end
    end
    return false
end

-- A turn passes; with `event`, a Dungeon Events roll. The event stays on
-- the dungeon (d.event) until the next turn: an Encounter brings the
-- encounter card (cairn/encounter.lua), a Loss puts the light out, an
-- Exhaustion waits for the party's choice. Returns the event, or nil.
local function turn(run, d, rng, event)
    require("crossdeck/cairn/encounter").settle(run)
    T.nextTurn(run.time)
    d.turns = (d.turns or 0) + 1
    d.event = nil
    if not event then return nil end
    local e = T.dungeonEvent(run.time, rng)
    d.event = { name = e.name, t = e.t, turn = run.time.turn, room = d.at }
    if e.name == "Encounter" then
        require("crossdeck/cairn/encounter").start(run, rng)
    elseif e.name == "Loss" then
        d.event.unlit = d.lit or nil
        if d.lit then
            d.lit = false
            J.add("The light goes out.", "event")
        end
    elseif e.name == "Exhaustion" then
        d.event.pending = true
    end
    return d.event
end

-- The party walks into room i: it is visited, and a trap may spring.
local function arrive(run, d, i, rng)
    local r = d.rooms[i]
    local new = not r.visited
    d.at = i
    r.visited = true
    r.turns = 0
    if r.type == "monster" then require("crossdeck/cairn/encounter").roomMonster(r, rng) end
    local lines = {}
    if r.type == "trap" and not r.found and not r.sprung and rng(6) < 2 then
        r.sprung = true
        local party = {}
        for _, ch in ipairs(run.party) do
            if C.alive(ch) then table.insert(party, ch) end
        end
        if #party > 0 then
            local ch = pick(rng, party)
            local attr = rng(2) == 0 and "str" or "dex"
            local dmg = rng(6) + 1
            ch[attr] = math.max(0, ch[attr] - dmg)
            -- STR 0 is death; DEX 0 paralyzed (Attribute Loss).
            local zero = attr == "str" and " At 0: dead." or " At 0: paralyzed."
            if attr == "str" and ch.str == 0 then ch.down = "dead" end
            table.insert(lines, string.format("The trap springs on %s: %d %s damage, now %d.%s", ch.name, dmg,
                C.ATTR_NAMES[attr], ch[attr], ch[attr] == 0 and zero or ""))
        else
            table.insert(lines, "The trap springs.")
        end
    end
    return new, table.concat(lines, " "), string.format("Room %d: %s.", i, r.t)
end

--- The party goes in, at the entrance. Returns a line.
function Dg.enter(run, rng)
    rng = rng or O.defaultRng
    local g = run.realm[run.at]
    local p = g.points[g.at]
    if p.type ~= "dungeon" then return nil, "There is no dungeon here." end
    if not p.dungeon then p.dungeon = Dg.new(rng, p.name) end
    local d = p.dungeon
    run.inside = g.at
    run.time.mode = "dungeon"
    d.at = 1
    local _, line, where = arrive(run, d, 1, rng)
    J.add("Into " .. d.name .. ". " .. where .. (line ~= "" and (" " .. line) or ""), "dungeon")
    turn(run, d, rng, true)
    return (("Into " .. d.name .. ". " .. line):gsub("%s+$", ""):gsub("  ", " "))
end

--- The way back to the entrance (room 1) through rooms the party has been
-- in, along known ways: the rooms to walk through, the last being 1.
-- Empty at the entrance; nil if there is no known way.
function Dg.wayOut(d)
    if d.rooms[d.at].entrance then return {} end
    local from, queue = { [d.at] = d.at }, { d.at }
    while #queue > 0 do
        local i = table.remove(queue, 1)
        for _, p in ipairs(d.paths) do
            local j = p.a == i and p.b or p.b == i and p.a or nil
            if j and not from[j] and Dg.known(p) and d.rooms[j].visited then
                from[j] = i
                if d.rooms[j].entrance then
                    local route = { j }
                    while from[route[1]] ~= d.at do table.insert(route, 1, from[route[1]]) end
                    return route
                end
                table.insert(queue, j)
            end
        end
    end
end

--- The party leaves the dungeon. Every dungeon's way out is its entrance,
-- room 1; from anywhere else the party walks back to it the way it knows,
-- a turn for each room (rooms already seen: no events). Not while an
-- encounter or an Exhaustion waits. Returns a line, or nil and why not.
function Dg.leave(run)
    local d = Dg.current(run)
    if not d then return nil, "Not in a dungeon." end
    if run.encounter then return nil, "Deal with the encounter first: fight, talk or avoid." end
    if Dg.exhausted(run) then return nil, "Exhausted: rest, take a Fatigue or eat a ration first." end
    local route = Dg.wayOut(d)
    if not route then return nil, "No known way back to the entrance, room 1." end
    require("crossdeck/cairn/encounter").settle(run)
    local back = ""
    if #route > 0 then
        for _, i in ipairs(route) do
            T.nextTurn(run.time)
            d.turns = (d.turns or 0) + 1
            d.at = i
        end
        d.event = nil
        back = "Back through room" .. (#route > 1 and "s " or " ") .. table.concat(route, ", ")
            .. " to the entrance (" .. #route .. " turn" .. (#route == 1 and "" or "s") .. "). "
    end
    run.inside = nil
    run.time.mode = "wilds"
    local line = back .. "Out of " .. d.name .. " after " .. (d.turns or 0) .. " turns."
    J.add(line, "dungeon")
    return line
end

--- Moves to room j through a known door. Returns a line, or nil and why not.
function Dg.move(run, j, rng)
    rng = rng or O.defaultRng
    local d = Dg.current(run)
    local p = d and Dg.pathBetween(d, d.at, j)
    if not p or not Dg.known(p) then return nil, "No known way there." end
    local cond, why = Dg.through(run, p)
    if cond == nil then return nil, why end
    if run.encounter then return nil, "Deal with the encounter first: fight, talk or avoid." end
    if Dg.exhausted(run) then return nil, "Exhausted: rest, take a Fatigue or eat a ration first." end
    if cond ~= "" then
        -- Getting through costs a turn of its own the first time.
        T.nextTurn(run.time)
        d.turns = (d.turns or 0) + 1
    end
    local new, line, where = arrive(run, d, j, rng)
    if cond ~= "" then line = cond .. " " .. line end
    if not d.lit then line = line .. " " .. Dg.panic(run, rng) end
    J.add(where .. " " .. line, "dungeon")
    turn(run, d, rng, new)
    line = line:gsub("^%s+", "")
    return line ~= "" and line or ("Into room " .. j .. ".")
end

-- Whether a living character carries something whose name has `word`.
local function partyHas(run, word)
    for _, ch in ipairs(run.party) do
        if C.alive(ch) then
            for _, it in ipairs(ch.items) do
                if it.t:lower():find(word, 1, true) then return ch end
            end
        end
    end
end

--- What a conditional path asks of the party: "" for an open way, a line
-- when getting through takes a turn (the first time), or nil and why not.
-- A climb needs rope or climbing gear; a narrow gap lets nothing bulky by.
function Dg.through(run, p)
    if p.kind ~= "conditional" or p.open then return "" end
    local c = p.condition or ""
    if c:find("rope", 1, true) then
        if not (partyHas(run, "rope") or partyHas(run, "climb") or partyHas(run, "grappl")) then
            return nil, c .. ". No one carries rope or climbing gear."
        end
    elseif c:find("bulky", 1, true) then
        for _, ch in ipairs(run.party) do
            if C.alive(ch) then
                for _, it in ipairs(ch.items) do
                    if it.b then return nil, c .. ": " .. ch.name .. " must leave the " .. it.t .. " behind first." end
                end
            end
        end
    end
    p.open = true
    return c .. ": getting through takes a turn."
end

--- Searches the room: its hidden doors and its trap. A turn; a second turn
-- in the same room calls for an event.
function Dg.search(run, rng)
    rng = rng or O.defaultRng
    local d = Dg.current(run)
    if not d then return nil, "Not in a dungeon." end
    if run.encounter then return nil, "Deal with the encounter first: fight, talk or avoid." end
    if Dg.exhausted(run) then return nil, "Exhausted: rest, take a Fatigue or eat a ration first." end
    local r = d.rooms[d.at]
    local found = 0
    for _, p in ipairs(d.paths) do
        if p.kind == "hidden" and not p.found and (p.a == d.at or p.b == d.at) then
            p.found = true
            found = found + 1
        end
    end
    local parts = { found > 0 and (found .. " hidden way" .. (found == 1 and "" or "s") .. " found") or "No hidden ways" }
    if r.type == "trap" and not r.sprung then
        r.found = true
        table.insert(parts, "the trap is found: " .. r.b)
    end
    r.searched = true
    local line = "Searched room " .. d.at .. ": " .. table.concat(parts, "; ") .. "."
    J.add(line, "dungeon")
    r.turns = (r.turns or 0) + 1
    turn(run, d, rng, r.turns > 1)
    return line
end

--- Rests a turn: with light, and no Encounter, everyone's HP comes back.
function Dg.rest(run, rng)
    rng = rng or O.defaultRng
    local d = Dg.current(run)
    if not d then return nil, "Not in a dungeon." end
    if run.encounter then return nil, "Deal with the encounter first: fight, talk or avoid." end
    if Dg.exhausted(run) then return nil, "Exhausted: rest, take a Fatigue or eat a ration first." end
    if not d.lit then return nil, "Resting needs light: light a torch first." end
    local e = turn(run, d, rng, true)
    local line
    if e.name == "Encounter" then
        line = "Rest cut short: an encounter."
    else
        local healed = {}
        for _, ch in ipairs(run.party) do
            if C.alive(ch) and not ch.deprived and ch.hp < ch.maxhp then
                C.rest(ch)
                if ch.hp > 0 then table.insert(healed, ch.name) end
            end
        end
        line = "Rested a turn" .. (#healed > 0 and (": " .. table.concat(healed, ", ") .. " back to full HP") or "")
            .. "."
    end
    J.add(line, "dungeon")
    return line
end

-- Whether a character carries an item whose name starts with `name`.
local function carries(ch, name)
    for i, it in ipairs(ch.items) do
        if it.t:lower():sub(1, #name) == name:lower() then return i end
    end
end

--- Puts the light out (Light: "Torches last until they are put out by a
-- character or their environment"): lit again with LIGHT, a lighting more.
function Dg.putOut(run)
    local d = Dg.current(run)
    if not d then return nil, "Not in a dungeon." end
    if not d.lit then return nil, "There is no light to put out." end
    d.lit = false
    local line = "The party puts the light out. In the dark, moving risks panic."
    J.add(line, "dungeon")
    return line
end

--- Lights a light from whoever carries one: a torch (one of its 3
-- lightings), else a lantern and a use of an Oil Can (6 uses), else a
-- Candle Helmet (6 uses). Light calms the panicked.
function Dg.light(run)
    local d = Dg.current(run)
    if not d then return nil, "Not in a dungeon." end
    if d.lit then return nil, "The light is already lit." end
    local line
    for _, ch in ipairs(run.party) do
        local i = C.alive(ch) and C.find(ch, "Torch")
        if i then
            local left = C.useOne(ch, i)
            line = ch.name .. " lights a torch (" .. left .. " lighting" .. (left == 1 and "" or "s") .. " left)."
            break
        end
    end
    if not line then
        for _, ch in ipairs(run.party) do
            local oil = C.alive(ch) and carries(ch, "Lantern") and C.find(ch, "Oil Can")
            if oil then
                local left = C.useOne(ch, oil)
                line = ch.name .. " lights a lantern (oil: " .. left .. " use" .. (left == 1 and "" or "s") .. " left)."
                break
            end
        end
    end
    if not line then
        for _, ch in ipairs(run.party) do
            local i = C.alive(ch) and C.find(ch, "Candle")
            if i then
                local left = C.useOne(ch, i)
                line = ch.name .. " lights a candle (" .. left .. " use" .. (left == 1 and "" or "s") .. " left)."
                break
            end
        end
    end
    if not line then return nil, "No one has a torch, a lantern with oil, or a candle to light." end
    d.lit = true
    local calm = {}
    for _, ch in ipairs(run.party) do
        if ch.panicked then ch.panicked = nil table.insert(calm, ch.name) end
    end
    if #calm > 0 then line = line .. " " .. table.concat(calm, ", ") .. " calm" .. (#calm == 1 and "s" or "") .. " down." end
    J.add(line, "dungeon")
    return line
end

--- Enveloped by darkness: each living character not yet panicked makes a
-- WIL save or panics (0 HP until rested). Returns a line.
function Dg.panic(run, rng)
    local parts = {}
    for _, ch in ipairs(run.party) do
        if C.alive(ch) and not ch.panicked and not ch.down then
            if not C.save(ch, "wil", rng) then
                ch.panicked = true
                ch.hp = 0
                table.insert(parts, ch.name .. " panics (0 HP)")
            end
        end
    end
    return "In the dark: WIL saves against panic" .. (#parts > 0 and (", " .. table.concat(parts, ", ")) or ", all hold") .. "."
end

--- A turn passes where the party stands (the Time tool's NEXT TURN): a
-- second turn in a room calls for an event. Not while an encounter or an
-- Exhaustion waits. Returns the event, or nil and why not.
function Dg.wait(run, rng)
    local d = Dg.current(run)
    if not d then return nil, "Not in a dungeon." end
    if run.encounter then return nil, "Deal with the encounter first: fight, talk or avoid." end
    if Dg.exhausted(run) then return nil, "Exhausted: rest, take a Fatigue or eat a ration first." end
    local r = d.rooms[d.at]
    r.turns = (r.turns or 0) + 1
    return turn(run, d, rng or O.defaultRng, r.turns > 1) or true
end

--- A Dungeon Events roll called for by noise or haste (the Time tool's
-- EVENT), in the same turn. Returns the event, or nil and why not.
function Dg.noise(run, rng)
    local d = Dg.current(run)
    if not d then return nil, "Not in a dungeon." end
    if run.encounter then return nil, "Deal with the encounter first: fight, talk or avoid." end
    if Dg.exhausted(run) then return nil, "Exhausted: rest, take a Fatigue or eat a ration first." end
    local rng2 = rng or O.defaultRng
    local e = T.dungeonEvent(run.time, rng2)
    d.event = { name = e.name, t = e.t, turn = run.time.turn, room = d.at }
    if e.name == "Encounter" then
        require("crossdeck/cairn/encounter").start(run, rng2)
    elseif e.name == "Loss" then
        d.event.unlit = d.lit or nil
        if d.lit then d.lit = false J.add("The light goes out.", "event") end
    elseif e.name == "Exhaustion" then
        d.event.pending = true
    end
    return d.event
end

-- ---- Exhaustion: the party must rest, add a Fatigue, or eat a ration ----------------

--- The dungeon event still on the room this turn, or nil.
function Dg.lastEvent(run, d)
    local e = d and d.event
    if e and e.turn == run.time.turn and e.room == d.at then return e end
end

--- Whether an Exhaustion waits for the party's choice.
function Dg.exhausted(run)
    local d = Dg.current(run)
    local e = Dg.lastEvent(run, d)
    return e and e.name == "Exhaustion" and e.pending or false
end

local function exhaustion(run)
    local d = Dg.current(run)
    if not Dg.exhausted(run) then return nil end
    return d, d.event
end

--- Exhaustion, the party rests: a turn passes and calls for another roll
-- on the Dungeon Events table. Returns a line.
function Dg.exhaustRest(run, rng)
    local d, e = exhaustion(run)
    if not d then return nil, "Nothing to rest from." end
    e.pending = nil
    J.add("Exhausted, the party rests a turn.", "dungeon")
    turn(run, d, rng or O.defaultRng, true)
    return "The party rests a turn: another dungeon event."
end

--- Exhaustion, each adds a Fatigue (one with no free slot drops an item for it).
function Dg.exhaustFatigue(run)
    local d, e = exhaustion(run)
    if not d then return nil, "Nothing to tire from." end
    e.pending = nil
    local parts = {}
    for _, ch in ipairs(run.party) do
        local l = C.tire(ch)
        if l then table.insert(parts, l) end
    end
    local line = "Exhausted: " .. (#parts > 0 and table.concat(parts, ", ") or "no one") .. "."
    e.done = line
    J.add(line, "dungeon")
    return line
end

--- Exhaustion, each eats a ration (one with none left goes without).
function Dg.exhaustRation(run)
    local d, e = exhaustion(run)
    if not d then return nil, "Nothing to eat for." end
    e.pending = nil
    local parts = {}
    for _, ch in ipairs(run.party) do
        local i = C.find(ch, "Ration")
        if i then
            local left = C.useOne(ch, i)
            table.insert(parts, ch.name .. " eats a ration (" .. left .. " left)")
        else
            table.insert(parts, ch.name .. " has no rations")
        end
    end
    local line = "Exhausted: " .. (#parts > 0 and table.concat(parts, ", ") or "no one eats") .. "."
    e.done = line
    J.add(line, "dungeon")
    return line
end

-- ---- what a room is, worded as a prompt ---------------------------------------------

local function article(word)
    return (word:match("^[AEIOUaeiou]") and "an " or "a ") .. word
end

-- "Levitates" -> "levitating".
local GERUND = { Alarms = "sounding an alarm", Illusion = "an illusion", Repels = "repelling",
                 Teleport = "teleporting" }
local function gerund(v)
    if GERUND[v] then return GERUND[v] end
    local w = v:lower():gsub("s$", "")
    if w:match("[^aeiou]e$") then w = w:sub(1, -2) end
    return w .. "ing"
end

-- Plural or mass nouns take no article.
local MASS = { Smoke = true, Treasure = true, Liquid = true, Writing = true }
local function noun(v)
    if MASS[v] or v:match("s$") then return v:lower() end
    return article(v:lower())
end

local function cap(s) return s:sub(1, 1):upper() .. s:sub(2) end

--- What a room holds, worded as a prompt to interpret: "A creature,
-- levitating." The values are the room's rolls on Cairn's Dungeon tables.
function Dg.prompt(r)
    local a, b = (r.b or ""):match("^[^:]+: ([^.]+)%. [^:]+: ([^.]+)%.$")
    a, b = a or r.t, b
    if r.type == "monster" then
        return cap(a:lower()) .. " monsters" .. (r.monster and (" (" .. r.monster .. ")") or "")
            .. (b and (", " .. b:lower()) or "") .. "."
    elseif r.type == "lore" then
        return cap(article(a:lower())) .. (b and (", with a clue in its " .. b:lower()) or "") .. "."
    elseif r.type == "special" then
        return cap(noun(a)) .. (b and (", " .. gerund(b)) or "") .. "."
    elseif r.type == "trap" then
        return "A trap that " .. a:lower() .. (b and (", set off by " .. b:lower()) or "") .. "."
    end
    return r.b or r.t
end

--- How to read a room's prompt.
Dg.HINTS = {
    monster = "Monsters live here, doing this. Who exactly: the encounter card.",
    lore = "A room with a clue to the dungeon's story: what does it say?",
    special = "Something strange: what is it, what does it do?",
    trap = "Something here hurts whoever sets it off. SEARCH finds it.",
}

--- The event on the room, said as what it asks of the party.
function Dg.eventText(run, d)
    local e = Dg.lastEvent(run, d)
    if not e then return nil end
    if e.name == "Encounter" then
        local enc = run.encounter
        if enc then
            local E = require("crossdeck/cairn/encounter")
            return "Someone comes: " .. E.label(enc):gsub("^A", "a") .. ", " .. enc.reaction:lower() .. ". ENCOUNTER: fight, talk or avoid."
        end
        return "Someone came; it is dealt with."
    elseif e.name == "Loss" then
        if not d.lit then
            return "The light is out" .. (e.unlit and "" or " (it was already)") .. ": LIGHT relights it. "
                .. "In the dark the party risks panic."
        end
        return "A Loss put the light out; it is lit again."
    elseif e.name == "Exhaustion" then
        if e.pending then return "The party must rest (another event), add a Fatigue each, or eat a ration each." end
        return e.done or "The party rested."
    end
    return e.t
end

--- The bestiary group a monster room's monster belongs to, if any.
function Dg.monsterGroup(r)
    if r.type ~= "monster" then return nil end
    local B = require("crossdeck/cairn/bestiary")
    for _, g in ipairs(B.groups()) do
        if g.name == r.t then return g end
    end
end

function Dg.roomTitle(r, i)
    local kinds = { monster = "Monster", lore = "Lore", special = "Special", trap = "Trap" }
    return string.format("Room %d%s, %s", i, r.entrance and " (entrance)" or "", kinds[r.type]:lower())
end

return Dg
