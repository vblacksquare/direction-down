# My Mod

A mod for Direction Down. The API and the list of hooks are in the game's `docs/modding.md`.

## Start

1. Copy this folder into a new public GitHub repository (including `.github/`).
2. In `mod.json` set your `id` (lowercase letters, digits, `_`), `name`, `author`, `side`
   (`both` for gameplay, `server`, or `client` for visuals and UI) and `tags` (see **Be found** below).
3. `api` is the version of the mod API you write for (`ModApi.VERSION` in the game); if your mod needs other mods,
   add `"requires": {"their_id": "1.0.0"}`.
4. Write the mod in `main.gd`. Texts go to `lang/ru.json` and `lang/en.json`, the game's two languages. For a mod in one
   of them delete the other file and its entry in `languages`: players of the other see the texts there are.

## Try it locally

Open this folder as a project in Godot 4.8 for completion and the docs of the API (`addons/dd_api/`, written by the
game; `--make-stubs="$PWD"` writes them again after an update).

The installed game checks and packs the mod by itself (on macOS the program is inside the `.app`):

```bash
<game> --headless -- --check-mod="$PWD"
<game> --headless -- --pack-mod="$PWD"       # makes build/<id>.pck
<game> -- --mod-dev="$PWD"                   # play it; `reload` in the console after a change
```

Without the game at hand, the same packer is here:

```bash
godot --headless --script tools/pack_mod.gd -- "$PWD" "$PWD/build"
```

Copy `build/<id>.pck` into the game's `mods/` folder and restart the game.

## Release

```bash
tools/release.sh            # or: minor, major, a version of your own
```

It writes the new `version` into `mod.json`, gives it a section in `CHANGELOG.md`, commits and tags, then prints the
two commands that push: the branch first, the tag on its own. On the tag the workflow checks it against `mod.json`,
packs the mod and makes a release with `<id>.pck`, `mod.json`, `SHA256SUMS` and that section as notes. A version with a
suffix (`1.2.0-beta`) is a pre-release, which players are not offered.

## Be found

1. Name what the mod brings in `"tags"` of `mod.json`: 1 to 12 words such as `"item"`, `"grapple"`, `"burn"`.
   `--check-mod` tells which are the game's and what else the scripts show.
2. Give it a `description` in both languages (and a `picture`, if you like).
3. Make the repository public and give it the topic `direction-down-mod` (the gear beside **About**); add the tags as
   topics too, so that GitHub's own search finds it.
4. Release it. The list of mods is renewed every 3 hours; players find yours by name, author and tag.

Players install it in the game's mods menu by `owner/repo`; `description`, `picture` and `repo` in `mod.json` are shown
there. A server adds it to `server.cfg`:

```json
{"id": "my_mod", "repo": "owner/repo@v1.0.0", "side": "both"}
```

Details: *Publish your mod so that players find it* in the game's `docs/modding.md`.
