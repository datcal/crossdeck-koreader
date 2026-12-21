--[[--
Cairn's Wilderness Actions, each taking the watch: Travel (on the Region
map), Explore, Supply and Make Camp. Each moves the Time tool on a watch,
with its wilderness event, writes to the run's journal, and returns a line
saying what happened. They take the run in play (state.cairn).

Cairn second edition by Yochai Gal, CC BY-SA 4.0: Procedures.
--]]--

local C = require("crossdeck/cairn/character")
local J = require("crossdeck/cairn/journal")
local O = require("crossdeck/cairn/oracle")
local R = require("crossdeck/cairn/region")
local Run = require("crossdeck/cairn/run")
local T = require("crossdeck/cairn/time")

local A = {}

-- Deprived, and why ("hunger", "no sleep"); the day it began is kept, so a
-- day later it costs a Fatigue each day (Deprivation & Fatigue).
function A.deprive(run, ch, why, day)
    if not ch.deprived or type(ch.deprivedDay) ~= "number" then ch.deprivedDay = day or run.time.day end
    ch.deprived = true
    ch.deprivedWhy = why
end

-- A new day began, after day `ended`: those who did not Make Camp that day
-- add a Fatigue and are deprived of sleep (Sleep); anyone deprived for more
-- than a day adds a Fatigue (Deprivation & Fatigue). Returns the lines.
local function newDay(run, ended)
    local lines = {}
    local camped = run.time.campDay == ended
    for _, ch in ipairs(run.party) do
        if C.alive(ch) then
            local why = {}
            if ch.deprived and type(ch.deprivedDay) == "number" and ch.deprivedDay < ended then
                table.insert(why, "deprived for more than a day")
            end
            if not camped then
                table.insert(why, "no camp, no sleep")
                A.deprive(run, ch, "no sleep", ended)
            end
            local first
            for _ = 1, #why do first = first or C.tire(ch) end
            if first then
                table.insert(lines, first .. (#why > 1 and (" and another") or "") .. " (" .. table.concat(why, "; ") .. ")")
            end
        end
    end
    -- Hirelings are paid by the day (Marketplace: Hirelings, per day).
    for _, l in ipairs(C.payWages(run.party)) do table.insert(lines, l) end
    if #lines > 0 then J.add("A new day: " .. table.concat(lines, ". ") .. ".", "time") end
    return lines
end

-- A watch passes with its event; an Encounter brings the encounter card
-- (it waits on the run as run.encounter). The night watch spent on anything
-- but Make Camp rolls two events (Night). Returns { name } for what came.
local function watch(run, rng, camp)
    local t = run.time
    t.mode = "wilds"
    if not t.weather then T.rollWeather(t, rng) end
    local night = t.watch == #T.WATCHES and not camp
    local day = t.day
    local e = T.nextWatch(t, rng)
    local names = { e.name }
    local enc = e.name == "Encounter"
    if night then
        local e2 = T.rollEvent("wilds", rng)
        T.addLog(t, "Night, a second event: " .. e2.name)
        J.add("Night, a second event, " .. e2.name .. ": " .. e2.t, "event")
        t.last = { name = e.name .. " / " .. e2.name, t = e.t .. " Then: " .. e2.t,
                   m = (t.last and t.last.m or "") .. " (night: two events)" }
        table.insert(names, e2.name)
        enc = enc or e2.name == "Encounter"
    end
    if enc and not run.encounter then require("crossdeck/cairn/encounter").start(run, rng) end
    if t.day > day then newDay(run, day) end
    return { name = table.concat(names, " + ") }
end

-- Why a wilderness action cannot be taken now, or nil.
local function busy(run)
    if run.inside then return "Inside a dungeon: leave it first." end
    if run.encounter then return "Deal with the encounter first: fight, talk or avoid." end
end

--- The Time tool's NEXT WATCH: a watch passes, with its event.
function A.nextWatch(run, rng)
    local why = busy(run)
    if why then return nil, why end
    return watch(run, rng or O.defaultRng)
end

-- Whether anyone travels sleep-deprived: the terrain is a step harder.
local function sleepy(run)
    for _, ch in ipairs(run.party) do
        if C.alive(ch) and ch.deprived and ch.deprivedWhy == "no sleep" then return true end
    end
    return false
end

--- Weather's toll on a journey (Weather Difficulty): extra watches, Fatigue
-- for each, and whether travel is impossible. Unpleasant and Inclement cost
-- a Fatigue or a watch: the party's choice, `pay` ("fatigue", else the
-- watch). Inclement and Extreme make the terrain a step harder.
-- A sleep-deprived party (`tired`) also finds the terrain a step harder.
function A.weatherToll(w, terrain, tired, pay)
    if w == "Catastrophic" then return 0, false, true end
    local extra, fatigue = 0, false
    if w == "Unpleasant" or w == "Inclement" then
        if pay == "fatigue" then fatigue = true else extra = 1 end
    end
    if w == "Extreme" then extra, fatigue = 1, true end
    local steps = ((w == "Inclement" or w == "Extreme") and 1 or 0) + (tired and 1 or 0)
    if terrain then extra = extra + math.max(0, math.min(3, terrain + steps) - math.max(1, terrain)) end
    return extra, fatigue, false
end

--- A new region: the first of the run's realm.
function A.newRegion(run, rng)
    local g = R.new(rng)
    run.realm = { g }
    run.at = 1
    run.inside = nil
    J.add("A new region: " .. g.info.name .. ". The party starts at " .. g.points[1].name .. ".", "travel")
    return g
end

-- Through a way out: into the region beyond, drawn the first time.
local function cross(run, rng)
    local g = Run.region(run)
    local p = g.points[g.at]
    if not p.to then
        local ng, entry = R.new(rng, R.OPPOSITE[p.side])
        table.insert(run.realm, ng)
        ng.points[entry].to = { region = run.at, point = g.at }
        p.to = { region = #run.realm, point = entry }
        ng.points[entry].name = "The way back to " .. g.info.name
        p.name = "The way to " .. ng.info.name
        J.add("Beyond the border: " .. ng.info.name .. ", a new region.", "travel")
    end
    run.at = p.to.region
    local ng = Run.region(run)
    ng.at = p.to.point
    ng.points[ng.at].visited = true
    return ng
end

--- Travel to point j of the region along a known path. Returns a line, or
-- nil and why not. A way out takes the party into the region beyond.
-- `pay`: "fatigue" to pay Unpleasant or Inclement weather in Fatigue, not a watch.
function A.travel(run, j, rng, pay)
    rng = rng or O.defaultRng
    local why0 = busy(run)
    if why0 then return nil, why0 end
    local g = Run.region(run)
    local p = R.route(g, j)
    if not p then return nil, "No known path there." end
    if not run.time.weather then T.rollWeather(run.time, rng) end
    local weather = run.time.weather
    local extra, fatigue, stopped = A.weatherToll(weather, p.terrain, sleepy(run), pay)
    if stopped then return nil, "Catastrophic weather: no one can travel today." end
    local _, w, lost = R.travel(g, j, rng)
    w = w + extra
    local why = {}
    if lost then table.insert(why, "lost on the way, a watch to find it again") end
    if extra > 0 then table.insert(why, weather:lower() .. " weather or terrain +" .. extra) end
    local function tireAll()
        for _, ch in ipairs(run.party) do C.tire(ch) end
    end
    if fatigue then tireAll() table.insert(why, "a Fatigue each") end
    -- Watch by watch: a new day on the road brings its weather, and its toll
    -- on the rest of the way (Travel Duration: changes along the route).
    local events, i, counted = {}, 0, extra
    while i < w and i < 40 do
        local day = run.time.day
        table.insert(events, watch(run, rng).name)
        i = i + 1
        if run.time.day > day and i < w then
            local nw = run.time.weather
            local e2, f2, stop2 = A.weatherToll(nw, p.terrain, sleepy(run), pay)
            if stop2 then
                w = w + 3
                table.insert(why, "day " .. run.time.day .. " catastrophic: a day sheltering")
            elseif e2 > counted then
                w = w + (e2 - counted)
                table.insert(why, "day " .. run.time.day .. " " .. nw:lower() .. " +" .. (e2 - counted))
                counted = e2
            end
            if f2 and not stop2 then tireAll() table.insert(why, "a Fatigue each on day " .. run.time.day) end
        end
    end
    local dest = g.points[j]
    local line = string.format("To %s: %d watch%s%s.", dest.name, w, w == 1 and "" or "es",
        #why > 0 and (" (" .. table.concat(why, "; ") .. ")") or "")
    J.add(line, "travel")
    if dest.type == "edge" then
        local ng = cross(run, rng)
        line = line .. " Into " .. ng.info.name .. "."
    end
    return line .. " Events: " .. table.concat(events, ", ") .. ". Now " .. T.when(run.time):lower() .. "."
end

--- Explore: the party finds a location or feature (rolled on the terrain
-- tables). On the Die of Fate's 4 or more they also find the hidden paths
-- from here and a new point of interest nearby; when the region is full or
-- they stand at its edge, a way out into the next region instead.
function A.explore(run, rng)
    rng = rng or O.defaultRng
    local why = busy(run)
    if why then return nil, why end
    local _, terrain, landmark = O.terrain(rng)
    local line = "Found: " .. landmark:lower() .. " (" .. terrain:lower() .. ")."
    local g = Run.region(run)
    if g then
        local r = rng(6) + 1
        local found = {}
        if r >= 4 then
            local hidden = R.reveal(g)
            if hidden > 0 then table.insert(found, hidden .. " hidden path" .. (hidden == 1 and "" or "s")) end
            local _, edgeDist = R.nearestSide(g.points[g.at])
            local new = (edgeDist > 0.14 or R.count(g) < 6) and R.grow(g, rng) or nil
            if new then
                table.insert(found, "a new place nearby (" .. g.points[new].kind:lower() .. ")")
            else
                local e = R.edge(g, rng)
                if e then table.insert(found, "a way out of the region, " .. g.points[e].side) end
            end
        end
        line = line .. string.format(" Die of Fate %d: %s.", r, #found > 0 and table.concat(found, ", ") or "nothing more")
    end
    J.add(line, "travel")
    local e = watch(run, rng)
    return line .. " Event: " .. e.name .. "."
end

--- Supply: foraging, 1d4 rations and a die bigger for each more in the party.
function A.supply(run, rng)
    rng = rng or O.defaultRng
    local why = busy(run)
    if why then return nil, why end
    if #run.party == 0 then return nil, "No characters to forage." end
    local die, n, carried = C.supply(run.party, rng)
    local line = string.format("Foraged 1d%d: %d ration%s%s.", die, n, n == 1 and "" or "s",
        carried < n and (", only " .. carried .. " carried") or "")
    J.add(line, "travel")
    local e = watch(run, rng)
    return line .. " Event: " .. e.name .. "."
end

--- Whether the party stands at a settlement, where the Marketplace is.
function A.atSettlement(run)
    local g = Run.region(run)
    local p = g and g.points[g.at]
    return p ~= nil and (p.type == "settlement" or p.base == "settlement")
end

--- Supply in a settlement: "spending gold and a full watch to resupply".
-- The watch passes here; what each buys is chosen on the Marketplace.
function A.resupply(run, rng)
    rng = rng or O.defaultRng
    local why = busy(run)
    if why then return nil, why end
    if not A.atSettlement(run) then return nil, "There is no market here: find a settlement." end
    local g = Run.region(run)
    local line = "A watch at the market of " .. g.points[g.at].name .. "."
    J.add(line, "travel")
    local e = watch(run, rng)
    return line .. " Event: " .. e.name .. "."
end

--- Make Camp: each eats a ration and rests (Fatigue gone), a watch passes.
function A.makeCamp(run, rng)
    rng = rng or O.defaultRng
    local why = busy(run)
    if why then return nil, why end
    if #run.party == 0 then return nil, "No characters to camp." end
    local lines = C.makeCamp(run.party)
    for _, ch in ipairs(run.party) do
        if ch.deprived then A.deprive(run, ch, "hunger") end
    end
    run.time.campDay = run.time.day
    local line = "Camp: " .. table.concat(lines, ". ") .. "."
    J.add(line, "travel")
    local e = watch(run, rng, true)
    return line .. " Event: " .. e.name .. "."
end

return A
