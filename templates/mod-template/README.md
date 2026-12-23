# My Mod

A mod for Direction Down. The API and the list of hooks are in the game's `docs/modding.md`.

## Start

1. Copy this folder into a new public GitHub repository (including `.github/`).
2. In `mod.json` set your `id` (lowercase letters, digits, `_`), `name`, `author` and `side`
   (`both` for gameplay, `server`, or `client` for visuals and UI).
3. `api` is the version of the mod API you write for (`ModApi.VERSION` in the game); if your mod needs other mods,
   add `"requires": {"their_id": "1.0.0"}`.
4. Write the mod in `main.gd`; texts go to `lang/ru.json`.

## Try it locally

With the game's repository at hand, run the mod straight from this folder and check it:

```bash
godot --path <game> -- --mod-dev="$PWD"   # `reload` in the console after a change
<game>/tools/check_mod.sh "$PWD"
```

Or pack it:

```bash
godot --headless --script tools/pack_mod.gd -- "$PWD" "$PWD/build"
```

Copy `build/<id>.pck` into the game's `mods/` folder and restart the game.

## Release

Set `version` in `mod.json`, commit, then push a tag with the same number:

```bash
git tag v1.0.0
git push origin v1.0.0
```

The workflow builds `<id>.pck` and attaches it to the release. Players install it in the game's mods menu by
`owner/repo`; `description`, `picture` and `repo` in `mod.json` are shown there. A server adds it to `server.cfg`:

```json
{"id": "my_mod", "repo": "owner/repo@v1.0.0", "side": "both"}
```
