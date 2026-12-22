--[[--
A Cairn character sheet: name and gold, background and age (tap for the
whole story: traits, what the background's tables gave, bond and omen),
STR, DEX, WIL and HP (tap an attribute to save against it, tap HP to rest;
- and + change them, the "of" line their maximum), the save just rolled,
then the ten inventory slots with Fatigue (tap a spellbook to cast it).
Up to four characters: the switch in the header goes from one to the
next. NEW rolls one up or opens the creation screen.
--]]--

local C = require("crossdeck/cairn/character")
local J = require("crossdeck/cairn/journal")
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
            table.insert(line, { text = b[1], enabled = not b.off, callback = function()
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
    -- How the new one is made: rolled, or on the creation screen.
    local function make(place)
        choose("A new character", {
            { { "Roll one up", function() place(C.generate()) end } },
            { { "Make your own", function()
                UIManager:show(require("crossdeck/cairn/creatorscreen"):new{ done = place }, "ui")
            end } },
            { { "Cancel" } },
        })
    end
    local function add(ch)
        table.insert(p.party, ch)
        p.current = #p.party
        J.add(ch.name .. ", " .. C.background(ch).name .. ", joins the party.", "character")
        self:changed()
    end
    local function replace(ch)
        J.add(ch.name .. ", " .. C.background(ch).name .. ", takes " .. self:pc().name .. "'s place.", "character")
        p.party[p.current] = ch
        self:changed()
    end
    if #p.party == 0 then return make(add) end
    local rows = {}
    if #p.party < C.PARTY then
        table.insert(rows, { { "Add one to the party", function() make(add) end } })
        table.insert(rows, { { "Hire a hireling (Marketplace)", function() self:market("Hirelings") end } })
    end
    table.insert(rows, { { "Replace " .. self:pc().name, function() make(replace) end } })
    if #p.party > 1 then
        table.insert(rows, { { "Remove " .. self:pc().name, function()
            J.add(self:pc().name .. " leaves the party.", "character")
            table.remove(p.party, p.current)
            p.current = math.max(1, math.min(p.current, #p.party))
            self:changed()
        end } })
    end
    table.insert(rows, { { "Cancel" } })
    choose("Characters", rows)
end

-- A spellbook or scroll: read what it does, or cast it.
function Screen:magicDialog(slot)
    local ch = self:pc()
    local it = ch.items[slot.i]
    local kind = C.magic(it)
    local function cast(danger)
        local line = C.cast(ch, slot.i, danger)
        self.note = line
        self:changed()
    end
    local rows = {
        { { "Cast it", function() cast(false) end } },
        { { "Cast in danger or deprived (WIL save)", function() cast(true) end } },
        { { "Read what it does", function()
            local TextViewer = require("ui/widget/textviewer")
            UIManager:show(TextViewer:new{ title = it.t, text = C.spellText(it, ch) .. "\n\n" ..
                (kind == "scroll" and "A scroll is petty, adds no Fatigue, and is gone once read."
                    or "Casting means holding the book in both hands and reading it aloud, then adding a Fatigue. With time and safety, the spell can be enhanced at no cost.") })
        end } },
        { { "Drop it", function() table.remove(ch.items, slot.i) self:changed() end }, { "Close" } },
    }
    choose(it.t, rows)
end

-- The Marketplace: what the character in view buys, or a hireling the
-- party takes on (the first day's wage paid now, then each new day).
function Screen:market(only)
    local D = require("crossdeck/cairn/data")
    local ch = self:pc()
    local p = self:party()
    local function section(sec)
        local hire = C.marketKind(sec, sec.rows[1] or {}) == "hireling"
        -- Long names ("Halberd, War Hammer, Long Sword, etc.") one to a row.
        local wide = false
        for _, r in ipairs(sec.rows) do if #r.t > 26 then wide = true end end
        local rows, line = {}, {}
        for _, r in ipairs(sec.rows) do
            local can = ch.gold >= r.gp and (not hire or #p.party < C.PARTY)
            table.insert(line, { r.t .. "  " .. r.gp .. " gp", off = not can, function()
                if hire then
                    local h = C.hire(r.t, r.gp)
                    ch.gold = ch.gold - r.gp
                    table.insert(p.party, h)
                    self.note = ch.name .. " hires " .. h.name .. ", " .. r.t:lower() .. ", for " .. r.gp .. " gp a day."
                    J.add(self.note, "character")
                    p.current = #p.party
                else
                    local ok, why = C.buy(ch, sec, r, p.party)
                    self.note = ok or why
                end
                self:changed()
            end })
            if #line == 2 or wide then table.insert(rows, line) line = {} end
        end
        if #line > 0 then table.insert(rows, line) end
        table.insert(rows, { { "Close" } })
        choose(sec.name .. " (" .. ch.name .. ": " .. ch.gold .. " gp)", rows)
    end
    local rows = {}
    if #p.party > 1 then
        table.insert(rows, { { "Buyer: " .. ch.name .. " (tap for the next)", function()
            p.current = p.current % #p.party + 1
            self:market(only)
        end } })
    end
    for _, sec in ipairs(D.marketplace or {}) do
        if not only or sec.name:find("^" .. only) then
            if only then return section(sec) end
            table.insert(rows, { { sec.name, function() section(sec) end } })
        end
    end
    table.insert(rows, { { "Close" } })
    choose("Marketplace: " .. ch.name .. " has " .. ch.gold .. " gp", rows)
end

-- Mounts and vehicles, and what is loaded on them.
function Screen:mountDialog()
    local ch = self:pc()
    local _, _, loaded = C.slots(ch)
    local rows = {}
    for i, it in ipairs(ch.items) do
        if not it.p and C.carries(it, ch) > 0 then
            table.insert(rows, { { it.t, function() self:slotDialog({ kind = "item", i = i }) end } })
        end
    end
    for _, i in ipairs(loaded) do
        table.insert(rows, { { "Loaded: " .. ch.items[i].t, function() self:slotDialog({ kind = "item", i = i }) end } })
    end
    table.insert(rows, { { "Close" } })
    choose("Mounts and what they carry", rows)
end

function Screen:story()
    local TextViewer = require("ui/widget/textviewer")
    UIManager:show(TextViewer:new{ title = self:pc().name, text = C.story(self:pc(), self:party().party) })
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
            ch.deprivedDay, ch.deprivedWhy = nil, nil
            if ch.deprived and self.state and self.state.cairn and self.state.cairn.time then
                ch.deprivedDay = self.state.cairn.time.day
            end
            self:changed()
        end } })
        -- Panic: a WIL save, as an action, overcomes it.
        if ch.panicked then
            table.insert(rows, { { "Panicked: try to calm down (WIL save)", function()
                if C.save(ch, "wil") then ch.panicked = nil end
                self:changed()
            end } })
        end
        -- Scars whose roll waits for recovery.
        for k, sc in ipairs(type(ch.scars) == "table" and ch.scars or {}) do
            local scar = require("crossdeck/cairn/data").scars[sc.n]
            if scar then
                table.insert(rows, { { "Recovered from " .. scar.name .. ": roll", function()
                    self.note = C.recoverScar(ch, k)
                    self:changed()
                end } })
            end
        end
        -- Critical Damage: given aid, they stabilize.
        if ch.down == "crit" then
            table.insert(rows, { { "Dying: tended, stabilized", function() ch.down = nil self:changed() end } })
        end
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
                ask("New item", "", "e.g. Rope (25ft), Horse (+4 slots)", function(t)
                    if t == "" then return end
                    local l = t:lower()
                    local ok, why = C.addItem(ch, { t = t, b = l:find("bulky", 1, true) and true or nil,
                                                    p = l:find("petty", 1, true) and true or nil })
                    self.note = not ok and why or why and "Ten slots filled: " .. ch.name .. " is at 0 HP." or nil
                    self:changed()
                end)
            end }, { "Add Fatigue", function() self.note = C.tire(ch) self:changed() end } },
            { { "A random spellbook (d100)", function()
                local ok, why = C.addItem(ch, C.spellbook(C.randomSpell(nil, false)))
                self.note = not ok and why or nil
                self:changed()
            end }, { "A random spellbook (d666)", function()
                local ok, why = C.addItem(ch, C.spellbook(C.randomSpell(nil, true)))
                self.note = not ok and why or nil
                self:changed()
            end } },
            { { "Marketplace", function() self:market() end } },
            { { "Close" } },
        })
    end
    local it = ch.items[slot.i]
    if C.magic(it) then return self:magicDialog(slot) end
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
        end }, { it.b and "Not bulky" or "Bulky (2 slots)", function()
            if not it.b and not C.fits(ch, 1) then self.note = "No room for a second slot." return self:changed() end
            it.b = not it.b or nil
            C.checkLoad(ch)
            self:changed()
        end } },
        { { it.p and "Not petty (takes a slot)" or "Petty (no slot)", function()
            if it.p and not C.fits(ch, it.b and 2 or 1) then self.note = "No room: the ten slots are full." return self:changed() end
            it.p = not it.p or nil
            C.checkLoad(ch)
            self:changed()
        end },
          { "Drop it", function() table.remove(ch.items, slot.i) self:changed() end } },
        { { "Close" } },
    }) do table.insert(rows, row) end
    choose(it.t, rows)
end

-- The petty items: pick one to use, cast, carry in a slot or drop.
function Screen:pettyDialog()
    local ch = self:pc()
    local rows = {}
    for i, it in ipairs(ch.items) do
        if it.p then
            table.insert(rows, { { it.t, function() self:slotDialog({ kind = "item", i = i }) end } })
        end
    end
    table.insert(rows, { { "Close" } })
    choose("Petty items (no slot)", rows)
end

--- Damage taken outside a fight (or tracked here): the amount, with or
-- without Armor. It goes as an attack does: to HP, past 0 to STR and its
-- save, a Scar at exactly 0. "Only -1" just lowers HP, no Scar.
function Screen:damageDialog()
    local ch = self:pc()
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    local function take(armor)
        local n = tonumber(dialog:getInputText())
        UIManager:close(dialog)
        if not n or n < 1 then return end
        self.note = require("crossdeck/cairn/combat").damage(ch, math.floor(n), armor)
        J.add(self.note .. ".", "combat")
        self:changed()
    end
    dialog = InputDialog:new{
        title = ch.name .. " takes damage",
        input_hint = "How much (the roll)",
        input_type = "number",
        buttons = {
            {
                { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
                { text = "Only \u{2212}1", callback = function()
                    UIManager:close(dialog)
                    C.add(ch, "hp", -1)
                    self:changed()
                end },
            },
            {
                { text = "Armor counts", callback = function() take(true) end },
                { text = "No armor", is_enter_default = true, callback = function() take(false) end },
            },
        },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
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
            J.add(ch.name .. " rests: HP " .. ch.hp .. "/" .. ch.maxhp .. ".", "character")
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
    -- HP's minus is damage, as an attack: past 0 to STR, a Scar at exactly 0.
    UI.key(c, x + 6, ky, kw, keyH, "\u{2212}", true, function()
        if what == "hp" then return self:damageDialog() end
        C.add(ch, what, -1)
        self:changed()
    end, { UI.UI })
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
            "NEW rolls one up the Cairn way, or lets you make your own: a background with its name and gear, STR, DEX and WIL, Hit Protection, traits, a bond, an omen and any spellbooks.",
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
        choose(ch.gold .. " gold pieces", {
            { { "Marketplace: buy or hire", function() self:market() end } },
            { { "Set gold", function()
                ask("Gold pieces", tostring(ch.gold), nil, function(t)
                    local n = tonumber(t)
                    if n then ch.gold = math.max(0, math.floor(n)) self:changed() end
                end, true)
            end }, { "Close" } },
        })
    end)
    y = y + 38
    local who = type(ch.hire) == "table" and (ch.hire.role .. ", hireling, " .. ch.hire.wage .. " gp a day") or b.name
    local line = who .. ", age " .. ch.age .. (ch.deprived and (", DEPRIVED" .. (ch.deprivedWhy and (" (" .. ch.deprivedWhy .. ")") or "")) or "")
        .. (ch.panicked and ", PANICKED" or "")
        .. (#C.scarList(ch) > 0 and (", " .. #C.scarList(ch) .. " SCAR" .. (#C.scarList(ch) > 1 and "S" or "")) or "")
        .. (ch.down == "crit" and ", DYING" or ch.down == "dead" and ", DEAD" or "") .. "  \u{203A}"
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
    local last = self.note or C.lastLine(ch)
    self.note = nil
    c:text(m, y, W - 2 * m, 28, last, c:fit(last, W - 2 * m, { UI.UI, UI.BUTTON }),
        { regular = ch.last == nil })
    y = y + 36

    -- The ten slots.
    local slots, used, loaded, extra, onMount = C.slots(ch)
    UI.label(c, y, string.format("INVENTORY %d/%d%s   ARMOR %d", used, C.SLOTS,
        used >= C.SLOTS and " FULL: 0 HP" or "", C.armor(ch)))
    y = y + 30
    local rows = C.SLOTS / 2
    local sg = 6
    local petty = C.petty(ch)
    local pettyH = (#petty > 0 and 32 or 0) + (extra > 0 and 32 or 0)
    local sh = math.min(56, (barY - 12 - pettyH - y - (rows - 1) * sg) / rows)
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
    -- Petty items take no slot: a line under the slots, tap to use them.
    local py = y + rows * (sh + sg) + 2
    -- Mounts and vehicles carry the rest: a line, tap to see what they carry.
    if extra > 0 then
        local names = {}
        for _, it in ipairs(ch.items) do
            if not it.p and C.carries(it, ch) > 0 then table.insert(names, it.t:match("^(.-)%s*%(") or it.t) end
        end
        local load = {}
        for _, i in ipairs(loaded) do table.insert(load, ch.items[i].t) end
        local t = table.concat(names, ", ") .. string.format(" %d/%d", onMount, extra)
            .. (#load > 0 and (": " .. table.concat(load, ", ")) or "") .. "  \u{203A}"
        c:text(m, py, W - 2 * m, 26, t, c:fit(t, W - 2 * m, { UI.BUTTON, UI.TILE }, true), { align = "left", regular = true })
        c:hot(m, py - 2, W - 2 * m, 30, function() self:mountDialog() end)
        py = py + 32
    end
    if #petty > 0 then
        local t = "Petty: " .. table.concat(petty, ", ") .. "  \u{203A}"
        c:text(m, py, W - 2 * m, 26, t, c:fit(t, W - 2 * m, { UI.BUTTON, UI.TILE }, true), { align = "left", regular = true })
        c:hot(m, py - 2, W - 2 * m, 30, function() self:pettyDialog() end)
    end

    UI.bottomBar(c, "STORY", function() self:story() end, "NEW", function() self:newCharacter() end, true)
end

return Screen
