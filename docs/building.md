# Building and CI

## Checks

```bash
tools/tests/run_all.sh
```

| Script | What it checks |
| --- | --- |
| `tools/tests/run_all.sh [-j N] [name...]` | Every test in `tools/tests/`, `N` processes at a time (default 4, or `JOBS`). Names run a subset. |
| `tools/tests/smoke.sh` | A headless server and two bots play for a minute: no script errors, both bots join, all `[report]` lines. |
| `tools/tests/join_threads.sh [threads ...]` | macOS: a client that draws joins a match with 1, 2, 3 and 4 worker threads, as a computer of few cores does, and must not hang. Before a release. |
| `tools/tests/bench.sh` | 300 enemies and two bots: the median server tick must stay under `MAX_TICK_MS`. |
| `tools/test_mod_download.sh` | The modpack download and join, against a local mock of GitHub. |

All of them use `GODOT` if set, else the macOS app, else `godot` on the `PATH`. `smoke.sh` and `bench.sh`
take `PORT` (27130) and `DURATION`; `TEST_LOGS=dir` keeps the logs of the three `tools/tests/` scripts.

A test is `tools/tests/<name>.gd`; shared code goes to `tools/tests/lib/`, which is not run as tests. Tests
run in parallel, so a test that writes to `user://` puts `OS.get_process_id()` into the file name.

`bench.sh` measures the server only. Headless runs render nothing, so client FPS is not measured anywhere in
CI: check it in a window with `--perf`.

Lint: `gdlint src mods mods_src templates tools addons` (settings in `gdlintrc`, `pip install gdtoolkit==4.5.0`).

## CI

`.github/workflows/ci.yml` runs on every push and pull request: lint, smoke match, benchmark and the
mod download check, on Ubuntu with Godot 4.8 downloaded from its official release
(`tools/ci/setup_godot.sh`). The lint job does not block yet. Logs of a failed run are kept as an artifact.

The tests of `run_all.sh` are **not** run by a push or a release for now: they take well over an hour there. Run them
on your own machine before a release, or on GitHub by hand: **Actions**, `CI`, **Run workflow**.

## The repositories

This one, `direction-down`, is public with its whole history: whatever is pushed here can be read and copied by anyone,
for good. So every sound needs a known origin; the checks stop at one without a recipe:

```bash
python3 tools/ci/check_sounds.py
```

Commit with the address GitHub hides your own behind (*Settings*, *Emails*): a commit shows it to everyone.

The mods have public repositories too, one each, made from `mods_src/` by `tools/mod_repos.py`.

## The client

The program that installs versions of the game and mods from GitHub is a repository of its own,
`direction-down-client`, kept beside this one: its README says how it works, how to try it with exports of the game
(`tools/try.sh` there) and how it is released.

Some files of the game are copied there: the look of the menus (`src/client/ink*.gd`, `ui_style.gd`, `ui_theme.gd`,
`hud_style.gd`, `mod_downloader.gd`), the logo (`logo_*.gd`, `assets/logo/`), the rules of mods (in `src/shared/mods/`: `mod_info.gd`, `mod_requirements.gd`,
`mod_set.gd`, `mod_library.gd`, `mod_start.gd`, `modpack.gd`, `pck_reader.gd`), the fonts, the sounds of the menus, the
texts `MODS_*`, `mod.json` of the base game and the icon. The originals are here. After a change of one of them, in
the client's repository:

```bash
tools/sync.sh
```

(`tools/sync.sh --check` only says what differs.) A change of the rules of mods has to be in a released client
before the game that has it: an older client may call a mod fit for a game that will then refuse it. The release
workflow warns when the client's copies are not as here. A copied script may only name classes the client has too, or
has a stand-in for (`src/stubs/` there); `tools/sync.sh` says when it does not.

## The first release

Once, in this order. `you` is your GitHub account.

1. Turn on two-factor sign-in for your GitHub account: whoever can publish there can run programs on your
   players' computers (the client's README, "What the hashes protect from").
2. Create two repositories, both left empty: no README, licence or `.gitignore`.

   * `you/direction-down`, **public**: this one.
   * `you/direction-down-client`, **public**: the client's sources and the releases of both, the client and the game.
     Players download without signing in.
3. In the first one, *Settings*, *Secrets and variables*, *Actions*: a variable `RELEASES_REPO` with the value
   `you/direction-down-client`, and a secret `RELEASES_TOKEN`: a fine-grained personal access token for that one
   repository with *Contents: Read and write* and nothing else. It expires, a year from now at the latest: make a new
   one then. Without the token a release is made on your own computer, with `tools/release.sh`.
4. In the folder of the client, put its address into `github.json` (`"repo": "you/direction-down-client"`) and commit. A
   released client gets the address by itself; this is for running it from the sources. Then:

   ```bash
   git remote add origin git@github.com:you/direction-down-client.git
   git push -u origin main
   ```

   Wait for the `CI` run on its **Actions** tab to turn green.
5. Publish the client from there. The tag must say the version in its `project.godot` (now `1.0.0`):

   ```bash
   git tag -a client-v1.0.0 -m "The first client"
   git push origin client-v1.0.0
   ```

   When the `Release` run is done, its **Releases** page has *Client 1.0.0*
   (`direction-down-client-1.0.0-windows.zip`, `-linux.tar.gz`, `-macos.zip`, and the files the client updates
   itself from) and *Versions and mods* (the tag `index`, the lists the client reads). Never delete or rename
   the second one.
6. In the folder of the game, push `main` only (every pushed branch runs the checks):

   ```bash
   git remote add origin git@github.com:you/direction-down.git
   git push -u origin main
   ```

   The first push is about 600 MB of history. Wait for the `CI` run to turn green. A check that measures
   time can fail on a slow runner: **Re-run failed jobs**. A release runs the same checks and stops if they fail; the
   tests are not among them, so run `tools/tests/run_all.sh` yourself first.
7. Write what players will read about the game into a file outside the repository, say `~/notes.md`: the title
   on the first line, an empty line, then Markdown. Tag the game with the file as it is (without
   `--cleanup=verbatim` git drops every line that starts with `#`, the headings):

   ```bash
   git tag -a v0.1.0 --cleanup=verbatim -F ~/notes.md
   git push origin v0.1.0
   ```

   Push one tag at a time, and the next one only when its `Release` run has ended. When it has, the client's
   repository has a release *v0.1.0* with the game for Windows, Linux, macOS and the Linux server, and the version in
   *Versions and mods*.
8. As a player would: download the client of your system from *Client 1.0.0* and unpack it. On macOS run
   `xattr -dr com.apple.quarantine "Direction Down Client.app"`; on Windows, SmartScreen: **More info**, **Run
   anyway**.
9. Start it: it lists 0.1.0. Press **Install**, then **Play**. On the **Mods** tab install a mod and play again.
10. Send your friends the link to the client's release,
    `https://github.com/you/direction-down-client/releases/tag/client-v1.0.0`. From then on a new game is a tag
    `v0.1.1` here (a test version: `v0.2.0-test1`), and the client offers it.

## Release

Push a tag:

```bash
git tag -a v0.1.0 --cleanup=verbatim -F ~/notes.md
git push origin v0.1.0
```

`.github/workflows/release.yml` runs the CI checks, exports the four presets of `export_presets.cfg` and
creates a GitHub release in the client's repository (a pre-release for a version with a `-`, such as `v0.2.0-test1`)
with:

| File | Contents |
| --- | --- |
| `…-windows.zip` | Windows x86_64 client |
| `…-linux.tar.gz` | Linux x86_64 client |
| `…-macos.zip` | macOS universal client |
| `…-linux-server.tar.gz` | Linux x86_64 dedicated server |
| `manifest.json`, `…--<file>`, `…chunks.json` | The same game file by file, for the [client](#the-client) |

It then adds the version to `versions.json` in the release tagged `index` there. These files are made by the
client's own tools, from the client released as `CLIENT_TAG` in the workflow: raise it when the client changes what it
reads. One release workflow runs at a time: push tags one by one, as GitHub drops all but the newest of those waiting.

The list of mods, `mods.json` in the same release, is not the game's: the client's repository writes it from the public
repositories of mods ([modding.md](modding.md#publish-your-mod-so-that-players-find-it)). Our mods are among
them: `tools/mod_repos.py` makes their repositories from `mods_src/`, and each is released by a tag of its own.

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

### From your own computer

The same release without a workflow, and so without `RELEASES_TOKEN`: the game is exported here and uploaded with the
account `gh` is signed in with. It needs the export templates and the client's sources beside the game
(`CLIENT=folder` names another place).

```bash
NOTES=~/notes.md tools/release.sh make 0.1.0
```

```bash
GH_REPO=you/direction-down-client tools/release.sh publish 0.1.0
```

`SYSTEMS="windows macos"` before `make` leaves the other systems out (of `windows`, `linux`, `macos` and `server`, the
Linux server). On a system without a build the client lists the version and
says that there is none for it when it is to be installed.

`make` exports what is committed, not what lies in the folder, and leaves the release in `build/release-0.1.0`: nothing
is uploaded yet. Run `tools/tests/run_all.sh` and `tools/tests/join_threads.sh` before it. `publish` uploads everything
(1.7 GB) into a draft, shows it to the world when the last file is there, and only then names the version in
`versions.json`, which clients read. If it breaks off, delete the draft on the *Releases* page and publish again. Tag the
commit afterwards (`build/release-0.1.0/commit` says which one), but do not push the tag to a repository whose
workflow would release it a second time.

## Exporting locally

Needs the 4.8 export templates (editor: Editor → Manage Export Templates).

```bash
godot --headless --path . --export-release "Linux" build/export/linux/direction-down.x86_64
```

For macOS a template of the game's own is made from Godot's first; without it the export says that the custom template is
not found:

```bash
python3 tools/ci/macos_template.py
```

```bash
godot --headless --path . --export-release "macOS" build/export/macos/direction-down.zip
```

It gives the program a build UUID of its own. All programs exported with one Godot share the template's, and macOS then
mixes up which of them the player let into the local network
([TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy)): the game could
not join a server over Wi-Fi. Test that with the exported program opened as a player opens it (`open`), and against another
computer: a program started from a terminal is let through, and so is one that joins its own computer.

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
