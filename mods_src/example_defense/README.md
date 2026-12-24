# Hold the Lamp (defence)

A whole game mode in one mod: waves of enemies walk at a lamp in the middle of a field of its own, the party holds it,
and between waves buys towers and puts them on the pads round it. Holding the last wave wins; the lamp going out loses.

```bash
godot --path . -- --mod-dev=mods_src/example_defense --mode=example_defense
```

| What it shows | Where |
| --- | --- |
| A mode without the director, with its own hooks | `api.mode` in `main.gd` |
| A planet made by a generator | `_field` |
| Things the party can use, things that shoot and can be broken | `api.entity`: lamp, pad, towers |
| Enemies marched at something else than the players | the hook `enemy.target` |
| A page of its own and messages from client to server, checked there | `_build_shop`, `_on_build` |
| State every client draws, a line on the HUD | `api.synced`, `_on_client_tick` |
| Winning and losing its own way, lines of its own on the end screen | `world.finish_run`, `run.summary` |

The models are built by `tools/blender/example_mods.py`. Test: `tools/tests/run_all.sh example_defense`; with bots over
the network: `tools/tests/mods_net.sh example_defense 90 --mode=example_defense`.
