#!/bin/sh
# Checks that the Lua oracle says exactly what CrossDeck's C++ oracle says.
# Builds CrossDeck's own TabletopOracle/Engines/Core with g++, rolls thousands
# of random readings in Lua, and compares title, body, brief and meta for each.
# Usage: tests/check_oracle.sh /path/to/crossdeck [COUNT]
set -e
CROSSDECK=${1:?path to a crossdeck checkout}
N=${2:-20000}
LUAJIT=${LUAJIT:-luajit}
T="$CROSSDECK/src/apps_local/tabletop"
REPO=$(cd "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d)
cat > "$WORK/ref.cpp" <<'CPP'
#include <cstdio>
#include "TabletopOracle.h"
using namespace tabletop;
int main() {
  int g, k, o, r, p[8];
  char a[512], b[512], c[512], d[512];
  while (scanf("%d %d %d %d %d %d %d %d %d %d %d %d", &g, &k, &o, &r, &p[0], &p[1], &p[2], &p[3], &p[4], &p[5],
               &p[6], &p[7]) == 12) {
    Reading x;
    x.genre = g; x.kind = k; x.odds = o; x.roll = r;
    for (int i = 0; i < 8; i++) x.pick[i] = p[i];
    title(x, a, sizeof a); body(x, b, sizeof b); brief(x, c, sizeof c); meta(x, d, sizeof d);
    printf("%s|%s|%s|%s\n", a, b, c, d);
  }
}
CPP
g++ -std=c++20 -O1 -I"$T" "$WORK/ref.cpp" "$T/TabletopOracle.cpp" "$T/TabletopEngines.cpp" "$T/TabletopCore.cpp" -o "$WORK/ref"
(cd "$REPO" && "$LUAJIT" tests/oracle_dump.lua 7 "$N") > "$WORK/lua.txt"
cut -f1 "$WORK/lua.txt" | "$WORK/ref" > "$WORK/c.txt"
cut -f2 "$WORK/lua.txt" > "$WORK/l.txt"
if cmp -s "$WORK/c.txt" "$WORK/l.txt"; then
    echo "oracle: $N readings, all the same as CrossDeck's"
else
    diff "$WORK/c.txt" "$WORK/l.txt" | head -20
    echo "oracle: differs from CrossDeck's"
    exit 1
fi
