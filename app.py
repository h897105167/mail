#!/usr/bin/env python3
"""Photographs our real app on this Mac, as it was built and as if it had been
built against this machine's SDK. Usage: app.py APP_ZIP"""
import json, os, queue, shutil, sqlite3, subprocess, sys, threading, time
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
SHOTS = OUT / "shots"
SHOTS.mkdir(parents=True, exist_ok=True)
DATA = Path.home() / "Library/Application Support/flectar-mail/flectar-mail.db"


def run(*command, check=True):
    result = subprocess.run(command, capture_output=True, text=True)
    if check and result.returncode:
        print(" ".join(map(str, command)), "->", result.returncode, result.stderr[-800:], flush=True)
    return result.stdout.strip()


def script(text):
    return run("osascript", "-e", text)


def sdk(path):
    lines = run("otool", "-l", str(path)).splitlines()
    at = next((i for i, line in enumerate(lines) if "LC_BUILD_VERSION" in line), None)
    return "none" if at is None else " ".join(" ".join(lines[at:at + 6]).split())


def unpack(zip_path):
    built = HERE / "app-built"
    run("ditto", "-x", "-k", str(zip_path), str(built))
    app = next(built.glob("*.app"))
    stamped = HERE / "app-stamped" / app.name
    stamped.parent.mkdir()
    run("ditto", str(app), str(stamped))
    version = run("xcrun", "--sdk", "macosx", "--show-sdk-version")
    for name in ("MacOS/flectar-mail", "Frameworks/libflectar-mail-look.dylib"):
        target = stamped / "Contents" / name
        temporary = HERE / "stamping"
        run("vtool", "-set-build-version", "macos", "14.0", version, "-replace", "-output", str(temporary), str(target))
        os.chmod(temporary, 0o755)
        shutil.move(temporary, target)
        run("codesign", "-f", "-s", "-", str(target))
    run("codesign", "-f", "-s", "-", str(stamped))
    for each in (app, stamped):
        print(each.parent.name, "| program", sdk(each / "Contents/MacOS/flectar-mail"), "| look",
              sdk(each / "Contents/Frameworks/libflectar-mail-look.dylib"), flush=True)
    return {"built": app, "stamped": stamped}


class App:
    def __init__(self, app, look):
        self.lines = queue.Queue()
        self.output = []
        self.process = subprocess.Popen(
            [str(app / "Contents/MacOS/flectar-mail")], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE, text=True, errors="replace",
            env=dict(os.environ, FLECTAR_STARTUP_METRICS="1", FLECTAR_LOOK=look))
        threading.Thread(target=self.read, daemon=True).start()
        end = time.monotonic() + 90
        while time.monotonic() < end:
            try:
                line = self.lines.get(timeout=1)
            except queue.Empty:
                if self.process.poll() is not None:
                    break
                continue
            self.output.append(line)
            if "core_ready_frame" in line:
                return
        print("NOT READY", self.process.poll(), "".join(self.output)[-3000:], flush=True)

    def read(self):
        for line in self.process.stderr:
            self.lines.put(line)

    def stop(self):
        self.process.terminate()
        try:
            self.process.wait(timeout=15)
        except subprocess.TimeoutExpired:
            self.process.kill()

    def place(self, width, height):
        pid = self.process.pid
        script(f'''tell application "System Events" to tell (first process whose unix id is {pid})
set frontmost to true
set position of window 1 to {{120, 90}}
set size of window 1 to {{{width}, {height}}}
end tell''')


def seed():
    con = sqlite3.connect(DATA)
    now = int(time.time() * 1000)
    con.execute("INSERT INTO accounts (mail_protocol, created_at) VALUES ('local', ?)", (now,))
    account = con.execute("SELECT id FROM accounts WHERE mail_protocol = 'local'").fetchone()[0]
    con.execute("INSERT INTO folders (account_id, path, delimiter, role, detected_role, selectable,"
                " can_create_children, can_rename, can_delete)"
                " VALUES (?, 'Trash', '/', 'trash', 'trash', 1, 1, 1, 1)", (account,))
    row = con.execute("SELECT value FROM app_settings WHERE key = 'settings'").fetchone()
    settings = json.loads(row[0]) if row else {"undoSendSeconds": 10}
    settings["theme"] = "system"
    con.execute("INSERT OR REPLACE INTO app_settings (key, value) VALUES ('settings', ?)", (json.dumps(settings),))
    con.commit()
    con.close()


def shot(name):
    run("screencapture", "-x", "-t", "png", str(SHOTS / f"app-{name}.png"))


def dark(on):
    script(f'tell application "System Events" to tell appearance preferences to set dark mode to {str(on).lower()}')
    time.sleep(1.5)


def main():
    apps = unpack(Path(sys.argv[1]).resolve())
    dark(False)
    first = App(apps["built"], "flectar")
    time.sleep(2)
    first.place(1200, 760)
    time.sleep(1)
    shot("welcome")
    first.stop()
    seed()
    for build, app in apps.items():
        for look in ("apple", "flectar"):
            started = App(app, look)
            try:
                time.sleep(1.5)
                started.place(1200, 760)
                time.sleep(1.2)
                shot(f"{build}-{look}-light")
                script('tell application "Finder" to activate')
                time.sleep(0.8)
                shot(f"{build}-{look}-light-inactive")
                dark(True)
                started.place(1200, 760)
                time.sleep(0.8)
                shot(f"{build}-{look}-dark")
                script('tell application "Finder" to activate')
                time.sleep(0.8)
                shot(f"{build}-{look}-dark-inactive")
                dark(False)
                print(build, look, "alive" if started.process.poll() is None else started.process.returncode, flush=True)
            finally:
                started.stop()
            (OUT / f"app-{build}-{look}.log").write_text("".join(started.output))


main()
