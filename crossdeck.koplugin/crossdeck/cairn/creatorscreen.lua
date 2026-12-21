--[[--
Making a Cairn character your own way, by Character Creation's steps: each
row shows what it is now (rolled to start with) and a tap changes it, by
picking or by rolling. The background (and its gear), the name, STR, DEX
and WIL (3d6 each, in order; any two may be swapped) and HP (1d6), what the
background's two tables give, the traits, the bond, the omen, and any
spellbooks to carry (from the Warden's Guide's 100 spells or the site's
More Spellbooks). RANDOM rolls everything again; DONE gives the character
to `done(ch)`.

Cairn second edition by Yochai Gal, CC BY-SA 4.0.
--]]--

local C = require("crossdeck/cairn/character")
local D = require("crossdeck/cairn/data")
local UI = require("crossdeck/ui")
local UIManager = require("ui/uimanager")

local Screen = UI.Canvas:extend{ name = "crossdeck_cairn_creator" }

local function rng(n) return math.random(0, n - 1) end
local function d(k, n)
    local s = 0
    for _ = 1, k do s = s + rng(n) + 1 end
    return s
end

local function short(s, n)
    n = n or 46
    s = s:gsub("%s+", " ")
    if #s <= n then return s end
    return s:sub(1, n - 1):gsub("%s+%S*$", "") .. "\u{2026}"
end

-- A list to pick from: items { label, fn }, `per` to a row.
local function choose(title, items, per)
    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    local buttons, row = {}, {}
    for _, it in ipairs(items) do
        table.insert(row, { text = it[1], callback = function()
            UIManager:close(dialog)
            if it[2] then it[2]() end
        end })
        if #row == (per or 1) then table.insert(buttons, row) row = {} end
    end
    if #row > 0 then table.insert(buttons, row) end
    table.insert(buttons, { { text = "Cancel", callback = function() UIManager:close(dialog) end } })
    dialog = ButtonDialog:new{ title = title, buttons = buttons, rows_per_page = 12 }
    UIManager:show(dialog)
end

local function ask(title, value, fn)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = title, input = value or "",
        buttons = { {
            { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "OK", is_enter_default = true, callback = function()
                local t = dialog:getInputText()
                UIManager:close(dialog)
                fn(t)
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function Screen:init()
    self.ch = self.ch or C.generate(nil, true)
    self.extra = self.extra or {}
    -- Spellbooks a background gives are counted once, in its gear.
    UI.Canvas.init(self)
end

-- The gear again, after the background or its tables change.
function Screen:regear()
    local ch = self.ch
    ch.items = C.gear(ch.bg, ch.picks)
    for _, it in ipairs(self.extra) do table.insert(ch.items, { t = it.t, b = it.b, p = it.p }) end
    self:refresh()
end

function Screen:setBackground(bi)
    local ch, b = self.ch, D.backgrounds[bi]
    ch.bg = bi
    ch.name = b.names[rng(#b.names) + 1]
    ch.gold = d(b.gold[1], b.gold[2])
    ch.picks = {}
    for i, t in ipairs(b.tables) do ch.picks[i] = rng(#t.rows) + 1 end
    self:regear()
end

-- ---- each step's choices ------------------------------------------------------------

function Screen:pickBackground()
    local items = { { "Roll one", function() self:setBackground(rng(#D.backgrounds) + 1) end } }
    for bi, b in ipairs(D.backgrounds) do
        table.insert(items, { b.name, function() self:setBackground(bi) end })
    end
    choose("Background", items, 2)
end

function Screen:pickName()
    local ch = self.ch
    local b = C.background(ch)
    local items = { { "Type a name", function()
        ask("Name", ch.name, function(t) if t ~= "" then ch.name = t self:refresh() end end)
    end } }
    for _, n in ipairs(b.names) do
        table.insert(items, { n, function() ch.name = n self:refresh() end })
    end
    choose("Name (" .. b.name .. ")", items, 2)
end

function Screen:setAttrs(str, dex, wil, hp)
    local ch = self.ch
    for a, v in pairs({ str = str, dex = dex, wil = wil, hp = hp }) do
        ch[a] = v
        ch["max" .. a] = v
    end
    self:refresh()
end

function Screen:pickAttrs()
    local ch = self.ch
    local function swap(a, b)
        return function() self:setAttrs(
            a == "str" and ch[b] or b == "str" and ch[a] or ch.str,
            a == "dex" and ch[b] or b == "dex" and ch[a] or ch.dex,
            a == "wil" and ch[b] or b == "wil" and ch[a] or ch.wil, ch.hp) end
    end
    choose(string.format("STR %d  DEX %d  WIL %d  HP %d", ch.str, ch.dex, ch.wil, ch.hp), {
        { "Roll them all again (3d6, 3d6, 3d6, d6)", function() self:setAttrs(d(3, 6), d(3, 6), d(3, 6), d(1, 6)) end },
        { "Roll HP again (d6)", function() self:setAttrs(ch.str, ch.dex, ch.wil, d(1, 6)) end },
        { "Swap STR and DEX", swap("str", "dex") },
        { "Swap STR and WIL", swap("str", "wil") },
        { "Swap DEX and WIL", swap("dex", "wil") },
        { "Type them", function()
            local MultiInputDialog = require("ui/widget/multiinputdialog")
            local dialog
            dialog = MultiInputDialog:new{
                title = "STR, DEX, WIL (3-18) and HP (1-6)",
                fields = {
                    { description = "STR", text = tostring(ch.str), input_type = "number" },
                    { description = "DEX", text = tostring(ch.dex), input_type = "number" },
                    { description = "WIL", text = tostring(ch.wil), input_type = "number" },
                    { description = "HP", text = tostring(ch.hp), input_type = "number" },
                },
                buttons = { {
                    { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
                    { text = "OK", is_enter_default = true, callback = function()
                        local f = dialog:getFields()
                        UIManager:close(dialog)
                        local function n(i, lo, hi, def)
                            return math.max(lo, math.min(hi, math.floor(tonumber(f[i]) or def)))
                        end
                        self:setAttrs(n(1, 3, 18, ch.str), n(2, 3, 18, ch.dex), n(3, 3, 18, ch.wil), n(4, 1, 6, ch.hp))
                    end },
                } },
            }
            UIManager:show(dialog)
            dialog:onShowKeyboard()
        end },
    })
end

function Screen:pickTable(i)
    local ch = self.ch
    local t = C.background(ch).tables[i]
    local items = { { "Roll it", function() ch.picks[i] = rng(#t.rows) + 1 self:regear() end } }
    for r, row in ipairs(t.rows) do
        table.insert(items, { short(row.item and (row.item .. ": " .. row.t) or row.t, 60), function()
            ch.picks[i] = r
            self:regear()
        end })
    end
    choose(t.q, items)
end

function Screen:pickTraits()
    local ch = self.ch
    local items = { { "Roll them all", function()
        for i, t in ipairs(D.traits) do ch.traits[i] = rng(#t.rows) + 1 end
        self:refresh()
    end } }
    for i, t in ipairs(D.traits) do
        table.insert(items, { t.name .. ": " .. (t.rows[ch.traits[i]] or ""), function()
            local list = {}
            for r, v in ipairs(t.rows) do
                table.insert(list, { v, function() ch.traits[i] = r self:refresh() end })
            end
            choose(t.name, list, 2)
        end })
    end
    choose("Traits", items)
end

function Screen:pickFrom(title, list, field)
    local ch = self.ch
    local items = { { "Roll it", function() ch[field] = rng(#list) + 1 self:refresh() end } }
    for k, v in ipairs(list) do
        table.insert(items, { short(v, 60), function() ch[field] = k self:refresh() end })
    end
    choose(title, items)
end

function Screen:addSpell(sp)
    table.insert(self.extra, C.spellbook(sp))
    self:regear()
end

function Screen:pickSpells()
    local items = {
        { "A random spell (Cairn's d100)", function() self:addSpell(C.randomSpell(rng, false)) end },
        { "A random spell (More Spellbooks, d666)", function() self:addSpell(C.randomSpell(rng, true)) end },
        { "Find a spell by name", function()
            ask("Part of the spell's name", "", function(q)
                q = q:lower()
                if q == "" then return end
                local found = {}
                for _, list in ipairs({ D.spells, D.moreSpells }) do
                    for _, sp in ipairs(list) do
                        if sp.name:lower():find(q, 1, true) and #found < 16 then
                            table.insert(found, { sp.name, function() self:addSpell(sp) end })
                        end
                    end
                end
                if #found == 0 then
                    UIManager:show(require("ui/widget/infomessage"):new{ text = "No spell called that.", timeout = 2 })
                else
                    choose("Spells", found, 2)
                end
            end)
        end },
    }
    if #self.extra > 0 then
        table.insert(items, { "Take away the spellbooks added here", function()
            self.extra = {}
            self:regear()
        end })
    end
    choose("Spellbooks: each takes a slot; casting adds a Fatigue", items)
end

-- ---- drawing ------------------------------------------------------------------------

-- A row: a small label, then its value, tappable.
local function row(c, y, h, label, value, fn)
    local m, W = UI.MARGIN, c.W
    c:stroke(m, y, W - 2 * m, h, 2, UI.BLACK, 10)
    c:text(m + 12, y + 4, W - 2 * m - 24, 18, label, UI.TILE, { align = "left", color = UI.GREY, regular = true })
    c:text(m + 12, y + 22, W - 2 * m - 40, h - 26, value, c:fit(value, W - 2 * m - 40, { UI.BUTTON, UI.TILE }, true),
        { align = "left" })
    c:text(W - m - 26, y, 18, h, "\u{203A}", UI.UI)
    c:hot(m, y, W - 2 * m, h, fn)
end

function Screen:draw(c)
    local ch = self.ch
    local b = C.background(ch)
    local m, W = UI.MARGIN, c.W
    UI.header(c, "NEW CHARACTER", nil, { "RANDOM", function()
        -- Raw, like the first: what the tables and the bond add comes with DONE.
        self.ch = C.generate(nil, true)
        self.extra = {}
        self:refresh()
    end })
    local barY = c.H - UI.BAR_H - 12
    local y = 84
    local traitsLine = C.traitsLine(ch)
    local magic = {}
    for _, it in ipairs(ch.items) do
        local k, n = C.magic(it)
        if k then table.insert(magic, n or it.t) end
    end
    -- What DONE adds (the tables' and the bond's gold, the extra HP) shows already.
    local ex = C.extras(ch)
    local rows = {
        { "BACKGROUND", b.name .. ", age " .. ch.age .. ", " .. ch.gold .. " GP"
            .. (ex.gold > 0 and (" + " .. ex.gold .. " GP") or ""), function() self:pickBackground() end },
        { "NAME", ch.name, function() self:pickName() end },
        { "ATTRIBUTES", string.format("STR %d   DEX %d   WIL %d   HP %d%s", ch.str, ch.dex, ch.wil, ch.hp,
            ex.hp and (" + d" .. ex.hp) or ""), function() self:pickAttrs() end },
    }
    for i, t in ipairs(b.tables) do
        local r = t.rows[ch.picks[i] or 1]
        table.insert(rows, { t.q:upper(), r and (r.item or r.t) or "", function() self:pickTable(i) end })
    end
    table.insert(rows, { "TRAITS", traitsLine, function() self:pickTraits() end })
    table.insert(rows, { "BOND", D.bonds[ch.bond] or "", function() self:pickFrom("Bond", D.bonds, "bond") end })
    table.insert(rows, { "OMEN", D.omens[ch.omen] or "", function() self:pickFrom("Omen", D.omens, "omen") end })
    table.insert(rows, { "SPELLBOOKS", #magic > 0 and table.concat(magic, ", ") or "None: tap to add one",
                         function() self:pickSpells() end })
    local gearH = 50
    local gap = 6
    local rh = math.min(58, (barY - 10 - gearH - y - (#rows - 1) * gap) / #rows)
    for _, r in ipairs(rows) do
        row(c, y, rh, r[1], r[2], r[3])
        y = y + rh + gap
    end
    local gear = {}
    for _, it in ipairs(ch.items) do table.insert(gear, it.t) end
    -- The bond's things come with DONE: shown, and counted, here already.
    local all = {}
    for _, it in ipairs(ch.items) do table.insert(all, it) end
    for _, it in ipairs(ex.items) do
        table.insert(gear, it.t .. " (bond)")
        table.insert(all, it)
    end
    local _, used2 = C.slots({ items = all, fatigue = 0 })
    local text = string.format("Carries (%d/%d slots%s): %s", used2, C.SLOTS,
        used2 >= C.SLOTS and ", full: starts at 0 HP" or "", table.concat(gear, ", "))
    c:para(m, y + 2, W - 2 * m, barY - 8 - y, text, UI.TILE, { regular = true, color = used2 >= C.SLOTS and UI.BLACK or UI.GREY })
    UI.bottomBar(c, "STORY", function()
        local TextViewer = require("ui/widget/textviewer")
        UIManager:show(TextViewer:new{ title = ch.name, text = C.story(ch) })
    end, "DONE", function()
        UIManager:close(self)
        -- The extra HP, gold and the bond's things, once the choices are made.
        C.finish(ch)
        if self.done then self.done(ch) end
    end, true)
end

return Screen
