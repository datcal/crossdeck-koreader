--[[--
Turns, as CrossDeck draws it: the round and whose turn it is, the list
highest initiative first (the one whose turn it is in black), the controls
for the one tapped (- + d20 Name Out Del) or for the list (Add, New fight,
Clear), then Back and Next turn.
--]]--

local Turns = require("crossdeck/turns")
local UI = require("crossdeck/ui")
local UIManager = require("ui/uimanager")

local TurnsScreen = UI.Canvas:extend{ name = "crossdeck_turns", selected = 0, clearArmed = false }

function TurnsScreen:changed()
    if self.save then self.save() end
    self:refresh()
end

--- Asks for a name: for someone new (index nil) or to rename.
function TurnsScreen:askName(index)
    local t = self.state.turns
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = "Who is it?",
        input = index and t.e[index].name or "",
        input_hint = index and "" or ("Person " .. (#t.e + 1)),
        buttons = { {
            { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
            { text = index and "Save" or "Add", is_enter_default = true, callback = function()
                local name = dialog:getInputText()
                UIManager:close(dialog)
                if index then
                    Turns.rename(t, index, name)
                else
                    if name == "" then name = "Person " .. (#t.e + 1) end
                    -- New people start at 10; the order is set with - and + or a roll.
                    self.selected = Turns.add(t, name, 10) or 0
                end
                self:changed()
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function TurnsScreen:act(a)
    local t = self.state.turns
    local i = self.selected
    local has = i >= 1 and i <= #t.e
    if a ~= "clear" then self.clearArmed = false end
    if a == "minus" or a == "plus" then
        if has then self.selected = Turns.setInit(t, i, t.e[i].init + (a == "plus" and 1 or -1)) end
    elseif a == "roll" then
        if has then self.selected = Turns.setInit(t, i, math.random(1, 20)) end
    elseif a == "name" then
        if has then self:askName(i) end
        return
    elseif a == "out" then
        if has then Turns.toggleOut(t, i) end
    elseif a == "remove" then
        if has then Turns.remove(t, i) end
        self.selected = 0
    elseif a == "add" then
        if #t.e < Turns.MAX then self:askName(nil) end
        return
    elseif a == "newfight" then
        Turns.restart(t)
        self.selected = 0
    elseif a == "clear" then
        if not self.clearArmed then
            self.clearArmed = true
            self:refresh()
            return
        end
        self.clearArmed = false
        Turns.clear(t)
        self.selected = 0
    elseif a == "prev" then
        Turns.previous(t)
    elseif a == "next" then
        Turns.next(t)
    end
    self:changed()
end

function TurnsScreen:draw(c)
    local t = self.state.turns
    local m, W, H = UI.MARGIN, c.W, c.H
    local y = UI.storyTitle(c, "Turns")
    -- A tap anywhere else lets go of the one selected.
    c:hot(0, y, W, H - y, function()
        if self.selected > 0 or self.clearArmed then
            self.selected, self.clearArmed = 0, false
            self:refresh()
        end
    end, true)

    -- The round, and whose turn it is.
    local round = "Round " .. t.round
    local rw = c:textWidth(round, UI.UI)
    c:text(m, y, rw + 4, 30, round, UI.UI, { align = "left" })
    local who = t.current > 0 and t.e[t.current].name or (#t.e > 0 and "Next turn to start" or "")
    c:text(m + rw + 24, y, W - 2 * m - rw - 24, 30, who, UI.UI, { align = "right", regular = true })
    y = y + 42

    -- The bottom: the selected one's controls, or the list's; then the turn keys.
    local turnTop = H - 18 - 60
    local actTop = turnTop - 12 - 52
    local listBottom = actTop - 14
    if #t.e == 0 then
        c:para(m + 10, y + 40, W - 2 * m - 20, 160,
            "Add everyone in the fight or the scene. The highest initiative goes first.", UI.UI)
    end
    local rowH = #t.e > 0 and math.min(56, (listBottom - y) / #t.e) or 56
    local boxW = 64
    local nameSize = rowH >= 48 and UI.UI or UI.BUTTON
    for i, e in ipairs(t.e) do
        local ry = y + (i - 1) * rowH
        local h = rowH - 6
        local now = i == t.current
        local ink = now and UI.WHITE or UI.BLACK
        if now then
            c:fill(m, ry, W - 2 * m, h, UI.BLACK, 8)
        else
            c:stroke(m, ry, W - 2 * m, h, 2, UI.BLACK, 8)
        end
        -- The initiative, in a box of its own.
        c:fill(m + boxW, ry + 6, 2, h - 12, ink)
        c:text(m, ry, boxW, h, tostring(e.init), UI.UI, { color = ink })
        local nx = m + boxW + 14
        local outW = e.out and c:textWidth("OUT", UI.TILE) + 16 or 0
        c:text(nx, ry, W - m - nx - 16 - outW, h, e.name, nameSize, { align = "left", color = ink, regular = true })
        if e.out then
            -- Down: struck through, and said.
            local nw = math.min(c:textWidth(e.name, nameSize, true), W - m - nx - 16 - outW)
            c:fill(nx, ry + h / 2, nw, 2, ink)
            c:text(W - m - outW - 8, ry, outW, h, "OUT", UI.TILE, { color = ink })
        end
        if i == self.selected then c:stroke(m - 6, ry - 5, W - 2 * m + 12, h + 10, 3, UI.BLACK, 12) end
        c:hot(m, ry, W - 2 * m, h, function()
            self.selected = self.selected == i and 0 or i
            self.clearArmed = false
            self:refresh()
        end)
    end

    -- Controls for the one selected, or for the list.
    local has = self.selected >= 1 and self.selected <= #t.e
    if has then
        local e = t.e[self.selected]
        local acts = { { "minus", "-", 50 }, { "plus", "+", 50 }, { "roll", "d20", 60 },
                       { "name", "Name" }, { "out", e.out and "In" or "Out" }, { "remove", "Del" } }
        local flex = (W - 2 * m - (50 + 50 + 60 + 5 * 6)) / 3
        local bx = m
        for i, a in ipairs(acts) do
            local w = a[3] or flex
            UI.storyButton(c, bx, actTop, w, 52, a[2], false, function() self:act(a[1]) end,
                i <= 2 and UI.DISPLAY or nil)
            bx = bx + w + 6
        end
    else
        local bw = (W - 2 * m - 16) / 3
        if #t.e < Turns.MAX then
            UI.storyButton(c, m, actTop, bw, 52, "Add", false, function() self:act("add") end)
        end
        if #t.e > 0 then
            UI.storyButton(c, m + bw + 8, actTop, bw, 52, "New fight", false, function() self:act("newfight") end)
            UI.storyButton(c, m + 2 * (bw + 8), actTop, bw, 52, self.clearArmed and "Sure?" or "Clear",
                self.clearArmed, function() self:act("clear") end)
        end
    end

    -- Back a turn, and the next turn.
    if #t.e > 0 then
        UI.storyButton(c, m, turnTop, 110, 60, "Back", false, function() self:act("prev") end)
        UI.storyButton(c, m + 122, turnTop, W - 2 * m - 122, 60, "Next turn", true, function() self:act("next") end,
            UI.UI)
        c.defaultFocus = { x = m + 122, y = turnTop }
    elseif #t.e < Turns.MAX then
        c.defaultFocus = { x = m, y = actTop }
    end
end

return TurnsScreen
