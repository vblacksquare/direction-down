extends Node3D
## Clients, looks only: the thrown spear of the mire's fisher (mire_fauna.gd) under its attack's telegraph. It leaves
## the hand as the animation lets go of it, arcs over, sticks in the bog where the blow lands and trails its line back
## to whoever threw it, until the fisher has come and taken it (the telegraph goes with the attack).

## When in the windup the spear leaves the hand, seconds: mire_fisher_anim.RELEASE.
const RELEASE := 0.5
## Lean of the standing spear off the upright, radians: it is found as the model's `throw_end` takes it.
const LEAN := 0.6
const LENGTH := 2.6
const LINE_PARTS := 4
const WOOD := Color(0.2, 0.11, 0.05)
const IRON := Color(0.2, 0.17, 0.16)
const ROPE := Color(0.5, 0.37, 0.17)

var world: World
var slot := -1
var target := Vector3.ZERO
var windup := 1.25

var _time := 0.0
var _from := Vector3.INF
var _spear := Node3D.new()
var _line: Array[MeshInstance3D] = []


func setup(p_world: World, telegraph: Dictionary) -> void:
	world = p_world
	slot = int(telegraph.get("enemy", -1))
	target = telegraph.points[0]
	windup = float(telegraph.windup)
	_build()
	_spear.visible = false


func _build() -> void:
	add_child(_spear)
	# The head is at the origin and points along +Y.
	_part(_spear, _rod(0.045, 0.045, LENGTH - 0.55), WOOD, Vector3(0.0, -0.55 - (LENGTH - 0.55) * 0.5, 0.0))
	var bar := BoxMesh.new()
	bar.size = Vector3(0.46, 0.08, 0.08)
	_part(_spear, bar, IRON, Vector3(0.0, -0.52, 0.0))
	_part(_spear, _rod(0.0, 0.055, 0.55), IRON, Vector3(0.0, -0.27, 0.0))
	for side: float in [-1.0, 1.0]:
		_part(_spear, _rod(0.0, 0.05, 0.42), IRON, Vector3(side * 0.21, -0.31, 0.0))
	for i in LINE_PARTS:
		var cord := BoxMesh.new()
		cord.size = Vector3(0.035, 0.035, 1.0)
		var mi := _part(self, cord, ROPE, Vector3.ZERO)
		mi.visible = false
		_line.append(mi)


func _rod(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 6
	mesh.rings = 1
	return mesh


func _part(under: Node3D, mesh: Mesh, color: Color, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	mi.material_override = material
	mi.position = at
	under.add_child(mi)
	return mi


func _process(delta: float) -> void:
	if world == null or world.paused:
		return
	_time += delta
	if _time < RELEASE:
		return
	var hand := _hand()
	if _from == Vector3.INF:
		_from = hand
		_spear.visible = true
	var share := clampf((_time - RELEASE) / maxf(windup - RELEASE, 0.1), 0.0, 1.0)
	var way := target - _from
	way.y = 0.0
	var toward := way.normalized() if way.length_squared() > 0.01 else Vector3.FORWARD
	var stuck := (Vector3.DOWN * cos(LEAN) + toward * sin(LEAN)).normalized()
	var rise := maxf(2.2, way.length() * 0.28)
	var end := target + Vector3(0.0, -0.12, 0.0)
	var at := _from.lerp(end, share) + Vector3(0.0, sin(share * PI) * rise, 0.0)
	var flying := (end - _from + Vector3(0.0, cos(share * PI) * PI * rise, 0.0)).normalized()
	var heading := flying.slerp(stuck, smoothstep(0.6, 1.0, share))
	_spear.position = at
	_spear.basis = Basis(Quaternion(Vector3.UP, heading))
	_draw_line(hand, at - heading * LENGTH, share)
	if share >= 1.0:
		_hide_marks()


## Where the line leaves the fisher: before its chest, or where it was last seen.
func _hand() -> Vector3:
	var body: Dictionary = world.enemy_view.drawn(slot) if world.enemy_view and slot >= 0 else {}
	if body.is_empty():
		return _from if _from != Vector3.INF else target
	var forward := PlayerMotor.aim_dir(body.yaw, 0.0)
	return body.position + forward * 0.7 + Vector3(0.0, 1.5, 0.0)


func _draw_line(from: Vector3, to: Vector3, share: float) -> void:
	var sag := 0.5 * share
	var last := from
	for i in _line.size():
		var t := float(i + 1) / _line.size()
		var next := from.lerp(to, t) - Vector3(0.0, sin(t * PI) * sag, 0.0)
		var d := next - last
		var length := d.length()
		_line[i].visible = length > 0.02
		if length > 0.02:
			_line[i].position = (last + next) * 0.5
			_line[i].basis = Basis(Quaternion(Vector3.BACK, d / length)) * Basis.from_scale(Vector3(1.0, 1.0, length))
		last = next


## Once the blow has landed there is nothing left to run from: the marks of the telegraph go, the spear stays.
func _hide_marks() -> void:
	var node := get_parent()
	if node == null:
		return
	for sibling in node.get_children():
		if sibling != self and sibling is Node3D:
			(sibling as Node3D).visible = false
