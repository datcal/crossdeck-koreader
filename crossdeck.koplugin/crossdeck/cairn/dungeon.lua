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
- Light: a torch can be lit 3 times; a Loss event puts the light out.
  Without light the party risks panic.
- The party can leave the way it came in, from the entrance.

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
        if type(r.x) ~= "number" or type(r.y) ~= "number" or not Dg.LETTERS[r.type] then return false end
    end
    for _, p in ipairs(d.paths) do
        if not (d.rooms[p.a] and d.rooms[p.b]) then return false end
    end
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

-- A turn passes; with `event`, a Dungeon Events roll (an Encounter comes
-- with a reaction, a Loss puts the light out). Returns the event, or nil.
local function turn(run, d, rng, event)
    T.nextTurn(run.time)
    d.turns = (d.turns or 0) + 1
    if not event then return nil end
    local e = T.dungeonEvent(run.time, rng)
    if e.name == "Encounter" then
        local r = O.reaction({ log = {} }, rng)
        J.add("The encounter's reaction: " .. r.t .. ".", "event")
        e = { name = e.name, t = e.t, reaction = r.t }
    elseif e.name == "Loss" and d.lit then
        d.lit = false
        J.add("The light goes out.", "event")
    end
    return e
end

-- The party walks into room i: it is visited, and a trap may spring.
local function arrive(run, d, i, rng)
    local r = d.rooms[i]
    local new = not r.visited
    d.at = i
    r.visited = true
    r.turns = 0
    local lines = {}
    if r.type == "trap" and not r.found and not r.sprung and rng(6) < 2 then
        r.sprung = true
        local party = {}
        for _, ch in ipairs(run.party) do
            if ch.str > 0 then table.insert(party, ch) end
        end
        if #party > 0 then
            local ch = pick(rng, party)
            local attr = rng(2) == 0 and "str" or "dex"
            local dmg = rng(6) + 1
            ch[attr] = math.max(0, ch[attr] - dmg)
            table.insert(lines, string.format("The trap springs on %s: %d %s damage, now %d.%s", ch.name, dmg,
                C.ATTR_NAMES[attr], ch[attr], ch[attr] == 0 and " At 0: dead." or ""))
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
    local e = turn(run, d, rng, true)
    return (("Into " .. d.name .. ". " .. line .. " Event: " .. e.name .. "."):gsub("  ", " "))
end

--- The party leaves, from the entrance. Returns a line, or nil and why not.
function Dg.leave(run)
    local d = Dg.current(run)
    if not d then return nil, "Not in a dungeon." end
    if not d.rooms[d.at].entrance then return nil, "The way out is from room 1, the entrance." end
    run.inside = nil
    run.time.mode = "wilds"
    local line = "Out of " .. d.name .. " after " .. (d.turns or 0) .. " turns."
    J.add(line, "dungeon")
    return line
end

--- Moves to room j through a known door. Returns a line, or nil and why not.
function Dg.move(run, j, rng)
    rng = rng or O.defaultRng
    local d = Dg.current(run)
    local p = d and Dg.pathBetween(d, d.at, j)
    if not p or not Dg.known(p) then return nil, "No known way there." end
    local new, line, where = arrive(run, d, j, rng)
    if not d.lit then line = line .. " In the dark: the party risks panic." end
    J.add(where .. " " .. line, "dungeon")
    local e = turn(run, d, rng, new)
    if e then line = line .. " Event: " .. e.name .. "." end
    return (line:gsub("^%s+", ""))
end

--- Searches the room: its hidden doors and its trap. A turn; a second turn
-- in the same room calls for an event.
function Dg.search(run, rng)
    rng = rng or O.defaultRng
    local d = Dg.current(run)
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
    local e = turn(run, d, rng, r.turns > 1)
    if e then line = line .. " Event: " .. e.name .. "." end
    return line
end

--- Rests a turn: with light, and no Encounter, everyone's HP comes back.
function Dg.rest(run, rng)
    rng = rng or O.defaultRng
    local d = Dg.current(run)
    if not d.lit then return nil, "Resting needs light: light a torch first." end
    local e = turn(run, d, rng, true)
    local line
    if e.name == "Encounter" then
        line = "Rest cut short: an encounter."
    else
        local healed = {}
        for _, ch in ipairs(run.party) do
            if not ch.deprived and ch.hp < ch.maxhp then
                ch.hp = ch.maxhp
                table.insert(healed, ch.name)
            end
        end
        line = "Rested a turn" .. (#healed > 0 and (": " .. table.concat(healed, ", ") .. " back to full HP") or "")
            .. ". Event: " .. e.name .. "."
    end
    J.add(line, "dungeon")
    return line
end

--- Lights a torch (one of its 3 lightings) from whoever carries one.
function Dg.light(run)
    local d = Dg.current(run)
    if d.lit then return nil, "The light is already lit." end
    for _, ch in ipairs(run.party) do
        local i = C.find(ch, "Torch")
        if i then
            local left = C.useOne(ch, i)
            d.lit = true
            local line = ch.name .. " lights a torch (" .. left .. " lighting" .. (left == 1 and "" or "s") .. " left)."
            J.add(line, "dungeon")
            return line
        end
    end
    return nil, "No one has a torch to light."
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
