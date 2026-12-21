--[[--
A shared run: one Kindle (the main) keeps the run, others join it with a
code and follow it. This is what they say to each other, without the
network (see cairn/share.lua for that).

The run is cut into slices: each character ("ch:<id>"), the party's order
("party"), and each other part of the run (combat, oracle, time, realm...).
The main says which slices changed, with a revision number; a joined
Kindle (a guest) applies them where they are, so a screen or dialog that
holds a character still holds the same table.

A guest plays its own character: it changes that character, the fight and
the oracle with the screens as they are, and what it changed goes to the
main as slices, with the revision it saw. The main takes the change if
nobody else changed those slices since, and sends the result to everyone;
otherwise it says no and sends the guest the whole run again. Anything
else a guest changes (time, regions, another's character) is put back
at once, with a message. The journal is the main's: a guest's lines go
with its change and come back in the main's order.

Each side is an object that takes messages (receive) and the run's saves
(commit / flush), and gives back what to send; the network is elsewhere.
--]]--

local Wire = require("crossdeck/net/wire")

local S = {}

S.PROTO = 1        -- both sides must speak the same
S.MAX_GUESTS = 3
S.JOURNAL_MAX = 400

-- Parts of a run that are each device's own: which character the sheet
-- shows, and the sharing itself. The journal goes its own way.
local LOCAL = { current = true, shared = true, journal = true }
S.LOCAL = LOCAL

-- What a guest may change besides its own character (an encounter: the
-- party's choice, which can start the fight).
S.GUEST_MAY = { combat = true, oracle = true, encounter = true }

-- What a refused slice is, in a message.
local WHAT = {
    time = "time and the watches", realm = "the regions", at = "the regions", inside = "the dungeon",
    name = "the run's name", party = "the party", encounter = "the encounter",
}

function S.what(key)
    if type(key) ~= "string" then return "that" end
    if key:sub(1, 3) == "ch:" then return "another player's character" end
    return WHAT[key] or key
end

local function newId()
    local t = {}
    for i = 1, 8 do t[i] = string.char(97 + math.random(0, 25)) end
    return table.concat(t)
end
S.newId = newId

--- Gives every character an id, which slices go by.
function S.ids(run)
    for _, ch in ipairs(run.party) do
        if type(ch.id) ~= "string" or ch.id == "" then ch.id = newId() end
    end
end

--- The run's slices: key -> value, and key -> the value as a string.
function S.slices(run)
    local vals, enc = {}, {}
    for k, v in pairs(run) do
        if type(k) == "string" and not LOCAL[k] and k ~= "party" then
            vals[k] = v
        end
    end
    local order = {}
    for i, ch in ipairs(run.party) do
        order[i] = ch.id
        vals["ch:" .. tostring(ch.id)] = ch
    end
    vals.party = order
    for k, v in pairs(vals) do enc[k] = Wire.encode(v) end
    return vals, enc
end

local function partyIds(run)
    local ids = {}
    for i, ch in ipairs(run.party) do ids[i] = ch.id end
    return ids
end

-- Puts `new`'s fields into `old`, so whoever holds `old` sees them.
local function inPlace(old, new)
    for k in pairs(old) do if new[k] == nil then old[k] = nil end end
    for k, v in pairs(new) do old[k] = v end
end

--- Applies slices (and removes the keys in `gone`) where they are.
function S.apply(run, slices, gone)
    local byId = {}
    for _, ch in ipairs(run.party) do if ch.id then byId[ch.id] = ch end end
    for k, v in pairs(slices or {}) do
        if type(k) ~= "string" or LOCAL[k] then -- never from outside
        elseif k:sub(1, 3) == "ch:" then
            local id = k:sub(4)
            if type(v) == "table" then
                if byId[id] then inPlace(byId[id], v) else byId[id] = v end
            end
        elseif k ~= "party" then
            if type(run[k]) == "table" and type(v) == "table" then inPlace(run[k], v) else run[k] = v end
        end
    end
    for _, k in ipairs(gone or {}) do
        if type(k) == "string" and not LOCAL[k] and k ~= "party" and k:sub(1, 3) ~= "ch:" then run[k] = nil end
    end
    local order = slices and slices.party
    if type(order) == "table" then
        -- The character the sheet shows stays the same one, wherever it is now.
        local shown = run.party[run.current]
        local shownId = shown and shown.id
        for i = #run.party, 1, -1 do run.party[i] = nil end
        for _, id in ipairs(order) do
            if byId[id] then table.insert(run.party, byId[id]) end
        end
        run.current = #run.party > 0 and 1 or 0
        for i, ch in ipairs(run.party) do if ch.id == shownId then run.current = i end end
    end
end

-- A journal line as it travels: only what J.add makes.
local function cleanEntry(e)
    if type(e) ~= "table" or type(e.t) ~= "string" or e.t == "" or type(e.w) ~= "string" then return nil end
    local J = require("crossdeck/cairn/journal")
    return { w = e.w, k = J.KINDS[e.k] and e.k or "note", t = e.t:sub(1, 4000) }
end
S.cleanEntry = cleanEntry

local function append(run, entries)
    if type(run.journal) ~= "table" then run.journal = {} end
    for _, e in ipairs(entries or {}) do
        local c = cleanEntry(e)
        if c then table.insert(run.journal, c) end
    end
    while #run.journal > S.JOURNAL_MAX do table.remove(run.journal, 1) end
end

local function contains(list, x)
    for _, v in ipairs(list) do if v == x then return true end end
    return false
end
S.contains = contains

--[[--
Whether a guest may make a change. `old` is the party's order before it,
`seats` says whose each character is (id -> device), `srev`/`sby` when
and by whom each slice last changed (nil on the guest's own check).
Returns nil when it may, or why not and the slice.
--]]--
function S.check(old, seats, device, msg, srev, sby)
    local C = require("crossdeck/cairn/character")
    local slices = type(msg.slices) == "table" and msg.slices or {}
    local mine
    for id, d in pairs(seats) do if d == device and contains(old, id) then mine = id end end
    local function stale(k)
        return srev and (srev[k] or 0) > (msg.base or 0) and sby[k] ~= device
    end
    -- The party's order: only one's own character comes or goes.
    local added
    if slices.party ~= nil then
        local new = slices.party
        if type(new) ~= "table" or #new > C.PARTY then return "the party is full", "party" end
        local removed = {}
        for _, id in ipairs(old) do if not contains(new, id) then table.insert(removed, id) end end
        for _, id in ipairs(removed) do
            if id ~= mine then return S.what("ch:" .. id), "ch:" .. id end
        end
        local adds = {}
        for _, id in ipairs(new) do
            if type(id) ~= "string" then return "a broken party", "party" end
            if not contains(old, id) then table.insert(adds, id) end
        end
        if #adds > 1 then return "one character for each Kindle", "party" end
        if #adds == 1 then
            if mine and not contains(removed, mine) then return "one character for each Kindle", "party" end
            added = adds[1]
        end
        -- The others keep their order.
        local a, b = {}, {}
        for _, id in ipairs(old) do if not contains(removed, id) then table.insert(a, id) end end
        for _, id in ipairs(new) do if id ~= added then table.insert(b, id) end end
        if #a ~= #b then return "a broken party", "party" end
        for i = 1, #a do if a[i] ~= b[i] then return S.what("party"), "party" end end
        if stale("party") then return "stale", "party" end
    end
    for k, v in pairs(slices) do
        if type(k) ~= "string" then return "a broken change", "?" end
        if k == "party" then -- checked above
        elseif S.GUEST_MAY[k] then
            local ok
            if k == "combat" then ok = require("crossdeck/cairn/combat").valid(v)
            elseif k == "encounter" then ok = v ~= nil and require("crossdeck/cairn/encounter").valid(v)
            else ok = require("crossdeck/cairn/oracle").valid(v) end
            if not ok then return "a broken " .. k, k end
        elseif k:sub(1, 3) == "ch:" then
            local id = k:sub(4)
            if contains(old, id) then
                if id ~= mine then return S.what(k), k end
            elseif id ~= added then
                return S.what(k), k
            end
            if not C.valid(v) or v.id ~= id then return "a broken character", k end
        else
            return S.what(k), k
        end
        if stale(k) then return "stale", k end
    end
    if added and type(slices["ch:" .. added]) ~= "table" then return "a broken party", "party" end
    for _, k in ipairs(type(msg.gone) == "table" and msg.gone or {}) do
        if k == "encounter" then
            if stale(k) then return "stale", k end
        elseif k ~= "ch:" .. tostring(mine) then
            return S.what(k), k
        end
    end
    return nil
end

-- ---- the main -------------------------------------------------------------------------

local Host = {}
Host.__index = Host
S.Host = Host

--[[--
Starts sharing `run`. `send(peer, msg)` sends one message; `peers()` lists
those connected. A run shared before keeps its id and code, so the others
can come back to it.
--]]--
function S.host(run, send, peers)
    local sh = type(run.shared) == "table" and run.shared.role == "host" and run.shared or {}
    run.shared = sh
    sh.role = "host"
    sh.runId = type(sh.runId) == "string" and sh.runId or newId()
    sh.pin = type(sh.pin) == "string" and sh.pin or string.format("%04d", math.random(0, 9999))
    sh.seats = type(sh.seats) == "table" and sh.seats or {}
    sh.rev = (type(sh.rev) == "number" and sh.rev or 0) + 1
    -- When and by whom each slice last changed, and a checksum of it, kept
    -- with the run: a slice that changed while the run was not shared
    -- counts as changed now; the rest keep their revision, so what a guest
    -- changed while away can still go in.
    sh.srev = type(sh.srev) == "table" and sh.srev or {}
    sh.sby = type(sh.sby) == "table" and sh.sby or {}
    sh.sum = type(sh.sum) == "table" and sh.sum or {}
    S.ids(run)
    local h = setmetatable({ run = run, sh = sh, send = send, peers = peers, jadd = {} }, Host)
    local vals, enc = S.slices(run)
    for k, e in pairs(enc) do
        local sum = S.checksum(e)
        if sh.sum[k] ~= sum then sh.srev[k], sh.sby[k], sh.sum[k] = sh.rev, "main", sum end
    end
    for k in pairs(sh.sum) do
        if enc[k] == nil then sh.srev[k], sh.sby[k], sh.sum[k] = sh.rev, "main", nil end
    end
    local jsum = S.checksum(Wire.encode(run.journal or {}))
    if sh.jsum ~= jsum then sh.srev.journal, sh.sby.journal, sh.jsum = sh.rev, "main", jsum end
    h.enc = enc
    return h
end

--- A number that changes when the string does (djb2).
function S.checksum(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
    return h
end

--- A journal line written on the main, to go with the next change.
function Host:journaled(e)
    local c = cleanEntry(e)
    if c then table.insert(self.jadd, c) end
end

--- Whose a character is: a device, or nil for the main's.
function Host:seatOf(device)
    for id, d in pairs(self.sh.seats) do
        if d == device and self.enc["ch:" .. id] then return id end
    end
end

-- What a guest gets on joining: everything, or what changed since `rev`.
function Host:welcome(device, rev)
    local sh = self.sh
    local vals = S.slices(self.run)
    local msg = { op = "welcome", runId = sh.runId, rev = sh.rev, seat = self:seatOf(device), slices = {}, gone = {} }
    if type(rev) == "number" and rev <= sh.rev then
        for k, r in pairs(sh.srev) do
            if r > rev and k ~= "journal" then
                if vals[k] ~= nil then msg.slices[k] = vals[k] else table.insert(msg.gone, k) end
            end
        end
        if (sh.srev.journal or 0) > rev then msg.journal = self.run.journal end
        -- The party's order always comes, so characters that left go.
        msg.slices.party = vals.party
    else
        msg.full = true
        msg.slices = vals
        msg.journal = self.run.journal
    end
    return msg
end

--[[--
After the main's run changed (or a guest's change was put in): notes what
changed, by whom, and sends it to everyone. `ack` is the guest's change.
Returns true when something changed.
--]]--
function Host:commit(by, ack)
    S.ids(self.run)
    local vals, enc = S.slices(self.run)
    local changed, gone = {}, {}
    for k, e in pairs(enc) do if self.enc[k] ~= e then changed[k] = vals[k] end end
    for k in pairs(self.enc) do if enc[k] == nil then table.insert(gone, k) end end
    if next(changed) == nil and #gone == 0 and #self.jadd == 0 and not ack then return false end
    local sh = self.sh
    sh.rev = sh.rev + 1
    by = by or "main"
    for k in pairs(changed) do sh.srev[k], sh.sby[k], sh.sum[k] = sh.rev, by, S.checksum(enc[k]) end
    for _, k in ipairs(gone) do sh.srev[k], sh.sby[k], sh.sum[k] = sh.rev, by, nil end
    if #self.jadd > 0 then
        sh.srev.journal, sh.sby.journal = sh.rev, by
        sh.jsum = S.checksum(Wire.encode(self.run.journal or {}))
    end
    -- A character that is gone frees its seat.
    for id in pairs(sh.seats) do if not enc["ch:" .. id] then sh.seats[id] = nil end end
    self.enc = enc
    local jadd = self.jadd
    self.jadd = {}
    for _, p in ipairs(self.peers()) do
        if p.device then
            self.send(p, { op = "state", rev = sh.rev, slices = changed, gone = gone, jadd = jadd,
                           seat = self:seatOf(p.device),
                           ack = (ack and ack.device == p.device) and ack.id or nil })
        end
    end
    return true
end

--[[--
A message from a guest. Returns what happened for the screen:
"joined", "changed", "refused" (with why), or nil.
--]]--
function Host:receive(peer, msg)
    if type(msg) ~= "table" then return end
    local sh = self.sh
    if msg.op == "hello" then
        if msg.proto ~= S.PROTO then
            self.send(peer, { op = "bye", why = "This Kindle has another CrossDeck version. Update both to the same one." })
            return "refused", "version"
        end
        if msg.pin ~= sh.pin then
            self.send(peer, { op = "bye", why = "That is not this run's code." })
            return "refused", "code"
        end
        if type(msg.device) ~= "string" or msg.device == "" then return end
        local others = 0
        for _, p in ipairs(self.peers()) do
            if p ~= peer and p.device and p.device ~= msg.device then others = others + 1 end
            -- The same device again: the old connection is stale.
            if p ~= peer and p.device == msg.device then p.device, p.stale = nil, true end
        end
        if others >= S.MAX_GUESTS then
            self.send(peer, { op = "bye", why = "Three Kindles have joined already." })
            return "refused", "full"
        end
        peer.device = msg.device
        local rev = msg.runId == sh.runId and msg.rev or nil
        self.send(peer, self:welcome(msg.device, rev))
        return "joined", msg.device
    end
    if not peer.device then return end
    if msg.op == "change" then
        local why, key = S.check(partyIds(self.run), sh.seats, peer.device, msg, sh.srev, sh.sby)
        if why then
            self.send(peer, { op = "reject", id = msg.id, why = why, key = key })
            self.send(peer, self:welcome(peer.device, nil))
            return "refused", why
        end
        local slices = msg.slices or {}
        -- A new character is the guest's seat.
        for k in pairs(slices) do
            if type(k) == "string" and k:sub(1, 3) == "ch:" and not self.enc[k] then sh.seats[k:sub(4)] = peer.device end
        end
        S.apply(self.run, slices, msg.gone)
        for _, e in ipairs(type(msg.jadd) == "table" and msg.jadd or {}) do
            local c = cleanEntry(e)
            if c then
                append(self.run, { c })
                table.insert(self.jadd, c)
            end
        end
        self:commit(peer.device, { device = peer.device, id = msg.id })
        return "changed", peer.device
    end
end

-- ---- a joined Kindle ------------------------------------------------------------------

local Guest = {}
Guest.__index = Guest
S.Guest = Guest

--[[--
Following a run on another Kindle. `run` is this Kindle's copy, or nil
before the first welcome (then `findRun(runId)` gives one when it comes).
`pin` is the code's PIN, `device` this Kindle's id.
--]]--
function S.guest(run, device, pin, findRun)
    local g = setmetatable({ run = run, device = device, pin = pin, findRun = findRun,
                             outbox = {}, nextId = 1, known = nil }, Guest)
    return g
end

function Guest:hello()
    local sh = self.run and self.run.shared
    return { op = "hello", proto = S.PROTO, pin = self.pin, device = self.device,
             runId = sh and sh.runId, rev = self.known and sh and sh.rev or nil }
end

--- A journal line written here: it goes to the main with the next change.
function Guest:journaled(e)
    e.p = true
    table.insert(self.outbox, e)
end

-- Lines written here and not yet taken by the main leave the journal.
local function dropPending(run, ids)
    local j = run.journal or {}
    for i = #j, 1, -1 do
        local p = j[i].p
        if p ~= nil and (ids == nil or ids[p]) then table.remove(j, i) end
    end
end

--[[--
A message from the main. Returns what happened for the screen: "applied",
"rejected" (with why), "bye" (with why), "welcome", or nil.
--]]--
function Guest:receive(msg)
    if type(msg) ~= "table" then return end
    if msg.op == "bye" then return "bye", type(msg.why) == "string" and msg.why or "The main closed the run." end
    if msg.op == "welcome" then
        local run = self.run
        if not run or (run.shared and run.shared.runId ~= msg.runId) then
            run = self.findRun(msg.runId)
            if not run then return "bye", "There is no room for another run here (twelve at most)." end
            self.run = run
        end
        local sh = type(run.shared) == "table" and run.shared or {}
        run.shared = sh
        sh.role, sh.runId, sh.pin = "guest", msg.runId, self.pin
        if msg.full then
            for k in pairs(run) do
                if type(k) == "string" and not LOCAL[k] and k ~= "party" and msg.slices[k] == nil then run[k] = nil end
            end
            S.apply(run, msg.slices, nil)
            self.known = nil
        else
            S.apply(run, msg.slices, msg.gone)
        end
        if msg.journal then
            run.journal = {}
            append(run, msg.journal)
            for _, e in ipairs(self.outbox) do table.insert(run.journal, e) end
        end
        sh.rev, sh.seat = msg.rev, msg.seat
        local _, enc = S.slices(run)
        if not self.known then
            self.known = enc
        else
            for k in pairs(msg.slices) do self.known[k] = enc[k] end
            for _, k in ipairs(msg.gone or {}) do self.known[k] = nil end
        end
        self:showSeat()
        return "welcome"
    end
    if not self.run or not self.known then return end
    local run, sh = self.run, self.run.shared
    if msg.op == "state" then
        if msg.ack then dropPending(run, { [msg.ack] = true }) end
        S.apply(run, msg.slices, msg.gone)
        -- What the main sent is what this Kindle knows; lines written here meanwhile stay pending.
        local pending = {}
        for i = #run.journal, 1, -1 do
            if run.journal[i].p ~= nil then table.insert(pending, 1, table.remove(run.journal, i)) end
        end
        append(run, msg.jadd)
        for _, e in ipairs(pending) do table.insert(run.journal, e) end
        local before = sh.seat
        sh.rev, sh.seat = msg.rev, msg.seat
        if msg.seat then self.claim = nil end
        local _, enc = S.slices(run)
        for k in pairs(msg.slices or {}) do self.known[k] = enc[k] end
        for _, k in ipairs(msg.gone or {}) do self.known[k] = nil end
        -- A character just made here is shown; otherwise the sheet stays where it was.
        self:showSeat(before == sh.seat)
        return "applied"
    elseif msg.op == "reject" then
        dropPending(run, { [msg.id] = true })
        self.claim = nil
        return "rejected", msg.why
    end
end

-- The sheet shows this Kindle's own character (unless `keep`: then only if it showed none).
function Guest:showSeat(keep)
    local run = self.run
    local seat = run.shared and run.shared.seat
    if not seat then return end
    if keep and run.party[run.current] then return end
    for i, ch in ipairs(run.party) do if ch.id == seat then run.current = i end end
end

-- Puts slices back as this Kindle last knew them.
function Guest:undo(keys)
    local run = self.run
    local slices, gone = {}, {}
    for _, k in ipairs(keys) do
        if self.known[k] then slices[k] = Wire.decode(self.known[k]) else table.insert(gone, k) end
    end
    -- Characters that were not there before go with the party's order.
    slices.party = Wire.decode(self.known.party)
    S.apply(run, slices, gone)
end

--[[--
After this Kindle saved: what changed in the run since the main last said.
Returns the message to send (or nil), and, when a change is not this
Kindle's to make, why (it is put back).
--]]--
function Guest:flush()
    local run = self.run
    if not run or not self.known then return nil end
    S.ids(run)
    local vals, enc = S.slices(run)
    local slices, gone, keys = {}, {}, {}
    for k, e in pairs(enc) do
        if self.known[k] ~= e then slices[k] = vals[k] table.insert(keys, k) end
    end
    for k in pairs(self.known) do
        if enc[k] == nil then table.insert(gone, k) table.insert(keys, k) end
    end
    if #keys == 0 and #self.outbox == 0 then return nil end
    local sh = run.shared
    local old = Wire.decode(self.known.party) or {}
    local seats = {}
    -- Its own character, or the one it just made (the main has not said yet).
    if sh.seat then seats[sh.seat] = self.device end
    if self.claim then seats[self.claim] = self.device end
    local msg = { op = "change", id = self.nextId, base = sh.rev, slices = slices, gone = gone }
    local why = S.check(old, seats, self.device, msg)
    if why then
        self:undo(keys)
        -- The lines it wrote go too.
        for _, e in ipairs(self.outbox) do e.p = -1 end
        dropPending(run, { [-1] = true })
        self.outbox = {}
        return nil, why
    end
    self.nextId = self.nextId + 1
    msg.jadd = {}
    for _, e in ipairs(self.outbox) do
        e.p = msg.id
        table.insert(msg.jadd, cleanEntry(e))
    end
    self.outbox = {}
    for _, k in ipairs(keys) do self.known[k] = enc[k] end
    -- A new character is this Kindle's, once the main says so.
    for _, id in ipairs(vals.party) do
        if not S.contains(old, id) then self.claim = id end
    end
    return msg
end

return S
