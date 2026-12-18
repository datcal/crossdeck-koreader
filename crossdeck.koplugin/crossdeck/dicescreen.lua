--[[--
Dice, as CrossDeck draws it: a row of die kinds to add, the total, the tray
of rolled dice (tap one to take it away), the earlier totals, then back,
clear and roll.
--]]--

local Dice = require("crossdeck/dice")
local UI = require("crossdeck/ui")

local DiceScreen = UI.Canvas:extend{
    name = "crossdeck_dice",
    -- state: the plugin's saved table; state.dice is the bag.
    -- save: called after every change.
}

local function changed(self)
    if self.save then self.save() end
    self:refresh()
end

-- A die with a number in it. The triangle's middle sits low.
local function die(c, x, y, size, kind, text)
    c:icon(Dice.NAMES[kind + 1], x, y, size, size)
    local drop = kind == 0 and size * 0.12 or 0
    local s = size >= 80 and UI.DISPLAY or size >= 56 and UI.UI or UI.BUTTON
    if kind == 0 then s = math.floor(s * 0.85) end
    c:text(x, y + drop, size, size, text, s)
end

function DiceScreen:draw(c)
    local d = self.state.dice
    local m = UI.MARGIN
    local W, H = c.W, c.H
    UI.header(c, "DICE", #d.pick > 0 and (#d.pick .. " DICE") or nil)

    -- The kinds: tap to add one.
    local counts = Dice.counts(d)
    local kinds = #Dice.NAMES
    local cellW = math.min(64, (W - 2 * m - (kinds - 1) * 6) / kinds)
    local gap = (W - 2 * m - kinds * cellW) / (kinds - 1)
    local cellY, cellH = 96, 86
    for k = 0, kinds - 1 do
        local x = m + k * (cellW + gap)
        c:fill(x, cellY, cellW, cellH, UI.WHITE, 10)
        c:stroke(x, cellY, cellW, cellH, 2, UI.BLACK, 10)
        c:icon(Dice.NAMES[k + 1], x + (cellW - 44) / 2, cellY + 8, 44, 44)
        c:text(x, cellY + 56, cellW, 26, Dice.NAMES[k + 1], UI.BUTTON)
        if counts[k] > 0 then
            c:fill(x + cellW - 22, cellY - 8, 28, 28, UI.BLACK, 14)
            c:text(x + cellW - 22, cellY - 8, 28, 28, tostring(counts[k]), UI.TILE, { color = UI.WHITE })
        end
        c:hot(x, cellY, cellW, cellH, function()
            if Dice.add(d, k) then changed(self) end
        end)
    end

    -- The total and what made it.
    local f = Dice.formula(d)
    if #d.pick == 0 then
        c:text(0, 204, W, 60, "Pick some dice", UI.DISPLAY)
        c:text(0, 266, W, 26, "Tap a die above to add it", UI.BUTTON, { regular = true })
    elseif d.rolled then
        c:text(0, 194, W, 72, tostring(Dice.total(d)), UI.LARGE)
        c:text(m, 266, W - 2 * m, 26, f, UI.BUTTON, { regular = true })
    else
        c:text(m, 204, W - 2 * m, 60, f, c:fit(f, W - 2 * m, { UI.DISPLAY, UI.UI }))
        c:text(0, 266, W, 26, "Tap ROLL", UI.BUTTON, { regular = true })
    end

    -- The tray: tap a die to take it away. Four to a row, at CrossDeck's
    -- size when they fit; smaller and six to a row on a short screen.
    local barY = H - UI.BAR_H - 12
    local top, bottom = 306, barY - (#d.totals > 0 and 44 or 12)
    local n = #d.pick
    local perRow, size, step = 4, 96, 16
    local rows = math.ceil(n / perRow)
    if rows > 0 and rows * size + (rows - 1) * step > bottom - top then
        perRow = 6
        rows = math.ceil(n / perRow)
        step = 10
        size = math.min(96, (W - 2 * m - (perRow - 1) * step) / perRow,
            (bottom - top - (rows - 1) * step) / rows)
    end
    local trayH = rows * size + math.max(rows - 1, 0) * step
    local y0 = top + math.max(0, (bottom - top - trayH) / 2)
    for i = 1, n do
        local row = math.floor((i - 1) / perRow)
        local col = (i - 1) % perRow
        local inRow = math.min(perRow, n - row * perRow)
        local rowW = inRow * size + (inRow - 1) * step
        local x = (W - rowW) / 2 + col * (size + step)
        local y = y0 + row * (size + step)
        die(c, x, y, size, d.pick[i], d.rolled and tostring(d.value[i] or "?") or "?")
        c:hot(x, y, size, size, function()
            Dice.remove(d, i)
            changed(self)
        end)
    end

    if #d.totals > 0 then
        local parts = {}
        for i = #d.totals, 1, -1 do table.insert(parts, tostring(d.totals[i])) end
        c:text(m, barY - 40, W - 2 * m, 30, "EARLIER  " .. table.concat(parts, "  "), UI.BUTTON)
    end

    UI.bottomBar(c, "CLEAR", function()
        Dice.clear(d)
        changed(self)
    end, "ROLL", function()
        Dice.roll(d)
        changed(self)
    end, #d.pick > 0)
end

return DiceScreen
