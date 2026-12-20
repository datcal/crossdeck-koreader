# CrossDeck for KOReader

Tabletop tools for solo roleplaying, from the
[CrossDeck](https://github.com/dreamwa11/crossdeck) e-reader firmware, as a
[KOReader](https://koreader.rocks) plugin: so Kobo, Kindle, PocketBook and other
readers that run KOReader can use them too.

![All nine tools on a 1072x1448 screen](docs/screenshots.png)

**Status: early, and not yet tried on a real e-reader.** It is tested in
KOReader's own desktop build (2026.07.1) at several screen sizes; if you try it
on a device, an issue saying how it went helps a lot.

## The tools

All nine of CrossDeck's tabletop and story tools:

- **Cards**: a deck of 52 playing cards, or 54 with the jokers. DRAW turns one
  over; the last five draws stay in a strip underneath.
- **Tarot**: all 78 cards, or only the major or minor arcana, drawn one at a
  time or as a past-present-future spread, with reversals on or off. The cards
  are Pamela Colman Smith's 1909 drawings, with each card's name under it.
- **Dice**: tap a die kind to add it (d4, d6, d8, d10, d12, d20, d100, up to
  twelve), ROLL rolls them all. Tap a die in the tray to take it away. The last
  six totals stay underneath.
- **Oracle**: ask a yes/no question at five odds (10% to 90%), or roll on a
  table: spark, detail, twist, person, place, clue, danger, chance, fight. The
  switch at the top changes the tables: Ironsworn (fantasy), Starforged
  (sci-fi), CrossDeck's small-town mystery tables, the One Page Solo Engine,
  or Recluse. LOG keeps the last fifty readings in full; AGAIN rolls the last
  one again.
- **Hit Points**: one, two or three counters with -1, -5, +1 and +5, a
  starting value, and a name you type in (tap the name).
- **Clocks**: up to four clocks of 4, 6 or 8 slices, and Ironsworn progress
  tracks with a rank, MARK and a progress roll.
- **Prompts**: decks of writing or play prompts from .txt files, dealt one at
  a time, in order or shuffled. See below.
- **Turns**: initiative order for a fight or a scene: add people, set their
  initiative (or roll a d20), mark someone out, and pass the turn round by
  round.
- **Map Crawl**: a 7x8 map you light square by square as you explore it, as a
  dungeon or as wilds.

The rules and tables are CrossDeck's, word for word: the tests in `tests/`
build CrossDeck's own C++ and check that the Oracle, Turns, Map Crawl and
Prompts give exactly the same results.

### Prompts decks

A deck is a plain .txt file in a folder called `prompts` in KOReader's home
folder (where your books are; on a Kobo that is the reader's main storage).
The first time you open Prompts it makes the folder and puts an example deck
in it. **Folder** on the Prompts list picks another folder.

```
# A line starting with # is a note to yourself, never shown.
## A heading starts a section; its name shows over its prompts.
Every other line is one prompt. Blank lines are skipped, and a leading
"- ", "* " or "12. " is dropped, so a list copied from elsewhere works.
```

## Install

1. Open the [latest release](https://github.com/dreamwa11/crossdeck-koreader/releases/latest)
   and download the zip under **Assets** (`crossdeck-koreader-v0.1.0.zip` or
   newer). Unzip it: you get one folder, `crossdeck.koplugin`.
2. Connect the reader to your computer and copy that folder into KOReader's
   `plugins` folder:
   - Kobo: `.adds/koreader/plugins/` (`.adds` is hidden; show hidden files to
     see it)
   - Kindle: `koreader/plugins/`
   - PocketBook: `applications/koreader/plugins/`
   - Android: `koreader/plugins/` on the device's storage
3. Eject the reader and restart KOReader.

To update, do the same with the newer release, replacing the old
`crossdeck.koplugin` folder. What you have rolled and drawn is kept elsewhere
(see below), so it survives the update.

You can also take the newest, unreleased version from this page: Code >
Download ZIP, unzip it, and copy the `crossdeck.koplugin` folder from inside.

Then open the top menu, go to the Tools tab (the crossed tools), and pick
**CrossDeck** at the end of it (on its second page). That opens the CrossDeck
menu: nine tiles, one per tool, each showing where you are (cards left, the
last roll, the nearest clock and so on). Tap a tile to open the tool; the back
key in the bottom corner takes you back to the menu, and from the menu back to
your book.

Inside a tool, tap its name at the top (the one with the small triangle) for a
**Go to** list: the CrossDeck menu or any other tool, without going back first.

Each tool, and the menu itself, can also be put on a gesture: Settings (the
cog) > Taps and gestures > Gesture manager, pick a gesture (a corner tap, say),
then General, where "CrossDeck: menu", "CrossDeck: Dice", "CrossDeck: Oracle"
and the rest are listed. A tool opened from a gesture goes straight back to
your book when you close it.

What you roll is kept in `settings/crossdeck.lua` in KOReader's folder, so it
is still there next time.

**Readers with buttons** (PocketBook Basic Lux, older Kindles and others): a
ring shows which key is chosen. The D-pad moves it, OK presses that key, and
the page buttons turn pages where a tool has them (the oracle's log, prompts).
Menu closes a tool (back to the CrossDeck menu if you came from there), and so does Back where there is one; on readers with only
a few buttons, Left also closes it once there is nothing further left. On a
touch screen the ring stays hidden until an arrow key is pressed.

## Credits

Ironsworn's oracle tables by Shawn Tomkin (CC BY 4.0); the One Page Solo Engine
by Karl Hendricks (CC BY-SA 4.0); Recluse by Graven Utterance (CC BY 4.0); the
tarot by Pamela Colman Smith (public domain); suits and the joker from
game-icons.net (CC BY 3.0); Map Crawl's marks and the menu's icons from Lucide (ISC). Full credits in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md), and in the plugin
under ABOUT on the CrossDeck menu. The code is MIT.

## Working on it

- `tools/emu.sh start [W H]` runs KOReader's Linux AppImage (unpacked; set
  `KOREADER` to its `usr/lib/koreader`) in a virtual screen with the plugin
  installed; `tools/xdo.py` taps and takes screenshots; `tools/shots.sh`
  photographs each tool at six screen sizes from a busy saved state.
- `tests/check_oracle.sh /path/to/crossdeck` and `tests/check_story.sh
  /path/to/crossdeck` compare the Oracle, Turns, Map Crawl and Prompts with
  CrossDeck's C++; `luajit tests/dice_test.lua` and `luajit
  tests/tools_test.lua` check the rest.
- `tools/gen_oracle_tables.py` copies CrossDeck's `OracleTables.h` into
  `oracle_tables.lua`, and `tools/gen_art.py` makes the card art from
  CrossDeck's; run them again when CrossDeck's change.
