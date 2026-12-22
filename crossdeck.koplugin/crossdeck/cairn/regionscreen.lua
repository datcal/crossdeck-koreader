--[[--
A Cairn region as a pointcrawl map, and the dungeons in it.

The region: under the title, the day, watch and weather. The map shows
every point (H the Heart; S settlement, W waypoint, C curiosity, L lair, D
dungeon once visited, ? before; » a way out to the next region; solid where
the party has been, ringed where it is) and every path it knows (thick
roads, thinner trails, thin wilderness routes; dashed when hidden, crossed
when conditional) with the watches each takes. Tap a point to read about it
and the way there; tap the card to write a note on it. The Wilderness
Actions take a watch each, with its event: TRAVEL along a known path (a way
out leads into the next region), EXPLORE (a location or feature; on the Die
of Fate's 4+ hidden paths and a new place, or a way out), SUPPLY and CAMP.
At a dungeon, ENTER goes in. INFO tells the region's name, people and
faction, and draws a new realm.

A dungeon: its rooms by number, those the party knows of (filled once
entered). Tap a room for the way there and MOVE to go (a turn; a new room
calls for a Dungeon Events roll, and a trap may spring); SEARCH, REST and
LIGHT take a turn each; MONSTER, in a Monster room, meets its monster;
LEAVE walks back to the entrance (room 1, EXIT on the map) and out. INFO tells its history. The card
under the map says WHAT'S HERE (the room's prompts from Cairn's Dungeon
tables, to interpret) and the EVENT this turn, if any, and what it asks:
Exhaustion's choices take the keys' place until one is made.

An Encounter, here or in the wilds, opens the encounter card
(cairn/encounterscreen.lua); while it waits, ENCOUNTER shows it again.
--]]--

local A = require("crossdeck/cairn/actions")
local Dg = require("crossdeck/cairn/dungeon")
local E = require("crossdeck/cairn/encounter")
local EncounterScreen = require("crossdeck/cairn/encounterscreen")
local O = require("crossdeck/cairn/oracle")
local R = require("crossdeck/cairn/region")
local Run = require("crossdeck/cairn/run")
local T = require("crossdeck/cairn/time")
local UI = require("crossdeck/ui")
local UIManager = require("ui/uimanager")

local Screen = UI.Canvas:extend{ name = "crossdeck_cairn_region" }

function Screen:changed()
    if self.save then self.save() end
    self:refresh()
end

function Screen:run() return self.state.cairn end
function Screen:g() return Run.region(self.state.cairn) end

function Screen:newRealm()
    A.newRegion(self:run())
    self.selected, self.note = nil, nil
    self:changed()
end

-- Runs an action and shows what happened; a new encounter opens its card.
function Screen:act(fn, ...)
    local before = self:run().encounter
    local line, why = fn(self:run(), ...)
    self.note = line or why
    self.selected = nil
    self:changed()
    local enc = self:run().encounter
    if enc and enc ~= before then EncounterScreen.open(self) end
end

function Screen:showEncounter() EncounterScreen.open(self) end

-- The settlement's market: a watch passes, then the Marketplace opens for
-- the party (the Character tool's, for whoever is shown there).
function Screen:market()
    if #self:run().party == 0 then
        self.note = "No characters to buy anything."
        return self:changed()
    end
    local before = self:run().encounter
    local line, why = A.resupply(self:run())
    self.note = line or why
    self:changed()
    if not line then return end
    local enc = self:run().encounter
    if enc and enc ~= before then return EncounterScreen.open(self) end
    local CS = require("crossdeck/cairn/characterscreen")
    local region = self
    local proxy = setmetatable({ state = self.state }, { __index = CS })
    function proxy.changed(p)
        if p.note then region.note = p.note p.note = nil end
        region:changed()
    end
    proxy:market()
end

local function viewer(title, text, buttons)
    local TextViewer = require("ui/widget/textviewer")
    local v
    local row = {}
    for _, b in ipairs(buttons or {}) do
        table.insert(row, { text = b[1], callback = function() b[2](function() UIManager:close(v) end) end })
    end
    table.insert(row, { text = "Close", callback = function() UIManager:close(v) end })
    v = TextViewer:new{ title = title, text = text, buttons_table = { row } }
    UIManager:show(v)
end

function Screen:showInfo()
    local legend = "\n\nTHE MAP\nH the Heart, S settlement, W waypoint, C curiosity, L lair, D dungeon; ? not yet visited; "
        .. "» a way out, into the next region. Solid: visited; ringed: you are here. Thick lines are roads, thinner "
        .. "ones trails, thin ones wilderness routes; dashed: a hidden path you found; crossed: conditional. The "
        .. "number on a path is the watches it takes.\n\nEXPLORE finds a location or feature; on the Die of Fate's 4 "
        .. "or more, the hidden paths from here and a new place nearby too (up to " .. R.MAX_POINTS .. "), or, when the "
        .. "region is full or you are at its edge, a way out."
    local run = self:run()
    local realm = ""
    if #run.realm > 1 then
        local names = {}
        for i, g in ipairs(run.realm) do table.insert(names, (i == run.at and "\u{2713} " or "") .. g.info.name) end
        realm = "\n\nREGIONS WALKED\n" .. table.concat(names, "\n")
    end
    viewer("Region", R.infoText(self:g()) .. realm .. legend, { { "New realm", function(close)
        local ConfirmBox = require("ui/widget/confirmbox")
        UIManager:show(ConfirmBox:new{ text = "Draw a new region? Every region of this run, its dungeons and notes will be gone.",
            ok_text = "New region", ok_callback = function()
                close()
                self:newRealm()
            end })
    end } })
end

function Screen:editNote(target, title)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = "Note: " .. title,
        input = target.note or "",
        allow_newline = true,
        buttons = { {
            { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Save", is_enter_default = true, callback = function()
                local t = dialog:getInputText()
                target.note = t ~= "" and t or nil
                UIManager:close(dialog)
                self:changed()
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

-- ---- drawing a map --------------------------------------------------------------------

local ROUTE_W = { 5, 3, 1.5 }

-- Draws nodes and paths in the box. o: show(i), showPath(p), width(p),
-- label(i) (letter or number), filled(i), pathLabel(p), at, selected, small, r.
-- Returns where each node was drawn.
local function drawMap(c, nodes, paths, x, y, w, h, o)
    local pad = o.small and 6 or 24
    local function at(p) return x + pad + p.x * (w - 2 * pad), y + pad + p.y * (h - 2 * pad) end
    local where = {}
    for _, p in ipairs(paths) do
        if o.showPath(p) then
            local x1, y1 = at(nodes[p.a])
            local x2, y2 = at(nodes[p.b])
            c:line(x1, y1, x2, y2, o.width(p), UI.BLACK, p.kind == "hidden" and { 6, 5 } or nil)
            local mx, my = (x1 + x2) / 2, (y1 + y2) / 2
            if p.kind == "conditional" and not o.small then
                local len = math.max(1, math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2))
                local nx, ny = -(y2 - y1) / len * 9, (x2 - x1) / len * 9
                local tx, ty = (x2 - x1) / len * 16, (y2 - y1) / len * 16
                for _, s in ipairs({ -1, 1 }) do
                    c:line(mx + s * tx - nx, my + s * ty - ny, mx + s * tx + nx, my + s * ty + ny, 2, UI.BLACK)
                end
            end
            local label = not o.small and o.pathLabel and o.pathLabel(p)
            if label then
                c:disc(mx, my, 11, UI.WHITE)
                c:text(mx - 11, my - 11, 22, 22, label, UI.TILE)
            end
        end
    end
    for i, p in ipairs(nodes) do
        if o.show(i) then
            local px, py = at(p)
            local r = o.small and 5 or o.r
            if i == o.at then
                c:disc(px, py, r + (o.small and 3 or 8), UI.BLACK)
                c:disc(px, py, r + (o.small and 1.5 or 5), UI.WHITE)
            elseif i == o.selected then
                c:disc(px, py, r + 5, UI.GREY)
                c:disc(px, py, r + 3, UI.WHITE)
            end
            local filled = o.filled(i)
            c:disc(px, py, r, UI.BLACK)
            if not filled then c:disc(px, py, r - (o.small and 1.5 or 3), UI.WHITE) end
            if not o.small then
                c:text(px - r, py - r, 2 * r, 2 * r, o.label(i), r < 15 and UI.TILE or UI.BUTTON,
                    { color = filled and UI.WHITE or UI.BLACK })
                if p.note then c:disc(px + r * 0.8, py - r * 0.8, 5, UI.BLACK) end
                local tag = o.tag and o.tag(i)
                if tag then
                    -- A black tab under the point: "EXIT".
                    local tw = c:textWidth(tag, UI.TILE) + 12
                    c:fill(px - tw / 2, py + r + 4, tw, 20, UI.BLACK, 4)
                    c:text(px - tw / 2, py + r + 4, tw, 20, tag, UI.TILE, { color = UI.WHITE })
                end
            end
            where[i] = { px, py }
        end
    end
    return where
end

local function regionOpts(g, small, selected)
    return {
        small = small, at = g.at, selected = selected, r = #g.points > 12 and 14 or 17,
        show = function(i) return g.points[i].seen end,
        showPath = function(p) return R.known(p) and g.points[p.a].seen and g.points[p.b].seen end,
        width = function(p) return small and math.max(1, ROUTE_W[p.route] / 2) or ROUTE_W[p.route] end,
        filled = function(i) return g.points[i].visited end,
        label = function(i)
            local p = g.points[i]
            return (p.visited or p.type == "heart" or p.type == "edge") and R.LETTERS[p.type] or "?"
        end,
        -- With many points, only the ways from here (and to the one chosen) say how long they take.
        pathLabel = function(p)
            if #g.points > 10 and p.a ~= g.at and p.b ~= g.at and p.a ~= selected and p.b ~= selected then return nil end
            return tostring(R.watches(p))
        end,
    }
end

local function dungeonOpts(d, selected)
    return {
        at = d.at, selected = selected, r = #d.rooms > 12 and 14 or 17,
        show = function(i) return Dg.seen(d, i) end,
        showPath = function(p) return Dg.known(p) and (d.rooms[p.a].visited or d.rooms[p.b].visited) end,
        width = function() return 3 end,
        filled = function(i) return d.rooms[i].visited end,
        label = function(i) return tostring(i) end,
        tag = function(i) return d.rooms[i].entrance and "EXIT" or nil end,
    }
end

--- The menu tile's picture: the region so far, or three points and two paths.
function Screen.thumbnail(c, g, x, y, size)
    c:stroke(x + size * 0.05, y + size * 0.05, size * 0.9, size * 0.9, 1.5, UI.BLACK, 8)
    if g then
        drawMap(c, g.points, g.paths, x + size * 0.05, y + size * 0.05, size * 0.9, size * 0.9, regionOpts(g, true))
        return
    end
    local pts = { { 0.25, 0.7 }, { 0.5, 0.3 }, { 0.78, 0.62 } }
    for i = 1, 2 do
        c:line(x + pts[i][1] * size, y + pts[i][2] * size, x + pts[i + 1][1] * size, y + pts[i + 1][2] * size,
            2, UI.BLACK)
    end
    for _, p in ipairs(pts) do c:disc(x + p[1] * size, y + p[2] * size, size * 0.07, UI.BLACK) end
end

-- ---- the card under the map -----------------------------------------------------------

local function card(c, x, y, w, h, head, name, text, fn)
    UI.storyCard(c, x, y, w, h)
    local ix, iw = x + 16, w - 32
    c:text(ix, y + 10, iw, 20, head, UI.TILE, { align = "left", color = UI.GREY, regular = true })
    c:text(ix, y + 30, iw, 32, name, c:fit(name, iw, { UI.UI, UI.BUTTON }), { align = "left" })
    local room = h - 72
    local s = UI.BUTTON
    if c:para(ix, y + 64, iw, nil, text, s, { measure = true }) > room then s = UI.TILE end
    c:para(ix, y + 64, iw, room, text, s)
    if fn then c:hot(x, y, w, h, fn) end
end

function Screen:regionCard(c, x, y, w, h)
    local g = self:g()
    local i = self.selected or g.at
    local p = g.points[i]
    local known = p.visited or p.type == "heart" or p.type == "edge"
    local kind = p.type == "edge" and ("Way out, " .. p.side .. (p.to and "" or ", to a new region"))
        or known and (O.PLACE_NAMES[p.type] .. (p.type == "heart" and (" (" .. O.PLACE_NAMES[p.base]:lower() .. ")") or ""))
        or "Not yet visited"
    local head = kind .. (i == g.at and ", you are here" or "") .. "  \u{00B7}  tap for a note"
    local lines = {}
    if known and p.type ~= "edge" then table.insert(lines, p.kind .. ", " .. p.feature:lower() .. ".") end
    if p.type == "dungeon" and p.dungeon then table.insert(lines, #p.dungeon.rooms .. " rooms.") end
    if p.note then table.insert(lines, "Note: " .. p.note) end
    if self.note and not self.selected then
        table.insert(lines, self.note)
    elseif i == g.at then
        table.insert(lines, p.type == "dungeon" and "ENTER goes in. Tap a point to see the way there."
            or "Tap a point to see the way there.")
    else
        local path = R.route(g, i)
        if path then
            table.insert(lines, R.pathLine(path) .. ". " .. path.feature .. "."
                .. (path.kind == "conditional" and (" Conditional: " .. path.condition:lower() .. ".") or "")
                .. (R.LOST[path.route] > 0 and (" Lost on " .. R.LOST[path.route] .. "-in-6.") or ""))
        elseif p.type == "edge" then
            -- A way out is reached from the place its path starts at.
            local from
            for _, q in ipairs(g.paths) do
                if R.known(q) and (q.a == i or q.b == i) then from = g.points[q.a == i and q.b or q.a] end
            end
            table.insert(lines, "Into the next region, " .. p.side .. "."
                .. (from and (" Go to " .. (from.visited and from.name or "the place next to it") .. " first, then TRAVEL.") or ""))
        else
            table.insert(lines, "No known path from where you are.")
        end
    end
    card(c, x, y, w, h, head, known and p.name or "Somewhere unknown", table.concat(lines, " "),
        function() self:editNote(p, known and p.name or "this place") end)
end

-- A section of the dungeon card: a small label, a line in bold, then
-- plain text, within `limit` (cut short past it). Returns its height;
-- draws nothing when `measure`.
local function section(c, x, y, w, label, lead, text, size, measure, limit)
    limit = limit or math.huge
    local h = 20
    if not measure then c:text(x, y, w, 20, label, UI.TILE, { align = "left" }) end
    if lead and lead ~= "" then
        local lh = c:para(x, y + h, w, nil, lead, size, { bold = true, measure = true })
        if not measure and limit - h >= 14 then c:para(x, y + h, w, math.min(lh, limit - h), lead, size, { bold = true }) end
        h = h + lh
    end
    if text and text ~= "" then
        local th = c:para(x, y + h, w, nil, text, UI.TILE, { measure = true })
        if not measure and limit - h >= 14 then c:para(x, y + h, w, math.min(th, limit - h), text, UI.TILE) end
        h = h + th
    end
    return math.min(h, limit)
end

function Screen:dungeonCard(c, x, y, w, h, d)
    local run = self:run()
    local i = self.selected or d.at
    local r = d.rooms[i]
    local head = (r.visited and Dg.roomTitle(r, i) or ("Room " .. i .. ", not yet entered"))
        .. (i == d.at and ", you are here" or "") .. "  \u{00B7}  tap for a note"
    local lead, more = nil, {}
    if r.visited then
        lead = Dg.prompt(r)
        table.insert(more, Dg.hint(d, i))
        if r.type == "monster" and E.cleared(run, r, i) then table.insert(more, "They were fought here.") end
    else
        lead = "Unknown until the party goes in."
    end
    if r.note then table.insert(more, "Note: " .. r.note) end
    if i == d.at and not self.note then
        local out = Dg.wayOut(d)
        if r.entrance then
            table.insert(more, "The way out is here: LEAVE goes back outside.")
        elseif out then
            table.insert(more, "The way out: room 1, " .. #out .. " room" .. (#out == 1 and "" or "s")
                .. " back. LEAVE walks you out.")
        end
    end
    if self.note and not self.selected then
        table.insert(more, self.note)
    elseif i ~= d.at then
        local p = Dg.pathBetween(d, d.at, i)
        if p and Dg.known(p) then
            table.insert(more, "A way there" .. (p.kind == "conditional" and (": " .. p.condition:lower()) or "")
                .. (p.kind == "hidden" and " (hidden)" or "") .. ". MOVE takes a turn.")
        else
            table.insert(more, "No known way from here.")
        end
    end
    local e = i == d.at and Dg.lastEvent(run, d) or nil
    UI.storyCard(c, x, y, w, h)
    local ix, iw = x + 16, w - 32
    c:text(ix, y + 8, iw, 20, head, UI.TILE, { align = "left", color = UI.GREY, regular = true })
    local top, room = y + 30, h - 38
    local evLabel = e and ("EVENT THIS TURN  \u{00B7}  " .. e.name:upper())
    local evText = e and Dg.eventText(run, d)
    local hereText = table.concat(more, " ")
    -- The largest size at which both parts fit.
    local size = UI.BUTTON
    local function need(sz)
        return section(c, ix, top, iw, "WHAT'S HERE", lead, hereText, sz, true)
            + (e and (10 + section(c, ix, top, iw, evLabel, evText, nil, sz, true)) or 0)
    end
    if need(size) > room then size = UI.TILE end
    if e then
        -- The event keeps what it needs; what's here gets the rest.
        local eh = section(c, ix, top, iw, evLabel, evText, nil, size, true)
        local hh = math.max(40, room - eh - 12)
        local used = section(c, ix, top, iw, "WHAT'S HERE", lead, hereText, size, false, hh)
        local ey = top + used + 4
        c:fill(ix, ey + 2, iw, 1, UI.GREY)
        section(c, ix, ey + 8, iw, evLabel, evText, nil, size, false, y + h - 8 - (ey + 8))
    else
        section(c, ix, top, iw, "WHAT'S HERE", lead, hereText, size, false, room)
    end
    c:hot(x, y, w, h, function() self:editNote(r, "room " .. i) end)
end

-- ---- the screen -----------------------------------------------------------------------

-- The map, its points tappable to select them.
function Screen:mapArea(c, nodes, paths, opts, y, h, at)
    local m, W = UI.MARGIN, c.W
    local where = drawMap(c, nodes, paths, m, y, W - 2 * m, h, opts)
    for i, pt in pairs(where) do
        c:hot(pt[1] - 22, pt[2] - 22, 44, 44, function()
            self.selected = i ~= at and i or nil
            self.note = nil
            self:refresh()
        end)
        if i == at then c.defaultFocus = { x = pt[1] - 22, y = pt[2] - 22 } end
    end
end

-- A row of keys: { label, fn or nil (greyed) }.
local function keys(c, y, h, list)
    local m, W, gap = UI.MARGIN, c.W, 8
    local kw = (W - 2 * m - (#list - 1) * gap) / #list
    for k, it in ipairs(list) do
        local x = m + (k - 1) * (kw + gap)
        if it[2] then
            UI.key(c, x, y, kw, h, it[1], false, it[2])
        else
            c:stroke(x, y, kw, h, 2, UI.GREY, 10)
            c:text(x + 4, y, kw - 8, h, it[1], c:fit(it[1], kw - 10, { UI.BUTTON, UI.TILE }), { color = UI.GREY })
        end
    end
end

function Screen:drawDungeon(c, d)
    local run = self:run()
    UI.header(c, "DUNGEON", "Turn " .. run.time.turn .. (d.lit and ", lit" or ", dark")
        .. (d.rooms[d.at].entrance and "  \u{00B7}  at the exit" or ""))
    local barY = c.H - UI.BAR_H - 12
    local infoH, keyH = math.max(176, math.floor((c.H - 640) * 0.25) + 176), 44
    local keysY = barY - 10 - keyH
    local infoY = keysY - 10 - infoH
    c:text(UI.MARGIN, 80, c.W - 2 * UI.MARGIN, 24, d.name, c:fit(d.name, c.W - 2 * UI.MARGIN, { UI.BUTTON, UI.TILE }),
        { align = "left" })
    self:mapArea(c, d.rooms, d.paths, dungeonOpts(d, self.selected), 104, infoY - 6 - 104, d.at)
    self:dungeonCard(c, UI.MARGIN, infoY, c.W - 2 * UI.MARGIN, infoH, d)
    local room = d.rooms[d.at]
    local waiting = run.encounter ~= nil or Dg.exhausted(run)
    if run.encounter then
        keys(c, keysY, keyH, { { "ENCOUNTER: FIGHT, TALK OR AVOID", function() self:showEncounter() end } })
    elseif Dg.exhausted(run) then
        keys(c, keysY, keyH, {
            { "REST A TURN", function() self:act(Dg.exhaustRest) end },
            { "A FATIGUE EACH", function() self:act(Dg.exhaustFatigue) end },
            { "A RATION EACH", function() self:act(Dg.exhaustRation) end },
        })
    else
        local list = {
            { "SEARCH", function() self:act(Dg.search) end },
            { "REST", function() self:act(Dg.rest) end },
            d.lit and { "PUT OUT", function() self:act(Dg.putOut) end }
                or { "LIGHT", function() self:act(Dg.light) end },
        }
        if room.type == "monster" and not E.cleared(run, room, d.at) and Dg.monsterGroup(room) then
            table.insert(list, { "MONSTER", function()
                self:act(function(r)
                    local m = E.roomMonster(room)
                    E.start(r, nil, { monster = m.name, why = "this room's " .. room.t:lower() })
                end)
            end })
        end
        -- Every dungeon has a way out: its entrance, room 1. LEAVE walks back to it from anywhere.
        table.insert(list, { "LEAVE", Dg.wayOut(d) and function() self:act(Dg.leave) end or nil })
        keys(c, keysY, keyH, list)
    end
    local p = self.selected and Dg.pathBetween(d, d.at, self.selected)
    local canGo = p and Dg.known(p) and not waiting or false
    UI.bottomBar(c, "INFO", function()
        viewer(d.name, "HISTORY\n" .. d.seed .. "\n\nIN A DUNGEON\nEach move to the next room takes a turn; a room "
            .. "never entered before calls for a Dungeon Events roll. Traps are not told: a room may show a sign, "
            .. "such as scorch marks or small holes in the walls, and a draft tells of a hidden way. A sign can mean "
            .. "a trap or nothing. An unwitting party springs a trap on a 2-in-6 (damage to STR or DEX) when it moves "
            .. "on, rests, waits or leaves without searching. SEARCH (a turn) finds a room's hidden ways and its trap; "
            .. "a second turn in the same room calls for an event. REST (a turn, with light) brings back all HP but no Fatigue, unless an "
            .. "encounter cuts it short. A torch can be lit 3 times; a Loss puts it out; in the dark the party risks "
            .. "panic. MONSTER, in a monster's room, meets it. LEAVE: every dungeon's way out is its entrance, room 1, marked EXIT on the map; from any other room LEAVE walks back to it the way you came, a turn for each room.\n\nWHAT'S HERE\n"
            .. "A room's words are prompts from Cairn's Dungeon tables, to interpret: \"A creature, levitating\" is "
            .. "for you to imagine.\n\nEVENTS\nAn Encounter opens the encounter card: who comes, their Reaction, "
            .. "then FIGHT, TALK or AVOID. Exhaustion: rest (another event), a Fatigue each, or a ration each. A Loss "
            .. "puts the light out: LIGHT relights it.")
    end, "MOVE", function() self:act(Dg.move, self.selected) end, canGo)
end

function Screen:draw(c)
    local run = self:run()
    local d = Dg.current(run)
    if d then return self:drawDungeon(c, d) end
    local g = self:g()
    local m, W = UI.MARGIN, c.W
    local t = run.time
    UI.header(c, "REGION", T.when(t) .. (t.weather and (", " .. t.weather:lower()) or ""))
    if not g then
        c:text(0, 200, W, 60, "No region yet", UI.DISPLAY)
        c:para(m + 20, 270, W - 2 * m - 40, 200,
            "NEW draws one the Cairn way: a Heart and three to eight points of interest, joined by roads, trails and "
            .. "wilderness paths, some hidden. It grows as you explore, and leads on into the regions beyond.",
            UI.BUTTON, { align = "center" })
        UI.bottomBar(c, nil, nil, "NEW", function() self:newRealm() end, true)
        return
    end
    local barY = c.H - UI.BAR_H - 12
    local infoH, keyH = 132, 44
    local keysY = barY - 10 - keyH
    local infoY = keysY - 10 - infoH
    if #run.realm > 1 then
        c:text(m, 80, W - 2 * m, 24, g.info.name, c:fit(g.info.name, W - 2 * m, { UI.BUTTON, UI.TILE }), { align = "left" })
    end
    local top = #run.realm > 1 and 104 or 84
    self:mapArea(c, g.points, g.paths, regionOpts(g, false, self.selected), top, infoY - 6 - top, g.at)
    self:regionCard(c, m, infoY, W - 2 * m, infoH)
    local list = {
        { "EXPLORE", function() self:act(A.explore) end },
        { "SUPPLY", function() self:act(A.supply) end },
        { "CAMP", function() self:act(A.makeCamp) end },
    }
    if g.points[g.at].type == "dungeon" then
        table.insert(list, { "ENTER", function() self:act(Dg.enter) end })
    end
    if A.atSettlement(run) then
        table.insert(list, { "MARKET", function() self:market() end })
    end
    if run.encounter then
        list = { { "ENCOUNTER: FIGHT, TALK OR AVOID", function() self:showEncounter() end } }
    end
    keys(c, keysY, keyH, list)
    local canGo = self.selected and R.route(g, self.selected) ~= nil and not run.encounter
    UI.bottomBar(c, "INFO", function() self:showInfo() end, "TRAVEL", function()
        local w = run.time and run.time.weather
        if w ~= "Unpleasant" and w ~= "Inclement" then return self:act(A.travel, self.selected) end
        -- Weather Difficulty: a Fatigue or a watch more, the party chooses.
        local ButtonDialog = require("ui/widget/buttondialog")
        local dialog
        local to = self.selected
        local function go(pay) UIManager:close(dialog) self:act(A.travel, to, nil, pay) end
        dialog = ButtonDialog:new{
            title = w .. " weather: each adds a Fatigue, or the way takes a watch more.",
            buttons = {
                { { text = "+1 watch", callback = function() go("watch") end },
                  { text = "A Fatigue each", callback = function() go("fatigue") end } },
                { { text = "Cancel", callback = function() UIManager:close(dialog) end } },
            },
        }
        UIManager:show(dialog)
    end, canGo)
end

return Screen
