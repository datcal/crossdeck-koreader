--[[--
Map Crawl, as CrossDeck draws it: the kind of map and how much of it is
seen, the grid (grey dark squares, dotted ones you can reach, marks for what
is found, solid walls and peaks, where you stand framed), the square tapped
described under it, then New dungeon and New wilds (each tapped twice, since
the map so far would be lost).
--]]--

local Map = require("crossdeck/mapcrawl")
local UI = require("crossdeck/ui")
local Blitbuffer = require("ffi/blitbuffer")

local MapScreen = UI.Canvas:extend{ name = "crossdeck_map", armed = 0 }

local LIGHT = Blitbuffer.COLOR_LIGHT_GRAY

function MapScreen:onInit()
    local m = self.state.map
    self.infoX, self.infoY = m.x, m.y
end

function MapScreen:changed()
    if self.save then self.save() end
    self:refresh()
end

-- A lit square is stepped onto (or, blocked, only described); a dark one
-- next to you is lit; anything else does nothing.
function MapScreen:tap(x, y)
    local m = self.state.map
    self.armed = 0
    if Map.lit(m, x, y) then
        self.infoX, self.infoY = x, y
        Map.tapAt(m, x, y)
        return self:changed()
    end
    if not Map.tapAt(m, x, y) then return self:refresh() end
    self.infoX, self.infoY = x, y
    self:changed()
end

function MapScreen:newMap(mode)
    -- Twice to start over: the map so far would be lost.
    if self.armed ~= mode + 1 then
        self.armed = mode + 1
        return self:refresh()
    end
    self.armed = 0
    self.state.map = Map.new(mode)
    self.infoX, self.infoY = self.state.map.x, self.state.map.y
    self:changed()
end

function MapScreen:draw(c)
    local m = self.state.map
    local mg, W, H = UI.MARGIN, c.W, c.H
    local y = UI.storyTitle(c, "Map Crawl")
    -- What kind of map, and how much of it is seen.
    UI.smallLabel(c, mg, y, W / 2, m.mode == 1 and "WILDS" or "DUNGEON")
    c:text(W / 2, y - 4, W / 2 - mg, 26, Map.litCount(m) .. " explored", UI.BUTTON, { align = "right", regular = true })
    y = y + 30

    -- The grid, as large as fits between the label and the box under it.
    local buttonsTop = H - 18 - 52
    local infoH = 96
    local gridBottom = buttonsTop - 12 - infoH - 12
    local cell = math.floor(math.min((W - 2 * mg) / Map.COLS, (gridBottom - y) / Map.ROWS))
    local gw, gh = cell * Map.COLS, cell * Map.ROWS
    local gx, gy = math.floor((W - gw) / 2), y
    for r = 0, Map.ROWS - 1 do
        for col = 0, Map.COLS - 1 do
            local cx, cy = gx + col * cell, gy + r * cell
            if not Map.lit(m, col, r) then
                if Map.reachable(m, col, r) then
                    -- Dark but next to you: white, with a dotted edge, to say "tap".
                    for k = 4, cell - 5, 6 do
                        c:fill(cx + k, cy + 4, 3, 2, UI.BLACK)
                        c:fill(cx + k, cy + cell - 6, 3, 2, UI.BLACK)
                        c:fill(cx + 4, cy + k, 2, 3, UI.BLACK)
                        c:fill(cx + cell - 6, cy + k, 2, 3, UI.BLACK)
                    end
                else
                    c:fill(cx, cy, cell, cell, LIGHT)
                end
            elseif Map.blocked(m, col, r) then
                c:fill(cx, cy, cell, cell, UI.BLACK)
            else
                local icon = Map.kindOf(m.mode, Map.cellAt(m, col, r) - 1)[4]
                if icon then
                    local s = math.min(32, cell * 0.6)
                    c:icon("map/" .. icon, cx + (cell - s) / 2, cy + (cell - s) / 2, s, s)
                end
            end
            c:hot(cx, cy, cell, cell, function() self:tap(col, r) end)
            if col == m.x and r == m.y then c.defaultFocus = { x = cx, y = cy } end
        end
    end
    -- Grid lines over it all, then where you stand.
    for col = 0, Map.COLS do c:fill(gx + col * cell - (col == Map.COLS and 1 or 0), gy, 1, gh, UI.BLACK) end
    for r = 0, Map.ROWS do c:fill(gx, gy + r * cell - (r == Map.ROWS and 1 or 0), gw, 1, UI.BLACK) end
    c:stroke(gx - 2, gy - 2, gw + 4, gh + 4, 2, UI.BLACK)
    c:stroke(gx + m.x * cell + 2, gy + m.y * cell + 2, cell - 4, cell - 4, 4, UI.BLACK)
    local ix, iy = self.infoX, self.infoY
    if (ix ~= m.x or iy ~= m.y) and Map.lit(m, ix, iy) then
        -- The square described below, when it is not where you stand.
        c:stroke(gx + ix * cell + 5, gy + iy * cell + 5, cell - 10, cell - 10, 2,
            Map.blocked(m, ix, iy) and UI.WHITE or UI.BLACK)
    end

    -- What is here.
    local boxY = gridBottom + 12
    UI.storyCard(c, mg, boxY, W - 2 * mg, infoH)
    if Map.lit(m, ix, iy) then
        local k = Map.kindOf(m.mode, Map.cellAt(m, ix, iy) - 1)
        c:text(mg + 18, boxY + 16, W - 2 * mg - 36, 32, k[1], UI.UI, { align = "left" })
        c:text(mg + 18, boxY + 50, W - 2 * mg - 36, 28, k[5][Map.detailAt(m, ix, iy) % Map.DETAILS + 1], UI.BUTTON,
            { align = "left", regular = true })
    end

    -- Start over, as a dungeon or as wilds.
    local bw = (W - 2 * mg - 12) / 2
    UI.storyButton(c, mg, buttonsTop, bw, 52, self.armed == 1 and "Tap again" or "New dungeon", self.armed == 1,
        function() self:newMap(0) end)
    UI.storyButton(c, mg + bw + 12, buttonsTop, bw, 52, self.armed == 2 and "Tap again" or "New wilds",
        self.armed == 2, function() self:newMap(1) end)
end

return MapScreen
