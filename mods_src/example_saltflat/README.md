# Example: The Salt Flats

A run of its own: the party lands on the bed of a sea that is gone, gathers salt off what it kills, trades some of it,
and pays the rest at an altar to call the Salt Idol. Breaking it wins.

| What it shows | Where |
| --- | --- |
| A planet built of the mod's own pieces, with its air, sky, ground, creatures and weather (`level/`, built by `tools/blender/example_mods.py`) | `api.planet` |
| A currency, paid for kills and spent on map objects | `api.currency`, `enemy.killed` |
| A trader made of data alone, and an altar that does something of the mod's | `api.map_object`, `on_use` |
| A price the whole party pays together | `object.pay` |
| A mini-boss with two phases of attacks, its own model and clips (baked with `tools/blender/vat.py`) and a face | `api.enemy`, `api.enemy_attack`, `api.item` |
| A look put on it in its second phase, and weather called over the level | `boss.phase`, `world.set_look`, `world.set_weather` |
| A weather of its own | `api.weather` |
| Music of its own, two layers, the second when much is going on (`tools/example_music.py` writes them) | `api.music`, `music.update` |
| A goal on the screen and a win of its own | `world.objectives`, `world.finish_run` |

## Play it

```bash
godot --headless --path . -- --server --mode=example_saltflat --mod-dev=mods_src/example_saltflat
godot --path . -- --connect=127.0.0.1 --mod-dev=mods_src/example_saltflat
```

The altar and the trader stand near where you land. Interact (`E`) uses them.

## Check it

```bash
tools/check_mod.sh mods_src/example_saltflat
godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/example_saltflat.gd
tools/tests/mods_net.sh example_saltflat 90 --mode=example_saltflat
```
