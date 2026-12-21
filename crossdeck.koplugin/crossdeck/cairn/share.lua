--[[--
Sharing a Cairn run between Kindles over Wi-Fi, in KOReader: the main
shares a run and gets a join code; another Kindle joins with the code,
makes its character and plays it, and sees what everyone does.

This keeps the one session this Kindle has (as the main, or joined), runs
the network a few times a second while there is one, and ties it to the
plugin: every save (cairn/sync.lua says what changed), screens repainted
when something comes in, sleep and wake. Journal > RUNS has its buttons.
--]]--

local Link = require("crossdeck/net/link")
local S = require("crossdeck/cairn/sync")
local Wire = require("crossdeck/net/wire")
local J = require("crossdeck/cairn/journal")
local UIManager = require("ui/uimanager")
local logger = require("logger")

local Share = {
    mode = nil,        -- "host" or "guest" while there is a session
    PING = 15,         -- seconds between "still here"s
    QUIET = 45,        -- seconds of silence before a connection counts as gone
    RETRY = 5,         -- seconds between tries to reconnect
    TICK = 0.2,
}

-- ---- what the plugin gives: its state, how to save, how to repaint ---------------------

function Share.attach(state, save, refresh)
    Share.state, Share.saveFn, Share.refreshFn = state, save, refresh
    if not state.deviceId then state.deviceId = S.newId() .. S.newId() end
    Share.rebind()
    Share.diceSeen = Share.diceSig(state.dice)
end

-- The session's run is the one with its id in the state's runs (the plugin
-- may have loaded them again; a RESET makes a new table).
function Share.rebind()
    local s = Share.state
    local runs = s and s.cairn_runs
    local target = Share.mode == "host" and Share.host or Share.mode == "guest" and Share.guest or nil
    if not target or not target.run or not runs then return end
    local id = target.run.shared and target.run.shared.runId
    for _, r in ipairs(runs.list) do
        if r == target.run then return end
        if id and r.shared and r.shared.runId == id then
            -- A RESET's new run keeps the sharing (packages/cairn.lua).
            target.run = r
            return
        end
    end
    -- The run was deleted here: the session ends.
    if Share.mode == "host" then Share.stopHost() else Share.leave(true) end
end

local function notify(text, timeout)
    local InfoMessage = require("ui/widget/infomessage")
    UIManager:show(InfoMessage:new{ text = text, timeout = timeout or 3 })
end
Share.notify = notify

local function save()
    if Share.saveFn then Share.saveFn() end
end

local function repaint()
    if Share.refreshFn then Share.refreshFn() end
end

-- Every journal line: the session's run's lines go to the others.
J.onAdd = function(run, e)
    if Share.mode == "host" and Share.host and run == Share.host.run then
        Share.host:journaled(e)
    elseif Share.mode == "guest" and Share.guest and run == Share.guest.run then
        Share.guest:journaled(e)
    end
end

-- ---- dice rolled during a shared game go in its journal ---------------------------------

function Share.diceSig(d)
    if type(d) ~= "table" then return nil end
    return { rolled = d.rolled, totals = Wire.encode(d.totals or {}) }
end

local function diceRolled(state)
    local d, before = state.dice, Share.diceSeen
    local now = Share.diceSig(d)
    Share.diceSeen = now
    if not d or not d.rolled or not before then return end
    if before.rolled and before.totals == now.totals then return end
    local run = state.cairn
    if state.package ~= "cairn" or not run or not Share.isLive(run) then return end
    local Dice = require("crossdeck/dice")
    local who = "The main"
    local seat = run.shared.seat
    if run.shared.role == "guest" then who = "Someone" end
    for _, ch in ipairs(run.party) do
        if seat and ch.id == seat then who = ch.name end
    end
    if run.shared.role == "host" then
        local ch = run.party[run.current]
        if ch and not run.shared.seats[ch.id] then who = ch.name end
    end
    local values = {}
    for i = 1, #d.pick do values[i] = tostring(d.value[i] or "?") end
    J.add(string.format("%s rolls %s: %d%s", who, Dice.formula(d), Dice.total(d),
        #values > 1 and (" (" .. table.concat(values, ", ") .. ")") or ""), "dice", run)
end

-- ---- every save -----------------------------------------------------------------------

--[[--
Called before the plugin writes its state: what changed goes out. On a
joined Kindle, a change that is the main's to make is put back here, so
the screen shows it as it was once it repaints.
--]]--
function Share.onSave(state)
    if state ~= Share.state then return end
    diceRolled(state)
    if not Share.mode then return end
    Share.rebind()
    if Share.mode == "host" and Share.host then
        Share.host:commit()
    elseif Share.mode == "guest" and Share.guest then
        local msg, why = Share.guest:flush()
        if why then
            UIManager:nextTick(function()
                repaint()
                notify("Only the main Kindle can change " .. why .. ".")
            end)
        end
        if msg then Share.toMain(msg) end
    end
end

-- ---- the network, a few times a second ---------------------------------------------------

local function now() return require("socket").gettime() end

function Share.tick()
    Share.ticking = false
    if not Share.mode then return end
    local ok, err = pcall(Share.pump)
    if not ok then logger.warn("CrossDeck share:", err) end
    if Share.mode then
        Share.ticking = true
        UIManager:scheduleIn(Share.TICK, Share.tick)
    end
end

local function startTicking()
    if not Share.ticking then
        Share.ticking = true
        UIManager:scheduleIn(Share.TICK, Share.tick)
    end
end

function Share.pump()
    local t = now()
    if Share.mode == "host" and Share.server then
        Share.server:pump(Share.fromGuest, function(peer)
            if peer.device and not peer.stale then
                repaint()
            end
        end)
        if t - (Share.pinged or 0) > Share.PING then
            Share.pinged = t
            for _, p in ipairs(Share.server:list()) do
                if t - p.conn.heard > Share.QUIET + Share.PING then p.conn:close()
                else Share.server:send(p, { op = "ping" }) end
            end
        end
        for _, p in ipairs(Share.server:list()) do
            if p.stale then p.conn:close() end
        end
    elseif Share.mode == "guest" then
        local c = Share.client
        if c then
            c:pump(function()
                c:send(Share.guest:hello())
            end, Share.fromMain, function(why)
                Share.client, Share.connected = nil, false
                if Share.mode ~= "guest" then return end
                if not Share.everWelcomed then
                    Share.leave(true)
                    notify("Could not reach the main Kindle (" .. tostring(why) .. ").\n\nAre both on the same Wi-Fi, and is the run shared there?", 6)
                    return
                end
                Share.retryAt = now() + Share.RETRY
                repaint()
            end)
            if Share.client and Share.connected then
                if t - (Share.pinged or 0) > Share.PING then
                    Share.pinged = t
                    Share.client:send({ op = "ping" })
                end
                if Share.client.conn and t - Share.client.conn.heard > Share.QUIET then
                    Share.client:close()
                    Share.client, Share.connected = nil, false
                    Share.retryAt = t
                end
            end
        elseif Share.retryAt and t >= Share.retryAt then
            Share.retryAt = nil
            Share.connect()
        end
    end
end

-- ---- the main ----------------------------------------------------------------------------

local function firewall(open)
    local Device = require("device")
    if not Device:isKindle() then return end
    local verb = open and "-A" or "-D"
    os.execute(string.format("iptables %s INPUT -p tcp --dport %d -m conntrack --ctstate NEW,ESTABLISHED -j ACCEPT",
        verb, Link.PORT))
    os.execute(string.format("iptables %s OUTPUT -p tcp --sport %d -m conntrack --ctstate ESTABLISHED -j ACCEPT",
        verb, Link.PORT))
end

function Share.isHosting(run)
    return Share.mode == "host" and Share.host and (run == nil or Share.host.run == run)
end

function Share.isLive(run)
    if Share.mode == "host" then return Share.host and Share.host.run == run end
    if Share.mode == "guest" then return Share.guest and Share.guest.run == run end
    return false
end

--- Starts listening for `run`. Returns the code, or nil and why.
function Share.listen()
    local server, err = Link.listen(Link.PORT)
    if not server then return nil, err end
    firewall(true)
    Share.server = server
    Share.ip = Link.localAddress()
    startTicking()
    return Link.code(Share.ip, Share.host.run.shared.pin)
end

function Share.startHost(run)
    if Share.mode then Share.stopAll() end
    Share.mode = "host"
    Share.host = S.host(run, function(peer, msg) return Share.server and Share.server:send(peer, msg) end,
        function() return Share.server and Share.server:list() or {} end)
    local code, err = Share.listen()
    if not code then
        Share.mode, Share.host = nil, nil
        return nil, err
    end
    save()
    return code
end

function Share.stopHost()
    if Share.server then
        for _, p in ipairs(Share.server:list()) do
            Share.server:send(p, { op = "bye", why = "The main stopped sharing the run." })
            p.conn:write()
        end
        Share.server:close()
        firewall(false)
    end
    Share.server, Share.host = nil, nil
    if Share.mode == "host" then Share.mode = nil end
end

function Share.code()
    if not Share.isHosting() then return nil end
    return Link.code(Share.ip, Share.host.run.shared.pin)
end

--- The joined Kindles: how many, and their characters' names.
function Share.joined()
    local names, n = {}, 0
    if not Share.server then return 0, names end
    for _, p in ipairs(Share.server:list()) do
        if p.device then
            n = n + 1
            local id = Share.host:seatOf(p.device)
            for _, ch in ipairs(Share.host.run.party) do
                if ch.id == id then table.insert(names, ch.name) end
            end
        end
    end
    return n, names
end

function Share.fromGuest(peer, msg)
    local what, detail = Share.host:receive(peer, msg)
    if what == "joined" then
        save()
        repaint()
        notify("A Kindle joined the run.", 2)
    elseif what == "changed" then
        save()
        repaint()
    end
end

-- ---- a joined Kindle ----------------------------------------------------------------------

function Share.toMain(msg)
    if Share.client and Share.connected then
        Share.client:send(msg)
    else
        table.insert(Share.queue, msg)
    end
end

local function findRun(runId)
    local runs = Share.state.cairn_runs
    for _, r in ipairs(runs.list) do
        if r.shared and r.shared.role == "guest" and r.shared.runId == runId then return r end
    end
    local Run = require("crossdeck/cairn/run")
    if #runs.list >= Run.MAX then return nil end
    local r = Run.new("Joined run")
    table.insert(runs.list, r)
    return r
end

function Share.connect()
    local sh = Share.guest
    local client, err = Link.connect(Share.addr, Link.PORT)
    if not client then
        Share.retryAt = now() + Share.RETRY
        logger.info("CrossDeck share: connect failed", err)
        return
    end
    Share.client, Share.connected = client, false
    startTicking()
    return sh
end

--[[--
Joins with a code. `run`, if given, is a run this Kindle joined before
(its address and PIN are kept in it).
--]]--
function Share.join(code, run)
    local addr, pin
    if run then
        addr, pin = run.shared.addr, run.shared.pin
        if not addr then return nil, "This run does not say where its main is." end
    else
        addr, pin = Link.parseCode(code, Link.localAddress())
        if not addr then return nil, pin end
    end
    if Share.mode then Share.stopAll() end
    Share.mode = "guest"
    Share.addr = addr
    Share.queue = {}
    Share.everWelcomed = run ~= nil
    Share.guest = S.guest(run, Share.state.deviceId, pin, findRun)
    Share.connect()
    if not Share.client then
        Share.mode, Share.guest = nil, nil
        return nil, "Could not reach " .. addr .. "."
    end
    return true
end

function Share.fromMain(msg)
    local g = Share.guest
    local what, why = g:receive(msg)
    if what == "welcome" then
        Share.connected = true
        local wasNew = not Share.everWelcomed
        Share.everWelcomed = true
        g.run.shared.addr = Share.addr
        if msg.full then Share.queue = {} end
        for _, m in ipairs(Share.queue) do Share.client:send(m) end
        Share.queue = {}
        if wasNew then
            -- The joined run is the one in play, in the Cairn package.
            Share.state.package = "cairn"
            local runs = Share.state.cairn_runs
            for i, r in ipairs(runs.list) do if r == g.run then runs.active = i end end
            require("crossdeck/packages").attach(Share.state)
            save()
            repaint()
            local seat = g.run.shared.seat
            notify("Joined \"" .. g.run.name .. "\"." .. (seat and "" or
                "\n\nMake your character: Character, then NEW."), 5)
        else
            -- What this Kindle changed while away goes now.
            save()
            repaint()
        end
    elseif what == "applied" then
        save()
        repaint()
    elseif what == "rejected" then
        notify(why == "stale" and "The main changed that first. It is shown as it is now: try again."
            or ("Only the main Kindle can change " .. tostring(why) .. "."))
    elseif what == "bye" then
        Share.leave(true)
        repaint()
        notify(tostring(why), 5)
    end
end

--- Stops following. The run stays here as it last was; with `keepLink` it
-- can be reconnected later, otherwise it becomes this Kindle's own.
function Share.leave(keepLink)
    if Share.client then Share.client:close() end
    local run = Share.guest and Share.guest.run
    Share.client, Share.connected, Share.guest, Share.retryAt = nil, false, nil, nil
    if Share.mode == "guest" then Share.mode = nil end
    if run and not keepLink then
        run.shared = nil
        save()
    end
end

function Share.isJoined(run)
    return Share.mode == "guest" and Share.guest and Share.guest.run == run
end

function Share.stopAll()
    if Share.mode == "host" then Share.stopHost() elseif Share.mode == "guest" then Share.leave(true) end
end

-- ---- sleep and wake --------------------------------------------------------------------

-- Wi-Fi goes off while the Kindle sleeps: the connections go, and come back.
function Share.suspend()
    if not Share.mode then return end
    Share.asleep = true
    if Share.mode == "host" and Share.server then
        Share.server:close()
        Share.server = nil
        firewall(false)
    elseif Share.mode == "guest" and Share.client then
        Share.client:close()
        Share.client, Share.connected = nil, false
    end
end

function Share.resume()
    if not Share.asleep then return end
    Share.asleep = false
    if Share.mode == "host" and Share.host and not Share.server then
        -- Wi-Fi takes a moment to come back.
        UIManager:scheduleIn(3, function()
            if Share.mode == "host" and not Share.server then
                local code = Share.listen()
                if code then repaint() end
            end
        end)
    elseif Share.mode == "guest" then
        Share.retryAt = now() + 3
        startTicking()
    end
end

-- ---- for the screens ---------------------------------------------------------------------

--- One line about a run's sharing, or nil.
function Share.status(run)
    local sh = run.shared
    if not sh then return nil end
    if sh.role == "host" then
        if Share.isHosting(run) then
            local n, names = Share.joined()
            local code = Share.code() or sh.pin
            return "Shared, code " .. code .. (n > 0 and (" \u{00B7} joined: " .. (#names > 0 and table.concat(names, ", ") or n))
                or " \u{00B7} nobody joined yet")
        end
        return "Was shared (not now)"
    end
    if Share.isJoined(run) then
        return Share.connected and "Joined, with the main" or "Joined, the main is out of reach: trying again"
    end
    return "Joined (not connected)"
end

return Share
