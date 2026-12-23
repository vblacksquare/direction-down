class_name EnemyAppearView
extends RefCounted
## Client, for EnemyView: the enemies now coming into the world (EnemyAppear). It starts one when a record first
## tells of a freshly spawned enemy, plays it on a clock of its own, and says how the body is drawn meanwhile: the
## model's "appear" clip, or a walker rising out of the ground and a flyer condensing out of mist. The effect and the
## sound start with it.

## For this long after the first enemy packet of a level, a fresh spawn is one that was there already when this client
## came to it (it joined or returned), and is just drawn.
const JOIN_GRACE := 0.5
## A walker is up out of the ground at this share of the time; the rest it shakes itself off.
const UP_AT := 0.68
## How far under the ground it starts, in heights.
const DEPTH := 1.2
## A condensing flyer's look while its holes close: cold light at their edges instead of fire, no char.
const COLD := {"ember": Vector3(0.1, 0.34, 0.8), "ember_core": Vector3(0.45, 0.75, 1.0), "char_share": 0.0}


class Appearance:
	var gen := -1
	var type := 0
	var time := 0.0
	var length := 1.0
	var clip: EnemyAnim.Clip  # the model's own, null for the common way
	var flies := false
	var height := 1.0  # drawn, metres
	var after := 0.0  # seconds in when the effect and the sound begin
	var announce := Callable()  # plays them; empty once it has

	## How far along, 0..1.
	func share() -> float:
		return clampf(time / length, 0.0, 1.0)

	## A flyer without a clip is drawn on the forming layer.
	func forming() -> bool:
		return flies and clip == null


var active: Dictionary = {}  # slot -> Appearance
var _heard_at := -1.0
## Type -> the layer its condensing bodies are drawn on; only the types that fly and have no clip.
var layers: Dictionary = {}


## Another level.
func reset() -> void:
	active.clear()
	_heard_at = -1.0


## A layer for every kind that condenses: made with the living layers, so that the warm-up draws them too.
func add_layer(type: int, def: EnemyDef, anim: EnemyAnim, living: MultiMeshInstance3D) -> MultiMeshInstance3D:
	if def.fly_height <= 0.0 or EnemyAppear.clip_of(anim) or EnemyAppear.time_of(def, anim) <= 0.0:
		return null
	var layer := EnemyBurn.layer(living, def.height)
	layer.set_meta("ink", layer.material_overlay)
	var materials: Array = [layer.material_override]
	for surface in layer.multimesh.mesh.get_surface_count():
		materials.append(layer.multimesh.mesh.surface_get_material(surface))
	for material: Variant in materials:
		if material is ShaderMaterial:
			for name: String in COLD:
				(material as ShaderMaterial).set_shader_parameter(name, COLD[name])
	layers[type] = layer
	return layer


## An enemy packet came.
func heard(now: float) -> void:
	if _heard_at < 0.0:
		_heard_at = now


## The server says the enemy now in `slot` is fresh. at: where its feet are; size: how many times its type's body it is
## drawn; root: where the effect goes; off_terrain: it stands on a rock or a ruin, not on the ground.
func begin(slot: int, gen: int, type: int, def: EnemyDef, anim: EnemyAnim, at: Vector3, size: float, root: Node3D,
		now: float, off_terrain: bool) -> void:
	if _heard_at < 0.0 or now - _heard_at < JOIN_GRACE:
		return
	var length := EnemyAppear.time_of(def, anim)
	if length <= 0.0:
		return
	var a := Appearance.new()
	a.gen = gen
	a.type = type
	a.length = length
	a.clip = EnemyAppear.clip_of(anim)
	a.flies = def.fly_height > 0.0
	a.height = def.height * size
	active[slot] = a
	a.after = clampf(EnemyAppear.after_of(def), 0.0, maxf(length - 0.05, 0.0))
	var effect := EnemyAppear.effect_of(def)
	var sound := EnemyAppear.sound_of(def)
	var args := {"position": at, "radius": def.radius * size, "height": a.height, "seconds": length - a.after,
		"flies": a.flies, "def_id": def.id, "flat": off_terrain}
	a.announce = func() -> void:
		if effect != "" and is_instance_valid(root):
			Fx.show(effect, root, args)
		if sound != "":
			Sfx.play_at(sound, at)
	if a.after <= 0.0:
		_announce(a)


static func _announce(a: Appearance) -> void:
	if a.announce.is_valid():
		a.announce.call()
		a.announce = Callable()


## The appearance of the enemy of generation `gen` in `slot`, or null.
func of(slot: int, gen: int) -> Appearance:
	var a: Appearance = active.get(slot)
	return a if a and a.gen == gen else null


## cur: EnemyView's entries, for each enemy's own pace of time.
func step(delta: float, cur: Dictionary, time_dial: float) -> void:
	for slot: int in active.keys():
		var a: Appearance = active[slot]
		var c: Variant = cur.get(slot)
		if c == null or c[0] != a.gen:
			active.erase(slot)
			continue
		a.time += delta * float(c[14]) * time_dial
		if a.time >= a.after:
			_announce(a)
		if a.time >= a.length:
			active.erase(slot)


## How the body is moved off where it stands while it comes up without a clip: [offset (world), turn (in its own
## space, to go after its yaw), scale].
static func body(a: Appearance, slot: int) -> Array:
	if a.clip:
		return [Vector3.ZERO, Basis.IDENTITY, Vector3.ONE]
	var k := a.share()
	if a.flies:
		# It gathers: small and turning, then full with a little swell.
		var whole := clampf(k / 0.85, 0.0, 1.0)
		var grown := lerpf(0.35, 1.0, 1.0 - pow(1.0 - whole, 3.0)) + 0.08 * sin(PI * clampf((k - 0.6) / 0.4, 0.0, 1.0))
		var left := (1.0 - k) * (1.0 - k)
		return [Vector3(0.0, a.height * (0.5 * (1.0 - grown) - 0.25 * left), 0.0), Basis(Vector3.UP, 2.6 * left),
			Vector3.ONE * grown]
	# Two heaves out of the ground with a slip between them, then a shake.
	var up := 0.0
	if k < 0.3:
		up = 0.55 * _ease_out(k / 0.3)
	elif k < 0.4:
		up = 0.55 - 0.05 * _ease_out((k - 0.3) / 0.1)
	elif k < UP_AT:
		up = lerpf(0.5, 1.0, _ease_out((k - 0.4) / (UP_AT - 0.4)))
	else:
		up = 1.0
	var turn := Basis.IDENTITY
	var scale := Vector3.ONE
	var beat := slot * 1.7  # not all of them in step
	if k < UP_AT:
		# Nose up as it climbs out, struggling.
		turn = Basis(Vector3.RIGHT, 0.45 * (1.0 - up)) * Basis(Vector3.BACK, 0.09 * sin(a.time * 33.0 + beat) * (1.0 - k))
	else:
		var u := (k - UP_AT) / (1.0 - UP_AT)
		var die := (1.0 - u) * (1.0 - u)
		turn = Basis(Vector3.UP, 0.22 * die * sin(u * 26.0 + beat)) * Basis(Vector3.BACK, 0.17 * die * sin(u * 21.0))
		var squash := 0.09 * die * sin(u * 15.0)
		scale = Vector3(1.0 + squash * 0.5, 1.0 - squash, 1.0 + squash * 0.5)
	return [Vector3(0.0, -a.height * DEPTH * (1.0 - up), 0.0), turn, scale]


## How much of a condensing body is still missing, as EnemyBurn counts what has burnt.
static func missing(a: Appearance) -> float:
	return 1.0 - smoothstep(0.05, 0.9, a.share())


static func _ease_out(x: float) -> float:
	var left := 1.0 - clampf(x, 0.0, 1.0)
	return 1.0 - left * left * left
