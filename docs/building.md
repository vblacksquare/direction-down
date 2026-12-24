# Building and CI

## Checks

```bash
tools/tests/run_all.sh
```

| Script | What it checks |
| --- | --- |
| `tools/tests/run_all.sh [-j N] [name...]` | Every test in `tools/tests/`, `N` processes at a time (default 4, or `JOBS`). Names run a subset. |
| `tools/tests/smoke.sh` | A headless server and two bots play for a minute: no script errors, both bots join, all `[report]` lines. |
| `tools/tests/bench.sh` | 300 enemies and two bots: the median server tick must stay under `MAX_TICK_MS`. |
| `tools/test_mod_download.sh` | The modpack download and join, against a local mock of GitHub. |

All of them use `GODOT` if set, else the macOS app, else `godot` on the `PATH`. `smoke.sh` and `bench.sh`
take `PORT` (27130) and `DURATION`; `TEST_LOGS=dir` keeps the logs of the three `tools/tests/` scripts.

A test is `tools/tests/<name>.gd`; shared code goes to `tools/tests/lib/`, which is not run as tests. Tests
run in parallel, so a test that writes to `user://` puts `OS.get_process_id()` into the file name.

`bench.sh` measures the server only. Headless runs render nothing, so client FPS is not measured anywhere in
CI: check it in a window with `--perf`.

The [client](client.md) has its own tests, `tools/test_client.sh`.

Lint: `gdlint src mods mods_src templates tools addons client/src client/tests client/tools` (settings in `gdlintrc`,
`pip install gdtoolkit==4.5.0`).

## CI

`.github/workflows/ci.yml` runs on every push and pull request: lint, tests, smoke match, benchmark and the
mod download check, the client's tests, on Ubuntu with Godot 4.8 downloaded from its official release
(`tools/ci/setup_godot.sh`). The lint job does not block yet. Logs of a failed run are kept as an artifact.

## Release

Push a tag:

```bash
git tag v0.1.0 && git push origin v0.1.0
```

`.github/workflows/release.yml` runs the CI checks, exports the four presets of `export_presets.cfg` and
creates a GitHub release (a pre-release for a version with a `-`, such as `v0.2.0-test1`) with:

| File | Contents |
| --- | --- |
| `…-windows.zip` | Windows x86_64 client |
| `…-linux.tar.gz` | Linux x86_64 client |
| `…-macos.zip` | macOS universal client |
| `…-linux-server.tar.gz` | Linux x86_64 dedicated server |
| `manifest.json`, `…--<file>`, `…chunks.json` | The same game file by file, for the [client](client.md) |

It then adds the version to `versions.json` and the example mods (`mods_src/`) to `mods.json` in the release
tagged `index`, which it creates the first time (`tools/ci/release_index.sh`). A tag `client-v1.0.0` publishes
the client of that version instead ([client.md](client.md#releasing)); the version must match
`client/project.godot`. One release workflow runs at a time: push tags one by one, as GitHub drops all but the
newest of those waiting.

Every archive also holds `docs/` with `modding.md`, `modding-tutorial.md` and `stable-api.md`: a mod author needs
nothing but the game (`--new-mod`, `--check-mod`, `--pack-mod`, [modding.md](modding.md#tools)).

Nothing is signed with a developer certificate: the macOS app has an ad-hoc signature only and is not
notarised (after unzipping, `xattr -dr com.apple.quarantine "Direction Down.app"`), and Windows SmartScreen
warns about the unknown publisher.

The server is the same game, started with:

```bash
./direction-down-server.x86_64 --headless -- --server --port=27015
```

External mods (`<id>.pck`) go into a `mods/` folder next to the executable (on macOS:
`Direction Down.app/Contents/MacOS/mods/`), `server.cfg` next to the server.

## Exporting locally

Needs the 4.8 export templates (editor: Editor → Manage Export Templates).

```bash
godot --headless --path . --export-release "Linux" build/export/linux/direction-down.x86_64
```

What goes into a build can be checked without templates:

```bash
godot --headless --path . --export-pack "Linux Server" build/game.pck
```

```bash
godot --headless --main-pack "$PWD/build/game.pck" -- --server
```

Scripts are exported as text (`script_export_mode=0` in every preset): mods patch their methods
([modding.md](modding.md#patching-methods)) and the API stubs are written from them. A binary export would refuse
every patch.

The game reads some files itself, which an export does not include by default:

- `*.json` (`mod.json`, texts, level and animation data) and `*.vat` (vertex animations) under `mods/` are
  listed in every preset's `include_filter`, with the licence texts. A new kind of data file read with
  `FileAccess` must be added there, in all four presets.
- Mod icons are SVG files the HUD reads as text, while Godot would ship only their imported texture. The
  editor plugin `addons/export_raw_files` adds the sources.
- The same plugin adds `templates/mod-template`, which `--new-mod` copies and Godot otherwise ignores.

`tools/` and `addons/` stay out of the builds; `mods_src/`, `templates/` and `build/` are ignored by Godot.

## Shader baker

The macOS preset has `shader_baker/enabled=true`: the export compiles the shaders and ships them, so that the first
start on a player's machine does less of it. It needs:

- **A renderer.** `--headless` exports have none: they succeed and bake nothing, in the release workflow too. Export
  from the editor, or give the command line a renderer (without `--headless`).
- **macOS for the macOS preset.** With Xcode installed the shaders are compiled as far as Metal libraries; with the
  command line tools alone only to SPIR-V, the rest still happens on the player's machine.

The log of a baking export says `baking_shaders`; some shaders warn that they will be compiled on the device.

What it gave on an Apple M5 Max, the exported package started with an empty home and shader cache (a debug export, run
by a copy of the editor without a window; two pairs, load 24 to 47):

| | without | with |
|---|---:|---:|
| until the menu is drawn, s | 21.8, 15.9 | 18.6, 10.8 |
| longest frame of the first loading, ms | 5395, 3207 | 3972, 2695 |
| package (zip), MB | 237 | 244 |
