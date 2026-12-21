--[[--
The encounter card: who came (how many, their HP, STR, DEX, WIL, Armor and
attacks, and the bestiary's notes), their Reaction (2d6; hostile shown in
black), and what the party does: FIGHT (into Combat), TALK, or AVOID (a
PC saves on DEX: away on a success, the fight on a failure). Going back
leaves the encounter waiting; the Region and Time screens show it again.

The rules are in cairn/encounter.lua; this only shows them.
--]]--

local C = require("crossdeck/cairn/character")
local E = require("crossdeck/cairn/encounter")
local UI = require("crossdeck/ui")
local UIManager = require("ui/uimanager")

local Screen = UI.Canvas:extend{ name = "crossdeck_cairn_encounter" }

-- What each Reaction means at the table (the plugin's short wording).
Screen.MEANING = {
    Hostile = "They mean harm. Fight, or get away.",
    Wary = "Careful and distrustful: they keep their distance.",
    Curious = "Interested in the party: they want to know more.",
    Kind = "Friendly: open to talk.",
    Helpful = "Willing to help the party.",
}

function Screen:run() return self.state.cairn end

--- Shows the encounter waiting on the run, over `parent` (a Cairn tool screen).
function Screen.open(parent)
    if not parent.state.cairn.encounter then return end
    local s = Screen:new{ state = parent.state, save = parent.save, parent = parent }
    UIManager:show(s, "full")
    return s
end

function Screen:changed()
    if self.save then self.save() end
end

-- Closes the card; the screen under it repaints.
function Screen:done(note)
    UIManager:close(self)
    if self.parent then
        if note ~= nil then self.parent.note = note end
        self.parent:refresh(true)
    end
end

function Screen:onClosed()
    if self.parent then self.parent:refresh(true) end
end

-- Into the fight: the Combat tool, in place of the screen under the card.
function Screen:toCombat()
    UIManager:close(self)
    local p = self.parent
    if p and p.openTool then
        p.openTool("cairn_combat")
    else
        UIManager:show(require("crossdeck/cairn/combatscreen"):new{ state = self.state, save = self.save }, "full")
    end
end

function Screen:fight()
    E.fight(self:run())
    self:changed()
    self:toCombat()
end

function Screen:talk()
    local line = E.talk(self:run())
    self:changed()
    self:done(line)
end

function Screen:avoid()
    local run = self:run()
    if #run.party == 0 then
        UIManager:show(require("ui/widget/infomessage"):new{ text = "No characters to slip away.", timeout = 2 })
        return
    end
    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    local buttons = {}
    for i, ch in ipairs(run.party) do
        table.insert(buttons, { { text = ch.name .. "  (DEX " .. ch.dex .. ")", enabled = C.alive(ch) and not ch.down,
            callback = function()
                UIManager:close(dialog)
                local ok, line = E.avoid(run, i)
                self:changed()
                local InfoMessage = require("ui/widget/infomessage")
                UIManager:show(InfoMessage:new{ text = line, timeout = 4 })
                if ok then self:done(line) else self:toCombat() end
            end } })
    end
    table.insert(buttons, { { text = "Cancel", callback = function() UIManager:close(dialog) end } })
    dialog = ButtonDialog:new{ title = "Who leads the party away? A DEX save.", buttons = buttons }
    UIManager:show(dialog)
end

-- A stat in a box: its value large, its name small.
local function stat(c, x, y, w, h, value, name)
    c:stroke(x, y, w, h, 2, UI.BLACK, 8)
    c:text(x, y + 4, w, h * 0.58, tostring(value), UI.DISPLAY)
    c:text(x, y + h * 0.6, w, h * 0.34, name, UI.TILE, { regular = true })
end

function Screen:draw(c)
    local enc = self:run().encounter
    UI.header(c, "ENCOUNTER", enc and (enc.inside and "In the dungeon" or "In the wilds") or nil)
    local m, W = UI.MARGIN, c.W
    local cw = W - 2 * m
    local barY = c.H - UI.BAR_H - 12
    if not enc then
        c:text(0, 220, W, 40, "No one is here now", UI.UI)
        UI.bottomBar(c)
        return
    end
    local mon = E.monster(enc)
    local y = 90
    -- WHO
    UI.label(c, y, "WHO")
    y = y + 26
    local title = E.label(enc)
    c:text(m, y, cw, 44, title, c:fit(title, cw, { UI.DISPLAY, UI.UI, UI.BUTTON }), { align = "left" })
    y = y + 44
    c:text(m, y, cw, 22, enc.why and ("Came: " .. enc.why) or "", UI.TILE,
        { align = "left", regular = true, color = UI.GREY })
    y = y + 28
    local gap = 8
    local bw = (cw - 4 * gap) / 5
    local stats = { { mon.hp, "HP" }, { mon.str, "STR" }, { mon.dex, "DEX" }, { mon.wil, "WIL" }, { mon.armor, "ARMOR" } }
    for i, s in ipairs(stats) do stat(c, m + (i - 1) * (bw + gap), y, bw, 64, s[1], s[2]) end
    y = y + 74
    local B = require("crossdeck/cairn/bestiary")
    local attacks = {}
    for _, a in ipairs(mon.attacks) do table.insert(attacks, B.attackText(a)) end
    local atk = "Attacks: " .. (#attacks > 0 and table.concat(attacks, ", ") or "unarmed (d4)")
        .. (mon.detachment and ". A detachment." or "")
    local ah = c:para(m, y, cw, nil, atk, UI.BUTTON, { bold = true, measure = true })
    c:para(m, y, cw, ah, atk, UI.BUTTON, { bold = true })
    y = y + ah + 6

    -- Below: the reaction, then the three choices.
    local keyH = 58
    local keysY = barY - 12 - keyH
    local rH = 104
    local rY = keysY - 12 - rH
    local notes = table.concat(mon.notes or {}, " ")
    local room = rY - 10 - y
    if notes ~= "" and room > 20 then
        local s = UI.BUTTON
        if c:para(m, y, cw, nil, notes, s, { measure = true }) > room then s = UI.TILE end
        c:para(m, y, cw, room, notes, s)
    end

    -- REACTION: hostile in black.
    local hostile = E.isHostile(enc)
    c:fill(m, rY, cw, rH, hostile and UI.BLACK or UI.WHITE, 12)
    c:stroke(m, rY, cw, rH, 2, UI.BLACK, 12)
    local fg = hostile and UI.WHITE or UI.BLACK
    c:text(m + 16, rY + 8, cw - 32, 20, "REACTION  \u{00B7}  " .. (enc.roll or "2d6"):gsub("^Reaction ", ""), UI.TILE,
        { align = "left", regular = true, color = fg })
    c:text(m + 16, rY + 28, cw - 32, 40, enc.reaction:upper(), UI.DISPLAY, { align = "left", color = fg })
    c:text(m + 16, rY + 70, cw - 32, 26, Screen.MEANING[enc.reaction] or "", UI.BUTTON,
        { align = "left", regular = true, color = fg })

    local kw = (cw - 2 * gap) / 3
    UI.key(c, m, keysY, kw, keyH, "FIGHT", hostile, function() self:fight() end, { UI.UI, UI.BUTTON })
    UI.key(c, m + kw + gap, keysY, kw, keyH, "TALK", not hostile, function() self:talk() end, { UI.UI, UI.BUTTON })
    UI.key(c, m + 2 * (kw + gap), keysY, kw, keyH, "AVOID", false, function() self:avoid() end, { UI.UI, UI.BUTTON })
    c.defaultFocus = { x = m, y = keysY }
    UI.bottomBar(c, "STATS", function()
        local TextViewer = require("ui/widget/textviewer")
        UIManager:show(TextViewer:new{ title = mon.name, text = B.statLine(mon) .. "\n\n"
            .. table.concat(mon.notes or {}, "\n\n") .. "\n\nAVOID: a PC of your choice saves on DEX. A success "
            .. "slips the party away; a failure, and the foes are on you: the fight starts." })
    end)
end

return Screen
