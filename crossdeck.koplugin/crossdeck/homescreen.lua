--[[--
The CrossDeck menu: the nine tools as tiles, three by three, each with a
small picture, its name and a line on where it stands (cards left, the last
roll, the last answer, hit points, whose turn). A tool opened from here comes
back here when it closes.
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

function HomeScreen:draw(c)
    local m, W = UI.MARGIN, c.W
    local s = self.state
    UI.header(c, "CROSSDECK")
    local barY = c.H - UI.BAR_H - 12
    local top, gap = 88, 10
    local cols = 3
    local rows = math.ceil(#self.tools / cols)
    local tw = (W - 2 * m - (cols - 1) * gap) / cols
    local th = (barY - 12 - top - (rows - 1) * gap) / rows
    for i, tool in ipairs(self.tools) do
        local x = m + ((i - 1) % cols) * (tw + gap)
        local y = top + math.floor((i - 1) / cols) * (th + gap)
        c:fill(x, y, tw, th, UI.WHITE, 14)
        c:stroke(x, y, tw, th, 2, UI.BLACK, 14)
        -- The picture takes what the name and the line leave.
        local textH = 30 + 22 + 10
        local size = math.min(tw - 20, th - textH - 14)
        picture(c, tool.id, s, x + (tw - size) / 2, y + 8, size)
        local name = tool.title:upper()
        c:text(x + 4, y + th - textH, tw - 8, 30, name, c:fit(name, tw - 12, { UI.UI, UI.BUTTON, UI.TILE }))
        local line = status(tool.id, s)
        c:text(x + 6, y + th - 32, tw - 12, 22, line, c:fit(line, tw - 12, { UI.TILE, 11.5 }, true), { regular = true })
        c:hot(x, y, tw, th, function() self.openTool(tool.id) end)
        if tool.id == s.lastTool then c.defaultFocus = { x = x, y = y } end
    end
    UI.bottomBar(c, "ABOUT", function() self.showAbout() end)
end

return HomeScreen
