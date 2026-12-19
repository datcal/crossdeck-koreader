--[[--
Prompts: decks of writing or play prompts read from .txt files, dealt one at
a time, in order or shuffled. Ported from CrossDeck's story/PromptsCore.

The file format, kept small enough to write on a phone:

  # A line starting with "#" is a note to yourself, never shown.
  ## A heading         -- starts a section; its name shows over its prompts.
  Any other line is one prompt. Blank lines are skipped, and a leading
  "- ", "* ", "• " or "12. " is dropped, so a list copied from elsewhere works.
--]]--

local bit = require("bit")

local Prompts = {}

Prompts.MAX_PROMPTS = 400
Prompts.MAX_SECTIONS = 40
Prompts.FILE_BYTES = 48 * 1024 -- the most of a file that is read
Prompts.MAX_DECKS = 32

local function trim(s) return (s:gsub("^[ \t\r]+", ""):gsub("[ \t\r]+$", "")) end

-- "- ", "* ", "• " or "12. " / "12) " before a prompt.
local function dropMarker(s)
    if s:match("^[-*] ") then return trim(s:sub(3)) end
    if s:sub(1, 4) == "\226\128\162 " then return trim(s:sub(5)) end
    local d = s:match("^(%d%d?%d?%d?)[.)] ")
    if d then return trim(s:sub(#d + 3)) end
    return s
end

--- Splits a deck's text into { prompts = { text... }, section = { n or 0 },
-- sections = { name... } }.
function Prompts.parse(text)
    local deck = { prompts = {}, section = {}, sections = {} }
    -- A UTF-8 byte-order mark is not part of the first prompt.
    if text:sub(1, 3) == "\239\187\191" then text = text:sub(4) end
    local current = 0
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        if #deck.prompts >= Prompts.MAX_PROMPTS then break end
        local s = trim(line)
        if s:sub(1, 2) == "##" then
            local name = trim(s:sub(3))
            while name:sub(1, 1) == "#" do name = trim(name:sub(2)) end
            if name ~= "" and #deck.sections < Prompts.MAX_SECTIONS then
                table.insert(deck.sections, name)
                current = #deck.sections
            end
        elseif s:sub(1, 1) ~= "#" and s ~= "" then
            s = dropMarker(s)
            if s ~= "" then
                table.insert(deck.prompts, s)
                table.insert(deck.section, current)
            end
        end
    end
    return deck
end

--- The prompt at each dealing position: itself in order, or its place in a
-- shuffle made from the seed (CrossDeck's xorshift, so the same seed deals
-- the same way). Positions and prompts count from 1.
function Prompts.dealOrder(place, count)
    local order = {}
    for i = 1, count do order[i] = i end
    if not place.shuffled then return order end
    local state = bit.tobit(place.seed ~= 0 and place.seed or 1)
    for i = count - 1, 1, -1 do -- CrossDeck's i, counted from 0
        state = bit.bxor(state, bit.lshift(state, 13))
        state = bit.bxor(state, bit.rshift(state, 17))
        state = bit.bxor(state, bit.lshift(state, 5))
        local j = (state % 4294967296) % (i + 1)
        order[i + 1], order[j + 1] = order[j + 1], order[i + 1]
    end
    return order
end

--- A deck's place: pos -1 before the first (the cover), count past the last
-- (the end), else the dealing position counted from 0, as in CrossDeck.
function Prompts.newPlace() return { pos = -1, shuffled = false, seed = 1 } end

--- Every deck's place, by file name, and the deck read last.
function Prompts.new() return { places = {}, order = {}, last = "" } end

function Prompts.valid(p)
    return type(p) == "table" and type(p.places) == "table" and type(p.order) == "table" and type(p.last) == "string"
end

--- The place kept for `name`, made if new (the oldest goes when full).
function Prompts.placeFor(p, name)
    if p.places[name] then return p.places[name] end
    if #p.order >= Prompts.MAX_DECKS then
        p.places[table.remove(p.order, 1)] = nil
    end
    table.insert(p.order, name)
    p.places[name] = Prompts.newPlace()
    return p.places[name]
end

--- "Getting started.txt" reads "Getting started".
function Prompts.shown(file) return (file:gsub("%.[tT][xX][tT]$", "")) end

Prompts.EXAMPLE_NAME = "Getting started.txt"
Prompts.EXAMPLE = [[
# This is a Prompts deck: a plain text file in the prompts folder.
# Each line is one prompt. Lines starting with # are notes like this one,
# and a line starting with ## begins a section. Copy more .txt files into
# this folder, or write them on your computer and put them on the reader.

## Opening
Who are you, and what did you leave behind to be here?
Describe the place where this begins using only three things you can touch.
Someone is waiting for news from you. Who, and what will you tell them?

## The road
A stranger offers help and asks for something small in return. What?
You find a thing that should not be here. What is it, and who lost it?
An old promise catches up with you. Do you keep it?
The weather turns. What do you do to stay warm, and what does it cost?
You overhear your own name. Who is speaking, and what do they say?

## Turning points
Something you trusted fails you. Write how you learn of it.
You are offered the thing you came for, but not in the way you wanted.
A small kindness changes your mind about someone. Who?

## Endings
What do you carry away from this that you did not have before?
Write one sentence you would want someone to read about all of this.
]]

return Prompts
