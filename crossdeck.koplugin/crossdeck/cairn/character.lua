--[[--
A Cairn character: made the way Cairn second edition's Character Creation
says (a background with its name, gear and two tables; 3d6 STR, DEX and
WIL; 1d6 Hit Protection; the eight traits, a bond, an omen, 2d20+10 years),
then kept: HP and attributes go up and down, saves are rolled against the
attributes, and the ten inventory slots hold items and Fatigue.

Cairn second edition by Yochai Gal, CC BY-SA 4.0.
--]]--

local D = require("crossdeck/cairn/data")

local C = {}

C.SLOTS = 10
C.PARTY = 4 -- characters kept at once
C.ATTRS = { "str", "dex", "wil" }
C.ATTR_NAMES = { str = "STR", dex = "DEX", wil = "WIL" }
C.MAX_ARMOR = 3

function C.defaultRng(n) return math.random(0, n - 1) end

local function dice(rng, k, n)
    local s = 0
    for _ = 1, k do s = s + rng(n) + 1 end
    return s
end

local function item(t, bulky, petty) return { t = t, b = bulky or nil, p = petty or nil } end

--- A new character, rolled.
function C.generate(rng)
    rng = rng or C.defaultRng
    local bi = rng(#D.backgrounds) + 1
    local b = D.backgrounds[bi]
    local ch = {
        name = b.names[rng(#b.names) + 1],
        bg = bi,
        age = dice(rng, 2, 20) + 10,
        gold = dice(rng, b.gold[1], b.gold[2]),
        traits = {},
        bond = rng(#D.bonds) + 1,
        omen = rng(#D.omens) + 1,
        picks = {},
        items = {},
        fatigue = 0,
        deprived = false,
    }
    for _, a in ipairs(C.ATTRS) do
        ch[a] = dice(rng, 3, 6)
        ch["max" .. a] = ch[a]
    end
    ch.hp = dice(rng, 1, 6)
    ch.maxhp = ch.hp
    for i, t in ipairs(D.traits) do ch.traits[i] = rng(#t.rows) + 1 end
    for i, t in ipairs(b.tables) do ch.picks[i] = rng(#t.rows) + 1 end
    ch.items = C.gear(bi, ch.picks)
    return ch
end

-- "Take the Read Mind Spellbook" / "a Spellbook of Control Plants" /
-- "a Scroll of Mirrorwalk": the spell's name in a background's text.
local function spellIn(text, what)
    return text:match(what .. " of ([%u][%w'%-]*%s?[%u]?[%w'%-]*)")
        or text:match(what:lower() .. " of ([%u][%w'%-]*%s?[%u]?[%w'%-]*)")
        or text:match("([%u][%w'%-]*%s?[%u]?[%w'%-]*) " .. what)
end

--- A background's gear with what its two tables gave (`picks`).
function C.gear(bi, picks)
    local b = D.backgrounds[bi]
    local items = {}
    for _, g in ipairs(b.gear) do table.insert(items, item(g.t, g.b, g.p)) end
    for i, t in ipairs(b.tables) do
        local row = t.rows[picks[i] or 1]
        if row and row.item then
            -- "Catring: 2 charges. Climb up walls..." stays whole, so the slot says what it does.
            local petty = row.t:lower():find("petty", 1, true) ~= nil
            table.insert(items, item(row.item, false, petty))
        elseif row then
            for _, name in ipairs(row.items or {}) do
                if name == "Spellbook" or name == "Scroll" then
                    local sp = spellIn(row.t, name)
                    if sp then sp = sp:gsub("^The ", ""):gsub("%s+$", "") end
                    table.insert(items, item(sp and (name .. ": " .. sp) or name, false, name == "Scroll"))
                else
                    table.insert(items, item(name))
                end
            end
        end
    end
    return items
end

-- ---- magic ----------------------------------------------------------------------------

--- A spell by name, from the Warden's Guide's 100 or the site's More
-- Spellbooks: { name, t }.
function C.spell(name)
    if not name then return nil end
    local key = name:lower():gsub("^%s+", ""):gsub("%s+$", "")
    for _, list in ipairs({ D.spells, D.moreSpells or {} }) do
        for _, sp in ipairs(list) do
            if sp.name:lower() == key then return sp end
        end
    end
end

--- Whether an item is a spellbook or a scroll, and the spell's name in it
-- ("Spellbook: Read Mind", "Spellbook (Thicket: ...)").
function C.magic(it)
    local kind, rest = it.t:match("^(Spellbook)(.*)$")
    if not kind then kind, rest = it.t:match("^(Scroll)(.*)$") end
    if not kind then return nil end
    local name = rest:match("^:%s*(.+)$") or rest:match("^%s*%(([^:]+):") or rest:match("^ of (.+)$")
    return kind:lower(), name
end

--- The spell an item holds and what it does, as text.
function C.spellText(it, ch)
    local kind, name = C.magic(it)
    if not kind then return "" end
    local sp = C.spell(name)
    if sp then return sp.name .. ": " .. sp.t end
    local inner = it.t:match("%((.+)%)$")
    if inner then return inner end
    -- The background's table said what it is.
    if ch then
        local b = C.background(ch)
        for i, t in ipairs(b.tables) do
            local row = t.rows[ch.picks[i] or 1]
            if row and row.t:find(kind == "scroll" and "Scroll" or "Spellbook", 1, true) then return row.t end
        end
    end
    return name or ""
end

--- Casts the spell in item i: a spellbook adds a Fatigue (or must make
-- room for one), a scroll is gone after. In danger or deprived, a WIL save
-- first (`danger`). Returns a line.
function C.cast(ch, i, danger, rng)
    local it = ch.items[i]
    local kind, name = C.magic(it)
    if not kind then return nil end
    local spell = name or "a spell"
    local line
    if kind == "scroll" then
        table.remove(ch.items, i)
        line = ch.name .. " reads " .. spell .. " from a scroll, and the scroll crumbles."
    elseif C.addFatigue(ch, 1) then
        line = ch.name .. " casts " .. spell .. " and adds a Fatigue."
    else
        line = ch.name .. " casts " .. spell .. ", but has no room for the Fatigue: drop an item for it."
    end
    if danger then
        local ok, r = C.save(ch, "wil", rng)
        line = line .. string.format(" WIL save %d: %s.", r, ok and "it works" or "it goes wrong (the Warden says how)")
    end
    require("crossdeck/cairn/journal").add(line, "magic")
    return line
end

--- A spellbook item for spell `sp`.
function C.spellbook(sp) return item("Spellbook: " .. sp.name) end

--- A random spell: from the Warden's Guide's d100, or the site's d666.
function C.randomSpell(rng, more)
    rng = rng or C.defaultRng
    local list = more and D.moreSpells or D.spells
    return list[rng(#list) + 1]
end

function C.background(ch) return D.backgrounds[ch.bg] or D.backgrounds[1] end

--- Armor from what is carried ("(1 Armor", "+1 Armor"), at most 3.
function C.armor(ch)
    local a = 0
    for _, it in ipairs(ch.items) do
        local n = it.t:match("[(,]%s*%+?(%d)%s+Armor") or it.t:match("^%+?(%d)%s+Armor")
            or it.t:match("%+(%d) Armor")
        if n then a = a + tonumber(n) end
    end
    return math.min(a, C.MAX_ARMOR)
end

--- The ten slots, in order: { kind = "item", i = index } (a bulky item
-- takes two, the second with second = true), { kind = "fatigue" } or
-- { kind = "empty" }. Also returns the slots used, which can pass ten.
function C.slots(ch)
    local out, used = {}, 0
    for i, it in ipairs(ch.items) do
        if not it.p then
            table.insert(out, { kind = "item", i = i })
            used = used + 1
            if it.b then
                table.insert(out, { kind = "item", i = i, second = true })
                used = used + 1
            end
        end
    end
    for _ = 1, ch.fatigue do
        table.insert(out, { kind = "fatigue" })
        used = used + 1
    end
    while #out < C.SLOTS do table.insert(out, { kind = "empty" }) end
    while #out > C.SLOTS do table.remove(out) end
    return out, used
end

--- The petty items, which take no slot.
function C.petty(ch)
    local list = {}
    for _, it in ipairs(ch.items) do
        if it.p then table.insert(list, it.t) end
    end
    return list
end

--- A save: d20 against the attribute, 1 always passes, 20 always fails.
function C.save(ch, attr, rng)
    rng = rng or C.defaultRng
    local r = rng(20) + 1
    local ok = r == 1 or (r ~= 20 and r <= ch[attr])
    ch.last = { a = attr, r = r, v = ch[attr], ok = ok }
    require("crossdeck/cairn/journal").add(ch.name .. ": " .. C.lastLine(ch), "character")
    return ok, r
end

function C.lastLine(ch)
    local l = ch.last
    if not l then return "Tap STR, DEX or WIL to save" end
    return string.format("%s save: %d against %d, %s", C.ATTR_NAMES[l.a] or "?", l.r, l.v,
        l.ok and "PASSED" or "FAILED")
end

--- Changes HP or an attribute, kept between 0 and its maximum (or 18).
function C.add(ch, what, n)
    local max = what == "hp" and ch.maxhp or ch["max" .. what]
    ch[what] = math.max(0, math.min(max or 18, ch[what] + n))
end

--- Raises or lowers a maximum (a scar, growth), taking the value along when it is full.
function C.addMax(ch, what, n)
    local key = "max" .. what
    local full = ch[what] >= ch[key]
    ch[key] = math.max(1, math.min(what == "hp" and 20 or 18, ch[key] + n))
    if full or ch[what] > ch[key] then ch[what] = ch[key] end
end

--- A short rest: HP back to the maximum, unless deprived.
function C.rest(ch)
    if not ch.deprived then ch.hp = ch.maxhp end
end

function C.addFatigue(ch, n)
    local _, used = C.slots(ch)
    if n > 0 and used >= C.SLOTS then return false end
    ch.fatigue = math.max(0, ch.fatigue + n)
    return true
end

--- How many uses an item has left ("Rations (3 uses)"), or nil.
function C.uses(it)
    local n = it.t:match("(%d+) uses?%f[%A]")
    return n and tonumber(n)
end

--- Uses one of item i: "(3 uses)" becomes "(2 uses)"; the last use drops
-- the item. Returns the uses left.
function C.useOne(ch, i)
    local it = ch.items[i]
    local n = it and C.uses(it)
    if not n then return nil end
    n = math.max(0, n - 1)
    if n == 0 then
        table.remove(ch.items, i)
    else
        it.t = it.t:gsub("(%d+)( uses?)%f[%A]", function() return n .. (n == 1 and " use" or " uses") end, 1)
    end
    return n
end

--- The first item whose name starts with `name` ("Rations") and has uses left.
function C.find(ch, name)
    for i, it in ipairs(ch.items) do
        if it.t:lower():sub(1, #name) == name:lower() and (C.uses(it) or 0) > 0 then return i end
    end
end

--- Free slots left.
function C.free(ch)
    local _, used = C.slots(ch)
    return math.max(0, C.SLOTS - used)
end

--- Make Camp (Wilderness Actions): each eats a ration; those who could rest
-- (fed, not deprived) lose all their Fatigue and get their HP back. One
-- without a ration is deprived. Returns a line per character.
function C.makeCamp(party)
    local lines = {}
    for _, ch in ipairs(party) do
        local i = C.find(ch, "Ration")
        if i then
            C.useOne(ch, i)
            ch.deprived = false
            ch.fatigue = 0
            ch.hp = ch.maxhp
            table.insert(lines, ch.name .. " eats and rests")
        else
            ch.deprived = true
            table.insert(lines, ch.name .. " has no rations: deprived")
        end
    end
    return lines
end

-- Supply: 1d4 rations, a die bigger for each more who forages, up to 1d12.
C.SUPPLY_DICE = { 4, 6, 8, 10, 12 }

--- Supply (Wilderness Actions): the party forages; the rations go to whoever
-- has room. Returns the die, the roll and how many could be carried.
function C.supply(party, rng)
    rng = rng or C.defaultRng
    local die = C.SUPPLY_DICE[math.min(#C.SUPPLY_DICE, math.max(1, #party))]
    local n = rng(die) + 1
    local carried = 0
    for _ = 1, n do
        local best
        for _, ch in ipairs(party) do
            if C.free(ch) > 0 and (not best or C.free(ch) > C.free(best)) then best = ch end
        end
        if not best then break end
        table.insert(best.items, { t = "Rations (3 uses)" })
        carried = carried + 1
    end
    return die, n, carried
end

-- Story: background, traits, bond, omen, what the tables gave.
function C.traitsLine(ch)
    local parts = {}
    for i, t in ipairs(D.traits) do
        table.insert(parts, t.name .. ": " .. (t.rows[ch.traits[i]] or "?"))
    end
    return table.concat(parts, ". ") .. "."
end

function C.story(ch)
    local b = C.background(ch)
    local lines = {
        ch.name .. ", " .. b.name .. ", age " .. ch.age,
        "",
        b.quote,
        "",
        C.traitsLine(ch),
    }
    for i, t in ipairs(b.tables) do
        local row = t.rows[ch.picks[i] or 1]
        if row then
            table.insert(lines, "")
            table.insert(lines, t.q:upper())
            table.insert(lines, row.item and (row.item .. ": " .. row.t) or row.t)
        end
    end
    table.insert(lines, "")
    table.insert(lines, "BOND")
    table.insert(lines, D.bonds[ch.bond] or "")
    table.insert(lines, "")
    table.insert(lines, "OMEN")
    table.insert(lines, D.omens[ch.omen] or "")
    local petty = C.petty(ch)
    if #petty > 0 then
        table.insert(lines, "")
        table.insert(lines, "PETTY ITEMS (no slot)")
        table.insert(lines, table.concat(petty, ", "))
    end
    return table.concat(lines, "\n")
end

function C.valid(ch)
    if type(ch) ~= "table" or type(ch.name) ~= "string" or type(ch.items) ~= "table"
        or type(ch.traits) ~= "table" or type(ch.picks) ~= "table" then return false end
    for _, k in ipairs({ "bg", "age", "gold", "bond", "omen", "fatigue", "hp", "maxhp",
                         "str", "dex", "wil", "maxstr", "maxdex", "maxwil" }) do
        if type(ch[k]) ~= "number" then return false end
    end
    for _, it in ipairs(ch.items) do
        if type(it) ~= "table" or type(it.t) ~= "string" then return false end
    end
    return D.backgrounds[ch.bg] ~= nil
end

return C
