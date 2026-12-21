--[[--
A Cairn region as a pointcrawl map. Under the title, the day, watch and
weather. The map shows every point (H the Heart; S settlement, W waypoint,
C curiosity, L lair, D dungeon once visited, ? before; solid where the party
has been, ringed where it is) and every path it knows (thick roads, thinner
trails, thin wilderness routes; dashed when hidden, crossed when
conditional) with the watches each takes. Tap a point to read about it and
the way there; tap the card to write a note on it.

The Wilderness Actions take a watch each, with its event, on the Time tool:
TRAVEL along a known path (weather and getting lost can make it longer),
EXPLORE (a location or feature, and maybe hidden paths), SUPPLY (forage for
rations) and MAKE CAMP (eat a ration each and rest). INFO tells the region's
name, people and faction, and draws a new region.
--]]--

local A = require("crossdeck/cairn/actions")
local O = require("crossdeck/cairn/oracle")
local R = require("crossdeck/cairn/region")
local T = require("crossdeck/cairn/time")
local UI = require("crossdeck/ui")
local UIManager = require("ui/uimanager")

local Screen = UI.Canvas:extend{ name = "crossdeck_cairn_region" }

function Screen:changed()
    if self.save then self.save() end
    self:refresh()
end

function Screen:g() return self.state.cairn.region end

function Screen:newRegion()
    self.state.cairn.region = R.new()
    self.selected, self.note = nil, nil
    self:changed()
end

-- Runs a wilderness action and shows what happened.
function Screen:act(fn, ...)
    local line, why = fn(self.state.cairn, ...)
    self.note = line or why
    self.selected = nil
    self:changed()
end

function Screen:showInfo()
    local TextViewer = require("ui/widget/textviewer")
    local viewer
    local legend = "\n\nTHE MAP\nH the Heart, S settlement, W waypoint, C curiosity, L lair, D dungeon; ? not yet visited. "
        .. "Solid: visited; ringed: you are here. Thick lines are roads, thinner ones trails, thin ones wilderness "
        .. "routes; dashed: a hidden path you found; crossed: conditional. The number on a path is the watches it takes."
    viewer = TextViewer:new{
        title = "Region",
        text = R.infoText(self:g()) .. legend,
        buttons_table = { {
            { text = "New region", callback = function()
                local ConfirmBox = require("ui/widget/confirmbox")
                UIManager:show(ConfirmBox:new{ text = "Draw a new region? This map and its notes will be gone.",
                    ok_text = "New region", ok_callback = function()
                        UIManager:close(viewer)
                        self:newRegion()
                    end })
            end },
            { text = "Close", callback = function() UIManager:close(viewer) end },
        } },
    }
    UIManager:show(viewer)
end

function Screen:editNote(i)
    local p = self:g().points[i]
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = "Note: " .. (p.visited and p.name or "this place"),
        input = p.note or "",
        allow_newline = true,
        buttons = { {
            { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Save", is_enter_default = true, callback = function()
                local t = dialog:getInputText()
                p.note = t ~= "" and t or nil
                UIManager:close(dialog)
                self:changed()
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

-- ---- drawing the map ----------------------------------------------------------------

local ROUTE_W = { 5, 3, 1.5 }

--- Draws region g in the box: `small` for the menu's tile (no letters or
-- numbers). Returns where each point was drawn.
local function drawRegion(c, g, x, y, w, h, small, selected)
    local pad = small and 6 or 26
    local function at(p) return x + pad + p.x * (w - 2 * pad), y + pad + p.y * (h - 2 * pad) end
    local where = {}
    for _, p in ipairs(g.paths) do
        local a, b = g.points[p.a], g.points[p.b]
        if R.known(p) and a.seen and b.seen then
            local x1, y1 = at(a)
            local x2, y2 = at(b)
            local lw = small and math.max(1, ROUTE_W[p.route] / 2) or ROUTE_W[p.route]
            c:line(x1, y1, x2, y2, lw, UI.BLACK, p.kind == "hidden" and { 6, 5 } or nil)
            local mx, my = (x1 + x2) / 2, (y1 + y2) / 2
            if p.kind == "conditional" and not small then
                -- Two short strokes across the path.
                local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
                local nx, ny = -(y2 - y1) / len * 9, (x2 - x1) / len * 9
                local tx, ty = (x2 - x1) / len * 16, (y2 - y1) / len * 16
                for _, s in ipairs({ -1, 1 }) do
                    c:line(mx + s * tx - nx, my + s * ty - ny, mx + s * tx + nx, my + s * ty + ny, 2, UI.BLACK)
                end
            end
            if not small then
                c:disc(mx, my, 11, UI.WHITE)
                c:text(mx - 11, my - 11, 22, 22, tostring(R.watches(p)), UI.TILE)
            end
        end
    end
    for i, p in ipairs(g.points) do
        if p.seen then
            local px, py = at(p)
            local r = small and 5 or 17
            if i == g.at then
                c:disc(px, py, r + (small and 3 or 8), UI.BLACK)
                c:disc(px, py, r + (small and 1.5 or 5), UI.WHITE)
            elseif i == selected then
                c:disc(px, py, r + 5, UI.GREY)
                c:disc(px, py, r + 3, UI.WHITE)
            end
            c:disc(px, py, r, UI.BLACK)
            if not p.visited then c:disc(px, py, r - (small and 1.5 or 3), UI.WHITE) end
            if not small then
                local letter = (p.visited or p.type == "heart") and R.LETTERS[p.type] or "?"
                c:text(px - r, py - r, 2 * r, 2 * r, letter, UI.BUTTON, { color = p.visited and UI.WHITE or UI.BLACK })
                if p.note then c:disc(px + r * 0.8, py - r * 0.8, 5, UI.BLACK) end
            end
            where[i] = { px, py }
        end
    end
    return where
end

--- The menu tile's picture: the region so far, or three points and two paths.
function Screen.thumbnail(c, g, x, y, size)
    c:stroke(x + size * 0.05, y + size * 0.05, size * 0.9, size * 0.9, 1.5, UI.BLACK, 8)
    if g then
        drawRegion(c, g, x + size * 0.05, y + size * 0.05, size * 0.9, size * 0.9, true)
        return
    end
    local pts = { { 0.25, 0.7 }, { 0.5, 0.3 }, { 0.78, 0.62 } }
    for i = 1, 2 do
        c:line(x + pts[i][1] * size, y + pts[i][2] * size, x + pts[i + 1][1] * size, y + pts[i + 1][2] * size,
            2, UI.BLACK)
    end
    for _, p in ipairs(pts) do c:disc(x + p[1] * size, y + p[2] * size, size * 0.07, UI.BLACK) end
end

-- ---- the screen ---------------------------------------------------------------------

function Screen:info(c, x, y, w, h)
    local g = self:g()
    UI.storyCard(c, x, y, w, h)
    local ix, iw = x + 16, w - 32
    local i = self.selected or g.at
    local p = g.points[i]
    local known = p.visited or p.type == "heart"
    local head = (known and (O.PLACE_NAMES[p.type] .. (p.type == "heart" and (" (" .. O.PLACE_NAMES[p.base]:lower() .. ")") or ""))
        or "Not yet visited") .. (i == g.at and ", you are here" or "") .. "  \u{00B7}  tap for a note"
    c:text(ix, y + 10, iw, 20, head, UI.TILE, { align = "left", color = UI.GREY, regular = true })
    local name = known and p.name or "Somewhere unknown"
    c:text(ix, y + 30, iw, 32, name, c:fit(name, iw, { UI.UI, UI.BUTTON }), { align = "left" })
    local lines = {}
    if known then table.insert(lines, p.kind .. ", " .. p.feature:lower() .. ".") end
    if p.note then table.insert(lines, "Note: " .. p.note) end
    if self.note and not self.selected then
        table.insert(lines, self.note)
    elseif i == g.at then
        table.insert(lines, "Tap a point to see the way there.")
    else
        local path = R.route(g, i)
        if path then
            table.insert(lines, R.pathLine(path) .. ". " .. path.feature .. "."
                .. (path.kind == "conditional" and (" Conditional: " .. path.condition:lower() .. ".") or "")
                .. (R.LOST[path.route] > 0 and (" Lost on " .. R.LOST[path.route] .. "-in-6.") or ""))
        else
            table.insert(lines, "No known path from where you are.")
        end
    end
    local text = table.concat(lines, " ")
    local room = h - 72
    local s = UI.BUTTON
    if c:para(ix, y + 64, iw, nil, text, s, { measure = true }) > room then s = UI.TILE end
    c:para(ix, y + 64, iw, room, text, s)
    c:hot(x, y, w, h, function() self:editNote(i) end)
end

function Screen:draw(c)
    local g = self:g()
    local cairn = self.state.cairn
    local m, W = UI.MARGIN, c.W
    local t = cairn.time
    UI.header(c, "REGION", T.when(t) .. (t.weather and (", " .. t.weather:lower()) or ""))
    local barY = c.H - UI.BAR_H - 12
    if not g then
        c:text(0, 200, W, 60, "No region yet", UI.DISPLAY)
        c:para(m + 20, 270, W - 2 * m - 40, 160,
            "NEW draws one the Cairn way: a Heart and three to eight points of interest, joined by roads, trails and wilderness paths, some hidden.",
            UI.BUTTON, { align = "center" })
        UI.bottomBar(c, nil, nil, "NEW", function() self:newRegion() end, true)
        return
    end
    local infoH, keyH, gap = 150, 46, 8
    local keysY = barY - 10 - keyH
    local infoY = keysY - 10 - infoH
    local mapY, mapH = 84, infoY - 6 - 84
    local where = drawRegion(c, g, m, mapY, W - 2 * m, mapH, false, self.selected)
    for i, pt in pairs(where) do
        c:hot(pt[1] - 26, pt[2] - 26, 52, 52, function()
            self.selected = i ~= g.at and i or nil
            self.note = nil
            self:refresh()
        end)
        if i == g.at then c.defaultFocus = { x = pt[1] - 26, y = pt[2] - 26 } end
    end
    self:info(c, m, infoY, W - 2 * m, infoH)
    -- The other wilderness actions.
    local kw = (W - 2 * m - 2 * gap) / 3
    UI.key(c, m, keysY, kw, keyH, "EXPLORE", false, function() self:act(A.explore) end)
    UI.key(c, m + kw + gap, keysY, kw, keyH, "SUPPLY", false, function() self:act(A.supply) end)
    UI.key(c, m + 2 * (kw + gap), keysY, kw, keyH, "MAKE CAMP", false, function() self:act(A.makeCamp) end)
    local canGo = self.selected and R.route(g, self.selected) ~= nil
    UI.bottomBar(c, "INFO", function() self:showInfo() end, "TRAVEL", function()
        self:act(A.travel, self.selected)
    end, canGo)
end

return Screen
