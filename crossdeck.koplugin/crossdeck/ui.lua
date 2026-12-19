--[[--
A full-screen canvas for CrossDeck's screens, and the pieces they share: the
black header, keys, section labels and the bottom bar.

Screens are laid out in design units. One unit is the screen's width over 480
(or its height over 640, if that is smaller), so a layout reads the same on a
6" Kobo and a 7" Kindle. A screen draws straight onto KOReader's framebuffer,
the way CrossDeck's screens draw onto the e-ink, and marks tap zones as it
goes.
--]]--

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local ImageWidget = require("ui/widget/imagewidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local Screen = Device.screen

local UI = {}

UI.BLACK = Blitbuffer.COLOR_BLACK
UI.WHITE = Blitbuffer.COLOR_WHITE
UI.GREY = Blitbuffer.COLOR_DARK_GRAY

-- Text sizes in design units, smallest first (CrossDeck's six cuts).
UI.TILE, UI.BUTTON, UI.UI, UI.DISPLAY, UI.LARGE, UI.HUGE = 13, 17, 21, 30, 46, 68

UI.MARGIN = 16
UI.HEADER_H = 76
UI.BAR_H = 56

-- The folder the plugin lives in, for its icons.
UI.dir = nil

-- ---- the canvas ------------------------------------------------------------------

local Canvas = InputContainer:extend{
    name = "crossdeck",
    covers_fullscreen = true,
    -- draw(self, ctx) is the screen.
}
UI.Canvas = Canvas

-- Sizes everything to the screen as it is now (again after a rotation).
function Canvas:measure()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.unit = math.min(self.dimen.w / 480, self.dimen.h / 640)
    -- The design canvas: 480 wide or more, 640 tall or more.
    self.W = self.dimen.w / self.unit
    self.H = self.dimen.h / self.unit
    if self.ges_events and self.ges_events.Tap then
        self.ges_events.Tap[1].range = self.dimen
        self.ges_events.Swipe[1].range = self.dimen
    end
end

function Canvas:init()
    self:measure()
    self.hotspots = {}
    if Device:hasKeys() then
        self.key_events.Close = { { Device.input.group.Back } }
    end
    if Device:isTouchDevice() then
        self.ges_events.Tap = { GestureRange:new{ ges = "tap", range = self.dimen } }
        self.ges_events.Swipe = { GestureRange:new{ ges = "swipe", range = self.dimen } }
    end
    if self.onInit then self:onInit() end
end

function Canvas:px(v) return math.floor(v * self.unit + 0.5) end

local font_cache = {}
-- A face whose em is `size` design units.
function Canvas:face(size, regular)
    local px = math.max(6, math.floor(size * self.unit + 0.5))
    -- `regular` is true for the regular cut, or "serif" for the reading face.
    local name = regular == "serif" and "NotoSerif-Regular.ttf"
        or regular and "NotoSans-Regular.ttf" or "NotoSans-Bold.ttf"
    local key = name .. px
    if not font_cache[key] then
        font_cache[key] = Font:getFace(name, px / (Screen:scaleBySize(1000) / 1000))
    end
    return font_cache[key]
end

function Canvas:paintTo(bb, x, y)
    if self.dimen.w ~= Screen:getWidth() or self.dimen.h ~= Screen:getHeight() then self:measure() end
    self.dimen.x, self.dimen.y = x, y
    self.bb = bb
    self.hotspots = {}
    bb:paintRect(x, y, self.dimen.w, self.dimen.h, UI.WHITE)
    self:draw(self)
    self.bb = nil
end

--- Repaint after a change.
function Canvas:refresh(full)
    UIManager:setDirty(self, function() return full and "full" or "ui", self.dimen end)
end

function Canvas:onTap(_, ges)
    local x = (ges.pos.x - self.dimen.x) / self.unit
    local y = (ges.pos.y - self.dimen.y) / self.unit
    -- The last zone drawn is on top.
    for i = #self.hotspots, 1, -1 do
        local h = self.hotspots[i]
        if x >= h.x and x < h.x + h.w and y >= h.y and y < h.y + h.h then
            h.fn()
            return true
        end
    end
    return true
end

function Canvas:onSwipe(_, ges)
    if self.onSwipeDirection then self:onSwipeDirection(ges.direction) end
    return true
end

function Canvas:onClose()
    UIManager:close(self)
    if self.onClosed then self:onClosed() end
    return true
end

-- ---- drawing, in design units ----------------------------------------------------

function Canvas:hot(x, y, w, h, fn)
    table.insert(self.hotspots, { x = x, y = y, w = w, h = h, fn = fn })
end

function Canvas:fill(x, y, w, h, color, r)
    local X, Y = self.dimen.x + self:px(x), self.dimen.y + self:px(y)
    local W, H = self:px(x + w) - self:px(x), self:px(y + h) - self:px(y)
    if r and r > 0 then
        self.bb:paintRoundedRect(X, Y, W, H, color, self:px(r))
    else
        self.bb:paintRect(X, Y, W, H, color)
    end
end

function Canvas:stroke(x, y, w, h, bw, color, r)
    local X, Y = self.dimen.x + self:px(x), self.dimen.y + self:px(y)
    local W, H = self:px(x + w) - self:px(x), self:px(y + h) - self:px(y)
    self.bb:paintBorder(X, Y, W, H, math.max(1, self:px(bw)), color, r and self:px(r) or 0, true)
end

function Canvas:textWidth(str, size, regular)
    local w = TextWidget:new{ text = str, face = self:face(size, regular) }
    local width = w:getSize().w
    w:free()
    return width / self.unit
end

--- The largest of `sizes` at which `str` fits `width`, else the smallest.
function Canvas:fit(str, width, sizes, regular)
    for _, s in ipairs(sizes) do
        if self:textWidth(str, s, regular) <= width then return s end
    end
    return sizes[#sizes]
end

--- One line in a box: centred by default; align = "left" or "right".
function Canvas:text(x, y, w, h, str, size, opts)
    opts = opts or {}
    local tw = TextWidget:new{
        text = str,
        face = self:face(size, opts.regular),
        fgcolor = opts.color or UI.BLACK,
        max_width = self:px(w),
        truncate_with_ellipsis = true,
        padding = 0,
    }
    local sz = tw:getSize()
    local X = self:px(x)
    if opts.align == "left" then
        X = X + 0
    elseif opts.align == "right" then
        X = self:px(x + w) - sz.w
    else
        X = X + math.floor((self:px(w) - sz.w) / 2)
    end
    local Y = self:px(y) + math.floor((self:px(h) - sz.h) / 2)
    tw:paintTo(self.bb, self.dimen.x + X, self.dimen.y + Y)
    tw:free()
end

--- Wrapped text from the top of its box, cut at its height. Returns the
-- height it takes (in design units). Measures only when `measure`.
function Canvas:para(x, y, w, h, str, size, opts)
    opts = opts or {}
    local tb = TextBoxWidget:new{
        text = str,
        face = self:face(size, opts.serif and "serif" or not opts.bold),
        width = self:px(w),
        height = h and self:px(h) or nil,
        height_overflow_show_ellipsis = h and true or nil,
        alignment = opts.align or "left",
        fgcolor = opts.color or UI.BLACK,
        bgcolor = opts.bgcolor or UI.WHITE,
        line_height = opts.line_height or 0.2,
    }
    local th = tb:getSize().h
    if not opts.measure then
        tb:paintTo(self.bb, self.dimen.x + self:px(x), self.dimen.y + self:px(y))
    end
    tb:free()
    return th / self.unit
end

--- An SVG from the plugin's icons folder.
function Canvas:icon(name, x, y, w, h)
    local img = ImageWidget:new{
        file = UI.dir .. "/icons/" .. name .. ".svg",
        width = self:px(w),
        height = self:px(h),
        alpha = true,
    }
    img:paintTo(self.bb, self.dimen.x + self:px(x), self.dimen.y + self:px(y))
    img:free()
end

--- A picture from the plugin's art folder, fitted inside the box and
-- centred; `turned` shows it upside down (a reversed tarot card).
function Canvas:image(name, x, y, w, h, turned)
    local img = ImageWidget:new{
        file = UI.dir .. "/art/" .. name .. ".png",
        width = self:px(w),
        height = self:px(h),
        scale_factor = 0,
        rotation_angle = turned and 180 or 0,
    }
    local sz = img:getSize()
    img:paintTo(self.bb, self.dimen.x + self:px(x) + math.floor((self:px(w) - sz.w) / 2),
        self.dimen.y + self:px(y) + math.floor((self:px(h) - sz.h) / 2))
    img:free()
end

--- A clock: a circle of slices, clockwise from twelve, the filled ones solid
-- black, each slice edge a spoke. Drawn a row of runs at a time, in pixels.
function Canvas:clockFace(cx, cy, radius, slices, filled)
    local bb = self.bb
    local X, Y, R = self.dimen.x + self:px(cx), self.dimen.y + self:px(cy), self:px(radius)
    local rim = math.max(2, self:px(3))
    local spoke = math.max(1.5, self:px(1.5))
    local r2, inner2 = R * R, (R - rim) * (R - rim)
    local tau = 2 * math.pi
    local per = tau / slices
    for y = -R, R do
        local runStart, runInk = -R, 0
        for x = -R, R + 1 do
            local ink = 0 -- 0 nothing, 1 white, 2 black
            if x <= R then
                local d2 = x * x + y * y
                if d2 <= r2 then
                    if d2 >= inner2 then
                        ink = 2
                    else
                        local a = math.atan2(x, -y)
                        if a < 0 then a = a + tau end
                        local slice = math.floor(a / per)
                        local off = a - slice * per
                        local d = math.sqrt(d2)
                        local edge = d * off < spoke or d * (per - off) < spoke
                        -- Spokes show white across the filled slices, black across the empty.
                        if slice < filled then ink = edge and 1 or 2 else ink = edge and 2 or 1 end
                    end
                end
            end
            if ink ~= runInk then
                if runInk > 0 then
                    bb:paintRect(X + runStart, Y + y, x - runStart, 1, runInk == 2 and UI.BLACK or UI.WHITE)
                end
                runInk, runStart = ink, x
            end
        end
    end
end

--- A track: ten boxes, each showing its ticks as the strokes of a box: one,
-- two, three ticks as lines; four as a filled box.
function Canvas:trackBoxes(x, y, w, h, ticks)
    local gap = 4
    local bw = (w - 9 * gap) / 10
    for b = 0, 9 do
        local bx = x + b * (bw + gap)
        local k = ticks - b * 4
        if k >= 4 then
            self:fill(bx, y, bw, h, UI.BLACK, 4)
        else
            self:stroke(bx, y, bw, h, 2, UI.BLACK, 4)
            -- The strokes, in pixels.
            local X, Y = self.dimen.x + self:px(bx), self.dimen.y + self:px(y)
            local W, H = self:px(bx + bw) - self:px(bx), self:px(y + h) - self:px(y)
            local p, t = self:px(4), math.max(2, self:px(3))
            local rows = H - 2 * p
            for i = 0, rows - 1 do
                local dx = math.floor((W - 2 * p - t) * i / rows)
                if k >= 1 then self.bb:paintRect(X + p + dx, Y + p + i, t, 1, UI.BLACK) end -- "\"
                if k >= 2 then self.bb:paintRect(X + W - p - t - dx, Y + p + i, t, 1, UI.BLACK) end -- "/"
            end
            if k >= 3 then self.bb:paintRect(X + p, Y + math.floor(H / 2) - 1, W - 2 * p, t, UI.BLACK) end
        end
    end
end

-- ---- shared pieces ---------------------------------------------------------------

--- The black band with the screen's name. `chip` = { text, fn } puts a
-- paper switch at its right; `right` puts a plain line there instead.
function UI.header(c, title, right, chip)
    c:fill(0, 0, c.W, UI.HEADER_H, UI.BLACK)
    c:text(UI.MARGIN, 8, c.W - 2 * UI.MARGIN, UI.HEADER_H - 16, title, UI.DISPLAY,
        { align = "left", color = UI.WHITE })
    if chip then
        local gw = c:textWidth(chip[1], UI.BUTTON) + 36
        local gx = c.W - UI.MARGIN - gw
        c:fill(gx, 16, gw, 44, UI.WHITE, 10)
        c:text(gx, 16, gw, 44, chip[1], UI.BUTTON)
        c:hot(gx - 8, 6, gw + 16, 64, chip[2])
    elseif right then
        c:text(c.W / 2, 8, c.W / 2 - UI.MARGIN, UI.HEADER_H - 16, right, UI.BUTTON,
            { align = "right", color = UI.WHITE })
    end
end

--- A rounded key: black when `on`. Its label shrinks to fit.
function UI.key(c, x, y, w, h, label, on, fn, sizes)
    c:fill(x, y, w, h, on and UI.BLACK or UI.WHITE, 10)
    c:stroke(x, y, w, h, 2, UI.BLACK, 10)
    local s = c:fit(label, w - 10, sizes or { UI.BUTTON, UI.TILE })
    c:text(x + 4, y, w - 8, h, label, s, { color = on and UI.WHITE or UI.BLACK })
    if fn then c:hot(x, y, w, h, fn) end
end

--- A section label with a rule running to the right edge.
function UI.label(c, y, text)
    local tw = c:textWidth(text, UI.TILE)
    c:text(UI.MARGIN, y, tw + 4, 22, text, UI.TILE, { align = "left" })
    c:fill(UI.MARGIN + tw + 12, y + 10, c.W - 2 * UI.MARGIN - tw - 12, 2, UI.BLACK)
end

--- Back, a quiet key and a loud one, along the bottom.
function UI.bottomBar(c, left, leftFn, right, rightFn, rightOn)
    local y = c.H - UI.BAR_H - 12
    local m = UI.MARGIN
    local bw = 48
    local gap = 10
    local kw = (c.W - 2 * m - bw - 2 * gap) / 2
    -- The back key: a chevron.
    c:fill(m, y, bw, UI.BAR_H, UI.WHITE, 10)
    c:stroke(m, y, bw, UI.BAR_H, 2, UI.BLACK, 10)
    c:text(m, y - 2, bw, UI.BAR_H, "‹", UI.DISPLAY)
    c:hot(m, y, bw, UI.BAR_H, function() c:onClose() end)
    if left then
        UI.key(c, m + bw + gap, y, kw, UI.BAR_H, left, false, leftFn, { UI.UI, UI.BUTTON })
    end
    if right then
        local x = m + bw + 2 * gap + kw
        if rightOn then
            UI.key(c, x, y, kw, UI.BAR_H, right, true, rightFn, { UI.UI, UI.BUTTON })
        else
            -- Not yet: a grey outline, no tap.
            c:stroke(x, y, kw, UI.BAR_H, 2, UI.GREY, 10)
            c:text(x, y, kw, UI.BAR_H, right, UI.UI, { color = UI.GREY })
        end
    end
    return y
end

-- ---- the story tools' look (Prompts, Turns, Map Crawl) ------------------------

UI.TITLE_H = 72

--- "‹ Title", large on paper; tapping it goes back. Returns where the
-- screen starts under it.
function UI.storyTitle(c, title, back)
    local m = UI.MARGIN
    c:text(m - 4, 14, 26, 50, "‹", UI.DISPLAY)
    c:text(m + 22, 12, c.W - 2 * m - 22, 54, title, c:fit(title, c.W - 2 * m - 22, { UI.DISPLAY, UI.UI }),
        { align = "left" })
    c:hot(0, 0, c.W, UI.TITLE_H, back or function() c:onClose() end)
    return UI.TITLE_H + 6
end

--- A small grey label in capitals.
function UI.smallLabel(c, x, y, w, text, align)
    c:text(x, y, w, 20, text, UI.TILE, { align = align or "left" })
end

--- A card with a double edge, as CrossDeck draws its decks.
function UI.storyCard(c, x, y, w, h)
    c:fill(x, y, w, h, UI.WHITE, 12)
    c:stroke(x, y, w, h, 2, UI.BLACK, 12)
    c:stroke(x + 5, y + 5, w - 10, h - 10, 1, UI.BLACK, 9)
end

--- A story button: rounded, black when `solid`.
function UI.storyButton(c, x, y, w, h, label, solid, fn, size)
    c:fill(x, y, w, h, solid and UI.BLACK or UI.WHITE, 10)
    c:stroke(x, y, w, h, 2, UI.BLACK, 10)
    local s = size or c:fit(label, w - 10, { UI.BUTTON, UI.TILE })
    c:text(x + 4, y, w - 8, h, label, s, { color = solid and UI.WHITE or UI.BLACK })
    if fn then c:hot(x, y, w, h, fn) end
end

return UI
