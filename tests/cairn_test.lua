-- The packages and the Cairn package's rules. Usage: luajit tests/cairn_test.lua
package.path = "crossdeck.koplugin/?.lua;" .. package.path
package.preload["gettext"] = function() return function(s) return s end end
local D = require("crossdeck/cairn/data")
local C = require("crossdeck/cairn/character")
local O = require("crossdeck/cairn/oracle")
local R = require("crossdeck/cairn/region")
local T = require("crossdeck/cairn/time")
local Packages = require("crossdeck/packages")

-- A die that gives what it is told, then the lowest.
local function fixed(list)
    local i = 0
    return function(n)
        i = i + 1
        local v = list[i] or 0
        assert(v < n, "a d" .. n .. " cannot give " .. v)
        return v
    end
end

-- Packages: Standalone is the default and is CrossDeck's nine tools as before.
local std = Packages.get(nil)
assert(std.id == "standalone" and #Packages.toolsOf(std) == 9)
assert(Packages.get("nonsense").id == "standalone")
local cairn = Packages.get("cairn")
local ids = {}
for _, t in ipairs(Packages.toolsOf(cairn)) do table.insert(ids, t.id) end
assert(table.concat(ids, " ") == "cairn_character cairn_oracle cairn_rules dice cairn_combat cairn_time cairn_map cairn_journal")
local events, tools = {}, {}
for _, t in ipairs(Packages.allTools()) do
    assert(not events[t.event] and not tools[t.id], "each tool and gesture once: " .. t.id)
    events[t.event], tools[t.id] = true, true
    assert(t.module and t.title)
end
assert(Packages.tool("cairn_map").package == "cairn" and Packages.tool("dice").package == nil)
-- The saved Cairn state: runs, each checked part by part.
local Run = require("crossdeck/cairn/run")
local J = require("crossdeck/cairn/journal")
local part = Packages.stateParts()[1]
assert(part.key == "cairn_runs" and part.replaces == "cairn")
local runs = part.load(nil)
assert(#runs.list == 1 and runs.active == 1)
local s = runs.list[1]
assert(#s.party == 0 and s.current == 0 and #s.oracle.log == 0 and s.time.day == 1 and #s.realm == 0 and #s.journal == 0)
-- An older CrossDeck's single game becomes the first run, its region the realm's first.
local oldRegion = R.new()
runs = part.load(nil, function(k)
    return k == "cairn" and { party = { { name = 3 }, C.generate() }, current = 9, oracle = "x", time = { day = 2 },
                              region = oldRegion } or nil
end)
s = runs.list[1]
assert(#s.party == 1 and s.current == 1 and O.valid(s.oracle) and s.time.watch == 1 and #s.realm == 1 and s.at == 1)
assert(Run.region(s) == oldRegion and s.region == nil and #s.combat.foes == 0 and s.name == "First run")
runs = part.load({ list = { { name = "A" }, "broken", { name = "B", realm = { { points = {} } } } }, active = 7 })
assert(#runs.list == 3 and runs.active == 1 and runs.list[3].name == "B" and #runs.list[3].realm == 0)
-- attach: the run in play is state.cairn, and the journal writes to it.
local all = { cairn_runs = runs, dice = "kept" }
Packages.attach(all)
assert(all.cairn == runs.list[1] and J.run == all.cairn)
J.add("A note", "note")
assert(#all.cairn.journal == 1 and all.cairn.journal[1].w == "Day 1, morning" and J.line(all.cairn.journal[1]):find("Note: A note"))
-- RESET: the run in play starts over, its name kept; other runs and the shared tools stay.
runs.active = 3
Packages.attach(all)
all.cairn.party = { C.generate() }
cairn.reset(all)
assert(#all.cairn.party == 0 and all.cairn.name == "B" and runs.list[3] == all.cairn and #runs.list[1].journal == 1)
assert(all.dice == "kept" and std.reset and cairn.resetText)

-- Data: every table read in full.
assert(#D.backgrounds == 20 and #D.bonds == 20 and #D.omens == 20 and #D.scars == 12)
assert(#D.spells == 100 and #D.naming.adjectives == 100 and #D.naming.nouns == 100 and #D.relics > 40)
for _, t in ipairs(D.traits) do assert(#t.rows == 10, t.name) end
for _, b in ipairs(D.backgrounds) do
    assert(#b.names == 10 and #b.tables == 2 and #b.gear >= 4, b.name)
    for _, t in ipairs(b.tables) do assert(#t.rows == 6, b.name .. ": " .. t.q) end
end
assert(D.backgrounds[5].name == "Cutpurse" and D.weather.winter[6] == "Extreme")

-- Characters: rolled as Character Creation says.
for seed = 1, 300 do
    math.randomseed(seed)
    local ch = C.generate()
    assert(C.valid(ch))
    for _, a in ipairs(C.ATTRS) do assert(ch[a] >= 3 and ch[a] <= 18 and ch[a] == ch["max" .. a]) end
    assert(ch.hp >= 1 and ch.hp <= 6 and ch.age >= 12 and ch.age <= 50 and ch.gold >= 3 and ch.gold <= 18)
    assert(C.armor(ch) <= C.MAX_ARMOR)
    local slots = C.slots(ch)
    assert(#slots == C.SLOTS)
    assert(C.story(ch):find(C.background(ch).name, 1, true))
end
-- The Cutpurse: lowest rolls everywhere but the background.
local ch = C.generate(fixed({ 4 }))
assert(ch.name == "Arlo" and C.background(ch).name == "Cutpurse" and ch.str == 3 and ch.hp == 1 and ch.age == 12)
assert(C.armor(ch) == 1, "padded leather")
local slots, used = C.slots(ch)
-- Rations, torch, twin daggers (bulky: two slots), padded leather, lockpicks, fence cutters, catring.
assert(used == 8 and slots[3].kind == "item" and slots[4].second and slots[9].kind == "empty")
assert(C.petty(ch)[1] == "Black Outfit (petty)")
assert(C.addFatigue(ch, 1) and C.addFatigue(ch, 1) and not C.addFatigue(ch, 1), "ten slots at most")
assert(select(2, C.slots(ch)) == 10 and C.slots(ch)[9].kind == "fatigue")
-- Saves: equal or under passes, 1 always, 20 never.
ch.dex = 10
assert(C.save(ch, "dex", fixed({ 9 })) and C.save(ch, "dex", fixed({ 0 })) and not C.save(ch, "dex", fixed({ 10 })))
ch.dex = 20
assert(not C.save(ch, "dex", fixed({ 19 })) and C.lastLine(ch) == "DEX save: 20 against 20, FAILED")
-- HP and attributes stay between 0 and their maximum; rest restores HP.
ch.maxhp, ch.hp = 4, 4
C.add(ch, "hp", -10); assert(ch.hp == 0)
C.add(ch, "hp", 10); assert(ch.hp == 4)
C.add(ch, "hp", -3); C.rest(ch); assert(ch.hp == 4)
C.addMax(ch, "hp", 2); assert(ch.maxhp == 6 and ch.hp == 6)

-- The oracle: every table rolls, from Cairn's text only.
local o = O.new()
assert(O.fate(o, fixed({ 3 })).t == "In the PCs' favour" and O.fate(o, fixed({ 2 })).t == "Bad luck for the PCs")
assert(O.reaction(o, fixed({ 0, 0 })).t == "Hostile" and O.reaction(o, fixed({ 2, 3 })).t == "Curious")
assert(O.reaction(o, fixed({ 5, 5 })).t == "Helpful")
assert(O.consult(o, "dungeon_event", fixed({ 5 })).t == "Quiet")
local time = T.new()
time.season = 4
assert(O.consult(o, "weather", fixed({ 5 }), time).t == "Extreme" and time.extreme)
assert(O.consult(o, "weather", fixed({ 5 }), time).t == "Catastrophic", "Extreme twice running")
-- A die drop table leads to the table it names: a 4 is a Special room.
assert(O.consult(o, "dungeon_room", fixed({ 3, 0, 0 })).t:match("^Special: "))
local seen = {}
for seed = 1, 40 do
    math.randomseed(seed)
    for _, cat in ipairs(O.CATEGORIES) do
        for _, t in ipairs(cat.tables) do
            local r = O.consult(o, t[1], nil, time)
            assert(r and r.t ~= "" and r.b and not (r.t .. r.b):find("%[%u%l+%]") and r.k == t[1], t[1])
            seen[t[1]] = true
        end
    end
end
assert(seen.monster_new and seen.faction and seen.forest_seed and #o.log == O.LOG and O.valid(o))
for _, cat in ipairs(O.CATEGORIES) do assert(#cat.tables >= 1 and #cat.key <= 9, cat.key) end
assert(#O.CATEGORIES == 9)

-- Time: three watches a day, a new day's weather, an event each watch.
time = T.new()
T.nextWatch(time, fixed({ 0 }))
assert(time.watch == 2 and time.day == 1 and time.last.name == "Encounter" and #time.log == 1)
T.nextWatch(time, fixed({ 1 }))
T.nextWatch(time, fixed({ 0, 5 }))
assert(time.watch == 1 and time.day == 2 and time.weather == "Nice" and time.last.name == "Discovery")
assert(T.when(time) == "Day 2, morning")
T.nextTurn(time); T.dungeonEvent(time, fixed({ 1 }))
assert(time.turn == 1 and time.last.name == "Sign" and T.valid(time))

-- Regions: every point reachable along paths that are not hidden; no paths cross.
local function cross(g, p, q)
    local a, b, c, d = g.points[p.a], g.points[p.b], g.points[q.a], g.points[q.b]
    if p.a == q.a or p.a == q.b or p.b == q.a or p.b == q.b then return false end
    local function side(x, y, z) return (y.x - x.x) * (z.y - x.y) - (y.y - x.y) * (z.x - x.x) end
    return ((side(a, b, c) > 0) ~= (side(a, b, d) > 0)) and ((side(c, d, a) > 0) ~= (side(c, d, b) > 0))
end
for seed = 1, 200 do
    math.randomseed(seed)
    local g = R.new()
    assert(R.valid(g) and #g.points >= 4 and #g.points <= 9, "points: " .. #g.points)
    assert(g.points[1].type == "heart" and g.points[1].visited and g.at == 1)
    for i, p in ipairs(g.paths) do
        assert(R.watches(p) >= 1 and R.watches(p) <= 7)
        for j = i + 1, #g.paths do assert(not cross(g, p, g.paths[j]), "paths cross, seed " .. seed) end
    end
    local reach, todo = { [1] = true }, { 1 }
    while #todo > 0 do
        local i = table.remove(todo)
        for _, p in ipairs(g.paths) do
            local j = p.a == i and p.b or p.b == i and p.a or nil
            if j and p.kind ~= "hidden" and not reach[j] then reach[j] = true table.insert(todo, j) end
        end
    end
    for i = 1, #g.points do assert(reach[i], "unreachable point, seed " .. seed) end
    -- Walk somewhere: visit a neighbour, its neighbours become known.
    local p = g.paths[1]
    local to = p.a == 1 and p.b or p.b == 1 and p.a
    if to and R.known(p) then
        local _, w = R.travel(g, to, fixed({ 5 }))
        assert(g.at == to and g.points[to].visited and w == R.watches(p))
    end
end
-- Getting lost: a wilderness route, 3-in-6, adds a watch.
math.randomseed(7)
local g = R.new()
local p = g.paths[1]
p.route, p.kind = 3, "standard"
local to = p.a == g.at and p.b or p.a
g.at = p.a == g.at and p.a or p.b
local _, w, lost = R.travel(g, to, fixed({ 2 }))
assert(lost and w == R.watches(p) + 1)
-- Revealing finds the hidden paths from here.
p = g.paths[#g.paths]
p.kind, p.found = "hidden", nil
g.at = p.a
assert(not R.route(g, p.b) and R.hiddenHere(g) >= 1)
assert(R.reveal(g) >= 1 and p.found and R.route(g, p.b) == p and R.hiddenHere(g) == 0)
-- Growing: new points near where the party is, joined without crossings, up to the most.
math.randomseed(21)
g = R.new()
local before = #g.points
local added = 0
for _ = 1, 60 do
    g.at = math.random(#g.points)
    if R.grow(g) then added = added + 1 end
end
assert(#g.points > before and R.count(g) <= R.MAX_POINTS and added == #g.points - before)
for a = 1, #g.paths do
    for b = a + 1, #g.paths do
        local p1, p2 = g.paths[a], g.paths[b]
        assert(not R.crosses(g.points[p1.a], g.points[p1.b], g.points[p2.a], g.points[p2.b]), "grown paths cross")
    end
end
assert(R.valid(g))
-- A way out sits on the map's edge, joined up.
g.at = 1
local e = R.edge(g)
assert(e and g.points[e].type == "edge" and g.points[e].side)
local ep = g.points[e]
assert(ep.x < 0.05 or ep.x > 0.95 or ep.y < 0.05 or ep.y > 0.95, "on the map's edge")
local linked = false
for _, q in ipairs(g.paths) do if q.a == e or q.b == e then linked = true end end
assert(linked and R.valid(g))

-- Uses: a ration at a time; the last one goes.
local camper = C.generate(fixed({ 4 }))
local ri = C.find(camper, "Ration")
assert(camper.items[ri].t == "Rations (3 uses)" and C.useOne(camper, ri) == 2 and camper.items[ri].t == "Rations (2 uses)")
C.useOne(camper, ri); assert(camper.items[ri].t == "Rations (1 use)")
C.useOne(camper, ri); assert(not C.find(camper, "Ration"))
-- Make Camp: fed and rested, or deprived.
local fed = C.generate(fixed({ 4 }))
fed.fatigue, fed.hp = 2, 0
local lines = C.makeCamp({ fed, camper })
assert(fed.fatigue == 0 and fed.hp == fed.maxhp and not fed.deprived and camper.deprived and #lines == 2)
-- Supply: 1d4 for one, 1d6 for two; rations go where there is room.
local die, n, carried = C.supply({ fed }, fixed({ 3 }))
assert(die == 4 and n == 4 and carried == 2, "two free slots")
-- Wilderness actions move time on, and write the journal.
math.randomseed(3)
local A = require("crossdeck/cairn/actions")
local run = Run.new("Test")
J.attach(run)
run.party = { C.generate(), C.generate() }
A.newRegion(run)
assert(#run.realm == 1 and run.at == 1 and Run.region(run).at == 1)
assert(A.makeCamp(run) and run.time.watch == 2)
assert(A.supply(run):match("^Foraged 1d6") and run.time.watch == 3)
assert(A.explore(run, fixed({ 0, 0, 0, 2 })):match("^Found: .* Die of Fate 3: nothing more") and run.time.day == 2)
local count = #Run.region(run).points
assert(A.explore(run, function(n) return n == 6 and 5 or math.random(0, n - 1) end):find("Die of Fate 6: ") and #Run.region(run).points == count + 1)
local reg = Run.region(run)
reg.at = 1
run.time.weather = "Catastrophic"
local p1
for _, q in ipairs(reg.paths) do if (q.a == 1 or q.b == 1) and R.known(q) then p1 = q end end
local dest = p1.a == 1 and p1.b or p1.a
assert(not A.travel(run, dest))
run.time.weather = "Nice"
before = run.time.day * 3 + run.time.watch
local line = A.travel(run, dest, fixed({ 5, 0, 0, 0, 0, 0, 0, 0, 0 }))
assert(line and reg.at == dest and run.time.day * 3 + run.time.watch - before == R.watches(p1))
assert(A.weatherToll("Inclement", 1) == 2 and A.weatherToll("Inclement", 3) == 1 and select(2, A.weatherToll("Extreme", 2)))
-- The journal has it all: camp, weather, events, foraging, finds, the road.
local kinds = {}
for _, je in ipairs(run.journal) do kinds[je.k] = true end
assert(kinds.travel and kinds.event and kinds.time and #run.journal > 8)
-- Regions: a name, people and a faction; every point shows, details once visited.
assert(reg.info.name ~= "" and R.infoText(reg):find("FACTION"))
for _, pt in ipairs(reg.points) do assert(pt.seen) end
-- Through a way out into the next region, and back the same way.
reg.at = 1
local out = R.edgeAt(reg, nil, "east")
reg.at = select(2, (function() for _, q in ipairs(reg.paths) do if q.a == out then return q, q.b end if q.b == out then return q, q.a end end end)())
line = A.travel(run, out, fixed({ 5 }))
assert(line and #run.realm == 2 and run.at == 2 and line:find("Into "))
local next_ = Run.region(run)
local back = next_.points[next_.at]
assert(back.type == "edge" and back.side == "west" and back.to.region == 1 and reg.points[out].to.region == 2)
-- Back: walk to a neighbour and return through the way out.
local q2
for _, q in ipairs(next_.paths) do if q.a == next_.at or q.b == next_.at then q2 = q end end
q2.kind = "standard"
local nb = q2.a == next_.at and q2.b or q2.a
local entry = next_.at
A.travel(run, nb, fixed({ 5 }))
A.travel(run, entry, fixed({ 5 }))
assert(run.at == 1 and reg.at == out and #run.realm == 2)

-- Dungeons: 6-20 rooms numbered from the entrance, every room reachable.
local Dg = require("crossdeck/cairn/dungeon")
for seed = 1, 150 do
    math.randomseed(seed)
    local d = Dg.new(nil, "Test")
    assert(#d.rooms >= 6 and #d.rooms <= 20 and d.rooms[1].entrance and Dg.valid(d))
    local reach, todo = { [1] = true }, { 1 }
    while #todo > 0 do
        local i = table.remove(todo)
        for _, q in ipairs(d.paths) do
            local j = q.a == i and q.b or q.b == i and q.a or nil
            if j and q.kind ~= "hidden" and not reach[j] then reach[j] = true table.insert(todo, j) end
        end
    end
    for i = 1, #d.rooms do assert(reach[i], "unreachable room, seed " .. seed) end
    for _, r in ipairs(d.rooms) do assert(Dg.LETTERS[r.type] and r.t ~= "" and r.b ~= "") end
end
-- In and out: entering is a new area (an event), moving takes a turn, LEAVE from room 1 only.
math.randomseed(5)
local drun = Run.new("Delve")
J.attach(drun)
drun.party = { C.generate(fixed({ 4 })) }
A.newRegion(drun)
local dreg = Run.region(drun)
dreg.points[dreg.at].type = "dungeon"
assert(Dg.enter(drun) and drun.inside == dreg.at and drun.time.mode == "dungeon" and drun.time.turn == 1)
local d = Dg.current(drun)
assert(d.rooms[1].visited and d.at == 1)
assert(Dg.rest(drun) == nil, "no rest without light")
assert(Dg.light(drun):find("lights a torch") and d.lit)
local nextRoom
for _, q in ipairs(d.paths) do
    if (q.a == 1 or q.b == 1) and q.kind ~= "hidden" then nextRoom = q.a == 1 and q.b or q.a end
end
d.rooms[nextRoom].type = "trap"
d.rooms[nextRoom].found, d.rooms[nextRoom].sprung = nil, nil
local str, dex = drun.party[1].str, drun.party[1].dex
assert(Dg.move(drun, nextRoom, fixed({ 1, 0, 1, 3, 5 })):find("trap springs") and d.at == nextRoom)
assert(drun.party[1].str + drun.party[1].dex < str + dex and drun.time.turn == 2)
assert(select(2, Dg.leave(drun)):find("entrance"))
Dg.search(drun, fixed({ 5 }))
assert(drun.time.turn == 3 and d.rooms[nextRoom].searched)
Dg.move(drun, 1)
assert(Dg.leave(drun) and drun.inside == nil and drun.time.mode == "wilds")
-- The dungeon stays where it is: going back in finds the same rooms.
Dg.enter(drun)
assert(Dg.current(drun) == d and d.rooms[nextRoom].visited)
local dkinds = {}
for _, je in ipairs(drun.journal) do dkinds[je.k] = true end
assert(dkinds.dungeon and dkinds.event)

-- Combat.
local Cb = require("crossdeck/cairn/combat")
local B = require("crossdeck/cairn/bestiary")
assert(#D.monsters >= 80 and B.find("Goblin").hp == 4 and #B.groups() == 20)
local cb = Cb.new()
local hero = C.generate(fixed({ 4 }))
hero.hp, hero.maxhp, hero.str, hero.maxstr, hero.dex = 4, 4, 10, 10, 10
local w = Cb.weapons(hero)
assert(w[1].name == "Twin Daggers" and #w[1].dice == 2 and w[#w].name == "Unarmed")
local g1 = Cb.addFoe(cb, B.find("Goblin"))
local g2 = Cb.addFoe(cb, B.find("Goblin"))
assert(g1.name == "Goblin" and g2.name == "Goblin 2" and cb.start == 2)
Cb.begin(cb, { hero }, fixed({ 14 }))
assert(cb.round == 1 and not Cb.canAct(cb, 1, hero), "15 against DEX 10 fails")
Cb.nextRound(cb)
assert(Cb.canAct(cb, 1, hero))
-- Twin daggers, 2 and 6: keep 6; the goblin has 4 HP and no armour: 2 to STR (8),
-- STR save 15: fails, dead. First casualty: morale on WIL 8, 20: they flee.
Cb.pcAttack(cb, hero, w[1], nil, 1, fixed({ 1, 5, 14, 19 }))
assert(g1.state == "dead" and g1.str == 6 and g2.state == "fled", cb.log[#cb.log])
-- A foe's hit: 4 damage less 1 Armor takes the hero's 4 HP to 1; then exactly to 0: a scar.
local g3 = Cb.addFoe(cb, B.find("Goblin"))
g3.state = "fighting"
Cb.foeAttack(cb, 3, 1, { hero }, hero, nil, fixed({ 3 }))
assert(hero.hp == 1)
Cb.foeAttack(cb, 3, 1, { hero }, hero, nil, fixed({ 1 }))
assert(hero.hp == 0 and cb.log[#cb.log]:find("Scar 1, Lasting Scar"), cb.log[#cb.log])
-- Past 0 HP: to STR, then a STR save; a failure is Critical Damage.
Cb.hurt(cb, hero, 3, false, fixed({ 19 }))
assert(hero.str == 7 and hero.down == "crit" and not Cb.canAct(cb, 1, hero))
Cb.finish(cb, { hero })
assert(cb.round == 0 and #cb.foes == 0 and not hero.down and Cb.valid(cb))

-- Spellbooks: named from the background's text, found among all 316 spells, cast for a Fatigue.
assert(#D.moreSpells == 216 and C.spell("adaptive skin").name == "Adaptive Skin" and C.spell("Read Mind"))
local mage = C.generate(fixed({ 4 }))
mage.items = { { t = "Spellbook: Read Mind" }, { t = "Scroll: Arcane Eye", p = true } }
mage.fatigue = 0
assert(C.spellText(mage.items[1], mage):find("^Read Mind: "))
assert(C.cast(mage, 1, false) == mage.name .. " casts Read Mind and adds a Fatigue." and mage.fatigue == 1 and #mage.items == 2)
assert(C.cast(mage, 2, true, fixed({ 0 })):find("WIL save 1: it works") and #mage.items == 1)
for _ = 1, 9 do C.addFatigue(mage, 1) end
assert(C.cast(mage, 1, false):find("no room for the Fatigue: drop an item"))
local magicFound = 0
for bi, b in ipairs(D.backgrounds) do
    for i, t in ipairs(b.tables) do
        for r = 1, #t.rows do
            local picks = { 1, 1 }
            picks[i] = r
            for _, it in ipairs(C.gear(bi, picks)) do
                local kind, name = C.magic(it)
                if kind and it.t:find(":") then
                    assert(C.spell(name), "no such spell: " .. it.t)
                    magicFound = magicFound + 1
                end
            end
        end
    end
end
assert(magicFound >= 6)

-- Rules: every section has text.
local rules = require("crossdeck/cairn/rules")
assert(#rules == 10)
for _, r in ipairs(rules) do assert(#r.text > 200 and not r.text:find("%*%*"), r.title) end

print("cairn ok")
