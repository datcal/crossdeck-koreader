--[[--
The Cairn oracle: Cairn second edition's own random tables in one place,
for playing without a Warden. The Die of Fate (1d6, 4+ generally favours
the PCs) is its yes or no; Reactions, dungeon and wilderness events and the
seasonal weather come from the Player's Guide; everything else from the
Warden's Guide: NPCs, the bestiary and monster making, dungeon, forest and
setting seeds, factions, names, relics and spellbooks. Nothing here is
invented: a table whose columns are rolled one by one ("roll 1d20 for each
column and combine the results") is rolled that way, and die drop tables
lead to the table they name, as the Warden's Guide does.

Each reading is kept as text in a log.

Cairn second edition by Yochai Gal, CC BY-SA 4.0.
--]]--

local B = require("crossdeck/cairn/bestiary")
local D = require("crossdeck/cairn/data")
local T = require("crossdeck/cairn/time")

local O = {}

O.LOG = 50

function O.defaultRng(n) return math.random(0, n - 1) end

local function pick(rng, list) return list[rng(#list) + 1] end

local byTitle = {}
for _, t in ipairs(D.tables) do byTitle[t.group .. "/" .. t.title] = t end
local function tbl(group, title) return assert(byTitle[group .. "/" .. title], title) end

--- Rolls each column of a table on its own: { values }, and the line
-- "Original Use: Prison. Built By: A Lich." (when `labels`).
local function rollColumns(rng, t)
    local values, parts = {}, {}
    for c, name in ipairs(t.cols) do
        local v = t.rows[rng(#t.rows) + 1][c]
        values[c] = v
        table.insert(parts, name .. ": " .. v:gsub("[%.!]$", ""))
    end
    return values, table.concat(parts, ". ") .. "."
end

-- "(The) [Noun] [POI]": "the" half the time.
local function fill(rng, formula, words)
    local s = formula
    s = s:gsub("%(The%) ", function() return rng(2) == 0 and "The " or "" end)
    s = s:gsub("of %(the%)", function() return rng(2) == 0 and "of the" or "of" end)
    s = s:gsub("%[(%a+)%]", function(w)
        if w == "Noun" then return pick(rng, D.naming.nouns) end
        if w == "Adjective" then return pick(rng, D.naming.adjectives) end
        return words[w] or w
    end)
    return s
end

--- A place name after the Naming Procedures, for a kind of place ("Inn").
function O.placeName(rng, poi)
    return fill(rng, pick(rng, D.naming.formula), { POI = poi })
end

-- The POI Die Drop Table: 1 waypoint or settlement, 2-3 curiosity, 4 lair, 5-6 dungeon.
local DROP = { "settlement", "curiosity", "curiosity", "lair", "dungeon", "dungeon" }
O.PLACE_NAMES = { settlement = "Settlement", waypoint = "Waypoint", curiosity = "Curiosity",
                  lair = "Lair", dungeon = "Dungeon", heart = "Heart" }

--- A point of interest: its type, kind, feature and name.
function O.place(rng, kind)
    if not kind then
        kind = DROP[rng(6) + 1]
        if kind == "settlement" and rng(2) == 0 then kind = "waypoint" end
    end
    local t = D.places[kind]
    local k, f = pick(rng, t.kind), pick(rng, t.feature)
    return { type = kind, kind = k, feature = f, name = O.placeName(rng, k) }
end

--- Terrain by the Terrain Die Drop Table: difficulty, terrain, landmark.
function O.terrain(rng)
    local diff = tbl("region", "Terrain Die Drop Table").rows[rng(6) + 1][1]
    local v = rollColumns(rng, tbl("region", diff))
    return diff, v[1], v[2]
end

-- A table rolled column by column, as a reading.
local function plain(group, title, label)
    return function(rng)
        local t = tbl(group, title)
        local v, line = rollColumns(rng, t)
        return { t = v[1], b = #t.cols > 1 and line or "", m = label or title }
    end
end

-- A die drop table that names the table to roll on next.
local function drop(group, title, label)
    return function(rng)
        local d = tbl(group, title)
        local n = rng(#d.rows) + 1
        local room = d.rows[n][1]
        local v, line = rollColumns(rng, tbl(group, room))
        return { t = room .. ": " .. v[1], b = line, m = label .. ", d6: " .. n }
    end
end

local function monsterReading(m, how)
    return { t = m.name, b = B.text(m), m = how }
end

-- The tables, by the category key that opens them: { id, label, roll(rng, time) }.
O.CATEGORIES = {
    { key = "EVENTS", tables = {
        { "dungeon_event", "Dungeon event", function(rng)
            local e, n = T.rollEvent("dungeon", rng)
            return { t = e.name, b = e.t, m = "Dungeon event, d6: " .. n }
        end },
        { "wilds_event", "Wilderness event", function(rng)
            local e, n = T.rollEvent("wilds", rng)
            return { t = e.name, b = e.t, m = "Wilderness event, d6: " .. n }
        end },
    } },
    { key = "WEATHER", tables = {
        { "weather", "Today's weather (the season's)", function(rng, time)
            -- A reading, on a copy: the run's weather stays as it is.
            local t = T.new()
            if time then
                t.season, t.day, t.extreme = time.season, time.day, time.extreme
                t.weatherDay, t.prevExtreme = time.weatherDay, time.prevExtreme
            end
            local w, n = T.rollWeather(t, rng, true)
            local effect, examples = T.weatherEffect(w)
            return { t = w, b = effect .. (examples ~= "" and (" (" .. examples .. ")") or ""),
                     m = T.SEASON_NAMES[t.season] .. " weather, d6: " .. n }
        end },
        { "unusual_weather", "Unusual weather", plain("region", "Unusual Weather") },
    } },
    { key = "NPC", tables = {
        { "npc", "NPC", function(rng)
            local n = D.npc
            return { t = pick(rng, n.names),
                b = string.format("Background: %s. Quirk: %s. Goal: %s. Virtue: %s. Vice: %s.", pick(rng, n.background),
                    pick(rng, n.quirks), pick(rng, n.goals), pick(rng, n.virtues), pick(rng, n.vices)),
                m = "NPC" }
        end },
    } },
    { key = "MONSTER", tables = {
        { "monster", "A monster from the bestiary", function(rng)
            return monsterReading(pick(rng, D.monsters), "Bestiary")
        end },
        { "monster_group", "A monster group, then one of it", function(rng)
            local g = pick(rng, B.groups())
            return monsterReading(pick(rng, g.monsters), "Bestiary: " .. g.name)
        end },
        { "monster_new", "Make a monster", function(rng)
            local parts = {}
            local first
            for _, title in ipairs({ "Monster Appearance", "Monster Traits", "Monster Attacks", "Monster Abilities" }) do
                local v, line = rollColumns(rng, tbl("monster", title))
                first = first or v
                table.insert(parts, line)
            end
            return { t = first[1] .. ", " .. first[2]:lower(), b = table.concat(parts, " "), m = "Creating Monsters" }
        end },
    } },
    { key = "DUNGEON", tables = {
        { "dungeon_room", "A room (die drop)", drop("dungeon", "Dungeon Die Drop Table", "Dungeon room") },
        { "dungeon_seed", "A whole dungeon seed", function(rng)
            local parts, first = {}, nil
            for _, title in ipairs({ "Purpose", "Construction", "Ruination", "Traits", "Agendas" }) do
                local v, line = rollColumns(rng, tbl("dungeon", title))
                first = first or v
                table.insert(parts, line)
            end
            return { t = first[1], b = table.concat(parts, " "), m = "Dungeon seed" }
        end },
        { "dungeon_place", "A dungeon (place)", function(rng)
            local p = O.place(rng, "dungeon")
            return { t = p.name, b = "Dungeon: " .. p.kind .. ". Feature: " .. p.feature .. ".", m = "Setting seeds" }
        end },
        { "dungeon_monster", "Monster room", plain("dungeon", "Monster", "Dungeon monster") },
        { "dungeon_lore", "Lore room", plain("dungeon", "Lore", "Dungeon lore") },
        { "dungeon_special", "Special room", plain("dungeon", "Special", "Dungeon special") },
        { "dungeon_trap", "Trap", plain("dungeon", "Trap", "Dungeon trap") },
    } },
    { key = "FOREST", tables = {
        { "forest_poi", "A place in the forest (die drop)", drop("forest", "Forest Die Drop Table", "Forest") },
        { "forest_seed", "A whole forest", function(rng)
            local parts = {}
            local name = tbl("names", "Forest Names")
            local title = name.rows[rng(100) + 1][1] .. " " .. name.rows[rng(100) + 1][2]
            for _, t in ipairs({ "Forest Description", "Traits", "Forest Agenda" }) do
                table.insert(parts, select(2, rollColumns(rng, tbl("forest", t))))
            end
            return { t = title, b = table.concat(parts, " "), m = "Forest seed" }
        end },
        { "forest_trail", "Trail", plain("forest", "Trail Types", "Forest trail") },
        { "forest_name", "Forest name", function(rng)
            local name = tbl("names", "Forest Names")
            return { t = name.rows[rng(100) + 1][1] .. " " .. name.rows[rng(100) + 1][2], b = "", m = "Forest name" }
        end },
    } },
    { key = "REGION", tables = {
        { "place", "A point of interest", function(rng)
            local p = O.place(rng)
            return { t = p.name, b = O.PLACE_NAMES[p.type] .. ": " .. p.kind .. ". Feature: " .. p.feature .. ".",
                     m = "Point of interest" }
        end },
        { "terrain", "Terrain and landmark", function(rng)
            local diff, terrain, landmark = O.terrain(rng)
            return { t = terrain, b = "Difficulty: " .. diff .. ". Landmark: " .. landmark .. ".", m = "Terrain" }
        end },
        { "path", "Path", function(rng)
            local p = D.places.path
            return { t = pick(rng, p.feature), b = "Condition: " .. pick(rng, p.condition) .. ".", m = "Path feature" }
        end },
        { "culture", "People: culture and resources", function(rng)
            local a, la = rollColumns(rng, tbl("region", "Culture"))
            local _, lb = rollColumns(rng, tbl("region", "Resources"))
            return { t = a[1] .. ", seeking " .. a[2]:lower(), b = la .. " " .. lb, m = "People" }
        end },
        { "realm_name", "Realm name", function(rng)
            local f = pick(rng, tbl("names", "Ruler Names Formula").rows)[1]
            local ruler = pick(rng, tbl("names", "Ruler Types").rows)[1]
            return { t = fill(rng, f, { Rulers = ruler }), b = "", m = "Realm name" }
        end },
    } },
    { key = "FACTION", tables = {
        { "faction", "A faction", function(rng)
            local group = pick(rng, tbl("names", "Group Types").rows)[1]
            local name = fill(rng, pick(rng, tbl("names", "Faction Names Formula").rows)[1], { Group = group })
            local parts = {}
            for _, t in ipairs({ "Faction Types", "Faction Traits", "Faction Advantages", "Faction Agendas" }) do
                table.insert(parts, select(2, rollColumns(rng, tbl("region", t))))
            end
            return { t = name, b = table.concat(parts, " "), m = "Faction" }
        end },
        { "faction_action", "Faction action", plain("region", "Faction Actions", "Faction action") },
        { "faction_name", "Faction name", function(rng)
            local group = pick(rng, tbl("names", "Group Types").rows)[1]
            return { t = fill(rng, pick(rng, tbl("names", "Faction Names Formula").rows)[1], { Group = group }),
                     b = "", m = "Faction name" }
        end },
    } },
    { key = "TREASURE", tables = {
        { "relic", "Relic", function(rng)
            local x = pick(rng, D.relics)
            return { t = x.name, b = x.t, m = "Relic" }
        end },
        { "spell", "Spellbook", function(rng)
            local i = rng(#D.spells) + 1
            return { t = D.spells[i].name, b = D.spells[i].t, m = "Spellbook, d100: " .. i }
        end },
        { "spell_more", "Spellbook (More Spellbooks, d666)", function(rng)
            local i = rng(#D.moreSpells) + 1
            local n = (math.floor((i - 1) / 36) + 1) * 100 + (math.floor((i - 1) / 6) % 6 + 1) * 10 + (i - 1) % 6 + 1
            return { t = D.moreSpells[i].name, b = D.moreSpells[i].t, m = "More Spellbooks, d666: " .. n }
        end },
    } },
}

local byId = {}
for _, cat in ipairs(O.CATEGORIES) do
    for _, t in ipairs(cat.tables) do byId[t[1]] = t end
end

local function reading(o, r)
    -- Readings asked of the run's own oracle go in its journal.
    local J = require("crossdeck/cairn/journal")
    if J.run and J.run.oracle == o then J.add(r.t .. (r.b and r.b ~= "" and (": " .. r.b) or ""), "oracle") end
    table.insert(o.log, r)
    while #o.log > O.LOG do table.remove(o.log, 1) end
    return r
end

--- The Die of Fate.
function O.fate(o, rng)
    rng = rng or O.defaultRng
    local r = rng(6) + 1
    return reading(o, { k = "fate", t = r >= 4 and "In the PCs' favour" or "Bad luck for the PCs",
        b = "4 or more generally favours the PCs; 3 or under usually means bad luck.", m = "Die of Fate: " .. r })
end

--- An NPC's reaction, 2d6.
function O.reaction(o, rng)
    rng = rng or O.defaultRng
    local a, b = rng(6) + 1, rng(6) + 1
    local s = a + b
    local i = s == 2 and 1 or s <= 5 and 2 or s <= 8 and 3 or s <= 11 and 4 or 5
    return reading(o, { k = "reaction", t = D.reactions.result[i], b = "Their reaction to the party.",
        m = string.format("Reaction 2d6: %d + %d = %d", a, b, s) })
end

--- A roll on the table with that id. `time` is the Cairn time, for the season.
function O.consult(o, id, rng, time)
    if id == "fate" then return O.fate(o, rng) end
    if id == "reaction" then return O.reaction(o, rng) end
    local t = byId[id]
    if not t then return nil end
    local r = t[3](rng or O.defaultRng, time)
    r.k = id
    return reading(o, r)
end

function O.label(id) return byId[id] and byId[id][2] end

--- A roll on a table without keeping it in a log.
function O.roll(id, rng, time)
    return byId[id][3](rng or O.defaultRng, time)
end

--- A roll on a terrain table of that difficulty ("Easy"): terrain, landmark.
function O.terrainOf(rng, difficulty)
    local v = rollColumns(rng, tbl("region", difficulty))
    return v[1], v[2]
end

function O.new() return { log = {} } end

function O.valid(o)
    if type(o) ~= "table" or type(o.log) ~= "table" then return false end
    for _, r in ipairs(o.log) do
        if type(r) ~= "table" or type(r.t) ~= "string" or type(r.b) ~= "string" then return false end
    end
    return true
end

--- One line for the log and the menu.
function O.brief(r)
    return r.t .. (r.k == "fate" and (" (" .. (r.m:match("%d+") or "?") .. ")") or "")
end

return O
