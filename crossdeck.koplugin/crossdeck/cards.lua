--[[--
Two decks: playing cards (52, or 54 with the jokers) and the tarot (all 78,
the 22 majors or the 56 minors). Draw one, or three for a tarot spread; the
cards on the table move to a strip of the last five. Ported from CrossDeck's
TabletopCore.

Card ids are CrossDeck's:
  playing: 0..51 is suit * 13 + rank - 1 (spades, hearts, diamonds, clubs;
           ace = 1 .. king = 13), 52 and 53 are the jokers.
  tarot:   0..21 the major arcana by number, 22..77 the minor arcana,
           22 + suit * 14 + rank - 1 (wands, cups, swords, pentacles;
           ace = 1 .. 10, page 11, knight 12, queen 13, king 14).
--]]--

local Cards = {}

Cards.PLAYING, Cards.JOKERS, Cards.TAROT, Cards.MAJORS = 52, 2, 78, 22
Cards.HISTORY = 5   -- earlier draws kept for the strip under the card
Cards.SPREAD = 3    -- past, present, future
Cards.TAROT_BACK = 2 -- the rays are tarot's; the diamonds and chevrons the playing deck's
Cards.ARCANA = { "ALL", "MAJOR", "MINOR" } -- 0, 1, 2

Cards.MAJOR_NAMES = {
    "THE FOOL", "THE MAGICIAN", "THE HIGH PRIESTESS", "THE EMPRESS", "THE EMPEROR", "THE HIEROPHANT",
    "THE LOVERS", "THE CHARIOT", "STRENGTH", "THE HERMIT", "WHEEL OF FORTUNE", "JUSTICE",
    "THE HANGED MAN", "DEATH", "TEMPERANCE", "THE DEVIL", "THE TOWER", "THE STAR",
    "THE MOON", "THE SUN", "JUDGEMENT", "THE WORLD" }
Cards.ROMAN = { "0", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X",
                "XI", "XII", "XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX", "XXI" }
Cards.RANK_WORDS = { "ACE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN",
                     "EIGHT", "NINE", "TEN", "PAGE", "KNIGHT", "QUEEN", "KING" }
Cards.RANK_SHORT = { "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K" }
Cards.PLAYING_RANKS = { "ACE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN",
                        "EIGHT", "NINE", "TEN", "JACK", "QUEEN", "KING" }
Cards.TAROT_SUITS = { "WANDS", "CUPS", "SWORDS", "PENTACLES" }
Cards.PLAYING_SUITS = { "SPADES", "HEARTS", "DIAMONDS", "CLUBS" }

function Cards.isMajor(id) return id < Cards.MAJORS end
function Cards.tarotSuit(id) return math.floor((id - Cards.MAJORS) / 14) end -- 0..3
function Cards.tarotRank(id) return (id - Cards.MAJORS) % 14 + 1 end
function Cards.isJoker(id) return id >= Cards.PLAYING end
function Cards.playingSuit(id) return math.floor(id / 13) end -- 0..3
function Cards.playingRank(id) return id % 13 + 1 end

--- "SEVEN OF CUPS", "THE STAR", "QUEEN OF HEARTS", "JOKER"
function Cards.name(id, tarot)
    if tarot then
        if Cards.isMajor(id) then return Cards.MAJOR_NAMES[id + 1] end
        return Cards.RANK_WORDS[Cards.tarotRank(id)] .. " OF " .. Cards.TAROT_SUITS[Cards.tarotSuit(id) + 1]
    end
    if Cards.isJoker(id) then return "JOKER" end
    return Cards.PLAYING_RANKS[Cards.playingRank(id)] .. " OF " .. Cards.PLAYING_SUITS[Cards.playingSuit(id) + 1]
end

local function rng0(n) return n <= 1 and 0 or math.random(0, n - 1) end

--- A deck: `order` holds the cards still to draw (the next is last);
-- `current` the cards on the table from the last draw ({ id, reversed });
-- `history` the earlier draws, newest last.
function Cards.newDeck()
    return { order = {}, size = 0, back = 0, current = {}, history = {} }
end

-- Gather every card back and shuffle. `opts.jokers` for the playing deck,
-- `opts.arcana` (0 all, 1 major, 2 minor) for the tarot.
function Cards.shuffle(deck, tarot, opts, rng)
    rng = rng or rng0
    opts = opts or {}
    deck.current = {}
    deck.history = {}
    -- Tarot always wears the rays; playing cards get the diamonds or the chevrons.
    deck.back = tarot and Cards.TAROT_BACK or rng(Cards.TAROT_BACK)
    local first, last
    if tarot then
        first = opts.arcana == 2 and Cards.MAJORS or 0
        last = opts.arcana == 1 and Cards.MAJORS or Cards.TAROT
    else
        first, last = 0, Cards.PLAYING + (opts.jokers and Cards.JOKERS or 0)
    end
    deck.size = last - first
    deck.order = {}
    for i = 1, deck.size do deck.order[i] = first + i - 1 end
    for i = deck.size, 2, -1 do
        local j = rng(i) + 1
        deck.order[i], deck.order[j] = deck.order[j], deck.order[i]
    end
end

--- Draws `n` cards (1 or 3). The cards on the table move to the strip.
-- Fewer are drawn if the deck runs short; returns how many.
function Cards.draw(deck, n, tarot, reversals, rng)
    rng = rng or rng0
    n = math.min(n, Cards.SPREAD, #deck.order)
    if n <= 0 then return 0 end
    for _, d in ipairs(deck.current) do
        table.insert(deck.history, d)
        while #deck.history > Cards.HISTORY do table.remove(deck.history, 1) end
    end
    deck.current = {}
    for i = 1, n do
        local id = table.remove(deck.order)
        deck.current[i] = { id = id, reversed = (tarot and reversals and rng(2) == 1) or false }
    end
    return n
end

--- Whether a saved deck is one this version can read.
function Cards.validDeck(d, max)
    if type(d) ~= "table" or type(d.order) ~= "table" or type(d.current) ~= "table" or type(d.history) ~= "table"
        or type(d.size) ~= "number" or d.size < 1 or d.size > max or #d.order > d.size then
        return false
    end
    for _, id in ipairs(d.order) do
        if type(id) ~= "number" or id < 0 or id >= max then return false end
    end
    for _, list in ipairs({ d.current, d.history }) do
        for _, c in ipairs(list) do
            if type(c) ~= "table" or type(c.id) ~= "number" or c.id < 0 or c.id >= max then return false end
        end
    end
    return true
end

--- The playing deck as CrossDeck starts it: no jokers, shuffled.
function Cards.newPlaying()
    local s = { jokers = false, deck = Cards.newDeck() }
    Cards.shuffle(s.deck, false, s)
    return s
end

--- The tarot as CrossDeck starts it: all 78, reversals on, one at a time.
function Cards.newTarot()
    local s = { reversals = true, spread = false, arcana = 0, deck = Cards.newDeck() }
    Cards.shuffle(s.deck, true, s)
    return s
end

return Cards
