-- The network under a shared run: a main and two joined Kindles in one
-- process, over real sockets on this computer. Needs LuaSocket; KOReader's
-- own has it:
--   K=~/.local/share/crossdeck-ko/squashfs-root/usr/lib/koreader
--   LUA_PATH="$K/common/?.lua;;" LUA_CPATH="$K/common/?.so;;" $K/luajit tests/link_test.lua
package.path = "crossdeck.koplugin/?.lua;" .. package.path
package.preload["gettext"] = function() return function(s) return s end end
local ok = pcall(require, "socket")
if not ok then
    print("link_test: skipped (no LuaSocket)")
    return
end
local socket = require("socket")
local Link = require("crossdeck/net/link")
local S = require("crossdeck/cairn/sync")
local Run = require("crossdeck/cairn/run")
local C = require("crossdeck/cairn/character")

-- Codes.
assert(Link.code("192.168.1.42", "5813") == "42 5813")
local h, p = Link.parseCode("42 5813", "192.168.1.7")
assert(h == "192.168.1.42" and p == "5813")
h, p = Link.parseCode("425813", "10.0.0.9")
assert(h == "10.0.0.42" and p == "5813")
h, p = Link.parseCode("192.168.5.20 · 0042", "10.0.0.9")
assert(h == "192.168.5.20" and p == "0042")
assert(Link.parseCode("12", "10.0.0.9") == nil and Link.parseCode("999 1234", "10.0.0.9") == nil)
assert(Link.parseCode("42 5813", nil) == nil)

local port = 47000 + math.random(0, 900)
local server = assert(Link.listen(port))

-- The main.
local main = Run.new("Over the wire")
main.party = { C.generate() }
-- A long journal, so messages are big and arrive in pieces.
for i = 1, 400 do main.journal[i] = { w = "Day 1", k = "note", t = string.rep("word ", 40) .. i } end
local host = S.host(main, function(peer, msg) server:send(peer, msg) end, function() return server:list() end)

local function guest(device)
    local k = { runs = {}, said = {} }
    k.g = S.guest(nil, device, main.shared.pin, function()
        local r = Run.new("x")
        table.insert(k.runs, r)
        return r
    end)
    k.c = assert(Link.connect("127.0.0.1", port))
    k.pump = function()
        k.c:pump(function() k.c:send(k.g:hello()) end,
            function(msg) table.insert(k.said, (k.g:receive(msg))) end,
            function(why) k.closed = why end)
    end
    return k
end

local a, b = guest("A"), guest("B")
local joined = {}
local function pumpAll(seconds, until_)
    local stop = socket.gettime() + seconds
    while socket.gettime() < stop do
        server:pump(function(peer, msg)
            local what, who = host:receive(peer, msg)
            if what == "joined" then table.insert(joined, who) end
        end, function() end)
        a.pump() b.pump()
        if until_ and until_() then return true end
        socket.sleep(0.005)
    end
    return false
end

assert(pumpAll(5, function() return a.g.run and b.g.run and #a.g.run.journal == 400 and #b.g.run.journal == 400 end),
    "both joined and got the whole run")
assert(#joined == 2 and a.g.run.name == "Over the wire" and #a.g.run.party == 1)

-- A makes a character; B sees it.
local ch = C.generate()
ch.name = "Wired"
table.insert(a.g.run.party, ch)
local msg = assert(a.g:flush())
a.c:send(msg)
assert(pumpAll(5, function() return #b.g.run.party == 2 end))
assert(b.g.run.party[2].name == "Wired" and #main.party == 2 and a.g.run.shared.seat == main.party[2].id)

-- B goes away; the main sees it gone. Its next hello gets only what changed.
b.c:close()
pumpAll(0.3)
assert(#server:list() == 1)
main.time.day = 5
host:commit()
pumpAll(0.3)
assert(a.g.run.time.day == 5 and b.g.run.time.day == 1)
local bRun = b.g.run
b.c = assert(Link.connect("127.0.0.1", port))
b.said = {}
assert(pumpAll(5, function() return bRun.time.day == 5 end))
assert(b.said[1] == "welcome")

-- Garbage on the line closes that connection, nothing else.
local bad = socket.tcp()
bad:connect("127.0.0.1", port)
bad:send("not a length\n")
pumpAll(0.3)
assert(#server:list() == 2)
bad:close()

-- Nobody there.
local nobody = Link.connect("127.0.0.1", port + 1)
local why
local stop = socket.gettime() + 7
while not why and socket.gettime() < stop do
    if nobody then nobody:pump(function() end, function() end, function(w) why = w end) else why = "refused at once" end
    socket.sleep(0.01)
end
assert(why, "a failed connection is noticed")

server:close()
print("link_test: all passed")
