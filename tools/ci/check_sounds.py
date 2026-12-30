#!/usr/bin/env python3
"""Stops at a sound nobody knows the origin of. The repository is public, so every sound in it is handed on as a file.

    python3 tools/ci/check_sounds.py        (exits with 1 and names them)

A sound has to come from a recipe in tools/sounds/, a function under @sound or a line of a script's MAKES table (the
recordings are in the public domain, tools/sounds/recordings.tsv), or from the music, which is our own: a piece kept among
the sounds is in the MAKES table of its script in tools/music/. Mods keep theirs in mods_src/.
"""

import ast
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
AUDIO = (".wav", ".ogg", ".mp3", ".flac")
SOUNDS = "mods/core/sounds/"
# A planet may keep its own beside its other files.
PLANET = re.compile(r"mods/core/level/\w+/sounds/")
OWN = (SOUNDS + "music/", "mods_src/")


def recipes():
    """The names of the sounds that have a recipe."""
    out = set()
    folders = [os.path.join(ROOT, "tools", x) for x in ("sounds", "music")]
    for path in sorted(os.path.join(folder, file) for folder in folders for file in os.listdir(folder)):
        if not path.endswith(".py"):
            continue
        with open(path, encoding="utf-8") as f:
            body = ast.parse(f.read()).body
        for node in body:
            if isinstance(node, ast.FunctionDef) and any(
                    getattr(d.func if isinstance(d, ast.Call) else d, "id", "") == "sound" for d in node.decorator_list):
                out.add(node.name)
            # A script that writes its files without the kit names them in a table of its own.
            if isinstance(node, ast.Assign) and [getattr(x, "id", "") for x in node.targets] == ["MAKES"]:
                out.update(ast.literal_eval(key) for key in node.value.keys)
    return out


def main():
    files = subprocess.run(["git", "-C", ROOT, "ls-files", "-z"], check=True, capture_output=True, text=True).stdout
    known, unknown, count = recipes(), [], 0
    for path in files.split("\0"):
        if not path.lower().endswith(AUDIO):
            continue
        count += 1
        if path.startswith(OWN):
            continue
        name = os.path.splitext(os.path.basename(path))[0]
        if not (path.startswith(SOUNDS) or PLANET.match(path)) or not {name, re.sub(r"_loop$", "", name), re.sub(r"_\d+$", "", name)} & known:
            unknown.append(path)
    if unknown:
        sys.exit("check_sounds: no recipe says where these come from:\n  " + "\n  ".join(sorted(unknown)))
    print("check_sounds: %d sounds, the origin of each is known" % count)


main()
