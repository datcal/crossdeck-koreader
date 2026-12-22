--[[--
The Cairn package: Cairn second edition's character, oracle, rules,
combat, time, pointcrawl region with its dungeons, and the run's journal,
with the shared Dice. Each run is a game of its own (see cairn/run.lua);
the tools read the one in play as state.cairn.
Cairn second edition by Yochai Gal (cairnrpg.com), CC BY-SA 4.0.
--]]--

local function T() return require("crossdeck/cairn/time") end
local function O() return require("crossdeck/cairn/oracle") end
local function Cb() return require("crossdeck/cairn/combat") end

local function Run() return require("crossdeck/cairn/run") end
local function J() return require("crossdeck/cairn/journal") end

--- The runs, as saved (or, from an older CrossDeck, the one game it kept).
local function load(v, read)
    return Run().loadList(v, read and read("cairn"))
end

--- The run in play is what the Cairn tools read, as state.cairn.
local function attach(s)
    s.cairn = s.cairn_runs.list[s.cairn_runs.active]
    J().attach(s.cairn)
end

local function pc(s)
    local c = s.cairn
    return c.party[c.current]
end

return {
    id = "cairn",
    title = "Cairn",
    about = "Cairn 2e: runs, characters, oracle, combat, encounters, regions, dungeons.",
    tools = { "cairn_character", "cairn_oracle", "cairn_rules", "dice", "cairn_combat", "cairn_time", "cairn_map",
              "cairn_journal" },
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
                local g = Run().region(s.cairn)
                if not g then return "Draw a region" end
                local Dg = require("crossdeck/cairn/dungeon")
                local d = Dg.current(s.cairn)
                if d then return "Room " .. d.at .. ", " .. g.points[s.cairn.inside].name end
                return g.points[g.at].name
            end,
            picture = function(c, s, x, y, size)
                require("crossdeck/cairn/regionscreen").thumbnail(c, Run().region(s.cairn), x, y, size)
            end,
        },
        {
            id = "cairn_journal", title = "Journal", module = "crossdeck/cairn/journalscreen",
            event = "CrossDeckCairnJournal",
            status = function(s) return s.cairn.name end,
            picture = function(c, s, x, y, size)
                c:icon("cairn/journal", x + size * 0.1, y + size * 0.08, size * 0.8, size * 0.8)
            end,
        },
    },
    state = {
        { key = "cairn_runs", load = load, replaces = "cairn" },
    },
    attach = attach,
    -- The menu's RESET: the run in play starts over (other runs stay).
    resetText = "The run in play starts over: its party, readings, days, regions, dungeons, fight and journal go. Other runs and the shared Dice stay.",
    reset = function(s)
        local runs = s.cairn_runs
        local shared = s.cairn.shared
        -- A run joined from another Kindle is the main's to start over.
        if shared and shared.role == "guest" then
            require("crossdeck/cairn/share").notify("This run is the main Kindle's: only the main can start it over.")
            return
        end
        local r = Run().new(s.cairn.name)
        -- A shared run stays shared: the others see it start over.
        r.shared = shared
        runs.list[runs.active] = r
        attach(s)
    end,
    credits = [[
Cairn
Cairn second edition by Yochai Gal (cairnrpg.com, github.com/yochaigal/cairn), CC BY-SA 4.0 (creativecommons.org/licenses/by-sa/4.0). The Cairn package's backgrounds, traits, bonds, omens, tables, bestiary, spellbooks, relics and rules are taken from its text, and 216 more spells from the site's More Spellbooks, lightly reformatted to fit the screen; that adaptation, and the files that hold it, are shared under the same licence. Regions follow its Setting Seeds and Wilderness Exploration, dungeons its Dungeon Seeds and Dungeon Exploration. The plugin's own choices: the weather's toll is taken in watches; every region has a way out on each of its four sides into the region beyond; exploring finds hidden paths, a new place or a way out on the Die of Fate's 4 or more; a region holds up to 16 places; getting lost costs the watch it takes to find the way again; a group's morale is saved once, on its best WIL; a sprung trap deals d6 to STR or DEX; a trap room shows a sign (the plugin's words, by what the trap does) and looks like a room from the Lore table until found, some rooms show a sign that means nothing, an unfound trap may spring when the party does anything there but search, and an unfound hidden way shows as a draft; an encounter's foe fits where it happens (a Monster room's own monster, a dungeon's denizens, the wilds' place), one comes of a big monster (10 HP or more) or a detachment and 1d4 of others, and AVOID is a DEX save by a PC of the player's choice (on a failure the fight starts). Encounters roll Cairn's own Reaction (2d6).]],
}
