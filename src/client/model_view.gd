class_name ModelView
extends Node3D
## A ready `view` (api.model_view): a .glb with its textures and, if it has an AnimationPlayer, the clip of what the
## body is doing: clips named like the game's states (AnimStates: idle, walk, run, attack, hurt, death, hover...) or
## like an attack's `anim`; a clip a model lacks has a stand-in.

const BLEND := 0.15
## Clips of these states go round; the others play once.
const LOOPING: Array[String] = ["idle", "walk", "run", "move", "hover", "fly_up", "fly_down", "fall", "crouch_walk"]
## A fallen body lies this long after its death clip, seconds.
const CORPSE_TIME := 3.0

var animations: AnimationPlayer
var corpse_time := CORPSE_TIME
var _clip := ""


## The `view` that builds one. options: "height" (metres the model is scaled to; default that of the body, 0: as the
## file is), "scale", "yaw" (degrees, for a model that does not face -Z), "corpse" (seconds a dead one lies).
static func view_of(path: String, options: Dictionary = {}) -> Callable:
	return func(_world: Node, info: Dictionary) -> Node3D: return ModelView.create(path, info, options)


static func create(path: String, info: Dictionary, options: Dictionary = {}) -> ModelView:
	var scene := ModFiles.scene(path)
	var model := scene.instantiate() as Node3D if scene else null
	if model == null:
		return null
	var out := ModelView.new()
	out.add_child(model)
	Models.dress(model)
	out.corpse_time = float(options.get("corpse", CORPSE_TIME))
	model.scale *= float(options.get("scale", 1.0))
	model.rotation.y += deg_to_rad(float(options.get("yaw", 0.0)))
	var height := float(options.get("height", info.get("height", 0.0)))
	var top := _top(model)
	if height > 0.0 and top > 0.001:
		model.scale *= height / top
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		out.animations = players[0]
		for name in out.animations.get_animation_list():
			if _base(name) in LOOPING:
				out.animations.get_animation(name).loop_mode = Animation.LOOP_LINEAR
		out.on_state("idle", randf() * 2.0)
	return out


## The clip of a state, or "" when the model has no animation at all.
func clip_of(state: String) -> String:
	if animations == null:
		return ""
	var name := AnimStates.resolve(state, animations.get_animation_list())
	if name != "" and not animations.has_animation(name):  # not even an idle
		name = animations.get_animation_list()[0]
	return name


## How long the clip of a state runs, seconds; 0 without one.
func clip_length(state: String) -> float:
	var name := clip_of(state)
	return animations.get_animation(name).length if name != "" else 0.0


func on_state(state: String, time: float) -> void:
	var name := clip_of(state)
	if name == "":
		return
	_clip = name
	var clip := animations.get_animation(name)
	animations.clear_queue()
	animations.play(name, BLEND)
	animations.seek(fposmod(time, clip.length) if clip.loop_mode != Animation.LOOP_NONE and clip.length > 0.0
		else time)


func on_hit() -> void:
	if animations and animations.has_animation("hurt") and _base(_clip) != "attack":
		animations.play("hurt", BLEND)
		animations.seek(0.0)
		if _clip != "":
			animations.queue(_clip)


func on_death(_death: Dictionary) -> float:
	if animations == null or not animations.has_animation("death"):
		return 0.0
	animations.clear_queue()
	animations.play("death", BLEND)
	return animations.get_animation("death").length + corpse_time


func on_rate(rate: float) -> void:
	if animations:
		animations.speed_scale = rate


static func _base(clip: String) -> String:
	var cut := clip.rfind("_")
	return clip.substr(0, cut) if cut > 0 and clip.substr(cut + 1).is_valid_int() else clip


## The top of the model above its origin, metres.
static func _top(model: Node3D) -> float:
	var top := 0.0
	var found := model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		found.append(model)
	for mi: MeshInstance3D in found:
		if mi.mesh:
			var at := Models._placed(mi, model)
			top = maxf(top, (model.transform * at * mi.mesh.get_aabb()).end.y)
	return top
