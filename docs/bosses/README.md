# How the bosses are made

The rules every boss of the game keeps to since December 29, 2026. Denis found them dull and their phases worthless: "better to
make their intelligence and abilities cooler". The model is Risk of Rain 2, whose ordinary bosses have no phases at all.
Numbers of health and damage: [../rebalance/bosses.md](../rebalance/bosses.md). Keys: [../modding.md](../modding.md), "Bosses and finales".

## Two attacks are enough (since January 1, 2027)

Denis found the bosses of December 29 samey all the same: giants that walk up to the hero, with five to seven attacks made by
one list of jobs, nearly all answered by stepping off a red circle. In Risk of Rain 2 "even two are enough to be cool".
So they are remade one by one, each after he has agreed to it, and for a remade one this goes before what is written below:

- **Two attacks that work together**, one of which no other boss has. What the first leaves, the second uses, and the hero can turn it
  against the boss.
- **A body and a way of moving of its own.** Not one more giant that walks up.
- **Fewer blows, heavier ones**: up to about 60 of 100 health with a windup of two seconds or more. The damage a minute stays near 114.

Remade: [the Rotten Tree](rotten_treant.md). The others are still as the rules below made them.

## No phases

- One entry in `phases`, `{"below": 1.0, "items": {...}}`, without `name_key`. Every ability is there from the first second.
- No health gate, no immunity, no attack that comes or goes at a share of health, no names of phases on the bar or in `lang`.
- What the phases carried and is good (an attack, a look, a sound) is kept as an ability or as plain wear of the body
  (`bearings`, `charge`) that changes nothing in the rules of the fight. What only marked a phase goes, with its texts.
- The engine keeps `phases` for mods and for the mini-bosses. Do not take it out.

## What makes one worth fighting

1. **Four to six abilities, each with a job of its own** (until it is remade, see above). Two that are answered the same way are one ability.
   - *Pressure*: short cooldown, cheap, keeps the hero moving.
   - *Distance*: it closes in, drags the hero to it, or takes a better place. Kiting it in a circle must not be the whole fight.
   - *Ground*: something that stays a while (a pool, spikes, roots, a wall) and takes room away.
   - *Air*: a `volley` or the like that reaches a hero 12 m up. Ruda flies.
   - *Signature*: once in 20-40 s, seen and heard long before, changes what everybody does for those seconds. The one thing the
     player tells a friend about. It has an answer other than "run": break the line of sight, get under it, shoot something down.
2. **It moves while it attacks.** A boss used to stand still in every attack. `"moves": 0.3-0.8` on an attack lets it walk on at that
   share of its speed. At least one or two attacks on the move; the heavy ones stay rooted, and that is their price.
3. **It reads the hero.** `boss.nature` (`stance`, `extra`, `chains`, `against`) is weighed by the common head
   (`mods/core/warband/bosses.gd`); its own `behavior` and the hook `boss.choose` do the rest. It should notice at least: a hero who
   hangs in the air, one who hides behind cover, one who hugs its legs, one who runs in a circle, and an ability just spent.
   The four heroes: Navij (spear, close), Hex (guns, far), Ruda (beam, flies), Toll (two-handed sword, close).
4. **It can be punished.** After a heavy blow it is open for 1.5-3 s (`recover`). A player who learns it is rewarded.
5. **Abilities make sentences.** One sets up the next (drag, then claw). The pairs go into `chains`, and each pair can be got out of.

## Limits

- Everything is shown before it lands. The damage in an attack is written without the boss's own `damage_pct` 30: at most 32,
  at most 25 with a windup of 1.1 s or less. About 114 damage a minute at one hero who dodges what can be dodged. A drag, a hold or
  a stun is never followed by a blow that cannot be avoided any more.
- **No faster shots**: Denis finds the enemies' too fast as they are. Hit by aim, timing and place.
- Health, `health_per_difficulty`, `health_difficulty_power` and `stats` are set for all of them together. Do not change them.
- Blows from the body grow with the boss (`size_pct` 50), leaps and falling things do not (`"grows": false`).
- Events over the network, never a synced path. The server decides, clients draw.
- Look: chunky, frightening, natural materials, no neon. Sounds: no squeals ([../sounds.md](../sounds.md)).

## How to do it with what there is

- Something that stays on the ground: a shape with `hold`, cast in nobody's name, `world.enemy_attacks.cast(def, -1, at)`. The boss
  is free meanwhile. Such a cast has neither the boss's size nor its 30%, so write both into it. Call it off when the boss dies.
- Something that seeks the hero and can be shot down: a small enemy that is summoned, not a projectile. Projectiles fly straight.
- An ability that fits no shape: `api.attack_shape` in the boss's own file (`outline`, `aim`, `strike`, `hold`, `draw`).
- `mods/core/warband/bosses.gd`, `src/` and the files of other bosses belong to all. If something is missing there, do without and
  write it into the report.
- API 1.34 is this whole rework: `moves` of an attack and `nature` of a boss. Do not raise it again.

## What Risk of Rain 2 does

- A boss picks by distance, line of sight and cooldown, in a fixed order of preference, not by dice.
- Stone Titan: a beam that only cover stops, fists out of the ground under the feet, stones that hang over it and shoot.
- Wandering Vagrant: a nova everybody has to flee or hide from; a slow bomb that seeks and can be shot down.
- Imp Overlord: blinks to whoever is 20 m away; spikes that stay in the ground and go off.
- Grovetender: hooks on chains that drag to it; wisps that seek and can be shot down.
- Clay Dunestrider: drinks from everybody it has caught until it is shot out of it.
- Beetle Queen: pools of acid that stay. Magma Worm: the ground tells where it comes out.
