#!/bin/sh
# Screenshots of each tool at several screen sizes, from a seeded state.
# Usage: tools/shots.sh OUTDIR [TOOLS...]   (default tools: dice oracle)
set -e
OUT=${1:-/tmp/shots}; shift || true
TOOLS=${*:-dice oracle}
REPO=$(cd "$(dirname "$0")/.." && pwd)
KOREADER=${KOREADER:-$HOME/.local/share/crossdeck-ko/squashfs-root/usr/lib/koreader}
mkdir -p "$OUT"
for size in ${SIZES:-600x800 758x1024 1072x1448 1264x1680 1448x1072 1080x2160}; do
    W=${size%x*}; H=${size#*x}
    for tool in $TOOLS; do
        mkdir -p /tmp/kohome/.config/koreader/settings
        (cd "$REPO" && "$KOREADER/luajit" tests/seed_state.lua /tmp/kohome/.config/koreader/settings/crossdeck.lua)
        CROSSDECK_OPEN=$tool "$REPO/tools/emu.sh" start "$W" "$H"
        "$REPO/tools/xdo.py" wait 1 shot "$OUT/$tool-$size.png"
        "$REPO/tools/emu.sh" stop
        sleep 1
    done
done
