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

-- A watch passes with its event; an Encounter brings the encounter card
-- (it waits on the run as run.encounter).
local function watch(run, rng)
    run.time.mode = "wilds"
    local e = T.nextWatch(run.time, rng)
    if e.name == "Encounter" then require("crossdeck/cairn/encounter").start(run, rng) end
    return e
end

--- The Time tool's NEXT WATCH: a watch passes, with its event.
function A.nextWatch(run, rng)
    return watch(run, rng or O.defaultRng)
end

--- Weather's toll on a journey (Weather Difficulty): extra watches, Fatigue
-- for each, and whether travel is impossible. Unpleasant and Inclement cost
-- a watch (Cairn offers a Fatigue instead; the watch is taken here), and
-- Inclement and Extreme make the terrain a step harder.
function A.weatherToll(w, terrain)
    if w == "Catastrophic" then return 0, false, true end
    local extra, fatigue = 0, false
    if w == "Unpleasant" or w == "Inclement" then extra = 1 end
    if w == "Extreme" then extra, fatigue = 1, true end
    if (w == "Inclement" or w == "Extreme") and terrain and terrain < 3 then extra = extra + 1 end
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
function A.travel(run, j, rng)
    local g = Run.region(run)
    local p = R.route(g, j)
    if not p then return nil, "No known path there." end
    local extra, fatigue, stopped = A.weatherToll(run.time.weather, p.terrain)
    if stopped then return nil, "Catastrophic weather: no one can travel today." end
    local _, w, lost = R.travel(g, j, rng)
    w = w + extra
    local events = {}
    for _ = 1, w do table.insert(events, watch(run, rng).name) end
    if fatigue then
        for _, ch in ipairs(run.party) do C.addFatigue(ch, 1) end
    end
    local why = {}
    if lost then table.insert(why, "lost on the way, a watch to find it again") end
    if extra > 0 then table.insert(why, (run.time.weather or ""):lower() .. " weather +" .. extra) end
    if fatigue then table.insert(why, "a Fatigue each") end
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
    if #run.party == 0 then return nil, "No characters to forage." end
    local die, n, carried = C.supply(run.party, rng)
    local line = string.format("Foraged 1d%d: %d ration%s%s.", die, n, n == 1 and "" or "s",
        carried < n and (", only " .. carried .. " carried") or "")
    J.add(line, "travel")
    local e = watch(run, rng)
    return line .. " Event: " .. e.name .. "."
end

--- Make Camp: each eats a ration and rests (Fatigue gone), a watch passes.
function A.makeCamp(run, rng)
    if #run.party == 0 then return nil, "No characters to camp." end
    local lines = C.makeCamp(run.party)
    local line = "Camp: " .. table.concat(lines, ". ") .. "."
    J.add(line, "travel")
    local e = watch(run, rng)
    return line .. " Event: " .. e.name .. "."
end

return A
