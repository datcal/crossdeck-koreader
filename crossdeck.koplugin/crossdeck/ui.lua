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
        -- Back closes; readers without a Back key (PocketBook's few-key ones)
        -- close with Menu, as KOReader's own screens do, or Left at the edge.
        local close = { "Menu" }
        for _, k in ipairs(Device.input.group.Back) do table.insert(close, k) end
        self.key_events.Close = { { close } }
        self.key_events.FocusMove = { { { "Up", "Down", "Left", "Right" } } }
        self.key_events.FocusPress = { { "Press" } }
        self.key_events.PageFwd = { { Device.input.group.PgFwd } }
        self.key_events.PageBack = { { Device.input.group.PgBack } }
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
    self.defaultFocus = nil
    bb:paintRect(x, y, self.dimen.w, self.dimen.h, UI.WHITE)
    self:draw(self)
    self:drawFocus()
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

-- ---- buttons: a focus ring moved with the D-pad, pressed with OK --------------

-- Readers without a touch screen show the ring from the start; others once
-- an arrow key is used.
local function showsFocus(self)
    return not Device:isTouchDevice() or self.keysUsed
end

local function fewKeys()
    return Device:hasFewKeys() or os.getenv("CROSSDECK_FEWKEYS") == "1"
end

local function centre(h) return h.x + h.w / 2, h.y + h.h / 2 end

-- Finds the focused key among this paint's keys: the same box if it is still
-- there, else the nearest one, else the screen's main key, else the first.
function Canvas:currentFocus()
    local spots = {}
    for _, h in ipairs(self.hotspots) do
        if not h.nofocus then table.insert(spots, h) end
    end
    if #spots == 0 then return nil, spots end
    local f = self.focus
    if f then
        local best, bestD
        for _, h in ipairs(spots) do
            if h.x == f.x and h.y == f.y and h.w == f.w and h.h == f.h then return h, spots end
            local hx, hy = centre(h)
            local fx, fy = centre(f)
            local d = (hx - fx) ^ 2 + (hy - fy) ^ 2
            if not bestD or d < bestD then best, bestD = h, d end
        end
        return best, spots
    end
    if self.defaultFocus then
        for _, h in ipairs(spots) do
            if h.x == self.defaultFocus.x and h.y == self.defaultFocus.y then return h, spots end
        end
    end
    return spots[1], spots
end

function Canvas:drawFocus()
    if not showsFocus(self) then return end
    local h = self:currentFocus()
    if not h then return end
    self.focus = { x = h.x, y = h.y, w = h.w, h = h.h }
    -- A black ring with white inside it, so it shows on paper and on black.
    self:stroke(h.x - 7, h.y - 7, h.w + 14, h.h + 14, 4, UI.BLACK, 14)
    self:stroke(h.x - 3, h.y - 3, h.w + 6, h.h + 6, 2, UI.WHITE, 12)
end

-- The nearest key in that direction: ahead of this one, with a sideways
-- step counting three times as far, so a row is followed before a jump.
function Canvas:neighbour(from, spots, dir)
    local fx, fy = centre(from)
    local best, bestScore
    for _, h in ipairs(spots) do
        if h ~= from then
            local hx, hy = centre(h)
            local ahead, side
            if dir == "Up" then
                ahead, side = from.y - (h.y + h.h), 0
                if h.x + h.w <= from.x or h.x >= from.x + from.w then side = math.abs(hx - fx) end
            elseif dir == "Down" then
                ahead, side = h.y - (from.y + from.h), 0
                if h.x + h.w <= from.x or h.x >= from.x + from.w then side = math.abs(hx - fx) end
            elseif dir == "Left" then
                ahead, side = from.x - (h.x + h.w), 0
                if h.y + h.h <= from.y or h.y >= from.y + from.h then side = math.abs(hy - fy) end
            else
                ahead, side = h.x - (from.x + from.w), 0
                if h.y + h.h <= from.y or h.y >= from.y + from.h then side = math.abs(hy - fy) end
            end
            if ahead > -4 then
                local score = math.max(ahead, 0) + 3 * side
                if not bestScore or score < bestScore then best, bestScore = h, score end
            end
        end
    end
    return best
end

function Canvas:onFocusMove(_, key)
    local dir = key and key.key
    local first = not showsFocus(self)
    self.keysUsed = true
    local cur, spots = self:currentFocus()
    if not cur then
        if dir == "Left" and fewKeys() then return self:onClose() end
        return true
    end
    if first then
        -- The first arrow only shows where the ring is.
        self.focus = { x = cur.x, y = cur.y, w = cur.w, h = cur.h }
        self:refresh()
        return true
    end
    local nextKey = self:neighbour(cur, spots, dir)
    if not nextKey then
        -- At the left edge, Left goes back on readers with few keys.
        if dir == "Left" and fewKeys() then return self:onClose() end
        return true
    end
    self.focus = { x = nextKey.x, y = nextKey.y, w = nextKey.w, h = nextKey.h }
    self:refresh()
    return true
end

function Canvas:onFocusPress()
    self.keysUsed = true
    local cur = self:currentFocus()
    if cur then cur.fn() end
    return true
end

-- The page keys turn pages where a screen has them.
function Canvas:onPageFwd()
    if self.onSwipeDirection then self:onSwipeDirection("west") end
    return true
end

function Canvas:onPageBack()
    if self.onSwipeDirection then self:onSwipeDirection("east") end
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

--- A tap zone. `nofocus` keeps it out of the D-pad's path (a zone that
-- repeats a key, or the whole screen behind the keys).
function Canvas:hot(x, y, w, h, fn, nofocus)
    table.insert(self.hotspots, { x = x, y = y, w = w, h = h, fn = fn, nofocus = nofocus })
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

--- A small triangle pointing down: "this opens a list".
function Canvas:triangleDown(x, y, w, h, color)
    local X, Y = self.dimen.x + self:px(x), self.dimen.y + self:px(y)
    local W, H = self:px(w), self:px(h)
    for i = 0, H - 1 do
        local inset = math.floor(W * i / (2 * H))
        self.bb:paintRect(X + inset, Y + i, W - 2 * inset, 1, color)
    end
end

--- A straight line `width` units thick, from (x1, y1) to (x2, y2), stamped
-- in small squares; `dash` = { on, off } in units draws it dashed.
function Canvas:line(x1, y1, x2, y2, width, color, dash)
    local X1, Y1 = self.dimen.x + self:px(x1), self.dimen.y + self:px(y1)
    local X2, Y2 = self.dimen.x + self:px(x2), self.dimen.y + self:px(y2)
    local t = math.max(1, self:px(width))
    local len = math.sqrt((X2 - X1) ^ 2 + (Y2 - Y1) ^ 2)
    local steps = math.max(1, math.floor(len))
    local on, period = dash and self:px(dash[1]), dash and self:px(dash[1] + dash[2])
    for i = 0, steps do
        if not dash or (i % period) < on then
            local x = X1 + (X2 - X1) * i / steps
            local y = Y1 + (Y2 - Y1) * i / steps
            self.bb:paintRect(math.floor(x - t / 2 + 0.5), math.floor(y - t / 2 + 0.5), t, t, color)
        end
    end
end

--- A filled circle, `r` units across from its centre.
function Canvas:disc(cx, cy, r, color)
    local X, Y, R = self.dimen.x + self:px(cx), self.dimen.y + self:px(cy), self:px(r)
    for y = -R, R do
        local w = math.floor(math.sqrt(R * R - y * y) + 0.5)
        self.bb:paintRect(X - w, Y + y, 2 * w + 1, 1, color)
    end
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
    if c.switchTool then
        -- The title opens the list of tools, a small triangle says so.
        local tw = c:textWidth(title, UI.DISPLAY)
        c:triangleDown(UI.MARGIN + tw + 10, UI.HEADER_H / 2 - 3, 14, 8, UI.WHITE)
        c:hot(UI.MARGIN - 8, 8, tw + 40, UI.HEADER_H - 16, function() c:switchTool() end)
    end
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
    if left and leftFn then
        UI.key(c, m + bw + gap, y, kw, UI.BAR_H, left, false, leftFn, { UI.UI, UI.BUTTON })
    elseif left then
        -- Not now: a grey outline, no tap.
        c:stroke(m + bw + gap, y, kw, UI.BAR_H, 2, UI.GREY, 10)
        c:text(m + bw + gap, y, kw, UI.BAR_H, left, c:fit(left, kw - 10, { UI.UI, UI.BUTTON }), { color = UI.GREY })
    end
    if right then
        local x = m + bw + 2 * gap + kw
        if rightOn then
            UI.key(c, x, y, kw, UI.BAR_H, right, true, rightFn, { UI.UI, UI.BUTTON })
            c.defaultFocus = { x = x, y = y }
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
    local room = c.W - 2 * m - 22 - (c.switchTool and 30 or 0)
    local size = c:fit(title, room, { UI.DISPLAY, UI.UI })
    c:text(m - 4, 14, 26, 50, "‹", UI.DISPLAY)
    c:text(m + 22, 12, room, 54, title, size, { align = "left" })
    -- The chevron goes back; the title, with its triangle, opens the list of tools.
    c:hot(m - 10, 8, 36, UI.TITLE_H - 14, back or function() c:onClose() end)
    if c.switchTool then
        local tw = math.min(c:textWidth(title, size), room)
        c:triangleDown(m + 22 + tw + 10, 34, 14, 8, UI.BLACK)
        c:hot(m + 30, 8, tw + 30, UI.TITLE_H - 14, function() c:switchTool() end)
    end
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
