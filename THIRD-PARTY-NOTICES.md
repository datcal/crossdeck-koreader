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
