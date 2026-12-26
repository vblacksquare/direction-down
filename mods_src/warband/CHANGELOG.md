# Changelog

## 1.3.1

For the game 0.5.0 and newer (mod API 1.30).

- Shots of the warband fly as fast as the game's own again: they were up to 1.4 times as fast from afar, and 1.8 times at a hero high
  up. They still go where the hero will be.

## 1.3.0

For the game 0.5.0 and newer (mod API 1.30).

- A hero who flies higher than 12 m no longer has the warband standing in her beam: everybody runs out of its reach, follows her
  there, and shoots from there. When she is out of mana they come back.
- Shots hit more: from afar they fly up to 1.4 times as fast, at a hero high up 1.8 times.
- Boulders and brine burst in the air beside a hero who flies.
- Ruda gets a volley every 1.2 s instead of every 1.5 s.
- Navij is pressed less: 6 of a squad at him at once instead of 8, a volley every 1.3 s instead of every 0.9 s, and fewer shields,
  heavy ones and shooters are sent against him.
- What dives at a hero in the air is no longer turned away to the ground below her, and nobody shells the ground or blinks there.
- Navij has lightning while his spear is away: he is rushed when there is no mana for it either.
- Levels raise the numbers of an ability one by one: the warband goes by the reach and the radius themselves.
- Elites are as big as they look: they do not skip aside, others hide behind them, and the hurt run to the one who mends.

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
