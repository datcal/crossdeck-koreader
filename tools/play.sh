#!/bin/sh
# Plays with the plugin on the computer, in a KOReader window: no e-reader
# needed. Usage:
#   tools/play.sh [WIDTH HEIGHT]     (default 758x1024, a Kindle Paperwhite's
#                                     shape at half size; try 1072 1448)
# The first run downloads KOReader's Linux AppImage (about 40 MB) into
# ~/.local/share/crossdeck-ko and unpacks it there. KOReader keeps its own
# settings there too (home/), apart from any other KOReader on this computer;
# CrossDeck's saved state is home/.config/koreader/settings/crossdeck.lua.
# PLAY_HOME=/another/folder keeps another KOReader's settings there: two
# windows, to share a Cairn run between them.
#
# In the window: click = tap, drag = swipe, Esc = back, arrow keys = the
# D-pad, Enter = OK. CROSSDECK_OPEN=menu (or dice, cairn_character...) opens
# the CrossDeck menu or a tool straight away.
set -e
VERSION=${KOREADER_VERSION:-v2026.07.1}
BASE=${CROSSDECK_KO:-$HOME/.local/share/crossdeck-ko}
REPO=$(cd "$(dirname "$0")/.." && pwd)
KO="$BASE/squashfs-root/usr/lib/koreader"
if [ ! -x "$KO/reader.lua" ] && [ ! -f "$KO/reader.lua" ]; then
    mkdir -p "$BASE"
    echo "Downloading KOReader $VERSION (about 40 MB) into $BASE ..."
    curl -fL -o "$BASE/koreader.AppImage" \
        "https://github.com/koreader/koreader/releases/download/$VERSION/koreader-$VERSION-x86_64.AppImage"
    chmod +x "$BASE/koreader.AppImage"
    (cd "$BASE" && ./koreader.AppImage --appimage-extract >/dev/null)
fi
# KOReader takes a computer with /usr/bin/hwdetect (Arch's hwdetect package)
# for a Kobo; in this copy, the desktop build always comes first.
if ! grep -q CROSSDECK_DESKTOP "$KO/frontend/device.lua"; then
    sed -i 's|^local function probeDevice()$|local function probeDevice()\n    if os.getenv("CROSSDECK_DESKTOP") and util.loadSDL3() then return require("device/sdl/device") end|' \
        "$KO/frontend/device.lua"
fi
W=${1:-758}; H=${2:-1024}
HOME_DIR=${PLAY_HOME:-$BASE/home}
mkdir -p "$HOME_DIR/.config/koreader/plugins" "$HOME_DIR/books"
ln -sfn "${PLUGIN:-$REPO/crossdeck.koplugin}" "$HOME_DIR/.config/koreader/plugins/crossdeck.koplugin"
cd "$KO"
exec env CROSSDECK_DESKTOP=1 CROSSDECK_OPEN="${CROSSDECK_OPEN:-menu}" HOME="$HOME_DIR" KO_MULTIUSER=1 SDL_VIDEODRIVER=x11 \
    EMULATE_READER_W="$W" EMULATE_READER_H="$H" EMULATE_READER_DPI=${DPI:-212} \
    ./reader.lua "$HOME_DIR/books"
