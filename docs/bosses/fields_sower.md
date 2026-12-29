# The Last Sower (`barren_fields`)

A starved giant of dry stalks bent over the beam of a plough. Its weapon is its field: what it tears stays torn, what it
sows into the torn earth stays standing, and at the reaping all of it is turned on the heroes. Rules: [README.md](README.md).
Code: `mods/core/fields_sower.gd`, looks `fields_sower_fx.gd`, tests `tools/tests/fields_sower.gd`.

## Abilities

Damage as written in the attack (the boss's own 30% comes on top). Cooldown, windup and recovery in seconds.

| Ability | Job | CD | Windup / recover | Damage | What answers it |
|---|---|---|---|---|---|
| Sweep (`fields_sweep`): the beam low in a 160° arc, 12 m | pressure | 5 | 1.4 / 0.8 | 28 | jump it, or get behind |
| Tread (`fields_tread`): the share wrenched round, 7 m round its legs | against huggers | 9 | 1.1 / 1.8 | 25 | walk out; a jump does not clear it |
| Furrows (`fields_furrow`): three strips, 33 m; drags to the Sower | distance, ground | 8 | 1.5 / 1.5 | 30 | step between the strips |
| Seed (`fields_seed`): volley of nine, and seed into open furrows | air | 9 | 1.3 / 0.7 | 10 a seed | keep moving; break what comes up |
| Reaping (`fields_march`): a march, then the mowing and the last cut | signature | 30 | 3.0 / 1.0, harvest 1.4 / 3.0 | 32, 18, 14-32 | see below |

- **Open furrows** stay 20 s where a furrow was torn: whoever wades one is 35% slower. No damage.
- **Stalks** come up where seed falls into an open furrow (also 4 more thrown at them, one more a hero, up to 8). Solid,
  3.2 m high, 1.2% of the Sower's health, 30 s, at most 10, never closer than 2.8 m, so there is a way between two.
- **Reaping.** A long creak with the beam raised (3 s), then it walks a furrow 27 m long at 7.35 m/s. Every standing
  stalk is shown with a ring of 4 m and flings its chaff (up to 16 m high) in turn, the nearest first, and is gone. A
  stalk broken in time flings nothing. One hero takes two chaff blows at most. Then the last cut all round it: radius
  10.5 m and 1.8 m more a stalk (25 m at most), damage 14 and 2.5 more a stalk (32 at most). Jumped over. Then it stands
  open for 3 s. **So the party chooses which stalks to clear, and where to stand when the rest go off.**

## How it moves and picks

- Walks at 2.2 m/s; walks on in the sweep (35%) and the seed (50%). Rooted in the furrows, the tread and the harvest.
- **Unwatched:** if its target is over 10 m off and looks away for half a second, it comes on at 5.9 m/s with a creak and
  dust, until looked at or within 10 m. Its own `behavior`; there is no stance.
- Chains: furrows → seed or sweep; seed → furrows or reaping; sweep → tread or furrows; tread → seed or furrows.
- `boss.choose`: the tread for whoever is near and more for one behind it; furrows for one behind cover, one circling and
  one who has just spent an ability; seed for one behind cover and when furrows are open; the reaping the more stalks
  stand, and hardly ever at one in the air over a bare field.

## The four heroes

- **Navij** (spear, close): jumps the sweep, leaves the tread's ring, cuts stalks down on the way, punishes the 3 s.
- **Hex** (guns, far): stands between the strips, which are wider apart with distance; shoots the stalks they want gone
  before the creak. Turning their back to run brings it on fast.
- **Ruda** (beam, flies): over the sweep, the tread and the furrows; seed and chaff reach them. The beam cuts stalks.
  Area fire (ignition, the sea) does not hurt a stalk.
- **Toll** (sword, close): as Navij; the tread is weighed more against them.

## Damage a minute

One hero hit by one attack in four, difficulty 1, attacks used in equal numbers as cooldowns allow: about 2 reapings and
2.4 each of the other four a minute. Seed counts its first shot whole and two halves (20). Written:
(2.4 × (28 + 25 + 30 + 20) + 2 × (32 + 14 + 22)) / 4, and a few sprouts ≈ **101 a minute**, ≈ 130 as it lands (chaff and
sprouts are nobody's and get no 30%). The mean of the old table is 114 written.

## What became of the phases

Gone, with their names and the items `fields_sheaf` and `fields_reaping`; everything is there from the first second.
The reaping march of the third phase is now the signature (cooldown 13 → 30, with stalks and a last cut). The furrows
torn underfoot (`fields_rows`) gave their clip to the tread. The furrows, the beam and the seed stayed and grew.
