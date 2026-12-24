#!/usr/bin/env python3
"""Films the screens before a match (screens.gd): `screens.py <copy> menu|lobby --movie out.avi [--port N] [--logs DIR]`.
The copy is the one prepare.sh made. "menu" is one client; "lobby" is a server, the client that films and three bots.
No window is ever opened (--embedded), and HOME is whatever the caller set."""
import argparse, os, signal, socket, subprocess, sys, time
from pathlib import Path

GODOT = "/Applications/Godot.app/Contents/MacOS/Godot"
ap = argparse.ArgumentParser()
ap.add_argument("copy")
ap.add_argument("what", choices=["menu", "lobby"])
ap.add_argument("--movie", required=True)
ap.add_argument("--port", type=int, default=28670)
ap.add_argument("--logs", default="logs")
a = ap.parse_args()
copy, logs = Path(a.copy).resolve(), Path(a.logs).resolve()
logs.mkdir(parents=True, exist_ok=True)
flag = logs / "go.flag"
flag.unlink(missing_ok=True)
procs = []


def start(name, command):
    out = open(logs / f"{a.what}.{name}.log", "w")
    proc = subprocess.Popen(command, stdout=out, stderr=subprocess.STDOUT)
    procs.append(proc)
    return proc


def stop(*_):
    for proc in procs:
        if proc.poll() is None:
            proc.terminate()
    for proc in procs:
        try:
            proc.wait(10)
        except subprocess.TimeoutExpired:
            proc.kill()


def wait_for(ready, seconds):
    for _ in range(int(seconds * 10)):
        if ready():
            return
        time.sleep(0.1)


def listening(port):
    try:
        socket.create_connection(("127.0.0.1", port), 0.5).close()
        return True
    except OSError:
        return False


signal.signal(signal.SIGINT, stop)
signal.signal(signal.SIGTERM, stop)
try:
    headless = [GODOT, "--headless", "--path", str(copy), "--fixed-fps", "60"]
    same = ["--lang=ru"]
    connect = []
    if a.what == "lobby":
        start("server", [GODOT, "--headless", "--path", str(copy), "--max-fps", "60", "--", "--server", f"--port={a.port}",
                         "--seed=15", "--mood=plains_low_sun", "--max-enemies=0", "--invulnerable", "--lobby-countdown=900",
                         "--screens=server", f"--flag={flag}", *same])
        wait_for(lambda: "listening" in (logs / "lobby.server.log").read_text(errors="replace"), 90)
        connect = [f"--connect=127.0.0.1:{a.port}"]
    start("sink", [sys.executable, str(copy / "tools/showcase/sink.py"), str(a.port + 2)])
    wait_for(lambda: listening(a.port + 2), 30)
    film = start("film", [GODOT, "--embedded", "--remote-debug", f"tcp://127.0.0.1:{a.port + 2}", "--wid", "1", "--editor-pid",
                          str(os.getpid()), "--path", str(copy), "--fixed-fps", "60", "--write-movie", os.path.abspath(a.movie),
                          "--", f"--screens={a.what}", f"--flag={flag}", "--name=ASH", "--character=spearman", *connect, *same])
    if a.what == "lobby":
        wait_for(lambda: film.poll() is not None or "joined as" in (logs / "lobby.film.log").read_text(errors="replace"), 120)
        # One by one: the order of joining is the order of places on the stage, and the fourth one there stands behind
        # the second (the machine would be hidden behind the mage).
        for name, character in [("KORA", "walker"), ("VOLT", "mage"), ("MIRA", "spearman")]:
            start(name, [*headless, "--max-fps", "60", "--", "--bot", f"--name={name}", f"--character={character}", *connect, *same])
            wait_for(lambda: f"joined as {name}" in (logs / "lobby.server.log").read_text(errors="replace"), 60)
            time.sleep(1.0)
    # A driver that never quits must not hold the shared lock: ten minutes at most.
    print(f"{a.what}: exit {film.wait(float(os.environ.get('PLAY_TIMEOUT', 590)))}")
finally:
    stop()
