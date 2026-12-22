#!/usr/bin/env python3
"""Photographs the built app on this Mac. Usage: photos.py NEW_ZIP [OLD_ZIP] [BETA_ZIP] [PART...]"""
from kit import *


def corner(name):
    """The window's top left, where its buttons are."""
    shot(name, X, Y, 420, 110)


def buttons(app, tag):
    corner(f"buttons-{tag}")
    for x, y, name in ((26, 26, "close"), (49, 26, "minimize"), (72, 26, "zoom")):
        tool("move", X + x, Y + y)
        time.sleep(0.45)
        corner(f"buttons-{tag}-pointer-{name}")
    tool("move", X + 500, Y + 400)
    dark(True)
    corner(f"buttons-{tag}-dark")
    dark(False)
    corner(f"buttons-{tag}-light-again")
    click(480, 200, 1.4)
    corner(f"buttons-{tag}-message-open")
    app.place(w=900, h=560)
    corner(f"buttons-{tag}-smaller")
    app.place()
    corner(f"buttons-{tag}-back-to-size")
    back()
    corner(f"buttons-{tag}-inactive")
    app.front()


def full_screen(app, tag):
    say("on", tool("fullscreen", app.pid, "on"))
    time.sleep(2.5)
    tool("move", 600, 400)
    time.sleep(0.8)
    screen(f"full-{tag}", 300)
    tool("move", 600, 2)
    time.sleep(0.1)
    tool("move", 602, 0)
    time.sleep(1.2)
    screen(f"full-{tag}-pointer-at-top", 300)
    tool("move", 600, 400)
    time.sleep(0.9)
    say("off", tool("fullscreen", app.pid, "off"))
    for i in range(8):
        screen(f"full-{tag}-leaving-{i}", 200)
        time.sleep(0.08)
    time.sleep(1.5)
    corner(f"full-{tag}-after")


def frame_setting(app, tag):
    """The switch between the app's own frame and the system's title bar."""
    tool("key", 43, "cmd")
    time.sleep(1.5)
    (OUT / f"tree-settings-{tag}.txt").write_text(tool("tree", app.pid, 30))
    shot(f"frame-{tag}-setting")
    bounds = lambda: tool("windows", app.pid)
    before = bounds()
    for name in ("system", "own"):
        say("switched", app.use("Frameless window", wait=1.6))
        shot(f"frame-{tag}-{name}")
        verdict(bounds() == before, f"{tag}: the window stays as it is with the {name} frame", bounds())
    tool("key", 53)
    time.sleep(0.8)
    # The keys must still reach the content.
    tool("key", 43, "cmd")
    time.sleep(1.2)
    shot(f"frame-{tag}-keys-after")
    tool("key", 53)
    time.sleep(0.6)


def own_dark(app):
    """The app dark on a light system: AppKit's parts go with the app."""
    shot("own-dark")
    opening = subprocess.Popen([str(HELP), "open", str(app.pid), "File"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(1.0)
    screen("own-dark-menu", 420)
    tool("key", 53)
    opening.wait(timeout=15)
    click(480, 200, 1.4)
    say(tool("choose", app.pid, "File", "Open in New Window"))
    time.sleep(1.8)
    screen("own-dark-conversation")


def own_views(app):
    shot("own-light")
    click(480, 200, 1.4)
    shot("own-light-message")
    for name in ("Calendar", "Files", "Contacts", "Mail"):
        tool("choose", app.pid, "View", name)
        time.sleep(1.2)
        shot(f"own-light-{name}")
    app.place(w=430, h=620)
    shot("own-narrow", w=450, h=640)
    app.place()


def first(app):
    shot("light")
    tool("tree", app.pid, 7)
    time.sleep(1.5)
    (OUT / "tree.txt").write_text(tool("tree", app.pid, 30))
    (OUT / "windows.txt").write_text(tool("windows"))
    back()
    shot("light-inactive")
    app.front()


def views(app):
    click(480, 200)  # opens a message
    shot("light-message")
    for name, x in (("calendar", 64), ("files", 98), ("contacts", 132), ("settings", 166)):
        click(x, 78, 1.2)
        shot(f"light-{name}")
    click(30, 78, 1.0)


def sidebar(app):
    # Control-Command-S folds it, and brings it back.
    tool("key", 1, "cmd", "ctrl")
    time.sleep(0.9)
    shot("light-folded")
    tool("key", 1, "cmd", "ctrl")
    shot("light-unfolding")
    time.sleep(0.8)
    shot("light-unfolded")


def scrolling(app):
    tool("scroll", X + 480, Y + 420, -40, 14)
    shot("scroll-just-now")
    tool("move", X + 622, Y + 300)
    for i in range(6):
        shot(f"scroll-pointer-on-bar-{i}", X + 560, Y + 60, 90, 580)
    time.sleep(0.6)
    shot("scroll-pointer-on-bar", X + 560, Y + 60, 90, 580)
    time.sleep(1.5)
    shot("scroll-later")


def darkness(app):
    dark(True)
    shot("dark")
    back()
    shot("dark-inactive")
    app.front()
    dark(False)


def fields(app):
    picture = OUT / "fields.png"
    tool("fields", picture, 1024, 768)
    tool("wall", picture)
    time.sleep(1.5)
    shot("fields-light")
    dark(True)
    shot("fields-dark")
    dark(False)


def closing(app, tag):
    app.front()
    say(tool("press", app.pid, "AXCloseButton"))
    time.sleep(1.5)
    say("alive after closing", app.alive(), tool("windows", app.pid))
    screen(f"{tag}-closed")
    run("open", "-a", app.process.args[0].split("/Contents/")[0], check=True)
    time.sleep(1.2)
    shot(f"{tag}-reopened-at-once")
    time.sleep(1.8)
    say("copies", run("pgrep", "-x", "flectar-mail").split(), "windows", tool("windows", app.pid))
    shot(f"{tag}-reopened")
    back()
    shot(f"{tag}-reopened-inactive")
    app.front()


def composer(app):
    tool("key", 45, "cmd")
    time.sleep(1.5)
    shot("composer")
    tool("key", 53)
    time.sleep(0.8)


def menus(app):
    tool("rclick", X + 440, Y + 200)
    time.sleep(0.8)
    shot("row-menu")
    tool("key", 53)
    time.sleep(0.4)


def accent(app):
    defaults("-g", "AppleAccentColor", "-int", "5")
    defaults("-g", "AppleHighlightColor", "0.968627 0.831373 1.000000 Purple")
    for name in ("AppleColorPreferencesChangedNotification", "AppleAquaColorVariantChanged"):
        tool("announce", name)
    time.sleep(1.5)
    shot("accent-purple")
    for name in ("AppleAccentColor", "AppleHighlightColor"):
        defaults("-g", name)
    for name in ("AppleColorPreferencesChangedNotification", "AppleAquaColorVariantChanged"):
        tool("announce", name)
    time.sleep(1)
    defaults("-g", "AppleShowScrollBars", "-string", "Always")
    tool("announce", "AppleShowScrollBarsSettingChanged")
    time.sleep(1.2)
    shot("bars-always")
    defaults("-g", "AppleShowScrollBars")
    tool("announce", "AppleShowScrollBarsSettingChanged")
    time.sleep(0.6)


def helps(app):
    access("reduceTransparency", True)
    app.front()
    shot("reduced-transparency")
    access("increaseContrast", True)
    app.front()
    shot("increased-contrast")
    access("increaseContrast", False)
    access("reduceTransparency", False)
    app.front()
    shot("as-before")


def gpu(app):
    shot("gpu-light")
    back()
    shot("gpu-light-inactive")
    app.front()
    dark(True)
    shot("gpu-dark")
    dark(False)


def main():
    zips = [a for a in sys.argv[1:] if a.endswith(".zip") and "beta" not in a]
    beta = [a for a in sys.argv[1:] if a.endswith(".zip") and "beta" in a]
    parts = [a for a in sys.argv[1:] if not a.endswith(".zip")]
    wanted = lambda name: not parts or name in parts
    bundle = unpack(zips[0], "app")
    old = unpack(zips[1], "old") if len(zips) > 1 else None
    say(run("sw_vers"), "|", run("otool", "-l", bundle / "Contents/MacOS/flectar-mail").split("LC_BUILD_VERSION")[1][:120].split())
    say(tool("facts"))
    dark(False)
    renderer("cpu")
    if wanted("buttons"):
        for tag, app_bundle in (("new", bundle), ("old", old)):
            if not app_bundle:
                continue
            seed()
            # From the very first frame, before the window is moved.
            app = App(app_bundle, wait=0)
            for i in range(6):
                screen(f"start-{tag}-{i}", 420)
            app.place()
            step(buttons, app, tag)
            step(full_screen, app, tag)
            step(closing, app, tag)
            corner(f"buttons-{tag}-after-reopening")
            if tag == "new":
                step(frame_setting, app, tag)
            app.stop(f"buttons-{tag}.log")
    if wanted("own"):
        seed()
        app = App(bundle, wait=0, look="flectar")
        for i in range(6):
            screen(f"start-own-{i}", 420)
        app.place()
        for part in (buttons, full_screen, closing, frame_setting):
            step(part, app, "own")
        step(own_views, app)
        say("own look", app.memory())
        app.stop("own.log")
        seed(theme="dark")
        app = App(bundle, look="flectar")
        app.place()
        step(own_dark, app)
        app.stop("own-dark.log")
    if wanted("beta") and beta:
        # The release has no sample mail it could open.
        released = unpack(beta[0], "beta")
        empty()
        app = App(released, wait=0, look="flectar")
        for i in range(6):
            screen(f"start-beta-{i}", 420)
        app.place()
        step(buttons, app, "beta")
        step(full_screen, app, "beta")
        app.stop("beta.log")
        empty()
    if wanted("photos"):
        seed()
        app = App(bundle)
        app.place()
        say("CPU", app.memory())
        for part in (first, views, sidebar, scrolling, darkness, fields, composer, menus, accent, helps):
            step(part, app)
        say("CPU at the end", app.memory(), "alive", app.alive())
        app.stop("cpu.log")
    if wanted("gpu"):
        renderer("gpu")
        seed()
        app = App(bundle)
        app.place()
        say("GPU", app.memory())
        step(gpu, app)
        step(closing, app, "gpu")
        app.stop("gpu.log")
        renderer("cpu")
    stop_all()
    say("done")


main()
