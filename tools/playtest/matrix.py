#!/usr/bin/env python3
"""Plays many playtest runs, a few at a time, each in a sandbox HOME of its own so that nothing of the real
user:// is read or written. Runs whose record is already there are skipped, so a matrix can be resumed.

    python3 tools/playtest/matrix.py OUT [--jobs 4] [--set NAME ...] [--seeds N]

OUT: a folder for the records (OUT/NAME_SEED.jsonl), the logs and the sandboxes. See docs/balance.md.
"""
import argparse
import atexit
import os
import signal
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GODOT = os.environ.get("GODOT", "/Applications/Godot.app/Contents/MacOS/Godot")
CHARACTERS = ["spearman", "cyborg", "archer"]
MODIFIERS = ["no_jump", "volatile", "bloodthirst", "ambush", "melting_gold", "hunted", "last_life"]
# Seconds of the machine's time after which a run is given up.
WALL = 1800


def experiments():
    """name -> (arguments of play.gd, how many seeds)."""
    out = {}
    for who in CHARACTERS:
        out["solo_%s" % who] = (["--team=%s" % who], 16)
        for skill in ["weak", "good"]:
            out["skill_%s_%s" % (skill, who)] = (["--team=%s" % who, "--skill=%s" % skill], 8)
        for difficulty in ["calm", "hard", "merciless"]:
            out["diff_%s_%s" % (difficulty, who)] = (["--team=%s" % who, "--difficulty=%s" % difficulty], 8)
    out["group_2"] = (["--team=spearman,cyborg"], 8)
    out["group_2b"] = (["--team=archer,spearman"], 8)
    out["group_4"] = (["--team=spearman,cyborg,archer,spearman"], 8)
    out["group_4b"] = (["--team=cyborg,archer,cyborg,archer"], 8)
    for modifier in MODIFIERS:
        for who in CHARACTERS:
            out["mod_%s_%s" % (modifier, who)] = (["--team=%s" % who, "--modifiers=%s" % modifier], 5)
    return out


def play(out: Path, name: str, seed: int, args: list) -> str:
    record = out / ("%s_%d.jsonl" % (name, seed))
    if record.exists() and record.stat().st_size > 0:
        return "kept"
    home = out / "home" / ("%s_%d" % (name, seed))
    home.mkdir(parents=True, exist_ok=True)
    command = [GODOT, "--headless", "--fixed-fps", "60", "--path", str(ROOT), "--script", "res://tools/playtest/play.gd",
               "--", "--minutes=45", "--seed=%d" % seed, "--out=%s" % record] + args
    with open(out / ("%s_%d.log" % (name, seed)), "w") as log:
        try:
            subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, timeout=WALL,
                           env={**os.environ, "HOME": str(home)}, check=False)
        except subprocess.TimeoutExpired:
            return "timed out"
    return "ok" if record.exists() else "no record"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("out", type=Path)
    parser.add_argument("--jobs", type=int, default=4)
    parser.add_argument("--set", nargs="*", help="names (or beginnings of names) of the experiments; all by default")
    parser.add_argument("--seeds", type=int, help="seeds of each experiment, instead of its own number")
    parser.add_argument("extra", nargs="*", help="more arguments for every run, after --")
    options = parser.parse_args()
    options.out = options.out.resolve()
    options.out.mkdir(parents=True, exist_ok=True)

    # The engine's spare threads spin and eat cores without doing anything for a server with no window: two are
    # enough. The file only stays while the matrix runs.
    override = ROOT / "override.cfg"
    if not override.exists():
        override.write_text("[threading]\n\nworker_pool/max_threads=2\n")
        atexit.register(override.unlink)
        # Stopped from outside, it still takes the file away.
        signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    subprocess.run([GODOT, "--headless", "--path", str(ROOT), "--import"], stdout=subprocess.DEVNULL,
                   stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL, check=False,
                   env={**os.environ, "HOME": str(options.out)})

    wanted = []
    for name, (args, seeds) in experiments().items():
        if options.set and not any(name.startswith(prefix) for prefix in options.set):
            continue
        for seed in range(1, (options.seeds or seeds) + 1):
            wanted.append((name, seed, args + options.extra))
    # One seed of each first, so that a matrix stopped halfway still says something about all of them.
    wanted.sort(key=lambda job: job[1])
    started = time.time()
    done = 0

    def one(job):
        nonlocal done
        result = play(options.out, job[0], job[1], job[2])
        done += 1
        if result not in ("ok", "kept") or done % 20 == 0:
            print("%d/%d, %.0f min: %s_%d %s" % (done, len(wanted), (time.time() - started) / 60, job[0], job[1], result),
                  flush=True)

    with ThreadPoolExecutor(max_workers=max(1, options.jobs)) as pool:
        list(pool.map(one, wanted))
    print("%d runs in %.0f min" % (len(wanted), (time.time() - started) / 60))
    return 0


if __name__ == "__main__":
    sys.exit(main())
