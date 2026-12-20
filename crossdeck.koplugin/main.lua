--[[--
CrossDeck: tabletop tools for solo roleplaying, from the CrossDeck e-reader
firmware (github.com/dreamwa11/crossdeck). Tools > CrossDeck opens the
CrossDeck menu; the menu and each tool can also be put on a gesture.

A tool opened from the menu goes back to it when closed; one opened straight
from a gesture goes back to the book. Tapping a tool's title lists the
others, to go straight from one to the next.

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

-- The menu and each tool as a gesture action: Gesture manager > General >
-- "CrossDeck: menu", "CrossDeck: Dice"...
function CrossDeck:onDispatcherRegisterActions()
    Dispatcher:registerAction("crossdeck_menu", {
        category = "none",
        event = "CrossDeckMenu",
        title = _("CrossDeck") .. ": " .. _("menu"),
        general = true,
    })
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
    -- For tools/emu.sh: open the menu or a tool at start (CROSSDECK_OPEN=dice).
    local open = os.getenv("CROSSDECK_OPEN")
    if open and not CrossDeck.opened then
        CrossDeck.opened = true
        UIManager:nextTick(function()
            if open == "menu" then return self:openMenu() end
            local tool = self:tool(open)
            if tool then self:open(tool) end
        end)
    end
end

function CrossDeck:tool(id)
    for __, t in ipairs(TOOLS) do
        if t.id == id then return t end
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

function CrossDeck:onCrossDeckMenu()
    self:openMenu()
    return true
end

function CrossDeck:showAbout()
    local TextViewer = require("ui/widget/textviewer")
    UIManager:show(TextViewer:new{
        title = _("CrossDeck"),
        text = require("crossdeck/credits"),
    })
end

--- The CrossDeck menu, unless it is already open under whatever is showing.
function CrossDeck:openMenu()
    if self.home and UIManager:isWidgetShown(self.home) then
        self.home:refresh()
        return self.home
    end
    local Home = require("crossdeck/homescreen")
    self.home = Home:new{
        state = self:state(),
        save = function() self:save() end,
        tools = TOOLS,
        openTool = function(id) self:open(self:tool(id), self.home) end,
        showAbout = function() self:showAbout() end,
    }
    -- A whole-screen refresh: KOReader's show() only repaints what it uncovers.
    UIManager:show(self.home, "full")
    return self.home
end

--- Opens a tool. With `home`, the tool was opened from the menu and goes
-- back to it when it closes.
function CrossDeck:open(tool, home)
    local Screen = require(tool.module)
    if tool.field then Screen = Screen[tool.field] end
    local state = self:state()
    state.lastTool = tool.id
    local screen
    screen = Screen:new{
        state = state,
        save = function() self:save() end,
        home = home,
        toolId = tool.id,
        switchTool = function() self:showSwitcher(screen) end,
    }
    if home then
        screen.onClosed = function() home:refresh() end
    end
    UIManager:show(screen, "full")
    return screen
end

--- The list a tool's title opens: the menu, then every other tool.
function CrossDeck:showSwitcher(from)
    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    local function go(target)
        UIManager:close(dialog)
        -- The tool being left closes without going back anywhere itself.
        UIManager:close(from)
        local home = from.home and UIManager:isWidgetShown(from.home) and from.home or nil
        if target == "menu" then
            if home then home:refresh() else self:openMenu() end
        else
            self:open(self:tool(target), home)
        end
    end
    local buttons = { { { text = _("CrossDeck menu"), callback = function() go("menu") end } } }
    for __, tool in ipairs(TOOLS) do
        table.insert(buttons, { {
            text = tool.title,
            enabled = tool.id ~= from.toolId,
            callback = function() go(tool.id) end,
        } })
    end
    dialog = ButtonDialog:new{ title = _("Go to"), buttons = buttons }
    UIManager:show(dialog)
end

function CrossDeck:onFlushSettings()
    self:save()
end

function CrossDeck:addToMainMenu(menu_items)
    menu_items.crossdeck = {
        text = _("CrossDeck"),
        sorting_hint = "tools",
        callback = function() self:openMenu() end,
    }
end

return CrossDeck
