#!/bin/sh
# Screenshots of each tool at several screen sizes, from a seeded state.
# Usage: tools/shots.sh OUTDIR [TOOLS...]   (default tools: dice oracle)
# SEED=cairn seeds the Cairn package's state too (tools: menu, cairn_combat...).
# Without python-xlib for tools/xdo.py, ImageMagick's import takes the shot.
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
        (cd "$REPO" && "$KOREADER/luajit" tests/seed_state.lua /tmp/kohome/.config/koreader/settings/crossdeck.lua $SEED)
        CROSSDECK_OPEN=$tool "$REPO/tools/emu.sh" start "$W" "$H"
        "$REPO/tools/xdo.py" wait 1 shot "$OUT/$tool-$size.png" 2>/dev/null ||
            { sleep 1; import -display :99 -window root "$OUT/$tool-$size.png"; }
        "$REPO/tools/emu.sh" stop
        sleep 1
    done
done
