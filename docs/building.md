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

## The first release

Once, in this order.

1. Turn on two-factor sign-in for your GitHub account: whoever can publish there can run programs on your
   players' computers ([client.md](client.md#what-the-hashes-protect-from-and-what-they-do-not)).
2. Decide where the sources live. The client downloads without signing in, so the repository with the **releases** has
   to be public; the one with the sources need not be.

   * **Two repositories** (recommended). A private one for the sources, say `you/direction-down`, left empty: no
     README, licence or `.gitignore`. A public one for the releases, say `you/direction-down-game`, created **with** a
     README (a release has to stand on a commit). Then in the private one, *Settings*, *Secrets and variables*,
     *Actions*: a variable `RELEASES_REPO` with the value `you/direction-down-game`, and a secret `RELEASES_TOKEN`: a
     fine-grained personal access token for that one repository with *Contents: Read and write* and nothing else. It
     expires, a year from now at the latest: make a new one then. GitHub gives a private repository 2,000 free
     minutes of Actions a month, and one run of the checks may take an hour.
   * **One public repository**, `you/direction-down`, left empty. No token is needed. Everything committed becomes
     public with it: the sources, `docs/`, `CLAUDE.md`, and the name and email address of the author of every commit.
     So do the sound files, and those made from the Sonniss recordings may be used in a game but not passed on as
     sounds ([LICENSES.md](../mods/core/sounds/LICENSES.md)): they would have to be taken out of the history first.
3. Put the name of the repository with the releases into `client/github.json` (`"repo": "you/direction-down-game"`) and
   commit. A client built by the release gets the name by itself; this is for running the client from the
   sources.
4. Add the repository of the sources and push `main` only (every pushed branch runs the checks):

   ```bash
   git remote add origin git@github.com:you/direction-down.git
   git push -u origin main
   ```

   The first push is about 600 MB of history.

5. On the repository's **Actions** tab, wait for the `CI` run to turn green. It runs every test, so it is long. A
   check that measures time can fail on a slow runner: **Re-run failed jobs**. A release runs the same checks
   and stops if they fail.
6. Publish the client. Its version is `config/version` in `client/project.godot` (now `1.0.0`), and the tag must
   say the same:

   ```bash
   git tag -a client-v1.0.0 -m "The first client"
   git push origin client-v1.0.0
   ```

   When the `Release` run is done, the **Releases** page of the repository with the releases has *Client 1.0.0*
   (`direction-down-client-1.0.0-windows.zip`, `-linux.tar.gz`, `-macos.zip`, and the files the client updates
   itself from) and *Versions and mods* (the tag `index`, the lists the client reads). Never delete or rename
   the second one.
7. Write what players will read about the game into a file outside the repository, say `~/notes.md`: the title
   on the first line, an empty line, then Markdown. Tag with the file as it is (without
   `--cleanup=verbatim` git drops every line that starts with `#`, the headings):

   ```bash
   git tag -a v0.1.0 --cleanup=verbatim -F ~/notes.md
   git push origin v0.1.0
   ```

   Push one tag at a time, and the next one only when its `Release` run has ended. When it has: a release
   *v0.1.0* with the game for Windows, Linux, macOS and the Linux server, and the version and the mod catalogue
   in *Versions and mods*.
8. As a player would: download the client of your system from *Client 1.0.0* and unpack it. On macOS run
   `xattr -dr com.apple.quarantine "Direction Down Client.app"`; on Windows, SmartScreen: **More info**, **Run
   anyway**.
9. Start it: it lists 0.1.0. Press **Install**, then **Play**. On the **Mods** tab install a mod and play again.
10. Send your friends the link to the client's release,
    `https://github.com/you/direction-down-game/releases/tag/client-v1.0.0`. From then on a new game is a tag
    `v0.1.1` (a test version: `v0.2.0-test1`), and the client offers it. A new client is a raised
    `config/version` and a tag `client-v1.1.0`, and the client updates itself.

## Release

Push a tag:

```bash
git tag -a v0.1.0 --cleanup=verbatim -F ~/notes.md
git push origin v0.1.0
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

The macOS and Linux presets have `shader_baker/enabled=true`: the export compiles the shaders and ships them, so that
the first start on a player's machine does less of it. It needs a **renderer**. `--headless` exports have none: they
succeed and bake nothing, in the release workflow too. Export from the editor, or give the command line a renderer
(without `--headless`).

| Preset | Baked when exported from |
|---|---|
| macOS (Metal) | a Mac. With Xcode installed as far as Metal libraries; with the command line tools alone only to SPIR-V, the rest still happens on the player's machine |
| Linux (Vulkan) | a Mac (tried), and by rights any system with a Vulkan renderer (not tried) |
| Windows (Direct3D 12) | **not from a Mac**: it succeeds and bakes nothing. From Windows not tried, so it is off |

The log of a baking export says `baking_shaders`; some shaders warn that they will be compiled on the device.

What it gave on an Apple M5 Max, the exported package started with an empty home and shader cache (a debug export, run
by a copy of the editor without a window; two pairs, load 24 to 47):

| | without | with |
|---|---:|---:|
| until the menu is drawn, s | 21.8, 15.9 | 18.6, 10.8 |
| longest frame of the first loading, ms | 5395, 3207 | 3972, 2695 |
| package (zip), MB | 237 | 244 |
