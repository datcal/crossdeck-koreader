--[[--
Two more solo engines for the oracle, beside the Ironsworn tables: the One
Page Solo Engine and Recluse. Each is a "genre" of the oracle (3 and 4), so
its readings sit in the same log.

One Page Solo Engine v1.6 by Karl Hendricks (Inflatable Studios),
https://inflatablestudios.itch.io/one-page-solo-engine, CC BY-SA 4.0
(creativecommons.org/licenses/by-sa/4.0). Its procedures and tables are
adapted here, lightly reworded to fit the screen, and this file is shared
under the same licence, CC BY-SA 4.0.

Recluse by Graven Utterance,
https://gravenutterance.com/2019/03/24/recluse-solo-engine/, CC BY 4.0: a
white die against a black die. White higher is yes, black higher no; both 4+
adds "and", both 3 or less "but"; an extra die of one colour (keep its
highest) weights the odds. Equal dice mean the question itself takes
something for granted that is not so.

Ported from CrossDeck's src/apps_local/tabletop/TabletopEngines.cpp.
--]]--

local Engines = {}

-- Card tables run 2, 3 .. 10, J, Q, K, A.
local ACTION = { "Seek", "Oppose", "Communicate", "Move", "Harm", "Create", "Reveal",
                 "Command", "Take", "Protect", "Assist", "Transform", "Deceive" }
local DETAIL = { "Small", "Large", "Old", "New", "Mundane", "Simple", "Complex",
                 "Unsavoury", "Specialised", "Unexpected", "Exotic", "Dignified", "Unique" }
local TOPIC = { "Current need", "Allies", "Community", "History", "Future plans",
                "Enemies", "Knowledge", "Rumours", "A plot arc", "Recent events",
                "Equipment", "A faction", "The PCs" }
local IDENTITY = { "Outlaw", "Drifter", "Tradesman", "Commoner", "Soldier",
                   "Merchant", "Specialist", "Entertainer", "Adherent", "Leader",
                   "Mystic", "Adventurer", "Lord" }
local GOAL = { "Obtain", "Learn", "Harm", "Restore", "Find", "Travel", "Protect",
               "Enrich self", "Avenge", "Fulfil duty", "Escape", "Create", "Serve" }
-- Suits in card-id order: spades, hearts, diamonds, clubs.
local DOMAIN = { "mystical", "social", "technical", "physical" }
local SUIT_NAME = { "spades", "hearts", "diamonds", "clubs" }
local RANK_NAME = { "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K" }

-- d6 tables, 1..6.
local HOW = { "Surprisingly lacking", "Less than expected", "About average",
              "About average", "More than expected", "Extraordinary" }
local COMPLICATION = { "Hostile forces oppose you", "An obstacle blocks your way",
                       "Wouldn't it suck if...", "An NPC acts suddenly",
                       "All is not as it seems", "Things actually go as planned" }
local ALTERED = { "A major detail of the scene is enhanced or somehow worse",
                  "The environment is different", "Unexpected NPCs are present",
                  "Add a scene complication", "Add a pacing move", "Add a random event" }
local PACING = { "Foreshadow trouble", "Reveal a new detail", "An NPC takes action",
                 "Advance a threat", "Advance a plot", "Add a random event" }
local FAILURE = { "Cause harm", "Put someone in a spot", "Offer a choice",
                  "Advance a threat", "Reveal an unwelcome truth", "Foreshadow trouble" }
local OBJECTIVE = { "Eliminate a threat", "Learn the truth", "Recover something valuable",
                    "Escort or deliver to safety", "Restore something broken", "Save an ally in peril" }
local ADVERSARY = { "a powerful organisation", "outlaws", "guardians", "local inhabitants",
                    "an enemy horde or force", "a new or recurring villain" }
local REWARD = { "money or valuables", "money or valuables", "knowledge and secrets",
                 "the support of an ally", "a step on a plot arc", "a unique item of power" }
local FEATURE = { "Unremarkable", "A notable nature", "An obvious physical trait",
                  "A quirk or mannerism", "Unusual equipment", "An unexpected age or origin" }
local LOCATION = { "Typical area", "Transitional area", "Living area or meeting place",
                   "Working or utility area", "Area with a special feature", "Location for a specialised purpose" }
local ENCOUNTER = { "none", "none", "hostile enemies", "hostile enemies",
                    "an obstacle blocks the way", "a unique NPC or adversary" }
local OBJECT = { "nothing, or mundane things", "nothing, or mundane things", "an interesting item or clue",
                 "a useful tool, key or device", "something valuable", "a rare or special item" }
local EXITS = { "a dead end", "a dead end", "1 more exit", "1 more exit", "2 more exits", "2 more exits" }
local TERRAIN = { "Same as this hex", "Same as this hex", "Common terrain",
                  "Common terrain", "Uncommon terrain", "Rare terrain" }
local HEX_FEATURE = { "a notable structure", "a dangerous hazard", "a settlement",
                      "a strange natural feature", "a new region (new terrain)", "a dungeon entrance" }

-- The One Page Solo Engine's kinds, in the order its grid shows them (0..13).
Engines.OPSE = { "ASK", "HOW", "SCENE", "PACING", "FAILURE", "EVENT", "ACTION",
                 "DETAIL", "TOPIC", "NPC", "HOOK", "GENERIC", "DUNGEON", "HEX" }
Engines.OPSE_KINDS = #Engines.OPSE
Engines.OPSE_ODDS = { "LIKELY", "EVEN", "UNLIKELY" }   -- yes on 3+, 4+, 5+
Engines.RECLUSE_ODDS = { "UNLIKELY", "EVEN", "LIKELY" } -- an extra black die, none, an extra white
local OPSE_NEED = { 3, 4, 5 }

local O_ASK, O_HOW, O_SCENE, O_PACING, O_FAILURE, O_EVENT, O_ACTION, O_DETAIL, O_TOPIC, O_NPC, O_HOOK,
      O_GENERIC, O_DUNGEON, O_HEX = 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13

local NONE = 255
local ONEPAGE, RECLUSE = 3, 4

local function d6(rng) return rng(6) + 1 end

-- A card from a 54-card deck. A joker means: shuffle, and add a random event;
-- the table still needs a card, so draw again. Returns the card and whether a
-- joker came up.
local function card(rng)
    local c = rng(54)
    if c >= 52 then return rng(52), true end
    return c, false
end

local function rankIndex(id)
    local rank = id % 13 + 1
    return rank == 1 and 12 or rank - 2
end
local function cardText(tbl, id) return tbl[rankIndex(id) % 13 + 1] end
local function domain(id) return DOMAIN[math.floor(id / 13) % 4 + 1] end
local function d6Text(tbl, v)
    if not (v >= 1 and v <= 6) then v = 1 end
    return tbl[v]
end

-- Lowers the first letter unless the word is an acronym ("NPC").
local function lowerFirst(s)
    if s:match("^%u%u") then return s end
    return (s:gsub("^%u", string.lower))
end

-- "Seek (mystical)", the way a focus result reads.
local function focus(tbl, id) return lowerFirst(cardText(tbl, id)) .. " (" .. domain(id) .. ")" end

local function randomEvent(action, topic)
    return "Random event: " .. focus(ACTION, action) .. ", involving " .. focus(TOPIC, topic) .. "."
end

-- Recluse: the highest of each colour.
local function duel(r)
    local p = r.pick
    return math.max(p[1], p[2]), math.max(p[3], p[4])
end

function Engines.consultOpse(rng, kind, odds)
    if not (odds >= 0 and odds < 3) then odds = 1 end
    local r = { genre = ONEPAGE, kind = kind, odds = odds, roll = 1, pick = {} }
    local p = {}
    for i = 0, 7 do p[i] = NONE end
    local joker = false
    local function c()
        local v, j = card(rng)
        joker = joker or j
        return v
    end
    local function event()
        p[4] = c()
        p[5] = c()
    end
    if kind == O_ASK then
        p[0] = d6(rng); p[1] = d6(rng)
    elseif kind == O_HOW or kind == O_FAILURE then
        p[0] = d6(rng)
    elseif kind == O_SCENE then
        p[0] = d6(rng); p[1] = d6(rng)
        if p[1] >= 5 then
            p[2] = d6(rng)
            if p[2] == 4 or p[2] == 5 then p[3] = d6(rng) end
            if p[2] == 6 or (p[2] == 5 and p[3] == 6) then event() end
        end
    elseif kind == O_PACING then
        p[0] = d6(rng)
        if p[0] == 6 then event() end
    elseif kind == O_EVENT then
        event()
    elseif kind == O_ACTION or kind == O_DETAIL or kind == O_TOPIC then
        p[0] = c()
    elseif kind == O_NPC then
        p[0] = c(); p[1] = c(); p[2] = d6(rng); p[3] = c(); p[4] = d6(rng); p[5] = c()
    elseif kind == O_HOOK then
        for i = 0, 2 do p[i] = d6(rng) end
    elseif kind == O_GENERIC then
        p[0] = c(); p[1] = c(); p[2] = d6(rng)
    elseif kind == O_DUNGEON then
        for i = 0, 3 do p[i] = d6(rng) end
    elseif kind == O_HEX then
        p[0] = d6(rng); p[1] = d6(rng)
        if p[1] == 6 then p[2] = d6(rng) end
        p[3] = d6(rng)
        if p[3] >= 5 then event() end
    end
    r.roll = joker and 2 or 1
    for i = 0, 7 do r.pick[i + 1] = p[i] end
    return r
end

function Engines.consultRecluse(rng, odds)
    if not (odds >= 0 and odds < 3) then odds = 1 end
    local r = { genre = RECLUSE, kind = 0, odds = odds, roll = 1, pick = { 0, 0, 0, 0, 0, 0, 0, 0 } }
    r.pick[1] = d6(rng)
    if odds == 2 then r.pick[2] = d6(rng) end
    r.pick[3] = d6(rng)
    if odds == 0 then r.pick[4] = d6(rng) end
    -- Equal dice: a hint for what the question got wrong, from the One Page
    -- Solo Engine's random event (Recluse leaves the twist generator open).
    local white, black = duel(r)
    if white == black then
        r.pick[5] = card(rng)
        r.pick[6] = card(rng)
    end
    return r
end

function Engines.kindName(r)
    if r.genre == RECLUSE then return "RECLUSE" end
    return Engines.OPSE[r.kind + 1] or "?"
end

function Engines.title(r)
    local p = setmetatable({}, { __index = function(_, i) return r.pick[i + 1] end })
    if r.genre == RECLUSE then
        local white, black = duel(r)
        if white == black then return "THE QUESTION IS WRONG" end
        local high = white >= 4 and black >= 4
        local low = white <= 3 and black <= 3
        return (white > black and "YES" or "NO") .. (high and ", AND..." or low and ", BUT..." or "")
    end
    local k = r.kind
    if k == O_ASK then
        local yes = p[0] >= OPSE_NEED[r.odds % 3 + 1]
        return (yes and "YES" or "NO") .. (p[1] == 1 and ", BUT..." or p[1] == 6 and ", AND..." or "")
    elseif k == O_HOW then return d6Text(HOW, p[0]):upper()
    elseif k == O_SCENE then return d6Text(COMPLICATION, p[0]):upper()
    elseif k == O_PACING then return d6Text(PACING, p[0]):upper()
    elseif k == O_FAILURE then return d6Text(FAILURE, p[0]):upper()
    elseif k == O_EVENT then return cardText(ACTION, p[4]):upper() .. " / " .. cardText(TOPIC, p[5]):upper()
    elseif k == O_ACTION then return cardText(ACTION, p[0]):upper()
    elseif k == O_DETAIL then return cardText(DETAIL, p[0]):upper()
    elseif k == O_TOPIC then return cardText(TOPIC, p[0]):upper()
    elseif k == O_NPC then return cardText(IDENTITY, p[0]):upper()
    elseif k == O_HOOK then return d6Text(OBJECTIVE, p[0]):upper()
    elseif k == O_GENERIC then return cardText(ACTION, p[0]):upper() .. " / " .. cardText(DETAIL, p[1]):upper()
    elseif k == O_DUNGEON then return d6Text(LOCATION, p[0]):upper()
    elseif k == O_HEX then return d6Text(TERRAIN, p[0]):upper()
    end
    return ""
end

function Engines.body(r)
    local p = setmetatable({}, { __index = function(_, i) return r.pick[i + 1] end })
    if r.genre == RECLUSE then
        local white, black = duel(r)
        if white == black then
            return "Something the question takes for granted is not so. Rethink it, then ask again. "
                .. "A hint: " .. focus(ACTION, p[4]) .. ", involving " .. focus(TOPIC, p[5]) .. "."
        end
        return ""
    end
    local k = r.kind
    local out = ""
    if k == O_SCENE then
        if p[1] < 5 then
            out = "The scene is as you expected."
        else
            out = "Altered scene: " .. d6Text(ALTERED, p[2]) .. "."
            if p[2] == 4 then
                out = out .. " Complication: " .. lowerFirst(d6Text(COMPLICATION, p[3])) .. "."
            elseif p[2] == 5 then
                out = out .. " Pacing move: " .. lowerFirst(d6Text(PACING, p[3])) .. "."
            end
            if p[4] ~= NONE then out = out .. " " .. randomEvent(p[4], p[5]) end
        end
    elseif k == O_PACING then
        if p[4] ~= NONE then out = randomEvent(p[4], p[5]) end
    elseif k == O_EVENT then
        out = "What happens: " .. focus(ACTION, p[4]) .. ". Involving: " .. focus(TOPIC, p[5]) .. "."
    elseif k == O_ACTION or k == O_DETAIL or k == O_TOPIC then
        out = "In the " .. domain(p[0]) .. " domain."
    elseif k == O_NPC then
        out = "Wants to " .. focus(GOAL, p[1]) .. ". " .. d6Text(FEATURE, p[2]) .. ": " .. focus(DETAIL, p[3])
            .. ". Attitude to you: " .. lowerFirst(d6Text(HOW, p[4])) .. ". Talks about " .. focus(TOPIC, p[5]) .. "."
    elseif k == O_HOOK then
        out = "Against " .. d6Text(ADVERSARY, p[1]) .. ". Reward: " .. d6Text(REWARD, p[2]) .. "."
    elseif k == O_GENERIC then
        out = "What it does: " .. focus(ACTION, p[0]) .. ". How it looks: " .. focus(DETAIL, p[1])
            .. ". How significant: " .. lowerFirst(d6Text(HOW, p[2])) .. "."
    elseif k == O_DUNGEON then
        out = "Encounter: " .. d6Text(ENCOUNTER, p[1]) .. ". Object: " .. d6Text(OBJECT, p[2])
            .. ". Exits: " .. d6Text(EXITS, p[3]) .. "."
    elseif k == O_HEX then
        if p[2] ~= NONE then
            out = "Contents: " .. d6Text(HEX_FEATURE, p[2]) .. "."
        else
            out = "Contents: nothing notable."
        end
        if p[4] ~= NONE then
            out = out .. " Event here: " .. randomEvent(p[4], p[5]) .. " Then set the scene."
        else
            out = out .. " No event here."
        end
    end
    if r.roll == 2 then
        out = out .. (out ~= "" and " " or "") .. "Joker drawn: shuffle, and add a random event."
    end
    return out
end

function Engines.brief(r)
    local t = Engines.title(r)
    if r.genre == RECLUSE then
        return "Recluse, " .. Engines.RECLUSE_ODDS[r.odds + 1] .. ": " .. t
    end
    if r.kind == O_ASK then return Engines.OPSE_ODDS[r.odds + 1] .. ": " .. t end
    local k = Engines.OPSE[r.kind + 1]
    return k:sub(1, 1) .. k:sub(2):lower() .. ": " .. t
end

function Engines.meta(r)
    local p = setmetatable({}, { __index = function(_, i) return r.pick[i + 1] end })
    if r.genre == RECLUSE then
        local out = Engines.RECLUSE_ODDS[r.odds + 1] .. ": white " .. p[0]
        if p[1] ~= 0 then out = out .. " and " .. p[1] end
        out = out .. ", black " .. p[2]
        if p[3] ~= 0 then out = out .. " and " .. p[3] end
        return out
    end
    local k = r.kind
    if k == O_ASK then
        return string.format("%s (yes on %d+): rolled %d, then %d", Engines.OPSE_ODDS[r.odds + 1],
            OPSE_NEED[r.odds % 3 + 1], p[0], p[1])
    elseif k == O_ACTION or k == O_DETAIL or k == O_TOPIC or k == O_NPC then
        return "Card: " .. RANK_NAME[p[0] % 13 + 1] .. " of " .. SUIT_NAME[math.floor(p[0] / 13) % 4 + 1]
    end
    return ""
end

return Engines
