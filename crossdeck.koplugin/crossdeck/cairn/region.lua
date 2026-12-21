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
only shows once the party has been there. Hidden paths are found by
exploring. Each point can carry the player's own note.

Cairn second edition by Yochai Gal, CC BY-SA 4.0.
--]]--

local D = require("crossdeck/cairn/data")
local O = require("crossdeck/cairn/oracle")

local R = {}

R.ROUTES = { "Road", "Trail", "Wilderness" }   -- +0, +1, +2 watches
R.LOST = { 0, 2, 3 }                           -- odds of getting lost, in 6
R.LENGTHS = { "Short", "Medium", "Long" }       -- 1, 2, 3 watches
R.TERRAINS = { "Easy", "Tough", "Perilous" }    -- +0, +1, +2 watches
R.LETTERS = { heart = "H", settlement = "S", waypoint = "W", curiosity = "C", lair = "L", dungeon = "D" }
R.MAX_LINKS = 4

local function pick(rng, list) return list[rng(#list) + 1] end

local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- Whether segments ab and cd cross (sharing an end does not count).
local function crosses(a, b, c, d)
    if a == c or a == d or b == c or b == d then return false end
    local function side(p, q, r) return (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x) end
    local d1, d2 = side(a, b, c), side(a, b, d)
    local d3, d4 = side(c, d, a), side(c, d, b)
    return ((d1 > 0) ~= (d2 > 0)) and ((d3 > 0) ~= (d4 > 0))
end

--- Watches a path takes: length + route + terrain.
function R.watches(p) return p.len + (p.route - 1) + (p.terrain - 1) end

--- A new region. `rng(n)` gives 0..n-1.
function R.new(rng)
    rng = rng or O.defaultRng
    local g = { points = {}, paths = {}, at = 1 }
    local count = 1 + 2 + rng(6) + 1 -- the Heart and 3-8 more
    -- Where the points lie, in 0..1 both ways, kept apart.
    local tries = 0
    while #g.points < count and tries < 2000 do
        tries = tries + 1
        local p = { x = 0.08 + rng(1000) / 1000 * 0.84, y = 0.08 + rng(1000) / 1000 * 0.84 }
        local ok = true
        for _, q in ipairs(g.points) do
            if dist(p, q) < 0.24 then ok = false break end
        end
        if ok then table.insert(g.points, p) end
    end
    for i, p in ipairs(g.points) do
        local poi = O.place(rng, i == 1 and (rng(2) == 0 and "settlement" or "waypoint") or nil)
        p.type = i == 1 and "heart" or poi.type
        p.kind, p.feature, p.name = poi.kind, poi.feature, poi.name
        p.base = poi.type
    end
    g.points[1].seen, g.points[1].visited = true, true
    -- Paths: the shortest that join everything (they never cross), then a few loops.
    local pairs_ = {}
    for i = 1, #g.points do
        for j = i + 1, #g.points do
            table.insert(pairs_, { i, j, dist(g.points[i], g.points[j]) })
        end
    end
    table.sort(pairs_, function(a, b) return a[3] < b[3] end)
    local group = {}
    for i = 1, #g.points do group[i] = i end
    local function root(i) while group[i] ~= i do i = group[i] end return i end
    local links = {}
    for i = 1, #g.points do links[i] = 0 end
    local function free(i, j)
        for _, p in ipairs(g.paths) do
            if crosses(g.points[i], g.points[j], g.points[p.a], g.points[p.b]) then return false end
        end
        return true
    end
    local function add(i, j, d)
        local path = {
            a = i, b = j,
            len = d < 0.33 and 1 or d < 0.55 and 2 or 3,
            route = ({ 1, 1, 2, 2, 2, 3 })[rng(6) + 1],
            terrain = ({ 1, 1, 1, 2, 2, 3 })[rng(6) + 1],
            feature = pick(rng, D.places.path.feature),
            condition = pick(rng, D.places.path.condition),
        }
        local k = rng(6)
        path.kind = k == 4 and "hidden" or k == 5 and "conditional" or "standard"
        path.place, path.landmark = O.terrainOf(rng, R.TERRAINS[path.terrain])
        table.insert(g.paths, path)
        links[i], links[j] = links[i] + 1, links[j] + 1
    end
    for _, pr in ipairs(pairs_) do
        local a, b = root(pr[1]), root(pr[2])
        if a ~= b then
            group[a] = b
            add(pr[1], pr[2], pr[3])
        end
    end
    -- The tree's paths are never hidden, so every point can be reached.
    for _, p in ipairs(g.paths) do
        if p.kind == "hidden" then p.kind = "standard" end
    end
    local extra = math.floor(#g.points / 2)
    for _, pr in ipairs(pairs_) do
        if extra <= 0 then break end
        local i, j = pr[1], pr[2]
        if pr[3] < 0.6 and links[i] < R.MAX_LINKS and links[j] < R.MAX_LINKS and not R.pathBetween(g, i, j)
            and free(i, j) and rng(2) == 0 then
            add(i, j, pr[3])
            extra = extra - 1
        end
    end
    return R.upgrade(g, rng)
end

--- A region saved by an older CrossDeck: every point shows, and it gets
-- its name, people and faction.
function R.upgrade(g, rng)
    for _, pt in ipairs(g.points) do pt.seen = true end
    if type(g.info) ~= "table" then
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

function R.pathBetween(g, i, j)
    for k, p in ipairs(g.paths) do
        if (p.a == i and p.b == j) or (p.a == j and p.b == i) then return p, k end
    end
end

--- Whether the party knows a path: not hidden, or found.
function R.known(p) return p.kind ~= "hidden" or p.found end

--- Marks as seen the points along known paths from visited ones.
function R.look(g)
    for _, p in ipairs(g.paths) do
        if R.known(p) and (g.points[p.a].visited or g.points[p.b].visited) then
            g.points[p.a].seen, g.points[p.b].seen = true, true
        end
    end
end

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
    R.look(g)
    return p, w, lost
end

--- Searches where the party is: the Die of Fate, 4+ finds the hidden paths
-- from here. Returns the roll and how many were found.
function R.search(g, rng)
    rng = rng or O.defaultRng
    local r = rng(6) + 1
    local found = 0
    if r >= 4 then
        for _, p in ipairs(g.paths) do
            if p.kind == "hidden" and not p.found and (p.a == g.at or p.b == g.at) then
                p.found = true
                found = found + 1
            end
        end
        R.look(g)
    end
    return r, found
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
        if type(p.x) ~= "number" or type(p.y) ~= "number" or not R.LETTERS[p.type] or type(p.name) ~= "string" then
            return false
        end
    end
    for _, p in ipairs(g.paths) do
        if not (g.points[p.a] and g.points[p.b] and R.ROUTES[p.route] and R.LENGTHS[p.len] and R.TERRAINS[p.terrain]) then
            return false
        end
    end
    return true
end

return R
