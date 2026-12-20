--[[--
Clocks and tracks, as CrossDeck draws them: a band each, the picture on the
left (a clock) or across (a track's ten boxes), its name and state, and its
moves: - and + SLICE for a clock (tapping the clock adds a slice too), -,
MARK and ROLL for a track. EDIT swaps the moves for its name, its size or
rank, and X to remove it.
--]]--

local Clocks = require("crossdeck/clocks")
local UI = require("crossdeck/ui")

local ClocksScreen = UI.Canvas:extend{ name = "crossdeck_clocks", editing = false }

function ClocksScreen:changed()
    if self.save then self.save() end
    self:refresh()
end

function ClocksScreen:draw(c)
    local list = self.state.clocks
    local m, W = UI.MARGIN, c.W
    UI.header(c, "CLOCKS")
    local barY = c.H - UI.BAR_H - 12
    local top, gap = 88, 10
    -- CrossDeck's bands are 150 tall; on a shorter screen four still fit.
    local addH = #list < Clocks.MAX and 52 + gap or 0
    local bandH = math.min(150, (barY - 12 - top - addH - (Clocks.MAX - 1) * gap) / Clocks.MAX)
    local k = bandH / 150
    local rowH = 46 * math.max(k, 0.85)
    for i, t in ipairs(list) do
        local y = top + (i - 1) * (bandH + gap)
        local bx, bw = m, W - 2 * m
        local clock = t.kind == "clock"
        local radius = math.floor((bandH - 26) / 2)
        local left = clock and bx + 14 + 2 * radius + 14 or bx + 14
        c:stroke(bx, y, bw, bandH, 2, UI.BLACK, 12)
        c:text(left, y + 8 * k, bx + bw - 14 - left, 34 * k, Clocks.name(t), UI.UI * math.max(k, 0.85),
            { align = "left" })
        local status = Clocks.status(t)
        if clock then
            -- The clock itself is a + SLICE.
            c:clockFace(bx + 14 + radius, y + bandH / 2, radius, t.size, t.filled)
            if not self.editing then
                c:hot(bx, y, 2 * radius + 28, bandH, function()
                    if Clocks.tick(t, 1) then self:changed() end
                end, true)
            end
            c:text(left, y + 40 * k, bx + bw - 14 - left, 28 * k, status, UI.BUTTON * math.max(k, 0.85),
                { align = "left" })
        else
            c:trackBoxes(bx + 14, y + 46 * k, bw - 28, 34 * k, t.filled)
            local sw = c:textWidth(status, UI.BUTTON)
            c:text(bx + bw - 14 - sw, y + 8 * k, sw, 34 * k, status, UI.BUTTON, { align = "right" })
        end
        local rx = clock and left or bx + 14
        local rw = bx + bw - 14 - rx
        local ry = y + bandH - rowH - 12 * k
        if self.editing then
            -- Name, size and remove.
            local xw = 52
            local nw = (rw - xw - 16) / 2
            UI.key(c, rx, ry, nw, rowH, Clocks.name(t), false, function() Clocks.cycleName(t) self:changed() end)
            UI.key(c, rx + nw + 8, ry, nw, rowH, Clocks.sizeLabel(t), false,
                function() Clocks.cycleSize(t) self:changed() end)
            UI.key(c, rx + rw - xw, ry, xw, rowH, "X", true, function()
                Clocks.remove(list, i)
                if #list == 0 then self.editing = false end
                self:changed()
            end)
        else
            local lw = 64
            UI.key(c, rx, ry, lw, rowH, "-", false, function() if Clocks.tick(t, -1) then self:changed() end end)
            if clock then
                UI.key(c, rx + lw + 8, ry, rw - lw - 8, rowH, Clocks.isFull(t) and "FULL" or "+ SLICE", true,
                    function() if Clocks.tick(t, 1) then self:changed() end end)
            else
                local half = (rw - lw - 16) / 2
                UI.key(c, rx + lw + 8, ry, half, rowH, "MARK", true,
                    function() if Clocks.tick(t, 1) then self:changed() end end)
                UI.key(c, rx + rw - half, ry, half, rowH, "ROLL", false,
                    function() Clocks.progressRoll(t) self:changed() end)
            end
        end
    end
    if #list < Clocks.MAX then
        local y = top + #list * (bandH + gap)
        local half = (W - 2 * m - 10) / 2
        UI.key(c, m, y, half, 52, "+ CLOCK", false, function() Clocks.add(list, "clock") self:changed() end)
        UI.key(c, W - m - half, y, half, 52, "+ TRACK", false, function() Clocks.add(list, "track") self:changed() end)
    end
    if #list == 0 then
        c:para(m, top + 90, W - 2 * m, 140,
            "A clock fills slice by slice until its event happens. A track is Ironsworn's progress: "
            .. "MARK it as you go, ROLL when you try to finish.", UI.BUTTON, { align = "center" })
    end
    UI.bottomBar(c, self.editing and "DONE" or "EDIT", function()
        self.editing = not self.editing and #list > 0
        self:refresh()
    end, "CLOSE", function() self:onClose() end, true)
end

return ClocksScreen
