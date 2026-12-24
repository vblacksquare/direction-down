"""The tables of cost_ab.sh: what <what> <results folder> wrote, old against new."""
import pathlib
import re
import statistics
import sys

what, out = sys.argv[1], pathlib.Path(sys.argv[2])
PRESET = re.compile(r"\[cost\] preset (\S+) (\S+) (\S+) gpu ([\d.]+) .* draws (\d+)\+(\d+) tris ([\d.]+)\+([\d.]+)")
VIEW = re.compile(r"\[cost\] view (\S+) (\S+) .* draws (\d+)\+(\d+) tris ([\d.]+)\+([\d.]+) M nodes (\d+)")


def lines(version, pattern):
    for path in sorted(out.glob(version + "_*.txt")):
        fight = "fight" in path.name
        for line in path.read_text(errors="replace").splitlines():
            found = pattern.match(line)
            if found:
                yield fight, found.groups()


def presets():
    seen = {}
    for version in ("old", "new"):
        for fight, (planet, view, preset, gpu, draws, shadow, tris, shadow_tris) in lines(version, PRESET):
            row = seen.setdefault((planet, view + (" fight" if fight else ""), preset), {})
            row.setdefault(version, []).append((float(gpu), int(draws), int(shadow), float(tris), float(shadow_tris)))
    return seen


if what in ("1080", "1440"):
    seen = presets()
    print("| view | preset | old ms | new ms | change | old spread | new spread |")
    print("|---|---|---:|---:|---:|---:|---:|")
    totals = {}
    for (planet, view, preset), row in sorted(seen.items()):
        if "old" not in row or "new" not in row:
            continue
        old, new = [r[0] for r in row["old"]], [r[0] for r in row["new"]]
        a, b = statistics.median(old), statistics.median(new)
        totals.setdefault(preset, []).append((a, b))
        print(f"| {planet} {view} | {preset} | {a:.2f} | {b:.2f} | {100 * (b - a) / a:+.0f}% | "
              f"{min(old):.2f}..{max(old):.2f} | {min(new):.2f}..{max(new):.2f} |")
    print()
    mean = {p: (statistics.mean(a for a, _ in v), statistics.mean(b for _, b in v)) for p, v in totals.items()}
    for preset, (a, b) in mean.items():
        print(f"mean of the views, {preset}: {a:.2f} -> {b:.2f} ms ({100 * (b - a) / a:+.0f}%)")
    if "low" in mean and "high" in mean:
        print(f"low is {mean['low'][1] / mean['high'][1]:.2f} of high now ({mean['low'][0] / mean['high'][0]:.2f} before)")
elif what == "counts":
    views = {}
    for version in ("old", "new"):
        for _, (planet, view, draws, shadow, tris, shadow_tris, nodes) in lines(version, VIEW):
            views.setdefault((planet, view), {})[version] = (int(draws), int(shadow), float(tris), float(shadow_tris),
                                                             int(nodes))
    print("| view (high) | draw calls | shadow draws | triangles, M | shadow triangles, M | nodes |")
    print("|---|---:|---:|---:|---:|---:|")
    sums = {"old": [0] * 5, "new": [0] * 5}
    for key, row in views.items():
        if "old" not in row or "new" not in row:
            continue
        cells = " | ".join(f"{a:g} → {b:g}" for a, b in zip(row["old"], row["new"]))
        print(f"| {key[0]} {key[1]} | {cells} |")
        for version in sums:
            sums[version] = [s + v for s, v in zip(sums[version], row[version])]
    count = sum(1 for row in views.values() if len(row) == 2) or 1
    print("| **mean** | " + " | ".join(
        f"{a / count:.3g} → {b / count:.3g}" for a, b in zip(sums["old"], sums["new"])) + " |")
    print()
    print("| view | preset | draw calls | shadow draws | triangles, M |")
    print("|---|---|---:|---:|---:|")
    for (planet, view, preset), row in sorted(presets().items()):
        if "old" in row and "new" in row:
            a, b = row["old"][0], row["new"][0]
            print(f"| {planet} {view} | {preset} | {a[1]} → {b[1]} | {a[2]} → {b[2]} | {a[3]:.2f} → {b[3]:.2f} |")
elif what == "match":
    ms = {"old": {}, "new": {}}
    for version in ms:
        for path in sorted(out.glob(version + "_match_*.txt")):
            for line in path.read_text(errors="replace").splitlines():
                found = re.match(r"\[match\] script (.+?)\s+([\d.]+) ms/frame", line)
                total = re.match(r"\[match\] scripts total ([\d.]+)", line)
                if found:
                    ms[version].setdefault(found[1], []).append(float(found[2]))
                elif total:
                    ms[version].setdefault("all scripts", []).append(float(total[1]))
    print("| script, ms a frame, best of the turns | old | new |")
    print("|---|---:|---:|")
    for name in sorted(ms["old"], key=lambda n: -min(ms["old"][n])):
        new = f"{min(ms['new'][name]):.2f}" if name in ms["new"] else "-"
        print(f"| {name} | {min(ms['old'][name]):.2f} | {new} |")
