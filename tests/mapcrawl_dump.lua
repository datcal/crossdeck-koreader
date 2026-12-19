-- Random maps and random taps, for tests/check_story.sh: prints the taps
-- (for CrossDeck's C++) on stdout and the Lua maps to the file in arg[2].
package.path = "crossdeck.koplugin/?.lua;" .. package.path
local Map = require("crossdeck/mapcrawl")
math.randomseed(tonumber(arg[1]) or 1)
local out = assert(io.open(arg[2], "w"))
local function dump(m)
    local parts = {}
    for y = 0, Map.ROWS - 1 do
        for x = 0, Map.COLS - 1 do table.insert(parts, Map.cellAt(m, x, y) .. "." .. Map.detailAt(m, x, y)) end
    end
    out:write(string.format("%d %d %d|%s \n", m.x, m.y, Map.litCount(m), table.concat(parts, " ")))
end
for _ = 1, 200 do
    local mode, seed = math.random(0, 1), math.random(1, 2147483646)
    local m = Map.new(mode, seed)
    dump(m)
    local taps = {}
    for _ = 1, 60 do
        -- Mostly next to where you stand, so the map grows.
        local x, y
        if math.random() < 0.8 then
            local d = math.random(1, 4)
            x = m.x + (d == 1 and 1 or d == 2 and -1 or 0)
            y = m.y + (d == 3 and 1 or d == 4 and -1 or 0)
        else
            x, y = math.random(-1, Map.COLS), math.random(-1, Map.ROWS)
        end
        Map.tapAt(m, x, y)
        dump(m)
        table.insert(taps, x .. " " .. y)
    end
    io.write(mode, " ", seed, " ", #taps, "\n", table.concat(taps, "\n"), "\n")
end
out:close()
