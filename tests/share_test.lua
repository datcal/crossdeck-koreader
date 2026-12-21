-- A shared Cairn run, without the network: a main and two joined Kindles
-- passing messages by hand. Usage: luajit tests/share_test.lua
package.path = "crossdeck.koplugin/?.lua;" .. package.path
package.preload["gettext"] = function() return function(s) return s end end
local Wire = require("crossdeck/net/wire")
local S = require("crossdeck/cairn/sync")
local Run = require("crossdeck/cairn/run")
local C = require("crossdeck/cairn/character")
local Cb = require("crossdeck/cairn/combat")
local J = require("crossdeck/cairn/journal")
local D = require("crossdeck/cairn/data")
math.randomseed(7)

-- ---- the wire ---------------------------------------------------------------------------
local v = { "a", 2, 3.25, -7, true, false, { x = "line\none", [10] = "ten" }, s = "s4:{}n;T", e = {} }
local back = assert(Wire.decode(Wire.encode(v)))
assert(back[1] == "a" and back[2] == 2 and back[3] == 3.25 and back[4] == -7 and back[5] == true and back[6] == false)
assert(back[7].x == "line\none" and back[7][10] == "ten" and back.s == "s4:{}n;T" and next(back.e) == nil)
assert(Wire.encode({ b = 1, a = 2, [2] = 0, [1] = 0 }) == Wire.encode({ [1] = 0, a = 2, [2] = 0, b = 1 }), "keys in order")
assert(Wire.decode(Wire.encode(0.1)) == 0.1 and Wire.decode(Wire.encode(2 ^ 40)) == 2 ^ 40)
for _, bad in ipairs({ "", "x", "s5:ab", "n;", "nfoo;", "{s1:a", "{s1:an1;", "T1", "s-1:", "{{}n1;}" }) do
    assert(Wire.decode(bad) == nil, "refuses " .. bad)
end
local deep = {}
local cur = deep
for _ = 1, 100 do cur.x = {} cur = cur.x end
assert(not pcall(Wire.encode, deep))
assert(Wire.decode(string.rep("{s1:x", 100) .. "T" .. string.rep("}", 100)) == nil, "too deep")
assert(not pcall(Wire.encode, { f = 0 / 0 }))

-- ---- a little network: messages wait in a list until delivered ------------------------
local queue = {}
local function net() return queue end
local function deliver()
    -- Each message goes through the wire, as it would over the network.
    while #queue > 0 do
        local m = table.remove(queue, 1)
        m.to(assert(Wire.decode(Wire.encode(m.msg))))
    end
end

local function journalWith(run, fn)
    local before = J.run
    J.attach(run)
    fn()
    J.attach(before)
end

-- The main's run: a character, a fight.
local main = Run.new("The Ashen Vale")
main.party = { C.generate(), C.generate() }
main.party[1].name, main.party[2].name = "Nuja", "Leder"
main.current = 1
local hostPeers = {}
local host
host = S.host(main, function(peer, msg) table.insert(net(), { to = function(m) peer.inbox(m) end, msg = msg }) end,
    function() return hostPeers end)
local pin = main.shared.pin
assert(main.shared.role == "host" and #pin == 4 and type(main.shared.runId) == "string")
assert(main.party[1].id and main.party[2].id and main.party[1].id ~= main.party[2].id)
J.onAdd = nil

-- A guest: its own runs, its own journal hook.
local function guestKindle(device)
    local k = { runs = { Run.new("Mine") }, events = {} }
    local peer = { }
    table.insert(hostPeers, peer)
    k.peer = peer
    k.g = S.guest(nil, device, pin, function(runId)
        local r = Run.new("Joining")
        table.insert(k.runs, r)
        return r
    end)
    peer.inbox = function(m)
        local what, why = k.g:receive(m)
        table.insert(k.events, { what, why })
    end
    k.send = function(msg)
        if msg then
            table.insert(net(), { to = function(m)
                local what, why = host:receive(peer, m)
                k.hostSaid = { what, why }
            end, msg = msg })
        end
    end
    -- What a save on this Kindle does: lines it wrote go along, then the change.
    k.save = function()
        local msg, why = k.g:flush()
        k.refused = why
        k.send(msg)
        deliver()
    end
    k.write = function(fn)
        local before = J.onAdd
        J.onAdd = function(run, e) if run == k.g.run then k.g:journaled(e) end end
        journalWith(k.g.run, fn)
        J.onAdd = before
        k.save()
    end
    return k
end

-- Joining with a wrong code, then the right one.
local a = guestKindle("dev-a")
a.g.pin = "nope"
a.send(a.g:hello())
deliver()
assert(a.events[1][1] == "bye" and a.events[1][2]:find("code"))
a.g.pin = pin
a.events = {}
a.send(a.g:hello())
deliver()
assert(a.events[1][1] == "welcome", tostring(a.events[1][1]))
local ar = a.g.run
assert(#a.runs == 2 and ar == a.runs[2], "the copy is a run of its own")
assert(ar.name == "The Ashen Vale" and #ar.party == 2 and ar.party[1].name == "Nuja" and ar.shared.role == "guest")
assert(Wire.encode(ar.combat) == Wire.encode(main.combat) and Wire.encode(ar.time) == Wire.encode(main.time))
assert(ar.shared.seat == nil, "no character of its own yet")

-- The guest makes its character: it joins the party, and is its seat.
a.write(function()
    local ch = C.generate()
    ch.name = "Archie"
    table.insert(ar.party, ch)
    ar.current = #ar.party
    J.add("Archie joins the party.", "character")
end)
assert(a.refused == nil and a.hostSaid[1] == "changed", tostring(a.refused))
assert(#main.party == 3 and main.party[3].name == "Archie")
local archie = main.party[3].id
assert(main.shared.seats[archie] == "dev-a" and ar.shared.seat == archie)
assert(main.journal[#main.journal].t == "Archie joins the party.")
assert(#ar.journal == #main.journal and ar.journal[#ar.journal].p == nil, "the line came back as the main's")
assert(ar.party[ar.current].name == "Archie")

-- Its own sheet: a save and a ration are its to change; the line goes along.
local ach = ar.party[3]
a.write(function()
    C.save(ach, "str")
    ach.hp = ach.hp - 1
end)
assert(a.refused == nil and main.party[3].hp == ach.hp and main.party[3].last.r == ach.last.r)
assert(main.journal[#main.journal].t:find("^Archie: "))

-- Another's character, the time and the region are not: put back, with why.
local nujaHp = ar.party[1].hp
ar.party[1].hp = nujaHp + 10
a.save()
assert(a.refused == "another player's character" and ar.party[1].hp == nujaHp)
local day = ar.time.day
ar.time.day = 99
a.save()
assert(a.refused == "time and the watches" and ar.time.day == day)
a.write(function() J.add("A line that should not stay", "travel") ar.realm[1] = { points = {} } end)
assert(a.refused == "the regions" and #ar.realm == 0)
assert(ar.journal[#ar.journal].t ~= "A line that should not stay", "its line went too")
assert(#ar.journal == #main.journal)

-- A second guest joins and sees Archie.
local b = guestKindle("dev-b")
b.send(b.g:hello())
deliver()
local br = b.g.run
assert(#br.party == 3 and br.party[3].name == "Archie" and br.shared.seat == nil)
assert(#br.journal == #main.journal)

-- The main starts a fight; everyone sees it. A guest's attack goes to the main.
local foe = D.monsters[1]
Cb.addFoe(main.combat, foe)
journalWith(main, function() host:commit() end)
deliver()
assert(#ar.combat.foes == 1 and #br.combat.foes == 1 and ar.combat.foes[1].name == foe.name)
local fhp = ar.combat.foes[1].hp
a.write(function()
    ar.combat.foes[1].hp = fhp - 2
    J.add("Archie hits for 2.", "combat")
end)
assert(a.refused == nil and main.combat.foes[1].hp == fhp - 2 and br.combat.foes[1].hp == fhp - 2)
assert(br.journal[#br.journal].t == "Archie hits for 2." and #br.journal == #main.journal)

-- Two at once: the main changed the fight first, so the guest's goes back.
main.combat.foes[1].hp = 1
host:commit()                       -- sent, but not delivered yet
ar.combat.foes[1].hp = 0
local msg = a.g:flush()
assert(msg and msg.base < main.shared.rev)
a.send(msg)
deliver()
assert(a.hostSaid[1] == "refused" and a.hostSaid[2] == "stale")
assert(main.combat.foes[1].hp == 1 and ar.combat.foes[1].hp == 1, "the main's stays, everywhere")
local rejected = false
for _, e in ipairs(a.events) do if e[1] == "rejected" then rejected = true end end
assert(rejected)

-- The same guest twice in a row (before the first is answered) is not stale.
ach = ar.party[3]
ach.hp = ach.hp - 1
local m1 = a.g:flush()
ach.gold = ach.gold + 5
local m2 = a.g:flush()
a.send(m1) a.send(m2)
deliver()
assert(main.party[3].hp == ach.hp and main.party[3].gold == ach.gold)

-- The main changes a guest's character (damage in a fight): the guest sees it.
main.party[3].hp = 2
host:commit()
deliver()
assert(ar.party[3].hp == 2 and br.party[3].hp == 2)

-- A guest cannot make a second character, nor take another's out.
local extra = C.generate()
table.insert(ar.party, extra)
a.save()
assert(a.refused == "one character for each Kindle" and #ar.party == 3)
table.remove(ar.party, 1)
a.save()
assert(a.refused == "another player's character" and #ar.party == 3 and ar.party[1].name == "Nuja")

-- The other guest makes one; a full party is full.
b.write(function() local ch = C.generate() ch.name = "Bo" table.insert(br.party, ch) end)
assert(b.refused == nil and #main.party == 4 and br.shared.seat == main.party[4].id)
local c = guestKindle("dev-c")
c.send(c.g:hello()) deliver()
local cr = c.g.run
table.insert(cr.party, C.generate())
c.save()
assert(c.refused == "the party is full" and #cr.party == 4)

-- A fourth Kindle is one too many.
local d = guestKindle("dev-d")
d.send(d.g:hello()) deliver()
assert(d.events[1][1] == "bye" and d.events[1][2]:find("Three"))
table.remove(hostPeers)

-- Away and back: what changed meanwhile comes (only that); its own edits made
-- while away go after, when nobody else touched them.
local away = main.shared.rev
main.time.day = main.time.day + 1
host:commit()
queue = {}                           -- a was asleep: it missed this
ar.party[3].gold = 77                -- and changed its gold meanwhile
local hello = a.g:hello()
assert(hello.rev == away and hello.runId == main.shared.runId)
a.send(hello)
deliver()
assert(ar.time.day == main.time.day)
a.save()
assert(a.refused == nil and main.party[3].gold == 77)

-- The guest leaves the party (its character goes; its seat with it).
a.write(function()
    J.add("Archie leaves the party.", "character")
    table.remove(ar.party, 3)
    ar.current = 1
end)
assert(a.refused == nil and #main.party == 3 and main.shared.seats[archie] == nil)
assert(br.party[3].name == "Bo" and #br.party == 3)

-- The main's journal lines reach everyone; a guest's pending line keeps its place.
journalWith(main, function()
    J.onAdd = function(run, e) if run == main then host:journaled(e) end end
    J.add("Weather: rain.", "time")
    J.onAdd = nil
end)
host:commit()
deliver()
assert(br.journal[#br.journal].t == "Weather: rain." and #br.journal == #main.journal)

-- A version the main does not speak.
local e = guestKindle("dev-e")
table.remove(hostPeers, 3) -- c leaves to make room
local h = e.g:hello()
h.proto = 99
e.send(h) deliver()
assert(e.events[1][1] == "bye" and e.events[1][2]:find("version"))

-- Sharing again later (the main restarted) keeps the run's id and code,
-- and what did not change keeps its revision; what changed meanwhile is new.
local id, code = main.shared.runId, main.shared.pin
local before = Wire.decode(Wire.encode(main.shared.srev))
main.time.day = main.time.day + 1
local again = S.host(main, function() end, function() return {} end)
assert(main.shared.runId == id and main.shared.pin == code and again.sh.rev > 0)
assert(main.shared.srev.combat == before.combat and main.shared.srev.journal == before.journal)
assert(main.shared.srev.time == main.shared.rev)

-- A shared run saves and loads as any other (Run.load keeps `shared`).
local saved = Wire.decode(Wire.encode(main))
local loaded = Run.load(saved)
assert(loaded.shared and loaded.shared.role == "host" and loaded.shared.runId == id)
local gl = Run.load(Wire.decode(Wire.encode(br)))
assert(gl.shared.role == "guest" and gl.shared.seat == br.shared.seat)
assert(Run.load({ name = "x", shared = "junk" }).shared == nil)

print("share_test: all passed")
