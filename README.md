# CrossDeck for KOReader

Tabletop tools for solo roleplaying, from the
[CrossDeck](https://github.com/dreamwa11/crossdeck) e-reader firmware, as a
[KOReader](https://koreader.rocks) plugin: so Kobo, Kindle, PocketBook and other
readers that run KOReader can use them too.

![Dice and Oracle on a 1072x1448 screen](docs/screenshots.png)

**Status: early, and not yet tried on a real e-reader.** It is tested in
KOReader's own desktop build (2026.07.1) at several screen sizes; if you try it
on a device, an issue saying how it went helps a lot.

## The tools

- **Dice**: tap a die kind to add it (d4, d6, d8, d10, d12, d20, d100, up to
  twelve), ROLL rolls them all. Tap a die in the tray to take it away. The last
  six totals stay underneath.
- **Oracle**: ask a yes/no question at five odds (10% to 90%), or roll on a
  table: spark, detail, twist, person, place, clue, danger, chance, fight. The
  switch at the top changes the tables: Ironsworn (fantasy), Starforged
  (sci-fi), CrossDeck's small-town mystery tables, the One Page Solo Engine,
  or Recluse. LOG keeps the last fifty readings in full; AGAIN rolls the last
  one again.

The rules and tables are CrossDeck's, word for word (`tests/check_oracle.sh`
checks the oracle against CrossDeck's own code). Still to come, one at a time:
Cards, Tarot, Hit Points, Clocks, Prompts, Turns and Map Crawl.

## Install

1. Download this repository (Code > Download ZIP) and unzip it.
2. Copy the `crossdeck.koplugin` folder into KOReader's `plugins` folder on the
   reader:
   - Kobo: `.adds/koreader/plugins/`
   - Kindle: `koreader/plugins/`
   - PocketBook: `applications/koreader/plugins/`
   - Android: `koreader/plugins/` on the device's storage
3. Restart KOReader.

Then open the top menu, go to the Tools tab (the crossed tools), and find
**CrossDeck** at the end of it (on its second page). Each tool can also be put
on a gesture: Settings (the cog) > Taps and gestures > Gesture manager, pick a
gesture (a corner tap, say), then General, where "CrossDeck: Dice" and
"CrossDeck: Oracle" are listed.

What you roll is kept in `settings/crossdeck.lua` in KOReader's folder, so it
is still there next time.

Readers with buttons and no touch screen (older Kindles) can open the tools
but not yet use them; the back button closes them.

## Credits

Ironsworn's oracle tables by Shawn Tomkin (CC BY 4.0); the One Page Solo Engine
by Karl Hendricks (CC BY-SA 4.0); Recluse by Graven Utterance (CC BY 4.0). Full
credits in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md), and in the plugin
under Tools > CrossDeck > About and credits. The code is MIT.

## Working on it

- `tools/emu.sh start [W H]` runs KOReader's Linux AppImage (unpacked; set
  `KOREADER` to its `usr/lib/koreader`) in a virtual screen with the plugin
  installed; `tools/xdo.py` taps and takes screenshots; `tools/shots.sh`
  photographs each tool at six screen sizes from a busy saved state.
- `tests/check_oracle.sh /path/to/crossdeck` compares the oracle with
  CrossDeck's C++; `luajit tests/dice_test.lua` checks the dice.
- `tools/gen_oracle_tables.py` copies CrossDeck's `OracleTables.h` into
  `oracle_tables.lua`; run it again when CrossDeck's tables change.
