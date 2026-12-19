--[[--
Map Crawl: a map drawn as you explore it. The grid starts dark but for the
square you stand on; stepping onto a dark square next to you rolls what is
there (a room in a dungeon, a terrain in the wilds) and a line about it.
Some squares turn out to be walls or peaks and cannot be entered. Ported
from CrossDeck's story/MapCrawlCore, its random numbers included, so a map
grows the same way from the same seed.
--]]--

local bit = require("bit")

local Map = {}

Map.COLS, Map.ROWS = 7, 8
Map.DETAILS = 3
Map.MODES = { "Dungeon", "Wilds" } -- 0, 1

-- name, weight (how often it turns up; 0 never: the start), blocked, icon, details.
local DUNGEON = {
    { "Entrance", 0, false, "entrance", { "Daylight behind you, stone ahead.", "A rope hangs down from above.", "A door left ajar." } },
    { "Corridor", 4, false, "corridor", { "Narrow and damp.", "Scratches on the walls.", "It bends out of sight." } },
    { "Chamber", 4, false, "chamber", { "Empty, but someone camped here.", "Old furniture, broken.", "Pillars hold up the dark." } },
    { "Monster", 3, false, "monster", { "Something sleeps here.", "It sees you first.", "Bones and fresh tracks." } },
    { "Treasure", 2, false, "treasure", { "A small chest, locked.", "Coins scattered in the dust.", "Something glints on a body." } },
    { "Trap", 2, false, "trap", { "A loose flagstone clicks.", "A thin wire at ankle height.", "The air smells wrong." } },
    { "Stairs down", 1, false, "stairs", { "Steps spiral into the deep.", "A ladder down a shaft.", "A ramp, worn smooth." } },
    { "Shrine", 1, false, "shrine", { "Candles still burning.", "A defaced statue.", "Offerings, recent ones." } },
    { "Locked door", 2, false, "locked", { "Iron, with a heavy lock.", "Barred from the other side.", "A riddle carved on it." } },
    { "Collapsed", 2, true, nil, { "Rubble blocks the way.", "The ceiling came down.", "A solid wall." } },
    { "Water", 1, false, "water", { "A flooded passage.", "A still, black pool.", "An underground stream." } },
    { "Lair", 1, false, "lair", { "Something big lives here.", "A throne of junk.", "The smell is unbearable." } },
    { "Secret", 1, false, "secret", { "A hidden passage.", "A false wall swings open.", "A hollow under the floor." } },
}
local WILDS = {
    { "Camp", 0, false, "camp", { "Your fire, still warm.", "A ring of stones.", "Where the road ended." } },
    { "Plains", 4, false, "plains", { "Long grass to the horizon.", "Grazing animals scatter.", "Wind and nothing else." } },
    { "Forest", 4, false, "forest", { "Old trees, close together.", "A path someone keeps clear.", "Birdsong stops." } },
    { "Hills", 3, false, "hills", { "A view of the land around.", "Sheep and a lone shepherd.", "Cairns on the ridge." } },
    { "Peaks", 2, true, nil, { "Sheer rock, too steep.", "Snow and wind turn you back.", "A cliff edge." } },
    { "River", 2, false, "river", { "A ford, waist deep.", "A ferry and its keeper.", "A broken bridge." } },
    { "Marsh", 2, false, "marsh", { "Mud to the knee.", "Lights flicker over the water.", "Reeds taller than you." } },
    { "Ruins", 1, false, "ruins", { "Walls of a fallen keep.", "A circle of standing stones.", "A buried doorway." } },
    { "Village", 2, false, "village", { "Wary faces at the windows.", "A market day.", "Empty houses, doors open." } },
    { "Cave", 1, false, "cave", { "Cold air breathes out.", "Paintings on the walls.", "Something has been eating here." } },
    { "Tower", 1, false, "tower", { "A lit window, high up.", "A watchtower, abandoned.", "A wizard's, by the look of it." } },
    { "Road", 2, false, "road", { "A milestone, words worn away.", "Fresh cart tracks.", "A gallows at the crossroads." } },
    { "Chapel", 1, false, "chapel", { "A bell with no rope.", "A hermit tends the garden.", "Graves, some freshly dug." } },
}
Map.KINDS = #DUNGEON

local function tableOf(mode) return mode == 1 and WILDS or DUNGEON end

--- A kind, counted from 0: { name, weight, blocked, icon, details }.
function Map.kindOf(mode, kind)
    local t = tableOf(mode)
    return t[(kind >= 0 and kind < #t) and kind + 1 or 1]
end

-- xorshift32, as CrossDeck's; never zero.
local function roll(m)
    local s = m.rng
    s = bit.bxor(s, bit.lshift(s, 13))
    s = bit.bxor(s, bit.rshift(s, 17))
    s = bit.bxor(s, bit.lshift(s, 5))
    m.rng = s
    return s % 4294967296
end

local function inside(x, y) return x >= 0 and x < Map.COLS and y >= 0 and y < Map.ROWS end

-- Squares are kept row by row from 0: cell[y * COLS + x + 1] is 0 dark,
-- otherwise kind + 1; detail[] the same way picks its line.
local function at(x, y) return y * Map.COLS + x + 1 end

function Map.new(mode, seed)
    local m = { mode = mode or 0, cell = {}, detail = {}, x = math.floor(Map.COLS / 2), y = Map.ROWS - 1,
                rng = bit.tobit(seed or math.random(1, 2147483646)) }
    if m.rng == 0 then m.rng = 1 end
    for i = 1, Map.COLS * Map.ROWS do m.cell[i], m.detail[i] = 0, 0 end
    m.cell[at(m.x, m.y)] = 1 -- the start
    m.detail[at(m.x, m.y)] = roll(m) % Map.DETAILS
    return m
end

function Map.valid(m)
    return type(m) == "table" and (m.mode == 0 or m.mode == 1) and type(m.cell) == "table"
        and #m.cell == Map.COLS * Map.ROWS and type(m.detail) == "table" and #m.detail == Map.COLS * Map.ROWS
        and type(m.x) == "number" and type(m.y) == "number" and inside(m.x, m.y) and type(m.rng) == "number"
end

function Map.cellAt(m, x, y) return m.cell[at(x, y)] end
function Map.detailAt(m, x, y) return m.detail[at(x, y)] end
function Map.lit(m, x, y) return inside(x, y) and m.cell[at(x, y)] ~= 0 end
function Map.blocked(m, x, y) return Map.lit(m, x, y) and Map.kindOf(m.mode, m.cell[at(x, y)] - 1)[3] end

function Map.litCount(m)
    local n = 0
    for _, v in ipairs(m.cell) do if v ~= 0 then n = n + 1 end end
    return n
end

--- Whether a dark square could be lit from where you stand.
function Map.reachable(m, x, y)
    if not inside(x, y) or Map.lit(m, x, y) then return false end
    local dx, dy = x - m.x, y - m.y
    return (dx == 0 and (dy == 1 or dy == -1)) or (dy == 0 and (dx == 1 or dx == -1))
end

--- What a tap on (x, y) does: step onto a lit square, or light a dark one
-- next to where you stand (and step onto it unless it is blocked). Returns
-- nil, "stepped", "revealed" or "blocked".
function Map.tapAt(m, x, y)
    if not inside(x, y) then return nil end
    if Map.lit(m, x, y) then
        if Map.blocked(m, x, y) or (x == m.x and y == m.y) then return nil end
        m.x, m.y = x, y
        return "stepped"
    end
    if not Map.reachable(m, x, y) then return nil end
    local t = tableOf(m.mode)
    local total = 0
    for k = 2, #t do total = total + t[k][2] end
    local r = roll(m) % total
    local kind = 1
    while kind < #t do
        r = r - t[kind + 1][2]
        if r < 0 then break end
        kind = kind + 1
    end
    if kind >= #t then kind = 1 end
    m.cell[at(x, y)] = kind + 1
    m.detail[at(x, y)] = roll(m) % Map.DETAILS
    if t[kind + 1][3] then return "blocked" end
    m.x, m.y = x, y
    return "revealed"
end

return Map
