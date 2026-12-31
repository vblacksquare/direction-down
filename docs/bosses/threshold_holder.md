# The Holder (`threshold`)

The last of the station's guards, and the last fight of the chapter. Its left arm is wound in chains that run over the
edge of the deck into the black hole: with that hand it holds what must not be let go, so it fights with the other.
The fight turns on the moment it does let go. Code: [threshold_holder.gd](../../mods/core/threshold_holder.gd), looks:
`threshold_holder_fx.gd` and `threshold_holder_chain.gd`, model `tools/blender/threshold_holder*.py`. Keys and limits:
[README.md](README.md).

## Abilities

Damage is as written; the boss's `damage_pct` 30 is added to it, except in what is cast in nobody's name (the darkness
and the blocks have it written in).

| Ability | Cooldown | Windup | Damage | What it does | What answers it |
|---|---|---|---|---|---|
| Reap | 5 | 1.3 | 20 | the free hand sweeps low before it, 16 m, walking | jump, step out of the wedge |
| Palm | 8 | 1.5 | 24 | the free hand comes down flat on a hero, 7 m | leave the circle |
| Chain lash | 10 | 1.6 | 20 | a slack loop jerked: a wave runs 45 m along a lane | jump it, step aside |
| Stones | 11 | 1.4 | 5 × 8 | a ring of light closes on its face, then its stones fly one after another; reaches who flies | walk on, stand behind cover |
| Darkness | 14 | 1.4 | 26 | a black point pressed into the deck: draws for 8 s, then falls in | walk out |
| Haul | 18 | 1.8 | 0 | it hauls on the chain, the deck jolts: all on their feet slide north | jump as it snaps |
| Let go | 36 | 2.0 | | the hand opens and the hole takes hold | below |

**Darkness** (at most two). Draws heroes within 14 m at 2.6 m/s, and small enemies, and bends shots that pass.

**Let go** (not in the first 16 s). For 9 s everything is drawn north, to the edge: 2, then 3.5, then 5 m/s, half as much
again for whoever is high in the air. With both hands free it strikes harder, and blocks of the station fly past low
along marked lanes (18). Answers:

- **The lee of a stone**: the pull does not reach behind cover: the station's stumps (elsewhere it raises six itself).
- **Run against it**, or dash.
- **Make it catch the chain**: 4% of its health in those seconds. It drops to a knee, open for 3 s.
- Otherwise it hauls the chain home itself at the end: a heavy ring out 36 m (24), to be jumped.

Doing nothing costs at most one fall: a fifth of the health. Who stands within 31 m of the edge goes over, 5 to 12 s
after it lets go, and is set back inboard of it, out of the pull's reach of the edge. Farther in, one is only dragged.
The pull, its blocks and the haul take nobody more than 66 m from its point. Two Holders pull no harder than one.

## The body

A stone colossus (13 m, size 1.5), the free hand huge, a cowl, and a black sphere ringed in amber for a face with five
stones circling it. The chain runs from the left fist over the deck and the edge into the sky towards the hole.

Before the fight it stands over its point, its back to the party, looking at the hole; it turns its head first. Dying,
it is taken off its feet by its chain, over the heads of whoever stands there, and set on its knees 20 m north of its
point, facing the hole. The chain is dragged away into it; the hand raised after it shuts on nothing, its fingers come
away one by one, the light of its face goes out, and it stays there as stone, clear of the place one takes over. The
countdown waits 8 s after its death: the last of them is quiet.

Made bigger (a mutation, a mod), its blows grow with it (reap, palm, lash, the ring, its arrival), drawn as they hit,
and it kneels as much farther; the darkness, the pull, the blocks, the haul and the stones stay as they are.

It never goes far from its point (14 m): the chain holds it.

## How it thinks

- Holds 8 m, walks while it reaps, throws and slaps.
- The palm and the reaping at who stands at its feet, the lash and the stones at who keeps away or flies.
- Chains: darkness → lash or stones; haul → reap; lash → palm; stones → darkness.
- Against Ruda more stones and lash; against Hex more haul and darkness; against Navij and Toll more reap and palm.

## The four heroes

- **Navij**: step in behind the sweep; in the pull the jump clears the blocks.
- **Hex**: the haul takes her line of fire: jump it; a stump is her place.
- **Ruda**: the waves pass under her, the stones and the pull do not: come down behind a stump.
- **Toll**: close as Navij; its knee after a forced catch is his time.

## Damage a minute

By the count of [../rebalance/bosses.md](../rebalance/bosses.md) (one attack in four hits, further shots at half,
0.7 s between two, `damage_pct` in): about 116 a minute, the goal being 114. Health 5200 against 3700-4000 of the
others, their growth with difficulty and heroes. Counted, not simulated or played.

## The drop

**The Last Link** (yellow): armor, and a chance on a blow to chain the target in place.
