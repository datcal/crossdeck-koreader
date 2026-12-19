-- Random turns operations, for tests/check_story.sh: prints the operations
-- (for CrossDeck's C++) on stdout and the Lua state after each to arg[2].
package.path = "crossdeck.koplugin/?.lua;" .. package.path
local Turns = require("crossdeck/turns")
math.randomseed(tonumber(arg[1]) or 1)
local out = assert(io.open(arg[2], "w"))
local t = Turns.new()
local names = 0
for _ = 1, tonumber(arg[3]) or 1200 do
    local r = math.random()
    local n = #t.e
    local line
    if r < 0.15 then
        names = names + 1
        local init = math.random(-12, 102)
        line = "a P" .. names .. " " .. init
        Turns.add(t, "P" .. names, init)
    elseif r < 0.22 and n > 0 then
        local i = math.random(1, n)
        line = "r " .. (i - 1)
        Turns.remove(t, i)
    elseif r < 0.35 and n > 0 then
        local i, v = math.random(1, n), math.random(-12, 102)
        line = "s " .. (i - 1) .. " " .. v
        Turns.setInit(t, i, v)
    elseif r < 0.45 and n > 0 then
        local i = math.random(1, n)
        line = "o " .. (i - 1)
        Turns.toggleOut(t, i)
    elseif r < 0.75 then
        line = "n"
        Turns.next(t)
    elseif r < 0.97 then
        line = "p"
        Turns.previous(t)
    else
        line = "R"
        Turns.restart(t)
    end
    print(line)
    local parts = {}
    for _, e in ipairs(t.e) do table.insert(parts, e.name .. ":" .. e.init .. ":" .. (e.out and 1 or 0) .. " ") end
    out:write(t.round, " ", t.current - 1, "|", table.concat(parts), "\n")
end
out:close()
