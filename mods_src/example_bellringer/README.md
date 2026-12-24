# Example: The Bellringer

A whole new hero: his own model and clips, movement, weapon, cooldown display, and an ultimate that changes the rules
of the fight for everybody.

| What it shows | Where |
| --- | --- |
| A character with its own animated model (`models/bellringer.glb`, built by `tools/blender/example_mods.py`) | `api.character` |
| A stat only this hero has, which keeps movement hooks off everyone else | `api.stat`, `_move` |
| A key of the mod's own that travels in the input frame | `api.action`, `ActionDef.pressed` |
| Movement every client predicts: state in the motor, velocity changed in `move.velocity`, the landing counted in `move.after` | `_move`, `_land` |
| The world changed only on the server, from `run.tick`, by what the movement counted | `_on_tick`, `_quake` |
| A weapon made of data alone (`weapon` class `bow`) with its own projectile look | `api.ability`, `_ring_view` |
| An ultimate that turns the match's dials and a rule, shields the party and ends on a timer of the mod | `_ring` |
| A state every client is told of | `api.synced` |
| Cooldowns drawn by the mod | `Chimes`, `hud.update` |

## Play it

```bash
godot --headless --path . -- --server --mod-dev=mods_src/example_bellringer
godot --path . -- --connect=127.0.0.1 --mod-dev=mods_src/example_bellringer --character=example_bellringer
```

Left mouse (hold): the ringing of the tuning rod. `X` in the air: fall like the bell (gamepad: d-pad down).
`F`: the Great Toll.

## Check it

```bash
tools/check_mod.sh mods_src/example_bellringer
godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/example_bellringer.gd
BOT_ARGS=--character=example_bellringer tools/tests/mods_net.sh example_bellringer 75
```
