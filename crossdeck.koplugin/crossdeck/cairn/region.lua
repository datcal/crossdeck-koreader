--[[--
A Cairn region as a pointcrawl, made the way the Warden's Guide's Setting
Seeds draw one: a Heart, then 3 to 8 points of interest dropped by the POI
Die Drop Table, each with its kind, feature and name; paths join them,
each a road, trail or wilderness route, short, medium or long, through
easy, tough or perilous terrain, some of them hidden or conditional, each
with a feature and a condition. A journey takes as many watches as Cairn's
Wilderness Exploration adds up.

The region also has a name (the Naming Procedures' realm names), its
people (culture and resources) and a faction, from the Setting Seeds.

The party starts at the Heart and has a rough idea of the land: every point
and every path that is not hidden shows from the start, but what a point is
only shows once the party has been there. Each point can carry a note.

Every region has a way out on each of its four sides from the start
(R.ensureEdges): a point on the map's border that leads into the
neighbouring region that way, drawn when the party first crosses, so the
party can walk on in any direction. The region also grows as it is
explored: exploring can find a new point near where the party stands
(R.grow), up to R.MAX_POINTS; once it is full, or at its edge, exploring
finds another way out (R.edge). A realm is the list of regions walked so
far.

The layout helpers (R.scatter, R.connect) also draw dungeons.

Cairn second edition by Yochai Gal, CC BY-SA 4.0.
--]]--

local D = require("crossdeck/cairn/data")
local O = require("crossdeck/cairn/oracle")

local R = {}

R.ROUTES = { "Road", "Trail", "Wilderness" }   -- +0, +1, +2 watches
R.LOST = { 0, 2, 3 }                           -- odds of getting lost, in 6
R.LENGTHS = { "Short", "Medium", "Long" }       -- 1, 2, 3 watches
R.TERRAINS = { "Easy", "Tough", "Perilous" }    -- +0, +1, +2 watches
R.LETTERS = { heart = "H", settlement = "S", waypoint = "W", curiosity = "C", lair = "L", dungeon = "D",
              edge = "\u{00BB}" }
R.MAX_LINKS = 4
R.MAX_POINTS = 16
-- The map is drawn wider than tall (about 5:3 on a reader held upright), so
-- distances count up and down this much more, to keep points apart on screen.
R.ASPECT = 1.6
R.SIDES = { "north", "east", "south", "west" }
R.OPPOSITE = { north = "south", south = "north", east = "west", west = "east" }

local function pick(rng, list) return list[rng(#list) + 1] end

local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + ((a.y - b.y) / R.ASPECT) ^ 2) end
R.dist = dist

-- Whether segments ab and cd cross (sharing an end does not count).
local function crosses(a, b, c, d)
    if a == c or a == d or b == c or b == d then return false end
    local function side(p, q, r) return (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x) end
    local d1, d2 = side(a, b, c), side(a, b, d)
    local d3, d4 = side(c, d, a), side(c, d, b)
    return ((d1 > 0) ~= (d2 > 0)) and ((d3 > 0) ~= (d4 > 0))
end
R.crosses = crosses

--- Whether a path from point i to point j would cross none of `paths`.
function R.free(points, paths, i, j)
    for _, p in ipairs(paths) do
        if crosses(points[i], points[j], points[p.a], points[p.b]) then return false end
    end
    return true
end

--- Whether a point at (x, y) keeps `gap` from every other point.
function R.room(points, x, y, gap)
    for _, q in ipairs(points) do
        if dist({ x = x, y = y }, q) < gap then return false end
    end
    return true
end

--- `count` points scattered in 0..1 both ways (inside `margin`), kept `gap` apart.
function R.scatter(rng, count, gap, margin)
    local points, tries = {}, 0
    while #points < count and tries < 3000 do
        tries = tries + 1
        local x = margin + rng(1000) / 1000 * (1 - 2 * margin)
        local y = margin + rng(1000) / 1000 * (1 - 2 * margin)
        if R.room(points, x, y, gap) then table.insert(points, { x = x, y = y }) end
    end
    return points
end

--- Joins the points: the shortest paths that reach every point (which
-- never cross), then a few loops, at most `maxLinks` a point. make(i, j, d,
-- inTree) returns the path's table (a and b are set here). Returns them.
function R.connect(points, rng, make, maxLinks)
    local paths, pairs_ = {}, {}
    for i = 1, #points do
        for j = i + 1, #points do table.insert(pairs_, { i, j, dist(points[i], points[j]) }) end
    end
    table.sort(pairs_, function(a, b) return a[3] < b[3] end)
    local group, links = {}, {}
    for i = 1, #points do group[i], links[i] = i, 0 end
    local function root(i) while group[i] ~= i do i = group[i] end return i end
    local function add(i, j, d, tree)
        local p = make(i, j, d, tree)
        p.a, p.b = i, j
        table.insert(paths, p)
        links[i], links[j] = links[i] + 1, links[j] + 1
    end
    for _, pr in ipairs(pairs_) do
        local a, b = root(pr[1]), root(pr[2])
        if a ~= b then
            group[a] = b
            add(pr[1], pr[2], pr[3], true)
        end
    end
    local extra = math.floor(#points / 2)
    for _, pr in ipairs(pairs_) do
        if extra <= 0 then break end
        local i, j = pr[1], pr[2]
        local linked = false
        for _, p in ipairs(paths) do
            if (p.a == i and p.b == j) or (p.a == j and p.b == i) then linked = true end
        end
        if pr[3] < 0.6 and links[i] < maxLinks and links[j] < maxLinks and not linked
            and R.free(points, paths, i, j) and rng(2) == 0 then
            add(i, j, pr[3], false)
            extra = extra - 1
        end
    end
    return paths
end

--- Watches a path takes: length + route + terrain.
function R.watches(p) return p.len + (p.route - 1) + (p.terrain - 1) end

-- A region path `d` long. Paths that join the region up (`tree`) are
-- never hidden, so every point can be reached.
local function newPath(rng, d, tree)
    local path = {
        len = d < 0.33 and 1 or d < 0.55 and 2 or 3,
        route = ({ 1, 1, 2, 2, 2, 3 })[rng(6) + 1],
        terrain = ({ 1, 1, 1, 2, 2, 3 })[rng(6) + 1],
        feature = pick(rng, D.places.path.feature),
        condition = pick(rng, D.places.path.condition),
    }
    local k = rng(6)
    path.kind = k == 4 and not tree and "hidden" or k == 5 and "conditional" or "standard"
    path.place, path.landmark = O.terrainOf(rng, R.TERRAINS[path.terrain])
    return path
end

-- Fills in a point of interest: its kind, feature and name.
local function stock(rng, p, heart)
    local poi = O.place(rng, heart and (rng(2) == 0 and "settlement" or "waypoint") or nil)
    p.type = heart and "heart" or poi.type
    p.kind, p.feature, p.name = poi.kind, poi.feature, poi.name
    p.base = poi.type
    p.seen = true
    return p
end

--- A new region. `rng(n)` gives 0..n-1. With `from` (a side: "west"), the
-- party comes in from that side, at a way out back, whose index is
-- returned too.
function R.new(rng, from)
    rng = rng or O.defaultRng
    local g = { points = R.scatter(rng, 1 + 2 + rng(6) + 1, 0.2, 0.1), at = 1 } -- the Heart and 3-8 more
    for i, p in ipairs(g.points) do stock(rng, p, i == 1) end
    g.points[1].visited = true
    g.paths = R.connect(g.points, rng, function(_, _, d, tree) return newPath(rng, d, tree) end, R.MAX_LINKS)
    R.upgrade(g, rng)
    local e = from and R.edgeAt(g, rng, from)
    R.ensureEdges(g, rng)
    if e then
        g.at = e
        g.points[e].visited = true
        g.points[1].visited = false
        return g, e
    end
    return g
end

--- A region saved by an older CrossDeck: every point shows, and it gets
-- its name, people and faction.
function R.upgrade(g, rng)
    for _, pt in ipairs(g.points) do pt.seen = true end
    local i = g.info
    if type(i) ~= "table" or type(i.name) ~= "string" or type(i.people) ~= "string" or type(i.faction) ~= "table"
        or type(i.faction.t) ~= "string" or type(i.faction.b) ~= "string" then
        rng = rng or O.defaultRng
        g.info = { name = O.roll("realm_name", rng).t, people = O.roll("culture", rng).b, faction = O.roll("faction", rng) }
    end
    return g
end

--- The region's name, people and faction, as text.
function R.infoText(g)
    local i = g.info
    if not i then return "" end
    return i.name .. "\n\nPEOPLE\n" .. i.people .. "\n\nFACTION: " .. i.faction.t:upper() .. "\n" .. i.faction.b
end

-- Joins point j to `near` or else the nearest point a path can reach
-- without crossing another. Returns the path.
local function linkNearest(g, j, rng, near)
    local order = {}
    if near then table.insert(order, { near, dist(g.points[near], g.points[j]) }) end
    local rest = {}
    for i, q in ipairs(g.points) do
        if i ~= j and i ~= near then table.insert(rest, { i, dist(q, g.points[j]) }) end
    end
    table.sort(rest, function(a, b) return a[2] < b[2] end)
    for _, o in ipairs(rest) do table.insert(order, o) end
    for _, o in ipairs(order) do
        if R.free(g.points, g.paths, o[1], j) then
            local p = newPath(rng, o[2], true)
            p.a, p.b = o[1], j
            table.insert(g.paths, p)
            return p
        end
    end
end

--- Grows the region: a new point of interest near where the party is,
-- joined to it (or the nearest point a path can reach). Returns its index,
-- or nil when the region is full or there is no room near here.
function R.grow(g, rng)
    rng = rng or O.defaultRng
    if R.count(g) >= R.MAX_POINTS then return nil end
    local here = g.points[g.at]
    for _ = 1, 60 do
        local a = rng(360) / 180 * math.pi
        local r = 0.14 + rng(100) / 100 * 0.16
        local x, y = here.x + math.cos(a) * r, here.y + math.sin(a) * r * R.ASPECT
        if x > 0.06 and x < 0.94 and y > 0.06 and y < 0.94 and R.room(g.points, x, y, 0.14) then
            table.insert(g.points, stock(rng, { x = x, y = y }))
            if linkNearest(g, #g.points, rng, g.at) then return #g.points end
            table.remove(g.points)
        end
    end
end

--- The side of the map nearest a point, and how far it is.
function R.nearestSide(p)
    local d = { north = p.y, south = 1 - p.y, west = p.x, east = 1 - p.x }
    local best
    for _, s in ipairs(R.SIDES) do
        if not best or d[s] < d[best] then best = s end
    end
    return best, d[best]
end

--- Puts a way out on the map's `side`, near point `near` (where the party
-- is, by default) if it can, joined to the map. Returns its index, or nil
-- if there is no room.
function R.edgeAt(g, rng, side, near, gap)
    rng = rng or O.defaultRng
    gap = gap or 0.14
    near = near or g.at
    local here = g.points[near] or { x = 0.5, y = 0.5 }
    for k = 0, 40 do
        local off = (k == 0) and 0 or ((k % 2 == 1 and 1 or -1) * math.ceil(k / 2) * 0.05)
        local along = math.max(0.08, math.min(0.92, ((side == "north" or side == "south") and here.x or here.y) + off))
        local x, y
        if side == "north" then x, y = along, 0.04 elseif side == "south" then x, y = along, 0.96
        elseif side == "west" then x, y = 0.04, along else x, y = 0.96, along end
        if R.room(g.points, x, y, gap) then
            table.insert(g.points, { x = x, y = y, type = "edge", side = side, seen = true,
                                     name = "The way " .. side, kind = "Way out", feature = "Leads out of the region" })
            if linkNearest(g, #g.points, rng, near) then return #g.points end
            table.remove(g.points)
        end
    end
end

--- A way out on every side that has none, each near the point closest to
-- that side, so the party can go on in any direction. Returns how many
-- were added.
function R.ensureEdges(g, rng)
    local has, added = {}, 0
    for _, p in ipairs(g.points) do if p.type == "edge" then has[p.side] = true end end
    for _, side in ipairs(R.SIDES) do
        if not has[side] then
            -- Near the point closest to that side, else the next closest.
            local order = {}
            for i, p in ipairs(g.points) do
                if p.type ~= "edge" then
                    table.insert(order, { i, ({ north = p.y, south = 1 - p.y, west = p.x, east = 1 - p.x })[side] })
                end
            end
            table.sort(order, function(a, b) return a[2] < b[2] end)
            -- A crowded side lets the way out sit a little closer to its neighbours.
            local done = false
            for _, gap in ipairs({ 0.14, 0.09 }) do
                for _, o in ipairs(order) do
                    if R.edgeAt(g, rng, side, o[1], gap) then
                        added, done = added + 1, true
                        break
                    end
                end
                if done then break end
            end
        end
    end
    return added
end

--- A way out from where the party stands, on the nearest side.
function R.edge(g, rng)
    return R.edgeAt(g, rng, (R.nearestSide(g.points[g.at])))
end

--- Points of interest (ways out not counted).
function R.count(g)
    local n = 0
    for _, p in ipairs(g.points) do if p.type ~= "edge" then n = n + 1 end end
    return n
end

function R.pathBetween(g, i, j)
    for k, p in ipairs(g.paths) do
        if (p.a == i and p.b == j) or (p.a == j and p.b == i) then return p, k end
    end
end

--- Whether the party knows a path: not hidden, or found.
function R.known(p) return p.kind ~= "hidden" or p.found end

--- The path from where the party is to point j, if they know one.
function R.route(g, j)
    local p = R.pathBetween(g, g.at, j)
    if p and R.known(p) then return p end
end

--- Travels to point j along a known path. Rolls for getting lost (a lost
-- party takes a watch more). Returns the path, the watches it took, and
-- whether they got lost; nil if there is no known path.
function R.travel(g, j, rng)
    rng = rng or O.defaultRng
    local p = R.route(g, j)
    if not p then return nil end
    local w = R.watches(p)
    local lost = rng(6) + 1 <= R.LOST[p.route]
    if lost then w = w + 1 end
    g.at = j
    g.points[j].visited, g.points[j].seen = true, true
    return p, w, lost
end

--- Finds every hidden path from where the party is. Returns how many.
function R.reveal(g)
    local found = 0
    for _, p in ipairs(g.paths) do
        if p.kind == "hidden" and not p.found and (p.a == g.at or p.b == g.at) then
            p.found = true
            found = found + 1
        end
    end
    return found
end

--- Hidden paths from here still to find.
function R.hiddenHere(g)
    local n = 0
    for _, p in ipairs(g.paths) do
        if p.kind == "hidden" and not p.found and (p.a == g.at or p.b == g.at) then n = n + 1 end
    end
    return n
end

function R.seenCount(g)
    local n = 0
    for _, p in ipairs(g.points) do if p.visited then n = n + 1 end end
    return n
end

--- "Trail, medium, through tough forest (a hollow tree): 4 watches".
function R.pathLine(p)
    return string.format("%s, %s, through %s %s%s: %d watch%s", R.ROUTES[p.route], R.LENGTHS[p.len]:lower(),
        R.TERRAINS[p.terrain]:lower(), (p.place or ""):lower(),
        p.landmark and (" (" .. p.landmark:lower() .. ")") or "", R.watches(p), R.watches(p) == 1 and "" or "es")
end

function R.valid(g)
    if type(g) ~= "table" or type(g.points) ~= "table" or type(g.paths) ~= "table" or #g.points < 2
        or type(g.at) ~= "number" or not g.points[g.at] then return false end
    for _, p in ipairs(g.points) do
        if type(p) ~= "table" then return false end
        if type(p.x) ~= "number" or type(p.y) ~= "number" or not R.LETTERS[p.type] or type(p.name) ~= "string" then
            return false
        end
        if p.dungeon ~= nil and not require("crossdeck/cairn/dungeon").valid(p.dungeon) then p.dungeon = nil end
        -- A way out whose side is lost: the side nearest it.
        if p.type == "edge" and not R.OPPOSITE[p.side] then p.side = (R.nearestSide(p)) end
    end
    for _, p in ipairs(g.paths) do
        if type(p) ~= "table" or not (g.points[p.a] and g.points[p.b] and R.ROUTES[p.route] and R.LENGTHS[p.len] and R.TERRAINS[p.terrain]) then
            return false
        end
    end
    return true
end

return R
