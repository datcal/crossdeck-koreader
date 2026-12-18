--[[--
The oracle: yes/no questions at five odds, and generators for a spark, a
detail, a person, a place, a danger, a chance, a twist, a clue and a fight
move, from Ironsworn's, Delve's and Starforged's tables (oracle_tables.lua),
plus CrossDeck's own small-town mystery tables. The One Page Solo Engine and
Recluse are two more "genres" (engines.lua).

Ported from CrossDeck's src/apps_local/tabletop/TabletopOracle.cpp. A reading
keeps only its dice (picks are row numbers counted from 0, as in CrossDeck),
so the log is small and the words are made again whenever it is drawn.
--]]--

local T = require("crossdeck/oracle_tables")
local Engines = require("crossdeck/engines")

local Oracle = {}

Oracle.LOG_SIZE = 50
Oracle.PICKS = 8

-- Odds 0..4, genres 0..4, kinds 0..9: the same numbers as CrossDeck's.
Oracle.ODDS = { "Small chance", "Unlikely", "50/50", "Likely", "Almost certain" }
Oracle.ODDS_SHORT = { "SMALL", "UNLIKELY", "50/50", "LIKELY", "SURE" }
Oracle.CHANCE = { 10, 25, 50, 75, 90 }
Oracle.GENRES = { "FANTASY", "SCI-FI", "MYSTERY", "ONE PAGE", "RECLUSE" }
Oracle.KINDS = { "ASK", "SPARK", "DETAIL", "PERSON", "PLACE", "DANGER", "CHANCE", "TWIST", "CLUE", "FIGHT" }

local FANTASY, SCIFI, MYSTERY, ONEPAGE, RECLUSE = 0, 1, 2, 3, 4
Oracle.FANTASY, Oracle.SCIFI, Oracle.MYSTERY, Oracle.ONEPAGE, Oracle.RECLUSE = FANTASY, SCIFI, MYSTERY, ONEPAGE, RECLUSE
local ASK, SPARK, DETAIL, PERSON, PLACE = 0, 1, 2, 3, 4

function Oracle.isEngine(genre) return genre == ONEPAGE or genre == RECLUSE end

-- What a spark asks of the scene: the action, then the theme.
local SPARKS = {
    "Someone moves to %s the %s.", "Look for a way to %s the %s.", "A chance to %s the %s.",
    "Someone wants to %s the %s.", "You must %s the %s.",
}
-- What a detail asks of you; the detail itself is the title.
local DETAIL_ASKS = {
    "What is it doing here?", "Who wants it, and why?", "What does it change?",
    "Who left it behind?", "What would it cost to reach it?",
}

-- The tables a genre swaps. People and places differ in shape too, so they
-- are drawn genre by genre below.
local SETS = {
    [FANTASY] = { action = T.Action, verb = T.Verb, theme = T.Theme, danger = T.Danger, chance = T.Chance,
                  detailA = T.Aspect, detailB = T.Feature, twist = T.Twist, clue = T.Clue, fight = T.Fight },
    [SCIFI] = { action = T.SfAction, verb = T.SfVerb, theme = T.SfTheme, danger = T.SfDanger, chance = T.SfChance,
                detailA = T.Descriptor, detailB = T.Focus, twist = T.Twist, clue = T.Clue, fight = T.Fight },
    [MYSTERY] = { action = T.MAction, verb = T.MVerb, theme = T.MTheme, danger = T.MDanger, chance = T.MChance,
                  detailA = T.MDetailA, detailB = T.MDetailB, twist = T.MTwist, clue = T.MClue, fight = T.MFight },
}
local function setOf(genre) return SETS[genre] or SETS[FANTASY] end

-- A sci-fi place is one of three things, by its first pick (0..99).
local SETTLEMENT, PLANET, STARSHIP = 0, 1, 2
local function sfPlace(which) return which < 40 and SETTLEMENT or which < 75 and PLANET or STARSHIP end

-- Ask picks (counted from 0): action, theme (the "and"), danger, chance (the
-- "but"s), the event's action and theme, then the two sentence shapes.
local ASK_VERB, ASK_THEME, ASK_DANGER, ASK_CHANCE, EVENT_VERB, EVENT_THEME, ASK_SHAPE, EVENT_SHAPE = 0, 1, 2, 3, 4, 5, 6, 7

local function at(list, i)
    if i < 0 or i >= #list.text then i = 0 end
    return list.text[i + 1]
end

-- Row `i` among the rows of `group` (for the per-planet tables).
local function inGroup(list, group, i)
    local seen = 0
    for r = 1, #list.text do
        if list.group[r] == group then
            if seen == i then return list.text[r] end
            seen = seen + 1
        end
    end
    return list.text[1]
end

-- rng(n) gives 0..n-1.
local function pickInGroup(rng, list, group)
    local n = 0
    for r = 1, #list.text do
        if list.group[r] == group then n = n + 1 end
    end
    return rng(n)
end

local function pickFrom(rng, list)
    local die = list.cum[#list.cum]
    local roll = rng(die) + 1
    for i = 1, #list.cum do
        if roll <= list.cum[i] then return i - 1 end
    end
    return #list.cum - 1
end

-- The name table a person's first pick points at: Ironlander A, B, or elf.
local function nameList(which) return which < 45 and T.NameA or which < 90 and T.NameB or T.NameElf end

-- "You face..." reads "you face..." after "But: ".
local function lowered(s) return (s:gsub("^%a", string.lower)) end
local function raised(s) return (s:gsub("^%a", string.upper)) end

local function spark(set, verb, theme, shape)
    return string.format(SPARKS[shape % #SPARKS + 1], at(set.verb, verb), lowered(at(set.theme, theme)))
end

--- A random number function: rng(n) returns 0..n-1.
function Oracle.defaultRng(n)
    if n <= 1 then return 0 end
    return math.random(0, n - 1)
end

local function logIt(oracle, r)
    table.insert(oracle.log, r)
    while #oracle.log > Oracle.LOG_SIZE do table.remove(oracle.log, 1) end
    return r
end
Oracle.logIt = logIt

function Oracle.new()
    return { odds = 2, genre = FANTASY, log = {} }
end

--- Rolls a reading of `kind` from the oracle's genre at its odds, and logs it.
function Oracle.consult(o, rng, kind)
    rng = rng or Oracle.defaultRng
    local r = { genre = o.genre, kind = kind, odds = o.odds, roll = rng(100) + 1, pick = { 0, 0, 0, 0, 0, 0, 0, 0 } }
    local set = setOf(r.genre)
    local sf, mystery = o.genre == SCIFI, o.genre == MYSTERY
    local p = {}
    if kind == ASK then
        p[ASK_VERB] = pickFrom(rng, set.verb)
        p[ASK_THEME] = pickFrom(rng, set.theme)
        p[ASK_DANGER] = pickFrom(rng, set.danger)
        p[ASK_CHANCE] = pickFrom(rng, set.chance)
        p[EVENT_VERB] = pickFrom(rng, set.verb)
        p[EVENT_THEME] = pickFrom(rng, set.theme)
        p[ASK_SHAPE] = rng(#SPARKS)
        p[EVENT_SHAPE] = rng(#SPARKS)
    elseif kind == SPARK then
        p[0] = pickFrom(rng, set.verb)
        p[1] = pickFrom(rng, set.theme)
        p[2] = rng(#SPARKS)
    elseif kind == DETAIL then
        p[0] = pickFrom(rng, set.detailA)
        p[1] = pickFrom(rng, set.detailB)
    elseif kind == PERSON then
        if mystery then
            p[0] = pickFrom(rng, T.MGiven); p[1] = pickFrom(rng, T.MFamily); p[2] = pickFrom(rng, T.MRole)
            p[3] = pickFrom(rng, T.MLook); p[4] = pickFrom(rng, T.MDisposition); p[5] = pickFrom(rng, T.MGoal)
            p[6] = pickFrom(rng, T.MSecret)
        elseif sf then
            p[0] = pickFrom(rng, T.SfGiven); p[1] = pickFrom(rng, T.SfFamily); p[2] = pickFrom(rng, T.SfRole)
            p[3] = pickFrom(rng, T.SfLook); p[4] = pickFrom(rng, T.SfDisposition); p[5] = pickFrom(rng, T.SfGoal)
            p[6] = pickFrom(rng, T.SfCallsign)
        else
            p[0] = rng(100)
            p[1] = pickFrom(rng, nameList(p[0])); p[2] = pickFrom(rng, T.Trait); p[3] = pickFrom(rng, T.Role)
            p[4] = pickFrom(rng, T.Activity); p[5] = pickFrom(rng, T.Disposition); p[6] = pickFrom(rng, T.Goal)
        end
    elseif kind == PLACE then
        if mystery then
            p[0] = pickFrom(rng, T.MPlaceDesc); p[1] = pickFrom(rng, T.MPlace); p[2] = pickFrom(rng, T.MWrong)
        elseif sf then
            p[0] = rng(100)
            local what = sfPlace(p[0])
            if what == SETTLEMENT then
                p[1] = pickFrom(rng, T.SetName); p[2] = pickFrom(rng, T.SetWhere)
                p[3] = pickFrom(rng, T.SetLook); p[4] = pickFrom(rng, T.SetTrouble)
            elseif what == PLANET then
                p[1] = pickFrom(rng, T.PlanetClass)
                p[2] = pickInGroup(rng, T.PlanetName, p[1])
                p[3] = pickInGroup(rng, T.PlanetView, p[1])
            else
                p[1] = pickFrom(rng, T.ShipName); p[2] = pickFrom(rng, T.ShipType)
                p[3] = pickFrom(rng, T.ShipLook); p[4] = pickFrom(rng, T.ShipContact)
            end
        else
            p[0] = pickFrom(rng, T.PlaceDesc); p[1] = pickFrom(rng, T.Location)
            p[2] = pickFrom(rng, T.Aspect); p[3] = pickFrom(rng, T.Feature)
        end
    elseif kind == 5 then p[0] = pickFrom(rng, set.danger)
    elseif kind == 6 then p[0] = pickFrom(rng, set.chance)
    elseif kind == 7 then p[0] = pickFrom(rng, set.twist)
    elseif kind == 8 then p[0] = pickFrom(rng, set.clue)
    else p[0] = pickFrom(rng, set.fight)
    end
    for i = 0, Oracle.PICKS - 1 do r.pick[i + 1] = p[i] or 0 end
    return logIt(o, r)
end

-- picks as a 0-based view: P(r)[0] is the first.
local function P(r)
    return setmetatable({}, { __index = function(_, i) return r.pick[i + 1] or 0 end })
end

--- How an answer lands: "NoAnd", "No", "NoBut", "YesBut", "Yes", "YesAnd".
-- Yes on the top `chance` of the d100. The fifth of each side farthest from
-- the line is its "and"; the fifth nearest is its "but".
function Oracle.answerOf(r)
    local chance = Oracle.CHANCE[r.odds + 1]
    local line = 100 - chance
    local roll = r.roll
    if roll > line then
        local band = math.max(math.floor(chance / 5), 1)
        if roll > 100 - band then return "YesAnd" end
        if roll <= line + band then return "YesBut" end
        return "Yes"
    end
    local band = math.max(math.floor(line / 5), 1)
    if roll <= band then return "NoAnd" end
    if roll > line - band then return "NoBut" end
    return "No"
end

local ANSWER_WORDS = { NoAnd = "NO, AND...", No = "NO", NoBut = "NO, BUT...",
                       YesBut = "YES, BUT...", Yes = "YES", YesAnd = "YES, AND..." }

--- Whether the title is made from the tables (a name, a place) rather than
-- being the kind's own name or the answer.
function Oracle.named(r)
    if Oracle.isEngine(r.genre) then return false end
    return r.kind == SPARK or r.kind == DETAIL or r.kind == PERSON or r.kind == PLACE
end

--- A d100 of doubles (11, 22 .. 99) brings something else into the scene.
function Oracle.hasEvent(r)
    return not Oracle.isEngine(r.genre) and r.roll < 100 and r.roll % 11 == 0
end

--- The big line: "YES, BUT...", "Scheme + Power", "Solana".
function Oracle.title(r)
    if Oracle.isEngine(r.genre) then return Engines.title(r) end
    local p = P(r)
    local set = setOf(r.genre)
    local sf, mystery = r.genre == SCIFI, r.genre == MYSTERY
    local k = r.kind
    if k == ASK then
        return ANSWER_WORDS[Oracle.answerOf(r)]
    elseif k == SPARK then
        return at(set.action, p[0]) .. " + " .. at(set.theme, p[1])
    elseif k == DETAIL then
        return at(set.detailA, p[0]) .. " " .. at(set.detailB, p[1]):lower()
    elseif k == PERSON then
        if mystery then return at(T.MGiven, p[0]) .. " " .. at(T.MFamily, p[1]) end
        if sf then return at(T.SfGiven, p[0]) .. " " .. at(T.SfFamily, p[1]) end
        return at(nameList(p[0]), p[1])
    elseif k == PLACE then
        if mystery then return at(T.MPlaceDesc, p[0]) .. " " .. at(T.MPlace, p[1]):lower() end
        if not sf then return at(T.PlaceDesc, p[0]) .. " " .. at(T.Location, p[1]):lower() end
        local what = sfPlace(p[0])
        if what == SETTLEMENT then return at(T.SetName, p[1]) end
        if what == PLANET then return inGroup(T.PlanetName, p[1], p[2]) end
        return at(T.ShipName, p[1])
    end
    return Oracle.KINDS[k + 1] or "?"
end

--- The sentence under the title.
function Oracle.body(r)
    if Oracle.isEngine(r.genre) then return Engines.body(r) end
    local p = P(r)
    local set = setOf(r.genre)
    local sf, mystery = r.genre == SCIFI, r.genre == MYSTERY
    local k = r.kind
    if k == ASK then
        local out = ""
        local a = Oracle.answerOf(r)
        if a == "YesAnd" then
            out = "And: " .. lowered(spark(set, p[ASK_VERB], p[ASK_THEME], p[ASK_SHAPE]))
        elseif a == "YesBut" then
            out = "But: " .. lowered(at(set.danger, p[ASK_DANGER])) .. "."
        elseif a == "NoAnd" then
            out = "And worse: " .. lowered(at(set.danger, p[ASK_DANGER])) .. "."
        elseif a == "NoBut" then
            out = "But: " .. lowered(at(set.chance, p[ASK_CHANCE])) .. "."
        end
        if Oracle.hasEvent(r) then
            out = out .. (out ~= "" and " " or "") .. "Meanwhile: "
                .. lowered(spark(set, p[EVENT_VERB], p[EVENT_THEME], p[EVENT_SHAPE]))
        end
        return out
    elseif k == SPARK then
        return spark(set, p[0], p[1], p[2])
    elseif k == DETAIL then
        return DETAIL_ASKS[(p[0] + p[1]) % #DETAIL_ASKS + 1]
    elseif k == PERSON then
        if mystery then
            -- "Motel clerk, too friendly. Seems evasive. Wants to be forgiven. Secret: they set the fire."
            return string.format("%s, %s. Seems %s. Wants to %s. Secret: %s.",
                at(T.MRole, p[2]), lowered(at(T.MLook, p[3])), lowered(at(T.MDisposition, p[4])),
                lowered(at(T.MGoal, p[5])), lowered(at(T.MSecret, p[6])))
        end
        if sf then
            -- "Engineer, augmented. Goes by Anvil. Seems wary. Wants to claim a resource."
            return string.format("%s, %s. Goes by %s. Seems %s. Wants to %s.",
                at(T.SfRole, p[2]), lowered(at(T.SfLook, p[3])), at(T.SfCallsign, p[6]),
                lowered(at(T.SfDisposition, p[4])), lowered(at(T.SfGoal, p[5])))
        end
        return string.format("%s %s, %s. Seems %s. Wants to %s.",
            at(T.Trait, p[2]), lowered(at(T.Role, p[3])), lowered(at(T.Activity, p[4])),
            lowered(at(T.Disposition, p[5])), lowered(at(T.Goal, p[6])))
    elseif k == PLACE then
        if mystery then return "Something is off: " .. lowered(at(T.MWrong, p[2])) .. "." end
        if not sf then
            return "Look closer: " .. at(T.Aspect, p[2]):lower() .. " " .. at(T.Feature, p[3]):lower() .. "."
        end
        local what = sfPlace(p[0])
        if what == SETTLEMENT then
            -- "Orbital settlement. Built from random scrap. Trouble: feuding factions."
            return string.format("%s settlement. %s. Trouble: %s.", raised(at(T.SetWhere, p[2]):lower()),
                at(T.SetLook, p[3]), lowered(at(T.SetTrouble, p[4])))
        elseif what == PLANET then
            -- "Jungle world. From orbit: vast river systems."
            return string.format("%s. From orbit: %s.", raised(at(T.PlanetClass, p[1]):lower()),
                lowered(inGroup(T.PlanetView, p[1], p[3])))
        end
        -- "Starship, a hauler. Heavy armor. Contact: wary."
        local ship = lowered(at(T.ShipType, p[2]))
        return string.format("Starship, %s %s. %s. Contact: %s.", ship:match("^[aeiou]") and "an" or "a", ship,
            at(T.ShipLook, p[3]), lowered(at(T.ShipContact, p[4])))
    elseif k == 5 then return at(set.danger, p[0]) .. "."
    elseif k == 6 then return at(set.chance, p[0]) .. "."
    elseif k == 7 then return at(set.twist, p[0]) .. "."
    elseif k == 8 then return at(set.clue, p[0]) .. "."
    end
    return at(set.fight, p[0]) .. "."
end

--- One line for the log.
function Oracle.brief(r)
    if Oracle.isEngine(r.genre) then return Engines.brief(r) end
    local t = Oracle.title(r)
    local k = r.kind
    if k == ASK then
        return Oracle.ODDS[r.odds + 1] .. ": " .. t .. (Oracle.hasEvent(r) and " +event" or "")
    elseif k == SPARK or k == DETAIL then
        return t
    elseif k == PLACE then
        if r.genre == SCIFI then
            -- The kind of place after the name: "Bulwark, settlement".
            local what = { [SETTLEMENT] = "settlement", [PLANET] = "planet", [STARSHIP] = "starship" }
            return t .. ", " .. what[sfPlace(r.pick[1])]
        end
        return t
    elseif k == PERSON then
        local role
        if r.genre == MYSTERY then role = at(T.MRole, r.pick[3])
        elseif r.genre == SCIFI then role = at(T.SfRole, r.pick[3])
        else role = at(T.Role, r.pick[4]) end
        return t .. ", " .. lowered(role)
    end
    local name = t:sub(1, 15)
    return name:sub(1, 1) .. name:sub(2):lower() .. ": " .. Oracle.body(r)
end

--- The dice behind an answer: "50/50, rolled 64". Empty for the generators.
function Oracle.meta(r)
    if Oracle.isEngine(r.genre) then return Engines.meta(r) end
    if r.kind ~= ASK then return "" end
    return Oracle.ODDS[r.odds + 1] .. ", rolled " .. r.roll
end

--- The heading over a reading: "PERSON", "ASK", "SCENE".
function Oracle.kindName(r)
    if Oracle.isEngine(r.genre) then return Engines.kindName(r) end
    return Oracle.KINDS[r.kind + 1] or "?"
end

--- Whether a saved reading is one this version can read.
function Oracle.valid(r)
    if type(r) ~= "table" or type(r.pick) ~= "table" then return false end
    local g, k, o, roll = r.genre, r.kind, r.odds, r.roll
    if type(g) ~= "number" or g < 0 or g > 4 then return false end
    if Oracle.isEngine(g) then
        local kinds = g == ONEPAGE and Engines.OPSE_KINDS or 1
        return k >= 0 and k < kinds and o >= 0 and o < 3 and (roll == 1 or roll == 2)
    end
    return k >= 0 and k < #Oracle.KINDS and o >= 0 and o < 5 and roll >= 1 and roll <= 100
end

Oracle.consultOpse = function(o, rng, kind, odds)
    return logIt(o, Engines.consultOpse(rng or Oracle.defaultRng, kind, odds))
end
Oracle.consultRecluse = function(o, rng, odds)
    return logIt(o, Engines.consultRecluse(rng or Oracle.defaultRng, odds))
end

return Oracle
