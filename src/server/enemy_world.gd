class_name EnemyWorld
extends RefCounted
## Server-side enemy simulation. Enemies are rows in packed arrays, not scene nodes:
## one loop per tick updates all of them, and the network sends them as one compact byte buffer.
## The hot loop is kept inside this class so it can move to Rust (gdext) later
## without touching the rest of the game.
##
## Not yet: swarms with shared pathfinding, level-of-detail AI, wall avoidance.

const CELL := 2.0
## Network position precision: 1 / 20 m.
const NET_SCALE := 20.0
const BYTES_PER_ENEMY := 12

var world: World
var defs: Array[EnemyDef] = []
var type_of: Dictionary = {}  # def id -> type index (same order on server and clients)
var size := 0
var alive_count := 0
var alive := PackedByteArray()
var gen := PackedByteArray()
var etype := PackedInt32Array()
var pos := PackedVector3Array()
var vel := PackedVector3Array()
var yaw := PackedFloat32Array()
var hp := PackedFloat32Array()
var max_hp := PackedFloat32Array()
var attack_cd := PackedFloat32Array()
var stats: Array[Dictionary] = []
var items: Array[Dictionary] = []
var _free: Array[int] = []
var _grid: Dictionary = {}
var _ray := PhysicsRayQueryParameters3D.new()


func _init(p_world: World) -> void:
	world = p_world
	defs = EnemyWorld.type_table()
	for i in defs.size():
		type_of[defs[i].id] = i
	_ray.collision_mask = 1


## Enemy types in a stable order, identical wherever the same mods are loaded.
static func type_table() -> Array[EnemyDef]:
	var out: Array[EnemyDef] = []
	for def: EnemyDef in Content.enemies.values():
		out.append(def)
	return out


func spawn(def_id: String, at: Vector3, item_stacks: Dictionary, hp_mult: float) -> int:
	var t: int = type_of.get(def_id, -1)
	if t < 0:
		push_error("[enemies] unknown enemy '%s'" % def_id)
		return -1
	var def := defs[t]
	var i: int
	if _free.is_empty():
		i = size
		size += 1
		alive.append(0)
		gen.append(0)
		etype.append(0)
		pos.append(Vector3.ZERO)
		vel.append(Vector3.ZERO)
		yaw.append(0.0)
		hp.append(0.0)
		max_hp.append(0.0)
		attack_cd.append(0.0)
		stats.append({})
		items.append({})
	else:
		i = _free.pop_back()
	alive[i] = 1
	gen[i] = (gen[i] + 1) % 256
	etype[i] = t
	pos[i] = at
	vel[i] = Vector3.ZERO
	yaw[i] = 0.0
	attack_cd[i] = def.attack_cooldown
	items[i] = item_stacks
	var s := StatBlock.compute({
		"max_health": def.health * hp_mult,
		"move_speed": def.speed,
		"health_regen": 0.0,
		"max_mana": 0.0,
		"mana_regen": 0.0,
	}, item_stacks)
	stats[i] = s
	max_hp[i] = s["max_health"]
	hp[i] = max_hp[i]
	alive_count += 1
	Hooks.emit("enemy.spawned", {"world": world, "enemy": i, "def_id": def_id, "items": item_stacks})
	return i


func kill(i: int) -> void:
	if alive[i] == 0:
		return
	alive[i] = 0
	alive_count -= 1
	_free.append(i)


func clear() -> void:
	for i in size:
		if alive[i] == 1:
			kill(i)


func step(dt: float) -> void:
	_rebuild_grid()
	var targets := world.alive_player_targets()
	var space := world.get_world_3d().direct_space_state
	for i in size:
		if alive[i] == 0:
			continue
		var def := defs[etype[i]]
		var p := pos[i]
		var s := stats[i]
		var regen := float(s["health_regen"])
		if regen != 0.0:
			hp[i] = minf(hp[i] + regen * dt, max_hp[i])

		var best_peer := -1
		var best_d2 := INF
		var target_pos := Vector3.ZERO
		for t: Array in targets:
			var d2 := p.distance_squared_to(t[1])
			if d2 < best_d2:
				best_d2 = d2
				best_peer = t[0]
				target_pos = t[1]

		var desired := Vector3.ZERO
		attack_cd[i] -= dt
		if best_peer >= 0:
			var to := target_pos - p
			to.y = 0.0
			var dist := to.length()
			if dist > def.attack_range * 0.7:
				desired = to / maxf(dist, 0.001)
			if dist <= def.attack_range and absf(target_pos.y - p.y) < 2.0 and attack_cd[i] <= 0.0:
				attack_cd[i] = def.attack_cooldown
				Combat.deal(world, {"kind": "enemy", "id": i}, {"kind": "player", "id": best_peer}, def.damage, "physical")
				if alive[i] == 0:
					continue

		var speed := float(s["move_speed"]) * (1.0 + float(s["move_speed_pct"]) / 100.0)
		var target_v := (desired + _separation(i, p, def.radius) * 1.5).limit_length(1.0) * speed
		var v := vel[i].lerp(target_v, clampf(dt * 8.0, 0.0, 1.0))
		v.y = 0.0
		p += v * dt

		# Follow the ground: one short ray down. Low obstacles are climbed, tall ones passed through
		# (proper navigation comes with swarms).
		_ray.from = p + Vector3(0.0, 1.5, 0.0)
		_ray.to = p + Vector3(0.0, -6.0, 0.0)
		var hit := space.intersect_ray(_ray)
		if hit.is_empty():
			p.y -= 10.0 * dt
			if p.y < -30.0:
				kill(i)
				continue
		else:
			p.y = hit.position.y
		pos[i] = p
		vel[i] = v
		if v.length_squared() > 0.01:
			yaw[i] = atan2(-v.x, -v.z)


func center_of(i: int) -> Vector3:
	return pos[i] + Vector3(0.0, defs[etype[i]].height * 0.5, 0.0)


## Nearest enemy hit by a ray: [index, distance] or [].
func raycast(origin: Vector3, dir: Vector3, max_dist: float) -> Array:
	var best := -1
	var best_t := max_dist
	for i in size:
		if alive[i] == 0:
			continue
		var def := defs[etype[i]]
		var r := def.radius * 1.2
		var oc := center_of(i) - origin
		var t := oc.dot(dir)
		if t < 0.0 or t > best_t:
			continue
		if oc.length_squared() - t * t <= r * r:
			best = i
			best_t = t
	return [] if best < 0 else [best, best_t]


func in_cone(origin: Vector3, forward: Vector3, reach: float, cos_half_angle: float) -> Array[int]:
	var out: Array[int] = []
	var flat := Vector3(forward.x, 0.0, forward.z).normalized()
	for i in size:
		if alive[i] == 0:
			continue
		var d := center_of(i) - origin
		var dist := d.length()
		if dist > reach + defs[etype[i]].radius:
			continue
		var df := Vector3(d.x, 0.0, d.z)
		if dist < 0.8 or df.normalized().dot(flat) >= cos_half_angle:
			out.append(i)
	return out


## Up to `count` living enemies nearest to `p` within `radius`, excluding `exclude`.
func nearest(p: Vector3, radius: float, count: int, exclude: Array = []) -> Array[int]:
	var found: Array = []
	for i in size:
		if alive[i] == 0 or i in exclude:
			continue
		var d2 := pos[i].distance_squared_to(p)
		if d2 <= radius * radius:
			found.append([d2, i])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[int] = []
	for k in mini(count, found.size()):
		out.append(found[k][1])
	return out


## Per enemy: u16 slot, u8 generation, u8 type, s16 x/y/z, u8 yaw, u8 health fraction.
func encode() -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(2 + alive_count * BYTES_PER_ENEMY)
	b.encode_u16(0, alive_count)
	var o := 2
	for i in size:
		if alive[i] == 0:
			continue
		var p := pos[i]
		b.encode_u16(o, i)
		b[o + 2] = gen[i]
		b[o + 3] = etype[i]
		b.encode_s16(o + 4, clampi(roundi(p.x * NET_SCALE), -32768, 32767))
		b.encode_s16(o + 6, clampi(roundi(p.y * NET_SCALE), -32768, 32767))
		b.encode_s16(o + 8, clampi(roundi(p.z * NET_SCALE), -32768, 32767))
		b[o + 10] = int(fposmod(yaw[i], TAU) / TAU * 256.0) % 256
		b[o + 11] = int(clampf(hp[i] / maxf(max_hp[i], 0.001), 0.0, 1.0) * 255.0)
		o += BYTES_PER_ENEMY
	return b


## Inverse of encode(): slot -> [gen, type, position, yaw, health fraction].
static func decode(b: PackedByteArray) -> Dictionary:
	var out: Dictionary = {}
	if b.size() < 2:
		return out
	var n := b.decode_u16(0)
	var o := 2
	for k in n:
		if o + BYTES_PER_ENEMY > b.size():
			break
		out[b.decode_u16(o)] = [
			b[o + 2],
			b[o + 3],
			Vector3(b.decode_s16(o + 4), b.decode_s16(o + 6), b.decode_s16(o + 8)) / NET_SCALE,
			b[o + 10] / 256.0 * TAU,
			b[o + 11] / 255.0,
		]
		o += BYTES_PER_ENEMY
	return out


func _rebuild_grid() -> void:
	_grid.clear()
	for i in size:
		if alive[i] == 0:
			continue
		var c := Vector2i(floori(pos[i].x / CELL), floori(pos[i].z / CELL))
		if _grid.has(c):
			_grid[c].append(i)
		else:
			_grid[c] = [i]


func _separation(i: int, p: Vector3, radius: float) -> Vector3:
	var push := Vector3.ZERO
	var cx := floori(p.x / CELL)
	var cz := floori(p.z / CELL)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var cell: Variant = _grid.get(Vector2i(cx + dx, cz + dz))
			if cell == null:
				continue
			for j: int in cell:
				if j == i:
					continue
				var d := p - pos[j]
				d.y = 0.0
				var l2 := d.length_squared()
				var min_d := radius + defs[etype[j]].radius
				if l2 < min_d * min_d and l2 > 0.0001:
					var l := sqrt(l2)
					push += d / l * (min_d - l) / min_d
	return push
