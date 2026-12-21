--[[--
The run's journal and the runs. Under the header, the run in play (its
name and party, the day and the region), then its journal, newest first,
a page at a time: what every Cairn tool did (journeys, events, readings,
fights, saves, spells, dungeons) and your own notes. RUNS (the header's
switch) starts a new run, goes to another, renames or deletes one; each run
keeps its own party, regions, time, fight, readings and journal. RUNS also
shares the run with other Kindles, or joins one (cairn/share.lua); the line
under the run says how that stands.
NOTE writes in the journal; the page key turns the pages.
--]]--

local J = require("crossdeck/cairn/journal")
local Run = require("crossdeck/cairn/run")
local UI = require("crossdeck/ui")
local UIManager = require("ui/uimanager")

local Screen = UI.Canvas:extend{ name = "crossdeck_cairn_journal", page = 0 }

function Screen:changed()
    if self.save then self.save() end
    self:refresh()
end

function Screen:runs() return self.state.cairn_runs end

-- After the run in play changes: the tools read the new one.
function Screen:use(i)
    self:runs().active = i
    require("crossdeck/packages").attach(self.state)
    self.page = 0
    self:changed()
end

local function ask(title, value, hint, fn, multi)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = title, input = value or "", input_hint = hint, allow_newline = multi or nil,
        buttons = { {
            { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "OK", is_enter_default = not multi or nil, callback = function()
                local t = dialog:getInputText()
                UIManager:close(dialog)
                fn(t)
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

local function choose(title, items)
    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    local buttons = {}
    for _, it in ipairs(items) do
        table.insert(buttons, { { text = it[1], callback = function()
            UIManager:close(dialog)
            if it[2] then it[2]() end
        end } })
    end
    table.insert(buttons, { { text = "Cancel", callback = function() UIManager:close(dialog) end } })
    dialog = ButtonDialog:new{ title = title, buttons = buttons, rows_per_page = 10 }
    UIManager:show(dialog)
end

function Screen:runsDialog()
    local runs = self:runs()
    local items = {}
    for i, r in ipairs(runs.list) do
        table.insert(items, { (i == runs.active and "\u{2713} " or "") .. r.name .. "  \u{00B7}  " .. Run.summary(r),
            function() if i ~= runs.active then self:use(i) end end })
    end
    if #runs.list < Run.MAX then
        table.insert(items, { "Start a new run", function()
            ask("Name the new run", "", "e.g. The Ashen Vale", function(t)
                local r = Run.new(t ~= "" and t or ("Run " .. (#runs.list + 1)))
                table.insert(runs.list, r)
                self:use(#runs.list)
                J.add("The run begins.", "note")
                self:changed()
            end)
        end })
    end
    local run = self.state.cairn
    local joined = run.shared and run.shared.role == "guest"
    if not joined then
        table.insert(items, { "Rename this run", function()
            ask("Run", self.state.cairn.name, nil, function(t)
                if t ~= "" then self.state.cairn.name = t self:changed() end
            end)
        end })
    end
    self:shareItems(items)
    if #runs.list > 1 then
        table.insert(items, { "Delete a run", function()
            local list = {}
            for i, r in ipairs(runs.list) do
                table.insert(list, { r.name, function()
                    local ConfirmBox = require("ui/widget/confirmbox")
                    UIManager:show(ConfirmBox:new{
                        text = "Delete the run \"" .. r.name .. "\"? Its party, regions and journal are gone for good.",
                        ok_text = "Delete",
                        ok_callback = function()
                            table.remove(runs.list, i)
                            local active = runs.active
                            if i < active or active > #runs.list then active = active - 1 end
                            self:use(math.max(1, active))
                        end,
                    })
                end })
            end
            choose("Delete which run?", list)
        end })
    end
    choose("Runs", items)
end

-- ---- sharing a run with other Kindles (cairn/share.lua) ---------------------------------

local function Share() return require("crossdeck/cairn/share") end

local function withWifi(fn)
    require("ui/network/manager"):runWhenConnected(fn)
end

function Screen:showCode(code)
    local InfoMessage = require("ui/widget/infomessage")
    UIManager:show(InfoMessage:new{
        text = "Join code\n\n" .. code .. "\n\nOn the other Kindle: Cairn, Journal, RUNS, \"Join a run on another Kindle\", "
            .. "then this code. Both on the same Wi-Fi.\n\nThis Kindle keeps the run; keep it awake while you play.",
    })
end

function Screen:shareItems(items)
    local S = Share()
    local run = self.state.cairn
    local sh = run.shared
    if sh and sh.role == "guest" then
        if S.isJoined(run) then
            table.insert(items, { "Stop following the main (keep a copy as my own)", function()
                local ConfirmBox = require("ui/widget/confirmbox")
                UIManager:show(ConfirmBox:new{
                    text = "Stop following \"" .. run.name .. "\"? It stays here as a run of your own, as it is now.",
                    ok_text = "Stop",
                    ok_callback = function() S.leave(false) self:changed() end,
                })
            end })
        else
            table.insert(items, { "Reconnect to the main", function()
                withWifi(function()
                    local ok, why = S.join(nil, run)
                    if not ok then S.notify(why) end
                    self:refresh()
                end)
            end })
            table.insert(items, { "Keep it as a run of my own", function()
                run.shared = nil
                self:changed()
            end })
        end
    elseif S.isHosting(run) then
        table.insert(items, { "Show the join code", function() self:showCode(S.code()) end })
        table.insert(items, { "Stop sharing", function()
            S.stopHost()
            self:changed()
        end })
    else
        table.insert(items, { "Share this run with other Kindles", function()
            withWifi(function()
                local code, why = S.startHost(run)
                if not code then return S.notify("Could not share the run: " .. tostring(why)) end
                self:refresh()
                self:showCode(code)
            end)
        end })
    end
    table.insert(items, { "Join a run on another Kindle", function()
        local InputDialog = require("ui/widget/inputdialog")
        local dialog
        dialog = InputDialog:new{
            title = "The main Kindle's join code", input_hint = "e.g. 42 5813", input_type = "number",
            buttons = { {
                { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
                { text = "Join", is_enter_default = true, callback = function()
                    local code = dialog:getInputText()
                    UIManager:close(dialog)
                    withWifi(function()
                        local ok, why = S.join(code)
                        if not ok then return S.notify(why) end
                        S.notify("Joining\u{2026}", 2)
                    end)
                end },
            } },
        }
        UIManager:show(dialog)
        dialog:onShowKeyboard()
    end })
end

-- ---- drawing ------------------------------------------------------------------------

function Screen:entryHeight(c, e, w)
    return 20 + c:para(0, 0, w, nil, e.t, UI.TILE, { measure = true, regular = true }) + 10
end

function Screen:draw(c)
    local run = self.state.cairn
    local m, W = UI.MARGIN, c.W
    UI.header(c, "JOURNAL", nil, { "RUNS", function() self:runsDialog() end })
    local y = 84
    c:text(m, y, W - 2 * m, 34, run.name, c:fit(run.name, W - 2 * m, { UI.DISPLAY, UI.UI }), { align = "left" })
    c:hot(m, y, W - 2 * m, 34, function() self:runsDialog() end)
    y = y + 36
    local sum = Run.summary(run)
    c:text(m, y, W - 2 * m, 22, sum, c:fit(sum, W - 2 * m, { UI.BUTTON, UI.TILE }, true),
        { align = "left", regular = true, color = UI.GREY })
    y = y + 30
    local shared = run.shared and Share().status(run)
    if shared then
        c:text(m, y - 4, W - 2 * m, 22, shared, c:fit(shared, W - 2 * m, { UI.BUTTON, UI.TILE }), { align = "left" })
        c:hot(m, y - 4, W - 2 * m, 22, function() self:runsDialog() end)
        y = y + 26
    end
    local barY = c.H - UI.BAR_H - 12
    local room = barY - 10 - y
    local cw = W - 2 * m
    -- Pages of entries, newest first.
    local pages, cur, used = {}, {}, 0
    for k = #run.journal, 1, -1 do
        local e = run.journal[k]
        local h = self:entryHeight(c, e, cw)
        if used + h > room and #cur > 0 then
            table.insert(pages, cur)
            cur, used = {}, 0
        end
        table.insert(cur, { e, h })
        used = used + h
    end
    if #cur > 0 then table.insert(pages, cur) end
    if self.page >= #pages then self.page = math.max(0, #pages - 1) end
    if #pages == 0 then
        c:para(m + 10, y + 40, cw - 20, 200,
            "Nothing yet. Journeys, events, oracle readings, fights, saves and spells are written here as they happen; NOTE adds your own.",
            UI.BUTTON, { align = "center", regular = true })
    else
        for _, it in ipairs(pages[self.page + 1]) do
            local e, h = it[1], it[2]
            local head = (e.w ~= "" and (e.w .. "  \u{00B7}  ") or "") .. J.KINDS[e.k or "note"]:upper()
            c:text(m, y, cw, 18, head, UI.TILE, { align = "left", color = UI.GREY })
            c:para(m, y + 20, cw, h - 20, e.t, UI.TILE, { regular = e.k ~= "note" })
            y = y + h
        end
    end
    local pageKey = #pages > 1 and string.format("PAGE %d/%d", self.page + 1, #pages) or nil
    UI.bottomBar(c, "NOTE", function()
        ask("A note in the journal", "", nil, function(t)
            if t ~= "" then J.add(t, "note", run) self.page = 0 self:changed() end
        end, true)
    end, pageKey or "PAGE", function()
        self.page = (self.page + 1) % #pages
        self:refresh()
    end, pageKey ~= nil)
end

function Screen:onSwipeDirection(dir)
    if dir == "west" then self.page = self.page + 1 elseif dir == "east" then self.page = math.max(0, self.page - 1) end
    self:refresh()
end

return Screen
