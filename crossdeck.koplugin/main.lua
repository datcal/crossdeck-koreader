--[[--
CrossDeck: tabletop tools for solo roleplaying, from the CrossDeck e-reader
firmware (github.com/dreamwa11/crossdeck). Tools > CrossDeck opens them; each
can also be put on a gesture.

@module koplugin.CrossDeck
--]]--

local Dispatcher = require("dispatcher")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local _ = require("gettext")

local CrossDeck = WidgetContainer:extend{
    name = "crossdeck",
    is_doc_only = false,
}

-- The tools, in CrossDeck's order. More join as they are ported.
local TOOLS = {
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

-- Each tool as a gesture action: Gesture manager > General > "CrossDeck: Dice".
function CrossDeck:onDispatcherRegisterActions()
    for __, tool in ipairs(TOOLS) do
        Dispatcher:registerAction("crossdeck_" .. tool.id, {
            category = "none",
            event = tool.event,
            title = _("CrossDeck") .. ": " .. tool.title,
            general = true,
        })
    end
end

function CrossDeck:init()
    require("crossdeck/ui").dir = self.path
    self:onDispatcherRegisterActions()
    for __, tool in ipairs(TOOLS) do
        self["on" .. tool.event] = function() self:open(tool) return true end
    end
    self.ui.menu:registerToMainMenu(self)
    -- For tools/emu.sh: open a tool at start (CROSSDECK_OPEN=dice).
    local open = os.getenv("CROSSDECK_OPEN")
    if open and not CrossDeck.opened then
        CrossDeck.opened = true
        UIManager:nextTick(function()
            for __, tool in ipairs(TOOLS) do
                if tool.id == open then self:open(tool) end
            end
        end)
    end
end

function CrossDeck:state()
    if not self.settings then
        self.settings, self.tables = require("crossdeck/store").open()
    end
    return self.tables
end

function CrossDeck:save()
    if self.settings then require("crossdeck/store").save(self.settings, self.tables) end
end

function CrossDeck:open(tool)
    local Screen = require(tool.module)
    if tool.field then Screen = Screen[tool.field] end
    UIManager:show(Screen:new{
        state = self:state(),
        save = function() self:save() end,
        open = function(id)
            for __, t in ipairs(TOOLS) do
                if t.id == id then self:open(t) end
            end
        end,
    })
end

function CrossDeck:onFlushSettings()
    self:save()
end

function CrossDeck:addToMainMenu(menu_items)
    local items = {}
    for __, tool in ipairs(TOOLS) do
        table.insert(items, {
            text = tool.title,
            callback = function() self:open(tool) end,
        })
    end
    items[#items].separator = true
    table.insert(items, {
        text = _("About and credits"),
        keep_menu_open = true,
        callback = function()
            local TextViewer = require("ui/widget/textviewer")
            UIManager:show(TextViewer:new{
                title = _("CrossDeck"),
                text = require("crossdeck/credits"),
            })
        end,
    })
    menu_items.crossdeck = {
        text = _("CrossDeck"),
        sorting_hint = "tools",
        sub_item_table = items,
    }
end

return CrossDeck
