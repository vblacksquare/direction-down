# Keeper of the Drowned Harbour (`drowned_keeper`, `ashen_coast`)

A harbour beacon on a great crab, a crane's chain and anchor for one arm. The rules: [README.md](README.md). Code:
`mods/core/keeper.gd` (rules), `mods/core/keeper_fx.gd` (looks), `tools/blender/keeper_anim.py` (clips).

## The idea

It owns the ground along lines and in places: the anchor takes a lane, the spouts take patches, the lamp takes the
far field, the wave takes everything but a few circles. It is weakest when it has put its weight on something: heaving
at the stuck anchor, sagging after the lamp, lying spent after the wave.

## Abilities

Damage as written; the boss's own 30% comes on top. Lengths are in game metres.

| Ability | Job | Cooldown | Windup | Damage | What it does | What answers it |
|---|---|---|---|---|---|---|
| Claw | pressure | 3 s | 1.0 s | 25 | a 70° sweep, 14 m | step out of the cone, get behind it |
| Anchor and haul | distance | 9 s | 1.4 s, then 1.8 s | 28, then 24 | the anchor flies down a lane to 18 m and bites in; rooted, it heaves, then tears it home and drags whoever is in the lane to itself | leave the lane (5 m) twice; 2.8 s of the haul are free to hit it |
| Signal flares | air | 7.5 s | 1.6 s | 8 × 5 | one after another at each hero, 8 to 75 m, up in the air too, while it scuttles off to its right | turn, take cover, come within 8 m |
| Spouts and whirlpools | ground | 8 s | 1.25 s | 30, pool 7 a second | the sea bursts up under every hero; where it did, up to 3 pools turn for 7 s and draw inwards | step off the boiling water, stay out of the pools |
| The lamp | air, distance | 18 s | 2.0 s | 30 | pilings come up out of the harbour's bed; a beam starts 70° behind its prey and turns for 5 s, 9 to 45 m, up to 20 m high | stand behind a piling; run in under the lamp (dark within 9 m); fly over 20 m |
| The ninth wave | signature | 28 s | 3.8 s | 32 | the wave breaks 24 m round it but for dry circles near each hero; then the sea stays in for 9 s, knee deep | reach a dry circle; it lies open 2 s after |

The anchor's haul is not an ability of its own: the throw casts it. Dying, the Keeper takes its pools, pilings and
standing sea with it.

## How it thinks

- Walks up to its target; while the flares fly it walks sideways.
- `boss.nature.against` and `boss.choose` weigh the pick: a hero under its legs gets the claw, not the lamp or the
  anchor; one in the air gets flares and the lamp; one hiding gets the spouts, not the flares; one running round it
  gets the spouts, or the lamp if against its turning; a hero who has just spent a long ability gets the anchor.
- Chains: anchor → claw, claw → flares, spout → anchor, lamp → claw or spout, wave → spout or flares.

## The four heroes

- **Navij** (spear): in close is dark under the lamp and past the anchor's reach; watch the claw, dodge the flares' range.
- **Hex** (guns, far): the lamp and the anchor are his. Keep a piling in mind, punish the haul.
- **Ruda** (flies): flares and lamp reach her; a piling covers her only low down, height over 20 m beats the lamp.
- **Toll** (sword): stays on the legs; steps round the claw, is paid by every rooted heave and by the spent wave.

## Damage a minute

Counted as in [../rebalance/bosses.md](../rebalance/bosses.md), arithmetic only: a hero hit by one attack in four, at
difficulty 1, written damage, 0.7 s between attacks. One round is claw 25, anchor 28 + 24, flares 24 (the first in full,
four at a half), spouts 30 + 7, lamp 30, wave 32: 200 in 30.4 s of the Keeper's time, so **about 99 a minute**, about
103 with the claw twice as often (114 is the mark of the nine).

## What became of the phases

One entry in `phases`; Ebb, Flood and Dead Water and their names are gone, and no phase drives the sea any more.

- The sea is now part of the wave alone: it calls the water in and lets it out again.
- The maelstrom is gone; its turning water is the look of the pools.
- The three sweeping beams that could be jumped are one beam that only cover stops.
- The thinking enemies' cage and brine are no longer part of its nature: six abilities are enough.
