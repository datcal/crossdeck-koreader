--[[--
Clocks and progress tracks: up to four, each named from a short list.

A clock (Blades in the Dark) is a circle of 4, 6 or 8 slices; when the last
fills, its event happens. A track (Ironsworn, CC BY 4.0) is ten boxes of four
ticks; each MARK adds what its rank gives (troublesome a box and a half ...
epic one tick), and a progress roll sets the filled boxes against two d10.
Ported from CrossDeck's TabletopCore.
--]]--

local Clocks = {}

Clocks.MAX = 4
Clocks.TICKS = 40
Clocks.CLOCK_NAMES = { "DANGER", "ALARM", "PURSUIT", "RITUAL", "DEADLINE", "RIVAL",
                       "STORM", "PROJECT", "SIEGE", "PLAGUE", "ESCAPE", "SECRET" }
Clocks.TRACK_NAMES = { "VOW", "JOURNEY", "FIGHT", "BOND", "QUEST", "DISCOVERY", "EXPEDITION", "DEBT" }
Clocks.RANKS = { "TROUBLESOME", "DANGEROUS", "FORMIDABLE", "EXTREME", "EPIC" } -- 0..4
Clocks.RANK_TICKS = { 12, 8, 4, 2, 1 }

-- A tracker: { kind = "clock" or "track", size = slices (4, 6, 8) or rank
-- (0..4), filled = slices or ticks of 40, name = 0-based index into its
-- list, result = nil or "miss", "weak", "strong", dice = { d10, d10 } }.

function Clocks.new() return {} end

function Clocks.valid(list)
    if type(list) ~= "table" or #list > Clocks.MAX then return false end
    for _, k in ipairs(list) do
        if type(k) ~= "table" or (k.kind ~= "clock" and k.kind ~= "track") or type(k.size) ~= "number"
            or type(k.filled) ~= "number" or type(k.name) ~= "number" then
            return false
        end
    end
    return true
end

local function names(kind) return kind == "clock" and Clocks.CLOCK_NAMES or Clocks.TRACK_NAMES end

function Clocks.name(k)
    local list = names(k.kind)
    return list[k.name + 1] or list[1]
end

function Clocks.add(list, kind)
    if #list >= Clocks.MAX then return false end
    local k = { kind = kind, size = kind == "clock" and 4 or 1, filled = 0, name = 0 }
    -- A name not already on screen, if there is one.
    for c = 0, #names(kind) - 1 do
        local used = false
        for _, o in ipairs(list) do used = used or (o.kind == kind and o.name == c) end
        if not used then
            k.name = c
            break
        end
    end
    table.insert(list, k)
    return true
end

function Clocks.remove(list, i) table.remove(list, i) end

function Clocks.isFull(k) return k.filled >= (k.kind == "clock" and k.size or Clocks.TICKS) end

--- A slice or a MARK, either way.
function Clocks.tick(k, dir)
    local max = k.kind == "clock" and k.size or Clocks.TICKS
    local step = k.kind == "clock" and 1 or Clocks.RANK_TICKS[k.size + 1]
    local v = math.max(0, math.min(max, k.filled + (dir > 0 and step or -step)))
    if v == k.filled then return false end
    k.filled = v
    k.result = nil
    return true
end

--- 4, 6, 8 slices; or the next rank.
function Clocks.cycleSize(k)
    if k.kind == "clock" then
        k.size = k.size == 4 and 6 or k.size == 6 and 8 or 4
        if k.filled > k.size then k.filled = k.size end
    else
        k.size = (k.size + 1) % #Clocks.RANKS
    end
end

function Clocks.cycleName(k) k.name = (k.name + 1) % #names(k.kind) end

--- Ironsworn's progress move: the filled boxes against two challenge dice.
function Clocks.progressRoll(k, rng)
    if k.kind ~= "track" then return end
    rng = rng or function(n) return math.random(0, n - 1) end
    k.dice = { rng(10) + 1, rng(10) + 1 }
    local score = math.floor(k.filled / 4)
    local beat = (score > k.dice[1] and 1 or 0) + (score > k.dice[2] and 1 or 0)
    k.result = beat == 2 and "strong" or beat == 1 and "weak" or "miss"
end

--- What a tracker says under its picture: how far along, or the roll.
function Clocks.status(k)
    if k.kind == "clock" then
        if Clocks.isFull(k) then return "FULL: IT HAPPENS" end
        return k.filled .. " OF " .. k.size
    end
    if k.result then
        local r = k.result == "strong" and "STRONG HIT" or k.result == "weak" and "WEAK HIT" or "MISS"
        return string.format("%s: %d vs %d, %d", r, math.floor(k.filled / 4), k.dice[1], k.dice[2])
    end
    local ticks = k.filled % 4
    return string.format("%d BOXES, %d TICK%s", math.floor(k.filled / 4), ticks, ticks == 1 and "" or "S")
end

function Clocks.sizeLabel(k)
    if k.kind == "clock" then return "SIZE " .. k.size end
    return Clocks.RANKS[k.size + 1]
end

return Clocks
