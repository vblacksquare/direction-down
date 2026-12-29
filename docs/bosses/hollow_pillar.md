# The Pillar (`hollow`)

It holds the vault of its hall up on its back and one hand, so it fights with the other. The fight turns on the moment
it lets go. Code: [hollow_pillar.gd](../../mods/core/hollow_pillar.gd), looks: `hollow_pillar_fx.gd`. Keys and limits:
[README.md](README.md).

## Abilities

Damage is as written; the boss's `damage_pct` 30 is added to it (the vault and its stones have it written in).

| Ability | Cooldown | Windup | Damage | What it does | What answers it |
|---|---|---|---|---|---|
| Slam | 6 | 1.4 | 28, wave 18 | free hand flat on the floor, a ring 20 m out | jump the ring, step off the hand |
| Throw | 6.5 | 1.2 | 3 × 10 | rocks from its back, walking; reaches who flies | step aside, stand behind a stone |
| Shake | 11 | 1.8 | 22 | stones fall under every hero and round it | leave the circle |
| Breaker | 8 | 1.4 | 26 | the crack runs to a fallen stone, which bursts past it | do not stand behind that stone |
| Breath | 12 | 2.6 | 28 | a cone that draws to the mouth, then bites | get out sideways, let it swallow a stone |
| Let go | 32 | 1.5 + 10 | 30 (39) | the vault sinks on everybody | force it, or take shelter |

**Stones** that fall stay 24 s as solid cover (at most 7). It smashes those it walks into. One that falls on it takes 3%
of its health: stand by it while it shakes the vault. None is left where somebody stands.

**The breath** eats small creatures (not allies). A stone in the cone chokes it: nobody is bitten, it loses 3% and stands
open for 3 s.

**Let go** (not in the first 14 s). It fights with both hands, 60% faster on its feet, while the vault comes down for
10 s: smash (30, wave 24, 28 m, every 6 s), hurl (4 × 8, every 5 s), breath (every 9 s), and a stone shed under every
hero every 2.8 s (13, or 17 landed). Pale rings show the safe places.

- **Make it take the vault up**: 4% of its health in those seconds, or a shed stone on its back. It drops to a knee and
  is open for about 3 s.
- **Or shelter**: within 9 m of it (no higher than 14 m) or within 4.6 m of a fallen stone. Otherwise 39 and thrown down,
  wherever one is. It braces for the last 2.4 s and does nothing else.

## How it thinks

- Holds 5 m, walks on while it throws.
- Lets go as soon as it may. Bursts a stone only when a hero is by one, and rather when they hide behind it.
- Throws and shakes more at who is in the air; slams who hugs its legs or runs round it.
- Chains: breath → slam; shake → breaker or throw; throw → shake or breath; breaker → slam. With both hands: smash →
  hurl → breath → smash.
- Against Ruda more rock and ceiling; against Hex more breath and breaker; against Navij and Toll more slam.

## The four heroes

- **Navij**: under its back is shelter; jump the rings; step back after the slam to strike in its rest.
- **Hex**: keep a stone between, but not while its crack runs there; the far shelter is a stone.
- **Ruda**: the rings pass under her, rock and ceiling do not; the vault reaches her, come down under it or by a stone.
- **Toll**: close as Navij; its knee after a forced take-up is his time.

## Damage a minute

By the count of [../rebalance/bosses.md](../rebalance/bosses.md) (one attack in four hits, further shots at half,
0.7 s between two): about 96 while it holds the vault and 108 with a let go every 33 s. The goal was 114. Nothing was
simulated or played.

## What became of the phases

Three phases by health (under the vault, cracks, collapse) are gone: one phase with every ability. The vault giving way
is now the ability "Let go", again and again. The look with both arms free is what it wears during it. The collapse ring
and the second phase's speed bonus are gone.
