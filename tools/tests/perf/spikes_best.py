#!/usr/bin/env python3
"""The ticks of several runs of the spikes profile (--out=FILE), side by side.

Every run of one version does the same work tick by tick, so the least time a tick took over the runs is what the
work costs, and what is above it is the machine. Prints mean, 99th percentile and worst of those by part, and where
the longest ticks went (the sections of the fastest run of that tick).

    python3 tools/tests/perf/spikes_best.py [--worst=N] run1.csv run2.csv run3.csv
"""
import sys


def read(path):
    parts = {}
    with open(path) as file:
        for line in file:
            part, ms, sections = line.rstrip("\n").split(",", 2)
            parts.setdefault(part, []).append((float(ms), sections))
    return parts


worst = 0
paths = []
for arg in sys.argv[1:]:
    if arg.startswith("--worst="):
        worst = int(arg.split("=")[1])
    else:
        paths.append(arg)
runs = [read(path) for path in paths]
if not runs:
    sys.exit(__doc__)
print("%-24s %6s %8s %8s %8s %8s %8s" % ("part", "ticks", "mean", "p99", "worst", "over 12", "over 33"))
longest = []
for part, first in runs[0].items():
    best = [min(run[part][i] for run in runs) for i in range(len(first))]
    ticks = [ms for ms, _ in best]
    ordered = sorted(ticks)
    longest += [(ms, part, i, sections) for i, (ms, sections) in enumerate(best)]
    print("%-24s %6d %8.2f %8.2f %8.2f %8d %8d" % (
        part, len(ticks), sum(ticks) / len(ticks), ordered[min(int(len(ticks) * 0.99), len(ticks) - 1)], ordered[-1],
        sum(t > 12.0 for t in ticks), sum(t > 33.0 for t in ticks)))
for ms, part, i, sections in sorted(longest, reverse=True)[:worst]:
    print("%8.2f %s tick %d: %s" % (ms, part, i, sections.replace(";", " ")))
