#!/usr/bin/env python3
"""Weighs every card against the others: the same seeds are played with three copies of it in hand from the start,
and without it. A short run on one planet, so that the card is most of what differs.

    python3 tools/playtest/cards.py OUT --from RECORDS [--team spearman] [--copies 3] [--seeds 8] [--jobs 4]
    python3 tools/playtest/cards.py OUT --table

The enemies the hero meets are what limits the damage of an ordinary run; for a bench of damage make them
tough and soft-handed: --extra="--dials=enemy_health:4,enemy_damage:0.3".

--from: a folder of records (tools/playtest/matrix.py) whose heroes' cards are the ones to weigh; or name them with
--cards a,b,c. The pairs of cards "a+b" are given together.
"""
import argparse
import atexit
import json
import signal
import statistics
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from matrix import ROOT, play
from report import table


def cards_of(folder: Path) -> dict:
    out = {}
    for path in folder.glob("*.jsonl"):
        for hero in json.loads(path.read_text())["heroes"]:
            for card, (_, pack, rarity) in hero["cards"].items():
                if pack != "innate":
                    out[card] = (pack, rarity)
    return out


def measures(record: dict, name: str = "") -> dict:
    """`name`: the card given, or a pair of them "a+b"; "own" is what the end screen would credit to it."""
    ttk_n = sum(n for n, _ in record["ttk"].values())
    ttk_s = sum(s for _, s in record["ttk"].values())
    minutes = max(record["time"] / 60.0, 0.1)
    return {
        "dps": sum(record["dealt"].values()) / record["time"],
        "kills": sum(s["kills"] for s in record["stages"]) / minutes,
        "ttk": ttk_s / max(ttk_n, 1),
        "taken": sum(record["taken"].values()) / minutes,
        "own": sum(hero["dealt"].get(card, 0.0) for hero in record["heroes"] for card in name.split("+")) / record["time"],
        "died": 1.0 if record["outcome"] == "dead" else 0.0,
    }


def show(out: Path) -> None:
    runs = {}
    for path in out.glob("*.jsonl"):
        name, seed = path.stem.rsplit("_", 1)
        runs.setdefault(name, {})[int(seed)] = measures(json.loads(path.read_text()), name)
    base = runs.pop("base", None)
    if not base:
        print("no baseline")
        return
    info = json.loads((out / "cards.info").read_text()) if (out / "cards.info").exists() else {}
    rows = []
    for card, seeds in runs.items():
        common = [s for s in seeds if s in base]
        if not common:
            continue
        ratio = {}
        for key in ["dps", "kills", "ttk", "taken"]:
            ratio[key] = (sum(seeds[s][key] for s in common) + 1e-9) / (sum(base[s][key] for s in common) + 1e-9)
        died = sum(seeds[s]["died"] for s in common) - sum(base[s]["died"] for s in common)
        own = sum(seeds[s]["own"] for s in common) / len(common)
        pack, rarity = info.get(card, ["-", "-"])
        rows.append([card, pack, rarity, len(common), "%.2f" % ratio["dps"], "%.2f" % ratio["kills"],
                     "%.2f" % ratio["ttk"], "%.2f" % ratio["taken"], "%+d" % died, "%.1f" % own])
    rows.sort(key=lambda r: (r[2], -float(r[4])))
    table(["card", "pack", "rarity", "seeds", "damage", "kills", "time to kill", "damage taken", "deaths",
           "its own damage a second"], rows)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("out", type=Path)
    parser.add_argument("--from", dest="source", type=Path)
    parser.add_argument("--cards")
    parser.add_argument("--team", default="spearman")
    parser.add_argument("--copies", type=int, default=3)
    parser.add_argument("--seeds", type=int, default=8)
    parser.add_argument("--minutes", type=float, default=7.0)
    parser.add_argument("--jobs", type=int, default=4)
    parser.add_argument("--extra", default="", help="more arguments for every run, as one quoted string")
    parser.add_argument("--pairs", help="pairs a+b,c+d to weigh besides the cards")
    parser.add_argument("--table", action="store_true")
    options = parser.parse_args()
    options.out = options.out.resolve()
    if options.table:
        show(options.out)
        return 0
    options.out.mkdir(parents=True, exist_ok=True)
    override = ROOT / "override.cfg"
    if not override.exists():
        override.write_text("[threading]\n\nworker_pool/max_threads=2\n")
        atexit.register(override.unlink)
        signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))

    known = cards_of(options.source) if options.source else {}
    wanted = options.cards.split(",") if options.cards else sorted(known)
    if options.pairs:
        wanted += options.pairs.split(",")
    (options.out / "cards.info").write_text(json.dumps({card: list(known[card]) for card in known}))
    jobs = []
    for seed in range(1, options.seeds + 1):
        common = ["--team=%s" % options.team, "--minutes=%s" % options.minutes, "--planets=1"] + options.extra.split()
        jobs.append(("base", seed, common))
        for card in wanted:
            give = ",".join("%s:%d" % (one, options.copies) for one in card.split("+"))
            jobs.append((card, seed, common + ["--give=%s" % give]))
    started = time.time()
    with ThreadPoolExecutor(max_workers=max(1, options.jobs)) as pool:
        for i, _ in enumerate(pool.map(lambda j: play(options.out, j[0], j[1], j[2]), jobs), 1):
            if i % 50 == 0:
                print("%d/%d, %.0f min" % (i, len(jobs), (time.time() - started) / 60), flush=True)
    show(options.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
