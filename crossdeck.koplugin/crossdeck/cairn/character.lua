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
    -- Ten slots filled from the start: 0 HP until something is left behind.
    C.checkLoad(ch)
    return ch
end

--- What C.finish will add, to show before it does: the gold from the
-- background's tables and the bond, the extra HP's die, the bond's things.
function C.extras(ch)
    if ch.finished then return { gold = 0, items = {} } end
    local gold = 0
    local b = D.backgrounds[ch.bg]
    for i, t in ipairs(b and b.tables or {}) do
        local row = t.rows[ch.picks[i] or 1]
        if row and row.gold then gold = gold + row.gold end
    end
    local bg = D.bondGear and D.bondGear[ch.bond]
    if bg and bg.gold then gold = gold + bg.gold end
    local items = {}
    for _, it in ipairs(bg and bg.items or {}) do table.insert(items, item(it.t, it.b, it.p)) end
    return { gold = gold, hp = not ch.hpBonus and C.hpBonus(ch.bg, ch.picks) or nil, items = items }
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
            -- A mount ("Heavy Destrier ... 8 HP ... +2 slots") carries; it is no item in a slot.
            local carries = row.t:match("%+(%d+) slots")
            table.insert(items, item(row.item .. (carries and (" (+" .. carries .. " slots)") or ""), false, petty))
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

-- ---- slots, mounts and the full inventory ------------------------------------------

--- The slots an item adds as a mount or a vehicle ("Horse (+4 slots)"),
-- else 0. A donkey "only +2 slots if pulling" a wagon or cart that is
-- carried too gives the smaller number.
function C.carries(it, ch)
    local n = tonumber(it.t:match("%+(%d+) slots") or 0)
    local less = it.t:match("only %+(%d+) slots if pulling")
    if less and ch then
        for _, o in ipairs(ch.items) do
            if o ~= it and not C.animal(o) and C.carries(o) > 0 then return tonumber(less) end
        end
    end
    return n
end

--- Whether an item that carries is an animal, which eats (a cart does not).
function C.animal(it)
    if C.carries(it) == 0 then return false end
    local l = (it.t:match("^(.-)%s*%(") or it.t):lower()
    return not (l:find("cart", 1, true) or l:find("wagon", 1, true) or l:find("carriage", 1, true)
        or l:find("boat", 1, true) or l:find("sled", 1, true))
end

-- Whether item it fills slots of its own: not petty, and not a mount or a
-- vehicle (unless bulky: a cart is pulled by hand).
local function takesSlots(it)
    return not it.p and (C.carries(it) == 0 or it.b)
end

--- The ten slots, in order: { kind = "item", i = index } (a bulky item
-- takes two, the second with second = true), { kind = "fatigue" } or
-- { kind = "empty" }. Also returns the slots used (Fatigue and the items the
-- character carries, which can pass ten), the indexes of the items loaded
-- on mounts and vehicles, and the slots those have and use.
-- An item goes on a mount when it would fill the character's last slot and
-- the mount has room: Fatigue is always the character's own.
function C.slots(ch)
    local extra = 0
    for _, it in ipairs(ch.items) do
        if not it.p then extra = extra + C.carries(it, ch) end
    end
    local own, loaded, onMount = {}, {}, 0
    local used = ch.fatigue
    for i, it in ipairs(ch.items) do
        if takesSlots(it) then
            local n = it.b and 2 or 1
            if extra > 0 and used + n >= C.SLOTS and onMount + n <= extra then
                table.insert(loaded, i)
                onMount = onMount + n
            else
                table.insert(own, { kind = "item", i = i })
                if it.b then table.insert(own, { kind = "item", i = i, second = true }) end
                used = used + n
            end
        end
    end
    local out = own
    for _ = 1, ch.fatigue do table.insert(out, { kind = "fatigue" }) end
    -- Fatigue shows in the last slots even when items overflow.
    while #out > C.SLOTS do
        local k = #out - ch.fatigue
        if k < 1 or out[k].kind ~= "item" then break end
        table.remove(out, k)
    end
    while #out < C.SLOTS do table.insert(out, { kind = "empty" }) end
    while #out > C.SLOTS do table.remove(out) end
    return out, used, loaded, extra, onMount
end

--- Whether every one of the ten slots is filled (Character Creation: "Anyone
-- carrying a full inventory (i.e. filling all 10 slots) is reduced to 0 HP").
function C.full(ch)
    return select(2, C.slots(ch)) >= C.SLOTS
end

--- A full inventory takes HP to 0. Returns whether it did now.
function C.checkLoad(ch)
    if C.full(ch) and ch.hp > 0 then
        ch.hp = 0
        return true
    end
    return false
end

--- Whether an item of n slots (1, or 2 bulky) fits: on the character's
-- own slots up to the tenth, else on a mount. A character cannot fill more
-- than ten slots.
function C.fits(ch, n)
    local _, used, _, extra, onMount = C.slots(ch)
    return used + n <= C.SLOTS or onMount + n <= extra
end

--- Adds an item ({ t, b, p }) if it fits. Returns true, and whether it
-- filled the tenth slot (HP to 0); or nil and why not.
function C.addItem(ch, it)
    if not it.p and (C.carries(it) == 0 or it.b) and not C.fits(ch, it.b and 2 or 1) then
        return nil, "No room: " .. ch.name .. "'s ten slots are full."
    end
    table.insert(ch.items, it)
    return true, C.checkLoad(ch)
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

--- A short rest: HP back to the maximum, unless deprived (or ten slots are
-- full). Walloped asks for a few hours: Make Camp or a room at an inn.
function C.rest(ch)
    if not ch.deprived and C.alive(ch) then ch.hp = ch.maxhp end
    C.checkLoad(ch)
end

--- Whether a character is alive (STR above 0, not killed).
function C.alive(ch)
    return type(ch) == "table" and (ch.str or 0) > 0 and ch.down ~= "dead"
end

--- The day a character's Mischievous Spirit (a bond) can absorb a Fatigue
-- on, if it still can today; else nil. Without a run the day is 0.
function C.spiritDay(ch)
    local has
    for _, it in ipairs(ch.items) do
        if it.t:find("^Mischievous Spirit") then has = true break end
    end
    if not has then return nil end
    local run = require("crossdeck/cairn/journal").run
    local day = run and type(run.time) == "table" and tonumber(run.time.day) or 0
    if ch.spirit == day then return nil end
    return day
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
    -- Bond: a Mischievous Spirit absorbs one Fatigue each day.
    local spirit = C.spiritDay(ch)
    if spirit then
        ch.spirit = spirit
        n = n - 1
        require("crossdeck/cairn/journal").add(ch.name .. "'s Mischievous Spirit absorbs a Fatigue.", "character")
        if n == 0 then return true, nil, true end
    end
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
    local spot = SPOTS[n] and SPOTS[n][rng(6) + 1] or nil
    if spot then table.insert(parts, spot) end
    -- Every Scar taken stays on the sheet, for the story.
    ch.scarred = type(ch.scarred) == "table" and ch.scarred or {}
    table.insert(ch.scarred, { n = n, spot = spot })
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

--- The Scars a character has taken, a line each: "Lasting Scar (Eye)".
function C.scarList(ch)
    local out = {}
    for _, sc in ipairs(type(ch.scarred) == "table" and ch.scarred or {}) do
        local scar = D.scars[sc.n]
        if scar then
            table.insert(out, scar.name .. (sc.spot and (" (" .. sc.spot .. ")") or "") .. ": " .. scar.t)
        end
    end
    return out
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
    local ok, dropped, absorbed = C.addFatigue(ch, 1)
    if absorbed then return ch.name .. "'s Mischievous Spirit absorbs the Fatigue" end
    if not ok then return ch.name .. " has nothing left to drop for it" end
    local s = ch.name .. " takes a Fatigue"
    if dropped then s = s .. " (no slot free: drops " .. dropped .. ")" end
    if ch.hp == 0 and C.full(ch) then s = s .. ", ten slots full: 0 HP" end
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

--- Slots that can still take an item without filling the last of the ten
-- (a mount's room included).
function C.free(ch)
    local _, used, _, extra, onMount = C.slots(ch)
    return math.max(0, C.SLOTS - 1 - used) + math.max(0, extra - onMount)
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
    -- "Each party member (and their mounts) consumes a Ration": Animal Feed
    -- first, the owner's then anyone's, else a ration.
    for _, ch in ipairs(party) do
        for _, it in ipairs(C.alive(ch) and ch.items or {}) do
            if C.animal(it) then
                local name = it.t:match("^(.-)%s*%(") or it.t
                local fed
                for _, food in ipairs({ "Animal Feed", "Ration" }) do
                    for _, who in ipairs({ ch, unpack(party) }) do
                        local k = C.alive(who) and C.find(who, food)
                        if k then
                            C.useOne(who, k)
                            fed = (who == ch and "" or (who.name .. "'s ")) .. (food == "Ration" and "a ration" or "feed")
                            break
                        end
                    end
                    if fed then break end
                end
                table.insert(lines, fed and (ch.name .. "'s " .. name .. " eats " .. fed)
                    or (ch.name .. "'s " .. name .. " goes hungry"))
            end
        end
    end
    -- Rested to full HP, but ten slots filled still means 0 HP.
    for _, ch in ipairs(party) do C.checkLoad(ch) end
    return lines
end

-- ---- the Marketplace and hirelings --------------------------------------------------

-- Services bought, not carried.
local SERVICES = { ["Room & Board (per night)"] = "room", ["Private Room & Board (fits 4)"] = "room",
                   ["Stable & Feed (per night)"] = "stable", ["Medical Healing"] = "healing",
                   ["Carriage Seat"] = "passage", ["Ship's Passage"] = "passage" }

--- What a Marketplace row is: "item", "hireling" or a service ("room",
-- "stable", "healing", "passage").
function C.marketKind(section, row)
    if section.name:find("^Hirelings") then return "hireling" end
    return SERVICES[row.t] or "item"
end

--- The item a Marketplace row sells: "Chainmail (2 Armor, bulky)" is bulky,
-- "Chalk (petty)" petty.
function C.marketItem(row)
    local l = row.t:lower()
    return item(row.t, l:find("bulky", 1, true) ~= nil, l:find("petty", 1, true) ~= nil)
end

--- Character ch buys Marketplace row `row` of `section`. An item has to fit;
-- a room is a night's rest (Fatigue gone, HP back; deprivation of food and
-- sleep met), "fits 4" for the whole party. Returns a line, or nil and why.
function C.buy(ch, section, row, party)
    if ch.gold < row.gp then return nil, ch.name .. " has " .. ch.gold .. " gp: " .. row.t .. " costs " .. row.gp .. "." end
    local kind = C.marketKind(section, row)
    local line
    if kind == "item" then
        local ok, why = C.addItem(ch, C.marketItem(row))
        if not ok then return nil, why end
        line = ch.name .. " buys " .. row.t .. " for " .. row.gp .. " gp."
        if why then line = line .. " Ten slots filled: 0 HP." end
    elseif kind == "room" then
        local who = row.t:find("fits 4", 1, true) and party or { ch }
        local names = {}
        for _, o in ipairs(who) do
            if C.alive(o) then
                o.deprived, o.deprivedDay, o.deprivedWhy, o.panicked = false, nil, nil, nil
                o.fatigue = 0
                o.hp = o.maxhp
                C.checkLoad(o)
                table.insert(names, o.name)
            end
        end
        line = ch.name .. " pays " .. row.gp .. " gp for " .. row.t:gsub(" %(.*%)$", ""):lower() .. ": "
            .. table.concat(names, ", ") .. " eat" .. (#names == 1 and "s" or "") .. " and rest."
    elseif kind == "healing" then
        for _, a in ipairs(C.ATTRS) do ch[a] = math.max(ch[a], ch["max" .. a]) end
        if ch.down == "crit" then ch.down = nil end
        line = ch.name .. " pays " .. row.gp .. " gp for medical healing: STR, DEX and WIL restored"
            .. ", wounds tended."
    else
        line = ch.name .. " pays " .. row.gp .. " gp for " .. (kind == "stable" and "a stable and feed for the night"
            or row.t:lower()) .. "."
    end
    ch.gold = ch.gold - row.gp
    require("crossdeck/cairn/journal").add(line, "character")
    return line
end

--- A hireling (Core Rules: Hirelings): the Marketplace role, 3d6 for each
-- attribute, 1d6 HP, the traits, a name, a ration. Their wage is paid each day.
function C.hire(role, wage, rng)
    rng = rng or C.defaultRng
    local ch = C.generate(rng, true)
    -- Their gear is the Warden's to give; a ration to start with.
    ch.items = { item("Rations (3 uses)") }
    ch.gold = 0
    ch.finished = true
    ch.hire = { role = role, wage = wage }
    return ch
end

--- Each hireling's wage for a new day, paid from the richest other party
-- member who can. Returns a line per hireling.
function C.payWages(party)
    local lines = {}
    for _, h in ipairs(party) do
        if type(h.hire) == "table" and C.alive(h) then
            local wage = tonumber(h.hire.wage) or 0
            local payer
            for _, o in ipairs(party) do
                if o ~= h and not o.hire and C.alive(o) and o.gold >= wage and (not payer or o.gold > payer.gold) then
                    payer = o
                end
            end
            if payer then
                payer.gold = payer.gold - wage
                h.gold = h.gold + wage
                table.insert(lines, payer.name .. " pays " .. h.name .. " (" .. h.hire.role .. ") " .. wage .. " gp")
            else
                h.hire.unpaid = (tonumber(h.hire.unpaid) or 0) + 1
                table.insert(lines, "no one can pay " .. h.name .. " (" .. h.hire.role .. ") today")
            end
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
    local scars = C.scarList(ch)
    if #scars > 0 then
        table.insert(lines, "")
        table.insert(lines, "SCARS")
        for _, l in ipairs(scars) do table.insert(lines, l) end
    end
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
    -- A mount from a background's table, saved before it said what it carries.
    for _, it in ipairs(ch.items) do
        if not it.t:find("slots", 1, true) then
            for _, b in ipairs(D.backgrounds) do
                for _, t in ipairs(b.tables) do
                    for _, row in ipairs(t.rows) do
                        local n = row.item == it.t and row.t:match("%+(%d+) slots")
                        if n then it.t = it.t .. " (+" .. n .. " slots)" end
                    end
                end
            end
        end
    end
    if ch.hire ~= nil and (type(ch.hire) ~= "table" or type(ch.hire.role) ~= "string") then ch.hire = nil end
    if ch.spirit ~= nil and type(ch.spirit) ~= "number" then ch.spirit = nil end
    if ch.down ~= nil and ch.down ~= "crit" and ch.down ~= "dead" then ch.down = nil end
    if ch.panicked ~= nil then ch.panicked = ch.panicked == true or nil end
    if ch.scars ~= nil then
        local ok = {}
        for _, sc in ipairs(type(ch.scars) == "table" and ch.scars or {}) do
            if type(sc) == "table" and C.SCAR_LATER[sc.n] then table.insert(ok, sc) end
        end
        ch.scars = ok
    end
    if ch.scarred ~= nil then
        local ok = {}
        for _, sc in ipairs(type(ch.scarred) == "table" and ch.scarred or {}) do
            if type(sc) == "table" and D.scars[sc.n] then
                if type(sc.spot) ~= "string" then sc.spot = nil end
                table.insert(ok, sc)
            end
        end
        ch.scarred = ok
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
