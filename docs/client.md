# The client

One program that installs versions of the game from GitHub, keeps several side by side, installs mods and starts
the chosen version. It needs no server of ours: everything is read from GitHub releases. Its sources are a Godot
project of its own in [`client/`](../client/), which the game's exports leave out.

The server list and joining a server stay in the game.

## Try it, with no GitHub

```bash
tools/try_client.sh
```

serves the exports of the game found in `build/try` as releases on this machine and opens the client against them:
install the older version, update to the newer one (only the changed parts are downloaded), switch between them,
install a mod of the catalogue (the examples of `mods_src/`), press Play. Ctrl+C stops everything. The client and
the game it starts get a home folder of their own, `build/try/.home`: your settings, profile and saves are not
touched. It is kept from run to run and started afresh when the builds change, or with `--fresh`.

**What it expects in `build/try`:** one export per version, named by the version, the older one the lower number:

| System | In `build/try` |
| --- | --- |
| macOS | `0.1.0.zip` and `0.2.0.zip`, as `--export-release "macOS"` writes them |
| Windows, Linux | folders `0.1.0/` and `0.2.0/`, each with the exported program in it |

Each is exported from the commit it stands for:

```bash
godot --headless --path . --export-release "macOS" build/try/0.2.0.zip
```

Other builds can be named instead: `tools/try_client.sh 0.1.0=path 0.2.0=path`.

A text beside a build with the ending `.md` (`build/try/0.2.0.md`) is what the client shows as new in it: the title on
the first line, an empty line, then Markdown (headings, lists, bold), as in the message of a release's tag.

```bash
tools/try_client.sh --prepare
```

only makes the releases and prints what the update downloads.

```bash
tools/try_client.sh --check
```

does the same walk without a window, the game started headless, and says whether all of it worked.

## Run and test

```bash
client/sync.sh
```

```bash
godot --path client
```

`client/sync.sh` copies into `client/` what the client shares with the game (the look of the menus, the mod
classes, fonts, sounds). The copies are ignored by git and never edited: change the originals and run it again.

```bash
tools/test_client.sh
```

runs `client/tests/*.gd`, each against a local stand-in for GitHub (`client/tests/mock_github.py`, needs
python3): install from nothing, update by parts, a cut and resumed download, a corrupt file, the API's rate
limit, no network, a full disk, a client update, mods, and every screen and state. Two more ways to run it:

```bash
SHOTS=/tmp/client-shots SIZE=1280x720 tools/test_client.sh screens
```

draws every screen without a window and saves it (macOS).

```bash
REAL_BUILD=build/export/macos/direction-down.zip tools/test_client.sh real
```

publishes a real export of the game for this system, installs it through the client with a mod and starts it
headless.

## Trying releases without GitHub

`tools/release_local.sh` turns exports of the game into releases laid out as GitHub serves them, says how much
updating from each to the next downloads, and serves them:

```bash
tools/release_local.sh build/try 0.1.0=build/export/windows-old 0.2.0=build/export/windows --serve
```

It prints the command that starts the client against that folder.

## Where the address is

[`client/github.json`](../client/github.json) is the one place: `repo` (`owner/name`) and, for a mirror or a
test, `web` and `api`. The command line overrides it: `-- --repo=owner/name`, `--github-web=`, `--github-api=`.

`repo` is committed **empty**, and must stay so until the repository exists: a made-up name could be registered by
anybody, and the client would run what they publish. With no address the client says so on Play, Versions and
Mods, makes no request and still starts what is installed. A client built by the release workflow gets the
repository its releases go to. A client run from the sources takes it from the file or the command line.

## What the client reads

The release tagged `index` holds two lists, so that the client needs no API call (60 an hour without a token):

| File | Contents |
| --- | --- |
| `versions.json` | Every version: tag, date, channel (`stable` or `test`), title, notes, mod API, sizes, the address of its `manifest.json`; and the newest client. |
| `mods.json` | The mod catalogue: name, author, tags, description by language, picture, and every version with its mod API, requirements, conflicts, size and SHA-256. |

Without `index` the client falls back to the releases API and takes every release that has a `manifest.json`;
there is no catalogue then. What was read last is kept, so without a network the installed versions still start.

A version's release holds `manifest.json`, the game's files under flat names
(`direction-down-0.2.0-windows--direction-down.exe`) and, for every file of 1 MB or more, a table of its chunks
(`….chunks.json`). The manifest lists per platform every file with its size and SHA-256 and which one is run.

## Updates by parts

A chunk table cuts a `.pck`, also one inside the program, along its file table, and everything else into 1 MiB
blocks. The client builds a new version from the chunks an installed one already has and asks only for the rest
with `Range` requests; the whole file's SHA-256 is checked, and a file that does not add up is downloaded whole.
Between builds that differ only in code this is 1.3–4 MB of 270; new models, textures and music are downloaded
as they are (69 MB of 408 MB installed, from the build of December 23 to the next one, which brought a boss). The download is resumed where it stopped.

## Releasing

The first time, follow the ten steps of [building.md](building.md#the-first-release). After that, tag and push;
[building.md](building.md#release) says what the workflow does.

* The game: a tag `v0.2.0`; `v0.2.0-test1` is a test version, shown to players who ask for them.
* The client: raise `config/version` in `client/project.godot`, then a tag `client-v1.1.0`. A running client
  downloads it beside its data and starts it from the next launch on; if the new one fails to reach its first
  screen twice, the client that offered it is started again.

An annotated tag's message is what players read: the first line is the title, the rest (Markdown) the notes. Tag
with `--cleanup=verbatim`, or git drops the headings (lines that start with `#`).

```bash
git tag -a v0.2.0 -m "Ice caves" -m "- a new planet" && git push origin v0.2.0
```

To put a mod into the catalogue, add it to `mods_src/` and describe it in `mods_src/catalogue.json` (tags,
description by language, optionally a picture beside that file). Mods published by others in their own GitHub
repositories are installed from the client's "My mods" tab by `owner/repo`.

## The player's folders

`%APPDATA%\DirectionDownClient` on Windows, `~/Library/Application Support/DirectionDownClient` on macOS,
`~/.local/share/DirectionDownClient` on Linux: `versions/`, `downloads/` (unfinished), `mods/` and `mods.cfg`
(shared by all versions), `client/` (newer clients), `logs/`, `backups/`, `client.cfg`.

The client opens in the language chosen in it, else in the one the game's settings name, else in the system's. Settings
saved before the game spoke English (`version` below 3) mean Russian, in the game as well: an update switches nobody's
language.

Saves, profile and settings are the game's own and shared by all versions. When a version older than the one played
last is started, they are copied to `backups/` first. Eight copies are kept; the latest one taken from the newest
version is never rotated away.

A mod that needs a newer mod API than the chosen version has is marked, and the game starts without it.

## What is never done to a player's files

* A version is put together beside the installed ones and takes a place only when every file of it is there and
  adds up. A swap or a removal that a power cut stopped is ended at the next start.
* While a game runs, also one started before the client was closed and opened again, no mod's pack is replaced or
  removed: a downloaded one waits as `<id>.pck.new` and takes its place when the game closes. Its version is not
  checked, repaired or removed either.
* One client runs at a time (`client.lock`: the process id and the program's name, so a crash shuts nobody out).

## What the hashes protect from, and what they do not

Every file's SHA-256 is checked before it is used. **This protects from damage**: a download that was cut, mixed up
or changed on the way, a failing disk.

**It does not protect from somebody who can publish releases.** The hashes come from the same releases as the files:
whoever takes over the repository, or an account that may publish there, can put out a client and a game that pass
every check, and the client will start them on every player's computer. A mod installed by `owner/repo` has no hash
at all, and is as trustworthy as its author: a mod is a program.

The client asks only GitHub, over https (redirects too), besides an address it was pointed at itself
(`github.json`, `--github-web`, `--github-api`, `--mods-api`); an address a list or a manifest names elsewhere is
refused.

What the owner can do about it:

* Turn on two-factor sign-in (better a passkey or a hardware key) on every account with write access.
* Give write access, and with it the right to publish releases, to as few as possible; protect the `v*` and
  `client-v*` tags and the `index` release with a repository rule; review changes to `.github/workflows/`.
* Never keep a token that can write releases outside GitHub Actions.

A signature would be the next step (not built):

1. The owner makes an RSA key pair once (the engine verifies RSA, not `minisign`'s Ed25519); the private key stays
   off GitHub.
2. The public key is part of the client (a file in its pack), so only a new client can change it.
3. The release script signs `versions.json`, `mods.json` and every `manifest.json`, as `minisign` does: `<file>.sig`.
4. The client checks the signature (`Crypto.verify`) before it reads a list or a manifest.
5. Signing is then a step of the owner's by hand: a stolen GitHub account can publish, but not what a client takes.

## Not signed

No build is signed with a developer certificate. Windows SmartScreen warns about the client the first time, and
on macOS the downloaded app has to be released from quarantine
(`xattr -dr com.apple.quarantine "Direction Down Client.app"`). The versions the client downloads itself are not
quarantined.
