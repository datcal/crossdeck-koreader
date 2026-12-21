--[[--
The CrossDeck menu: the package's tools as tiles, three to a row, each with
a small picture, its name and a line on where it stands (cards left, the last
roll, the last answer, hit points, whose turn). A tool opened from here comes
back here when it closes. The switch in the middle of the header picks the
package (Standalone, Cairn...); RESET at the top right starts that package's
tools afresh, once confirmed.

A package's own tool brings its own line and picture (status and picture in
its tool table); the shared tools' are below.
--]]--

local Art = require("crossdeck/cardart")
local Cards = require("crossdeck/cards")
local Clocks = require("crossdeck/clocks")
local Dice = require("crossdeck/dice")
local HP = require("crossdeck/hitpoints")
local Map = require("crossdeck/mapcrawl")
local Oracle = require("crossdeck/oracle")
local Prompts = require("crossdeck/prompts")
local UI = require("crossdeck/ui")

local HomeScreen = UI.Canvas:extend{ name = "crossdeck_home" }

-- One line on where each tool stands.
local function status(id, s)
    if id == "cards" then
        return #s.cards.deck.order .. " of " .. s.cards.deck.size .. " left"
    elseif id == "tarot" then
        return #s.tarot.deck.order .. " of " .. s.tarot.deck.size .. " left"
    elseif id == "dice" then
        local d = s.dice
        if d.rolled then return "Last roll: " .. Dice.total(d) end
        return #d.pick > 0 and "Ready to roll" or "No dice picked"
    elseif id == "oracle" then
        local last = s.oracle.log[#s.oracle.log]
        return last and Oracle.title(last) or "Ask a question"
    elseif id == "hp" then
        -- Each counter by the first word of its name: "YOU 17, Ogre 9".
        local parts = {}
        for i = 1, s.hp.shown do
            table.insert(parts, HP.nameOf(s.hp, i):match("^%S+") .. " " .. s.hp.value[i])
        end
        return table.concat(parts, ", ")
    elseif id == "clocks" then
        local n = #s.clocks
        if n == 0 then return "None yet" end
        -- The one nearest its end.
        local best, bestLeft
        for _, k in ipairs(s.clocks) do
            local left = (k.kind == "clock" and k.size or Clocks.TICKS) - k.filled
            if k.kind == "track" then left = left / Clocks.RANK_TICKS[k.size + 1] end
            if not bestLeft or left < bestLeft then best, bestLeft = k, left end
        end
        if best.kind == "clock" then return Clocks.name(best) .. " " .. best.filled .. "/" .. best.size end
        return Clocks.name(best) .. " " .. math.floor(best.filled / 4) .. "/10"
    elseif id == "prompts" then
        local p = s.prompts
        if p.last == "" then return "Your .txt decks" end
        local place = p.places[p.last]
        local where = (place and place.pos >= 0) and (", " .. (place.pos + 1)) or ""
        return Prompts.shown(p.last) .. where
    elseif id == "turns" then
        local t = s.turns
        if #t.e == 0 then return "No one yet" end
        if t.current == 0 then return #t.e .. " ready, round 1" end
        return "R" .. t.round .. ": " .. t.e[t.current].name
    elseif id == "map" then
        return Map.MODES[s.map.mode + 1] .. ", " .. Map.litCount(s.map) .. " seen"
    end
    return ""
end

-- Each tool's small picture, in a box `size` units square.
local function picture(c, id, s, x, y, size)
    local cx = x + size / 2
    if id == "cards" then
        -- Two cards, one behind the other: a back, then the ace of spades.
        local w, h = size * 0.5, size * 0.7
        Art.back(c, cx - w * 0.85, y + size * 0.05, w, h, s.cards.deck.back)
        Art.frame(c, cx - w * 0.3, y + size * 0.25, w, h, 2)
        c:text(cx - w * 0.3 + 4, y + size * 0.27, w * 0.4, h * 0.3, "A", UI.BUTTON * size / 80)
        c:image("spades", cx - w * 0.3 + w * 0.25, y + size * 0.25 + h * 0.4, w * 0.5, w * 0.5)
    elseif id == "tarot" then
        local w, h = size * 0.58, size * 0.97
        Art.tarot(c, cx - w / 2, y, w, h, { id = 0, reversed = false })
    elseif id == "dice" then
        c:icon("d20", cx - size * 0.48, y + size * 0.05, size * 0.56, size * 0.56)
        c:text(cx - size * 0.48, y + size * 0.05, size * 0.56, size * 0.56, "20", UI.BUTTON * size / 80)
        c:icon("d6", cx + size * 0.02, y + size * 0.42, size * 0.46, size * 0.46)
        c:text(cx + size * 0.02, y + size * 0.42, size * 0.46, size * 0.46, "6", UI.BUTTON * size / 80)
    elseif id == "oracle" then
        c:icon("crystal_ball", cx - size * 0.45, y + size * 0.03, size * 0.9, size * 0.9)
    elseif id == "clocks" then
        c:clockFace(cx, y + size / 2, size * 0.42, 6, 4)
    else
        c:icon("menu/" .. id, cx - size * 0.4, y + size * 0.1, size * 0.8, size * 0.8)
    end
end

-- The header: CROSSDECK at the left, the package switch in the middle.
local function header(self, c)
    local W = c.W
    c:fill(0, 0, W, UI.HEADER_H, UI.BLACK)
    local label = self.package and self.package.title:upper() or "STANDALONE"
    local lw = c:textWidth(label, UI.BUTTON)
    local gw = lw + 24 + 22
    local gx = (W - gw) / 2
    local room = gx - UI.MARGIN - 10
    -- RESET, at the top right: the package's tools start afresh.
    if self.resetPackage then
        local rw = c:textWidth("RESET", UI.TILE) + 24
        local rx = W - UI.MARGIN - rw
        c:stroke(rx, 22, rw, 32, 2, UI.WHITE, 8)
        c:text(rx, 22, rw, 32, "RESET", UI.TILE, { color = UI.WHITE })
        c:hot(rx - 8, 10, rw + 16, 56, function() self.resetPackage() end)
    end
    c:text(UI.MARGIN, 8, room, UI.HEADER_H - 16, "CROSSDECK", c:fit("CROSSDECK", room, { UI.DISPLAY, UI.UI, UI.BUTTON }),
        { align = "left", color = UI.WHITE })
    if not self.choosePackage then return end
    c:fill(gx, 16, gw, 44, UI.WHITE, 10)
    c:text(gx + 12, 16, lw, 44, label, UI.BUTTON, { align = "left" })
    c:triangleDown(gx + 12 + lw + 8, 35, 14, 8, UI.BLACK)
    c:hot(gx - 8, 6, gw + 16, 64, function() self.choosePackage() end)
end

function HomeScreen:draw(c)
    local m, W = UI.MARGIN, c.W
    local s = self.state
    header(self, c)
    local barY = c.H - UI.BAR_H - 12
    local top, gap = 88, 10
    local cols = 3
    local rows = math.ceil(#self.tools / cols)
    local tw = (W - 2 * m - (cols - 1) * gap) / cols
    local th = (barY - 12 - top - (rows - 1) * gap) / rows
    for i, tool in ipairs(self.tools) do
        local row = math.floor((i - 1) / cols)
        -- A last row that is not full sits in the middle.
        local inRow = math.min(cols, #self.tools - row * cols)
        local x = m + ((i - 1) % cols) * (tw + gap) + (cols - inRow) * (tw + gap) / 2
        local y = top + row * (th + gap)
        c:fill(x, y, tw, th, UI.WHITE, 14)
        c:stroke(x, y, tw, th, 2, UI.BLACK, 14)
        -- The picture takes what the name and the line leave.
        local textH = 30 + 22 + 10
        local size = math.min(tw - 20, th - textH - 14)
        if tool.picture then
            tool.picture(c, s, x + (tw - size) / 2, y + 8, size)
        else
            picture(c, tool.id, s, x + (tw - size) / 2, y + 8, size)
        end
        local name = tool.title:upper()
        c:text(x + 4, y + th - textH, tw - 8, 30, name, c:fit(name, tw - 12, { UI.UI, UI.BUTTON, UI.TILE }))
        local line = tool.status and tool.status(s) or status(tool.id, s)
        c:text(x + 6, y + th - 32, tw - 12, 22, line, c:fit(line, tw - 12, { UI.TILE, 11.5 }, true), { regular = true })
        c:hot(x, y, tw, th, function() self.openTool(tool.id) end)
        if tool.id == s.lastTool then c.defaultFocus = { x = x, y = y } end
    end
    UI.bottomBar(c, "ABOUT", function() self.showAbout() end)
end

return HomeScreen
