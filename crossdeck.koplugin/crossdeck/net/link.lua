--[[--
The network under a shared run: the main listens on a TCP port, each
joined Kindle connects to it. Messages are wire values (net/wire.lua),
each sent as its length, a newline, then its bytes. Nothing here blocks:
pump() is called a few times a second and reads and writes what it can.
Uses LuaSocket, which KOReader has.
--]]--

local Wire = require("crossdeck/net/wire")
local socket = require("socket")

local Link = {}

Link.PORT = tonumber(os.getenv("CROSSDECK_PORT") or "") or 47820
Link.MAX_MESSAGE = 4 * 1024 * 1024

-- ---- one connection -----------------------------------------------------------------

local Conn = {}
Conn.__index = Conn

local function newConn(sock)
    sock:settimeout(0)
    pcall(function() sock:setoption("tcp-nodelay", true) end)
    pcall(function() sock:setoption("keepalive", true) end)
    return setmetatable({ sock = sock, inbuf = "", outbuf = "", need = nil, closed = false,
                          heard = socket.gettime() }, Conn)
end

function Conn:send(msg)
    if self.closed then return false end
    local ok, payload = pcall(Wire.encode, msg)
    if not ok then return false end
    self.outbuf = self.outbuf .. #payload .. "\n" .. payload
    self:write()
    return true
end

function Conn:write()
    while not self.closed and #self.outbuf > 0 do
        local i, err, j = self.sock:send(self.outbuf)
        local sent = i or j or 0
        if sent > 0 then self.outbuf = self.outbuf:sub(sent + 1) end
        if err == "closed" then self:close() return end
        if not i then return end -- the rest when it can take it
    end
end

--- Reads what has come; calls onMessage(msg) for each whole message.
function Conn:read(onMessage)
    if self.closed then return end
    while true do
        local data, err, part = self.sock:receive(65536)
        local chunk = data or part
        if chunk and #chunk > 0 then
            self.inbuf = self.inbuf .. chunk
            self.heard = socket.gettime()
        end
        if err == "closed" then self:close() break end
        if not data then break end
    end
    while true do
        if not self.need then
            local nl = self.inbuf:find("\n", 1, true)
            if not nl then
                if #self.inbuf > 16 then self:close() end
                return
            end
            local n = tonumber(self.inbuf:sub(1, nl - 1))
            if not n or n < 1 or n > Link.MAX_MESSAGE or n ~= math.floor(n) then self:close() return end
            self.need = n
            self.inbuf = self.inbuf:sub(nl + 1)
        end
        if #self.inbuf < self.need then return end
        local payload = self.inbuf:sub(1, self.need)
        self.inbuf = self.inbuf:sub(self.need + 1)
        self.need = nil
        local msg = Wire.decode(payload)
        if msg == nil then self:close() return end
        onMessage(msg)
        if self.closed then return end
    end
end

function Conn:close()
    if not self.closed then
        self.closed = true
        pcall(function() self.sock:close() end)
    end
end

-- ---- the main: a server ------------------------------------------------------------

local Server = {}
Server.__index = Server

--- Listens on `port` (all interfaces). Returns the server, or nil and why.
function Link.listen(port)
    local sock, err = socket.bind("*", port or Link.PORT)
    if not sock then return nil, err end
    sock:settimeout(0)
    return setmetatable({ sock = sock, peers = {} }, Server)
end

--[[--
Takes new connections, reads and writes. onMessage(peer, msg) for each
message, onClose(peer) when a connection ends. A peer is a table of its
own (its Conn is peer.conn) the caller may write fields on.
--]]--
function Server:pump(onMessage, onClose)
    while true do
        local client = self.sock:accept()
        if not client then break end
        table.insert(self.peers, { conn = newConn(client) })
    end
    for i = #self.peers, 1, -1 do
        local p = self.peers[i]
        p.conn:write()
        p.conn:read(function(msg) onMessage(p, msg) end)
        if p.conn.closed then
            table.remove(self.peers, i)
            onClose(p)
        end
    end
end

function Server:send(peer, msg) return peer.conn:send(msg) end

function Server:list() return self.peers end

function Server:close()
    for _, p in ipairs(self.peers) do p.conn:close() end
    self.peers = {}
    pcall(function() self.sock:close() end)
end

-- ---- a joined Kindle: a client -----------------------------------------------------

local Client = {}
Client.__index = Client

--- Starts connecting to host:port; pump() says when it is connected.
function Link.connect(host, port)
    local sock = socket.tcp()
    sock:settimeout(0)
    local ok, err = sock:connect(host, port or Link.PORT)
    if not ok and err ~= "timeout" and err ~= "Operation already in progress" then
        sock:close()
        return nil, err
    end
    local c = setmetatable({ sock = sock, host = host, port = port or Link.PORT, started = socket.gettime(),
                             connected = ok == 1 }, Client)
    if c.connected then c.conn = newConn(sock) end
    return c
end

Link.CONNECT_TIMEOUT = 6

--[[--
Finishes connecting, reads and writes. onConnect() once connected,
onMessage(msg) for each message, onClose(why) when it ends or fails.
--]]--
function Client:pump(onConnect, onMessage, onClose)
    if self.closed then return end
    if not self.connected then
        local _, writable = socket.select(nil, { self.sock }, 0)
        if writable and writable[1] then
            local ok, err = self.sock:connect(self.host, self.port)
            if ok == 1 or err == "already connected" then
                self.connected = true
                self.conn = newConn(self.sock)
                onConnect()
            else
                self.closed = true
                pcall(function() self.sock:close() end)
                return onClose(err or "could not connect")
            end
        elseif socket.gettime() - self.started > Link.CONNECT_TIMEOUT then
            self.closed = true
            pcall(function() self.sock:close() end)
            return onClose("timeout")
        else
            return
        end
    end
    self.conn:write()
    self.conn:read(onMessage)
    if self.conn.closed then
        self.closed = true
        onClose("closed")
    end
end

function Client:send(msg) return self.conn and self.conn:send(msg) end

function Client:close()
    self.closed = true
    if self.conn then self.conn:close() else pcall(function() self.sock:close() end) end
end

-- ---- addresses ---------------------------------------------------------------------

--- This device's address on the local network, or nil. (A UDP "connect"
-- sends nothing; it only picks the way out.)
function Link.localAddress()
    local ok, ip = pcall(function()
        local u = socket.udp()
        u:setpeername("10.255.255.255", 9)
        local a = u:getsockname()
        u:close()
        return a
    end)
    if ok and type(ip) == "string" and ip ~= "0.0.0.0" and ip:match("^%d+%.%d+%.%d+%.%d+$") then return ip end
    ok, ip = pcall(function()
        local u = socket.udp()
        u:setpeername("8.8.8.8", 53)
        local a = u:getsockname()
        u:close()
        return a
    end)
    if ok and type(ip) == "string" and ip ~= "0.0.0.0" and ip:match("^%d+%.%d+%.%d+%.%d+$") then return ip end
end

--[[--
The join code for an address and PIN: the address's last number, then
the PIN ("42 5813"). On another network than 192.168.x / 10.x the whole
address goes in front.
--]]--
function Link.code(ip, pin)
    local last = ip and ip:match("%.(%d+)$")
    if not last then return pin end
    return last .. " " .. pin
end

--[[--
Reads a join code against this device's own address: "42 5813", "425813",
or "192.168.1.42 5813". Returns the main's address and the PIN, or nil and why.
--]]--
function Link.parseCode(code, myIp)
    code = tostring(code or "")
    local full, pin = code:match("(%d+%.%d+%.%d+%.%d+)%D+(%d%d%d%d)%s*$")
    if full then return full, pin end
    local digits = code:gsub("%D", "")
    if #digits < 5 or #digits > 7 then return nil, "A code is the main's number, then four digits: like 42 5813." end
    pin = digits:sub(-4)
    local last = tonumber(digits:sub(1, -5))
    if not last or last < 1 or last > 254 then return nil, "That code does not look right." end
    local prefix = myIp and myIp:match("^(%d+%.%d+%.%d+)%.%d+$")
    if not prefix then return nil, "This Kindle is not on Wi-Fi." end
    return prefix .. "." .. last, pin
end

return Link
