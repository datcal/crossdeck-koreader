--[[--
A Cairn fight. The party (from the Character tool, as they are) and the
foes, each a row with HP, STR and Armor; the last lines of the fight under
them; then ADD FOE and START (round 1's DEX saves) or NEXT ROUND. Tap a PC
to attack with one of their weapons (or take damage from anything else);
tap a foe to have it attack, see its notes or take it away. END finishes
the fight.
--]]--

local B = require("crossdeck/cairn/bestiary")
local C = require("crossdeck/cairn/character")
local Cb = require("crossdeck/cairn/combat")
local D = require("crossdeck/cairn/data")
local UI = require("crossdeck/ui")
local UIManager = require("ui/uimanager")

local Screen = UI.Canvas:extend{ name = "crossdeck_cairn_combat" }

function Screen:changed()
    if self.save then self.save() end
    self:refresh()
end

function Screen:cb() return self.state.cairn.combat end
function Screen:party() return self.state.cairn.party end

-- A list of buttons, `perRow` to a row; each { text, fn }.
local function choose(title, items, perRow)
    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    local buttons, row = {}, {}
    for _, b in ipairs(items) do
        table.insert(row, { text = b[1], enabled = b[2] ~= nil, callback = function()
            UIManager:close(dialog)
            if b[2] then b[2]() end
        end })
        if #row == (perRow or 1) then
            table.insert(buttons, row)
            row = {}
        end
    end
    if #row > 0 then table.insert(buttons, row) end
    table.insert(buttons, { { text = "Cancel", callback = function() UIManager:close(dialog) end } })
    dialog = ButtonDialog:new{ title = title, buttons = buttons }
    UIManager:show(dialog)
end

-- ---- foes -----------------------------------------------------------------------------

function Screen:addFoe()
    local cb = self:cb()
    if #cb.foes >= Cb.MAX_FOES then return end
    local items = {}
    for _, g in ipairs(B.groups()) do
        table.insert(items, { g.name, function()
            local list = { { "Any " .. g.name:lower(), function()
                Cb.addFoe(cb, g.monsters[math.random(#g.monsters)])
                self:changed()
            end } }
            for _, m in ipairs(g.monsters) do
                table.insert(list, { m.name, function() Cb.addFoe(cb, m) self:changed() end })
            end
            choose(g.name, list, 2)
        end })
    end
    table.insert(items, { "Any monster", function()
        Cb.addFoe(cb, D.monsters[math.random(#D.monsters)])
        self:changed()
    end })
    table.insert(items, { "Make one up", function() self:customFoe() end })
    choose("Add a foe", items, 2)
end

function Screen:customFoe()
    local MultiInputDialog = require("ui/widget/multiinputdialog")
    local dialog
    dialog = MultiInputDialog:new{
        title = "A foe of your own",
        fields = {
            { description = "Name", text = "", hint = "Bandit chief" },
            { description = "HP", text = "4", input_type = "number" },
            { description = "Armor (0-3)", text = "0", input_type = "number" },
            { description = "STR", text = "10", input_type = "number" },
            { description = "Attack die (4, 6, 8, 10, 12)", text = "6", input_type = "number" },
        },
        buttons = { {
            { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Add", is_enter_default = true, callback = function()
                local f = dialog:getFields()
                UIManager:close(dialog)
                local n = function(i, def) return math.max(0, math.floor(tonumber(f[i]) or def)) end
                Cb.addCustom(self:cb(), f[1] ~= "" and f[1] or "Foe", n(2, 4), n(3, 0), math.max(1, n(4, 10)),
                    math.max(2, n(5, 6)))
                self:changed()
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function Screen:foeMenu(fi)
    local cb, party = self:cb(), self:party()
    local f = cb.foes[fi]
    local items = {}
    if f.state == "fighting" then
        for ai, a in ipairs(f.attacks) do
            local label = B.attackText(a)
            if a.blast or #party <= 1 then
                table.insert(items, { label, #party > 0 and function()
                    Cb.foeAttack(cb, fi, ai, party, party[1])
                    self:changed()
                end or nil })
            else
                table.insert(items, { label, function()
                    local targets = {}
                    for k, ch in ipairs(party) do
                        if C.alive(ch) and not Cb.away(cb, k) then table.insert(targets, { ch.name, function()
                            Cb.foeAttack(cb, fi, ai, party, ch)
                            self:changed()
                        end }) end
                    end
                    choose(f.name .. " attacks", targets)
                end })
            end
        end
    end
    local m = B.find(f.kind)
    if m then
        table.insert(items, { "Notes", function()
            local TextViewer = require("ui/widget/textviewer")
            UIManager:show(TextViewer:new{ title = m.name, text = B.statLine(m) .. "\n\n" .. table.concat(m.notes, "\n\n") })
        end })
    end
    table.insert(items, { f.state == "fighting" and "Flees / out" or "Back in the fight", function()
        f.state = f.state == "fighting" and "fled" or "fighting"
        self:changed()
    end })
    table.insert(items, { "Take away", function()
        table.remove(cb.foes, fi)
        self:changed()
    end })
    choose(f.name .. ": " .. Cb.foeLine(f), items)
end

-- ---- the party ------------------------------------------------------------------------

function Screen:pcMenu(i)
    local cb, ch = self:cb(), self:party()[i]
    local items = {}
    local targets = {}
    for fi, f in ipairs(cb.foes) do
        if f.state == "fighting" then table.insert(targets, fi) end
    end
    local function attack(w, mode)
        local function at(fi) Cb.pcAttack(cb, ch, w, mode, fi) self:changed() end
        if #targets == 1 then return at(targets[1]) end
        local list = {}
        for _, fi in ipairs(targets) do table.insert(list, { cb.foes[fi].name, function() at(fi) end }) end
        choose("Attack whom?", list)
    end
    if #targets > 0 and Cb.canAct(cb, i, ch) then
        for _, w in ipairs(Cb.weapons(ch)) do
            local dice = {}
            for _, d in ipairs(w.dice) do table.insert(dice, "d" .. d) end
            table.insert(items, { w.name .. " (" .. table.concat(dice, "+") .. ")", function() attack(w) end })
            table.insert(items, { "enhanced d12", function() attack(w, "enhanced") end })
            table.insert(items, { "impaired d4", function() attack(w, "impaired") end })
        end
    end
    table.insert(items, { "Take damage", function()
        local InputDialog = require("ui/widget/inputdialog")
        local dialog
        dialog = InputDialog:new{
            title = ch.name .. " takes damage",
            input_hint = "How much",
            input_type = "number",
            buttons = { {
                { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
                { text = "Armor counts", callback = function()
                    local n = tonumber(dialog:getInputText())
                    UIManager:close(dialog)
                    if n then Cb.hurt(cb, ch, math.floor(n), true) self:changed() end
                end },
                { text = "No armor", is_enter_default = true, callback = function()
                    local n = tonumber(dialog:getInputText())
                    UIManager:close(dialog)
                    if n then Cb.hurt(cb, ch, math.floor(n), false) self:changed() end
                end },
            } },
        }
        UIManager:show(dialog)
        dialog:onShowKeyboard()
    end })
    if Cb.canAct(cb, i, ch) and cb.round > 0 then
        if ch.panicked then
            table.insert(items, { "Calm down (WIL)", function() Cb.calm(cb, ch) self:changed() end })
        end
        table.insert(items, { "Retreat (DEX)", function() Cb.retreat(cb, i, ch) self:changed() end })
    end
    if C.alive(ch) and not ch.down and not ch.panicked and not Cb.away(cb, i) then
        table.insert(items, { "Surrounded (WIL)", function()
            Cb.panic(cb, ch, "surrounded by enemies") self:changed()
        end })
        table.insert(items, { "Great fear (WIL)", function()
            Cb.panic(cb, ch, "facing a great fear") self:changed()
        end })
    end
    if Cb.away(cb, i) then
        table.insert(items, { "Back in fight", function() cb.fled[i] = nil self:changed() end })
    end
    if ch.down == "crit" then
        table.insert(items, { "Tended: stabilized", function() ch.down = nil self:changed() end })
    end
    choose(ch.name .. (Cb.canAct(cb, i, ch) and "" or " (cannot act)"), items, 3)
end

-- ---- drawing --------------------------------------------------------------------------

local function row(c, x, y, w, h, name, line, dim, solid)
    c:fill(x, y, w, h, solid and UI.BLACK or UI.WHITE, 10)
    c:stroke(x, y, w, h, 2, dim and UI.GREY or UI.BLACK, 10)
    local color = solid and UI.WHITE or dim and UI.GREY or UI.BLACK
    local nw = w * 0.46
    c:text(x + 12, y, nw - 12, h, name, c:fit(name, nw - 12, { UI.UI, UI.BUTTON, UI.TILE }), { align = "left", color = color })
    c:text(x + nw, y, w - nw - 12, h, line, c:fit(line, w - nw - 12, { UI.BUTTON, UI.TILE }, true),
        { align = "right", color = color, regular = true })
end

function Screen:draw(c)
    local cb, party = self:cb(), self:party()
    local m, W = UI.MARGIN, c.W
    UI.header(c, "COMBAT", nil, cb.round > 0 and { "END", function()
        local ConfirmBox = require("ui/widget/confirmbox")
        UIManager:show(ConfirmBox:new{ text = "End the fight? The foes go; the party keeps its wounds.",
            ok_text = "End", ok_callback = function()
                Cb.finish(cb, party)
                self:changed()
            end })
    end } or nil)
    local barY = c.H - UI.BAR_H - 12
    local y = 88
    local gap = 6
    -- Rows shrink to fit four PCs and eight foes, and foes go two to a row
    -- when even that is not enough; a few lines of the fight stay in view.
    local room = barY - 10 - y - 2 * 28 - 14 - 3 * 22
    local nf = math.max(1, #cb.foes)
    local function need(h, cols) return (math.max(1, #party) + math.ceil(nf / cols)) * (h + gap) end
    local cols, rh = 1, 44
    while rh > 30 and need(rh, cols) > room do rh = rh - 2 end
    if need(rh, cols) > room and nf > 1 then
        cols, rh = 2, 44
        while rh > 30 and need(rh, cols) > room do rh = rh - 2 end
    end
    UI.label(c, y, cb.round > 0 and ("PARTY, ROUND " .. cb.round .. (cb.round == 1 and ": DEX SAVES" or ""))
        or "PARTY")
    y = y + 28
    if #party == 0 then
        c:text(m, y, W - 2 * m, rh, "No characters: make them on Character", UI.BUTTON, { regular = true })
        y = y + rh + gap
    end
    for i, ch in ipairs(party) do
        local acts = Cb.canAct(cb, i, ch)
        local line = string.format("%d/%d HP  %d STR  %d AR", ch.hp, ch.maxhp, ch.str, C.armor(ch))
            .. (ch.down == "crit" and "  DYING" or ch.down == "dead" and "  DEAD" or Cb.away(cb, i) and "  AWAY"
                or ch.panicked and "  PANIC" or (cb.round == 1 and not acts) and "  WAITS" or "")
        row(c, m, y, W - 2 * m, rh, ch.name, line, not acts and cb.round > 0)
        c:hot(m, y, W - 2 * m, rh, function() self:pcMenu(i) end)
        y = y + rh + gap
    end
    y = y + 8
    UI.label(c, y, #cb.foes > 0 and ("FOES, " .. Cb.standing(cb) .. " STANDING") or "FOES")
    y = y + 28
    local fw = (W - 2 * m - (cols - 1) * gap) / cols
    for fi, f in ipairs(cb.foes) do
        local col = (fi - 1) % cols
        local fx = m + col * (fw + gap)
        row(c, fx, y, fw, rh, f.name, Cb.foeLine(f, cols > 1), f.state ~= "fighting")
        c:hot(fx, y, fw, rh, function() self:foeMenu(fi) end)
        if col == cols - 1 or fi == #cb.foes then y = y + rh + gap end
    end
    if #cb.foes == 0 then
        c:text(m, y, W - 2 * m, rh, "ADD FOE brings one from the bestiary", UI.BUTTON, { regular = true })
        y = y + rh + gap
    end
    -- The fight so far: as many of the last lines as fit.
    y = y + 6
    local bottom = barY - 10
    local lines = {}
    local used = 0
    for k = #cb.log, 1, -1 do
        local h = c:para(m, 0, W - 2 * m, nil, cb.log[k], UI.TILE, { measure = true }) + 4
        if y + used + h > bottom then break end
        table.insert(lines, 1, { cb.log[k], h, k == #cb.log })
        used = used + h
    end
    for _, l in ipairs(lines) do
        c:para(m, y, W - 2 * m, l[2], l[1], UI.TILE, { color = l[3] and UI.BLACK or UI.GREY, bold = l[3] })
        y = y + l[2]
    end
    UI.bottomBar(c, "ADD FOE", function() self:addFoe() end, cb.round == 0 and "START" or "NEXT ROUND", function()
        if cb.round == 0 then Cb.begin(cb, party) else Cb.nextRound(cb) end
        self:changed()
    end, cb.round > 0 or (#party > 0 and #cb.foes > 0))
end

return Screen
