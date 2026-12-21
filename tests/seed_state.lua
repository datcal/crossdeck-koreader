-- Writes a busy CrossDeck state for screenshots: twelve rolled dice and an
-- oracle log ending on a long reading. With "cairn" after OUT, the menu shows
-- the Cairn package, with a party of three, readings, a day on the road, a
-- region partly walked, a fight and a journal ("cairn dungeon": inside a
-- dungeon too). Usage: luajit tests/seed_state.lua OUT [cairn [dungeon]]
package.path = "crossdeck.koplugin/?.lua;" .. package.path
local Cards = require("crossdeck/cards")
local Clocks = require("crossdeck/clocks")
local Dice = require("crossdeck/dice")
local HP = require("crossdeck/hitpoints")
local Map = require("crossdeck/mapcrawl")
local Turns = require("crossdeck/turns")
local Oracle = require("crossdeck/oracle")
math.randomseed(3)
local d = Dice.new()
for k = 0, 6 do Dice.add(d, k) end
for _ = 1, 3 do Dice.add(d, 5) end
Dice.roll(d); Dice.roll(d); Dice.roll(d)
local o = Oracle.new()
for kind = 0, 9 do Oracle.consult(o, nil, kind) end
o.genre = Oracle.MYSTERY
Oracle.consult(o, nil, 3)
local cards = Cards.newPlaying()
for _ = 1, 4 do Cards.draw(cards.deck, 1, false) end
local tarot = Cards.newTarot()
tarot.spread = true
Cards.draw(tarot.deck, 3, true, true)
Cards.draw(tarot.deck, 3, true, true)
local hp = HP.new()
hp.shown = 2
HP.add(hp, 1, -3); HP.add(hp, 2, -11)
HP.rename(hp, 2, "Ogre chieftain")
local clocks = Clocks.new()
Clocks.add(clocks, "clock"); Clocks.tick(clocks[1], 1); Clocks.tick(clocks[1], 1)
Clocks.add(clocks, "track"); for _ = 1, 3 do Clocks.tick(clocks[2], 1) end
Clocks.add(clocks, "clock"); Clocks.cycleSize(clocks[3])
local turns = Turns.new()
for i, n in ipairs({ "Mira", "Wolf", "Goblin archer", "Brother Aldo", "Ogre chieftain" }) do
    Turns.add(turns, n, 8 + i * 2)
end
Turns.toggleOut(turns, 3); Turns.next(turns); Turns.next(turns)
local map = Map.new(0, 12345)
for _, step in ipairs({ { 3, 6 }, { 3, 5 }, { 3, 4 }, { 4, 4 }, { 2, 4 }, { 2, 3 }, { 2, 2 }, { 3, 2 } }) do
    Map.tapAt(map, step[1], step[2])
end
local function dump(v, ind)
    if type(v) ~= "table" then return type(v) == "string" and string.format("%q", v) or tostring(v) end
    local out = { "{\n" }
    for k, x in pairs(v) do
        local key = type(k) == "number" and "[" .. k .. "]" or '["' .. k .. '"]'
        table.insert(out, ind .. "    " .. key .. " = " .. dump(x, ind .. "    ") .. ",\n")
    end
    return table.concat(out) .. ind .. "}"
end
local state = { version = 1, dice = d, oracle = o, cards = cards, tarot = tarot, hp = hp, clocks = clocks,
    turns = turns, map = map }
if arg[2] == "cairn" then
    local C = require("crossdeck/cairn/character")
    local Cb = require("crossdeck/cairn/combat")
    local B = require("crossdeck/cairn/bestiary")
    local O = require("crossdeck/cairn/oracle")
    local R = require("crossdeck/cairn/region")
    local A = require("crossdeck/cairn/actions")
    local J = require("crossdeck/cairn/journal")
    local Run = require("crossdeck/cairn/run")
    local cairn = Run.new("The Ashen Road")
    J.attach(cairn)
    math.randomseed(11)
    for _ = 1, 3 do table.insert(cairn.party, C.generate()) end
    local hero = cairn.party[1]
    table.insert(cairn.party[2].items, C.spellbook(C.randomSpell(nil, true)))
    C.save(hero, "dex")
    C.addFatigue(hero, 1)
    J.add("The party meets at the crossroads inn, hired to find the lost caravan.", "note")
    A.newRegion(cairn)
    cairn.time.season = 3
    A.makeCamp(cairn)
    local g = Run.region(cairn)
    for _ = 1, 3 do R.grow(g) end
    for _ = 1, 2 do
        for j = 1, #g.points do
            if j ~= g.at and R.route(g, j) and not g.points[j].visited then
                A.travel(cairn, j)
                break
            end
        end
    end
    O.fate(cairn.oracle)
    for _, id in ipairs({ "relic", "monster", "dungeon_room", "npc" }) do
        O.consult(cairn.oracle, id, nil, cairn.time)
    end
    local cb = cairn.combat
    Cb.addFoe(cb, B.find("Goblin"))
    Cb.addFoe(cb, B.find("Goblin"))
    Cb.addFoe(cb, B.find("Hobgoblin"))
    Cb.begin(cb, cairn.party)
    Cb.nextRound(cb)
    Cb.pcAttack(cb, hero, Cb.weapons(hero)[1], nil, 1)
    Cb.foeAttack(cb, 3, 1, cairn.party, cairn.party[2])
    -- A second run, to show there can be several.
    local other = Run.new("Winter in the Fens")
    state.package = "cairn"
    state.cairn_runs = { list = { cairn, other }, active = 1 }
    -- With "dungeon": the party stands in a dungeon, a few rooms in.
    if arg[3] == "dungeon" then
        local Dg = require("crossdeck/cairn/dungeon")
        g.points[g.at].type = "dungeon"
        Dg.enter(cairn)
        Dg.light(cairn)
        local d = Dg.current(cairn)
        for _ = 1, 3 do
            for _, q in ipairs(d.paths) do
                local j = q.a == d.at and q.b or q.b == d.at and q.a or nil
                if j and Dg.known(q) and not d.rooms[j].visited then Dg.move(cairn, j) break end
            end
        end
        Dg.search(cairn)
    end
end
local f = assert(io.open(arg[1], "w"))
f:write("return " .. dump(state, "") .. "\n")
f:close()
