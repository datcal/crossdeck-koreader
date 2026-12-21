# Third-party content

The plugin's code is MIT (see LICENSE). The tables, procedures and art it
carries come from CrossDeck (github.com/dreamwa11/crossdeck) and keep the
licences they have there.

**Oracle tables** (`crossdeck.koplugin/crossdeck/oracle_tables.lua`) are from
*Ironsworn*, *Ironsworn: Delve* and *Ironsworn: Starforged* by Shawn Tomkin
(ironswornrpg.com), used under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), taken from the
Datasworn JSON (github.com/rsek/datasworn) by CrossDeck's
`tools_local/tabletop/gen_oracle.py` and copied here unchanged by
`tools/gen_oracle_tables.py`. Rows that point at other tables are dropped and
the text is folded to ASCII; the sentences around them are CrossDeck's, and so
are the mystery genre's tables (the `M*` tables).

**The One Page Solo Engine** v1.6 by Karl Hendricks (Inflatable Studios),
https://inflatablestudios.itch.io/one-page-solo-engine, licensed
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Its
procedures and tables are adapted in `crossdeck.koplugin/crossdeck/engines.lua`
(lightly reworded to fit the screen), and that file is shared under the same
licence, CC BY-SA 4.0.

**Recluse** by Graven Utterance,
https://gravenutterance.com/2019/03/24/recluse-solo-engine/, licensed CC BY
4.0. Its dice procedure is implemented in `engines.lua`; when the dice are
equal, the hint for what the question got wrong comes from the One Page Solo
Engine's random event.

**Cairn** second edition by Yochai Gal (cairnrpg.com,
github.com/yochaigal/cairn), licensed
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). The Cairn
package's backgrounds, traits, bonds, omens, scars, reactions, events,
weather, NPC, naming and setting-seed tables, the Warden's Guide's die
tables (dungeons, forests, regions, factions, monsters), the bestiary,
spellbooks, relics and rules are taken from its text, and the 216 spells of
the site's More Spellbooks (cairnrpg.com/resources/more-spellbooks, in the
same repository, also CC BY-SA 4.0) from that page, by `tools/gen_cairn.py`
into `crossdeck.koplugin/crossdeck/cairn/data.lua` and `rules.lua`
(reformatted to plain text to fit the screen); those two files are shared
under the same licence, CC BY-SA 4.0. The code that uses them is MIT. The
Region map follows its Setting Seeds and Wilderness Exploration, dungeons
its Dungeon Seeds and Dungeon Exploration, and Combat its Core Rules. These
choices are the plugin's: weather's toll is taken in watches (Cairn also
allows Fatigue instead); every region has a way out on each of its four sides
into the region beyond; exploring finds hidden paths, and a new place or a
way into the next region, on the Die of Fate's 4 or more; a region holds
up to 16 places; a group of foes saves its morale once, on its best WIL; a
second hit on the same foe in a round deals only what its higher roll
adds; a Bandit detachment's leader has the bestiary's stats with 2 Armor
and a long sword; Fatigue with no slot free drops the last item carried
(never the spellbook being cast); a conditional way takes an extra turn
the first time, a climb needs rope and a narrow gap lets nothing bulky by;
panic in the dark is checked on each move without light, and a light calms
it; a Scar whose roll waits for recovery is rolled when the player says
so; a background row's "+dN HP" is rolled once at creation; a
sprung trap deals d6 to STR or DEX; resting in a dungeon calls for an event
and an encounter cuts it short; the list of what can block a conditional
dungeon way; for an encounter, who comes (a Monster room's monster, picked
once from its group; elsewhere in a dungeon one of the groups of its
Monster rooms; in the wilds a bestiary group that fits the kind of place),
how many (one of a monster with 10 HP or more or a detachment, else 1d4),
and AVOID, a DEX save by a PC the player picks (a success slips away, a
failure starts the fight); the short meanings shown with each Reaction; the
wording of dungeon rooms' table rolls as prompts; a dungeon's one way out
is its entrance, and leaving from deeper in walks back through rooms
already seen, a turn each, without events.
The Cairn menu's character, cairn and journal icons were drawn for the plugin (MIT).

**Art** (`crossdeck.koplugin/icons/` and `crossdeck.koplugin/art/`, made from
CrossDeck's `src/apps_local/tabletop/art/` by `tools/gen_art.py`):

- **Tarot cards** (`art/tarot/`, all 78): Pamela Colman Smith's drawings for
  the Rider-Waite-Smith deck (Rider, 1909), public domain (US: published 1909;
  UK/EU: Smith died 1951). From Steve P.'s restored scans of a 1909 Pam-A deck,
  via github.com/mixvlad/TarotCards, reduced to line art.
- **Playing-card suits, tarot suits and the joker**: game-icons.net, by Lorc,
  Skoll and Delapouite, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/).
- **Crystal ball**: game-icons.net, by Lorc, CC BY 3.0.
- **Card backs** (`back0` .. `back2`): The Pale Motel's three backs (diamonds,
  chevrons, rays).
- **Dice** (`d4` .. `d100`): plain outlines drawn for CrossDeck.
- **Map Crawl's marks** (`icons/map/`) and **the menu's icons** for Hit
  Points, Prompts, Turns and Map Crawl (`icons/menu/`: heart-pulse,
  scroll-text, swords, map): Lucide icons (lucide.dev, from the
  lucide-static package), ISC, Copyright (c) 2026 Lucide Icons and
  Contributors; the full licence is in `icons/map/LICENSE`. Their colour is set
  to black and their stroke made slightly heavier for e-ink.

**Clocks** follow the progress clocks of *Blades in the Dark* (John Harper)
and the progress tracks and progress move of *Ironsworn* (Shawn Tomkin, CC BY
4.0), as CrossDeck does; the rules are restated, nothing is copied.

**Prompts' example deck** and the **Map Crawl** tables are CrossDeck's own.
