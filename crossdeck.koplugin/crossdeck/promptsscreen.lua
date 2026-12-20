--[[--
Prompts, as CrossDeck draws it. The list: each deck in the prompts folder
with where you are in it (the one read last marked). A deck: its section and
place, the prompt on a card in the reading face, then Back one, Next,
Shuffle or In order, and Start over. Tap the card or swipe to go on.

The decks are .txt files in a "prompts" folder in KOReader's home folder
(where your books are), or one picked with FOLDER. An empty folder gets an
example deck, so the format explains itself.
--]]--

local Prompts = require("crossdeck/prompts")
local UI = require("crossdeck/ui")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")

local PromptsScreen = UI.Canvas:extend{ name = "crossdeck_prompts", listPage = 0 }

local ROWS = 7

function PromptsScreen:folder()
    local p = self.state.prompts
    if p.folder and lfs.attributes(p.folder, "mode") == "directory" then return p.folder end
    local home = require("apps/filemanager/filemanagerutil").getDefaultDir()
    return home:gsub("/$", "") .. "/prompts"
end

-- The .txt files in the folder, A to Z. An empty or missing folder gets the
-- example deck.
function PromptsScreen:scan()
    local dir = self:folder()
    if lfs.attributes(dir, "mode") ~= "directory" then lfs.mkdir(dir) end
    local function list()
        local files = {}
        if lfs.attributes(dir, "mode") == "directory" then
            for name in lfs.dir(dir) do
                if name:sub(1, 1) ~= "." and name:match("%.[tT][xX][tT]$")
                    and lfs.attributes(dir .. "/" .. name, "mode") == "file" then
                    table.insert(files, name)
                end
            end
        end
        table.sort(files, function(a, b) return a:lower() < b:lower() end)
        return files
    end
    local files = list()
    if #files == 0 then
        local f = io.open(dir .. "/" .. Prompts.EXAMPLE_NAME, "w")
        if f then
            f:write(Prompts.EXAMPLE)
            f:close()
            files = list()
        end
    end
    self.files = files
end

function PromptsScreen:onInit()
    self:scan()
    -- The deck read last opens first; the title goes back to the list.
    local last = self.state.prompts.last
    for _, f in ipairs(self.files) do
        if f == last then self:openDeck(f) end
    end
end

function PromptsScreen:openDeck(name)
    local f = io.open(self:folder() .. "/" .. name, "rb")
    if not f then return false end
    local text = f:read(Prompts.FILE_BYTES) or ""
    f:close()
    self.deck = Prompts.parse(text)
    self.openName = name
    self.focus = nil
    local p = self.state.prompts
    p.last = name
    local place = Prompts.placeFor(p, name)
    if place.pos > #self.deck.prompts then place.pos = #self.deck.prompts end -- the file got shorter
    self.order = Prompts.dealOrder(place, #self.deck.prompts)
    if self.save then self.save() end
    return true
end

function PromptsScreen:closeDeck()
    self.deck, self.openName, self.order, self.focus = nil, nil, nil, nil
    self:refresh()
end

-- Back, Menu or Left from a deck goes to the list, as the title does.
function PromptsScreen:onClose()
    if self.deck then
        self:closeDeck()
        return true
    end
    return UI.Canvas.onClose(self)
end

function PromptsScreen:place() return Prompts.placeFor(self.state.prompts, self.openName) end

function PromptsScreen:changed()
    if self.save then self.save() end
    self:refresh()
end

-- Next or back one. Past the last prompt is the end of the deck; before the
-- first is the cover.
function PromptsScreen:step(delta)
    if not self.deck then return end
    local p = self:place()
    local nextPos = math.max(-1, math.min(#self.deck.prompts, p.pos + delta))
    if nextPos == p.pos then return end
    p.pos = nextPos
    self:changed()
end

function PromptsScreen:toggleShuffle()
    local p = self:place()
    p.shuffled = not p.shuffled
    p.seed = math.random(1, 2147483646)
    p.pos = -1
    self.order = Prompts.dealOrder(p, #self.deck.prompts)
    self:changed()
end

function PromptsScreen:restart()
    local p = self:place()
    if p.shuffled then
        p.seed = math.random(1, 2147483646)
        self.order = Prompts.dealOrder(p, #self.deck.prompts)
    end
    p.pos = -1
    self:changed()
end

function PromptsScreen:chooseFolder()
    local PathChooser = require("ui/widget/pathchooser")
    UIManager:show(PathChooser:new{
        select_directory = true,
        select_file = false,
        path = self:folder(),
        onConfirm = function(path)
            self.state.prompts.folder = path
            self.listPage = 0
            self:scan()
            self:changed()
        end,
    })
end

function PromptsScreen:onSwipeDirection(dir)
    if not self.deck then return end
    if dir == "west" then self:step(1) elseif dir == "east" then self:step(-1) end
end

function PromptsScreen:draw(c)
    if self.deck then return self:drawDeck(c) end
    return self:drawList(c)
end

function PromptsScreen:drawList(c)
    local m, W, H = UI.MARGIN, c.W, c.H
    local p = self.state.prompts
    local y = UI.storyTitle(c, "Prompts")
    local files = self.files
    local pages = math.max(1, math.ceil(#files / ROWS))
    self.listPage = math.min(self.listPage, pages - 1)
    local footY = H - 76
    local rowH = math.min(84, (footY - 8 - y) / ROWS)
    if #files == 0 then
        c:para(m, y + 40, W - 2 * m, 200, "No decks yet. Put .txt files in the prompts folder, one prompt a line.",
            UI.UI)
    end
    for i = 1, ROWS do
        local index = self.listPage * ROWS + i
        local f = files[index]
        if not f then break end
        UI.storyCard(c, m, y, W - 2 * m, rowH - 10)
        local place = p.places[f]
        local sub = (place and place.pos >= 0) and ("Prompt " .. (place.pos + 1)) or "Not started"
        if place and place.shuffled then sub = sub .. "  ·  shuffled" end
        local nameH = (rowH - 10) * 0.5
        c:text(m + 18, y + (rowH - 10) * 0.12, W - 2 * m - 36, nameH, Prompts.shown(f), UI.UI, { align = "left" })
        c:text(m + 18, y + (rowH - 10) * 0.55, W - 2 * m - 36, (rowH - 10) * 0.33, sub, UI.BUTTON,
            { align = "left", regular = true })
        if f == p.last then c:fill(m + 7, y + 14, 4, rowH - 38, UI.BLACK) end -- the one read last
        c:hot(m, y, W - 2 * m, rowH - 10, function()
            if self:openDeck(f) then self:refresh() end
        end)
        if i == 1 then c.defaultFocus = { x = m, y = y } end
        y = y + rowH
    end
    -- The folder, a key to choose another, and paging when there is more than one page.
    c:para(m, footY, W - 2 * m - 236, 52, "Decks are .txt files in " .. self:folder()
        .. ": one prompt a line, ## for a section, # for a note.", UI.TILE)
    UI.storyButton(c, W - m - 120 - (pages > 1 and 112 or 0), footY, 116, 44, "Folder", false,
        function() self:chooseFolder() end)
    if pages > 1 then
        UI.storyButton(c, W - m - 100, footY, 100, 44, (self.listPage + 1) .. " / " .. pages, false, function()
            self.listPage = (self.listPage + 1) % pages
            self:refresh()
        end)
    end
end

function PromptsScreen:drawDeck(c)
    local m, W, H = UI.MARGIN, c.W, c.H
    local deck = self.deck
    local p = self:place()
    local count = #deck.prompts
    local y = UI.storyTitle(c, Prompts.shown(self.openName), function() self:closeDeck() end)

    -- Where you are: the section on the left, the count on the right.
    local where = (p.pos >= 0 and p.pos < count) and ((p.pos + 1) .. " / " .. count) or (count .. " prompts")
    local ww = c:textWidth(where, UI.BUTTON, true)
    c:text(W - m - ww, y - 4, ww, 26, where, UI.BUTTON, { regular = true })
    local shownPrompt = (p.pos >= 0 and p.pos < count) and self.order[p.pos + 1] or nil
    if shownPrompt and deck.section[shownPrompt] > 0 then
        UI.smallLabel(c, m, y, W - 2 * m - ww - 16, deck.sections[deck.section[shownPrompt]]:upper())
    elseif p.shuffled then
        UI.smallLabel(c, m, y, W / 2, "SHUFFLED")
    end
    y = y + 34

    -- The card.
    local buttonsTop = H - 2 * 60 - 18
    local ch = buttonsTop - 16 - y
    UI.storyCard(c, m, y, W - 2 * m, ch)
    c:hot(m, y, W - 2 * m, ch, function() self:step(1) end, true)
    local pad = 34
    local iw, ih = W - 2 * m - 2 * pad, ch - 2 * pad
    if count == 0 then
        c:para(m + pad, y + pad, iw, ih, "This deck has no prompts yet. Each line of its file is one.", UI.UI,
            { align = "center" })
    elseif shownPrompt then
        -- The reading face, stepping down when a long prompt will not fit.
        local text = deck.prompts[shownPrompt]
        local size = 18
        for _, s in ipairs({ 30, 26, 22, 18 }) do
            if c:para(0, 0, iw, nil, text, s, { serif = true, measure = true }) <= ih then
                size = s
                break
            end
        end
        local th = math.min(ih, c:para(0, 0, iw, nil, text, size, { serif = true, measure = true }))
        c:para(m + pad, y + pad + (ih - th) / 2, iw, th, text, size, { serif = true, align = "center" })
    else
        -- The cover, before the first prompt; the end, after the last.
        local finished = p.pos >= count
        c:para(m + pad, y + ch / 2 - 90, iw, 84, finished and "The end" or Prompts.shown(self.openName),
            UI.DISPLAY, { bold = true, align = "center" })
        c:para(m + pad, y + ch / 2 + 6, iw, 80, finished and "Every prompt has been dealt. Start over to deal again."
            or "Tap the card for the first prompt.", UI.UI, { align = "center" })
    end

    -- Back one, next; then shuffle and start over.
    local bw = (W - 2 * m - 12) / 2
    UI.storyButton(c, m, buttonsTop, bw, 56, "Back one", false, function() self:step(-1) end)
    UI.storyButton(c, m + bw + 12, buttonsTop, bw, 56, "Next", true, function() self:step(1) end)
    c.defaultFocus = { x = m + bw + 12, y = buttonsTop }
    UI.storyButton(c, m, buttonsTop + 68, bw, 52, p.shuffled and "In order" or "Shuffle", false,
        function() self:toggleShuffle() end)
    UI.storyButton(c, m + bw + 12, buttonsTop + 68, bw, 52, "Start over", false, function() self:restart() end)
end

return PromptsScreen
