--[[--
An encounter, the Cairn way: an encounter is not a fight. Someone comes,
the Warden rolls their Reaction (2d6: hostile, wary, curious, kind,
helpful), and the party decides what to do. This is the rules side of the
encounter card (cairn/encounterscreen.lua shows it):

- WHO: in a dungeon's Monster room, that room's monster (one of the room's
  bestiary group, picked once and kept on the room); elsewhere in a dungeon,
  one of the dungeon's own denizens (the groups of its Monster rooms); in
  the wilds, a monster whose group fits the place the party is at.
- HOW MANY: one of a big monster (10 HP or more) or a detachment, else 1d4.
- REACTION: Cairn's 2d6 Reaction.
- What the party does: FIGHT (the foes join the run's Combat, whose START
  has each PC save on DEX to act in the first round), TALK (played out at
  the table: the journal keeps it), or AVOID: a PC of the player's choice
  saves on DEX; on a success the party slips away, on a failure the foes
  are on them and the fight starts.

The encounter waits on the run (run.encounter) until the party decides, so
the card can be shown again. Everything goes in the run's journal.

Cairn second edition by Yochai Gal, CC BY-SA 4.0. Who comes where, how
many, and AVOID's DEX save are the plugin's choices.
--]]--

local B = require("crossdeck/cairn/bestiary")
local C = require("crossdeck/cairn/character")
local Cb = require("crossdeck/cairn/combat")
local D = require("crossdeck/cairn/data")
local J = require("crossdeck/cairn/journal")
local O = require("crossdeck/cairn/oracle")

local function Dg() return require("crossdeck/cairn/dungeon") end
local function Run() return require("crossdeck/cairn/run") end

local E = {}

E.HOSTILE = "Hostile"

-- Which bestiary groups fit a region's point, by its type (the plugin's choice).
E.PLACE_GROUPS = {
    heart = { "Humanoid", "Fey", "Magical", "Mythical" },
    settlement = { "Humanoid", "Goblinoid", "Fey", "Shape Shifter" },
    waypoint = { "Humanoid", "Goblinoid", "Beast", "Avian" },
    curiosity = { "Magical", "Fey", "Incorporeal", "Extraplanar", "Unusual", "Construct", "Plant" },
    lair = { "Beast", "Behemoth", "Giant", "Lizard", "Insectoid", "Avian", "Hybrid", "Mythical" },
    dungeon = { "Undead", "Demon", "Construct", "Goblinoid", "Insectoid", "Unusual", "Incorporeal" },
    edge = { "Beast", "Giant", "Goblinoid", "Avian", "Humanoid" },
}

local function pick(rng, list) return list[rng(#list) + 1] end

local function group(name)
    for _, g in ipairs(B.groups()) do
        if g.name == name then return g end
    end
end

-- A monster from one of the named groups (those that exist), or any.
local function fromGroups(rng, names)
    local list = {}
    for _, n in ipairs(names or {}) do
        local g = group(n)
        if g then table.insert(list, g) end
    end
    if #list == 0 then return pick(rng, D.monsters) end
    return pick(rng, pick(rng, list).monsters)
end

--- A Monster room's monster: one of its group, picked once and kept on the room.
function E.roomMonster(r, rng)
    local g = Dg().monsterGroup(r)
    if not g then return nil end
    local m = r.monster and B.find(r.monster)
    if not m then
        m = pick(rng or O.defaultRng, g.monsters)
        r.monster = m.name
    end
    return m
end

--- Whether Monster room i of the dungeon the party is in was fought: marked
-- on the room, or still waiting on the fight (a guest's FIGHT does not
-- change the regions; the main writes it onto the room).
function E.cleared(run, r, i)
    if r.cleared then return true end
    local cl = type(run.combat) == "table" and run.combat.clears
    for _, c in ipairs(type(cl) == "table" and cl or {}) do
        if type(c) == "table" and c.at == run.at and c.inside == run.inside and c.room == i then return true end
    end
    return false
end

--- The main writes the fights' cleared rooms onto the rooms.
function E.settle(run)
    local cl = type(run.combat) == "table" and run.combat.clears
    if type(cl) ~= "table" or #cl == 0 then return end
    for _, c in ipairs(cl) do
        local g = type(c) == "table" and run.realm and run.realm[c.at]
        local p = g and g.points[c.inside]
        local r = p and p.dungeon and p.dungeon.rooms[c.room]
        if r then r.cleared = true end
    end
    run.combat.clears = {}
end

--- Who comes, where the party is now: a bestiary monster, and why it is that one.
function E.who(run, rng)
    rng = rng or O.defaultRng
    local d = Dg().current(run)
    if d then
        local r = d.rooms[d.at]
        if r.type == "monster" and not E.cleared(run, r, d.at) then
            local m = E.roomMonster(r, rng)
            if m then return m, "this room's " .. r.t:lower() end
        end
        -- The dungeon's own denizens: the groups of its Monster rooms.
        local names, seen = {}, {}
        for _, room in ipairs(d.rooms) do
            if room.type == "monster" and not seen[room.t] then
                seen[room.t] = true
                table.insert(names, room.t)
            end
        end
        if #names == 0 then names = E.PLACE_GROUPS.dungeon end
        return fromGroups(rng, names), "one of the dungeon's denizens"
    end
    local g = Run().region(run)
    local p = g and g.points[g.at]
    local fits = p and E.PLACE_GROUPS[p.type]
    if fits then
        return fromGroups(rng, fits), "from around " .. (p.name or "here")
    end
    return pick(rng, D.monsters), "from the bestiary"
end

--- How many come: one of a big monster (10 HP or more) or a detachment, else 1d4.
function E.count(m, rng)
    if m.hp >= 10 or m.detachment then return 1 end
    return (rng or O.defaultRng)(4) + 1
end

--- "A Goblin" or "3 × Goblin".
function E.label(enc)
    if enc.count == 1 then
        return (enc.foe:match("^[AEIOUaeiou]") and "An " or "A ") .. enc.foe
    end
    return enc.count .. " \u{00D7} " .. enc.foe
end

function E.isHostile(enc) return enc.reaction == E.HOSTILE end

--- The encounter's monster from the bestiary.
function E.monster(enc) return B.find(enc.foe) end

--[[--
An encounter begins: who comes (or `opts.monster`, a bestiary name), how
many, their Reaction. It waits on the run until the party decides; one
already waiting stays and is returned. Returns the encounter.
--]]--
function E.start(run, rng, opts)
    rng = rng or O.defaultRng
    opts = opts or {}
    -- One waiting stays, even when the oracle brings another.
    if run.encounter then return run.encounter end
    local m, why
    if opts.monster then
        m, why = B.find(opts.monster), opts.why or "from the oracle"
    end
    if not m then m, why = E.who(run, rng) end
    local n = E.count(m, rng)
    local r = O.reaction({ log = {} }, rng)
    local d = Dg().current(run)
    local enc = { foe = m.name, count = n, reaction = r.t, roll = r.m, why = why,
                  room = d and d.at or nil, inside = run.inside }
    run.encounter = enc
    J.add(string.format("An encounter: %s (%s). %s: %s.", E.label(enc), why, r.m, r.t:upper()), "event")
    return enc
end

E.MAX_COUNT = 20

function E.valid(enc)
    local ok = enc == nil or (type(enc) == "table" and type(enc.foe) == "string" and type(enc.count) == "number"
        and enc.count >= 1 and type(enc.reaction) == "string" and B.find(enc.foe) ~= nil)
    if ok and enc then enc.count = math.min(E.MAX_COUNT, math.floor(enc.count)) end
    return ok
end

-- The Monster room this encounter came from, if the party is still in it.
local function room(run, enc)
    local d = Dg().current(run)
    if d and enc.room and enc.inside == run.inside and d.at == enc.room then
        local r = d.rooms[enc.room]
        if r and r.monster == enc.foe then return r end
    end
end

--- FIGHT: the foes join the run's fight (as many as it has room for).
-- Returns a line and the foes added.
function E.fight(run, enc)
    enc = enc or run.encounter
    if not enc then return nil, "No encounter." end
    local m = E.monster(enc)
    if not m then return nil, "No such monster." end
    local cb = run.combat
    -- A fight that is over (no foe standing) ends first: the new one starts
    -- at round 0, with its DEX saves, counts and morale fresh.
    if #cb.foes > 0 and Cb.standing(cb) == 0 then Cb.finish(cb, run.party) end
    local added = {}
    local notes = table.concat(m.notes or {}, " ")
    if enc.count >= 4 and notes:find("four or more are a detachment", 1, true) then
        -- Bandits: four or more fight as one detachment, with their leader
        -- (chain mail, a long sword), whose WIL they use for morale.
        local det = {}
        for k, v in pairs(m) do det[k] = v end
        det.name, det.detachment = m.name .. "s (" .. enc.count .. ")", true
        -- One band: if its leader dies, the rest of it flees.
        det.band = m.name .. "#" .. (#cb.foes + 1)
        local f = Cb.addFoe(cb, det)
        if f then table.insert(added, f) end
        local lw = tonumber(notes:match("leader's WIL %((%d+)%)")) or m.wil
        f = Cb.addFoe(cb, { name = m.name .. " leader", leader = true, band = det.band, hp = m.hp, armor = 2, str = m.str, dex = m.dex, wil = lw,
                            attacks = { { name = "long sword", dice = { 10 } } } })
        if f then table.insert(added, f) end
    else
        for _ = 1, enc.count do
            local f = Cb.addFoe(cb, m)
            if f then table.insert(added, f) end
        end
    end
    local r = room(run, enc)
    if r then
        cb.clears = type(cb.clears) == "table" and cb.clears or {}
        table.insert(cb.clears, { at = run.at, inside = run.inside, room = enc.room })
    end
    run.encounter = nil
    local line = "The party fights " .. E.label(enc):gsub("^A", "a") .. "."
        .. ((#added < enc.count and not (added[1] and added[1].detachment)) and (" Only " .. #added .. " fit in the fight.") or "")
        .. " START in Combat: each PC saves on DEX to act in the first round."
    J.add(line, "combat")
    return line, added
end

--- TALK: played out at the table; the journal keeps it.
function E.talk(run, enc)
    enc = enc or run.encounter
    if not enc then return nil, "No encounter." end
    run.encounter = nil
    local line = string.format("The party talks with %s (%s).", E.label(enc):gsub("^A", "a"), enc.reaction:lower())
    J.add(line, "event")
    return line
end

--- AVOID: PC i saves on DEX. A success slips the party away; a failure
-- starts the fight. Returns whether they got away and a line.
function E.avoid(run, i, rng)
    local enc = run.encounter
    if not enc then return nil, "No encounter." end
    local ch = run.party[i]
    if not ch then return nil, "Pick a character." end
    if not C.alive(ch) or ch.down then return nil, ch.name .. " cannot lead anyone." end
    -- The save is rolled here, not on the sheet: any player may lead the
    -- party away, whoever's character it is.
    local r = (rng or O.defaultRng)(20) + 1
    local ok = r == 1 or (r ~= 20 and r <= ch.dex)
    if ok then
        run.encounter = nil
        local line = string.format("%s leads the party away from %s: DEX save %d against %d.", ch.name,
            E.label(enc):gsub("^A", "a"), r, ch.dex)
        J.add(line, "event")
        return true, line
    end
    local line = string.format("%s fails to slip away (DEX save %d against %d): ", ch.name, r, ch.dex)
    J.add(line .. "they are seen.", "event")
    local fight = E.fight(run, enc)
    return false, line .. fight
end

--- The card's text: the monster's stats and notes.
function E.statsText(enc)
    local m = E.monster(enc)
    if not m then return "" end
    return B.statLine(m)
end

return E
