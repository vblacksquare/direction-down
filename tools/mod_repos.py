#!/usr/bin/env python3
"""Makes the public repositories of the mods in mods_src/, one a mod: the examples and the game's own.

    python3 tools/mod_repos.py OUT [mod id ...]

The originals stay here, where the game's tests run them. Each mod whose mod.json names a `repo` gets a folder in OUT
called as that repository: the mod's files, what a mod's repository needs (templates/mod-template: the packer and the
workflow that releases <id>.pck on a tag v<version>) and a README made of the mod's own words. A folder that is there
already is brought up to date: its .git stays, and every other file that does not belong there any more goes.

It writes files only. Look at `git diff` in each, commit, push, and push the tag v<version> for a new version: the
branch first, the tag on its own. tools/mod_topics.py gives the repositories the topics the mods are found by.
"""

import json
import os
import re
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.path.join(ROOT, "mods_src")
TEMPLATE = os.path.join(ROOT, "templates", "mod-template")
FROM_TEMPLATE = [".gitignore", ".github/workflows/release.yml", "tools/pack_mod.gd", "tools/release.sh"]
KEEP = {".git", ".godot", "build"}

README = """# {name}

{about}

{kind}

## Play it

In the game's client (**Mods**, **My mods**) or in the game's mods menu, install `{repo}`.

## Find it

Tags: {tags}.

The list of mods finds it by its name, its author and these words. The repository has the tags as GitHub topics too,
beside `direction-down-mod`, which is what puts a mod on the list.

## Change it

The installed game runs the mod straight from this folder (on macOS the program is inside the `.app`):

```bash
<game> -- --mod-dev="$PWD"
```

`reload` in the console takes a change in. `--check-mod="$PWD"` says what is wrong with the mod, `--pack-mod="$PWD"` makes
`build/{id}.pck`. The mod API is described in `docs/modding.md` and `docs/modding-tutorial.md`, which come with the game.
For a mod of your own change `id`, `name`, `author` and `repo` in `mod.json`, and the folder's texts in `lang/`.

`tools/release.sh` releases the next version: it writes `version` into `mod.json`, commits, tags `v<version>` and says
what to push. On the tag the workflow packs the mod and attaches the pack. What changed is in `CHANGELOG.md`.

## Where it comes from

The original is part of the game's sources, whose tests run it. This repository is a copy that follows it.
"""

EXAMPLE = "One of the example mods of the game Direction Down: play it, take it apart, start your own from it."
OWN = "A mod of the game Direction Down."


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def public(text):
    """Without the asides about tools that only the game's sources have."""
    return re.sub(r"\s*\([^()]*\btools/[^()]*\)", "", text)


def words_of(folder):
    """What the mod says of itself: its README without the title and the commands for the game's sources, else the
    comment at the top of main.gd."""
    path = os.path.join(folder, "README.md")
    if os.path.exists(path):
        text = re.sub(r"```bash\n.*?```", "", read(path), flags=re.S)
        blocks = [public(b.strip()) for b in re.split(r"\n\s*\n", text)]
        return "\n\n".join(b for b in blocks if b and not b.startswith("#") and "tools/" not in b)
    lines = []
    for line in read(os.path.join(folder, "main.gd")).split("\n"):
        if line.startswith("##"):
            lines.append(re.sub("^ ", "", line[2:]))
        elif lines:
            break
    text = public(re.sub(r"^Example mod: ", "", "\n".join(lines)))
    # A list needs an empty line before it.
    text = re.sub(r"\n- ", "\n\n- ", text, count=1)
    return text[:1].upper() + text[1:]


def files_of(folder):
    out = []
    for base, folders, names in os.walk(folder):
        if base == folder:
            folders[:] = [f for f in folders if f not in KEEP]
        out += [os.path.relpath(os.path.join(base, n), folder) for n in names if n != ".DS_Store"]
    return out


def make(mod, info, out):
    source = os.path.join(SOURCE, mod)
    target = os.path.join(out, info["repo"].split("/")[1])
    wanted = {rel: os.path.join(source, rel) for rel in files_of(source) if rel != "README.md"}
    for rel in FROM_TEMPLATE:
        wanted[rel] = os.path.join(TEMPLATE, rel)
    if os.path.isdir(target):
        for rel in files_of(target):
            if rel not in wanted and rel != "README.md":
                os.remove(os.path.join(target, rel))
    for rel, path in wanted.items():
        os.makedirs(os.path.dirname(os.path.join(target, rel)), exist_ok=True)
        shutil.copy(path, os.path.join(target, rel))
    with open(os.path.join(target, "README.md"), "w", encoding="utf-8", newline="\n") as f:
        tags = ", ".join("`%s`" % t for t in info.get("tags", [])) or "none"
        kind = EXAMPLE if info["id"].startswith("example_") else OWN
        f.write(README.format(name=info["name"], kind=kind, about=words_of(source), repo=info["repo"], id=info["id"],
            tags=tags))
    return target


def main():
    if len(sys.argv) < 2 or sys.argv[1].startswith("-"):
        sys.exit("usage: tools/mod_repos.py OUT [mod id ...]")
    out, chosen = sys.argv[1], sys.argv[2:]
    made = 0
    for mod in sorted(os.listdir(SOURCE)):
        path = os.path.join(SOURCE, mod, "mod.json")
        if not os.path.exists(path) or (chosen and mod not in chosen):
            continue
        info = json.loads(read(path))
        if not info.get("repo"):
            print("%s: no `repo` in its mod.json, left out" % mod)
            continue
        print("%s %s -> %s" % (mod, info["version"], make(mod, info, out)))
        made += 1
    if made == 0:
        sys.exit("mod_repos: nothing made")


if __name__ == "__main__":
    main()
