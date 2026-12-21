--[[--
Cairn's time: in the wilds, days of three watches (morning, afternoon,
night), the day's weather by season, and a wilderness event each watch; in
a dungeon, turns, with a dungeon event when one is called for.

Cairn second edition by Yochai Gal, CC BY-SA 4.0: Procedures.
--]]--

local D = require("crossdeck/cairn/data")
local function J() return require("crossdeck/cairn/journal") end

local T = {}

T.WATCHES = { "Morning", "Afternoon", "Night" }
T.SEASONS = { "spring", "summer", "fall", "winter" }
T.SEASON_NAMES = { "Spring", "Summer", "Fall", "Winter" }
T.LOG = 30

function T.new()
    return { mode = "wilds", day = 1, watch = 1, season = 1, weather = nil, extreme = false, turn = 0, log = {} }
end

function T.valid(t)
    return type(t) == "table" and (t.mode == "wilds" or t.mode == "dungeon") and type(t.day) == "number"
        and type(t.watch) == "number" and t.watch >= 1 and t.watch <= 3 and type(t.season) == "number"
        and t.season >= 1 and t.season <= 4 and type(t.turn) == "number" and type(t.log) == "table"
        and (t.weather == nil or type(t.weather) == "string")
end

local function d6(rng) return rng(6) + 1 end
local function defaultRng(n) return math.random(0, n - 1) end

function T.addLog(t, line)
    table.insert(t.log, line)
    while #t.log > T.LOG do table.remove(t.log, 1) end
end

--- "Day 3, afternoon".
function T.when(t)
    return "Day " .. t.day .. ", " .. T.WATCHES[t.watch]:lower()
end

--- Rolls the day's weather for the season; Extreme twice running is Catastrophic.
-- Rolling again the same day (the Time tool's ROLL) compares with the day
-- before, not with the roll it replaces. With `quiet`, nothing is written
-- to the journal (an oracle reading on a copy of the time).
function T.rollWeather(t, rng, quiet)
    rng = rng or defaultRng
    if t.weatherDay ~= t.day then
        t.prevExtreme = t.extreme or false
        t.weatherDay = t.day
    end
    local r = d6(rng)
    local w = D.weather[T.SEASONS[t.season]][r]
    if w == "Extreme" and t.prevExtreme then w = "Catastrophic" end
    t.extreme = (w == "Extreme" or w == "Catastrophic")
    t.weather = w
    if not quiet then J().add("Weather: " .. w .. ". " .. T.weatherEffect(w), "time") end
    return w, r
end

function T.weatherEffect(w)
    local e = w and D.weatherEffects[w]
    return e and e.effect or "", e and e.examples or ""
end

function T.rollEvent(kind, rng)
    rng = rng or defaultRng
    local list = kind == "dungeon" and D.dungeonEvents or D.wildsEvents
    local r = d6(rng)
    return list[r], r
end

--- The next watch: a new day after the night (with its weather), then a
-- wilderness event. Returns the event.
function T.nextWatch(t, rng)
    rng = rng or defaultRng
    t.watch = t.watch + 1
    if t.watch > #T.WATCHES then
        t.watch = 1
        t.day = t.day + 1
        T.rollWeather(t, rng)
    end
    local e, n = T.rollEvent("wilds", rng)
    T.addLog(t, T.when(t) .. ": " .. e.name)
    t.last = { name = e.name, t = e.t, m = T.when(t) .. ", wilderness event, d6: " .. n }
    J().add(e.name .. ": " .. e.t, "event")
    return e
end

--- The next dungeon turn; an event only when asked for.
function T.nextTurn(t)
    t.turn = t.turn + 1
end

function T.dungeonEvent(t, rng)
    rng = rng or defaultRng
    local e, n = T.rollEvent("dungeon", rng)
    T.addLog(t, "Turn " .. t.turn .. ": " .. e.name)
    t.last = { name = e.name, t = e.t, m = "Turn " .. t.turn .. ", dungeon event, d6: " .. n }
    J().add("Dungeon event, " .. e.name .. ": " .. e.t, "event")
    return e
end

return T
