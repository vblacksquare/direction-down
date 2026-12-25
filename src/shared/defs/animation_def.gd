class_name AnimationDef
extends RefCounted
## An animation of the hero (ModApi.animation). With `state` it takes that action's place for every character;
## without it, characters (CharacterDef.animations), abilities (AbilityDef.animation) and Player.play_animation
## name it by id. The clip comes from `build`, from `file`, or from the model itself (`clip`); with none of the
## three it only changes the speed and blending of the model's own clip. Looks only: what a blow or a dash does
## and when is the server's.

## The actions a definition may take the place of.
const EXTRA_STATES := ["attack_heavy", "throw", "cast"]

var id := ""
var state := ""
## A clip of `file`, or of the hero's model when there is no file. With a file, "" means the id.
var clip := ""
## A .glb with clips for the model's skeleton; relative to the mod's folder, or a res:// path.
var file := ""
## func(model: Node3D) -> Animation: makes the clip in code.
var build := Callable()
## How fast it plays.
var speed := 1.0
## Seconds it takes to fade in; below 0: the game's own.
var blend := -1.0
## Whether it repeats (bool); null: as the game's clip of this state does.
var loop: Variant = null
## Only the body from the waist up plays it, over whatever the legs are doing (ClipLayer). For a model that is not on the
## hero's skeleton and has the bones "hips" and "spine"; on another it plays over the whole body. For the state "hurt":
## only the jolt itself is laid over the pose (FlinchLayer).
var upper := false
## With `upper`: the torso and the arms follow the look up and down.
var aim := false
## With `upper`: how far, 0 to 1, the hips, the legs and the height of the body follow the clip too while he stays where he
## is; the faster he goes the less of it is left.
var legs := 0.0
## With `upper`: above 0 the clip repeats, and playing it again only prolongs it: it goes on for this many seconds after
## the last time. For what is held, like a beam that plays it with every pulse. Another clip interrupts it.
var held := 0.0
## How far the light on the body flares while it plays, 0 to 1: the glow of CharacterDef.surfaces, hottest in the hand.
var flare := 0.0
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = FormerIds.today(str(d.get("id", "")))
	state = str(d.get("state", state))
	clip = str(d.get("clip", clip))
	file = str(d.get("file", file))
	build = d.get("build", build)
	speed = maxf(float(d.get("speed", speed)), 0.05)
	blend = float(d.get("blend", blend))
	loop = d.get("loop", loop)
	upper = bool(d.get("upper", upper))
	aim = bool(d.get("aim", aim))
	legs = clampf(float(d.get("legs", legs)), 0.0, 1.0)
	held = maxf(float(d.get("held", held)), 0.0)
	flare = clampf(float(d.get("flare", flare)), 0.0, 1.0)
	if file != "" and clip == "":
		clip = id
	mod_id = p_mod_id


## Whether it brings a clip, not only speed and blending.
func has_source() -> bool:
	return build.is_valid() or file != "" or clip != ""


static func states() -> Array:
	return AnimStates.FALLBACKS.keys() + EXTRA_STATES
