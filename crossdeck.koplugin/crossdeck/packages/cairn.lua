--[[--
The Cairn package: Cairn second edition's character, oracle, rules,
combat, time and pointcrawl region, with the shared Dice.
Cairn second edition by Yochai Gal (cairnrpg.com), CC BY-SA 4.0.
--]]--

local function C() return require("crossdeck/cairn/character") end
local function T() return require("crossdeck/cairn/time") end
local function R() return require("crossdeck/cairn/region") end
local function O() return require("crossdeck/cairn/oracle") end
local function Cb() return require("crossdeck/cairn/combat") end

--- The saved Cairn state, each part checked on its own.
local function load(v)
    if type(v) ~= "table" then v = {} end
    if type(v.party) ~= "table" then v.party = {} end
    local party = {}
    for _, ch in ipairs(v.party) do
        if C().valid(ch) and #party < C().PARTY then table.insert(party, ch) end
    end
    v.party = party
    if type(v.current) ~= "number" or v.current < 1 or v.current > #party then v.current = #party > 0 and 1 or 0 end
    if not O().valid(v.oracle) then v.oracle = O().new() end
    if not T().valid(v.time) then v.time = T().new() end
    if v.region ~= nil and not R().valid(v.region) then v.region = nil end
    if v.region then R().upgrade(v.region) end
    if not Cb().valid(v.combat) then v.combat = Cb().new() end
    return v
end

local function pc(s)
    local c = s.cairn
    return c.party[c.current]
end

return {
    id = "cairn",
    title = "Cairn",
    about = "Cairn 2e: character, oracle, rules, combat, time, region.",
    tools = { "cairn_character", "cairn_oracle", "cairn_rules", "dice", "cairn_combat", "cairn_time", "cairn_map" },
    own = {
        {
            id = "cairn_character", title = "Character", module = "crossdeck/cairn/characterscreen",
            event = "CrossDeckCairnCharacter",
            status = function(s)
                local ch = pc(s)
                if not ch then return "Roll one up" end
                return ch.name .. ", HP " .. ch.hp .. "/" .. ch.maxhp
            end,
            picture = function(c, s, x, y, size)
                c:icon("cairn/character", x + size * 0.1, y + size * 0.05, size * 0.8, size * 0.8)
            end,
        },
        {
            id = "cairn_oracle", title = "Oracle", module = "crossdeck/cairn/oraclescreen",
            event = "CrossDeckCairnOracle",
            status = function(s)
                local last = s.cairn.oracle.log[#s.cairn.oracle.log]
                return last and O().brief(last) or "Roll the Die of Fate"
            end,
            picture = function(c, s, x, y, size)
                c:icon("crystal_ball", x + size * 0.05, y + size * 0.03, size * 0.9, size * 0.9)
            end,
        },
        {
            id = "cairn_rules", title = "Rules", module = "crossdeck/cairn/rulesscreen",
            event = "CrossDeckCairnRules",
            status = function() return "Player's Guide" end,
            picture = function(c, s, x, y, size)
                c:icon("cairn/rules", x + size * 0.1, y + size * 0.08, size * 0.8, size * 0.8)
            end,
        },
        {
            id = "cairn_combat", title = "Combat", module = "crossdeck/cairn/combatscreen",
            event = "CrossDeckCairnCombat",
            status = function(s)
                local cb = s.cairn.combat
                if #cb.foes == 0 then return "No fight" end
                return (cb.round > 0 and ("Round " .. cb.round .. ", ") or "") .. Cb().standing(cb) .. " foes standing"
            end,
            picture = function(c, s, x, y, size)
                c:icon("menu/turns", x + size * 0.1, y + size * 0.1, size * 0.8, size * 0.8)
            end,
        },
        {
            id = "cairn_time", title = "Time", module = "crossdeck/cairn/timescreen",
            event = "CrossDeckCairnTime",
            status = function(s)
                local t = s.cairn.time
                if t.mode == "dungeon" then return "Dungeon, turn " .. t.turn end
                return T().when(t) .. (t.weather and (", " .. t.weather:lower()) or "")
            end,
            picture = function(c, s, x, y, size)
                -- The day as a clock of three watches, those gone by filled.
                c:clockFace(x + size / 2, y + size / 2, size * 0.42, 3, s.cairn.time.watch)
            end,
        },
        {
            id = "cairn_map", title = "Region", module = "crossdeck/cairn/regionscreen",
            event = "CrossDeckCairnRegion",
            status = function(s)
                local g = s.cairn.region
                if not g then return "Draw a region" end
                return g.points[g.at].name
            end,
            picture = function(c, s, x, y, size)
                require("crossdeck/cairn/regionscreen").thumbnail(c, s.cairn.region, x, y, size)
            end,
        },
    },
    state = {
        { key = "cairn", load = load },
    },
    -- The menu's RESET: every character, reading, day, region and fight goes.
    resetText = "Every character, oracle reading, day, region and fight is gone. Dice are shared with Standalone and stay.",
    reset = function(s) s.cairn = load(nil) end,
    credits = [[
Cairn
Cairn second edition by Yochai Gal (cairnrpg.com, github.com/yochaigal/cairn), CC BY-SA 4.0 (creativecommons.org/licenses/by-sa/4.0). The Cairn package's backgrounds, traits, bonds, omens, tables, spellbooks, relics and rules are taken from its text, lightly reformatted to fit the screen; that adaptation, and the files that hold it, are shared under the same licence. The Region map follows its Setting Seeds and Wilderness Exploration; getting lost costs the watch it takes to find the way again; the weather's toll is taken in watches; exploring finds hidden paths on the Die of Fate's 4 or more; a group's morale is saved once, on its best WIL.]],
}
