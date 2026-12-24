#!/usr/bin/env python3
"""Whole journeys played by 1, 2 and 4 bots, and one report of them. See docs/balance.md.

    python3 tools/playtest/journeys.py OUT [--players 1 2 4] [--skills middling good] [--seeds 1-12] [--jobs 2]
                                        [--planets 6] [--minutes 60] [--report] [-- more arguments of play.gd]

Every run has a seed, a group size and a skill; the heroes of a run go by its seed, so that over three seeds every
hero has played alone, in a pair and in a group of four. Records already in OUT are kept: a stopped harness goes on
where it left off, and --report only rewrites OUT/report.md. A run that says nothing for --silence seconds, or takes
--wall seconds, is killed and reported as hung; a SCRIPT ERROR in a run's log is listed. The exit code is 1 if there
was either, or a run the game itself got stuck in.
"""
import argparse
import atexit
import contextlib
import io
import json
import os
import signal
import subprocess
import sys
import time
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import report
from matrix import GODOT, ROOT

HEROES = ["spearman", "walker", "mage"]


def team(players: int, seed: int) -> list:
    return [HEROES[(seed - 1 + i) % len(HEROES)] for i in range(players)]


def seeds_of(text: str) -> list:
    out = []
    for part in text.split(","):
        low, _, high = part.partition("-")
        out += list(range(int(low), int(high or low) + 1))
    return out


def play(options, name: str, seed: int, args: list) -> None:
    record = options.out / ("%s_%d.jsonl" % (name, seed))
    failed = record.with_suffix(".hung")
    if record.exists() and record.stat().st_size > 0:
        return
    failed.unlink(missing_ok=True)
    home = options.out / "home" / ("%s_%d" % (name, seed))
    home.mkdir(parents=True, exist_ok=True)
    command = [GODOT, "--headless", "--fixed-fps", "60", "--path", str(ROOT), "--script", "res://tools/playtest/play.gd",
               "--", "--seed=%d" % seed, "--out=%s" % record, "--minutes=%s" % options.minutes,
               "--planets=%d" % options.planets] + args + options.extra
    log_path = record.with_suffix(".log")
    started = time.time()
    with open(log_path, "w") as log:
        process = subprocess.Popen(command, stdout=log, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL,
                                   env={**os.environ, "HOME": str(home)})
        said, when = -1, started
        why = ""
        while process.poll() is None:
            time.sleep(1.0)
            size = log_path.stat().st_size
            if size != said:
                said, when = size, time.time()
            if time.time() - when > options.silence:
                why = "silent for %d s" % options.silence
            elif time.time() - started > options.wall:
                why = "not over after %d s of the machine's time" % options.wall
            if why:
                process.kill()
                process.wait()
    if not why and not (record.exists() and record.stat().st_size > 0):
        why = "ended without a record, exit code %d" % process.returncode
    if why:
        failed.write_text(why + "\n")
    print("%s_%d %.0f s %s" % (name, seed, time.time() - started, why), flush=True)


def records(out: Path) -> list:
    found = []
    for path in sorted(out.glob("*.jsonl")):
        text = path.read_text().strip()
        if text:
            name = path.stem.rsplit("_", 1)[0]
            found.append((name, json.loads(text)))
    return found


def errors(out: Path) -> Counter:
    """The first line of every SCRIPT ERROR and the place it names, over all logs, with the runs that had it."""
    found = defaultdict(set)
    for path in sorted(out.glob("*.log")):
        lines = path.read_text(errors="replace").splitlines()
        for i, line in enumerate(lines):
            if line.startswith("SCRIPT ERROR") or line.startswith("ERROR:"):
                place = lines[i + 1].strip() if i + 1 < len(lines) else ""
                found[(line.strip(), place)].add(path.stem)
    return found


def shares(totals: Counter, most: int = 6) -> str:
    whole = sum(totals.values()) or 1
    return ", ".join("%s %.0f%%" % (k, 100 * v / whole) for k, v in totals.most_common(most))


def write_report(out: Path) -> int:
    found = records(out)
    hung = {path.stem: path.read_text().strip() for path in sorted(out.glob("*.hung"))}
    broken = errors(out)
    groups = defaultdict(list)
    for name, record in found:
        groups[name].append(record)

    text = io.StringIO()
    with contextlib.redirect_stdout(text):
        print("# Journeys\n\n%d records, %d hung.\n" % (len(found), len(hung)))
        if hung:
            report.table(["run", "what happened"], hung.items())
        if broken:
            print("## Errors in the logs\n")
            report.table(["runs", "error", "where"], [[len(runs), line, place] for (line, place), runs
                                                      in sorted(broken.items(), key=lambda x: -len(x[1]))[:20]])
        print("## Each run\n")
        rows = []
        for name, r in found:
            rows.append([name, r["seed"], "+".join(r["team"]), r["outcome"], r["cleared"], "%.1f" % (r["time"] / 60),
                         "%.1f" % r["difficulty_end"], len(r["deaths"]), r["revives"],
                         report.cause(r["deaths"][-1]) if r["deaths"] else "-", r.get("why", "") or ""])
        report.table(["group", "seed", "heroes", "ends", "planets", "minutes", "difficulty", "deaths", "revives",
                      "last death", "why stuck"], rows)

        print("## Groups\n")
        report.runs(groups)
        print("## Planets\n")
        report.stages(groups)

        print("## Bosses: seconds from the call to its death\n")
        rows = []
        for name, data in groups.items():
            bosses = defaultdict(list)
            called = Counter()
            for r in data:
                for s in r["stages"]:
                    if s.get("boss"):
                        called[s["boss"]] += 1
                        if s.get("boss_dead"):
                            bosses[s["boss"]].append(s["boss_dead"] - s["boss_called"])
            for boss, n in called.most_common():
                rows.append([name, boss, n, len(bosses[boss]), report.quartiles(bosses[boss])])
        report.table(["group", "boss", "called", "killed", "seconds q1/med/q3"], rows)

        print("## Gold and cards by minute (medians of a hero)\n")
        rows = []
        marks = [1, 2, 4, 6, 10, 15, 20, 30]
        for name, data in groups.items():
            gold, cards, earned = [], [], []
            for mark in marks:
                at = [(m, len(r["team"])) for r in data for m in r["minutes"] if m["minute"] == mark - 1]
                gold.append("%.0f" % report.median(m["held"] for m, _ in at) if len(at) >= 3 else "-")
                cards.append("%.1f" % report.median(m["cards"] for m, _ in at) if len(at) >= 3 else "-")
                earned.append("%.0f" % report.median(m["gold"] / n for m, n in at) if len(at) >= 3 else "-")
            rows += [[name, "cards"] + cards, [name, "gold held"] + gold, [name, "gold earned in the minute"] + earned]
        report.table(["group", "what"] + ["min %d" % m for m in marks], rows)

        print("## What kills\n")
        rows = []
        for name, data in groups.items():
            deaths = Counter(report.cause(d) for r in data for d in r["deaths"])
            taken = Counter()
            for r in data:
                taken.update(r["taken"])
            rows.append([name, sum(deaths.values()), shares(deaths), shares(taken)])
        report.table(["group", "deaths", "deaths by", "all damage taken by"], rows)

        print("## Each hero's damage by source\n")
        dealt = defaultdict(Counter)
        for name, r in found:
            for hero in r["heroes"]:
                dealt[(name, hero["character"])].update(hero.get("dealt", {}))
        report.table(["group", "hero", "damage by source"],
                     [[name, hero, shares(totals, 8)] for (name, hero), totals in sorted(dealt.items())])

        print("## Odd things\n")
        odd = Counter()
        where = {}
        for name, r in found:
            for entry in r.get("odd", []):
                key = (entry["what"], entry.get("id", ""), entry.get("planet", ""))
                odd[key] += 1
                where.setdefault(key, "%s_%d at %s, %.0f s" % (name, r["seed"], entry.get("at"), entry.get("time", 0)))
        report.table(["what", "which", "planet", "times", "first seen"], [list(k) + [n, where[k]]
                                                                        for k, n in odd.most_common()])
    (out / "report.md").write_text(text.getvalue())
    stuck = sum(1 for _, r in found if r["outcome"] in ("stuck", "broken"))
    print("%s: %d records, %d hung, %d stuck, %d kinds of errors" % (out / "report.md", len(found), len(hung), stuck,
                                                                    len(broken)))
    return 1 if hung or broken or stuck else 0


def main() -> int:
    args = sys.argv[1:]
    extra = args[args.index("--") + 1:] if "--" in args else []
    args = args[:args.index("--")] if "--" in args else args
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("out", type=Path)
    parser.add_argument("--players", type=int, nargs="*", default=[1, 2, 4])
    parser.add_argument("--skills", nargs="*", default=["middling", "good"], help="weak, middling, good or 0 to 1")
    parser.add_argument("--seeds", default="1-12", help="1-12, or 3,7,9")
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--planets", type=int, default=6, help="a journey has no end of its own")
    parser.add_argument("--minutes", type=float, default=60.0)
    parser.add_argument("--silence", type=int, default=120)
    parser.add_argument("--wall", type=int, default=1200)
    parser.add_argument("--report", action="store_true", help="play nothing, read what is there")
    options = parser.parse_args(args)
    options.extra = extra
    options.out = options.out.resolve()
    options.out.mkdir(parents=True, exist_ok=True)
    if options.report:
        return write_report(options.out)

    # As matrix.py does: two engine threads are enough for a server with no window.
    override = ROOT / "override.cfg"
    if not override.exists():
        override.write_text("[threading]\n\nworker_pool/max_threads=2\n")
        atexit.register(override.unlink, missing_ok=True)
        signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))

    wanted = []
    for seed in seeds_of(options.seeds):
        for players in options.players:
            for skill in options.skills:
                wanted.append(("p%d_%s" % (players, skill), seed,
                               ["--team=%s" % ",".join(team(players, seed)), "--skill=%s" % skill]))
    started = time.time()
    with ThreadPoolExecutor(max_workers=max(1, options.jobs)) as pool:
        list(pool.map(lambda job: play(options, *job), wanted))
    print("%d runs in %.0f min" % (len(wanted), (time.time() - started) / 60))
    return write_report(options.out)


if __name__ == "__main__":
    sys.exit(main())
