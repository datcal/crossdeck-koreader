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

**Art** (`crossdeck.koplugin/icons/`):

- Dice (`d4` .. `d100`): plain outlines drawn for CrossDeck.
- Crystal ball (`crystal_ball`): game-icons.net, by Lorc,
  [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/).

As more of CrossDeck's tools are ported, their content comes with its credit:
the tarot is Pamela Colman Smith's 1909 Rider-Waite-Smith drawings (public
domain), and the playing-card suits and joker are by Lorc, Skoll and
Delapouite from game-icons.net (CC BY 3.0).
