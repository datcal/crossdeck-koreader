--[[--
Cards and Tarot, as CrossDeck draws them: one big card in the middle (or
three for a tarot spread), the earlier draws in a strip under it, then back,
shuffle and draw.
--]]--

local Art = require("crossdeck/cardart")
local Cards = require("crossdeck/cards")
local UI = require("crossdeck/ui")

local function changed(self)
    if self.save then self.save() end
    self:refresh()
end

-- The room between the chips and the strip: where the card goes.
local TOP = 148
local function cardRoom(c)
    local barY = c.H - UI.BAR_H - 12
    local stripTop = barY - 14 - Art.stripHeight(c)
    return stripTop, stripTop - 38
end

-- A card of CrossDeck's shape (w:h), as large as fits the room, centred.
local function fitCard(c, top, bottom, w, h)
    local ch = math.min(h, bottom - top)
    local cw = ch * w / h
    return (c.W - cw) / 2, top, cw, ch
end

-- ---- playing cards ----------------------------------------------------------------

local CardsScreen = UI.Canvas:extend{ name = "crossdeck_cards" }

function CardsScreen:draw(c)
    local s = self.state.cards
    local deck = s.deck
    local m, W = UI.MARGIN, c.W
    UI.header(c, "CARDS", #deck.order .. " LEFT")
    c:text(m, 96, 200, 44, "DECK OF " .. deck.size, UI.BUTTON, { align = "left" })
    UI.key(c, W - m - 190, 96, 190, 44, s.jokers and "JOKERS ON" or "JOKERS OFF", s.jokers, function()
        -- The deck changes size, so it is gathered and shuffled.
        s.jokers = not s.jokers
        Cards.shuffle(deck, false, s)
        changed(self)
    end)
    local stripTop, bottom = cardRoom(c)
    local x, y, w, h = fitCard(c, TOP + 8, bottom, 236, 330)
    if #deck.current > 0 then
        local id = deck.current[1].id
        Art.bigPlaying(c, x, y, w, h, id)
        c:text(0, y + h + 6, W, 30, Cards.name(id, false), UI.BUTTON)
    else
        Art.back(c, x, y, w, h, deck.back)
        c:text(0, y + h + 6, W, 30, #deck.order > 0 and "Shuffled. Tap DRAW." or "The deck is empty.", UI.BUTTON,
            { regular = true })
    end
    Art.earlier(c, deck, false, stripTop)
    UI.bottomBar(c, "SHUFFLE", function()
        Cards.shuffle(deck, false, s)
        changed(self)
    end, #deck.order > 0 and "DRAW" or "EMPTY", function()
        Cards.draw(deck, 1, false)
        changed(self)
    end, #deck.order > 0)
end

-- ---- tarot ------------------------------------------------------------------------

local TarotScreen = UI.Canvas:extend{ name = "crossdeck_tarot" }

function TarotScreen:draw(c)
    local s = self.state.tarot
    local deck = s.deck
    local m, W = UI.MARGIN, c.W
    UI.header(c, "TAROT", #deck.order .. " LEFT")
    UI.key(c, m, 96, 84, 44, "ONE", not s.spread, function()
        s.spread = false
        changed(self)
    end)
    UI.key(c, m + 92, 96, 96, 44, "THREE", s.spread, function()
        s.spread = true
        changed(self)
    end)
    -- Which arcana the deck holds, a tap stepping through all, major and minor.
    UI.key(c, m + 196, 96, 104, 44, Cards.ARCANA[s.arcana + 1], s.arcana ~= 0, function()
        s.arcana = (s.arcana + 1) % #Cards.ARCANA
        Cards.shuffle(deck, true, s)
        changed(self)
    end)
    UI.key(c, W - m - 140, 96, 140, 44, "REVERSED", s.reversals, function()
        s.reversals = not s.reversals
        changed(self)
    end)

    local stripTop, bottom = cardRoom(c)
    if #deck.current <= 1 then
        local x, y, w, h = fitCard(c, TOP + 8, bottom, 236, 360)
        if #deck.current == 0 then
            Art.back(c, x, y, w, h, deck.back)
            c:text(0, y + h + 6, W, 30, #deck.order > 0 and "Shuffled. Tap DRAW." or "The deck is empty.",
                UI.BUTTON, { regular = true })
        else
            -- The card, its name under it.
            local d = deck.current[1]
            Art.tarot(c, x, y, w, h, d)
            local name = Cards.name(d.id, true) .. (d.reversed and ", REVERSED" or "")
            c:text(m, y + h + 6, W - 2 * m, 30, name, c:fit(name, W - 2 * m, { UI.BUTTON, UI.TILE }))
        end
    else
        -- Past, present, future: the place heads each card, its name under
        -- it, REVERSED last; all of it centred between the chips and the strip.
        local places = { "PAST", "PRESENT", "FUTURE" }
        local labels = 32 + 6 + 40 + 2 + 22
        local room = bottom + 34 - TOP
        local ch = math.min(226, room - labels)
        local cw = math.min(140, ch * 140 / 226, (W - 2 * m - 2 * 12) / 3)
        ch = cw * 226 / 140
        local gap = (W - 3 * cw - 2 * m) / 2
        local top = TOP + math.max(0, (room - ch - labels) / 2) + 32
        for i, card in ipairs(deck.current) do
            local x = m + (i - 1) * (cw + gap)
            c:text(x, top - 32, cw, 26, places[i], UI.BUTTON, { color = UI.GREY })
            Art.tarot(c, x, top, cw, ch, card)
            c:para(x, top + ch + 6, cw, 40, Cards.name(card.id, true), UI.TILE, { align = "center", bold = true })
            if card.reversed then c:text(x, top + ch + 48, cw, 22, "REVERSED", UI.TILE) end
        end
    end
    Art.earlier(c, deck, true, stripTop)
    local want = s.spread and Cards.SPREAD or 1
    local left = #deck.order
    local label = left >= want and (s.spread and "DRAW 3" or "DRAW") or (left > 0 and "DRAW" or "EMPTY")
    UI.bottomBar(c, "SHUFFLE", function()
        Cards.shuffle(deck, true, s)
        changed(self)
    end, label, function()
        Cards.draw(deck, want, true, s.reversals)
        changed(self)
    end, left > 0)
end

return { Cards = CardsScreen, Tarot = TarotScreen }
