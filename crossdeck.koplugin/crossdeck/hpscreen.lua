--[[--
Hit points, as CrossDeck draws them: one counter, two or three, each a band
with -1 and -5 on the left and +1 and +5 on the right, its name (tap to
rename) and its starting value (tap for the next usual one). One counter
shows its last changes under it.
--]]--

local HP = require("crossdeck/hitpoints")
local UI = require("crossdeck/ui")
local UIManager = require("ui/uimanager")

local HpScreen = UI.Canvas:extend{ name = "crossdeck_hp" }

function HpScreen:changed()
    if self.save then self.save() end
    self:refresh()
end

function HpScreen:rename(which)
    local h = self.state.hp
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = "Name this counter",
        input = h.name[which],
        input_hint = HP.NAMES[which],
        buttons = { {
            { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Save", is_enter_default = true, callback = function()
                HP.rename(h, which, dialog:getInputText())
                UIManager:close(dialog)
                self:changed()
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

-- A rounded key; solid keys are the ones that take away.
local function hpKey(c, x, y, w, h, label, size, solid, fn)
    c:fill(x, y, w, h, solid and UI.BLACK or UI.WHITE, 12)
    c:stroke(x, y, w, h, 2, UI.BLACK, 12)
    c:text(x, y, w, h, label, size, { color = solid and UI.WHITE or UI.BLACK })
    c:hot(x, y, w, h, fn)
end

function HpScreen:draw(c)
    local h = self.state.hp
    local m, W = UI.MARGIN, c.W
    local n = h.shown
    UI.header(c, "HIT POINTS")
    local barY = c.H - UI.BAR_H - 12
    local top = 96
    local bottom = n > 1 and barY - 16 or barY - 132
    local gap = n > 2 and 10 or 16
    local ph = (bottom - top - (n - 1) * gap) / n
    for i = 1, n do
        local py = top + (i - 1) * (ph + gap)
        c:fill(m, py, W - 2 * m, ph, UI.WHITE, 12)
        c:stroke(m, py, W - 2 * m, ph, 2, UI.BLACK, 12)
        local sideW = 120
        local fiveH = n > 2 and 52 or 64
        local pad = n > 2 and 8 or 10
        local mh = ph - 3 * pad - fiveH
        local minusX, plusX = m + 10, W - m - 10 - sideW
        hpKey(c, minusX, py + pad, sideW, mh, "-1", UI.LARGE, true, function() HP.add(h, i, -1) self:changed() end)
        hpKey(c, plusX, py + pad, sideW, mh, "+1", UI.LARGE, false, function() HP.add(h, i, 1) self:changed() end)
        local fiveY = py + 2 * pad + mh
        hpKey(c, minusX, fiveY, sideW, fiveH, "-5", UI.DISPLAY, true, function() HP.add(h, i, -5) self:changed() end)
        hpKey(c, plusX, fiveY, sideW, fiveH, "+5", UI.DISPLAY, false, function() HP.add(h, i, 5) self:changed() end)
        local mx = minusX + sideW + 8
        local mw = plusX - 8 - mx
        -- Its name, tapped to rename it; with several, each its own reset beside it.
        local name = HP.nameOf(h, i)
        local nameW = n > 1 and mw - 88 or mw
        c:text(mx, py + pad, nameW - 4, 36, name, c:fit(name, nameW - 8, { UI.UI, UI.BUTTON, UI.TILE }),
            { align = n > 1 and "left" or nil })
        c:hot(mx, py + pad - 4, nameW, 44, function() self:rename(i) end)
        if n > 1 then
            UI.key(c, mx + mw - 84, py + pad, 84, 36, "RESET", false, function() HP.resetOne(h, i) self:changed() end)
        end
        local numTop = py + pad + 36
        local numH = py + pad + mh - numTop
        local v = tostring(h.value[i])
        local size = c:fit(v, mw, n > 2 and { UI.LARGE, UI.DISPLAY } or { UI.HUGE, UI.LARGE, UI.DISPLAY })
        c:text(mx, numTop, mw, numH, v, math.min(size, numH * 1.25))
        UI.key(c, mx, fiveY + (fiveH - 44) / 2, mw, 44, "START " .. h.start[i], false,
            function() HP.nextStart(h, i) self:changed() end)
    end
    if n == 1 then
        local line = HP.changesLine(h)
        c:text(m, barY - 112, W - 2 * m, 30, "CHANGES", UI.BUTTON)
        c:text(m, barY - 80, W - 2 * m, 40, line, c:fit(line, W - 2 * m, { UI.UI, UI.BUTTON }),
            { regular = #h.change == 0 })
    end
    local NEXT = { "TWO", "THREE", "ONE" }
    UI.bottomBar(c, NEXT[n], function()
        h.shown = h.shown % HP.COUNTERS + 1
        self:changed()
    end, "RESET", function()
        HP.reset(h)
        self:changed()
    end, true)
end

return HpScreen
