--[[--
A Cairn fight, by the Core Rules' Combat: the party (the Character tool's
characters, as they are) against foes from the bestiary or made up.

- There is no initiative: each round the PCs act, then their foes. In the
  first round each PC must pass a DEX save to act at all.
- Attacks always hit: roll the weapon's die (two weapons or "d8+d8": keep
  the highest), take away the target's Armor (at most 3) and deal the rest to
  HP. Enhanced attacks roll d12, impaired ones d4; unarmed is d4.
- Damage past 0 HP comes off STR, then the target saves on its new STR or
  takes Critical Damage: a PC is out of the fight and dying, a foe is dead.
  STR 0 is death.
- A PC taken to exactly 0 HP gets the Scar for the HP lost in that attack.
- Morale: foes save on WIL when they take their first casualty and again
  when half of them are down; a group saves once, on its best WIL (its
  leader's). A lone foe saves when it reaches 0 HP. A failed save: they flee.
- Several attackers on one target in a round, PCs on a foe or foes on a
  PC: all the dice are rolled and the single highest is kept. The attacks
  come one at a time here, so a higher roll later in the round takes the
  place of the lower one: the target is as it was before that roll (HP,
  STR, a Scar's changes, dying), then takes the higher one; a lower roll
  does nothing.
- A Bandit detachment's leader: if the leader dies, the others flee.
- Retreat: a DEX save, and somewhere safe to run to; one who gets away is
  out of the fight. Panic (surrounded, a great fear): a WIL save or 0 HP, no
  act in the first round, attacks impaired; a WIL save as an action ends it.
- Detachments: attacks on them by individuals are impaired; their attacks
  are enhanced and blast.

Cairn second edition by Yochai Gal, CC BY-SA 4.0.
--]]--

local B = require("crossdeck/cairn/bestiary")
local C = require("crossdeck/cairn/character")
local D = require("crossdeck/cairn/data")

local Cb = {}

Cb.LOG = 40
Cb.MAX_FOES = 8

function Cb.new()
    return { round = 0, foes = {}, log = {}, acts = {}, start = 0, first = false, half = false, hits = {}, fled = {} }
end

function Cb.valid(cb)
    if type(cb) ~= "table" or type(cb.round) ~= "number" or type(cb.foes) ~= "table" or type(cb.log) ~= "table"
        or type(cb.acts) ~= "table" then return false end
    -- Fields added later, or broken in a save: given back rather than lost.
    if type(cb.start) ~= "number" then cb.start = #cb.foes end
    if type(cb.hits) ~= "table" then cb.hits = {} end
    if type(cb.fled) ~= "table" then cb.fled = {} end
    if cb.clears ~= nil and type(cb.clears) ~= "table" then cb.clears = nil end
    cb.first, cb.half = cb.first == true, cb.half == true
    for _, f in ipairs(cb.foes) do
        if type(f) ~= "table" or type(f.name) ~= "string" or type(f.hp) ~= "number" or type(f.str) ~= "number"
            or type(f.attacks) ~= "table" then return false end
        if type(f.maxhp) ~= "number" then f.maxhp = f.hp end
        if type(f.armor) ~= "number" then f.armor = 0 end
        if type(f.wil) ~= "number" then f.wil = 10 end
        if type(f.state) ~= "string" then f.state = "fighting" end
        if f.leader ~= nil then f.leader = f.leader == true or nil end
        if f.band ~= nil and type(f.band) ~= "string" then f.band = nil end
        for i = #f.attacks, 1, -1 do
            local a = f.attacks[i]
            if type(a) ~= "table" or type(a.dice) ~= "table" or #a.dice == 0 then table.remove(f.attacks, i) end
        end
        if #f.attacks == 0 then f.attacks = { { name = "unarmed", dice = { 4 } } } end
    end
    return true
end

local function log(cb, line)
    -- A fight of the run in play goes in its journal too.
    local J = require("crossdeck/cairn/journal")
    if J.run and J.run.combat == cb then J.add(line, "combat") end
    table.insert(cb.log, line)
    while #cb.log > Cb.LOG do table.remove(cb.log, 1) end
    return line
end

local function d20(rng) return rng(20) + 1 end

--- A save: d20 equal or under; 1 passes, 20 fails.
local function save(value, rng)
    local r = d20(rng)
    return r == 1 or (r ~= 20 and r <= value), r
end

--- A foe from a bestiary monster: "Goblin", then "Goblin 2"...
function Cb.addFoe(cb, m)
    if #cb.foes >= Cb.MAX_FOES then return nil end
    local n = 1
    for _, f in ipairs(cb.foes) do
        if f.kind == m.name then n = n + 1 end
    end
    local f = { name = m.name .. (n > 1 and (" " .. n) or ""), kind = m.name, hp = m.hp, maxhp = m.hp,
                armor = m.armor, str = m.str, maxstr = m.str, dex = m.dex, wil = m.wil, attacks = {},
                detachment = m.detachment or nil, leader = m.leader or nil, band = m.band, state = "fighting" }
    for _, a in ipairs(m.attacks) do
        table.insert(f.attacks, { name = a.name, dice = { unpack(a.dice) }, blast = a.blast, pierce = a.pierce })
    end
    if #f.attacks == 0 then f.attacks = { { name = "unarmed", dice = { 4 } } } end
    table.insert(cb.foes, f)
    cb.start = cb.start + 1
    log(cb, f.name .. " joins: " .. B.statLine(m))
    return f
end

--- A foe made up on the spot.
function Cb.addCustom(cb, name, hp, armor, str, die)
    return Cb.addFoe(cb, { name = name, hp = hp, armor = math.min(3, armor), str = str, dex = 10, wil = 10,
                           attacks = { { name = "attack", dice = { die } } } })
end

function Cb.standing(cb)
    local n = 0
    for _, f in ipairs(cb.foes) do
        if f.state == "fighting" then n = n + 1 end
    end
    return n
end

--- The weapons a character carries: { name, dice } from items like
-- "Long Sword (d10, bulky)" or "Twin Daggers (d6+d6)", and unarmed (d4).
function Cb.weapons(ch)
    local list = {}
    for _, it in ipairs(ch.items) do
        local inside = it.t:match("%((d%d+[^)]*)%)")
        if inside then
            local dice = {}
            for d in inside:match("^[d%d%+]+"):gmatch("d(%d+)") do table.insert(dice, tonumber(d)) end
            if #dice > 0 then table.insert(list, { name = it.t:match("^(.-)%s*%(") or it.t, dice = dice }) end
        end
    end
    table.insert(list, { name = "Unarmed", dice = { 4 } })
    return list
end

--- Rolls damage: the dice (keeping the highest), or d12 enhanced, d4
-- impaired. Returns the roll and how it read ("d8+d8: 3, 7").
function Cb.rollDamage(dice, mode, rng)
    if mode == "enhanced" then dice = { 12 } elseif mode == "impaired" then dice = { 4 } end
    local best, rolls, names = 0, {}, {}
    for _, d in ipairs(dice) do
        local r = rng(d) + 1
        best = math.max(best, r)
        table.insert(rolls, tostring(r))
        table.insert(names, "d" .. d)
    end
    return best, table.concat(names, "+") .. ": " .. table.concat(rolls, ", ")
end

-- Damage to anyone with hp, str, maxstr: returns a line on what it did and
-- whether it took the target down ("crit" or "dead").
local function harm(t, dmg, armor, pc, rng)
    local dealt = math.max(0, dmg - armor)
    local parts = { string.format("%d damage%s", dealt, armor > 0 and (" after " .. armor .. " Armor") or "") }
    local down
    if dealt <= t.hp then
        t.hp = t.hp - dealt
        if pc and t.hp == 0 and dealt > 0 then
            local n = math.min(dealt, #D.scars)
            local scar = D.scars[n]
            table.insert(parts, "0 HP exactly: Scar " .. n .. ", " .. scar.name .. ": " .. scar.t
                .. " (" .. C.scar(t, n, rng) .. ")")
        end
    else
        local over = dealt - t.hp
        t.hp = 0
        t.str = math.max(0, t.str - over)
        table.insert(parts, over .. " to STR, now " .. t.str)
        if t.str == 0 then
            down = "dead"
            table.insert(parts, "STR 0: dead")
        else
            local ok, r = save(t.str, rng)
            if ok then
                table.insert(parts, "STR save " .. r .. ": still fighting")
            else
                down = pc and "crit" or "dead"
                table.insert(parts, "STR save " .. r .. ": Critical Damage, " ..
                    (pc and "out of the fight and dying unless tended" or "dead"))
            end
        end
    end
    return table.concat(parts, ". "), down
end

-- Morale after a foe goes down, or reaches 0 HP alone.
local function morale(cb, rng, lone)
    local left = {}
    local best = 0
    for _, f in ipairs(cb.foes) do
        if f.state == "fighting" then
            table.insert(left, f)
            best = math.max(best, f.wil)
        end
    end
    if #left == 0 then return end
    local why
    if lone then
        why = "alone at 0 HP"
    elseif not cb.first then
        cb.first, why = true, "first casualty"
    elseif not cb.half and #left <= cb.start / 2 then
        cb.half, why = true, "half down"
    end
    if not why then return end
    local ok, r = save(best, rng)
    if ok then
        log(cb, string.format("Morale (%s): WIL %d, rolled %d: they stand", why, best, r))
    else
        for _, f in ipairs(left) do f.state = "fled" end
        log(cb, string.format("Morale (%s): WIL %d, rolled %d: they flee!", why, best, r))
    end
end

-- One step better or worse: enhanced and impaired cancel out.
local function shift(mode, by)
    if by == "impaired" then return mode == "enhanced" and nil or "impaired" end
    if by == "enhanced" then return mode == "impaired" and nil or "enhanced" end
    return mode
end

-- What a hit can change on its target, to put back when a higher roll
-- takes its place: a foe's HP, STR and morale; a PC's too, and what a
-- Scar or Critical Damage did.
local FOE_KEYS = { "hp", "str", "moraled" }
local PC_KEYS = { "hp", "str", "dex", "wil", "maxhp", "maxstr", "maxdex", "maxwil", "down", "deprived",
                  "deprivedWhy" }
local function copyList(l)
    if type(l) ~= "table" then return l end
    local out = {}
    for k, v in ipairs(l) do out[k] = v end
    return out
end
local function snapshot(t, pc)
    local was = {}
    for _, k in ipairs(pc and PC_KEYS or FOE_KEYS) do was[k] = t[k] end
    if pc then was.scars, was.scarred = copyList(t.scars), copyList(t.scarred) end
    return was
end
local function restore(t, was, pc)
    for _, k in ipairs(pc and PC_KEYS or FOE_KEYS) do t[k] = was[k] end
    if pc then t.scars, t.scarred = copyList(was.scars), copyList(was.scarred) end
end

-- Several attackers on one target in a round: all the dice are rolled and
-- the single highest is kept. The attacks come one at a time, so a higher
-- roll later in the round takes the lower one's place: the target is put
-- back as it was before the round's first hit, then takes the higher roll.
-- A lower roll does nothing. `key` names the target in cb.hits. Returns
-- harm's line and down.
local function keepHighest(cb, key, t, dmg, armor, pc, rng)
    cb.hits = cb.hits or {}
    local prev = cb.hits[key]
    if prev and prev.round ~= cb.round then prev = nil end
    if prev and dmg <= prev.dmg then
        return "lower than the " .. prev.dmg .. " already rolled on " .. (pc and "them" or "it")
            .. " this round: the highest is kept, no more damage"
    end
    local was = prev and prev.was or snapshot(t, pc)
    if prev then restore(t, was, pc) end
    local line, down = harm(t, dmg, armor, pc, rng)
    if prev then line = "the highest roll is kept (" .. dmg .. " in place of " .. prev.dmg .. "): " .. line end
    cb.hits[key] = { round = cb.round, dmg = dmg, was = was }
    return line, down
end

--- A PC attacks foe fi with weapon w ({ dice }) in mode (nil, "enhanced",
-- "impaired"). Attacks on a detachment are impaired. When another PC hit
-- the same foe this round, only the single highest roll counts
-- (keepHighest). Returns the log line.
function Cb.pcAttack(cb, ch, w, mode, fi, rng)
    rng = rng or C.defaultRng
    local f = cb.foes[fi]
    if f.detachment and not w.blast then mode = shift(mode, "impaired") end
    -- A panicked character's attacks are impaired (Panic).
    if ch.panicked then mode = shift(mode, "impaired") end
    local dmg, how = Cb.rollDamage(w.dice, mode, rng)
    local line, down = keepHighest(cb, f.name, f, dmg, f.armor, false, rng)
    local out = log(cb, string.format("%s hits %s with %s (%s%s): %s", ch.name, f.name, w.name:lower(), how,
        mode and (", " .. mode) or "", line))
    if down then
        f.state = down
        local band = {}
        for _, o in ipairs(cb.foes) do
            if f.leader and o.state == "fighting" and o.band ~= nil and o.band == f.band then table.insert(band, o) end
        end
        if #band > 0 then
            -- Bandits: "If the leader dies, the others will flee."
            for _, o in ipairs(band) do o.state = "fled" end
            log(cb, f.name .. " falls: the others of the band flee!")
        else
            morale(cb, rng)
        end
    elseif f.hp == 0 and Cb.standing(cb) == 1 and not f.moraled then
        -- A lone foe saves once, when it is brought to 0 HP.
        f.moraled = true
        morale(cb, rng, true)
    end
    return out
end

--- Retreat: PC i tries to run (a DEX save; the player names somewhere safe
-- to run to). Away, they are out of the fight. Returns the log line.
function Cb.retreat(cb, i, ch, rng)
    rng = rng or C.defaultRng
    local ok, r = save(ch.dex, rng)
    if ok then cb.fled[i] = true end
    return log(cb, string.format("%s tries to retreat: DEX save %d against %d, %s", ch.name, r, ch.dex,
        ok and "gets away" or "cannot break away"))
end

--- Whether PC i got away.
function Cb.away(cb, i) return cb.fled ~= nil and cb.fled[i] == true end

--- Surrounded by enemies or facing a great fear: a WIL save or panic (0
-- HP, no act in the first round, attacks impaired). Returns the log line.
function Cb.panic(cb, ch, why, rng)
    rng = rng or C.defaultRng
    local ok, r = save(ch.wil, rng)
    if not ok then
        ch.panicked = true
        ch.hp = 0
    end
    return log(cb, string.format("%s, %s: WIL save %d against %d, %s", ch.name, why, r, ch.wil,
        ok and "holds" or "panics (0 HP, attacks impaired)"))
end

--- A panicked PC's action: a WIL save to overcome it. Returns the log line.
function Cb.calm(cb, ch, rng)
    rng = rng or C.defaultRng
    local ok, r = save(ch.wil, rng)
    if ok then ch.panicked = nil end
    return log(cb, string.format("%s tries to master the panic: WIL save %d against %d, %s", ch.name, r, ch.wil,
        ok and "calm again" or "still panicked"))
end

--- Foe fi attacks with its attack ai: a blast hits every PC (each rolled
-- apart), else the PC `ch`. When other foes hit the same PC this round,
-- only the single highest roll counts (keepHighest). Returns the log lines.
function Cb.foeAttack(cb, fi, ai, party, ch, mode, rng)
    rng = rng or C.defaultRng
    local f = cb.foes[fi]
    local a = f.attacks[ai] or f.attacks[1]
    -- A detachment's attacks on individuals are enhanced and blast.
    if f.detachment then mode = shift(mode, "enhanced") end
    local targets = (a.blast or f.detachment) and party or { ch }
    local away = {}
    for k, p in ipairs(party) do if Cb.away(cb, k) then away[p] = true end end
    local lines = {}
    for _, t in ipairs(targets) do
      if C.alive(t) and not away[t] then
        local dmg, how = Cb.rollDamage(a.dice, mode, rng)
        local line, down = keepHighest(cb, "pc:" .. t.name, t, dmg, a.pierce and 0 or C.armor(t), true, rng)
        if down then t.down = down end
        table.insert(lines, log(cb, string.format("%s's %s hits %s (%s%s): %s", f.name, a.name, t.name, how,
            mode and (", " .. mode) or "", line)))
      end
    end
    return lines
end

--- Damage to a PC from anything, as one attack: to HP, past 0 to STR with
-- its save, a Scar at exactly 0. Returns the line ("Ana takes 4: ...").
function Cb.damage(ch, dmg, armor, rng)
    local line, down = harm(ch, dmg, armor and C.armor(ch) or 0, true, rng or C.defaultRng)
    if down then ch.down = down end
    return ch.name .. " takes " .. dmg .. ": " .. line
end

--- Damage from anything else in a fight (a fall, a trap): as an attack.
function Cb.hurt(cb, ch, dmg, armor, rng)
    return log(cb, Cb.damage(ch, dmg, armor, rng))
end

--- The fight begins: round 1, each PC saves on DEX to act.
function Cb.begin(cb, party, rng)
    rng = rng or C.defaultRng
    cb.round = 1
    cb.acts = {}
    for i, ch in ipairs(party) do
        if ch.panicked then
            cb.acts[i] = false
            log(cb, "Round 1: " .. ch.name .. " is panicked and does not act")
        elseif C.alive(ch) and not ch.down then
            local ok, r = save(ch.dex, rng)
            cb.acts[i] = ok
            log(cb, string.format("Round 1: %s's DEX save %d against %d: %s", ch.name, r, ch.dex,
                ok and "acts" or "loses this turn"))
        else
            cb.acts[i] = false
        end
    end
end

function Cb.nextRound(cb)
    cb.round = cb.round + 1
    cb.acts = {}
    log(cb, "Round " .. cb.round)
end

--- Whether PC i may act this round.
function Cb.canAct(cb, i, ch)
    if ch.down or ch.str <= 0 or Cb.away(cb, i) then return false end
    return cb.round ~= 1 or cb.acts[i] ~= false
end

--- The fight is over: foes gone, the round count with them. PCs keep their
-- wounds: one taking Critical Damage is still dying until tended.
function Cb.finish(cb, party)
    local clears = cb.clears
    local fresh = Cb.new()
    for k in pairs(cb) do cb[k] = nil end
    for k, v in pairs(fresh) do cb[k] = v end
    -- Rooms fought in, not yet written on the map, stay to be.
    if type(clears) == "table" and #clears > 0 then cb.clears = clears end
end

function Cb.foeLine(f, short)
    if short then
        -- Two to a row: HP and STR only, or how it left the fight.
        if f.state ~= "fighting" then return f.state:upper() end
        return string.format("%d HP %d STR", f.hp, f.str)
    end
    local s = string.format("%d/%d HP  %d STR", f.hp, f.maxhp, f.str)
    if f.armor > 0 then s = s .. "  " .. f.armor .. " AR" end
    if f.state ~= "fighting" then s = s .. "  " .. f.state:upper() end
    return s
end

return Cb
