--[[--
A Cairn character sheet: name and gold, background and age (tap for the
whole story: traits, what the background's tables gave, bond and omen),
STR, DEX, WIL and HP (tap an attribute to save against it, tap HP to rest;
- and + change them, the "of" line their maximum), the save just rolled,
then the ten inventory slots with Fatigue. Up to four characters: the
switch in the header goes from one to the next.
--]]--

local C = require("crossdeck/cairn/character")
local UI = require("crossdeck/ui")
local UIManager = require("ui/uimanager")

local Screen = UI.Canvas:extend{ name = "crossdeck_cairn_character" }

function Screen:changed()
    if self.save then self.save() end
    self:refresh()
end

function Screen:party() return self.state.cairn end

function Screen:pc()
    local p = self:party()
    return p.party[p.current]
end

-- ---- dialogs ----------------------------------------------------------------------

local function ask(title, value, hint, fn, numeric)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = title,
        input = value,
        input_hint = hint,
        input_type = numeric and "number" or nil,
        buttons = { {
            { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Save", is_enter_default = true, callback = function()
                local text = dialog:getInputText()
                UIManager:close(dialog)
                fn(text)
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

local function choose(title, rows)
    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    local buttons = {}
    for _, row in ipairs(rows) do
        local line = {}
        for _, b in ipairs(row) do
            table.insert(line, { text = b[1], callback = function()
                UIManager:close(dialog)
                if b[2] then b[2]() end
            end })
        end
        table.insert(buttons, line)
    end
    dialog = ButtonDialog:new{ title = title, buttons = buttons }
    UIManager:show(dialog)
end

function Screen:newCharacter()
    local p = self:party()
    local function add()
        table.insert(p.party, C.generate())
        p.current = #p.party
        self:changed()
    end
    local function replace()
        p.party[p.current] = C.generate()
        self:changed()
    end
    if #p.party == 0 then return add() end
    local rows = {}
    if #p.party < C.PARTY then table.insert(rows, { { "Add one to the party", add } }) end
    table.insert(rows, { { "Replace " .. self:pc().name, replace } })
    if #p.party > 1 then
        table.insert(rows, { { "Remove " .. self:pc().name, function()
            table.remove(p.party, p.current)
            p.current = math.max(1, math.min(p.current, #p.party))
            self:changed()
        end } })
    end
    table.insert(rows, { { "Cancel" } })
    choose("A new character", rows)
end

function Screen:story()
    local TextViewer = require("ui/widget/textviewer")
    UIManager:show(TextViewer:new{ title = self:pc().name, text = C.story(self:pc()) })
end

function Screen:maxDialog(what)
    local ch = self:pc()
    local name = what == "hp" and "HP" or C.ATTR_NAMES[what]
    local rows = {
        { { "-1", function() C.addMax(ch, what, -1) self:changed() end },
          { "+1", function() C.addMax(ch, what, 1) self:changed() end } },
    }
    if what == "hp" then
        -- Deprived: no HP back from rest until the need is met.
        table.insert(rows, { { ch.deprived and "No longer deprived" or "Deprived (no food or rest)", function()
            ch.deprived = not ch.deprived
            self:changed()
        end } })
    end
    table.insert(rows, { { "Close" } })
    choose("Maximum " .. name .. ": " .. ch["max" .. what], rows)
end

function Screen:slotDialog(slot)
    local ch = self:pc()
    if slot.kind == "fatigue" then
        return choose("Fatigue", { { { "Recover one", function() C.addFatigue(ch, -1) self:changed() end },
                                     { "Close" } } })
    end
    if slot.kind == "empty" then
        return choose("An empty slot", {
            { { "Add an item", function()
                ask("New item", "", "e.g. Rope (25ft)", function(t)
                    if t ~= "" then table.insert(ch.items, { t = t }) self:changed() end
                end)
            end }, { "Add Fatigue", function() C.addFatigue(ch, 1) self:changed() end } },
            { { "Close" } },
        })
    end
    local it = ch.items[slot.i]
    local rows = {}
    local uses = C.uses(it)
    if uses then
        table.insert(rows, { { "Use one (" .. uses .. " left)", function() C.useOne(ch, slot.i) self:changed() end } })
    end
    for _, row in ipairs({
        { { "Rename", function()
            ask("Item", it.t, nil, function(t)
                if t ~= "" then it.t = t self:changed() end
            end)
        end }, { it.b and "Not bulky" or "Bulky (2 slots)", function() it.b = not it.b or nil self:changed() end } },
        { { "Petty (no slot)", function() it.p = true self:changed() end },
          { "Drop it", function() table.remove(ch.items, slot.i) self:changed() end } },
        { { "Close" } },
    }) do table.insert(rows, row) end
    choose(it.t, rows)
end

-- ---- drawing ------------------------------------------------------------------------

-- An attribute or HP: its name, its value large, "of" its maximum, then - and +.
local function statBox(self, c, x, y, w, h, what)
    local ch = self:pc()
    local name = what == "hp" and "HP" or C.ATTR_NAMES[what]
    local max = ch["max" .. what]
    c:fill(x, y, w, h, UI.WHITE, 12)
    c:stroke(x, y, w, h, 2, UI.BLACK, 12)
    c:text(x, y + 6, w, 22, name, UI.BUTTON)
    local keyH = 40
    local valH = h - 6 - 22 - 22 - keyH - 14
    c:text(x, y + 28, w, valH, tostring(ch[what]), c:fit(tostring(ch[what]), w - 8, { UI.LARGE, UI.DISPLAY }))
    -- The top half saves (or rests); the "of" line changes the maximum.
    c:hot(x, y, w, 28 + valH, function()
        if what == "hp" then
            C.rest(ch)
        else
            C.save(ch, what)
        end
        self:changed()
    end)
    local ofY = y + 28 + valH
    c:text(x, ofY, w, 22, (what == "hp" and "rest, of " or "save, of ") .. max, UI.TILE, { regular = true })
    c:hot(x, ofY, w, 22, function() self:maxDialog(what) end, true)
    local kw = (w - 3 * 6) / 2
    local ky = y + h - keyH - 6
    UI.key(c, x + 6, ky, kw, keyH, "\u{2212}", true, function() C.add(ch, what, -1) self:changed() end, { UI.UI })
    UI.key(c, x + 12 + kw, ky, kw, keyH, "+", false, function() C.add(ch, what, 1) self:changed() end, { UI.UI })
end

function Screen:draw(c)
    local p = self:party()
    local ch = self:pc()
    local m, W = UI.MARGIN, c.W
    local chip
    if #p.party > 1 then
        chip = { string.format("%d OF %d", p.current, #p.party), function()
            p.current = p.current % #p.party + 1
            self:changed()
        end }
    end
    UI.header(c, "CHARACTER", nil, chip)
    local barY = c.H - UI.BAR_H - 12
    if not ch then
        c:text(0, 200, W, 60, "No character yet", UI.DISPLAY)
        c:para(m + 20, 270, W - 2 * m - 40, 120,
            "NEW rolls one up the Cairn way: a background with its name and gear, STR, DEX and WIL, Hit Protection, traits, a bond and an omen.",
            UI.BUTTON, { align = "center" })
        UI.bottomBar(c, nil, nil, "NEW", function() self:newCharacter() end, true)
        return
    end
    local b = C.background(ch)

    -- Name and gold; background and age.
    local y = 86
    local goldW = 110
    c:text(m, y, W - 2 * m - goldW, 36, ch.name, c:fit(ch.name, W - 2 * m - goldW, { UI.DISPLAY, UI.UI }), { align = "left" })
    c:hot(m, y, W - 2 * m - goldW, 36, function()
        ask("Name", ch.name, nil, function(t) if t ~= "" then ch.name = t self:changed() end end)
    end)
    c:text(W - m - goldW, y, goldW, 36, ch.gold .. " GP", UI.UI, { align = "right" })
    c:hot(W - m - goldW, y, goldW, 36, function()
        ask("Gold pieces", tostring(ch.gold), nil, function(t)
            local n = tonumber(t)
            if n then ch.gold = math.max(0, math.floor(n)) self:changed() end
        end, true)
    end)
    y = y + 38
    local line = b.name .. ", age " .. ch.age .. (ch.deprived and ", DEPRIVED" or "") .. "  \u{203A}"
    c:text(m, y, W - 2 * m, 24, line, UI.BUTTON, { align = "left", regular = true })
    c:hot(m, y - 4, W - 2 * m, 32, function() self:story() end)
    y = y + 32

    -- STR, DEX, WIL, HP.
    local gap = 8
    local bw = (W - 2 * m - 3 * gap) / 4
    local bh = 150
    for i, what in ipairs({ "str", "dex", "wil", "hp" }) do
        statBox(self, c, m + (i - 1) * (bw + gap), y, bw, bh, what)
    end
    y = y + bh + 8
    local last = C.lastLine(ch)
    c:text(m, y, W - 2 * m, 28, last, c:fit(last, W - 2 * m, { UI.UI, UI.BUTTON }),
        { regular = ch.last == nil })
    y = y + 36

    -- The ten slots.
    local slots, used = C.slots(ch)
    UI.label(c, y, string.format("INVENTORY %d/%d   ARMOR %d", used, C.SLOTS, C.armor(ch)))
    y = y + 30
    local rows = C.SLOTS / 2
    local sg = 6
    local sh = math.min(56, (barY - 12 - y - (rows - 1) * sg) / rows)
    local sw = (W - 2 * m - sg) / 2
    for k, slot in ipairs(slots) do
        local sx = m + ((k - 1) % 2) * (sw + sg)
        local sy = y + math.floor((k - 1) / 2) * (sh + sg)
        if slot.kind == "fatigue" then
            c:fill(sx, sy, sw, sh, UI.BLACK, 8)
            c:text(sx, sy, sw, sh, "FATIGUE", UI.BUTTON, { color = UI.WHITE })
        elseif slot.kind == "empty" then
            c:stroke(sx, sy, sw, sh, 1, UI.GREY, 8)
        else
            c:stroke(sx, sy, sw, sh, 2, UI.BLACK, 8)
            local t = slot.second and "(bulky)" or ch.items[slot.i].t
            c:text(sx + 8, sy, sw - 16, sh, t, c:fit(t, sw - 16, { UI.BUTTON, UI.TILE }, true),
                { align = "left", regular = true, color = slot.second and UI.GREY or UI.BLACK })
        end
        c:hot(sx, sy, sw, sh, function() self:slotDialog(slot) end)
    end

    UI.bottomBar(c, "STORY", function() self:story() end, "NEW", function() self:newCharacter() end, true)
end

return Screen
