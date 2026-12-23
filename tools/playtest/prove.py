#!/usr/bin/env python3
"""Checks that playing faster than real time changes nothing: one seed is played twice sped up and once by the
clock, and the three records must be the same to the last digit. Takes as long as the match it plays.

    python3 tools/playtest/prove.py OUT [--minutes 5] [--team spearman,archer] [--seed 7]
"""
import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

from matrix import GODOT, ROOT


def play(out: Path, name: str, fixed: bool, args: list) -> dict:
    record = out / (name + ".jsonl")
    record.unlink(missing_ok=True)
    home = out / "home" / name
    home.mkdir(parents=True, exist_ok=True)
    command = [GODOT, "--headless"] + (["--fixed-fps", "60"] if fixed else []) + [
        "--path", str(ROOT), "--script", "res://tools/playtest/play.gd", "--", "--out=%s" % record] + args
    with open(out / (name + ".log"), "w") as log:
        subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL,
                       env={**os.environ, "HOME": str(home)}, check=False)
    return json.loads(record.read_text())


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("out", type=Path)
    parser.add_argument("--minutes", type=float, default=5.0)
    parser.add_argument("--team", default="spearman,archer")
    parser.add_argument("--seed", type=int, default=7)
    options = parser.parse_args()
    options.out = options.out.resolve()
    options.out.mkdir(parents=True, exist_ok=True)
    args = ["--seed=%d" % options.seed, "--team=%s" % options.team, "--minutes=%s" % options.minutes]
    fast = play(options.out, "fast", True, args)
    again = play(options.out, "again", True, args)
    clock = play(options.out, "clock", False, args)
    for name, other in [("sped up again", again), ("by the clock", clock)]:
        differ = [key for key in fast if fast[key] != other.get(key)]
        print("%s: %s" % (name, "the same" if not differ else "DIFFERS in " + ", ".join(differ)))
    return 0 if fast == again == clock else 1


if __name__ == "__main__":
    sys.exit(main())
