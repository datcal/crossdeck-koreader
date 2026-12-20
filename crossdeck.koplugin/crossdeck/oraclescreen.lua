--[[--
The Oracle, as CrossDeck draws it: the newest reading in a card (its genre a
switch in the header), a row of odds to ask at, a grid of tables to roll on,
the last two readings, then back, log and again. The log lists the readings
newest first, in full, a page at a time.
--]]--

local Engines = require("crossdeck/engines")
local Oracle = require("crossdeck/oracle")
local UI = require("crossdeck/ui")
local UIManager = require("ui/uimanager")

-- The Ironsworn genres' tables, in grid order.
local TABLES = { 1, 2, 7, 3, 4, 8, 5, 6, 9 } -- spark detail twist / person place clue / danger chance fight
local OPSE_FIRST = 2 -- SCENE: the One Page Solo Engine's grid runs SCENE .. HEX

local GENRE_CHIP = { "FANTASY", "SCI-FI", "MYSTERY", "ONE PAGE", "RECLUSE" }

local function credit(genre)
    if genre == Oracle.ONEPAGE then return "One Page Solo Engine by Karl Hendricks, CC BY-SA 4.0" end
    if genre == Oracle.RECLUSE then return "Recluse by Graven Utterance, CC BY 4.0" end
    return "Oracle tables: Ironsworn by Shawn Tomkin, CC BY 4.0"
end

local OracleScreen = UI.Canvas:extend{
    name = "crossdeck_oracle",
}

function OracleScreen:changed()
    if self.save then self.save() end
    self:refresh()
end

-- ---- what the keys do (CrossDeck's TabletopActivity) ----------------------------

function OracleScreen:ask(i)
    local o = self.state.oracle
    if o.genre == Oracle.ONEPAGE then
        -- The fourth chip is HOW.
        Oracle.consultOpse(o, nil, i == 3 and 1 or 0, i)
    elseif o.genre == Oracle.RECLUSE then
        Oracle.consultRecluse(o, nil, i)
    else
        o.odds = i
        Oracle.consult(o, nil, 0)
    end
    self:changed()
end

function OracleScreen:consult(kind)
    local o = self.state.oracle
    if o.genre == Oracle.ONEPAGE then
        Oracle.consultOpse(o, nil, kind, 1)
    else
        Oracle.consult(o, nil, kind)
    end
    self:changed()
end

--- The last reading again, from its own engine and genre.
function OracleScreen:again()
    local o = self.state.oracle
    local last = o.log[#o.log]
    if not last then return end
    if last.genre == Oracle.ONEPAGE then
        Oracle.consultOpse(o, nil, last.kind, last.odds)
    elseif last.genre == Oracle.RECLUSE then
        Oracle.consultRecluse(o, nil, last.odds)
    else
        local now = o.genre
        o.genre = last.genre
        Oracle.consult(o, nil, last.kind)
        o.genre = now
    end
    self:changed()
end

function OracleScreen:nextGenre()
    local o = self.state.oracle
    o.genre = (o.genre + 1) % #GENRE_CHIP
    self:changed()
end

function OracleScreen:openLog()
    UIManager:show(OracleScreen.Log:new{ state = self.state, save = self.save, parent = self }, "ui")
end

-- ---- drawing --------------------------------------------------------------------

-- The newest reading, large: its title, the sentence, the dice under it. A
-- title too long for one line takes two; a sentence too long for the space
-- goes down a size before it is cut.
local function readingCard(c, x, y, w, h, o)
    c:fill(x, y, w, h, UI.WHITE, 14)
    c:stroke(x, y, w, h, 2, UI.BLACK, 14)
    local ix, iw = x + 16, w - 32
    local last = o.log[#o.log]
    if not last then
        c:para(ix, y + h / 2 - 30, iw, 70, "Ask a question, or roll on a table.", UI.UI,
            { align = "center", bold = true })
        return
    end
    local t, b, m = Oracle.title(last), Oracle.body(last), Oracle.meta(last)
    local engine = Oracle.isEngine(last.genre)
    if Oracle.named(last) or (engine and last.kind ~= 0) then
        c:text(ix, y + 10, iw, 22, Oracle.kindName(last), UI.TILE, { align = "left", color = UI.GREY })
    end
    -- A short card (a 3:4 screen) gives the title less, the sentence more.
    local short = h < 220
    local bodyTop = y + (short and 72 or 96)
    if c:textWidth(t, UI.UI) <= iw then
        local s = c:fit(t, iw, short and { UI.DISPLAY, UI.UI } or { UI.LARGE, UI.DISPLAY, UI.UI })
        c:text(ix, y + (short and 28 or 32), iw, short and 42 or 58, t, s, { align = "left" })
    else
        local th = c:para(ix, y + 34, iw, 2 * UI.UI * 1.4, t, UI.UI, { bold = true })
        bodyTop = y + 34 + th + 8
    end
    local room = y + h - (m ~= "" and 32 or 10) - bodyTop
    if b ~= "" and room > 12 then
        local s = UI.BUTTON
        if c:para(ix, bodyTop, iw, nil, b, s, { measure = true }) > room then s = UI.TILE end
        c:para(ix, bodyTop, iw, room, b, s)
    end
    if m ~= "" then
        c:text(ix, y + h - 30, iw, 22, m, UI.TILE, { align = "left", color = UI.GREY, regular = true })
    end
end

-- One reading on one line: its brief.
local function logLine(c, x, y, w, h, r)
    local line = Oracle.brief(r)
    local s = c:textWidth(line, UI.BUTTON, true) <= w and UI.BUTTON or UI.TILE
    c:text(x, y, w, h, line, s, { align = "left", regular = true })
end

function OracleScreen:draw(c)
    local o = self.state.oracle
    local W, H, m = c.W, c.H, UI.MARGIN
    local cw = W - 2 * m
    UI.header(c, "ORACLE", nil, { GENRE_CHIP[o.genre + 1], function() self:nextGenre() end })
    local barY = UI.bottomBar(c, "LOG", function() self:openLog() end,
        "AGAIN", function() self:again() end, #o.log > 0)
    local last = o.log[#o.log]
    local gap = 8

    -- From the bottom up: the last two, the grid, its label, the odds, theirs;
    -- the card takes what is left.
    local recentTop = barY - 8 - 2 * 28
    local recluse, onepage = o.genre == Oracle.RECLUSE, o.genre == Oracle.ONEPAGE
    local rows, rowH = 3, 42
    if onepage then rows = 4 end
    local gridH = recluse and 128 or rows * rowH + (rows - 1) * gap
    local gridTop = (onepage and barY - 10 or recentTop - 6) - gridH
    local rollLabel = gridTop - 26
    local oddsH = 50
    local oddsTop = rollLabel - 8 - oddsH
    local askLabel = oddsTop - 26
    local cardTop, cardBottom = UI.HEADER_H + 12, askLabel - 10
    readingCard(c, m, cardTop, cw, cardBottom - cardTop, o)
    UI.label(c, askLabel, "ASK")

    if onepage then
        -- Likely, even, unlikely and HOW; then its twelve tables, four rows of three.
        local ow = (cw - 3 * gap) / 4
        for i = 0, 3 do
            local on = last and last.genre == Oracle.ONEPAGE
                and (i == 3 and last.kind == 1 or (i < 3 and last.kind == 0 and last.odds == i))
            UI.key(c, m + i * (ow + gap), oddsTop, ow, oddsH, i == 3 and "HOW" or Engines.OPSE_ODDS[i + 1], on,
                function() self:ask(i) end)
        end
        UI.label(c, rollLabel, "ROLL")
        local gw = (cw - 2 * gap) / 3
        for k = OPSE_FIRST, Engines.OPSE_KINDS - 1 do
            local i = k - OPSE_FIRST
            UI.key(c, m + (i % 3) * (gw + gap), gridTop + math.floor(i / 3) * (rowH + gap), gw, rowH,
                Engines.OPSE[k + 1], false, function() self:consult(k) end)
        end
        return
    end

    if recluse then
        -- Three odds, then how to read the dice.
        local ow = (cw - 2 * gap) / 3
        for i = 0, 2 do
            local on = last and last.genre == Oracle.RECLUSE and last.odds == i
            UI.key(c, m + i * (ow + gap), oddsTop, ow, oddsH, Engines.RECLUSE_ODDS[i + 1], on,
                function() self:ask(i) end)
        end
        UI.label(c, rollLabel, "HOW IT READS")
        c:para(m, gridTop, cw, gridH,
            "White over black is yes, black over white is no. Both 4 or more: and. Both 3 or less: but. "
            .. "Equal dice: the question is wrong.", UI.BUTTON)
    else
        -- The five odds: name over percentage.
        local ow = (cw - 4 * gap) / 5
        for i = 0, 4 do
            local x = m + i * (ow + gap)
            local on = o.odds == i and #o.log > 0
            c:fill(x, oddsTop, ow, oddsH, on and UI.BLACK or UI.WHITE, 10)
            c:stroke(x, oddsTop, ow, oddsH, 2, UI.BLACK, 10)
            local col = on and UI.WHITE or UI.BLACK
            c:text(x + 2, oddsTop + 3, ow - 4, oddsH / 2, Oracle.ODDS_SHORT[i + 1],
                c:fit(Oracle.ODDS_SHORT[i + 1], ow - 6, { UI.TILE, 11, 10 }), { color = col })
            c:text(x, oddsTop + oddsH / 2 - 3, ow, oddsH / 2, Oracle.CHANCE[i + 1] .. "%", UI.BUTTON, { color = col })
            c:hot(x, oddsTop, ow, oddsH, function() self:ask(i) end)
        end
        UI.label(c, rollLabel, "ROLL")
        local gw = (cw - 2 * gap) / 3
        for i, kind in ipairs(TABLES) do
            local j = i - 1
            UI.key(c, m + (j % 3) * (gw + gap), gridTop + math.floor(j / 3) * (rowH + gap), gw, rowH,
                Oracle.KINDS[kind + 1], false, function() self:consult(kind) end)
        end
    end

    -- The last two, under the grid; tapping them opens the log.
    for i = 1, 2 do
        local r = o.log[#o.log - i]
        if r then logLine(c, m, recentTop + (i - 1) * 28, cw, 28, r) end
    end
    if #o.log > 1 then c:hot(m, recentTop, cw, 56, function() self:openLog() end, true) end
end

-- ---- the log --------------------------------------------------------------------

local Log = UI.Canvas:extend{
    name = "crossdeck_oracle_log",
    page = 0,
}
OracleScreen.Log = Log

local HEAD_H, BODY_LINE, ENTRY_GAP = 28, 21, 14

-- One entry: what it is, then everything it said. Returns its height.
local function logEntry(c, r, x, y, w, draw)
    local t, b, m = Oracle.title(r), Oracle.body(r), Oracle.meta(r)
    local h = HEAD_H
    if draw then
        local line
        if Oracle.isEngine(r.genre) or Oracle.named(r) or r.kind == 0 then
            line = Oracle.kindName(r) .. "  " .. t
        else
            line = t
        end
        c:text(x, y, w, HEAD_H, line, c:fit(line, w, { UI.BUTTON, UI.TILE }), { align = "left" })
    end
    if b ~= "" then
        h = h + c:para(x, y + h, w, nil, b, UI.TILE, { measure = not draw })
    end
    if m ~= "" then
        if draw then c:text(x, y + h, w, BODY_LINE, m, UI.TILE, { align = "left", color = UI.GREY, regular = true }) end
        h = h + BODY_LINE
    end
    return h + ENTRY_GAP
end

function Log:pages(c, top, room)
    local o = self.state.oracle
    local starts, used = {}, room
    for i = 1, #o.log do
        local h = logEntry(c, o.log[#o.log + 1 - i], 0, 0, c.W - 2 * UI.MARGIN, false)
        if used + h > room and (used > 0 or #starts == 0) then
            table.insert(starts, i)
            used = 0
        end
        used = used + h
    end
    return starts
end

function Log:draw(c)
    local o = self.state.oracle
    local W, m = c.W, UI.MARGIN
    local barY = c.H - UI.BAR_H - 12
    local creditY = barY - 32
    local top = UI.HEADER_H + 20
    local starts = self:pages(c, top, creditY - 8 - top)
    local pages = #starts
    if pages > 0 then self.page = self.page % pages else self.page = 0 end
    UI.header(c, "ORACLE LOG", pages > 1 and string.format("%d/%d", self.page + 1, pages) or tostring(#o.log))
    if #o.log == 0 then
        c:text(m, 280, W - 2 * m, 60, "Nothing asked yet.", UI.UI)
    else
        local first = starts[self.page + 1]
        local stop = starts[self.page + 2] or (#o.log + 1)
        local y = top
        for i = first, stop - 1 do
            local h = logEntry(c, o.log[#o.log + 1 - i], m, y, W - 2 * m, true)
            c:fill(m, y + h - ENTRY_GAP / 2, W - 2 * m, 1, UI.GREY)
            y = y + h
        end
    end
    -- CC BY asks for the credit where the tables are used.
    c:text(m, creditY, W - 2 * m, 22, credit(o.genre), UI.TILE, { regular = true })
    UI.bottomBar(c, "CLEAR", function() self:confirmClear() end,
        pages > 1 and (self.page + 1 < pages and "NEXT" or "FIRST") or "DONE",
        function()
            if pages > 1 then
                self.page = self.page + 1
                self:refresh()
            else
                self:onClose()
            end
        end, true)
end

function Log:onSwipeDirection(dir)
    if dir == "west" then self.page = self.page + 1 elseif dir == "east" then self.page = self.page - 1 end
    self:refresh()
end

function Log:confirmClear()
    local ConfirmBox = require("ui/widget/confirmbox")
    UIManager:show(ConfirmBox:new{
        text = "Clear the oracle's log?",
        ok_text = "Clear",
        ok_callback = function()
            self.state.oracle.log = {}
            self.page = 0
            if self.save then self.save() end
            self:refresh()
        end,
    })
end

function Log:onClosed()
    if self.parent then self.parent:refresh() end
end

return OracleScreen
