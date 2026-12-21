-- CrossDeck's own nine tools, as they always were.
return {
    id = "standalone",
    title = "Standalone",
    about = "CrossDeck's nine tools, for any game.",
    tools = { "cards", "tarot", "dice", "oracle", "hp", "clocks", "prompts", "turns", "map" },
    -- The menu's RESET: the nine tools start afresh.
    resetText = "Cards and tarot are shuffled back, dice, oracle log, hit points, clocks, turns and the map start over. Your prompt decks stay.",
    reset = function(s) require("crossdeck/store").resetCore(s) end,
}
