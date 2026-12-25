# The Pawnbroker

Another boss of the first planet. Who comes there is drawn evenly among all that wait: she or the Rotten Tree, 50% each,
and less for either with every boss another mod adds. An old moneylender with an axe that has a
percent sign cut through it, and a bouquet she never puts down.

| What she does | How to live through it |
| --- | --- |
| **Leap.** Throws herself at whoever is nearest, axe first | Leave the red circle |
| **Graphs**, from 9 m on. Plots `y = sin x` over the ground, through a zero of which her target stands, and right after it `y = cos x` in the same axes | Two steps along the axis take you between the lines; a jump clears either |
| **Coins**, from 9 m on, and at those who fly before anything else. Knocks them out of the ground with her axe: one, then two, then four side by side, each thrown ahead of whoever moves | Three raps, three turns: change your way after each |
| **Audit.** Seizes the whole squad and sets everybody a sum of their own: percentages, multiplication, division | Answer in time. A wrong answer or none is Debt: damage −10%, health regeneration −15% for each, up to five, until the planet is left behind |

Under half her health she is out of patience: faster, with harder sums and less time for them.

Needs a game with mod API 1.29.

## Play it

```bash
godot --path . -- --mod-dev=mods_src/pawnbroker --test-boss=pawnbroker
```

The game's launch flag `--test-boss=pawnbroker` has her wait on the first level whatever the draw. Without it she comes as
often as any other boss there.

## For other mods

The hook `pawnbroker.ask` of this mod changes what she asks, one player at a time, for other mods to use:

```gdscript
api.on("pawnbroker.ask", func(ctx: Dictionary) -> void:
	ctx.text = "MYMOD_CAPITAL"      # a translation key; ctx.values fills its {0}, {1}, ...
	ctx.values = []
	ctx.choices = ["MYMOD_PARIS", "MYMOD_ROME", "MYMOD_OSLO"]
	ctx.right = 0                   # which of them is right; the clients are never told
	ctx.time = 12.0)                # seconds; ctx.cancel = true lets this player off
```

Effects to redraw (`api.vfx`): `pawn_notes`, `pawn_petals`, `pawn_break`, `pawn_paid`, `pawn_debt`. Her curse is the effect
`pawn_debt`. The attack shape `pawn_graph` (`graph.gd`) draws either function: `values.fn` is `"sin"` or `"cos"`,
`values.amplitude` its height in metres, `values.then` the attack that follows in the same axes.

## Where it comes from

- Model and clips: `tools/blender/pawnbroker.py`, `pawnbroker_props.py` and `pawnbroker_anim.py` of the game's repository
  (`blender --background --python tools/blender/build_models.py -- --only pawnbroker`).
- Sounds: `tools/sounds/pawnbroker.py`, cut from recordings in the public domain (CC0), listed in
  `tools/sounds/recordings.tsv`.

## Check it

```bash
tools/check_mod.sh mods_src/pawnbroker
godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/pawnbroker.gd
tools/tests/mods_net.sh pawnbroker 75
```
