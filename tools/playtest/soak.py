#!/usr/bin/env python3
"""Hours of real runs: a dedicated server and up to 8 bot clients over the network on this machine.

The server has a director beside it (soak_director.gd) that pushes the runs on: both planets round and round, their
bosses, the way off, the ship, all heroes, the packs, difficulties and modifiers, 1, 4 and 8 players, players who
join, leave and are lost mid-run, and once a saved run that the server is restarted on. This script starts and stops
the processes as the director says, and at the end reads the logs and the director's records into OUT/summary.md.

    python3 tools/playtest/soak.py OUT [--minutes 180] [--port 28400] [--no-restart] [--summary-only] [--nice 5]

Run it from a copy of the project if the sources may change meanwhile (clients are started all through the run).
Each process has a HOME of its own under OUT, so nothing of the real user:// is read or written. Under nice, the
clients lower than the server, so that on a busy machine it is the bots that wait.
Script errors are the point: exit code 1 if there is one, or a finding of the director, or a tick past --max-tick.
"""
import argparse
import atexit
import json
import os
import re
import signal
import subprocess
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GODOT = os.environ.get("GODOT", "/Applications/Godot.app/Contents/MacOS/Godot")
ERRORS = re.compile(r"SCRIPT ERROR|Parse Error|^ERROR:|USER ERROR|handle_crash|Program crashed")
NORMAL = ("combat",)


class Soak:
    def __init__(self, options):
        self.options = options
        self.out = options.out.resolve()
        self.logs = self.out / "logs"
        self.logs.mkdir(parents=True, exist_ok=True)
        self.clients = {}  # name -> (Popen, log file)
        self.server = None
        self.segment = 0
        self.run = 0
        self.started = time.time()
        self.spawns = 0

    def home(self, name):
        home = self.out / "home" / name
        home.mkdir(parents=True, exist_ok=True)
        return {**os.environ, "HOME": str(home)}

    def godot(self, script, args, name, engine=()):
        nice = self.options.nice if name == "server" else self.options.client_nice
        command = ["nice", "-n", str(nice), GODOT, "--headless", *engine, "--path", str(ROOT),
                   "--script", "res://tools/playtest/%s" % script, "--", *args]
        return command, self.home(name)

    def spawn(self, name, character):
        self.kill(name)
        self.spawns += 1
        log = open(self.logs / ("client_%s_%d.log" % (name, self.spawns)), "w")
        control = self.out / "control" / name
        control.parent.mkdir(exist_ok=True)
        control.unlink(missing_ok=True)
        command, env = self.godot("soak_client.gd", ["--connect=127.0.0.1:%d" % self.options.port, "--bot",
                                  "--name=%s" % name, "--character=%s" % character, "--soak-leave=%s" % control],
                                  name, ["--max-fps", "30"])
        self.clients[name] = (subprocess.Popen(command, stdout=log, stderr=subprocess.STDOUT, env=env,
                                               stdin=subprocess.DEVNULL), log)

    def leave(self, name):
        if name in self.clients:
            (self.out / "control" / name).touch()
            process, _ = self.clients[name]
            threading.Timer(15.0, lambda: process.poll() is None and process.kill()).start()

    def kill(self, name):
        entry = self.clients.pop(name, None)
        if entry:
            if entry[0].poll() is None:
                entry[0].kill()
                entry[0].wait()
            entry[1].close()

    def stop(self):
        for name in list(self.clients):
            self.kill(name)
        if self.server and self.server.poll() is None:
            self.server.terminate()
            try:
                self.server.wait(10)
            except subprocess.TimeoutExpired:
                self.server.kill()

    def sample_memory(self):
        """The resident memory of every process, one line each, every 30 s."""
        with open(self.out / "rss.csv", "a") as out:
            while True:
                time.sleep(30)
                pids = {"server": self.server.pid if self.server else 0}
                pids.update({name: entry[0].pid for name, entry in list(self.clients.items())})
                for name, pid in pids.items():
                    got = subprocess.run(["ps", "-o", "rss=", "-o", "time=", "-p", str(pid)], capture_output=True,
                                         text=True).stdout.split()
                    if len(got) == 2:
                        out.write("%d,%d,%s,%d,%s\n" % (time.time() - self.started, self.segment, name, int(got[0]), got[1]))
                # The load of the machine beside them: a long tick on a crowded machine says little.
                out.write("%d,%d,load,%d,0\n" % (time.time() - self.started, self.segment, round(os.getloadavg()[0])))
                out.flush()

    def serve(self, extra):
        """One server process from start to end; returns what made it stop."""
        args = ["--server", "--port=%d" % self.options.port, "--tick-budget=0", "--lobby-countdown=1",
                "--no-announce", "--max-players=8", "--seed=%d" % (1000 + self.segment),
                "--run-save=%s" % (self.out / "saved_run.json"), "--soak-out=%s" % self.out,
                "--soak-segment=%d" % self.segment, "--soak-run=%d" % self.run] + extra
        left = self.options.minutes - (time.time() - self.started) / 60.0
        args.append("--soak-minutes=%.2f" % max(left, 0.5))
        command, env = self.godot("soak_server.gd", args, "server")
        self.server = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env,
                                       stdin=subprocess.DEVNULL, text=True, errors="replace")
        why = "ended"
        with open(self.logs / ("server_%d.log" % self.segment), "w") as log:
            for line in self.server.stdout:
                log.write(line)
                log.flush()
                if "Failed to load script" in line:
                    print("soak: the server's director did not load")
                    self.options.minutes = 0.0
                    self.server.terminate()
                words = line.split()
                if words[:1] != ["[soak]"] or len(words) < 2:
                    continue
                if words[1] == "spawn":
                    self.spawn(words[2], words[3])
                elif words[1] == "leave":
                    self.leave(words[2])
                elif words[1] == "kill":
                    self.kill(words[2])
                elif words[1] == "restart":
                    why, self.run = "restart", int(words[2])
        code = self.server.wait()
        if code != 0:
            why = "crashed (%d)" % code
        for name in list(self.clients):
            self.kill(name)
        return why

    def play(self):
        for sig in (signal.SIGINT, signal.SIGTERM):
            signal.signal(sig, lambda *_: sys.exit(130))
        atexit.register(self.stop)
        subprocess.run([GODOT, "--headless", "--path", str(ROOT), "--import"], stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL, check=False, env=self.home("import"))
        threading.Thread(target=self.sample_memory, daemon=True).start()
        extra = [] if self.options.no_restart else ["--soak-restart"]
        while True:
            why = self.serve(extra)
            print("soak: server %d %s after %.1f min" % (self.segment, why, (time.time() - self.started) / 60))
            self.segment += 1
            left = self.options.minutes - (time.time() - self.started) / 60.0
            if why == "restart":
                extra = ["--continue"]
            elif left < 2.0 or self.segment > 5:
                break
            else:
                extra = []


def percentile(hist, bucket, share):
    total = sum(hist)
    if total == 0:
        return 0.0
    seen = 0
    for i, n in enumerate(hist):
        seen += n
        if seen >= total * share:
            return (i + 1) * bucket
    return len(hist) * bucket


def summary(out: Path, max_tick: float) -> int:
    lines = ["# Soak run", ""]
    bad = []
    errors = {}
    for log in sorted((out / "logs").glob("*.log")):
        with open(log, errors="replace") as text:
            rows = text.readlines()
        for i, row in enumerate(rows):
            if ERRORS.search(row):
                key = re.sub(r"\d+", "N", row.strip())[:200]
                entry = errors.setdefault(key, [0, log.name, "".join(rows[i:i + 4]).strip()])
                entry[0] += 1
            elif "FINDING" in row:
                bad.append(row.strip())
    stats = [json.loads(f.read_text()) for f in sorted(out.glob("stats_*.json"))]
    wall = sum(s["wall"] for s in stats)
    lines.append("%.0f min in %d server processes, %d runs." % (wall / 60, len(stats), max([s["runs"] for s in stats] or [0]) + 1))
    lines += ["", "## Ticks (ms, the whole physics frame of the server)", "",
              "| Phase | ticks | mean | p50 | p99 | p99.9 | worst | over 12 | over 33 |", "|---|---|---|---|---|---|---|---|---|"]
    phases = {}
    worst = []
    for s in stats:
        for name, p in s["phases"].items():
            a = phases.setdefault(name, {"count": 0, "sum": 0.0, "max": 0.0, "over12": 0, "over33": 0, "hist": None})
            a["count"] += p["count"]
            a["sum"] += p["mean"] * p["count"]
            a["max"] = max(a["max"], p["max"])
            a["over12"] += p["over12"]
            a["over33"] += p["over33"]
            a["hist"] = p["hist"] if a["hist"] is None else [x + y for x, y in zip(a["hist"], p["hist"])]
            worst += [{**w, "phase": name} for w in p["worst"]]
    bucket = stats[0]["bucket"] if stats else 0.1
    for name, a in sorted(phases.items(), key=lambda kv: -kv[1]["count"]):
        lines.append("| %s | %d | %.2f | %.1f | %.1f | %.1f | %.1f | %d | %d |" % (name, a["count"], a["sum"] / max(a["count"], 1),
                     percentile(a["hist"], bucket, 0.5), percentile(a["hist"], bucket, 0.99), percentile(a["hist"], bucket, 0.999),
                     a["max"], a["over12"], a["over33"]))
    worst.sort(key=lambda w: -w["ms"])
    lines += ["", "## Worst ticks", "", "| ms | phase | run/stage | enemies | players | kills | spawned | what | sections |",
              "|---|---|---|---|---|---|---|---|---|"]
    for w in worst[:25]:
        lines.append("| %.1f | %s | %d/%d | %d | %d | %d | %d | %s | %s |" % (w["ms"], w["phase"], w["run"], w["stage"],
                     w["enemies"], w["players"], w["kills"], w["spawned"], w["did"],
                     " ".join("%s %.1f" % kv for kv in sorted(w["sections"].items(), key=lambda kv: -kv[1])[:4])))
    gaps = sorted((g for s in stats for g in s["gaps"]), key=lambda g: -g["ms"])
    lines += ["", "## Gaps between ticks over 60 ms: %d" % len(gaps), ""]
    lines += ["- %.0f ms (%s %s, at %.0f s)" % (g["ms"], g["phase"], g["did"], g["wall"]) for g in gaps[:15]]
    lines += ["", "## Memory (server, the first and last sample of each process)", ""]
    for f in sorted(out.glob("memory_*.csv")):
        rows = f.read_text().splitlines()
        if len(rows) > 2:
            head = rows[0].split(",")
            lines.append("`%s`: %d samples" % (f.name, len(rows) - 1))
            for name in ("static_mb", "objects", "nodes", "orphans", "resources", "hook_handlers", "world_nodes", "enemy_slots"):
                col = head.index(name)
                values = [float(r.split(",")[col]) for r in rows[1:]]
                tail = values[len(values) // 2:]
                lines.append("- %s: first %g, median of the second half %g, most %g, last %g" % (
                    name, values[0], sorted(tail)[len(tail) // 2], max(values), values[-1]))
    rss = out / "rss.csv"
    if rss.exists():
        by = {}
        load = []
        for row in rss.read_text().splitlines():
            _, segment, name, kb, _ = row.split(",", 4)
            if name == "load":
                load.append(int(kb))
            else:
                by.setdefault((int(segment), name), []).append(int(kb) / 1024)
        for (segment, name), v in sorted(by.items()):
            # The server, and the clients that lived long enough to show whether they grow (10 minutes).
            if name == "server" or len(v) >= 20:
                lines.append("- %s, process %d, resident MB: first %.0f, most %.0f, last %.0f" % (name, segment, v[0], max(v), v[-1]))
        if load:
            lines.append("- load average of the machine meanwhile: least %d, median %d, most %d" % (
                min(load), sorted(load)[len(load) // 2], max(load)))
    lines += ["", "## Script errors and engine errors: %d kinds" % len(errors), ""]
    for key, (n, log, text) in sorted(errors.items(), key=lambda kv: -kv[1][0]):
        lines += ["%d times, first in %s:" % (n, log), "```", text, "```"]
    findings = bad + [f for s in stats for f in s["findings"]]
    lines += ["", "## Findings of the director: %d" % len(set(findings)), ""] + ["- " + f for f in sorted(set(findings))]
    (out / "summary.md").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))
    normal = max([phases[n]["max"] for n in NORMAL if n in phases] or [0.0])
    return 1 if errors or findings or normal > max_tick else 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("out", type=Path)
    parser.add_argument("--minutes", type=float, default=180.0)
    parser.add_argument("--port", type=int, default=28400)
    parser.add_argument("--nice", type=int, default=5, help="niceness of the server")
    parser.add_argument("--client-nice", type=int, default=10)
    parser.add_argument("--max-tick", type=float, default=33.3, help="ms a tick of ordinary combat may take")
    parser.add_argument("--no-restart", action="store_true", help="skip the restart on a saved run")
    parser.add_argument("--summary-only", action="store_true")
    options = parser.parse_args()
    if not options.summary_only:
        soak = Soak(options)
        soak.play()
        soak.stop()
    return summary(options.out.resolve(), options.max_tick)


if __name__ == "__main__":
    sys.exit(main())
