--[[--
Cairn's Wilderness Actions, each taking the watch: Travel (on the Region
map), Explore, Supply and Make Camp. Each moves the Time tool on a watch,
with its wilderness event, and returns a line saying what happened.

Cairn second edition by Yochai Gal, CC BY-SA 4.0: Procedures.
--]]--

local C = require("crossdeck/cairn/character")
local O = require("crossdeck/cairn/oracle")
local R = require("crossdeck/cairn/region")
local T = require("crossdeck/cairn/time")

local A = {}

local function watch(cairn, rng)
    cairn.time.mode = "wilds"
    return T.nextWatch(cairn.time, rng)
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

--- Travel to point j of the region along a known path. Returns a line, or
-- nil and why not.
function A.travel(cairn, j, rng)
    local g = cairn.region
    local p = R.route(g, j)
    if not p then return nil, "No known path there." end
    local extra, fatigue, stopped = A.weatherToll(cairn.time.weather, p.terrain)
    if stopped then return nil, "Catastrophic weather: no one can travel today." end
    local _, w, lost = R.travel(g, j, rng)
    w = w + extra
    local events = {}
    for _ = 1, w do table.insert(events, watch(cairn, rng).name) end
    if fatigue then
        for _, ch in ipairs(cairn.party) do C.addFatigue(ch, 1) end
    end
    local why = {}
    if lost then table.insert(why, "lost on the way, a watch to find it again") end
    if extra > 0 then table.insert(why, (cairn.time.weather or ""):lower() .. " weather +" .. extra) end
    if fatigue then table.insert(why, "a Fatigue each") end
    return string.format("%d watch%s%s. Events: %s. Now %s.", w, w == 1 and "" or "es",
        #why > 0 and (" (" .. table.concat(why, "; ") .. ")") or "", table.concat(events, ", "), T.when(cairn.time):lower())
end

--- Explore: the party searches the area and finds a location or feature
-- (rolled on the terrain tables); on the Die of Fate's 4+ they also find the
-- hidden paths from here.
function A.explore(cairn, rng)
    rng = rng or O.defaultRng
    local _, terrain, landmark = O.terrain(rng)
    local line = "Found: " .. landmark:lower() .. " (" .. terrain:lower() .. ")."
    if cairn.region then
        local r, found = R.search(cairn.region, rng)
        line = line .. string.format(" Hidden paths, Die of Fate %d: %s.", r,
            found > 0 and (found .. " found") or (r >= 4 and "none here" or "none found"))
    end
    local e = watch(cairn, rng)
    return line .. " Event: " .. e.name .. "."
end

--- Supply: foraging, 1d4 rations and a die bigger for each more in the party.
function A.supply(cairn, rng)
    if #cairn.party == 0 then return nil, "No characters to forage." end
    local die, n, carried = C.supply(cairn.party, rng)
    local e = watch(cairn, rng)
    return string.format("Foraged 1d%d: %d ration%s%s. Event: %s.", die, n, n == 1 and "" or "s",
        carried < n and (", only " .. carried .. " carried") or "", e.name)
end

--- Make Camp: each eats a ration and rests (Fatigue gone), a watch passes.
function A.makeCamp(cairn, rng)
    if #cairn.party == 0 then return nil, "No characters to camp." end
    local lines = C.makeCamp(cairn.party)
    local e = watch(cairn, rng)
    return table.concat(lines, ". ") .. ". Event: " .. e.name .. "."
end

return A
