--[[--
How a card looks: a playing card's corners and big suit, a tarot card's
drawing, a back, the small cards in the strip of earlier draws. Measures are
CrossDeck's, for its 236-wide card, scaled to the card being drawn.
--]]--

local Cards = require("crossdeck/cards")
local UI = require("crossdeck/ui")

local Art = {}

local PLAYING_SUIT = { "spades", "hearts", "diamonds", "clubs" }
local TAROT_SUIT = { "wands", "cups", "swords", "pentacles" }

function Art.frame(c, x, y, w, h, edge)
    c:fill(x, y, w, h, UI.WHITE, 12)
    c:stroke(x, y, w, h, edge or 3, UI.BLACK, 12)
end

--- A card back: one of The Pale Motel's three patterns, picked when the deck
-- was shuffled, inside the card's frame.
function Art.back(c, x, y, w, h, back)
    Art.frame(c, x, y, w, h)
    local i = 6 * w / 236
    c:image("back" .. back, x + i, y + i, w - 2 * i, h - 2 * i)
    c:stroke(x, y, w, h, 3, UI.BLACK, 12)
end

function Art.bigPlaying(c, x, y, w, h, id)
    local s = w / 236
    Art.frame(c, x, y, w, h)
    if Cards.isJoker(id) then
        c:text(x, y + 14 * s, w, 40 * s, "JOKER", UI.UI * s)
        local jw = math.min(220 * s, h - 70 * s)
        c:image("joker", x + (w - jw) / 2, y + 54 * s + (h - 54 * s - jw) / 2, jw, jw)
        return
    end
    local rank = Cards.RANK_SHORT[Cards.playingRank(id)]
    local suit = PLAYING_SUIT[Cards.playingSuit(id) + 1]
    -- Corners: the rank over a small suit, top left and bottom right.
    c:text(x + 10 * s, y + 10 * s, 60 * s, 44 * s, rank, UI.DISPLAY * s)
    c:image(suit, x + 20 * s, y + 58 * s, 40 * s, 40 * s)
    c:text(x + w - 70 * s, y + h - 54 * s, 60 * s, 44 * s, rank, UI.DISPLAY * s)
    c:image(suit, x + w - 60 * s, y + h - 98 * s, 40 * s, 40 * s)
    c:image(suit, x + (w - 96 * s) / 2, y + (h - 96 * s) / 2, 96 * s, 96 * s)
end

function Art.miniPlaying(c, x, y, w, h, id)
    local k = w / 76
    Art.frame(c, x, y, w, h, 2)
    if Cards.isJoker(id) then
        c:text(x, y + 6 * k, w, 26 * k, "JK", UI.BUTTON * k)
        c:image("joker", x + (w - 40 * k) / 2, y + h - 52 * k, 40 * k, 40 * k)
        return
    end
    c:text(x + 4, y + 8 * k, w - 8, 28 * k, Cards.RANK_SHORT[Cards.playingRank(id)], UI.UI * k)
    c:image(PLAYING_SUIT[Cards.playingSuit(id) + 1], x + (w - 40 * k) / 2, y + h - 52 * k, 40 * k, 40 * k)
end

--- A tarot card: Pamela Colman Smith's drawing, turned when reversed. The
-- drawing carries its own number and title, as the printed card does.
function Art.tarot(c, x, y, w, h, card)
    Art.frame(c, x, y, w, h)
    local i = 6 * w / 236
    c:image(string.format("tarot/%02d", card.id), x + i, y + i, w - 2 * i, h - 2 * i, card.reversed)
end

function Art.miniTarot(c, x, y, w, h, card)
    local k = w / 76
    Art.frame(c, x, y, w, h, 2)
    local id = card.id
    if Cards.isMajor(id) then
        local roman = Cards.ROMAN[id + 1]
        c:text(x + 2, y + 8 * k, w - 4, 28 * k, roman, c:fit(roman, w - 8, { UI.UI * k, UI.BUTTON * k }))
        local name = Cards.MAJOR_NAMES[id + 1]:gsub("^THE ", "")
        c:para(x + 3, y + 38 * k, w - 6, 46 * k, name, UI.TILE * k, { align = "center", bold = true })
    else
        c:text(x + 2, y + 4 * k, w - 4, 22 * k, Cards.RANK_WORDS[Cards.tarotRank(id)], UI.TILE * k)
        c:image(TAROT_SUIT[Cards.tarotSuit(id) + 1], x + (w - 40 * k) / 2, y + 30 * k, 40 * k, 40 * k)
    end
    if card.reversed then c:text(x + 2, y + h - 24 * k, w - 4, 20 * k, "REV", UI.TILE * k) end
end

-- The small cards are CrossDeck's size on a tall screen, a fifth smaller on
-- a 3:4 one, so the card above keeps its room.
local function miniScale(c) return c.H < 760 and 0.8 or 1 end

--- How tall the strip is: its label and the tallest small card.
function Art.stripHeight(c) return 30 + 112 * miniScale(c) end

--- The strip of earlier draws, newest on the left, from `top`.
function Art.earlier(c, deck, tarot, top)
    if #deck.history == 0 then return end
    local m = UI.MARGIN
    UI.label(c, top, "EARLIER")
    local k = miniScale(c)
    local w, h = 76 * k, (tarot and 112 or 106) * k
    local gap = math.min(12, (c.W - 2 * m - 20 - Cards.HISTORY * w) / (Cards.HISTORY - 1))
    for i = 1, #deck.history do
        local d = deck.history[#deck.history + 1 - i]
        local x = m + 10 + (i - 1) * (w + gap)
        if tarot then
            Art.miniTarot(c, x, top + 30, w, h, d)
        else
            Art.miniPlaying(c, x, top + 30, w, h, d.id)
        end
    end
end

return Art
