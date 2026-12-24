#!/usr/bin/env python3
"""Makes the public copy of the game's sources: the files of one commit, without what may not or need not be shown.

    python3 tools/public_copy.py OUT [COMMIT]        (COMMIT: main unless said)

The sounds cut from recordings stay out: their licence lets them be used in the game, not handed on as files (see
mods/core/sounds/LICENSES.md). Silence of the same length takes the place of each, so that the game finds every file:
it reports each missing one, which makes a start several times longer. Left out too are the workflows, which run in the
private repository, and CLAUDE.md. The history stays out by itself: OUT is a repository of its own, with one commit for
every time it is brought up to date.

Which sounds are recorded is read from the recipes in tools/sounds/ of that commit. A sound that has no recipe there
stops the script, so that nothing of unknown origin gets out.

It writes files only. Look at `git status` in OUT, commit and push there. Needs ffmpeg.
"""

import ast
import io
import os
import re
import subprocess
import sys
import tarfile
import wave

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LEFT_OUT = ("CLAUDE.md", ".github/")
KEEP = {".git", ".godot"}
AUDIO = (".wav", ".ogg", ".mp3", ".flac")
SOUNDS = "mods/core/sounds/"
OWN = (SOUNDS + "music/", "mods_src/")
NOTE = """
> This is the public copy of the game's sources. {count} of its sound files are silent: in the game they are cut from
> the recordings of the Sonniss GDC 2024 bundle, whose licence lets them be used in a game but not handed on as files.
> [docs/sounds.md](docs/sounds.md#the-recordings) says how to make them from the bundle, which is free.
> The released game has them all.
"""


def files_of(commit):
    """{path: (bytes, executable)} of a commit."""
    data = subprocess.run(["git", "-C", ROOT, "archive", commit], check=True, capture_output=True).stdout
    with tarfile.open(fileobj=io.BytesIO(data)) as tar:
        return {m.name: (tar.extractfile(m).read(), bool(m.mode & 0o100)) for m in tar if m.isfile()}


def recipes(files):
    """{name of a sound: whether it is cut from recordings}."""
    out = {}
    for path, (data, _) in files.items():
        if not re.fullmatch(r"tools/sounds/\w+\.py", path):
            continue
        for node in ast.parse(data).body:
            if not isinstance(node, ast.FunctionDef):
                continue
            marks = [getattr(d.func if isinstance(d, ast.Call) else d, "id", "") for d in node.decorator_list]
            if "sound" in marks:
                out[node.name] = path.endswith("/recorded.py") or "from_recordings" in marks
    return out


def recorded(files):
    """The sound files cut from recordings."""
    known, out, unknown = recipes(files), set(), []
    for path in files:
        if not path.endswith(AUDIO) or path.startswith(OWN):
            continue
        name = os.path.splitext(os.path.basename(path))[0]
        names = [n for n in (name, re.sub(r"_loop$", "", name), re.sub(r"_\d+$", "", name)) if n in known]
        if not names or not path.startswith(SOUNDS):
            unknown.append(path)
        elif known[names[0]]:
            out.add(path)
    if unknown:
        sys.exit("public_copy: no recipe says where these come from:\n  " + "\n  ".join(sorted(unknown)))
    return out


def silence(path, data):
    """A sound file as long as this one, with nothing in it."""
    if path.endswith(".wav"):
        out = io.BytesIO()
        with wave.open(io.BytesIO(data)) as old, wave.open(out, "wb") as new:
            new.setparams(old.getparams())
            new.writeframes(bytes(old.getnframes() * old.getnchannels() * old.getsampwidth()))
        return out.getvalue()
    if not path.endswith(".ogg"):
        sys.exit("public_copy: no silence for %s" % path)
    # ffmpeg's own encoder, which every build of it has; it makes stereo only.
    return subprocess.run(["ffmpeg", "-v", "error", "-i", "pipe:0", "-map", "0:a", "-map_metadata", "-1",
        "-af", "volume=0", "-ac", "2", "-c:a", "vorbis", "-strict", "-2",
        "-fflags", "+bitexact", "-flags:a", "+bitexact", "-f", "ogg", "pipe:1"],
        input=data, check=True, capture_output=True).stdout


def main():
    if len(sys.argv) not in (2, 3) or sys.argv[1].startswith("-"):
        sys.exit("usage: tools/public_copy.py OUT [COMMIT]")
    out, commit = os.path.abspath(sys.argv[1]), (sys.argv + ["main"])[2]
    if os.path.isdir(out) and os.listdir(out) and not os.path.isdir(os.path.join(out, ".git")):
        sys.exit("public_copy: %s has files but is not a repository" % out)
    files = files_of(commit)
    hidden = recorded(files)
    files = {p: (silence(p, f[0]) if p in hidden else f[0], f[1])
        for p, f in files.items() if not p.startswith(LEFT_OUT)}
    readme, mode = files["README.md"]
    title, rest = readme.decode().split("\n", 1)
    files["README.md"] = ((title + "\n" + NOTE.format(count=len(hidden)) + rest).encode(), mode)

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
    print("%d files, %.0f MB; %d recorded sounds made silent; %d old files removed"
        % (len(files), sum(len(f[0]) for f in files.values()) / 1048576, len(hidden), gone))


if __name__ == "__main__":
    main()
