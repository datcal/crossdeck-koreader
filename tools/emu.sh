#!/bin/sh
# Runs KOReader's Linux desktop build in a virtual screen, with this plugin
# installed, for tests/screenshots. Usage:
#   tools/emu.sh start [WIDTH HEIGHT]   (default 1072x1448, a Kobo Clara's screen)
#   tools/emu.sh stop
# CROSSDECK_OPEN=dice (or oracle) opens that tool as KOReader starts.
# DISABLE_TOUCH=1 makes KOReader act as a reader with buttons and no touch
# screen (arrows: the D-pad, Enter: OK, F1: Menu, PageUp/PageDown: the page
# buttons); with CROSSDECK_FEWKEYS=1 the plugin also acts as on a PocketBook
# with few keys, where Left at the edge closes a tool.
# PLUGIN=/path/to/crossdeck.koplugin runs another copy, e.g. one made with
# git archive, to test what is in the repository rather than what is on disk.
# KOREADER points at the unpacked AppImage's usr/lib/koreader (tools/play.sh
# downloads one, and lets it start as the desktop build on any Linux).
set -e
KOREADER=${KOREADER:-$HOME/.local/share/crossdeck-ko/squashfs-root/usr/lib/koreader}
EMU_HOME=${EMU_HOME:-/tmp/kohome}
DISPLAY_NUM=${DISPLAY_NUM:-:99}
REPO=$(cd "$(dirname "$0")/.." && pwd)
case "$1" in
start)
    W=${2:-1072}; H=${3:-1448}
    mkdir -p "$EMU_HOME/.config/koreader/plugins" "$EMU_HOME/books"
    ln -sfn "${PLUGIN:-$REPO/crossdeck.koplugin}" "$EMU_HOME/.config/koreader/plugins/crossdeck.koplugin"
    Xvfb "$DISPLAY_NUM" -screen 0 "${W}x${H}x24" >/tmp/xvfb.log 2>&1 &
    echo $! > /tmp/emu-xvfb.pid
    sleep 1
    cd "$KOREADER"
    CROSSDECK_DESKTOP=1 CROSSDECK_OPEN="$CROSSDECK_OPEN" HOME="$EMU_HOME" KO_MULTIUSER=1 DISPLAY="$DISPLAY_NUM" SDL_VIDEODRIVER=x11 \
        EMULATE_READER_W="$W" EMULATE_READER_H="$H" EMULATE_READER_DPI=300 \
        ./reader.lua "${BOOK:-$EMU_HOME/books}" > /tmp/koreader.log 2>&1 &
    echo $! > /tmp/emu-ko.pid
    sleep 6
    ;;
stop)
    kill "$(cat /tmp/emu-ko.pid)" 2>/dev/null || true
    sleep 1
    kill "$(cat /tmp/emu-xvfb.pid)" 2>/dev/null || true
    ;;
esac
