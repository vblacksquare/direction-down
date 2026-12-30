class_name AnimStates
extends RefCounted
## The animation states every character, hero or enemy, is expected to have, and what plays when a model
## lacks one. The game always asks for the state; a model provides only the clips it has.
##
## A missing clip is replaced by the first clip its state's FALLBACKS name that the model has (the
## nearest look-alike), and by "idle" when none of them is there. The states in KEEP_IF_MISSING are
## reactions laid over what is going on: when neither they nor a look-alike exist, nothing changes.
##
## Variants: a model may hold several clips for one state, "<state>" and/or "<state>_<n>" (death,
## death_2, death_3...). One of them is picked each time the state begins.

## The one clip every model must have, and the last stand-in for any state.
const IDLE := "idle"

## state -> look-alikes, nearest first. "idle" ends every chain and is not listed.
const FALLBACKS := {
	"idle": [],
	# On the ground.
	"walk": ["move", "run"],
	"run": ["move", "walk"],
	"move": ["walk", "run"],  # the older name of an enemy's walk; a walk or run stands in for it
	"crouch": [],
	"crouch_walk": ["crouch", "walk"],
	"slide": ["crouch"],
	"dash": ["run", "walk"],
	# Nearly dead (players).
	"weak_idle": [],
	"weak_walk": ["walk", "move", "run"],
	"weak_run": ["run", "move", "walk"],
	"stunned": [],
	# In the air.
	"jump": ["takeoff", "fly_up"],
	"air_jump": ["jump", "takeoff", "fly_up"],
	"fall": ["fly_down"],
	"land": [],
	# Flight: taking off, climbing, sinking, holding still in the air, going somewhere.
	"takeoff": ["jump", "fly_up", "hover"],
	"fly_up": ["takeoff", "hover", "jump"],
	"fly_down": ["fall", "hover"],
	"hover": ["fly_up", "fly_down"],
	"fly": ["hover", "fly_up", "fly_down"],
	# Reactions and the end.
	"attack": [],
	"draw": [],  # taking the next thing to throw
	"hurt": [],
	"stagger": [],  # hit hard: it reels
	"roar": [],
	"death": [],
	# Dead in the air, until the ground, and from the blow of the ground on (players; only a model with both has them).
	"death_fall": ["death"],
	"death_land": ["death"],
	"revive": [],
	"appear": [],
}

## States that keep the current clip, rather than idle, when the model has nothing like them.
const KEEP_IF_MISSING := ["draw", "hurt", "stagger", "roar", "land", "revive", "appear"]


## The clip to play for `state` among the clip names `clips` (anything `has()` works on: Array,
## Dictionary, PackedStringArray). Variants count: "death_2" alone stands for "death". "" when the state
## is in KEEP_IF_MISSING and nothing stands in for it; otherwise the result is a clip of `clips`, "idle" at
## worst (the caller makes sure the model has an idle).
static func resolve(state: String, clips: Variant) -> String:
	var names := names_of(clips)
	for name: String in [state] + FALLBACKS.get(state, []):
		var found := _first_variant(name, names)
		if found != "":
			return found
	return "" if state in KEEP_IF_MISSING else IDLE


## Every variant of the clip `base` among `clips`: "<base>" and "<base>_<n>", in name order.
static func variants(base: String, clips: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	for name: String in names_of(clips):
		if name == base or (name.begins_with(base + "_") and name.substr(base.length() + 1).is_valid_int()):
			out.append(name)
	out.sort()
	return out


## The variant of `state` to play this time (seed picks one; pass a per-character number), going through
## resolve() first. "" as resolve() gives it.
static func pick(state: String, clips: Variant, seed: int = -1) -> String:
	var clip := resolve(state, clips)
	if clip == "":
		return ""
	var base := _base_of(clip)
	var all := variants(base, clips)
	if all.size() <= 1:
		return clip
	var i := randi() if seed < 0 else seed
	return all[posmod(i, all.size())]


## True when the model has the state's own clip (or a variant of it), not a stand-in.
static func has_own(state: String, clips: Variant) -> bool:
	return not variants(state, clips).is_empty()


static func names_of(clips: Variant) -> PackedStringArray:
	if clips is Dictionary:
		return PackedStringArray(clips.keys())
	return PackedStringArray(clips)


static func _first_variant(base: String, names: PackedStringArray) -> String:
	if base in names:
		return base
	var all := variants(base, names)
	return all[0] if not all.is_empty() else ""


## "death_2" -> "death"; a name without a numbered suffix is its own base.
static func _base_of(clip: String) -> String:
	var cut := clip.rfind("_")
	if cut > 0 and clip.substr(cut + 1).is_valid_int():
		return clip.substr(0, cut)
	return clip


## One of `count` variations at random, but not the last one again (-1: there was none). For looks only.
static func another(count: int, last: int) -> int:
	if last < 0 or count < 2:
		return randi() % count
	return (last + 1 + randi() % (count - 1)) % count
