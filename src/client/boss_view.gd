class_name BossView
extends Node3D
## Client: the boss point, the telegraphs of enemies' strong attacks, and what the HUD and the minimap show of
## the boss fights. Everything comes from the server (BossFight, EnemyAttacks); nothing here hits.
## A test bot keeps the state and draws nothing.

## Telegraphs are drawn this far above the ground.
const LIFT := 0.15
## How far over the sea a telegraph lies, so that the water rising meanwhile does not cover it, metres.
const SEA_LIFT := 0.1
const RING_WIDTH := 0.35
## A shape laid over the ground (AttackShapeDef.drape): no side of its triangles is longer, metres, and into how many bands
## its filling is cut.
const DRAPE_STEP := 1.5
const BANDS := 32
## The rim of a safe circle: warm, as the lamps of the planet's own are; the danger colour is for danger alone.
const SAFE_COLOR := Color(1.0, 0.68, 0.24)
const SAFE_SHADER := preload("res://src/client/telegraph_safe.gdshader")
const SEGMENTS := 48
## How much a blow that flings people shakes the view next to it, and how many metres past its rim it is felt.
const JOLT := 0.8
const JOLT_REACH := 14.0
## What a fight that has not been heard of looks like.
const IDLE := {"stage": "idle", "def_id": "", "slot": -1, "phase": 0, "phases": 0, "hp": 0.0, "max_hp": 1.0}
## A mini-boss has its bar this near to the player, metres.
const MINI_REACH := 35.0
## So many bars are shown in full; the rest are compact.
const FULL_BARS := 3

var world: World
## The main fight, the boss point's, as BossFight.state().
var state := IDLE.duplicate()
## The fights besides it: id -> the same. A dead one stays while its group fights on.
var fights: Dictionary = {}
## How often the last great fight besides the main one has ended with its boss dead (Soundscape falls silent).
var fallen := 0
## id -> {"data": the telegraph, "time": seconds since it appeared, "blown": its blow has been shown, "node": Node3D or
## null, "fill": Node3D, "beams": Node3D, "wave": GroundWave, "vines": GrabVines, "volley": VolleyView}
var telegraphs: Dictionary = {}
var _sleeper: EnemyCasts.Figure
var _sleeper_lost := 0.0
var _sleeper_beat := 0


func setup(p_world: World) -> void:
	world = p_world


## The boss point on the ground. What stands there is the gun's sight (OrbitalSight, EvacuationView).
func point() -> Vector3:
	var c := world.level.target_center()
	c.y = world.level.height_at(c.x, c.z)
	return c


func apply(p_state: Dictionary) -> void:
	var id := int(p_state.get("id", 0))
	var before: Dictionary = state if id == 0 else fights.get(id, IDLE)
	if id == 0:
		state = p_state
	elif p_state.stage == "idle":
		fights.erase(id)
	else:
		fights[id] = p_state
	var stage: String = p_state.stage
	if stage != before.stage or p_state.phase != before.phase:
		print("[client] boss %s%s, phase %d/%d" % [stage, " (fight %d)" % id if id else "", p_state.phase,
			p_state.phases])
		_announce(before, p_state)
		_animate(before, p_state)
		Hooks.emit("boss.changed", {"world": world, "stage": stage, "def_id": p_state.def_id, "phase": p_state.phase,
			"phases": p_state.phases, "fight": id})
	var alone := not any_running()
	if id != 0 and alone and stage == "dead" and great(p_state) and before.stage in ["arriving", "fight"]:
		fallen += 1
	_forget_dead()
	# A mini-boss without music of its own leaves whatever plays alone.
	if great(p_state) or str(p_state.get("music", "")) != "" or str(before.get("music", "")) != "":
		_music()
	# A mini-boss leaves the others' attacks alone: theirs end with their carriers (the server says so). So does the
	# boss point made usable again, after a death.
	if stage in ["idle", "dead"] and alone and great(p_state) and before.stage != "dead":
		end_telegraphs(telegraphs.keys())


func set_health(hp: float, max_hp: float, id: int = 0) -> void:
	var of: Dictionary = state if id == 0 else fights.get(id, {})
	if not of.is_empty():
		of.hp = hp
		of.max_hp = max_hp


## The main fight and the others.
func all_states() -> Array:
	return [state] + fights.values()


## Whether a boss that is not a mini-boss is on its way or being fought.
func any_running() -> bool:
	return all_states().any(func(s: Dictionary) -> bool: return s.stage in ["arriving", "fight"] and great(s))


static func great(fight: Dictionary) -> bool:
	return not fight.get("mini", false)


## The bars the HUD shows, seen from `from`: the main fight's first, then the other bosses by distance, then the
## mini-bosses near by; fights of one group share one. {"key", "def_id", "name_key", "hp", "max_hp", "phase", "phases",
## "slot", "count" (of the group), "mini", "full"}.
func bars(from: Vector3 = Vector3.ZERO) -> Array:
	var groups := {}
	var out: Array = []
	for fight: Dictionary in all_states():
		var group: String = fight.get("group", "")
		if fight.stage != "fight" and not (fight.stage == "dead" and group != ""):
			continue
		var id := int(fight.get("id", 0))
		var at: Variant = spot(fight)
		var away := INF if at == null else from.distance_to(at)
		if not great(fight) and away > MINI_REACH:
			continue
		var bar: Dictionary = groups.get(group, {}) if group != "" else {}
		if bar.is_empty():
			bar = {"key": "g:" + group if group != "" else "f%d" % id, "def_id": fight.def_id,
				"name_key": fight.get("name_key", ""), "hp": 0.0, "max_hp": 0.0, "phase": 0, "phases": 0, "slot": -1,
				"count": 0, "mini": true, "order": INF, "live": false}
			out.append(bar)
			if group != "":
				groups[group] = bar
		bar.count += 1
		bar.max_hp += float(fight.max_hp)
		if fight.stage != "fight":
			continue
		bar.hp += float(fight.hp)
		bar.mini = bar.mini and not great(fight)
		# The main fight before every other, a mini-boss after every boss; else the nearest.
		var order := -1.0 if id == 0 else away + (0.0 if great(fight) else 100000.0)
		if not bar.live or order < bar.order:
			bar.order = order
			bar.merge({"def_id": fight.def_id, "name_key": fight.get("name_key", ""), "phase": fight.phase,
				"phases": fight.phases, "slot": fight.slot, "live": true}, true)
	out = out.filter(func(bar: Dictionary) -> bool: return bar.live)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.order < b.order or (a.order == b.order and a.key < b.key))
	var full := 0
	for bar: Dictionary in out:
		bar["full"] = not bar.mini and full < FULL_BARS
		full += int(bar.full)
	return out


## The slots of the bosses that have their bar at the top of the screen; a mini-boss keeps the one over its head too.
func bar_slots() -> Array:
	var out: Array = []
	for fight: Dictionary in all_states():
		if fight.stage == "fight" and great(fight):
			out.append(fight.slot)
	return out


## Where a fight's boss is drawn now, else where it arrived; null if not known.
func spot(fight: Dictionary) -> Variant:
	var c: Variant = world.enemy_view.cur.get(fight.slot) if world and world.enemy_view else null
	return c[2] if c != null else fight.get("position")


## A dead fight is remembered only while its group has one still going.
func _forget_dead() -> void:
	var on := {}
	for fight: Dictionary in all_states():
		if fight.stage in ["arriving", "fight"]:
			on[fight.get("group", "")] = true
	for id: int in fights.keys():
		var fight: Dictionary = fights[id]
		var group: String = fight.get("group", "")
		if fight.stage == "dead" and (group == "" or not on.has(group)):
			fights.erase(id)


## The boss music: that of the first fight that brings one, the main one before the others.
func _music() -> void:
	for fight: Dictionary in all_states():
		if fight.stage not in ["arriving", "fight"]:
			continue
		var def: EnemyDef = Content.enemies.get(fight.def_id)
		var track := str(fight.get("music", def.boss.get("music", Music.BOSS) if def else Music.BOSS))
		if track != "":
			Music.set_boss(true, track)
			return
	# The way off the planet has music of its own going.
	if world and world.evacuation_view and world.evacuation_view.state.stage == "leaving":
		return
	Music.set_boss(false)


## What the player near the boss point is told ("" for nothing).
func prompt(p: Player) -> String:
	if state.stage != "idle" or world.run_over or not p.alive or not BossFight.has_point():
		return ""
	var at := point()
	if Vector2(p.position.x - at.x, p.position.z - at.z).length() > Dials.of("boss_activate_range") \
			or absf(p.position.y - at.y) > 3.0:
		return ""
	var key := Binds.hint("interact")
	# The planet names who waits here, unless several may.
	var waiting := BossFight.bosses(PlanetDef.current.id if PlanetDef.current else "")
	if waiting.size() == 1:
		var def: EnemyDef = Content.enemies.get(waiting[0])
		return tr("HUD_BOSS_ACTIVATE_NAMED") % [key, tr(def.name_key)]
	return tr("HUD_BOSS_ACTIVATE") % key


## The currents of the attacks under way at `feet`, m/s: what the server carries a body with (EnemyAttacks).
func current_at(feet: Vector3) -> Vector3:
	var out := Vector3.ZERO
	var kinds := {}
	for entry: Dictionary in telegraphs.values():
		out += EnemyAttacks.current_share(entry.data, feet, kinds)
	return out


## Where the main fight's boss is drawn now, else the first other one's; null without any.
func boss_position() -> Variant:
	var all := boss_positions()
	return null if all.is_empty() else all[0]


## Where every boss being fought is drawn, the mini-bosses left out.
func boss_positions() -> Array:
	var out: Array = []
	if world.enemy_view == null:
		return out
	for fight: Dictionary in all_states():
		if fight.stage == "fight" and great(fight):
			var c: Variant = world.enemy_view.cur.get(fight.slot)
			if c != null:
				out.append(c[2])
	return out


## Where a test bot should aim at the enemy in `slot` standing at `feet`: a boss is taller than the rest.
func aim_at(slot: int, feet: Vector3) -> Vector3:
	for fight: Dictionary in all_states():
		if fight.stage == "fight" and fight.slot == slot:
			var def: EnemyDef = Content.enemies.get(fight.def_id)
			return feet + Vector3(0.0, def.height * 0.35 * def.size_scale(), 0.0) if def else feet
	return feet


func add_telegraph(data: Dictionary) -> void:
	var id: int = data.id
	if telegraphs.has(id):
		return
	# No windup left: the blow landed before this player joined, who is not shown it.
	var entry := {"data": data, "time": 0.0, "blown": float(data.windup) <= 0.0, "node": null, "fill": null,
		"beams": null, "wave": null, "vines": null, "volley": null}
	telegraphs[id] = entry
	if world.is_bot:
		return
	if data.get("flown", false):
		for other: Dictionary in telegraphs.values():
			if other.vines:
				(other.vines as GrabVines).let_go(data.enemy)
	data = _on_sea(data)
	entry.data = data
	var origin: Vector3 = data.points[0]
	if data.sound != "":
		Sfx.play_at(data.sound, origin)
	var friendly: bool = data.get("friendly", false)
	if not friendly:
		_warn_hands(data)
	var node := Node3D.new()
	var fill := Node3D.new()
	add_child(node)
	node.add_child(fill)
	entry.node = node
	_add_lob(data, node)
	var own: AttackShapeDef = Content.attack_shapes.get(data.shape)
	match data.shape if own == null else "own":
		"own":
			_draw_own(own, data, node, fill)
		"beams":
			var beams := Node3D.new()
			node.add_child(beams)
			beams.position = origin + Vector3(0.0, data.beam_height, 0.0)
			for k in int(data.count):
				var beam := MeshInstance3D.new()
				var box := BoxMesh.new()
				box.size = Vector3(data.width, 0.12, data.length)
				beam.mesh = box
				beam.material_override = _glass(0.5)
				beam.basis = Basis(Vector3.UP, TAU * k / int(data.count))
				beam.position = beam.basis * Vector3(0.0, 0.0, -float(data.length) * 0.5)
				beams.add_child(beam)
			beams.rotation.y = data.yaw
			entry.beams = beams
		"volley":
			entry.volley = VolleyView.new()
			node.add_child(entry.volley)
			(entry.volley as VolleyView).setup(world, data)
		"vines":
			entry.vines = GrabVines.new()
			node.add_child(entry.vines)
			(entry.vines as GrabVines).setup(world, data)
		_:
			if data.shape == "wave":
				var def: EnemyAttackDef = Content.enemy_attacks.get(data.get("attack", ""))
				entry.wave = def.wave_view.call(world, data) if def and def.wave_view.is_valid() else GroundWave.new()
				node.add_child(entry.wave)
				(entry.wave as GroundWave).setup(world.level, data)
			var half := deg_to_rad(data.angle) if data.shape == "cone" else PI
			var radius: float = data.reach if data.shape == "cone" else data.radius
			for p: Vector3 in data.points:
				var at := p + Vector3(0.0, LIFT, 0.0)
				var edge := sector(radius - RING_WIDTH, radius, half, 0.85)
				edge.position = at
				edge.rotation.y = data.yaw
				node.add_child(edge)
				var area := sector(0.0, radius, half, 0.22)
				area.position = at
				area.rotation.y = data.yaw
				node.add_child(area)
				# Grows over the windup: when it reaches the rim, the blow lands.
				var growing := sector(0.0, radius, half, 0.3)
				growing.position = at + Vector3(0.0, 0.02, 0.0)
				growing.rotation.y = data.yaw
				growing.scale = Vector3(0.01, 1.0, 0.01)
				fill.add_child(growing)
	entry.fill = fill
	if not (data.get("safe", []) as Array).is_empty():
		_cut_safe(data.safe, node)
	if friendly:
		# An ally's attack: the players' neon and no filling in, so that nobody runs from it.
		fill.visible = false
		_tint(node, Palette.PLAYER_NEON)
	if Hooks.has_handlers("telegraph.draw"):
		_restyle(id, data, node, Palette.PLAYER_NEON if friendly else Palette.DANGER)
	_animate_attack(data)
	var shown: EnemyAttackDef = Content.enemy_attacks.get(data.get("attack", ""))
	if shown and shown.warn_view.is_valid():
		shown.warn_view.call(world, data, node)


static func _tint(node: Node, color: Color) -> void:
	var mi := node as MeshInstance3D
	if mi:
		var material := mi.material_override as StandardMaterial3D
		if material == null and mi.mesh and mi.mesh.get_surface_count() > 0:
			material = mi.mesh.surface_get_material(0) as StandardMaterial3D
		if material:
			material.albedo_color = Color(color, material.albedo_color.a * 0.6)
	for child in node.get_children():
		_tint(child, color)


## A mod's say in how a telegraph looks: hidden with `cancel` (its sound and the enemy's motion stay), or its flat
## shapes in another `color`, or anything added to `node`.
func _restyle(id: int, data: Dictionary, node: Node3D, was: Color) -> void:
	var ctx := Hooks.emit("telegraph.draw", {"world": world, "id": id, "attack": data.get("attack", ""),
		"shape": data.shape, "data": data, "node": node, "color": was, "cancel": false})
	if ctx.cancel:
		node.visible = false
	elif ctx.color != was:
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			var meshes: Mesh = mi.mesh
			for i in (meshes.get_surface_count() if meshes else 0):
				var m := mi.get_active_material(i) as StandardMaterial3D
				if m and Color(m.albedo_color, 1.0).is_equal_approx(Color(was, 1.0)):
					m = m.duplicate()
					m.albedo_color = Color(ctx.color, m.albedo_color.a * (ctx.color as Color).a)
					mi.set_surface_override_material(i, m)


## Under a tide a telegraph is drawn on the sea, which would hide it on the bed. Looks only: the server hits by the
## ground.
func _on_sea(data: Dictionary) -> Dictionary:
	var tide: LevelTide = world.level.tide
	if tide == null:
		return data
	var sea := tide.height + SEA_LIFT
	var points: Array = (data.points as Array).duplicate()
	var under := false
	for k in points.size():
		if (points[k] as Vector3).y < tide.height:
			points[k].y = sea
			under = true
	if not under:
		return data
	var out := data.duplicate()
	out.points = points
	return out


## The shell of an announced shot, seen flying into its circle.
func _add_lob(data: Dictionary, node: Node3D) -> void:
	var def: EnemyAttackDef = Content.enemy_attacks.get(data.get("attack", ""))
	var shot: ProjectileDef = Content.projectiles.get(def.lob) if def else null
	if shot == null or not data.has("muzzle"):
		return
	var lob := LobView.new()
	node.add_child(lob)
	lob.setup(data.muzzle, data.points[0], data.windup, shot)


## The lobbed shell has arrived: it goes off, where _add_lob aimed it.
func _burst_lob(def: EnemyAttackDef, data: Dictionary) -> void:
	var shot: ProjectileDef = Content.projectiles.get(def.lob)
	if shot and not world.is_bot and data.has("muzzle") and world.projectile_view:
		world.projectile_view.shell_burst(shot, data.points[0], data.radius)


## A blow of the boss on its way to the local player is felt on the gamepad before it lands.
func _warn_hands(data: Dictionary) -> void:
	var p: Player = world.local_player
	if p == null or not p.alive or int(data.enemy) not in bar_slots():
		return
	if data.shape == "volley":  # it goes for everybody
		Rumble.play("warning")
		return
	var reach := float(data.reach if data.shape == "cone" else data.radius) + 3.0
	if (data.points as Array).any(func(at: Vector3) -> bool: return p.position.distance_to(at) <= reach):
		Rumble.play("warning")


## Leaves the safe circles of a telegraph out of its red, and rims each with the warm of a lamp.
func _cut_safe(safe: Array, node: Node3D) -> void:
	var circles := PackedVector3Array()
	for s: Array in safe.slice(0, 24):
		circles.append(Vector3((s[0] as Vector3).x, (s[0] as Vector3).z, float(s[1])))
	while circles.size() < 24:
		circles.append(Vector3.ZERO)
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var red := mi.material_override if mi.material_override else (mi.mesh.surface_get_material(0) if mi.mesh else null)
		if red is StandardMaterial3D:
			var cut := ShaderMaterial.new()
			cut.shader = SAFE_SHADER
			cut.set_shader_parameter("color", (red as StandardMaterial3D).albedo_color)
			cut.set_shader_parameter("safe", circles)
			mi.material_override = cut
	for s: Array in safe:
		var at: Vector3 = s[0]
		var rim := sector(float(s[1]) - RING_WIDTH, float(s[1]), PI, 0.9)
		(rim.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color = Color(SAFE_COLOR, 0.9)
		rim.position = at + Vector3(0.0, LIFT + 0.05, 0.0)
		node.add_child(rim)
		var light := sector(0.0, float(s[1]), PI, 0.16)
		(light.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color = Color(SAFE_COLOR, 0.16)
		light.position = at + Vector3(0.0, LIFT + 0.03, 0.0)
		node.add_child(light)


## A mod's shape: its outline round every point, and the same growing to it.
func _draw_own(shape: AttackShapeDef, data: Dictionary, node: Node3D, fill: Node3D) -> void:
	for polygon in shape.polygons(data):
		for p: Vector3 in data.points:
			if shape.drape:
				_drape(polygon, p, float(data.yaw), node, fill)
				continue
			var at := p + Vector3(0.0, LIFT, 0.0)
			for part: Array in [[_edge(polygon, 0.85), node, 0.0], [_area(polygon, 0.22), node, 0.0],
					[_area(polygon, 0.3), fill, 0.02]]:
				var mi: MeshInstance3D = part[0]
				mi.position = at + Vector3(0.0, part[2], 0.0)
				mi.rotation.y = data.yaw
				(part[1] as Node3D).add_child(mi)
				if part[1] == fill:
					mi.scale = Vector3(0.01, 1.0, 0.01)
	if shape.draw.is_valid():
		shape.draw.call(data, node)


## The outline laid over the ground round `point` (AttackShapeDef.drape). What fills it is cut into bands by how far they are
## from there, which _process shows one after another.
func _drape(polygon: PackedVector2Array, point: Vector3, yaw: float, node: Node3D, fill: Node3D) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var area := _on_the_ground(_area_corners(polygon), turn, point)
	node.add_child(_flat(_on_the_ground(_edge_corners(polygon), turn, point), 0.85))
	node.add_child(_flat(area, 0.22))
	var far := 0.1
	for v in area:
		far = maxf(far, Vector2(v.x - point.x, v.z - point.z).length())
	var bands: Array[PackedVector3Array] = []
	bands.resize(BANDS)
	for i in range(0, area.size(), 3):
		var middle := (area[i] + area[i + 1] + area[i + 2]) / 3.0
		var band := mini(int(Vector2(middle.x - point.x, middle.z - point.z).length() / far * BANDS), BANDS - 1)
		for k in 3:
			bands[band].append(area[i + k] + Vector3(0.0, 0.02, 0.0))
	for band in BANDS:
		if bands[band].is_empty():
			continue
		var mi := _flat(bands[band], 0.3)
		mi.set_meta("from", float(band + 1) / BANDS)
		mi.visible = false
		fill.add_child(mi)


## Triangles lying flat round `point`, turned and laid on the ground there; large ones are cut until they can follow it.
func _on_the_ground(corners: PackedVector3Array, turn: Basis, point: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var left: Array[PackedVector3Array] = []
	for i in range(0, corners.size(), 3):
		left.append(corners.slice(i, i + 3))
	while not left.is_empty():
		var t: PackedVector3Array = left.pop_back()
		var longest := 0
		for k in 3:
			if t[k].distance_squared_to(t[(k + 1) % 3]) > t[longest].distance_squared_to(t[(longest + 1) % 3]):
				longest = k
		var a := t[longest]
		var b := t[(longest + 1) % 3]
		var c := t[(longest + 2) % 3]
		if a.distance_to(b) > DRAPE_STEP:
			var middle := (a + b) * 0.5
			left.append(PackedVector3Array([a, middle, c]))
			left.append(PackedVector3Array([middle, b, c]))
			continue
		for v: Vector3 in [a, b, c]:
			var at := point + turn * v
			at.y = world.level.ground_along(point, at.x, at.z) + LIFT
			out.append(at)
	return out


func _area(polygon: PackedVector2Array, alpha: float) -> MeshInstance3D:
	return _flat(_area_corners(polygon), alpha)


func _area_corners(polygon: PackedVector2Array) -> PackedVector3Array:
	var corners := PackedVector3Array()
	for i in Geometry2D.triangulate_polygon(polygon):
		corners.append(Vector3(polygon[i].x, 0.0, -polygon[i].y))
	return corners


func _edge(polygon: PackedVector2Array, alpha: float) -> MeshInstance3D:
	return _flat(_edge_corners(polygon), alpha)


func _edge_corners(polygon: PackedVector2Array) -> PackedVector3Array:
	var corners := PackedVector3Array()
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		var side := (b - a).normalized().orthogonal() * RING_WIDTH * 0.5
		for v: Vector2 in [a + side, b + side, b - side, a + side, b - side, a - side]:
			corners.append(Vector3(v.x, 0.0, -v.y))
	return corners


static func _flat(corners: PackedVector3Array, alpha: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if corners.is_empty():
		return mi
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _glass(alpha))
	mi.mesh = mesh
	return mi


## `struck`: those of `ids` whose blow the server has landed.
func end_telegraphs(ids: Array, struck: Array = []) -> void:
	for id: int in ids:
		var entry: Dictionary = telegraphs.get(id, {})
		if entry.is_empty():
			continue
		if id in struck:
			_blow(entry)  # the server's word may be here before this clock is at the blow
		var def: EnemyAttackDef = Content.enemy_attacks.get(entry.data.get("attack", ""))
		if world.enemy_view and def and int(entry.data.get("enemy", -1)) >= 0:
			world.enemy_view.casts.stop(entry.data.enemy, def.anim)
		if entry.node:
			entry.node.queue_free()
		telegraphs.erase(id)


func _process(delta: float) -> void:
	if world == null:
		return
	if world.paused or world.run_over:
		return
	_keep_sleeper(delta)
	for id: int in telegraphs:
		var entry: Dictionary = telegraphs[id]
		entry.time += delta * _rate(int(entry.data.get("enemy", -1)))
		if entry.time >= data_windup(entry):
			_blow(entry)
		if entry.node == null:
			continue
		var data: Dictionary = entry.data
		# A sea over the ground the attack lies on: its marks float on it. A beam keeps the height it burns at.
		if world.level.tide and entry.beams == null:
			(entry.node as Node3D).position.y = maxf(world.level.tide.height - (data.points[0] as Vector3).y, 0.0)
		if entry.vines:
			(entry.vines as GrabVines).draw(entry.time)
		if entry.volley:
			(entry.volley as VolleyView).draw(entry.time)
		if entry.wave and entry.time >= data.windup:
			(entry.fill as Node3D).visible = false
			(entry.wave as GroundWave).run(entry.time - float(data.windup))
		var k := clampf(entry.time / maxf(data.windup, 0.01), 0.01, 1.0)
		for growing: Node3D in (entry.fill as Node3D).get_children():
			if growing.has_meta("from"):
				growing.visible = k >= float(growing.get_meta("from"))
			else:
				growing.scale = Vector3(k, 1.0, k)
		if entry.beams:
			var burning: float = entry.time - float(data.windup)
			var beams: Node3D = entry.beams
			beams.rotation.y = float(data.yaw) + float(data.spin) * maxf(burning, 0.0)
			# Thin while it warns, full once it burns.
			for beam: MeshInstance3D in beams.get_children():
				beam.scale = Vector3(0.15, 0.5, 1.0) if burning < 0.0 else Vector3.ONE
			if data.has("cover"):
				_cut_beams(beams, data)


## What is seen of a blow as it lands, once.
func _blow(entry: Dictionary) -> void:
	if entry.blown or world.tracks == null:
		return
	entry.blown = true
	var def: EnemyAttackDef = Content.enemy_attacks.get(entry.data.get("attack", ""))
	if def == null:
		return
	world.tracks.blow(def, entry.data)
	_jolt(def, entry.data)
	_burst_lob(def, entry.data)
	if def.strike_view.is_valid():
		def.strike_view.call(world, entry.data)


## Beams end where cover stops them (EnemyAttacks.beam_reach).
func _cut_beams(beams: Node3D, data: Dictionary) -> void:
	var origin: Vector3 = data.points[0]
	var length := float(data.length)
	var k := 0
	for beam: MeshInstance3D in beams.get_children():
		var turn := TAU * k / int(data.count)
		var a := beams.rotation.y + turn
		var reach := EnemyAttacks.beam_reach(data.cover, origin, Vector2(-sin(a), -cos(a)), length,
			origin.y + float(data.beam_height))
		var width := beam.scale
		beam.basis = Basis(Vector3.UP, turn)
		beam.scale = Vector3(width.x, width.y, reach / length)
		beam.position = Basis(Vector3.UP, turn) * Vector3(0.0, 0.0, -reach * 0.5)
		k += 1


## A blow that flings people shakes the ground: the view of a player near it, and a ring of dust where it fell.
func _jolt(def: EnemyAttackDef, data: Dictionary) -> void:
	if world.is_bot or def.knock == 0.0 or data.shape == "vines":
		return
	var p: Player = world.local_player
	for at: Vector3 in data.points:
		if data.shape != "cone":
			Fx.shockwave(world.fx_root(), at, data.radius, EffectLoad.shine([at]))
		if p:
			var reach := float(data.reach if data.shape == "cone" else data.radius) + JOLT_REACH
			var near := clampf(1.0 - p.position.distance_to(at) / reach, 0.0, 1.0)
			p.shake = maxf(p.shake, JOLT * near)
			if near > 0.0:
				Rumble.play("quake", near)


## How fast an attack of the enemy in `slot` (-1: nobody's) runs, as on the server (EnemyAttacks).
func _rate(slot: int) -> float:
	var c: Variant = world.enemy_view.cur.get(slot) if world.enemy_view else null
	return Dials.of("enemy_time") if c == null else EnemyView._time_rate(c)


static func data_windup(entry: Dictionary) -> float:
	return entry.data.windup


## The caster plays the attack's animation; the boss's arrival is played before there is a boss.
func _animate_attack(data: Dictionary) -> void:
	var def: EnemyAttackDef = Content.enemy_attacks.get(data.get("attack", ""))
	if world.enemy_view == null or def == null or def.anim == "":
		return
	var slot := int(data.get("enemy", -1))
	if slot >= 0:
		world.enemy_view.casts.casts[slot] = EnemyCasts.make(def.anim, data.windup, data.active)
	else:
		_show_arrival(data)


## A boss asleep where it will arrive (EnemyDef.boss "sleeps"): its figure lies on the point while a solid marked
## `{"sleeper": <its id>}` stands there and no fight is on, and the arrival (_show_arrival) wakes that very figure.
func _keep_sleeper(delta: float) -> void:
	if _sleeper and not _sleeper.dormant:
		_sleeper = null  # the arrival has it now
	var id := ""
	var at := Vector3.ZERO
	for solid: Dictionary in world.solids.list.values():
		var data: Dictionary = solid.data
		if data.has("sleeper"):
			id = str(data.sleeper)
			# (The server's: the solid itself may be ground, and would raise what the point is measured from.)
			at = data.get("at", Vector3.ZERO)
	var view := world.enemy_view
	if id == "" or state.stage != "idle":
		# (The state and the solids come in either order: a moment to tell whether the arrival is on its way.)
		_sleeper_lost += delta
		if _sleeper and _sleeper_lost > 1.5:
			view.casts.figures.erase(_sleeper)
			_sleeper = null
		return
	_sleeper_lost = 0.0
	# The planet played again: its point lies elsewhere, and the sleeper with it.
	if _sleeper and _sleeper.at != at:
		view.casts.figures.erase(_sleeper)
		_sleeper = null
	var def: EnemyDef = Content.enemies.get(id)
	if def == null:
		return
	var sleeps: Dictionary = def.boss.get("sleeps", {})
	var beat := int(world.run_time / maxf(float(sleeps.get("every", 12.0)), 1.0))
	if _sleeper == null or not view.casts.figures.has(_sleeper):
		view.need(id)
		_sleeper = view.lie(id, str(sleeps.get("clip", "")), at, BossFight.lair_yaw(at))
	elif beat != _sleeper_beat:
		_sleeper.cast.time = 0.0  # its clip plays once more
	_sleeper_beat = beat


## The telegraph of a boss's arrival: it is seen coming down. The telegraph and the fight's state come in
## either order, so both call this.
func _show_arrival(data: Dictionary) -> void:
	var def: EnemyAttackDef = Content.enemy_attacks.get(data.get("attack", ""))
	for fight: Dictionary in all_states():
		var boss: EnemyDef = Content.enemies.get(fight.def_id)
		if fight.stage != "arriving" or boss == null or def == null or def.id != str(boss.boss.get("arrival", "")):
			continue
		# Twins arrive by the same blow: each telegraph is where its own comes down.
		var at: Vector3 = data.points[0]
		var there: Vector3 = fight.get("position", at)
		if Vector2(there.x - at.x, there.z - at.z).length() > 1.0:
			continue
		world.enemy_view.need(boss.id)
		# The point's own boss may have lain under the point until now (EnemyDef.boss "sleeps").
		var sleeps: Dictionary = boss.boss.get("sleeps", {})
		var woken: bool = int(fight.get("id", 0)) == 0 and PlanetDef.current != null \
			and str(sleeps.get("planet", "")) == PlanetDef.current.id
		world.enemy_view.arrive(boss.id, def.anim, at, data.yaw, data.windup, str(sleeps.get("wake", "")) if woken else "",
			BossFight.lair_yaw(at) if woken else NAN)
		return


## What a fight's new state means for its boss's figure.
func _animate(before: Dictionary, now: Dictionary) -> void:
	var view := world.enemy_view
	if view == null or world.is_bot:
		return
	match now.stage:
		"idle":
			if int(now.get("id", 0)) == 0 and not any_running():
				view.casts.clear()
		"arriving":
			for entry: Dictionary in telegraphs.values():
				_show_arrival(entry.data)
		"fight":
			view.need(now.def_id)
			if great(now):
				view.land(now.slot, spot(now))
			if now.phase > 1 and now.phase != before.phase:
				view.react(now.slot, "roar")
		"dead":
			view.die(now.slot)


func _announce(before: Dictionary, now: Dictionary) -> void:
	if world.hud == null or not great(now):
		return
	var stage: String = now.stage
	var def: EnemyDef = Content.enemies.get(now.def_id)
	var title := str(now.get("name_key", def.name_key if def else ""))
	var boss_name := tr(title) if title != "" else ""
	var warning: Variant = now.get("warning", true)
	var warns: bool = warning is String or bool(warning)
	var roar := str(def.boss.get("roar", "boss_roar")) if def else "boss_roar"
	if stage == "arriving" and warns:
		var line := tr(str(warning)) if warning is String else tr("HUD_BOSS_ARRIVES")
		world.hud.toast(line % boss_name if line.contains("%s") else line, Palette.DANGER)
		# One that bellows only once it stands may be announced by another sound ("call").
		Sfx.play(str(def.boss.get("call", roar)) if def else roar)
		Rumble.play("roar")
		if def and def.boss.has("line_key"):
			world.hud.toast(tr(def.boss.line_key))
	elif stage == "fight" and now.phase > 1 and now.phase != before.phase:
		world.hud.toast(tr("HUD_BOSS_PHASE_UP") % boss_name, Palette.DANGER)
		Sfx.play(roar)
		Rumble.play("roar")
	elif stage == "dead":
		world.hud.toast(tr("HUD_BOSS_DEFEATED") % boss_name)


## One of each piece a telegraph is drawn of, for EffectWarmup: the materials differ in what meshes they are on, and
## the first red of a fight must not wait for the renderer to build them.
static func sample(parent: Node3D) -> void:
	var circles := PackedVector3Array()
	circles.resize(24)
	var corners := PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.FORWARD])
	for cut: bool in [false, true]:
		var beam := MeshInstance3D.new()
		beam.mesh = BoxMesh.new()
		beam.material_override = _glass(0.5)
		for mi: MeshInstance3D in [sector(0.0, 1.0, PI, 0.3), _flat(corners, 0.3), beam]:
			if cut:
				# A blow with dry circles in it (_cut_safe).
				var safe := ShaderMaterial.new()
				safe.shader = SAFE_SHADER
				safe.set_shader_parameter("safe", circles)
				mi.material_override = safe
			parent.add_child(mi)
	var wave := MeshInstance3D.new()
	wave.mesh = GroundWave.sample()
	wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(wave)
	var vines := MeshInstance3D.new()
	vines.mesh = GrabVines.sample()
	parent.add_child(vines)


## A flat ring sector round the node, facing -Z, `half` radians to either side (PI: a whole circle).
static func sector(inner: float, outer: float, half: float, alpha: float) -> MeshInstance3D:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _glass(alpha))
	for i in SEGMENTS + 1:
		var a := -half + 2.0 * half * i / SEGMENTS
		var dir := Vector3(-sin(a), 0.0, -cos(a))
		mesh.surface_add_vertex(dir * maxf(inner, 0.0))
		mesh.surface_add_vertex(dir * outer)
	mesh.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _glass(alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(Palette.DANGER, alpha)
	return m
