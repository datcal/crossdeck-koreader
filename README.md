# CrossDeck for KOReader

Tabletop tools for solo roleplaying, from the
[CrossDeck](https://github.com/dreamwa11/crossdeck) e-reader firmware, as a
[KOReader](https://koreader.rocks) plugin: so Kobo, Kindle, PocketBook and other
readers that run KOReader can use them too. A **Cairn** package adds tools
for [Cairn second edition](https://cairnrpg.com): saved runs with a journal,
character sheets (rolled or made your own) with spells, the Warden's
oracles, combat, time, and pointcrawl regions that grow, with dungeons to
go into.

![All nine tools on a 1072x1448 screen](docs/screenshots.png)

**Status: early.** It is tested in KOReader's own desktop build (2026.07.1) at
several screen sizes, and has been tried on a Kindle; if you try it on another
device, an issue saying how it went helps a lot.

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

### Packages: Standalone and Cairn

The switch in the middle of the CrossDeck menu's header picks a **package**:
which tools the menu shows. **Standalone** is the nine tools above, as
always. **Cairn** is for [Cairn second edition](https://cairnrpg.com) by
Yochai Gal (CC BY-SA 4.0), with the 316 spells of its Warden's Guide and
the site's More Spellbooks:

![The Cairn package on a 1072x1448 screen: the menu, Character, Journal, Oracle, Combat, Time, Region and a dungeon](docs/cairn.png)

Cairn games are kept as **runs**: each run has its own party, regions and
dungeons, time, fight, oracle readings and journal, so you can stop one
and play another. The Journal's RUNS switch starts, picks, renames and
deletes them.

- **Character**: rolls a character up the Cairn way, or **makes your own**:
  a screen with each step of Character Creation (background, name, STR,
  DEX and WIL with a swap, HP, the background's two tables, traits, bond,
  omen, spellbooks), each rolled to start with and changed by a tap. The
  background's tables give their gear with its dice, Armor and bulk, and
  any extra HP or gold; the bond gives its keepsake (and gold); only the
  party's youngest holds the omen. The
  sheet keeps it: tap STR, DEX or WIL to save (d20, equal or under), HP to
  rest; - and + change them, the "of" line their maximum (and whether the
  character is deprived). The ten inventory slots hold items (bulky ones
  take two) and Fatigue; tap one to change it or use one of its uses
  ("Rations (3 uses)": the last use drops it). Petty items take no slot:
  the line under the slots lists them, tap it to use, cast or drop one.
  Fatigue with no free slot drops the last item carried, and ten full
  slots take HP to 0 (from creation on too: a few backgrounds start that
  way until something is left behind); no one carries more than ten.
  Mounts and carts ("Horse (+4 slots)", the Outrider's horse) take no slot
  and carry more: what would fill the last slot goes on them, shown on a
  line under the slots; they eat at camp (Animal Feed, else a ration).
  Tap the gold for the **Marketplace** (Cairn's prices: armor, weapons,
  transport, rations, gear; a room at an inn is a night's rest) or to
  hire a **hireling** (3d6, 1d6 HP, paid each new day by the richest of
  the party). Tap a spellbook to read or
  cast it (a Fatigue; a WIL save in danger); an empty slot takes a random
  spellbook. The sheet says when a character is deprived (and why: no
  sleep, hunger), panicked or dying; the HP maximum's dialog calms panic
  (a WIL save), tends the dying and rolls a Scar's recovery. HP's minus
  key takes damage as an attack does (with or without Armor): past 0 to
  STR and its save, a Scar at exactly 0; "Only -1" just lowers HP. The
  Scars a character has taken are counted on the sheet and listed in its
  STORY. Up to four characters; the header's switch goes from one to
  the next.
- **Oracle**: the Die of Fate (4+ favours the PCs) and Reactions, then every
  table of the Warden's Guide by category: events, weather, NPCs, monsters
  (the bestiary, or one made with Creating Monsters), dungeons, forests,
  regions, factions and treasure (relics, spellbooks from the Warden's Guide's d100 or More Spellbooks' d666). Only Cairn's own
  text; a log keeps the last readings.
- **Rules**: the Player's Guide's rules, a section at a time.
- **Combat**: the party joins as it is; ADD FOE brings foes from the
  bestiary (by group) or made up. START has each PC save on DEX to act in
  the first round. Tap a PC to attack (the weapon's die from its item, or
  enhanced d12, impaired d4), tap a foe to have it attack: damage less
  Armor comes off HP, then STR with a STR save against Critical Damage; a
  PC taken to exactly 0 HP gets the Scar for it, its rolls made (or kept
  until they recover); foes check morale on WIL at
  their first casualty and when half are down, a lone foe once at 0 HP.
  When several attackers hit one target in a round (PCs on a foe, or foes
  on a PC) only the highest roll counts: a higher one takes the lower one's
  place (the target as it was before, then the higher roll), a lower one
  does nothing. A PC can **retreat** (a DEX
  save; away, foes no longer reach them), check **panic** when surrounded
  or facing a great fear (a WIL save or 0 HP, attacks impaired), and calm
  down again (a WIL save as the action).
  Detachments are hit impaired and strike enhanced, at everyone; four or
  more Bandits fight as one, with their leader: if the leader dies, the
  others flee. A new encounter after a
  fight is over starts a new fight; the dying stay dying until tended.
- **Encounters**: in Cairn an encounter is not automatically a fight.
  Whenever one happens (an Encounter from the wilderness event of a watch:
  Time's NEXT WATCH, or Region's TRAVEL, EXPLORE, SUPPLY and CAMP; an
  Encounter from a dungeon's Dungeon Events roll: moving, entering,
  searching, resting; MONSTER in a dungeon's Monster room; FIGHT IT after a
  bestiary reading in the Oracle), the **encounter card** shows who came:
  in a Monster room, that room's monster; elsewhere in a dungeon, one of
  its denizens; in the wilds, a monster that fits the place. It shows how
  many (one of a big monster or a detachment, else 1d4), their HP, STR,
  DEX, WIL, Armor and attacks, and their Reaction (2d6: hostile, in black,
  wary, curious, kind or helpful). Then the party chooses: **FIGHT** (the
  foes go into Combat; START there has each PC save on DEX to act first),
  **TALK** (play it out; the journal keeps it), or **AVOID** (a PC you pick
  saves on DEX: on a success the party slips away, on a failure the fight
  starts). Until you choose, ENCOUNTER on the Region screen (or tapping
  Time's last event) shows the card again.
- **Time**: in the wilds, days of three watches with the season's weather
  (from the first day) and an event each watch, two for a night spent on
  anything but MAKE CAMP (each eats a ration and rests). A day without
  camp is a Fatigue each and deprived of sleep (the terrain a step harder
  for travel); deprived for more than a day, a Fatigue each day. In a
  dungeon (Time follows the party in and out), turns: NEXT TURN is a turn
  where the party stands, EVENT a roll for noise, both by the dungeon's
  rules. While an encounter waits, time waits.
- **Region**: a pointcrawl drawn the way Cairn's Setting Seeds do (a Heart
  and 3-8 points of interest; roads, trails and wilderness paths through
  Cairn's terrain, some hidden or conditional, each so many watches), with
  the region's name, people and faction under INFO. Every point and known
  path shows from the start; what a point is shows once you have been
  there. Each point takes a note. The Wilderness Actions take a watch each
  and move the Time tool on: TRAVEL (the weather and getting lost can make
  it longer, and a new day on the road brings its own weather; in
  unpleasant or inclement weather the party chooses a Fatigue each or a
  watch more; catastrophic weather stops it), EXPLORE, SUPPLY (forage for
  rations), CAMP, and at a settlement MARKET (a watch, then the
  Marketplace). Every region has a **way out (») on each of its four
  sides** from the start: go to the place next to one and TRAVEL there, and
  the party crosses into the next region that way (drawn the first time,
  with a way back and its own ways out on the other sides), so you can walk
  on in any direction. The region also **grows** as you explore: on the Die
  of Fate's 4 or more, EXPLORE finds the hidden paths from here and a new
  place nearby (up to 16); when the region is full, or you are at its edge,
  it finds another way out.
- **Dungeons**: at a dungeon point, ENTER goes in. The dungeon is built by
  Cairn's Dungeon Seeds (its history, then 6-20 Monster, Lore, Special and
  Trap rooms joined by standard, hidden and conditional ways) and played by
  Dungeon Exploration, a turn at a time: MOVE to a room you can see (a new
  room calls for a Dungeon Events roll), SEARCH for hidden ways and traps,
  REST with a light, LIGHT a torch (3 lightings),
  a lantern (a use of an Oil Can) or a candle helmet, PUT OUT the light
  (it burns until put out or blown out); moving in the dark,
  each saves on WIL or panics (0 HP, impaired, no first round) until a
  light is lit. A conditional way takes a turn to get through the first
  time; a climb needs rope, a narrow gap lets nothing bulky by;
  meet a Monster room's MONSTER on the encounter card, and LEAVE. Every
  dungeon's way out is its entrance, room 1, marked EXIT on the map; LEAVE
  works from any room: the party walks back the way it came, a turn for
  each room, and out (not while an encounter or an Exhaustion waits). A
  dungeon stays as you left it. **Traps are not told**, for solo play
  without a Warden: a trap room looks like any other (an armory, a
  crypt...), with a sign you may notice ("scorch marks streak the walls",
  "tiny holes dot the walls at chest height"), and a draft tells of a
  hidden way. Some rooms show a sign that means nothing, so a sign is a
  reason to suspect, not proof. SEARCH (a turn) tells which; move on, rest,
  wait or leave without searching and an unfound trap springs on a 2-in-6. The card under the map has two
  parts. **What's here**: the room's rolls on Cairn's Dungeon tables, worded
  as a prompt for you to interpret ("A creature, levitating.", and once
  found, "A trap that impales, set off by pulling."). **Event this turn**: the Dungeon Event and
  what it asks of the party; it stays until the next turn. An Encounter
  opens the encounter card; a Loss puts the light out (LIGHT relights it);
  an Exhaustion puts its three choices on the keys: REST A TURN (another
  event roll), A FATIGUE EACH, or A RATION EACH.
- **Journal**: the run's log. Journeys, weather and events, oracle
  readings, fights, saves, spells and dungeon rooms are written in as they
  happen, with the day and watch (or turn); NOTE adds your own.
- And the shared **Dice**.

RESET, at the top right of the menu, starts the shown package's tools
afresh once you confirm it (Standalone keeps your prompt decks; Cairn's
reset starts the run in play over and leaves the other runs and the shared
Dice alone).

### Playing a Cairn run together

Up to four readers on the same Wi-Fi can play one run, each player on their
own. One reader is the **main**: it keeps the run. In Journal, RUNS, "Share
this run with other Kindles" gives a join code such as `42 5813`. On
another reader, Journal, RUNS, "Join a run on another Kindle" with that
code brings the run over (as a run of its own in the list) and opens it;
then Character, NEW makes that player's character.

- A joined reader plays **its own character** with the screens as they are:
  saves, HP, Fatigue, items and their uses (rations...), spells. In
  **Combat** it attacks with its character, and the fight is shared. Its
  **Oracle** readings and **Dice** rolls go in the run's journal too, the
  rolls with the character's name ("Flint rolls 2d6: 6 (1, 5)").
- The main runs the rest, as the Warden does: time and weather, regions and
  dungeons, foes, the party. When a joined reader tries one of those, it
  stays as it was and says so ("Only the main Kindle can change time and
  the watches.").
- Every change goes to the main, and the main sends the run as it is now to
  everyone: each screen repaints when something changes. The journal is one
  journal, in the main's order. If the main changed the same thing a moment
  earlier, the main's stands and the player is told to try again.
- The line under the run's name in the Journal says how it stands
  ("Shared, code 42 5813 · joined: Flint", or "Joined, with the main").
- When a reader sleeps its Wi-Fi goes; a joined reader reconnects on its
  own when the main is back, and what it changed meanwhile goes then
  (unless the main changed the same thing). After the main restarts
  KOReader, share the run again: the code stays the same. Keep the main
  awake while you play.
- "Stop sharing" on the main, or "Stop following the main" on a joined
  reader, ends it; the joined reader keeps the run as a run of its own.

On a Kindle the main opens TCP port 47820 in the firewall while it shares,
and closes it again when it stops. Both readers need the same version of
the plugin.

What each package keeps is saved separately, so switching back and forth
loses nothing. Another game can be added as a package: see
`crossdeck/packages.lua`.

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
   and download the zip under **Assets** (`crossdeck-koreader-v0.7.1.zip` or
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
menu: a tile per tool, each showing where you are (cards left, the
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

## Try it on your computer

No e-reader needed: `tools/play.sh` runs KOReader's Linux desktop build in a
window with the plugin installed (the first run downloads KOReader, about
40 MB, into `~/.local/share/crossdeck-ko`). Click to tap, drag to swipe, Esc
to go back. `tools/play.sh 1072 1448` makes the window a Kobo Clara's size;
`CROSSDECK_OPEN=cairn_character tools/play.sh` opens a tool straight away.

To try a shared run, open two windows, each with its own settings, and
share in one and join from the other (the code works on the same computer):

```
tools/play.sh
PLAY_HOME=~/.local/share/crossdeck-ko/home2 tools/play.sh
```

## Credits

Ironsworn's oracle tables by Shawn Tomkin (CC BY 4.0); the One Page Solo Engine
by Karl Hendricks (CC BY-SA 4.0); Recluse by Graven Utterance (CC BY 4.0); Cairn second edition
by Yochai Gal (CC BY-SA 4.0); the
tarot by Pamela Colman Smith (public domain); suits and the joker from
game-icons.net (CC BY 3.0); Map Crawl's marks and the menu's icons from Lucide (ISC). Full credits in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md), and in the plugin
under ABOUT on the CrossDeck menu. The code is MIT.

## Working on it

A package is a file in `crossdeck.koplugin/crossdeck/packages/`: its title,
the tools its menu shows (shared ones by id, its own with their screens),
what it keeps in the settings and how to reset it. `packages.lua` says how
to add one; `packages/cairn.lua` is a full example.

- `tools/emu.sh start [W H]` runs KOReader's Linux AppImage (unpacked; set
  `KOREADER` to its `usr/lib/koreader`) in a virtual screen with the plugin
  installed; `tools/xdo.py` taps and takes screenshots; `tools/shots.sh`
  photographs each tool at six screen sizes from a busy saved state
  (`SEED=cairn` for the Cairn package's, `SEED="cairn dungeon"` inside a
  dungeon, as in `docs/cairn.png`).
- `tests/check_oracle.sh /path/to/crossdeck` and `tests/check_story.sh
  /path/to/crossdeck` compare the Oracle, Turns, Map Crawl and Prompts with
  CrossDeck's C++; `luajit tests/dice_test.lua` and `luajit
  tests/tools_test.lua` check the rest.
- `luajit tests/share_test.lua` plays a shared run between a main and
  joined readers without the network (`crossdeck/cairn/sync.lua`);
  `tests/link_test.lua` does it over real sockets, with KOReader's own
  LuaJIT and LuaSocket (see its first lines). `crossdeck/cairn/share.lua`
  ties it to KOReader, `crossdeck/net/` is the network.
- `luajit tests/cairn_test.lua` checks the packages and the Cairn tools;
  `tools/gen_cairn.py /path/to/cairn` makes the Cairn package's tables and
  rules from a checkout of github.com/yochaigal/cairn.
- `tools/gen_oracle_tables.py` copies CrossDeck's `OracleTables.h` into
  `oracle_tables.lua`, and `tools/gen_art.py` makes the card art from
  CrossDeck's; run them again when CrossDeck's change.
