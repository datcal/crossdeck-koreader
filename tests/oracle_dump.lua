-- Rolls many random readings of every genre and kind, and prints each as
--   dice <TAB> title|body|brief|meta
-- so tests/check_oracle.sh can compare the words with CrossDeck's own C++.
package.path = "crossdeck.koplugin/?.lua;" .. package.path
local Oracle = require("crossdeck/oracle")
math.randomseed(tonumber(arg[1]) or 1)
local n = tonumber(arg[2]) or 3000
local o = Oracle.new()
for _ = 1, n do
    local genre = math.random(0, 4)
    o.genre = genre
    o.odds = math.random(0, 4)
    local r
    if genre == Oracle.ONEPAGE then
        r = Oracle.consultOpse(o, nil, math.random(0, 13), math.random(0, 2))
    elseif genre == Oracle.RECLUSE then
        r = Oracle.consultRecluse(o, nil, math.random(0, 2))
    else
        r = Oracle.consult(o, nil, math.random(0, 9))
    end
    assert(Oracle.valid(r))
    io.write(string.format("%d %d %d %d %s\t%s|%s|%s|%s\n", r.genre, r.kind, r.odds, r.roll,
        table.concat(r.pick, " "), Oracle.title(r), Oracle.body(r), Oracle.brief(r), Oracle.meta(r)))
end
