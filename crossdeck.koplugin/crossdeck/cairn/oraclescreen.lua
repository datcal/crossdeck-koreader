--[[--
The Cairn oracle, drawn like CrossDeck's Oracle: the newest reading in a
card, the Die of Fate and Reaction keys, a grid of Cairn's tables by
category (each opens a list of its tables, unless it has only one), the last
two readings, then back, log and again. The log lists the readings, newest
first, in full, a page at a time. After a reading of a bestiary monster,
FIGHT IT on the card opens the encounter card for it.
--]]--

local O = require("crossdeck/cairn/oracle")
local UI = require("crossdeck/ui")
local UIManager = require("ui/uimanager")

local Screen = UI.Canvas:extend{ name = "crossdeck_cairn_oracle" }

function Screen:changed()
    if self.save then self.save() end
    self:refresh()
end

function Screen:o() return self.state.cairn.oracle end

function Screen:roll(id)
    O.consult(self:o(), id, nil, self.state.cairn.time)
    self:changed()
end

function Screen:again()
    local last = self:o().log[#self:o().log]
    if last and last.k then self:roll(last.k) end
end

--- A category's tables, as a list to pick from.
function Screen:category(cat)
    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    local buttons = {}
    for _, t in ipairs(cat.tables) do
        table.insert(buttons, { { text = t[2], callback = function()
            UIManager:close(dialog)
            self:roll(t[1])
        end } })
    end
    if #cat.tables == 1 then return self:roll(cat.tables[1][1]) end
    dialog = ButtonDialog:new{ title = cat.key:sub(1, 1) .. cat.key:sub(2):lower(), buttons = buttons }
    UIManager:show(dialog)
end

-- Whether a reading is a bestiary monster, which can be met.
local function monsterOf(r)
    if not r or (r.k ~= "monster" and r.k ~= "monster_group") then return nil end
    return require("crossdeck/cairn/bestiary").find(r.t)
end

--- FIGHT IT: the monster read comes as an encounter, with its Reaction.
function Screen:meet(m)
    local run = self.state.cairn
    require("crossdeck/cairn/encounter").start(run, nil, { monster = m.name, why = "from the oracle" })
    self:changed()
    require("crossdeck/cairn/encounterscreen").open(self)
end

-- The newest reading: what it is, its title large, the text under it.
local function card(c, x, y, w, h, r, fightIt)
    c:fill(x, y, w, h, UI.WHITE, 14)
    c:stroke(x, y, w, h, 2, UI.BLACK, 14)
    local ix, iw = x + 16, w - 32
    if not r then
        c:para(ix, y + h / 2 - 30, iw, 70, "Roll the Die of Fate, or on a table.", UI.UI,
            { align = "center", bold = true })
        return
    end
    if fightIt then
        -- A small key at the top right.
        local kw = 104
        UI.key(c, x + w - 12 - kw, y + 10, kw, 36, "FIGHT IT", false, fightIt)
        iw = iw - kw - 8
    end
    c:text(ix, y + 10, iw, 22, r.m or "", UI.TILE, { align = "left", color = UI.GREY, regular = true })
    local top = y + 34
    if c:textWidth(r.t, UI.DISPLAY) <= iw then
        c:text(ix, top, iw, 44, r.t, UI.DISPLAY, { align = "left" })
        top = top + 50
    else
        top = top + c:para(ix, top, iw, 2 * UI.UI * 1.4, r.t, UI.UI, { bold = true }) + 8
    end
    iw = w - 32
    local room = y + h - 10 - top
    if r.b ~= "" and room > 12 then
        local s = UI.BUTTON
        if c:para(ix, top, iw, nil, r.b, s, { measure = true }) > room then s = UI.TILE end
        c:para(ix, top, iw, room, r.b, s)
    end
end

function Screen:draw(c)
    local o = self:o()
    local W, H, m = c.W, c.H, UI.MARGIN
    local cw = W - 2 * m
    UI.header(c, "ORACLE", "CAIRN")
    local barY = H - UI.BAR_H - 12
    local gridRows, keyH, gap = 3, 50, 8
    local recentH = 2 * 26 + 8
    local fateH = 58
    local below = 10 + fateH + 12 + gridRows * keyH + (gridRows - 1) * gap + 10 + recentH
    local cardY = 88
    local cardH = barY - 8 - below - cardY
    local last = o.log[#o.log]
    local m_ = monsterOf(last)
    card(c, m, cardY, cw, cardH, last, m_ and function() self:meet(m_) end or nil)

    -- The Die of Fate, and Reactions.
    local y = cardY + cardH + 10
    local fw = (cw - gap) * 0.62
    UI.key(c, m, y, fw, fateH, "DIE OF FATE", true, function() self:roll("fate") end, { UI.UI, UI.BUTTON })
    UI.key(c, m + fw + gap, y, cw - fw - gap, fateH, "REACTION", false, function() self:roll("reaction") end)
    c.defaultFocus = { x = m, y = y }
    y = y + fateH + 12

    -- The tables.
    local kw = (cw - 2 * gap) / 3
    for i, cat in ipairs(O.CATEGORIES) do
        local kx = m + ((i - 1) % 3) * (kw + gap)
        local ky = y + math.floor((i - 1) / 3) * (keyH + gap)
        UI.key(c, kx, ky, kw, keyH, cat.key, false, function() self:category(cat) end)
    end
    y = y + gridRows * keyH + (gridRows - 1) * gap + 10

    -- The two readings before the newest.
    for i = 1, 2 do
        local r = o.log[#o.log - i]
        if r then
            local line = O.brief(r) .. "  \u{00B7}  " .. r.b
            c:text(m, y + (i - 1) * 26, cw, 26, line, c:fit(line, cw, { UI.BUTTON, UI.TILE }, true),
                { align = "left", regular = true, color = i == 2 and UI.GREY or UI.BLACK })
        end
    end

    UI.bottomBar(c, "LOG", function()
        UIManager:show(Screen.Log:new{ state = self.state, save = self.save, parent = self }, "ui")
    end, "AGAIN", function() self:again() end, #o.log > 0)
end

-- ---- the log ------------------------------------------------------------------------

local Log = UI.Canvas:extend{ name = "crossdeck_cairn_oracle_log", page = 0 }
Screen.Log = Log

function Log:entryHeight(c, r, w)
    return 24 + c:para(0, 0, w, nil, r.t .. ". " .. r.b, UI.BUTTON, { measure = true }) + 14
end

function Log:pages(c, top, room)
    local log = self.state.cairn.oracle.log
    local w = c.W - 2 * UI.MARGIN
    local pages, used = { { first = #log } }, 0
    for i = #log, 1, -1 do
        local h = self:entryHeight(c, log[i], w)
        if used > 0 and used + h > room then
            table.insert(pages, { first = i })
            used = 0
        end
        used = used + h
    end
    return pages
end

function Log:draw(c)
    local log = self.state.cairn.oracle.log
    local m, W = UI.MARGIN, c.W
    local barY = c.H - UI.BAR_H - 12
    local top, room = 90, barY - 12 - 90
    local pages = self:pages(c, top, room)
    self.page = math.max(0, math.min(self.page, #pages - 1))
    UI.header(c, "ORACLE LOG", #pages > 1 and string.format("%d/%d", self.page + 1, #pages) or tostring(#log))
    if #log == 0 then
        c:text(0, 220, W, 40, "Nothing rolled yet", UI.UI)
    end
    local y = top
    local i = pages[self.page + 1].first
    while i >= 1 do
        local r = log[i]
        local h = self:entryHeight(c, r, W - 2 * m)
        if y + h > top + room + 1 and y > top then break end
        c:text(m, y, W - 2 * m, 22, r.m or "", UI.TILE, { align = "left", color = UI.GREY, regular = true })
        c:para(m, y + 24, W - 2 * m, h - 24, r.t .. ". " .. r.b, UI.BUTTON)
        c:fill(m, y + h - 6, W - 2 * m, 1, UI.GREY)
        y = y + h
        i = i - 1
    end
    UI.bottomBar(c, "CLEAR", function()
        local ConfirmBox = require("ui/widget/confirmbox")
        UIManager:show(ConfirmBox:new{ text = "Clear the oracle's log?", ok_text = "Clear", ok_callback = function()
            self.state.cairn.oracle.log = {}
            if self.save then self.save() end
            self:refresh()
        end })
    end, #pages > 1 and "NEXT PAGE" or nil, function()
        self.page = (self.page + 1) % #pages
        self:refresh()
    end, #pages > 1)
end

function Log:onSwipeDirection(dir)
    if dir == "west" then self.page = self.page + 1 elseif dir == "east" then self.page = math.max(0, self.page - 1) end
    self:refresh()
end

function Log:onClosed()
    if self.parent then self.parent:refresh() end
end

return Screen
