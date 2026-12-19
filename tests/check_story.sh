#!/bin/sh
# Checks Turns, Map Crawl and Prompts against CrossDeck's own C++: builds
# CrossDeck's TurnsCore, MapCrawlCore and PromptsCore with g++, runs the same
# random operations through both, and compares every state.
# Usage: tests/check_story.sh /path/to/crossdeck
set -e
CROSSDECK=${1:?path to a crossdeck checkout}
LUAJIT=${LUAJIT:-luajit}
S="$CROSSDECK/src/apps_local/story"
REPO=$(cd "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d)
cd "$REPO"

# Turns. CrossDeck numbers additions in one byte, so after 256 of them two
# equal initiatives can swap; each session stays under that.
cat > "$WORK/turns.cpp" <<'CPP'
#include <cstdio>
#include "TurnsCore.h"
using namespace turns;
int main() {
  Turns t; char op[4]; char name[32]; int a, b;
  while (scanf("%3s", op) == 1) {
    if (op[0] == 'a' && scanf("%31s %d", name, &a) == 2) add(t, name, a);
    if (op[0] == 'r' && scanf("%d", &a) == 1) remove(t, a);
    if (op[0] == 's' && scanf("%d %d", &a, &b) == 2) setInit(t, a, b);
    if (op[0] == 'o' && scanf("%d", &a) == 1) toggleOut(t, a);
    if (op[0] == 'n') next(t);
    if (op[0] == 'p') previous(t);
    if (op[0] == 'R') restart(t);
    printf("%d %d|", t.round, t.current);
    for (int i = 0; i < t.n; ++i) printf("%s:%d:%d ", t.e[i].name, t.e[i].init, t.e[i].out ? 1 : 0);
    printf("\n");
  }
}
CPP
g++ -std=c++20 -O1 -w -I"$S" "$WORK/turns.cpp" "$S/TurnsCore.cpp" -o "$WORK/turns"
for seed in $(seq 1 30); do
    "$LUAJIT" tests/turns_dump.lua "$seed" "$WORK/turns_lua.txt" 1200 > "$WORK/turns_ops.txt"
    "$WORK/turns" < "$WORK/turns_ops.txt" > "$WORK/turns_c.txt"
    cmp -s "$WORK/turns_c.txt" "$WORK/turns_lua.txt" || { echo "turns: differs (seed $seed)"; exit 1; }
done
echo "turns: 30 sessions of 1200 moves, all the same as CrossDeck's"

# Map Crawl.
cat > "$WORK/map.cpp" <<'CPP'
#include <cstdio>
#include "MapCrawlCore.h"
using namespace mapcrawl;
static void dump(const Map& m) {
  printf("%d %d %d|", m.x, m.y, litCount(m));
  for (int y = 0; y < kRows; ++y) for (int x = 0; x < kCols; ++x) printf("%d.%d ", m.cell[y][x], m.detail[y][x]);
  printf("\n");
}
int main() {
  int mode, n, x, y; unsigned long seed;
  while (scanf("%d %lu %d", &mode, &seed, &n) == 3) {
    Map m; start(m, (Mode)mode, (uint32_t)seed); dump(m);
    for (int i = 0; i < n && scanf("%d %d", &x, &y) == 2; ++i) { tapAt(m, x, y); dump(m); }
  }
}
CPP
g++ -std=c++20 -O1 -w -I"$S" "$WORK/map.cpp" "$S/MapCrawlCore.cpp" -o "$WORK/map"
"$LUAJIT" tests/mapcrawl_dump.lua 5 "$WORK/map_lua.txt" > "$WORK/map_taps.txt"
"$WORK/map" < "$WORK/map_taps.txt" > "$WORK/map_c.txt"
cmp -s "$WORK/map_c.txt" "$WORK/map_lua.txt" || { echo "map crawl: differs"; exit 1; }
echo "map crawl: 200 maps of 60 taps, all the same as CrossDeck's"

# Prompts: parsing (with every marker and heading form) and the shuffle.
cat > "$WORK/prompts.cpp" <<'CPP'
#include <cstdio>
#include "PromptsCore.h"
using namespace prompts;
int main(int, char** argv) {
  static char text[kFileBytes + 1];
  FILE* f = fopen(argv[1], "rb"); size_t n = fread(text, 1, kFileBytes, f); text[n] = 0; fclose(f);
  static Deck d; parse(text, d);
  for (int i = 0; i < d.count; ++i)
    printf("%d|%s|%s\n", d.section[i] + 1, d.section[i] >= 0 ? d.sections[d.section[i]] : "", d.prompt[i]);
  for (unsigned seed = 1; seed < 400; seed += 37) {
    Place p; p.shuffled = true; p.seed = seed; static uint16_t o[kMaxPrompts]; dealOrder(p, d.count, o);
    for (int i = 0; i < d.count; ++i) printf("%d ", o[i] + 1);
    printf("\n");
  }
}
CPP
g++ -std=c++20 -O1 -w -I"$S" "$WORK/prompts.cpp" "$S/PromptsCore.cpp" -o "$WORK/prompts"
cat > "$WORK/prompts.lua" <<'LUA'
package.path = "crossdeck.koplugin/?.lua;" .. package.path
local P = require("crossdeck/prompts")
local f = io.open(arg[1], "rb"); local d = P.parse(f:read("*a")); f:close()
for i, s in ipairs(d.prompts) do print(d.section[i] .. "|" .. (d.sections[d.section[i]] or "") .. "|" .. s) end
for seed = 1, 399, 37 do io.write(table.concat(P.dealOrder({ shuffled = true, seed = seed }, #d.prompts), " "), " \n") end
LUA
printf '\357\273\277# note\n\n## Act One\n- first prompt\n* second   \n\342\200\242 third\n12. numbered\n3) paren\n###  ## Deep\nplain line\n#  hidden\n\t  spaced  \t\n## \nafter empty heading\n' > "$WORK/deck.txt"
"$LUAJIT" -e 'package.path="crossdeck.koplugin/?.lua;"..package.path io.write(require("crossdeck/prompts").EXAMPLE)' > "$WORK/example.txt"
for deck in "$WORK/deck.txt" "$WORK/example.txt"; do
    "$WORK/prompts" "$deck" > "$WORK/p_c.txt"
    "$LUAJIT" "$WORK/prompts.lua" "$deck" > "$WORK/p_lua.txt"
    cmp -s "$WORK/p_c.txt" "$WORK/p_lua.txt" || { echo "prompts: differs on $(basename "$deck")"; exit 1; }
done
echo "prompts: parsing and shuffles the same as CrossDeck's"
