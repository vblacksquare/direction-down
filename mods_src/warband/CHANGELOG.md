# Changelog

## 1.2.0

For the game 0.4.0 and newer (mod API 1.29).

- No limit of 100 enemies any more: there are as many as the match allows, as without the modifier.

## 1.1.0

For the game 0.4.0 and newer (mod API 1.29).

- Bosses use the volleys the game has given them, at those who fly above all, also right overhead.
- A hero whose ability a shard of a dead star has changed is no longer taken for one with nothing to answer with, and is not
  rushed all the time. The warband goes by the radius an ability has at its level.
- Bosses keep a distance that suits their new size.
- The roots of the Rotting Tree reach a hero who runs in a curve, who was never hit by them; there is still a way out between
  them. What a boss never hits with, it uses less.

## 1.0.0

For the game 0.3.1 and newer (mod API 1.28).

- The run modifier Warband: no more than 100 enemies at once, in squads that surround, strike in waves, dodge, lead their
  shots and fall back.
- They fight Navij, Hex and Ruda each in a different way, the director sends more of those who suit the hero, and they
  learn from how they are beaten as the run goes on.
- Bosses choose and chain their attacks to suit the hero; the game's three have two attacks more each.
- The hooks `warband.hero` and `warband.boss` for other mods.
