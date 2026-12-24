#!/usr/bin/env python3
"""Gives the repositories of the example mods the GitHub topics they are found by: direction-down-mod, which puts a
mod on the list of mods, and the "tags" of its mod.json.

    python3 tools/mod_topics.py [mod id ...]            says which calls it would make
    python3 tools/mod_topics.py --apply [mod id ...]    makes them

A call replaces every topic the repository has. It signs in as GH_TOKEN, or else as the account of `gh` that owns the
repository (`gh auth token --user <owner>`), whichever account is the active one.
"""

import json
import os
import shlex
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.path.join(ROOT, "mods_src")
TOPIC = "direction-down-mod"


def calls(chosen):
    """[(owner, argv of gh)] of the mods of mods_src that name a `repo`."""
    out = []
    for mod in sorted(os.listdir(SOURCE)):
        path = os.path.join(SOURCE, mod, "mod.json")
        if not os.path.exists(path) or (chosen and mod not in chosen):
            continue
        with open(path, encoding="utf-8") as f:
            info = json.load(f)
        if not info.get("repo"):
            print("%s: no `repo` in its mod.json, left out" % mod, file=sys.stderr)
            continue
        argv = ["gh", "api", "-X", "PUT", "repos/%s/topics" % info["repo"]]
        for topic in [TOPIC] + [t for t in info.get("tags", []) if t != TOPIC]:
            argv += ["-f", "names[]=" + topic]
        out.append((info["repo"].split("/")[0], argv))
    return out


def token_of(owner):
    if os.environ.get("GH_TOKEN"):
        return os.environ["GH_TOKEN"]
    return subprocess.run(["gh", "auth", "token", "--user", owner], check=True, capture_output=True,
                          text=True).stdout.strip()


def main():
    words = sys.argv[1:]
    apply = "--apply" in words
    chosen = [w for w in words if w != "--apply"]
    if any(w.startswith("-") for w in chosen):
        sys.exit("usage: tools/mod_topics.py [--apply] [mod id ...]")
    made = calls(chosen)
    if not made:
        sys.exit("mod_topics: no such mod")
    for owner, argv in made:
        print(" ".join(shlex.quote(a) for a in argv))
        if apply:
            subprocess.run(argv, check=True, env={**os.environ, "GH_TOKEN": token_of(owner)},
                           stdout=subprocess.DEVNULL)
    print("%d repositories%s" % (len(made), " given their topics" if apply else ": nothing changed, --apply does it"),
          file=sys.stderr)


if __name__ == "__main__":
    main()
