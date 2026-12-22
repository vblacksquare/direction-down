class_name ProjectileView
extends Node3D
## Client side of ProjectileWorld: flies every launched projectile itself (ProjectileMotion)
## and draws each type with one MultiMesh. The server's "pend" event stops it where it really hit;
## if that event is lost, the projectile still stops at the ground or when its life runs out.

const IMPACT_TIME := 0.25
## Drawn bigger than the hit radius and stretched along the flight, so a shot reads at a distance.
const DRAW_SCALE := 1.6
const STRETCH_PER_SPEED := 0.12

var paused := false
var _level: Level
var _defs: Array[ProjectileDef] = []
var _layers: Array[MultiMeshInstance3D] = []
## network id -> [type, position, velocity, age]
var _flying: Dictionary = {}


func setup(level: Level) -> void:
	_level = level
	_defs = ProjectileMotion.type_table()
	for def in _defs:
		var sphere := SphereMesh.new()
		sphere.radius = def.radius
		sphere.height = def.radius * 2.0
		sphere.radial_segments = 8
		sphere.rings = 4
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = sphere
		mm.instance_count = 32
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = Palette.glow(def.color, 8.0)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_layers.append(mmi)


func launch(id: int, type: int, from: Vector3, velocity: Vector3) -> void:
	if type < _defs.size():
		_flying[id] = [type, from, velocity, 0.0]


func stop(id: int, at: Vector3, splash: float) -> void:
	var f: Variant = _flying.get(id)
	var color := Color.WHITE
	if f != null:
		var def := _defs[f[0]]
		color = def.color
		_flying.erase(id)
		if def.hit_sound != "":
			Sfx.play_at(def.hit_sound, at)
	_impact(at, color, splash)


func _process(delta: float) -> void:
	if paused:
		return
	var counts: Array[int] = []
	counts.resize(_layers.size())
	for id: int in _flying.keys():
		var f: Array = _flying[id]
		var def := _defs[f[0]]
		var m := ProjectileMotion.advance(f[1], f[2], def.gravity, delta)
		f[1] = m[0]
		f[2] = m[1]
		f[3] += delta
		if f[3] > def.life or ProjectileMotion.blocked(_level, f[1]):
			_flying.erase(id)
			continue
		var mm := _layers[f[0]].multimesh
		var n := counts[f[0]]
		if n >= mm.instance_count:
			mm.instance_count *= 2
		mm.set_instance_transform(n, Transform3D(_stretch(f[2]), f[1]))
		counts[f[0]] = n + 1
	for t in _layers.size():
		_layers[t].multimesh.visible_instance_count = counts[t]
	Perf.value("projectiles", _flying.size())


## Scales the ball into a streak along the velocity.
func _stretch(v: Vector3) -> Basis:
	var speed := v.length()
	if speed < 0.01:
		return Basis().scaled(Vector3.ONE * DRAW_SCALE)
	var up := Vector3.UP if absf(v.y) < speed * 0.99 else Vector3.RIGHT
	var b := Basis.looking_at(v / speed, up)
	return b * Basis().scaled(Vector3(DRAW_SCALE, DRAW_SCALE, DRAW_SCALE * maxf(1.0, speed * STRETCH_PER_SPEED)))


## The impacts on screen now.
func impact_count() -> int:
	return get_child_count() - _layers.size()


## A flash where it hit; a flat ring the size of the splash for area shots.
func _impact(at: Vector3, color: Color, splash: float) -> void:
	# The ring of an area shot shows where it hurt: it is never left out.
	if splash <= 0.0 and not EffectLoad.roll([at]):
		return
	var shine := EffectLoad.shine([at])
	var mi := MeshInstance3D.new()
	var mesh: PrimitiveMesh
	if splash > 0.0:
		var ring := CylinderMesh.new()
		ring.top_radius = splash
		ring.bottom_radius = splash
		ring.height = 0.05
		mesh = ring
		at.y = _level.height_at(at.x, at.z) + 0.05
	else:
		var ball := SphereMesh.new()
		ball.radius = 0.3
		ball.height = 0.6
		mesh = ball
	mi.mesh = mesh
	# Its own material, since it fades out (the shared glow materials are cel-shaded and opaque).
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.0 * shine
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = at
	var tw := mi.create_tween()
	tw.set_parallel(true)
	if splash <= 0.0:
		tw.tween_property(mi, "scale", Vector3.ONE * 1.8, IMPACT_TIME)
	tw.tween_property(mat, "albedo_color:a", 0.0, IMPACT_TIME)
	tw.chain().tween_callback(mi.queue_free)
