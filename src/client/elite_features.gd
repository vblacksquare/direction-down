class_name EliteFeatures
extends Node3D
## Client: what elites wear so that their power is read before it strikes (EliteDef.feature or EliteDef.view), in the
## modifier's colour, and what is seen of their powers on the ground. Looks only. EnemyView says each frame who is in
## the picture; what a server tells once (EnemyWorld.tell_elite) is kept here until whoever it is about is seen.

const BUILTIN: PackedStringArray = ["flames", "plates", "fins", "lumps", "lantern", "claws", "ice", "rings", "mirror",
	"sacs", "orb"]
## A node is thrown away this long after its enemy was last seen, seconds.
const KEEP := 2.0
## A tether is drawn this long after the server last told of it, seconds.
const TETHER_FOR := 1.3


class Worn:
	var gen := 0
	var elite := 0
	var radius := 0.0
	var node: Node3D
	var feature := ""
	var seen := 0
	var gone := 0.0
	var parts: Array[Node3D] = []
	var time := 0.0


## slot -> Worn
var _worn: Dictionary = {}
## slot -> {"gen", "mirror": seconds it is still up, "tether": [peer, seconds], "mend": seconds since a pulse}
var _told: Dictionary = {}
var _frame := 0
var _world: Node


func _init(world: Node = null) -> void:
	_world = world


func clear() -> void:
	for slot: int in _worn:
		(_worn[slot] as Worn).node.queue_free()
	_worn.clear()


## The enemy in `slot` is in the picture, its feet at `at`: `index` is its modifier's in EliteDef.table() + 1.
func show_one(slot: int, gen: int, index: int, def: EliteDef, at: Vector3, yaw: float, radius: float, height: float,
		health: float, delta: float) -> void:
	if def.feature == "" and not def.view.is_valid():
		return
	var w: Worn = _worn.get(slot)
	if w and (w.gen != gen or w.elite != index or absf(w.radius - radius) > 0.05 * radius):
		w.node.queue_free()
		w = null
	if w == null:
		w = _make(def, radius, height)
		w.gen = gen
		w.elite = index
		_worn[slot] = w
		var kept: Dictionary = _told.get(slot, {})
		if def.view.is_valid() and w.node.has_method("told") and kept.get("gen", -1) == gen:
			for what: String in kept:
				if what != "gen":
					w.node.call("told", what, kept[what])
	w.seen = _frame
	w.gone = 0.0
	w.time += delta
	w.node.visible = true
	w.node.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	if not def.view.is_valid():
		_move(w, slot, radius, height, health, delta)


## What the server says of the elite in `slot` of generation `gen`.
func told(slot: int, gen: int, what: String, value: Variant) -> void:
	var kept: Dictionary = _told.get(slot, {})
	if kept.get("gen", -1) != gen:
		kept = {"gen": gen}
		_told[slot] = kept
	match what:
		"mirror":
			kept[what] = float(value)
		"tether":
			kept[what] = [int(value), TETHER_FOR if int(value) != 0 else 0.0]
		"mend":
			kept[what] = 0.0
		_:
			kept[what] = value
	var w: Worn = _worn.get(slot)
	if w and w.gen == gen and w.node.has_method("told"):
		w.node.call("told", what, value)


## After the frame's last show_one().
func end(delta: float) -> void:
	for slot: int in _told:
		var kept: Dictionary = _told[slot]
		if kept.has("mirror"):
			kept["mirror"] = maxf(float(kept["mirror"]) - delta, 0.0)
		if kept.has("tether"):
			kept["tether"][1] = maxf(float(kept["tether"][1]) - delta, 0.0)
		if kept.has("mend"):
			kept["mend"] = float(kept["mend"]) + delta
	for slot: int in _worn.keys():
		var w: Worn = _worn[slot]
		if w.seen == _frame:
			continue
		w.node.visible = false
		w.gone += delta
		if w.gone > KEEP:
			w.node.queue_free()
			_worn.erase(slot)
	_frame += 1


## The node worn by the enemy in `slot`, null for none (tests and the showcase).
func worn_by(slot: int) -> Node3D:
	var w: Worn = _worn.get(slot)
	return w.node if w else null


func _make(def: EliteDef, radius: float, height: float) -> Worn:
	var w := Worn.new()
	w.radius = radius
	var color := Access.color(def.color, def.blind_colors)
	if def.view.is_valid():
		var made: Variant = def.view.call(self, {"id": def.id, "radius": radius, "height": height, "color": color})
		w.node = made as Node3D if made is Node3D else Node3D.new()
		if w.node.get_parent() == null:
			add_child(w.node)
		return w
	w.node = Node3D.new()
	add_child(w.node)
	w.feature = def.feature
	var body := _stuff(color)
	var part := func(mesh: Mesh, at: Vector3, turn := Vector3.ZERO, stuff: Material = null) -> MeshInstance3D:
		var m := MeshInstance3D.new()
		m.mesh = mesh
		m.material_override = stuff if stuff else body
		m.position = at
		m.rotation = turn
		w.node.add_child(m)
		w.parts.append(m)
		return m
	var r := radius
	var h := height
	match def.feature:
		"flames":
			for k in 5:
				var tall := r * (1.5 if k == 2 else 1.0 if k % 2 == 1 else 0.7)
				part.call(_cone(r * 0.26, tall), Vector3((k - 2) * r * 0.55, h * (1.14 - 0.07 * absi(k - 2)) + tall * 0.3,
					r * 0.35), Vector3(0.0, 0.0, (2 - k) * 0.2))
		"plates":
			for k in 3:
				part.call(_disc(r * 0.45, r * 0.12, 6), Vector3.ZERO)
		"fins":
			for side: float in [-1.0, 1.0]:
				part.call(_blade(r * 0.16, r * 2.2, r * 0.7), Vector3(side * r * 1.6, h * 0.95, r * 0.35),
					Vector3(deg_to_rad(35.0), side * 0.35, -side * 0.75))
		"lumps":
			for k in 3:
				part.call(_ball(r * (0.55 if k == 1 else 0.48)), Vector3((k - 1) * r * 1.15, h * (1.18 if k == 1 else 0.98),
					r * 0.3))
		"lantern":
			part.call(_box(Vector3.ONE * r * 0.42), Vector3(0.0, h + r * 0.7, 0.0))
			part.call(_cone(r * 0.38, r * 0.3), Vector3(0.0, h + r * 1.05, 0.0))
			var ring := TorusMesh.new()
			ring.inner_radius = 9.85
			ring.outer_radius = 10.0
			ring.rings = 36
			ring.ring_segments = 4
			part.call(ring, Vector3(0.0, 0.12, 0.0), Vector3.ZERO, _stuff(color, 0.3))
		"claws":
			for k in 6:
				var a := TAU * k / 6.0
				part.call(_cone(r * 0.17, r * 0.95), Vector3(cos(a) * r, h * 1.02, sin(a) * r),
					Vector3(sin(a) * deg_to_rad(125.0), 0.0, -cos(a) * deg_to_rad(125.0)))
		"ice":
			for k in 7:
				var side := (k - 3) / 3.0
				var tall := r * (1.3 if k % 2 == 1 else 0.8)
				part.call(_crystal(r * 0.24, tall), Vector3(side * r * 1.5, h * (1.1 - 0.22 * side * side) + tall * 0.25,
					r * 0.25), Vector3(0.0, 0.0, -side * 0.8))
		"rings":
			for k in 2:
				var ring := TorusMesh.new()
				ring.inner_radius = r * (1.15 + 0.2 * k)
				ring.outer_radius = ring.inner_radius + r * 0.1
				ring.rings = 14
				ring.ring_segments = 4
				part.call(ring, Vector3(0.0, h * (0.4 + 0.3 * k), 0.0))
		"mirror":
			# Seen through, so that whoever stands behind it is not lost.
			var plate := _stuff(color.lightened(0.15), 0.4)
			var holder := Node3D.new()
			w.node.add_child(holder)
			w.parts.append(holder)
			var across := maxf(r * 1.0, h * 0.45)
			var rim := TorusMesh.new()
			rim.inner_radius = across * 0.88
			rim.outer_radius = across
			rim.rings = 6
			rim.ring_segments = 4
			for pair: Array in [[rim, body, 0.0], [_disc(across * 0.9, r * 0.06, 6), plate, 0.0]]:
				var m := MeshInstance3D.new()
				m.mesh = pair[0]
				m.material_override = pair[1]
				m.rotation = Vector3(PI * 0.5, 0.0, 0.0)
				m.position.z = pair[2]
				holder.add_child(m)
		"sacs":
			for k in 5:
				var a := TAU * k / 5.0 + 0.4
				part.call(_ball(r * 0.34), Vector3(cos(a) * r * 0.8, h * (0.5 + 0.2 * (k % 3)), sin(a) * r * 0.8))
		"orb":
			var dark := _stuff(color.darkened(0.75), 1.0)
			part.call(_ball(r * 0.4), Vector3(0.0, h + r * 0.75, 0.0), Vector3.ZERO, dark)
			var ring := TorusMesh.new()
			ring.inner_radius = r * 0.55
			ring.outer_radius = r * 0.68
			ring.rings = 12
			ring.ring_segments = 4
			part.call(ring, Vector3(0.0, h + r * 0.75, 0.0), Vector3(0.5, 0.0, 0.3))
			# The tether, stretched between it and whom it drinks.
			var line: MeshInstance3D = part.call(_box(Vector3(1.0, 1.0, 1.0)), Vector3.ZERO)
			line.top_level = true
			line.visible = false
	return w


func _move(w: Worn, slot: int, r: float, h: float, health: float, delta: float) -> void:
	var t := w.time + slot * 0.7
	var kept: Dictionary = _told.get(slot, {})
	if kept.get("gen", -1) != w.gen:
		kept = {}
	match w.feature:
		"flames":
			for k in w.parts.size():
				w.parts[k].scale = Vector3(1.0, 1.0 + 0.3 * sin(t * 11.0 + k * 2.1), 1.0)
		"plates":
			for k in w.parts.size():
				var a := t * 1.4 + TAU * k / 3.0
				w.parts[k].position = Vector3(cos(a) * r * 1.35, h * 0.55, sin(a) * r * 1.35)
				w.parts[k].rotation = Vector3(PI * 0.5, PI * 0.5 - a, 0.0)
		"lumps":
			for k in w.parts.size():
				w.parts[k].scale = Vector3.ONE * (1.0 + 0.16 * sin(t * 3.0 + k * 2.1))
		"lantern":
			var pulse := float(kept.get("mend", 9.0))
			var swell := 1.0 + 0.6 * maxf(1.0 - pulse * 2.0, 0.0)
			w.parts[0].scale = Vector3.ONE * swell
			w.parts[0].rotation.y = t * 0.8
			# The ring on the ground says how far it mends, and flashes as it does.
			w.parts[2].scale = Vector3(1.0, 1.0 + 6.0 * maxf(1.0 - pulse * 2.0, 0.0), 1.0)
		"claws":
			for k in w.parts.size():
				w.parts[k].scale = Vector3.ONE * (1.0 + 0.1 * sin(t * 2.0))
		"rings":
			for k in w.parts.size():
				w.parts[k].rotation = Vector3(0.45 * (1.0 if k == 0 else -1.0), t * (2.2 if k == 0 else -1.7), 0.2)
				w.parts[k].visible = sin(t * 9.0 + k * 1.9) > -0.85
		"mirror":
			var up := float(kept.get("mirror", 0.0)) > 0.0
			var holder := w.parts[0]
			var front := -(r + 0.25)
			var goal := Vector3(0.0, h * 0.55, front) if up else Vector3(0.0, h * 0.06, front - r * 0.3)
			var tip := 0.0 if up else -1.35
			var blend := 1.0 - exp(-delta * 9.0)
			if holder.position == Vector3.ZERO:
				holder.position = goal
				holder.rotation.x = tip
			holder.position = holder.position.lerp(goal, blend)
			holder.rotation.x = lerpf(holder.rotation.x, tip, blend)
		"sacs":
			var full := 1.0 + (1.0 - health) * 0.9
			for k in w.parts.size():
				w.parts[k].scale = Vector3.ONE * (full + (0.08 + (1.0 - health) * 0.2) * sin(t * (3.0 + 5.0 * (1.0 - health)) + k))
		"orb":
			w.parts[0].position.y = h + r * (0.75 + 0.12 * sin(t * 2.0))
			w.parts[1].position.y = w.parts[0].position.y
			w.parts[1].rotation.y = t * 2.5
			_tether(w, kept, r, h)


func _tether(w: Worn, kept: Dictionary, r: float, h: float) -> void:
	var line := w.parts[2]
	line.visible = false
	var tether: Array = kept.get("tether", [0, 0.0])
	if float(tether[1]) <= 0.0 or not _world is World:
		return
	var p: Player = (_world as World).players.get(int(tether[0]))
	if p == null or not p.alive:
		return
	var from := w.node.position + Vector3(0.0, h + r * 0.75, 0.0)
	var to := p.position + Vector3(0.0, 1.1, 0.0)
	var length := from.distance_to(to)
	if length < 0.3 or absf(from.direction_to(to).y) > 0.99:
		return
	line.visible = true
	line.global_transform = Transform3D(Basis.looking_at(to - from), from.lerp(to, 0.5)) \
		.scaled_local(Vector3(0.09, 0.09, length))


## Matte and dim: nothing here is neon, the colour is only to be told apart.
static func _stuff(color: Color, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.darkened(0.25), alpha)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 0.3
	m.roughness = 0.9
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static func _ball(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 7
	m.rings = 4
	return m


static func _cone(r: float, tall: float) -> CylinderMesh:
	var m := _disc(r, tall, 5)
	m.top_radius = 0.0
	return m


static func _disc(r: float, thick: float, sides: int) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = thick
	m.radial_segments = sides
	m.rings = 0
	return m


static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func _blade(thick: float, tall: float, deep: float) -> PrismMesh:
	var m := PrismMesh.new()
	m.size = Vector3(thick, tall, deep)
	return m


static func _crystal(r: float, tall: float) -> CylinderMesh:
	var m := _disc(r, tall, 4)
	m.top_radius = 0.0
	m.bottom_radius = r * 0.7
	return m


# --- On the ground (vfx of the powers) ---

## A patch of frost: pale while it forms, then it bites until it melts. args: "radius", "duration", "arm".
static func play_rime(parent: Node3D, args: Dictionary) -> Node:
	var radius := float(args.get("radius", 2.0))
	var color := Color(0.62, 0.95, 1.0)
	var patch := Node3D.new()
	patch.position = args.position + Vector3(0.0, 0.05, 0.0)
	parent.add_child(patch)
	var stuff := _stuff(color, 0.12)
	var disc := MeshInstance3D.new()
	disc.mesh = _disc(radius, 0.04, 9)
	disc.material_override = stuff
	patch.add_child(disc)
	var spikes := Node3D.new()
	patch.add_child(spikes)
	var shard := _stuff(color)
	for k in 8:
		var m := MeshInstance3D.new()
		m.mesh = _crystal(0.09, 0.2 + 0.1 * (k % 3))
		m.material_override = shard
		m.position = Vector3(radius * (0.35 + 0.075 * k), 0.08, 0.0).rotated(Vector3.UP, k * 2.4)
		spikes.add_child(m)
	spikes.scale = Vector3(1.0, 0.05, 1.0)
	var life := float(args.get("duration", 6.0))
	var arm := float(args.get("arm", 0.6))
	var tween := patch.create_tween()
	tween.tween_property(spikes, "scale", Vector3.ONE, arm)
	tween.parallel().tween_property(stuff, "albedo_color:a", 0.55, arm)
	tween.tween_interval(maxf(life - arm - 0.6, 0.0))
	tween.tween_property(stuff, "albedo_color:a", 0.0, 0.6)
	tween.parallel().tween_property(spikes, "scale", Vector3(1.0, 0.01, 1.0), 0.6)
	tween.tween_callback(patch.queue_free)
	return patch


## Shards that fly apart where something went or came out. args: "radius".
static func play_step(parent: Node3D, args: Dictionary) -> Node:
	return _burst(parent, args, Color(1.0, 0.45, 0.85), 9, false)


## Motes rising from one that has been mended. args: "radius".
static func play_mended(parent: Node3D, args: Dictionary) -> Node:
	return _burst(parent, args, Color(0.2, 0.9, 0.45), 5, true)


static func _burst(parent: Node3D, args: Dictionary, color: Color, count: int, rising: bool) -> Node:
	var radius := float(args.get("radius", 0.6))
	var root := Node3D.new()
	root.position = args.position
	parent.add_child(root)
	var stuff := _stuff(color)
	var tween := root.create_tween()
	for k in count:
		var m := MeshInstance3D.new()
		m.mesh = _crystal(radius * 0.14, radius * 0.45)
		m.material_override = stuff
		var way := Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, k * TAU / count)
		m.position = way * radius * 0.5
		root.add_child(m)
		var to := way * radius * (0.8 if rising else 1.9) + Vector3(0.0, radius * (1.6 if rising else 0.4 * (k % 3 - 1)), 0.0)
		tween.parallel().tween_property(m, "position", to, 0.6).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(m, "scale", Vector3.ONE * 0.05, 0.6).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(root.queue_free)
	return root
