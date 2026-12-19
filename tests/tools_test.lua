-- Cards, Tarot, Hit Points and Clocks. Usage: luajit tests/tools_test.lua
package.path = "crossdeck.koplugin/?.lua;" .. package.path
local Cards = require("crossdeck/cards")
local Clocks = require("crossdeck/clocks")
local HP = require("crossdeck/hitpoints")

-- Playing cards: 52, or 54 with jokers; every card once; the strip keeps five.
local s = Cards.newPlaying()
assert(s.deck.size == 52 and #s.deck.order == 52)
s.jokers = true
Cards.shuffle(s.deck, false, s)
local seen = {}
for _ = 1, 54 do
    assert(Cards.draw(s.deck, 1, false) == 1)
    local id = s.deck.current[1].id
    assert(not seen[id] and id >= 0 and id < 54 and not s.deck.current[1].reversed)
    seen[id] = true
end
assert(Cards.draw(s.deck, 1, false) == 0 and #s.deck.history == 5)
assert(Cards.name(0, false) == "ACE OF SPADES" and Cards.name(53, false) == "JOKER"
    and Cards.name(25, false) == "KING OF HEARTS")

-- Tarot: the three arcana settings, the spread, names.
local t = Cards.newTarot()
assert(t.deck.size == 78 and t.deck.back == Cards.TAROT_BACK)
t.arcana = 1
Cards.shuffle(t.deck, true, t)
assert(t.deck.size == 22)
for _, id in ipairs(t.deck.order) do assert(id < 22) end
t.arcana = 2
Cards.shuffle(t.deck, true, t)
assert(t.deck.size == 56)
for _, id in ipairs(t.deck.order) do assert(id >= 22) end
assert(Cards.draw(t.deck, 3, true, true) == 3 and #t.deck.current == 3)
assert(Cards.name(17, true) == "THE STAR" and Cards.name(22 + 14 + 6, true) == "SEVEN OF CUPS")
assert(Cards.validDeck(t.deck, 78) and not Cards.validDeck({ order = { 99 } }, 78))

-- Hit points: clamped, the first counter's last eight changes, starts, names.
local h = HP.new()
HP.add(h, 1, -5); HP.add(h, 1, 1)
assert(h.value[1] == 16 and HP.changesLine(h) == "-5  +1")
for _ = 1, 10 do HP.add(h, 1, 1) end
assert(#h.change == HP.CHANGES)
HP.add(h, 2, -2000)
assert(h.value[2] == -HP.MAX and #h.change == HP.CHANGES)
HP.nextStart(h, 1)
assert(h.start[1] == 21 and h.value[1] == 21 and #h.change == 0)
HP.rename(h, 2, "Ogre chieftain of the hills")
assert(h.name[2] == "Ogre chieftain o" and HP.nameOf(h, 3) == "FOE 2")
HP.rename(h, 2, "Åsa Ödmansson-Lindqvist")
assert(#h.name[2] <= HP.NAME_BYTES and h.name[2]:sub(-1):byte() < 0xC0, "no half a character")

-- Clocks and tracks: up to four, names not repeated, slices, marks by rank, rolls.
local list = Clocks.new()
assert(Clocks.add(list, "clock") and Clocks.add(list, "clock") and Clocks.add(list, "track") and Clocks.add(list, "track"))
assert(not Clocks.add(list, "clock") and Clocks.name(list[2]) == "ALARM" and Clocks.name(list[4]) == "JOURNEY")
local c = list[1]
for _ = 1, 6 do Clocks.tick(c, 1) end
assert(c.filled == 4 and Clocks.isFull(c) and Clocks.status(c) == "FULL: IT HAPPENS")
Clocks.cycleSize(c)
assert(c.size == 6 and not Clocks.isFull(c))
local k = list[3]
assert(Clocks.sizeLabel(k) == "DANGEROUS")
for _ = 1, 3 do Clocks.tick(k, 1) end
assert(k.filled == 24 and Clocks.status(k) == "6 BOXES, 0 TICKS")
Clocks.progressRoll(k, function() return 4 end) -- both dice 5
assert(k.result == "strong" and Clocks.status(k) == "STRONG HIT: 6 vs 5, 5")
Clocks.tick(k, -1)
assert(k.filled == 16 and k.result == nil)
k.size = 4 -- epic: one tick a mark
Clocks.tick(k, 1)
assert(Clocks.status(k) == "4 BOXES, 1 TICK")
print("tools: ok")
