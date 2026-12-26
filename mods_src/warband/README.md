# Warband

A run modifier. With it all enemies think: they fight in squads, each
hero in a different way, and learn from how they are beaten. Nobody gets any more health or damage than without it, only
a better head. There are as many of them as in any other match: the limit is the one set in the lobby.

| What they do | What it means for you |
| --- | --- |
| **Squads** of up to 12. They gather out of reach, close a ring, and strike together | You have a few seconds before every strike, and hear it coming |
| **Waves.** Two squads strike at a time, three while you are open; the rest wait behind them, each on its own side | Break one and the next takes its place |
| **Falling back.** A squad that has lost more than half leaves for 3 s and comes again | Finish it, or it is back |
| **Dodging.** What flies at them from far away is sidestepped about every other time by the light ones, never from close by | Let them come nearer |
| **Leading.** Shots and blows on the ground go where you will be, and from afar shots fly up to 1.4 times as fast | Change direction: whoever dances is shot at where they stand |
| **Volleys.** Shooters fire by threes, a volley every 0.8 to 1.3 s, some ahead of you, some at you | Do not stand still, do not run straight |
| **Learning.** Fall in heaps, and they stand up to 60% wider; shot down while they wait, and they wait up to 70% less; dodge one kind of lead, and they take another | What worked on one planet works less on the next |

## Each hero

| | Navij | Hex | Ruda |
| --- | --- | --- | --- |
| What they fear | One spear that goes on through whatever it kills, and his lightning | Guns that never miss, and the mortar | The beam, and the fire round her |
| How they stand | The light behind the broad ones, in whom the spear sticks | Far off and wide apart, shields first, round to the back | Shooters on every side; nobody under her. From 12 m up nobody within reach of her beam at all |
| When they strike | When the spear is thrown and there is no mana for lightning, or after 5.5 s | After less than 3 s, or when the mortar is spent | When her mana or her fire is |
| Whom the director sends more of | Shields ×1.4, heavy ones ×1.3, shooters ×1.1 | Shields ×2, shooters ×1.7 | Shooters, by holding back the rest: light ones, heavy ones and shields ×0.6 |

**A hero high up.** Once Ruda is 12 m over the ground, everybody runs out from under her to where the beam ends, and follows
her from there: at 20 m up that is some 25 m to the side. Shooters fire from out there, their shots up to 1.8 times as fast. She
has to come down to hurt anybody. Without mana she is not kept away from, and those who dive still rise to her and do so. Boulders
and brine burst in the air where they should have met a hero who flies, and nobody shells the ground far below her.

**Elites** are as broad as they look: the others hide behind them, but they do not skip aside themselves. The hurt run to the one who
mends.

A hero of another mod is judged by their abilities; one who flies is treated like Ruda.

## Bosses

Bosses choose their attacks instead of drawing them: what reaches you where you will be, what is good against your hero,
what has hit you so far, and what they have not used for a while. Up to three follow one another without a pause; then the boss
is out of breath. They go for whoever hurts them most or is weakest, and every one of the game's three has two attacks more:

| Boss | Gets a runner | Gets who is out of reach |
| --- | --- | --- |
| The Rotting Tree | Roots across your way | Four boulders |
| The Buoy Keeper | A cage of spouts with one way out, towards its claw | Five gouts of brine |
| The Guardian | The ground bursts step by step along your way | Five fireballs |

A boss of another mod gets the same head, without new attacks.

Needs the game 0.5.0 or newer (mod API 1.30). Switch the modifier on in the lobby of a trial; the story takes none.

## Play it

```bash
godot --path . -- --mod-dev=mods_src/warband --mode=trial --modifiers=warband
# The same, beginning with a boss:
godot --path . -- --mod-dev=mods_src/warband --mode=trial --modifiers=warband --test-boss=guardian
```

## For other mods

The hook `warband.hero` is what the warband knows of a hero, asked once a player and hero (`heroes.gd` tells what every key means):

```gdscript
api.on("warband.hero", func(ctx: Dictionary) -> void:
	if ctx.character == "mymod_archer":
		ctx.profile.answers = ["mymod_volley"]  # while all of these are away, they rush
		ctx.profile.ring = 15.0                 # metres at which they gather
		ctx.profile.screen = true)              # the light ones hide behind the broad
```

The hook `warband.boss` is what a boss is about to do; the highest score wins:

```gdscript
api.on("warband.boss", func(ctx: Dictionary) -> void:
	if ctx.scores.has("mymod_stomp") and ctx.last == "mymod_roar":
		ctx.scores.mymod_stomp += 1.0)
```

An enemy of another mod finds its place by its definition (`kind.gd`): a shield goes first, a heavy one straight, a light one
round, one that shoots keeps off. One with a `behavior` of its own keeps it, and is only held back, sent in and kept out
of harm.

## Check it

```bash
tools/check_mod.sh mods_src/warband
godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/warband.gd
tools/tests/mods_net.sh warband 75
```
