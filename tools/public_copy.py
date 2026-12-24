#!/usr/bin/env python3
"""Makes the public copy of the game's sources: the files of one commit, without what may not or need not be shown.

    python3 tools/public_copy.py OUT [COMMIT]        (COMMIT: main unless said)

Left out are the workflows, which run in the private repository, and CLAUDE.md. The history stays out by itself: OUT is a
repository of its own, with one commit for every time it is brought up to date.

Every sound has to come from a recipe in tools/sounds/ or from the music; one of unknown origin stops the script. So does
a commit from before the recordings were exchanged for public domain ones: the licence of the old ones does not let them
be handed on as files (see mods/core/sounds/LICENSES.md).

It writes files only. Look at `git status` in OUT, commit and push there.
"""

import ast
import io
import os
import re
import subprocess
import sys
import tarfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LEFT_OUT = ("CLAUDE.md", ".github/")
KEEP = {".git", ".godot"}
AUDIO = (".wav", ".ogg", ".mp3", ".flac")
SOUNDS = "mods/core/sounds/"
OWN = (SOUNDS + "music/", "mods_src/")
RECORDINGS = "tools/sounds/recordings.tsv"
NOTE = """
> This is the public copy of the game's sources.
"""


def files_of(commit):
    """{path: (bytes, executable)} of a commit."""
    data = subprocess.run(["git", "-C", ROOT, "archive", commit], check=True, capture_output=True).stdout
    with tarfile.open(fileobj=io.BytesIO(data)) as tar:
        return {m.name: (tar.extractfile(m).read(), bool(m.mode & 0o100)) for m in tar if m.isfile()}


def recipes(files):
    """The names of the sounds that have a recipe."""
    out = set()
    for path, (data, _) in files.items():
        if not re.fullmatch(r"tools/sounds/\w+\.py", path):
            continue
        for node in ast.parse(data).body:
            if isinstance(node, ast.FunctionDef) and any(
                    getattr(d.func if isinstance(d, ast.Call) else d, "id", "") == "sound" for d in node.decorator_list):
                out.add(node.name)
    return out


def check_sounds(files):
    """Stops where a sound is not known to be free."""
    if RECORDINGS not in files:
        sys.exit("public_copy: this commit has no %s: its sounds may not be handed on" % RECORDINGS)
    known, unknown = recipes(files), []
    for path in files:
        if not path.endswith(AUDIO) or path.startswith(OWN):
            continue
        name = os.path.splitext(os.path.basename(path))[0]
        if not path.startswith(SOUNDS) or not {name, re.sub(r"_loop$", "", name), re.sub(r"_\d+$", "", name)} & known:
            unknown.append(path)
    if unknown:
        sys.exit("public_copy: no recipe says where these come from:\n  " + "\n  ".join(sorted(unknown)))


def main():
    if len(sys.argv) not in (2, 3) or sys.argv[1].startswith("-"):
        sys.exit("usage: tools/public_copy.py OUT [COMMIT]")
    out, commit = os.path.abspath(sys.argv[1]), (sys.argv + ["main"])[2]
    if os.path.isdir(out) and os.listdir(out) and not os.path.isdir(os.path.join(out, ".git")):
        sys.exit("public_copy: %s has files but is not a repository" % out)
    files = files_of(commit)
    check_sounds(files)
    files = {p: f for p, f in files.items() if not p.startswith(LEFT_OUT)}
    readme, mode = files["README.md"]
    title, rest = readme.decode().split("\n", 1)
    files["README.md"] = ((title + "\n" + NOTE + rest).encode(), mode)

    gone = 0
    for base, folders, names in os.walk(out):
        if base == out:
            folders[:] = [f for f in folders if f not in KEEP]
        for name in names:
            path = os.path.join(base, name)
            if os.path.relpath(path, out) not in files:
                os.remove(path)
                gone += 1
    for path, (data, executable) in files.items():
        target = os.path.join(out, path)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        with open(target, "wb") as f:
            f.write(data)
        os.chmod(target, 0o755 if executable else 0o644)
    print("%d files, %.0f MB; %d old files removed"
        % (len(files), sum(len(f[0]) for f in files.values()) / 1048576, gone))


if __name__ == "__main__":
    main()
