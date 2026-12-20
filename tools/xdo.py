#!/usr/bin/env python3
"""Taps and screenshots for tools/emu.sh. Steps, run in order:
  tap X Y        a mouse click (KOReader takes it as a tap)
  key NAME       a key, e.g. Escape
  type TEXT      letters and spaces, typed one by one
  wait SECONDS
  shot FILE.png  the whole virtual screen
e.g. tools/xdo.py tap 500 40 wait 1 shot /tmp/a.png
"""
import subprocess, sys, time, os
from Xlib import X, XK, display
from Xlib.ext import xtest

d = display.Display(os.environ.get("DISPLAY_NUM", ":99"))


def flush():
    # flush() rather than sync(): sync() trips over a RandR error reply that
    # python-xlib cannot parse when SDL changes the screen mode.
    try:
        d.flush()
    except AttributeError:
        pass
args = sys.argv[1:]
i = 0
while i < len(args):
    cmd = args[i]
    if cmd == "tap":
        x, y = int(args[i + 1]), int(args[i + 2]); i += 3
        xtest.fake_input(d, X.MotionNotify, x=x, y=y); flush(); time.sleep(0.05)
        xtest.fake_input(d, X.ButtonPress, 1); flush(); time.sleep(0.08)
        xtest.fake_input(d, X.ButtonRelease, 1); flush(); time.sleep(0.6)
    elif cmd == "key":
        code = d.keysym_to_keycode(XK.string_to_keysym(args[i + 1])); i += 2
        xtest.fake_input(d, X.KeyPress, code); flush(); time.sleep(0.05)
        xtest.fake_input(d, X.KeyRelease, code); flush(); time.sleep(0.6)
    elif cmd == "type":
        for ch in args[i + 1]:
            sym = XK.string_to_keysym("space" if ch == " " else ch)
            code = d.keysym_to_keycode(sym)
            shift = ch.isupper()
            if shift:
                xtest.fake_input(d, X.KeyPress, d.keysym_to_keycode(XK.XK_Shift_L))
            xtest.fake_input(d, X.KeyPress, code); flush(); time.sleep(0.03)
            xtest.fake_input(d, X.KeyRelease, code)
            if shift:
                xtest.fake_input(d, X.KeyRelease, d.keysym_to_keycode(XK.XK_Shift_L))
            flush(); time.sleep(0.08)
        i += 2
    elif cmd == "wait":
        time.sleep(float(args[i + 1])); i += 2
    elif cmd == "shot":
        subprocess.run(["import", "-display", os.environ.get("DISPLAY_NUM", ":99"),
                        "-window", "root", args[i + 1]], check=True); i += 2
    else:
        sys.exit("unknown step " + cmd)
