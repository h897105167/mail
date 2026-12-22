#!/usr/bin/env python3
"""Photographs the Windows-style look with Windows' own accent, also as the accent changes while
the app runs, and the selection pill on its way between two folders.

Usage: python capture_accent.py OUT_DIR APP_EXE SEED_DB"""
import ctypes
import json
import shutil
import sqlite3
import subprocess
import sys
import time
import winreg
from ctypes import wintypes
from pathlib import Path

from PIL import ImageGrab

import capture_app as c

OUT = Path(sys.argv[1])
EXE = str(Path(sys.argv[2]).resolve())
SEED = Path(sys.argv[3]).resolve()
OUT.mkdir(parents=True, exist_ok=True)
user32 = c.user32

SHADES = r"""
[void][Windows.UI.ViewManagement.UISettings,Windows.UI.ViewManagement,ContentType=WindowsRuntime]
$s = New-Object Windows.UI.ViewManagement.UISettings
foreach ($n in 'AccentLight3','AccentLight2','AccentLight1','Accent','AccentDark1','AccentDark2','AccentDark3','Background','Foreground') {
  $v = $s.GetColorValue([Windows.UI.ViewManagement.UIColorType]::$n); '{0} #{1:x2}{2:x2}{3:x2}' -f $n, $v.R, $v.G, $v.B }
"""


def shades():
    result = subprocess.run(["powershell.exe", "-NoProfile", "-Command", SHADES], capture_output=True, text=True, check=False)
    return dict(line.split() for line in result.stdout.split("\n") if line.count(" ") == 1) or result.stderr[-400:]


class Preference(ctypes.Structure):
    _fields_ = [("start", wintypes.DWORD), ("accent", wintypes.DWORD)]


uxtheme = ctypes.WinDLL("uxtheme")
get_preference = ctypes.WINFUNCTYPE(ctypes.c_long, ctypes.POINTER(Preference), wintypes.BOOL)((120, uxtheme))
set_preference = ctypes.WINFUNCTYPE(ctypes.c_long, ctypes.POINTER(Preference), wintypes.BOOL)((122, uxtheme))


def set_accent(red, green, blue):
    """What Settings does as a color is picked in Personalization > Colors."""
    before = Preference()
    first = get_preference(ctypes.byref(before), True)
    color = 0xFF000000 | blue << 16 | green << 8 | red
    wanted = Preference(color, color)
    second = set_preference(ctypes.byref(wanted), True)
    c.announce_colors()
    time.sleep(1.5)
    return {"get": first, "before": [hex(before.start), hex(before.accent)], "set": second, "shades": shades()}


def accent_to(red, green, blue, notes, key):
    def action(app, hwnd):
        notes[key] = set_accent(red, green, blue)
        app.drain(1.5)
    return action


def seed(**fields):
    path = c.database()
    path.parent.mkdir(parents=True, exist_ok=True)
    for old in path.parent.glob("flectar-mail.db*"):
        old.unlink()
    shutil.copy(SEED, path)
    c.save_settings(**fields)


def at(hwnd, x, y):
    left, top, _, _ = c.client_on_screen(hwnd)
    scale = user32.GetDpiForWindow(hwnd) / 96
    return left + round(x * scale), top + round(y * scale)


def pill(app, hwnd):
    """A press on another folder, and what the sidebar shows every few milliseconds after it."""
    left, top = at(hwnd, 0, 100)
    right, bottom = at(hwnd, 300, 560)
    for name, start, target in (("down", 186, 354), ("up", 354, 186)):
        c.click(*at(hwnd, 130, start))
        app.drain(1.2)
        user32.SetCursorPos(*at(hwnd, 130, target))
        time.sleep(0.3)
        user32.mouse_event(0x0002, 0, 0, 0, None)
        time.sleep(0.03)
        user32.mouse_event(0x0004, 0, 0, 0, None)
        began = time.monotonic()
        frames = []
        while time.monotonic() - began < 0.9:
            frames.append((time.monotonic() - began, ImageGrab.grab(bbox=(left, top, right, bottom), all_screens=True)))
        for index, (moment, image) in enumerate(frames):
            image.save(OUT / f"pill-{name}-{index:02d}-{round(moment * 1000):04d}ms.png")
        app.drain(0.6)


def views(app, hwnd):
    for name, y in (("calendar", 108), ("files", 146), ("contacts", 188)):
        c.click(*at(hwnd, 24, y))
        app.drain(1.5)
        c.photograph(hwnd, OUT / f"{app.theme}-{name}.png")
    c.click(*at(hwnd, 24, 68))
    app.drain(1.0)


def bars(app, hwnd):
    x, y = at(hwnd, 480, 480)
    user32.SetCursorPos(x, y)
    for _ in range(4):
        user32.mouse_event(0x0800, 0, 0, ctypes.c_ulong(-120 & 0xFFFFFFFF), None)
        time.sleep(0.05)
    app.drain(0.2)
    c.photograph(hwnd, OUT / f"{app.theme}-scrolled.png")


def main():
    facts = {"before": c.system_facts(), "resolution": c.set_resolution(1920, 1080), "minimized": c.clear_desktop()}
    c.set_transparency(True)
    # Animations in Windows, which the app follows. SPI_SETCLIENTAREAANIMATION
    user32.SystemParametersInfoW(0x1043, 0, ctypes.c_void_p(1), 2)
    facts["wallpaper"] = c.set_scenic_wallpaper(OUT)
    time.sleep(2)
    facts["default shades"] = shades()
    key = r"Software\Microsoft\Windows\CurrentVersion\Explorer\Accent"
    palette = c.registry_value(winreg.HKEY_CURRENT_USER, key, "AccentPalette")
    facts["palette"] = palette.hex(" ", 4) if palette else None
    print(json.dumps(facts, indent=1), flush=True)
    for path in c.profile_dirs():
        shutil.rmtree(path, ignore_errors=True)
    notes = {}
    original = c.App.__init__

    def with_theme(self, exe, environment=None):
        original(self, exe, environment)
        self.theme = c.saved_settings().get("theme", "system")
    c.App.__init__ = with_theme

    def record(name, *steps, **options):
        result = c.run(OUT, EXE, name, steps=steps, **options)
        print(json.dumps(result), flush=True)

    for theme in ("light", "dark"):
        seed(theme=theme)
        record(f"accent-{theme}", ("pill", pill), ("views", views), ("bars", bars),
               ("orange", accent_to(202, 80, 16, notes, f"{theme} orange")),
               ("teal", accent_to(3, 131, 135, notes, f"{theme} teal")),
               ("default", accent_to(0, 120, 212, notes, f"{theme} default")), settings=True)
    # A start with another accent than the default.
    notes["before start"] = set_accent(136, 23, 152)
    seed(theme="light")
    record("purple-from-the-start")
    seed(theme="dark")
    record("purple-from-the-start-dark")
    print(json.dumps(notes, indent=1), flush=True)
    (OUT / "notes.json").write_text(json.dumps(notes, indent=1))


main()
