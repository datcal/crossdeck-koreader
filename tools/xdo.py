#!/usr/bin/env python3
"""Taps and screenshots for tools/emu.sh. Steps, run in order:
  tap X Y        a mouse click (KOReader takes it as a tap)
  key NAME       a key, e.g. Escape
  wait SECONDS
  shot FILE.png  the whole virtual screen
e.g. tools/xdo.py tap 500 40 wait 1 shot /tmp/a.png
"""
import subprocess, sys, time, os
from Xlib import X, XK, display
from Xlib.ext import xtest

d = display.Display(os.environ.get("DISPLAY_NUM", ":99"))
args = sys.argv[1:]
i = 0
while i < len(args):
    cmd = args[i]
    if cmd == "tap":
        x, y = int(args[i + 1]), int(args[i + 2]); i += 3
        xtest.fake_input(d, X.MotionNotify, x=x, y=y); d.sync(); time.sleep(0.05)
        xtest.fake_input(d, X.ButtonPress, 1); d.sync(); time.sleep(0.08)
        xtest.fake_input(d, X.ButtonRelease, 1); d.sync(); time.sleep(0.6)
    elif cmd == "key":
        code = d.keysym_to_keycode(XK.string_to_keysym(args[i + 1])); i += 2
        xtest.fake_input(d, X.KeyPress, code); d.sync(); time.sleep(0.05)
        xtest.fake_input(d, X.KeyRelease, code); d.sync(); time.sleep(0.6)
    elif cmd == "wait":
        time.sleep(float(args[i + 1])); i += 2
    elif cmd == "shot":
        subprocess.run(["import", "-display", os.environ.get("DISPLAY_NUM", ":99"),
                        "-window", "root", args[i + 1]], check=True); i += 2
    else:
        sys.exit("unknown step " + cmd)
