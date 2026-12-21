--[[--
Packages: which tools the CrossDeck menu shows. "Standalone" is CrossDeck's
own nine tools; another package (Cairn) brings a game's own tools and picks
which of the shared ones go with them. The switch at the top of the menu
changes the package.

To add a package, write crossdeck/packages/<id>.lua returning a table like
this, and add its id to ORDER below:

    {
        id = "mygame",                 -- also where its choice is saved
        title = "My Game",             -- on the menu's switch and in lists
        about = "One line for the package list.",
        tools = { "mygame_sheet", "dice", "turns" },  -- the menu's tiles, in order:
                                       -- its own tools' ids and shared ones'
        own = {                        -- its own tools
            { id = "mygame_sheet", title = "Sheet", module = "crossdeck/mygame/sheetscreen",
              event = "CrossDeckMyGameSheet",       -- the gesture's event
              status = function(state) return "..." end,       -- the tile's line
              picture = function(c, state, x, y, size) end },  -- the tile's picture
        },
        state = {                      -- parts of the saved state it keeps: state[key],
                                       -- load(v, read) gets what was saved (or nil) and
                                       -- returns it checked and repaired, or a new one;
                                       -- read(key) reads another saved key, to move old
                                       -- data over, and `replaces` names a key to drop
            { key = "mygame", load = function(v, read) return type(v) == "table" and v or {} end },
        },
        attach = function(state) end,  -- after loading, and when what is in play changes:
                                       -- set up what the tools read (optional)
        reset = function(state) end,   -- the menu's RESET: start its state afresh
        credits = "Shown under ABOUT.",
    }

A tool screen is opened as module:new{ state, save, home, toolId, switchTool }
(see main.lua) and is a UI.Canvas; the shared tools are listed in SHARED.
--]]--

local _ = require("gettext")

local Packages = {}

-- The tools any package can use, in CrossDeck's order.
Packages.SHARED = {
    { id = "cards", title = _("Cards"), module = "crossdeck/cardsscreen", field = "Cards", event = "CrossDeckCards" },
    { id = "tarot", title = _("Tarot"), module = "crossdeck/cardsscreen", field = "Tarot", event = "CrossDeckTarot" },
    { id = "dice", title = _("Dice"), module = "crossdeck/dicescreen", event = "CrossDeckDice" },
    { id = "oracle", title = _("Oracle"), module = "crossdeck/oraclescreen", event = "CrossDeckOracle" },
    { id = "hp", title = _("Hit Points"), module = "crossdeck/hpscreen", event = "CrossDeckHitPoints" },
    { id = "clocks", title = _("Clocks"), module = "crossdeck/clocksscreen", event = "CrossDeckClocks" },
    { id = "prompts", title = _("Prompts"), module = "crossdeck/promptsscreen", event = "CrossDeckPrompts" },
    { id = "turns", title = _("Turns"), module = "crossdeck/turnsscreen", event = "CrossDeckTurns" },
    { id = "map", title = _("Map Crawl"), module = "crossdeck/mapscreen", event = "CrossDeckMapCrawl" },
}

-- The packages, as the switch lists them. The first is the default.
local ORDER = { "standalone", "cairn" }

Packages.LIST = {}
for _, id in ipairs(ORDER) do
    table.insert(Packages.LIST, require("crossdeck/packages/" .. id))
end

local byId = {}
for _, t in ipairs(Packages.SHARED) do byId[t.id] = t end
for _, p in ipairs(Packages.LIST) do
    for _, t in ipairs(p.own or {}) do
        t.package = p.id
        byId[t.id] = t
    end
end

--- Every tool there is, shared ones first: for the gestures.
function Packages.allTools()
    local all = {}
    for _, t in ipairs(Packages.SHARED) do table.insert(all, t) end
    for _, p in ipairs(Packages.LIST) do
        for _, t in ipairs(p.own or {}) do table.insert(all, t) end
    end
    return all
end

function Packages.tool(id) return byId[id] end

--- The package with that id, else the default.
function Packages.get(id)
    for _, p in ipairs(Packages.LIST) do
        if p.id == id then return p end
    end
    return Packages.LIST[1]
end

--- A package's tools, as tool tables, in its menu's order.
function Packages.toolsOf(p)
    local list = {}
    for _, id in ipairs(p.tools) do
        local t = byId[id]
        if t then table.insert(list, t) end
    end
    return list
end

--- The saved parts every package keeps, for store.lua.
function Packages.stateParts()
    local parts = {}
    for _, p in ipairs(Packages.LIST) do
        for _, s in ipairs(p.state or {}) do table.insert(parts, s) end
    end
    return parts
end

--- Lets each package set up what its tools read, once its parts are loaded.
function Packages.attach(state)
    for _, p in ipairs(Packages.LIST) do
        if p.attach then p.attach(state) end
    end
end

return Packages
