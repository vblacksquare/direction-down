#!/usr/bin/env python3
"""Plays shots of the trailer on a prepared copy of the game, without a window:
play.py <copy dir> <session> <queue file> [--movie out.avi] [--stills N --out dir] [--port N] [--logs dir]
The queue (lines "<growing number> <shot>") may be added to while it runs; "<number> quit" ends it. Sessions (sessions.json)
say who plays; the first of the cast is the one who films. --stills N saves every Nth frame of the shots."""
import argparse
import json
import os
import pathlib
import signal
import socket
import subprocess
import sys
import time

here = pathlib.Path(__file__).resolve().parent
ap = argparse.ArgumentParser()
ap.add_argument("copy")
ap.add_argument("session")
ap.add_argument("queue")
ap.add_argument("--movie")
ap.add_argument("--stills", type=int, default=0)
ap.add_argument("--out", default=".")
ap.add_argument("--port", type=int, default=26600)
ap.add_argument("--logs")
ap.add_argument("--spec", help="a folder with sessions.json and shots/ (default: this one)")
a = ap.parse_args()
godot = os.environ.get("GODOT", "/Applications/Godot.app/Contents/MacOS/Godot")
copy = pathlib.Path(a.copy).resolve()
films = pathlib.Path(a.spec).resolve() if a.spec else here
spec = json.loads((films / "sessions.json").read_text())[a.session]
cast = spec["cast"]
logs = pathlib.Path(a.logs or copy / "logs")
logs.mkdir(parents=True, exist_ok=True)
os.makedirs(a.out, exist_ok=True)
env = dict(os.environ, TRAILER_QUEUE=os.path.abspath(a.queue), TRAILER_SHOTS=str(films / "shots"),
           TRAILER_STILLS=str(a.stills), TRAILER_OUT=os.path.abspath(a.out))
same = ["--infinite-mana", "--no-cooldowns", f"--trailer={a.port + 1}", f"--cast={len(cast)}", *spec.get("same", [])]
running = []


def start(name, args):
    log = open(logs / f"{a.session}.{name}.log", "w")
    p = subprocess.Popen(args, stdout=log, stderr=subprocess.STDOUT, start_new_session=True, env=env)
    running.append(p)
    return p


def stop(*_):
    for p in running:
        if p.poll() is None:
            p.send_signal(signal.SIGTERM)
    for p in running:
        try:
            p.wait(5)
        except subprocess.TimeoutExpired:
            p.kill()
    sys.exit(0)


signal.signal(signal.SIGTERM, stop)
signal.signal(signal.SIGINT, stop)
try:
    headless = [godot, "--headless", "--path", str(copy), "--fixed-fps", "60"]
    start("server", [*headless, "--", "--server", f"--port={a.port}", "--no-lobby", f"--seed={spec['seed']}", "--invulnerable",
                     "--max-enemies=0", "--enemy-budget=24000", "--late-join-grace=100000", *spec.get("server", []), *same])
    for _ in range(300):
        if "listening" in (logs / f"{a.session}.server.log").read_text(errors="replace"):
            break
        time.sleep(0.1)
    client = [f"--connect=127.0.0.1:{a.port}", *same]
    name, character = cast[0]
    start("sink", [sys.executable, str(copy / "tools/showcase/sink.py"), str(a.port + 2)])
    for _ in range(300):
        try:
            socket.create_connection(("127.0.0.1", a.port + 2), 0.5).close()
            break
        except OSError:
            time.sleep(0.1)
    # --embedded draws without any window.
    movie = ["--write-movie", os.path.abspath(a.movie)] if a.movie else []
    film = start("film", [godot, "--embedded", "--remote-debug", f"tcp://127.0.0.1:{a.port + 2}", "--wid", "1", "--editor-pid", str(os.getpid()),
                          "--path", str(copy), "--fixed-fps", "60", *movie, "--", "--autoplay", f"--name={name}", f"--character={character}", "--film", *client])
    # The others follow once the one who films is in: the match begins with the first who enters it.
    for _ in range(900):
        if film.poll() is not None or "entered the world" in (logs / f"{a.session}.server.log").read_text(errors="replace"):
            break
        time.sleep(0.1)
    for name, character in cast[1:]:
        start(name, [*headless, "--", "--bot", f"--name={name}", f"--character={character}", *client])
    # A shot that does not compile leaves everybody waiting: stop then, and whatever happens after PLAY_TIMEOUT seconds
    # (the shared lock of heavy work is held no longer than that).
    deadline = time.time() + float(os.environ.get("PLAY_TIMEOUT", "1800"))
    while film.poll() is None and time.time() < deadline:
        said = "".join(p.read_text(errors="replace") for p in logs.glob("*.log"))
        if "does not compile" in said or "never got into the match" in said:
            break
        time.sleep(2)
    print(f"{a.session}: exit {film.poll()}")
finally:
    stop()
