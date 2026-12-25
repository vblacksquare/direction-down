#!/usr/bin/env python3
"""Tables out of playtest records (tools/playtest/matrix.py).

    python3 tools/playtest/report.py OUT [--table runs|stages|minutes|sources|cards|objects ...] [--set PREFIX ...]

Runs are grouped by the experiment's name (the record's file name without its seed). --set keeps only the
experiments that start with one of the prefixes; --merge puts everything that is kept into one group.
"""
import argparse
import json
import statistics
import sys
from collections import Counter, defaultdict
from pathlib import Path


def load(folder: Path, prefixes, merge: bool):
    groups = defaultdict(list)
    for path in sorted(folder.glob("*.jsonl")):
        name = path.stem.rsplit("_", 1)[0]
        if prefixes and not any(name.startswith(p) for p in prefixes):
            continue
        text = path.read_text().strip()
        if text:
            groups["+".join(prefixes or ["all"]) if merge else name].append(json.loads(text))
    return groups


def median(values, default=0.0):
    values = list(values)
    return statistics.median(values) if values else default


def quartiles(values):
    values = sorted(values)
    if not values:
        return "-"
    pick = lambda q: values[min(int(q * len(values)), len(values) - 1)]
    return "%.0f/%.0f/%.0f" % (pick(0.25), pick(0.5), pick(0.75))


def table(header, rows):
    print("| " + " | ".join(header) + " |")
    print("|" + "---|" * len(header))
    for row in rows:
        print("| " + " | ".join(str(c) for c in row) + " |")
    print()


def cause(death):
    by = death["by"]
    return "boss: %s" % by if death["boss"] in ("arriving", "fight") else by


def runs(groups):
    rows = []
    for name, data in groups.items():
        ends = Counter(r["outcome"] for r in data)
        first = Counter()
        for r in data:
            if r["outcome"] == "dead" and r["deaths"]:
                first[cause(r["deaths"][-1])] += 1
        rows.append([name, len(data), " ".join("%s %d" % e for e in ends.most_common()),
                     quartiles(r["time"] / 60 for r in data), "%.1f" % (sum(r["cleared"] for r in data) / len(data)),
                     "%d%%" % (100 * sum(r["cleared"] >= 1 for r in data) / len(data)),
                     "%d%%" % (100 * sum(r["cleared"] >= 3 for r in data) / len(data)),
                     "%.1f" % median(len(r["deaths"]) for r in data),
                     ", ".join("%s %d" % e for e in first.most_common(3))])
    table(["group", "runs", "ends", "minutes q1/med/q3", "planets (mean)", "cleared 1+", "cleared 3+", "deaths",
           "the last death by"], rows)


def stages(groups):
    for name, data in groups.items():
        print("### %s\n" % name)
        by_stage = defaultdict(list)
        for r in data:
            heroes = len(r["team"])
            for i, s in enumerate(r["stages"]):
                end = r["stages"][i + 1]["start"] if i + 1 < len(r["stages"]) else r["time"]
                by_stage[s["stage"]].append((s, end, r, heroes))
        rows = []
        for n, entries in sorted(by_stage.items()):
            done = [e for e in entries if e[0].get("boss_dead")]
            passed = [e for e in entries if any(t["stage"] > n for t in e[2]["stages"])]
            rows.append([n + 1, len(entries), "%d%%" % (100 * len(passed) / len(entries)),
                         "%.1f" % median((e[1] - e[0]["start"]) / 60 for e in passed),
                         "%.1f" % median((e[0]["boss_called"] - e[0]["start"]) / 60 for e in entries if e[0].get("boss_called")),
                         "%.0f" % median(e[0]["boss_dead"] - e[0]["boss_called"] for e in done if e[0].get("boss_called")),
                         "%.2f" % median(e[0]["difficulty_start"] for e in entries),
                         "%.0f" % median(e[0]["kills"] / max((e[1] - e[0]["start"]) / 60, 0.1) for e in entries),
                         "%.0f" % median(e[0]["taken"] / e[3] / max((e[1] - e[0]["start"]) / 60, 0.1) for e in entries),
                         "%.2f" % (sum(e[0]["deaths"] for e in entries) / sum(e[3] for e in entries))])
        table(["planet", "reached", "passed", "minutes (if passed)", "boss called at min", "boss fight s",
               "difficulty at start", "kills/min", "damage taken/min/hero", "deaths per hero"], rows)


def minutes(groups):
    for name, data in groups.items():
        print("### %s\n" % name)
        by_minute = defaultdict(list)
        for r in data:
            heroes = len(r["team"])
            for m in r["minutes"]:
                by_minute[m["minute"]].append((m, heroes))
        rows = []
        for n, entries in sorted(by_minute.items()):
            if n > 12 and n % 5 != 0 or len(entries) < 3:
                continue
            get = lambda key: median(e[0][key] for e in entries)
            ttk = [e[0]["ttk"] for e in entries if e[0]["ttk"] >= 0]
            rows.append([n + 1, len(entries), "%.2f" % get("difficulty"), "%.0f%%" % (100 * get("health")),
                         "%.1f" % get("cards"), "%.0f" % median(e[0].get("level", 1) for e in entries), "%.0f" % get("held"), "%.0f" % get("enemies"), "%.0f" % get("kills"),
                         "%.2f" % median(ttk),
                         "%.0f" % median(sum(e[0]["taken"].values()) / e[1] for e in entries),
                         "%.0f" % median(sum(e[0]["dealt"].values()) / e[1] / 60 for e in entries)])
        table(["minute", "runs", "difficulty", "health", "cards", "level", "gold held", "enemies", "kills", "ttk s",
               "taken/min/hero", "dps/hero"], rows)


def sources(groups):
    for name, data in groups.items():
        print("### %s\n" % name)
        for key, title in [("dealt", "damage dealt by source"), ("taken", "damage taken by source")]:
            total = Counter()
            for r in data:
                total.update(r[key])
            whole = sum(total.values()) or 1
            table([title, "share"], [[k, "%.1f%%" % (100 * v / whole)] for k, v in total.most_common(14)])
        ttk = defaultdict(lambda: [0, 0.0])
        for r in data:
            for enemy, (count, seconds) in r["ttk"].items():
                ttk[enemy][0] += count
                ttk[enemy][1] += seconds
        table(["enemy", "killed", "seconds from first blow (mean)"],
              [[e, c, "%.2f" % (s / c)] for e, (c, s) in sorted(ttk.items(), key=lambda x: -x[1][0])])


def cards(groups):
    for name, data in groups.items():
        print("### %s\n" % name)
        copies = Counter()
        holders = Counter()
        info = {}
        dealt = Counter()
        hero_runs = 0
        for r in data:
            dealt.update(r["dealt"])
            for hero in r["heroes"]:
                hero_runs += 1
                for card, (n, pack, rarity) in hero["cards"].items():
                    copies[card] += n
                    holders[card] += 1
                    info[card] = (pack, rarity)
        whole = sum(dealt.values()) or 1
        rows = [[card, info[card][0], info[card][1], "%.0f%%" % (100 * holders[card] / hero_runs),
                 "%.2f" % (copies[card] / hero_runs), "%.1f%%" % (100 * dealt.get(card, 0) / whole)]
                for card, _ in copies.most_common()]
        table(["card", "pack", "rarity", "held by", "copies per hero", "share of all damage"], rows)
        packs = Counter()
        for card, n in copies.items():
            packs[info[card][0]] += n
        table(["pack", "share of cards held"],
              [[k, "%.0f%%" % (100 * v / max(sum(packs.values()), 1))] for k, v in packs.most_common()])


def objects(groups):
    for name, data in groups.items():
        print("### %s\n" % name)
        used = Counter()
        camps = Counter()
        planets = 0
        spent = 0.0
        earned = 0.0
        for r in data:
            used.update(r["objects"])
            camps.update(r["camps"])
            planets += len(r["stages"])
            spent += sum(m["spent"] for m in r["minutes"])
            earned += sum(m["gold"] for m in r["minutes"])
        table(["object", "uses per planet visited"], [[k, "%.2f" % (v / planets)] for k, v in used.most_common()])
        table(["camp", "cleared per planet visited"], [[k, "%.2f" % (v / planets)] for k, v in camps.most_common()])
        print("Gold: earned %.0f, spent %.0f (%.0f%%).\n" % (earned, spent, 100 * spent / max(earned, 1)))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("out", type=Path)
    parser.add_argument("--table", nargs="*", default=["runs"])
    parser.add_argument("--set", nargs="*")
    parser.add_argument("--merge", action="store_true")
    options = parser.parse_args()
    groups = load(options.out, options.set, options.merge)
    if not groups:
        print("no records in %s" % options.out)
        return 1
    makers = {"runs": runs, "stages": stages, "minutes": minutes, "sources": sources, "cards": cards, "objects": objects}
    for name in options.table:
        makers[name](groups)
    return 0


if __name__ == "__main__":
    sys.exit(main())
