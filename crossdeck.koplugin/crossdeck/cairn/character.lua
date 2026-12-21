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

--- A new character, rolled. With `raw`, what its background's tables and
-- bond add on top (extra HP, gold, the bond's things) is left for C.finish.
function C.generate(rng, raw)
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
    if not raw then C.finish(ch, rng) end
    return ch
end

--- What the background's tables and the bond give besides their gear, once:
-- the extra HP ("+d4 HP"), gold ("an extra 20gp", "Take 20Gp") and the bond's
-- things (a petty keepsake, a gem, a spirit taking a slot).
function C.finish(ch, rng)
    if ch.finished then return ch end
    ch.finished = true
    C.addHpBonus(ch, rng)
    local b = D.backgrounds[ch.bg]
    for i, t in ipairs(b and b.tables or {}) do
        local row = t.rows[ch.picks[i] or 1]
        if row and row.gold then ch.gold = ch.gold + row.gold end
    end
    local bg = D.bondGear and D.bondGear[ch.bond]
    if bg then
        if bg.gold then ch.gold = ch.gold + bg.gold end
        for _, it in ipairs(bg.items or {}) do table.insert(ch.items, item(it.t, it.b, it.p)) end
    end
    return ch
end

--- The extra HP a background's table gives ("Start with +d4 HP"): its die, or nil.
function C.hpBonus(bi, picks)
    local b = D.backgrounds[bi]
    for i, t in ipairs(b and b.tables or {}) do
        local row = t.rows[picks[i] or 1]
        if row and row.hp then return row.hp end
    end
end

--- Rolls that bonus onto HP and its maximum (once: ch.hpBonus keeps it).
function C.addHpBonus(ch, rng)
    local die = C.hpBonus(ch.bg, ch.picks)
    if not die or ch.hpBonus then return end
    ch.hpBonus = dice(rng or C.defaultRng, 1, die)
    ch.maxhp = ch.maxhp + ch.hpBonus
    ch.hp = ch.hp + ch.hpBonus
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
            for _, g in ipairs(row.items or {}) do
                -- { t, b, p } from the generator (older data: the bare name).
                local name = type(g) == "table" and g.t or g
                if name == "Spellbook" or name == "Scroll" then
                    local sp = spellIn(row.t, name)
                    if sp then sp = sp:gsub("^The ", ""):gsub("%s+$", "") end
                    table.insert(items, item(sp and (name .. ": " .. sp) or name, false, name == "Scroll"))
                elseif type(g) == "table" then
                    table.insert(items, item(g.t, g.b, g.p))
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
    else
        local ok, dropped = C.addFatigue(ch, 1, i)
        if ok and dropped then
            line = ch.name .. " casts " .. spell .. " and adds a Fatigue, dropping " .. dropped .. " to make room."
        elseif ok then
            line = ch.name .. " casts " .. spell .. " and adds a Fatigue."
        else
            line = ch.name .. " casts " .. spell .. ", but has nothing left to drop for the Fatigue."
        end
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
    if not ch.deprived and C.alive(ch) then ch.hp = ch.maxhp end
end

--- Whether a character is alive (STR above 0, not killed).
function C.alive(ch)
    return type(ch) == "table" and (ch.str or 0) > 0 and ch.down ~= "dead"
end

--- Adds (or with n < 0 recovers) Fatigue. With no free slot, an item is
-- dropped to make room (Deprivation & Fatigue), the last one carried; a
-- full inventory of ten slots takes HP to 0. Returns whether Fatigue was
-- added and the name of what was dropped, if anything. Item `keep` (the
-- spellbook being cast) is not the one dropped.
function C.addFatigue(ch, n, keep)
    if n <= 0 then
        ch.fatigue = math.max(0, ch.fatigue + n)
        return true
    end
    local dropped, added = {}, 0
    for _ = 1, n do
        local _, used = C.slots(ch)
        if used >= C.SLOTS then
            local gone
            for i = #ch.items, 1, -1 do
                if not ch.items[i].p and i ~= keep then
                    gone = table.remove(ch.items, i)
                    if keep and i < keep then keep = keep - 1 end
                    break
                end
            end
            if not gone then break end
            table.insert(dropped, gone.t)
        end
        ch.fatigue = ch.fatigue + 1
        added = added + 1
    end
    local _, used = C.slots(ch)
    if used >= C.SLOTS then ch.hp = 0 end
    return added > 0, #dropped > 0 and table.concat(dropped, ", ") or nil
end

-- ---- Scars (Core Rules): what each does, the dice rolled here ------------------------

local function nd6(rng, n) local t = 0 for _ = 1, n do t = t + rng(6) + 1 end return t end

-- "If the total is higher than your max X, take the new result."
local function higher(ch, what, r, cap)
    local key = what == "hp" and "maxhp" or ("max" .. what)
    if r > ch[key] then
        r = math.min(cap, r)
        local was = ch[key]
        ch[key] = r
        if what ~= "hp" then ch[what] = ch[what] + (r - was) end
        return string.format("%d: max %s %d", r, what == "hp" and "HP" or C.ATTR_NAMES[what], r)
    end
    return string.format("%d: no higher than %d", r, ch[key])
end

-- Scars whose roll waits for recovery: { die count, what, add? }.
C.SCAR_LATER = { [3] = { 1, "hp", true }, [4] = { 2, "hp" }, [5] = { 2, "hp" }, [7] = { 3, "dex" } }
local SPOTS = { [1] = { "Neck", "Hands", "Eye", "Chest", "Legs", "Ear" },
                [4] = { "Leg", "Leg", "Arm", "Arm", "Rib", "Skull" } }

--- Scar n (the HP lost when taken to exactly 0): its rolls, now or kept for
-- when the character recovers (ch.scars). Returns a line.
function C.scar(ch, n, rng)
    rng = rng or C.defaultRng
    n = math.max(1, math.min(#D.scars, n))
    ch.scars = type(ch.scars) == "table" and ch.scars or {}
    local parts = {}
    if SPOTS[n] then table.insert(parts, SPOTS[n][rng(6) + 1]) end
    if n == 1 or n == 2 then
        table.insert(parts, "1d6 " .. higher(ch, "hp", nd6(rng, 1), 20))
    elseif n == 3 then
        ch.deprived, ch.deprivedWhy = true, "walloped"
        table.insert(parts, "deprived until rested")
    elseif n == 6 then
        local attr = ({ "str", "str", "dex", "dex", "wil", "wil" })[rng(6) + 1]
        local r = nd6(rng, 3)
        if r > ch[attr] then
            ch[attr] = math.min(18, r)
            ch["max" .. attr] = math.max(ch["max" .. attr], ch[attr])
            table.insert(parts, C.ATTR_NAMES[attr] .. " 3d6 " .. r .. ": now " .. ch[attr])
        else
            table.insert(parts, C.ATTR_NAMES[attr] .. " 3d6 " .. r .. ": no higher")
        end
    elseif n == 8 or n == 10 then
        local r = rng(20) + 1
        if r == 1 or (r ~= 20 and r <= ch.wil) then
            local up = rng(n == 8 and 4 or 6) + 1
            ch.maxwil = math.min(18, ch.maxwil + up)
            ch.wil = math.min(ch.maxwil, ch.wil + up)
            table.insert(parts, "WIL save " .. r .. ": max WIL +" .. up)
        else
            table.insert(parts, "WIL save " .. r .. ": failed")
        end
    elseif n == 9 then
        table.insert(parts, "3d6 " .. higher(ch, "wil", nd6(rng, 3), 18))
    end
    if C.SCAR_LATER[n] then
        table.insert(ch.scars, { n = n })
        table.insert(parts, "its roll waits until recovered (tap HP's maximum)")
    end
    return table.concat(parts, "; ")
end

--- The waiting scar k is over: its roll, now. Returns a line.
function C.recoverScar(ch, k, rng)
    rng = rng or C.defaultRng
    local sc = type(ch.scars) == "table" and ch.scars[k]
    local later = sc and C.SCAR_LATER[sc.n]
    if not later then return nil end
    table.remove(ch.scars, k)
    local r = nd6(rng, later[1])
    local line
    if later[3] then
        ch.maxhp = math.min(20, ch.maxhp + r)
        line = later[1] .. "d6 " .. r .. ": max HP " .. ch.maxhp
        if ch.deprivedWhy == "walloped" then ch.deprived, ch.deprivedWhy = false, nil end
    else
        line = later[1] .. "d6 " .. higher(ch, later[2], r, later[2] == "hp" and 20 or 18)
    end
    line = ch.name .. " recovers from " .. D.scars[sc.n].name .. ": " .. line
    require("crossdeck/cairn/journal").add(line, "character")
    return line
end

--- One Fatigue for a living character, as a short line for the journal.
function C.tire(ch)
    if not C.alive(ch) then return nil end
    local ok, dropped = C.addFatigue(ch, 1)
    if not ok then return ch.name .. " has nothing left to drop for it" end
    local s = ch.name .. " takes a Fatigue"
    if dropped then s = s .. " (no slot free: drops " .. dropped .. ")" end
    if ch.hp == 0 and select(2, C.slots(ch)) >= C.SLOTS then s = s .. ", ten slots full: 0 HP" end
    return s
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
        local i = C.alive(ch) and C.find(ch, "Ration")
        if not C.alive(ch) then
            -- The dead neither eat nor rest.
        elseif i then
            C.useOne(ch, i)
            ch.deprived = false
            ch.deprivedDay, ch.deprivedWhy = nil, nil
            ch.panicked = nil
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
            if C.alive(ch) and C.free(ch) > 0 and (not best or C.free(ch) > C.free(best)) then best = ch end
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

function C.story(ch, party)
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
    -- Character Creation: only the youngest character rolls the Omen.
    local younger
    for _, o in ipairs(party or {}) do
        if o ~= ch and type(o.age) == "number" and o.age < ch.age then younger = o end
    end
    table.insert(lines, younger and (younger.name .. ", the youngest, holds the party's omen.")
        or (D.omens[ch.omen] or ""))
    local petty = C.petty(ch)
    if #petty > 0 then
        table.insert(lines, "")
        table.insert(lines, "PETTY ITEMS (no slot)")
        table.insert(lines, table.concat(petty, ", "))
    end
    return table.concat(lines, "\n")
end

-- What a broken or missing field of a saved character becomes.
local DEFAULTS = { bg = 1, age = 20, gold = 0, bond = 1, omen = 1, fatigue = 0, hp = 1, maxhp = 1,
                   str = 10, dex = 10, wil = 10, maxstr = 10, maxdex = 10, maxwil = 10 }

--- A saved character with a broken field is mended, not thrown away: a
-- default for a bad number, the bad items dropped. False only when it is
-- not a character at all.
function C.repair(ch)
    if type(ch) ~= "table" then return false end
    if type(ch.name) ~= "string" or ch.name == "" then ch.name = "Nameless" end
    for _, k in ipairs({ "items", "traits", "picks" }) do
        if type(ch[k]) ~= "table" then ch[k] = {} end
    end
    for k, v in pairs(DEFAULTS) do
        if type(ch[k]) ~= "number" or ch[k] ~= ch[k] then ch[k] = ch["max" .. k] or v end
        if type(ch[k]) ~= "number" then ch[k] = v end
    end
    if not D.backgrounds[ch.bg] then ch.bg = 1 end
    local items = {}
    for _, it in ipairs(ch.items) do
        if type(it) == "table" and type(it.t) == "string" then table.insert(items, it)
        elseif type(it) == "string" then table.insert(items, { t = it }) end
    end
    ch.items = items
    if ch.down ~= nil and ch.down ~= "crit" and ch.down ~= "dead" then ch.down = nil end
    if ch.panicked ~= nil then ch.panicked = ch.panicked == true or nil end
    if ch.scars ~= nil then
        local ok = {}
        for _, sc in ipairs(type(ch.scars) == "table" and ch.scars or {}) do
            if type(sc) == "table" and C.SCAR_LATER[sc.n] then table.insert(ok, sc) end
        end
        ch.scars = ok
    end
    if ch.deprivedDay ~= nil and type(ch.deprivedDay) ~= "number" then ch.deprivedDay = nil end
    if ch.deprivedWhy ~= nil and type(ch.deprivedWhy) ~= "string" then ch.deprivedWhy = nil end
    return C.valid(ch)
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
