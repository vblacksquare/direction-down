# Direction Down

Cooperative 3D roguelike shooter (Godot 4.8, GDScript). Authoritative headless server, clients send input
and draw; everything in the game — including the base content — is loaded as a mod.

## Run

Godot binary on macOS: `/Applications/Godot.app/Contents/MacOS/Godot` (below: `godot`).

```bash
# Client with menu ("Играть" starts a local server process and connects to it)
godot --path .

# Dedicated server
godot --headless --path . -- --server --port=27015

# Client that connects at once
godot --path . -- --connect=127.0.0.1:27015 --name=Denis

# Test bot (no window)
godot --headless --path . -- --connect=127.0.0.1:27015 --bot
```

Other arguments (after `--`): `--seed=N`, `--max-players=N`, `--max-enemies=N`, `--quit-after-sec=N`
(prints a `[report]` line and exits), `--mods-dir=PATH`, `--test-enemy-item=ITEM_ID` (every enemy gets this item).

Benchmark: `--perf` prints timings every 5 s (server: enemy update, snapshot size; client: FPS, enemy decode/render);
`--bench-enemies=N` keeps exactly N enemies alive; `--invulnerable` keeps players alive.
`--test-items=id:count,id` gives every joining player these items; `--test-effects` applies each status effect
in turn to players and nearby enemies (`--test-effects=all` also keeps every enemy burning and slowed).
`--autoplay` makes a normal (visible) client play like a bot, e.g. for `--write-movie` recordings.

```bash
godot --headless --path . -- --server --bench-enemies=300 --invulnerable --perf
godot --headless --path . -- --connect=127.0.0.1:27015 --bot
godot --path . -- --connect=127.0.0.1:27015 --perf
```

Controls: WASD, mouse, Space jump, Shift sprint (needs an item), LMB pistol, RMB knife, E open chest, Esc release mouse.
Abilities from items take Q, F, C, V, then 1–9.

## Layout

| Path | What |
| --- | --- |
| `src/autoload/` | `Net` (args, ENet, handshake), `Hooks` (event bus), `Content` (registry), `Mods` (loader) |
| `src/shared/` | Code used by server and client: stat calculation, player movement, mod API, content definitions |
| `src/server/` | Server-only: `EnemyWorld` (enemies in packed arrays), `Director` (spawns), `Combat` (damage pipeline), `Effects` (status effects) |
| `src/game/` | `World` (one match, carries the RPCs), `Player`, `Level` |
| `src/client/` | Menu, HUD, enemy rendering (MultiMesh), effects, input bindings |
| `mods/core/` | The base game, registered as a built-in mod |
| `mods_src/` | Source of example mods (ignored by Godot, packed with `tools/pack_mod.gd`) |
| `docs/` | Modding guide |

## Network model

- Server ticks physics at 60 Hz, runs enemy AI and sends snapshots at 30 Hz.
- The owning client predicts its own movement with the same `PlayerMotor` and replays unacknowledged
  inputs when a snapshot arrives; other players and enemies are interpolated between snapshots.
- Enemies travel as one byte buffer (12 bytes per enemy) per snapshot.
- On join the client sends its list of `both`-side mods; the server rejects a mismatch.
