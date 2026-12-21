--[[--
Cairn's rules, a section at a time: a key per section; each opens in
KOReader's text viewer, to read and page through.
--]]--

local UI = require("crossdeck/ui")
local UIManager = require("ui/uimanager")

local Screen = UI.Canvas:extend{ name = "crossdeck_cairn_rules" }

function Screen:open(section)
    local TextViewer = require("ui/widget/textviewer")
    UIManager:show(TextViewer:new{ title = section.title, text = section.text })
end

function Screen:draw(c)
    local rules = require("crossdeck/cairn/rules")
    local m, W = UI.MARGIN, c.W
    UI.header(c, "RULES", "CAIRN 2E")
    local barY = c.H - UI.BAR_H - 12
    local top = 92
    local gap = 8
    local cols = W >= 640 and 2 or 1
    local rows = math.ceil(#rules / cols)
    local kh = math.min(64, (barY - 16 - top - (rows - 1) * gap) / rows)
    local kw = (W - 2 * m - (cols - 1) * gap) / cols
    for i, section in ipairs(rules) do
        local x = m + ((i - 1) % cols) * (kw + gap)
        local y = top + math.floor((i - 1) / cols) * (kh + gap)
        UI.key(c, x, y, kw, kh, section.title:upper(), false, function() self:open(section) end, { UI.BUTTON, UI.TILE })
    end
    UI.bottomBar(c)
end

return Screen
