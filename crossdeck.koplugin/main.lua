--[[--
CrossDeck: tabletop tools for solo roleplaying, from the CrossDeck e-reader
firmware (github.com/dreamwa11/crossdeck). Tools > CrossDeck opens the
CrossDeck menu; the menu and each tool can also be put on a gesture.

A tool opened from the menu goes back to it when closed; one opened straight
from a gesture goes back to the book. Tapping a tool's title lists the
others, to go straight from one to the next.

The menu shows one package of tools at a time: Standalone (CrossDeck's
own nine) or a game's, such as Cairn; the switch at the top of the menu
changes it. See crossdeck/packages.lua to add one.

@module koplugin.CrossDeck
--]]--

local Dispatcher = require("dispatcher")
local Packages = require("crossdeck/packages")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local _ = require("gettext")

local CrossDeck = WidgetContainer:extend{
    name = "crossdeck",
    is_doc_only = false,
}

-- Every tool of every package, for the gestures.
local TOOLS = Packages.allTools()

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
            -- A package's own tool says whose: "CrossDeck: Cairn Character".
            title = _("CrossDeck") .. ": " .. (tool.package and (Packages.get(tool.package).title .. " ") or "")
                .. tool.title,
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
    return Packages.tool(id)
end

--- The package the menu shows.
function CrossDeck:package()
    return Packages.get(self:state().package)
end

--- The list of packages; picking one shows its tools on the menu.
function CrossDeck:choosePackage()
    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    local current = self:package()
    local buttons = {}
    for __, p in ipairs(Packages.LIST) do
        table.insert(buttons, { {
            text = (p.id == current.id and "\u{2713} " or "") .. p.title .. (p.about and ("  \u{2014}  " .. p.about) or ""),
            align = "left",
            callback = function()
                UIManager:close(dialog)
                self:state().package = p.id
                self:save()
                if self.home and UIManager:isWidgetShown(self.home) then
                    self.home.tools = Packages.toolsOf(p)
                    self.home.package = p
                    self.home.resetPackage = p.reset and function() self:resetPackage() end
                    self.home:refresh(true)
                end
            end,
        } })
    end
    dialog = ButtonDialog:new{ title = _("Package"), buttons = buttons }
    UIManager:show(dialog)
end

function CrossDeck:state()
    if not self.settings then
        self.settings, self.tables = require("crossdeck/store").open()
        -- A Cairn run shared with other Kindles goes on with this state.
        require("crossdeck/cairn/share").attach(self.tables, function() self:save() end,
            function() self:repaintShown() end)
    end
    return self.tables
end

function CrossDeck:save()
    if self.settings then
        require("crossdeck/cairn/share").onSave(self.tables)
        require("crossdeck/store").save(self.settings, self.tables)
    end
end

--- Repaints the tool or the menu on screen: a shared run changed on another Kindle.
function CrossDeck:repaintShown()
    if self.shown and UIManager:isWidgetShown(self.shown) then
        self.shown:refresh()
    elseif self.home and UIManager:isWidgetShown(self.home) then
        self.home:refresh()
    end
end

-- The Wi-Fi goes while the reader sleeps; a shared run's connections with it.
function CrossDeck:onSuspend()
    if package.loaded["crossdeck/cairn/share"] then require("crossdeck/cairn/share").suspend() end
end

function CrossDeck:onResume()
    if package.loaded["crossdeck/cairn/share"] then require("crossdeck/cairn/share").resume() end
end

function CrossDeck:onCrossDeckMenu()
    self:openMenu()
    return true
end

function CrossDeck:showAbout()
    local TextViewer = require("ui/widget/textviewer")
    UIManager:show(TextViewer:new{
        title = _("CrossDeck"),
        text = self:credits(),
    })
end

--- The menu's RESET: once confirmed, the package's state starts afresh.
function CrossDeck:resetPackage()
    local p = self:package()
    local ConfirmBox = require("ui/widget/confirmbox")
    UIManager:show(ConfirmBox:new{
        text = _("Reset") .. " " .. p.title .. "?\n\n" .. (p.resetText or _("Everything its tools keep starts afresh.")),
        ok_text = _("Reset"),
        ok_callback = function()
            p.reset(self:state())
            self:save()
            if self.home and UIManager:isWidgetShown(self.home) then self.home:refresh(true) end
        end,
    })
end

--- CrossDeck's credits, then each package's.
function CrossDeck:credits()
    local parts = { require("crossdeck/credits") }
    for __, p in ipairs(Packages.LIST) do
        if p.credits then table.insert(parts, p.credits) end
    end
    return table.concat(parts, "\n")
end

--- The CrossDeck menu, unless it is already open under whatever is showing.
function CrossDeck:openMenu()
    if self.home and UIManager:isWidgetShown(self.home) then
        self.home:refresh()
        return self.home
    end
    local Home = require("crossdeck/homescreen")
    local package = self:package()
    self.home = Home:new{
        state = self:state(),
        save = function() self:save() end,
        tools = Packages.toolsOf(package),
        package = package,
        choosePackage = function() self:choosePackage() end,
        resetPackage = package.reset and function() self:resetPackage() end,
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
    -- A tool can hand over to another (the encounter card to Combat).
    screen.openTool = function(id)
        UIManager:close(screen)
        self:open(self:tool(id), home)
    end
    if home then
        screen.onClosed = function() home:refresh() end
    end
    self.shown = screen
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
    for __, tool in ipairs(Packages.toolsOf(self:package())) do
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
