--[[--
How a shared run's messages go over the network: a Lua value (tables of
strings, numbers and booleans) as a string, and back. Nothing in what is
read is ever run as code, so a message from another device can only be
data. Keys come out sorted, so the same value always gives the same
string: that is how a change is noticed.

  s<len>:<bytes>   a string        n<number>;   a number
  T / F            true / false    {<key><value>...}   a table
--]]--

local Wire = {}

Wire.MAX_DEPTH = 64

local function keyOrder(a, b)
    local ta, tb = type(a), type(b)
    if ta ~= tb then return ta == "number" end
    return a < b
end

local function encode(v, out, depth)
    local t = type(v)
    if t == "string" then
        out[#out + 1] = "s" .. #v .. ":"
        out[#out + 1] = v
    elseif t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then error("wire: not a finite number") end
        if v == math.floor(v) and math.abs(v) < 2 ^ 53 then
            out[#out + 1] = string.format("n%d;", v)
        else
            out[#out + 1] = string.format("n%.17g;", v)
        end
    elseif t == "boolean" then
        out[#out + 1] = v and "T" or "F"
    elseif t == "table" then
        if depth > Wire.MAX_DEPTH then error("wire: too deep") end
        local keys = {}
        for k, x in pairs(v) do
            local tk = type(k)
            -- Fields of other kinds (functions, say) are not data: left out.
            if (tk == "string" or tk == "number") and (type(x) ~= "function" and type(x) ~= "userdata") then
                keys[#keys + 1] = k
            end
        end
        table.sort(keys, keyOrder)
        out[#out + 1] = "{"
        for _, k in ipairs(keys) do
            encode(k, out, depth + 1)
            encode(v[k], out, depth + 1)
        end
        out[#out + 1] = "}"
    else
        error("wire: cannot send a " .. t)
    end
end

--- The value as a string.
function Wire.encode(v)
    local out = {}
    encode(v, out, 0)
    return table.concat(out)
end

local function decode(s, i, depth)
    local c = s:sub(i, i)
    if c == "s" then
        local colon = s:find(":", i + 1, true)
        local len = colon and tonumber(s:sub(i + 1, colon - 1))
        if not len or len < 0 or len ~= math.floor(len) or colon + len > #s then error("wire: bad string") end
        return s:sub(colon + 1, colon + len), colon + len + 1
    elseif c == "n" then
        local semi = s:find(";", i + 1, true)
        local n = semi and tonumber(s:sub(i + 1, semi - 1))
        if not n or n ~= n or n == math.huge or n == -math.huge then error("wire: bad number") end
        return n, semi + 1
    elseif c == "T" then
        return true, i + 1
    elseif c == "F" then
        return false, i + 1
    elseif c == "{" then
        if depth > Wire.MAX_DEPTH then error("wire: too deep") end
        local t = {}
        i = i + 1
        while true do
            if i > #s then error("wire: unfinished table") end
            if s:sub(i, i) == "}" then return t, i + 1 end
            local k
            k, i = decode(s, i, depth + 1)
            if type(k) ~= "string" and type(k) ~= "number" then error("wire: bad key") end
            local v
            v, i = decode(s, i, depth + 1)
            t[k] = v
        end
    end
    error("wire: unexpected '" .. c .. "'")
end

--- The value a string holds, or nil and why not.
function Wire.decode(s)
    if type(s) ~= "string" or s == "" then return nil, "empty" end
    local ok, v, i = pcall(decode, s, 1, 0)
    if not ok then return nil, v end
    if i ~= #s + 1 then return nil, "wire: trailing bytes" end
    return v
end

--- A copy of a value, through the wire (tables shared by two fields become two).
function Wire.copy(v)
    return (Wire.decode(Wire.encode(v)))
end

return Wire
