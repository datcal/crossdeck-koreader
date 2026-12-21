--[[--
Cairn's time. In the wilds: the day and its watch (a clock of three), the
season and the day's weather, what happened last, then MAKE CAMP (each eats
a ration and rests, a watch passes) and NEXT WATCH, which rolls the next
event (and the weather, at a new day). In a dungeon: the turn, when to roll
for an event, the last one, NEXT TURN (a turn where the party stands) and
EVENT (noise or haste), both by the dungeon's rules. Which of the two is
the party's: in a dungeon or not (the Map tool's ENTER and LEAVE). While
an encounter waits, time waits too. The CrossDeck menu's RESET starts time over.
An Encounter opens the encounter card (cairn/encounterscreen.lua); while
it waits, tapping the last event shows it again.
--]]--

local T = require("crossdeck/cairn/time")
local UI = require("crossdeck/ui")

local Screen = UI.Canvas:extend{ name = "crossdeck_cairn_time" }

function Screen:changed()
    if self.save then self.save() end
    self:refresh()
end

function Screen:t() return self.state.cairn.time end

-- In a dungeon: the run says, not a switch.
function Screen:inDungeon()
    return require("crossdeck/cairn/dungeon").current(self.state.cairn) ~= nil
end

-- A refusal, shown for a moment.
local function say(why)
    if not why then return end
    local UIManager = require("ui/uimanager")
    UIManager:show(require("ui/widget/infomessage"):new{ text = why, timeout = 3 })
end

-- Runs fn; a new encounter opens its card.
function Screen:withEncounter(fn)
    local before = self.state.cairn.encounter
    fn()
    self:changed()
    local enc = self.state.cairn.encounter
    if enc and enc ~= before then require("crossdeck/cairn/encounterscreen").open(self) end
end

-- The last event's card: an encounter still waiting opens again from it.
function Screen:eventHot(c, x, y, w, h)
    if self.state.cairn.encounter then
        c:hot(x, y, w, h, function() require("crossdeck/cairn/encounterscreen").open(self) end)
    end
end

-- A card with a small heading, a title and a line under it.
local function card(c, x, y, w, h, head, title, body)
    c:fill(x, y, w, h, UI.WHITE, 12)
    c:stroke(x, y, w, h, 2, UI.BLACK, 12)
    c:text(x + 14, y + 8, w - 28, 20, head, UI.TILE, { align = "left", color = UI.GREY, regular = true })
    c:text(x + 14, y + 28, w - 28, 34, title, c:fit(title, w - 28, { UI.DISPLAY, UI.UI }), { align = "left" })
    if body and body ~= "" and h > 80 then
        c:para(x + 14, y + 66, w - 28, h - 74, body, UI.BUTTON)
    end
end

local function wilds(self, c, y, bottom)
    local t = self:t()
    local m, W = UI.MARGIN, c.W
    -- The day, the watch, the clock.
    local r = 46
    c:clockFace(W - m - r - 6, y + r + 4, r, 3, t.watch)
    c:text(m, y, W - 2 * m - 2 * r - 20, 56, "Day " .. t.day, UI.LARGE, { align = "left" })
    c:text(m, y + 56, W - 2 * m - 2 * r - 20, 34, T.WATCHES[t.watch], UI.UI, { align = "left", regular = true })
    y = y + 104
    -- The season.
    local gap = 8
    local kw = (W - 2 * m - 3 * gap) / 4
    for i, name in ipairs(T.SEASON_NAMES) do
        UI.key(c, m + (i - 1) * (kw + gap), y, kw, 44, name:upper(), t.season == i, function()
            t.season = i
            self:changed()
        end)
    end
    y = y + 56
    -- The weather, and the last event.
    local room = bottom - y
    local wh = math.max(92, math.floor(room * 0.42))
    local effect = T.weatherEffect(t.weather)
    card(c, m, y, W - 2 * m - 112, wh, "TODAY'S WEATHER", t.weather or "Not rolled", effect)
    UI.key(c, W - m - 104, y, 104, wh, "ROLL", false, function()
        T.rollWeather(t, require("crossdeck/cairn/oracle").defaultRng)
        self:changed()
    end)
    y = y + wh + 10
    local last = t.last
    local body = last and last.t or
        "Each watch every character takes one wilderness action; then comes an event. A new day brings its weather."
    if self.campNote then body = self.campNote .. " " .. body end
    if self.state.cairn.encounter then body = "Tap to see who came: fight, talk or avoid. " .. body end
    card(c, m, y, W - 2 * m, bottom - y, last and last.m or "EACH WATCH, A WILDERNESS EVENT",
        last and last.name or "Tap NEXT WATCH", body)
    self:eventHot(c, m, y, W - 2 * m, bottom - y)
end

local function dungeon(self, c, y, bottom)
    local t = self:t()
    local m, W = UI.MARGIN, c.W
    c:text(m, y, W - 2 * m - 130, 56, "Turn " .. t.turn, UI.LARGE, { align = "left" })
    UI.key(c, W - m - 120, y + 6, 120, 48, "EVENT", false, function()
        self:withEncounter(function()
            local e, why = require("crossdeck/cairn/dungeon").noise(self.state.cairn)
            if not e then say(why) end
        end)
    end)
    y = y + 68
    local why = "Roll for an event when the party spends more than one turn in a place, moves quickly or carelessly, "
        .. "enters a new area, level or zone, or makes a loud noise."
    local h = c:para(m, y, W - 2 * m, nil, why, UI.BUTTON, { measure = true })
    c:para(m, y, W - 2 * m, h, why, UI.BUTTON)
    y = y + h + 14
    local last = t.last
    local body = last and last.t or "A turn: move about 40ft and take one action."
    if self.state.cairn.encounter then body = "Tap to see who came: fight, talk or avoid. " .. body end
    card(c, m, y, W - 2 * m, bottom - y, last and last.m or "DUNGEON EVENT", last and last.name or "None yet", body)
    self:eventHot(c, m, y, W - 2 * m, bottom - y)
end

function Screen:draw(c)
    -- Read from the run, never written here (a joined Kindle may not change time).
    local inside = self:inDungeon()
    UI.header(c, "TIME", inside and "In a dungeon" or "In the wilds")
    local barY = c.H - UI.BAR_H - 12
    if inside then
        dungeon(self, c, 92, barY - 12)
    else
        wilds(self, c, 92, barY - 12)
    end
    local waiting = self.state.cairn.encounter ~= nil
        or (inside and require("crossdeck/cairn/dungeon").exhausted(self.state.cairn))
    local camp = not inside and not waiting and function()
        self:withEncounter(function()
            local line, why = require("crossdeck/cairn/actions").makeCamp(self.state.cairn)
            self.campNote = line and line:gsub(" Event: [^.]*%.$", "") or why
        end)
    end or nil
    UI.bottomBar(c, not inside and "MAKE CAMP" or nil, camp,
        inside and "NEXT TURN" or "NEXT WATCH", function()
            self.campNote = nil
            self:withEncounter(function()
                local ok, why
                if inside then
                    ok, why = require("crossdeck/cairn/dungeon").wait(self.state.cairn)
                else
                    ok, why = require("crossdeck/cairn/actions").nextWatch(self.state.cairn)
                end
                if not ok then say(why) end
            end)
        end, not waiting)
end

return Screen
