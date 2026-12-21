--[[--
Runs: each is one Cairn game, saved on its own, so you can stop one and
play another. A run holds its party, its realm (the regions walked so far,
and the dungeons in them), its time, its fight, its oracle readings and its
journal. The list keeps several; one is in play.
--]]--

local C = require("crossdeck/cairn/character")
local Cb = require("crossdeck/cairn/combat")
local J = require("crossdeck/cairn/journal")
local O = require("crossdeck/cairn/oracle")
local T = require("crossdeck/cairn/time")

local Run = {}

Run.MAX = 12

local function R() return require("crossdeck/cairn/region") end

function Run.new(name)
    return {
        name = name or "First run",
        party = {}, current = 0,
        oracle = O.new(), time = T.new(), combat = Cb.new(),
        realm = {}, at = 0, -- the regions, and which one the party is in
        journal = {},
    }
end

--- A run as saved, each part checked and repaired.
function Run.load(v)
    if type(v) ~= "table" then v = Run.new() end
    if type(v.name) ~= "string" or v.name == "" then v.name = "Run" end
    if type(v.party) ~= "table" then v.party = {} end
    local party = {}
    for _, ch in ipairs(v.party) do
        if C.repair(ch) and #party < C.PARTY then table.insert(party, ch) end
    end
    v.party = party
    if type(v.current) ~= "number" or v.current < 1 or v.current > #party then v.current = #party > 0 and 1 or 0 end
    if not O.valid(v.oracle) then v.oracle = O.new() end
    if not T.valid(v.time) then v.time = T.new() end
    if not Cb.valid(v.combat) then v.combat = Cb.new() end
    if not J.valid(v.journal) then v.journal = {} end
    if not require("crossdeck/cairn/encounter").valid(v.encounter) then v.encounter = nil end
    -- Shared with other Kindles (cairn/sync.lua): as the main, or joined.
    local sh = v.shared
    if type(sh) ~= "table" or (sh.role ~= "host" and sh.role ~= "guest") or type(sh.runId) ~= "string"
        or type(sh.pin) ~= "string" then
        v.shared = nil
    elseif type(sh.seats) ~= "table" then
        sh.seats = {}
    end
    -- Before runs, a single region was kept as `region`.
    if v.region ~= nil then
        v.realm = { v.region }
        v.at = 1
        v.region = nil
    end
    if type(v.realm) ~= "table" then v.realm = {} end
    -- A region dropped as broken moves those after it up: the ways between
    -- regions and the party's place follow them.
    local realm, moved = {}, {}
    for i, g in ipairs(v.realm) do
        if R().valid(g) then
            table.insert(realm, R().upgrade(g))
            moved[i] = #realm
        end
    end
    for _, g in ipairs(realm) do
        for _, p in ipairs(g.points) do
            local to = p.to
            if to ~= nil then
                local r = type(to) == "table" and type(to.region) == "number" and moved[to.region]
                if r and type(to.point) == "number" and realm[r].points[to.point] then
                    to.region = r
                else
                    p.to = nil
                end
            end
        end
    end
    if type(v.at) == "number" then v.at = moved[v.at] end
    v.realm = realm
    -- Regions from before 0.6.1 get a way out on every side (a joined
    -- Kindle leaves that to the main, whose regions it follows).
    if not (v.shared and v.shared.role == "guest") then
        for _, g in ipairs(realm) do R().ensureEdges(g) end
    end
    if type(v.at) ~= "number" or not realm[v.at] then v.at = #realm > 0 and 1 or 0 end
    if v.inside ~= nil and not require("crossdeck/cairn/dungeon").validInside(v) then v.inside = nil end
    return v
end

--- The region the party is in, or nil.
function Run.region(run) return run.realm[run.at] end

--- The list of runs, as saved; `old` is what an older CrossDeck kept, a
-- single game, which becomes the first run.
function Run.loadList(v, old)
    if type(v) ~= "table" or type(v.list) ~= "table" then
        v = { list = {}, active = 1 }
        if type(old) == "table" then
            local r = Run.load(old)
            r.name = "First run"
            table.insert(v.list, r)
        end
    end
    local list = {}
    for _, r in ipairs(v.list) do
        if #list < Run.MAX then table.insert(list, Run.load(r)) end
    end
    if #list == 0 then table.insert(list, Run.new()) end
    v.list = list
    if type(v.active) ~= "number" or not list[v.active] then v.active = 1 end
    return v
end

--- One line about a run: "Nuja, Leder · day 4 · Ashen Vale".
function Run.summary(run)
    local names = {}
    for _, ch in ipairs(run.party) do table.insert(names, ch.name) end
    local parts = { #names > 0 and table.concat(names, ", ") or "No party yet", "day " .. run.time.day }
    local g = Run.region(run)
    if g and g.info then table.insert(parts, g.info.name) end
    return table.concat(parts, " \u{00B7} ")
end

return Run
