class_name EnemyAppear
## How an enemy comes into the world (EnemyDef.appear). Server and clients work it out from the same data, the
## definition and the model's clips, so nothing about it is sent but the fact of a fresh spawn (EnemyCodec).
## While it lasts the enemy stands, harms nobody and can be hurt (EnemyWorld.appearing); clients show it
## (EnemyAppearView). A model with a one-shot clip named exactly "appear" plays it and takes its length;
## otherwise walkers rise out of the ground and flyers condense out of mist.

const CLIP := "appear"
## A definition's own "time", seconds.
const MIN_TIME := 0.1
const MAX_TIME := 5.0
## Without a clip or a time of its own: longer for a taller body.
const BASE_TIME := 0.7
const TIME_PER_METRE := 0.18
const MOST_TIME := 1.2
## The game's effects (Fx.BUILTIN, so a mod may draw over them) and sounds, of walkers and of flyers.
const RISE := "enemy_rise"
const CONDENSE := "enemy_condense"
const FIELDS := ["time", "effect", "sound", "after"]


## The clip the model appears with, or null.
static func clip_of(anim: EnemyAnim) -> EnemyAnim.Clip:
	var clip: EnemyAnim.Clip = anim.clips.get(CLIP) if anim else null
	return clip if clip and not clip.loop and clip.duration() > 0.0 else null


## Seconds an enemy of `def` takes to come into the world, 0: it is simply there. anim: its model's.
static func time_of(def: EnemyDef, anim: EnemyAnim) -> float:
	if not def.boss.is_empty():
		return 0.0  # a boss arrives in its own way (BossFight)
	if def.appear.has("time"):
		return float(def.appear.time)
	var clip := clip_of(anim)
	if clip:
		return clip.duration()
	return minf(BASE_TIME + TIME_PER_METRE * def.height, MOST_TIME)


## The effect drawn round it (an id of Fx.show), "" for none.
static func effect_of(def: EnemyDef) -> String:
	return str(def.appear.get("effect", CONDENSE if def.fly_height > 0.0 else RISE))


## The sound it comes with, "" for none.
static func sound_of(def: EnemyDef) -> String:
	return str(def.appear.get("sound", CONDENSE if def.fly_height > 0.0 else RISE))


## Seconds into the appearance when its effect and sound begin: for a body that is not at the ground at once, such as
## one that drops in from above.
static func after_of(def: EnemyDef) -> float:
	return float(def.appear.get("after", 0.0))


## EnemyDef.appear as the game keeps it: "none" or false is {"time": 0.0}; fields that are wrong are left out
## (problems() says which).
static func read(value: Variant) -> Dictionary:
	if (value is String and value == "none") or (value is bool and not value):
		return {"time": 0.0}
	var out := {}
	if value is Dictionary:
		var time: Variant = value.get("time")
		if (time is float or time is int) and (float(time) == 0.0 or (float(time) >= MIN_TIME and float(time) <= MAX_TIME)):
			out.time = float(time)
		var after: Variant = value.get("after")
		if (after is float or after is int) and float(after) >= 0.0 and float(after) <= MAX_TIME:
			out.after = float(after)
		for key: String in ["effect", "sound"]:
			if value.get(key) is String:
				out[key] = value[key]
	return out


## What is wrong with an `appear` as a mod wrote it, one line each.
static func problems(value: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if value == null or (value is String and value == "none") or (value is bool and not value):
		return out
	if not value is Dictionary:
		out.append("appear is \"none\", false or a dictionary with %s" % ", ".join(FIELDS))
		return out
	for key: Variant in value:
		if str(key) not in FIELDS:
			out.append("appear: unknown field \"%s\"%s" % [key, ModCheck.hint(str(key), FIELDS)])
	var kept := read(value)
	if value.has("time") and not kept.has("time"):
		out.append("appear.time is 0 (none) or %s to %s seconds, not %s" % [MIN_TIME, MAX_TIME, value.time])
	if value.has("after") and not kept.has("after"):
		out.append("appear.after is 0 to %s seconds, not %s" % [MAX_TIME, value.after])
	for key: String in ["effect", "sound"]:
		if value.has(key) and not kept.has(key):
			out.append("appear.%s is an id or \"\" for none" % key)
	return out
