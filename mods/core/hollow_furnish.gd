extends RefCounted
## What stands in the Hollow (hollow_plan.gd): the pieces of tools/blender/hollow_blocks.py set about its halls and
## galleries, and the far things that are only seen (tools/blender/hollow_giants.py), high on the walls and past the
## holes to the sky. Each hall has one thing met nowhere else, a few scenes set together by hand, and loose stone lying
## in groups with bare floor between them.
##
## What has boxes is kept off the lanes through the galleries, off the landing and the boss's site and off each other.
## Pure, as the plan is: the server and every client set the same things in the same places.

## A way through a gallery is left this wide, half of it, metres.
const LANE := 4.2
const VISTA := "res://mods/core/level/hollow/vista/"
## Where each piece rests, as tools/blender/hollow_blocks.py found it: "foot" and "top", [[x, z, y], ...], "low" and
## "tall", its ends.
const FEET := "res://mods/core/level/hollow/feet.json"
## Metres a piece's lowest foot is left over the ground (below 0: in it), and how far at most it is sunk below the
## ground at its middle: a scene, loose stone.
const HOVER := -0.05
const SINK := 1.2
## How far the ground under a loose thing may run above or below its middle, metres.
const STEEP_LOOSE := 1.1
## A hung cluster is not set where the vault over it differs by more than this: half of it would be lost in the rock.
const ROOF_UNEVEN := 2.5
## Metres about the landing and the boss's site that nothing solid stands in.
const FLAT := 15.0
## The least share of a root fan on a wall that is seen.
const FAN_SHOWN := 0.6


## `plan` is the HollowPlan.Plan the ground of `layout` was carved from.
static func furnish(layout: LevelGenerator.Layout, plan: RefCounted, pieces: Array[LevelPieceDef]) -> void:
	var f := _Furnisher.new()
	f.begin(layout, plan, pieces)
	f.run()


class _Furnisher:
	extends RefCounted
	var layout: LevelGenerator.Layout
	var plan: RefCounted
	var by_id: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	## What stands already: Vector3(x, z, radius).
	var taken: Array[Vector3] = []
	var well_r := 7.0
	var feet: Dictionary = {}
	## Piece and turn -> where the ground is felt under it (_soles).
	var soles := {}

	func begin(p_layout: LevelGenerator.Layout, p_plan: RefCounted, pieces: Array[LevelPieceDef]) -> void:
		layout = p_layout
		plan = p_plan
		rng.seed = plan.seed + 1
		well_r = layout.notes.well_radius
		feet = JSON.parse_string(FileAccess.get_file_as_string(FEET))
		for piece in pieces:
			by_id[piece.id] = piece

	func run() -> void:
		var mouth: RefCounted = plan.halls.mouth
		var deep: RefCounted = plan.halls.deep
		# Kept clear: the landing, the boss's site, the Well.
		taken.append(Vector3(mouth.at.x, mouth.at.y, 13.0))
		taken.append(Vector3(deep.at.x, deep.at.y, 20.0))
		taken.append(Vector3(plan.well.x, plan.well.y, well_r + 1.0))
		for id: String in plan.halls:
			_one_of_a_kind(id)
		for id: String in plan.halls:
			_scenes(id)
		for id: String in plan.halls:
			_hall(id)
		_passages()
		_litter()
		# Slabs fallen off the vault, to run round and to shelter behind.
		for id: String in plan.halls:
			var h: RefCounted = plan.halls[id]
			_scattered(h, "hw_heap_a" if rng.randf() < 0.5 else "hw_heap_b", 1 + int(float(h.r) / 16.0), 2.6, 0.4, 0.8)
		_far_things()

	# --- the giants: each stands once in the world ---------------------------------------------------------------

	func _one_of_a_kind(id: String) -> void:
		var h: RefCounted = plan.halls[id]
		var along: Vector2 = plan.along
		var across: Vector2 = plan.across
		match h.kind:
			"mouth":
				# North the great root, south the ancients' way down, west their keeper, east the fallen roof.
				_stand("hw_g_root", h.at + along * 23.5, -along, 4.5)
				_stand("hw_g_descent", h.at - along * 22.5, -along, 7.0)
				_stand("hw_g_colossus", _against(h, -across, 4.5), -across, 6.5)
				_stand("hw_g_keystone", h.at + across * 21.0, across, 7.0)
			"quarry":
				var dir: Vector2 = plan.free_way(id, -along, 0.7)
				_stand("hw_g_face", _against(h, dir, 4.0), dir, 9.0)
			"forest":
				_stand("hw_g_heart", plan.heart(id), Vector2.from_angle(rng.randf() * TAU), 8.0)
			"nest":
				var dir: Vector2 = plan.free_way(id, along, 0.7)
				_stand("hw_g_skull", _against(h, dir, 7.0), dir, 8.0)
			"lake":
				var over := layout.vault_at(h.at.x, h.at.y)
				var rot := rng.randi() % 4
				var roof := _roof_over("hw_g_crown", h.at, rot)
				_put("hw_g_crown", h.at, rot, over if is_inf(roof.y) else roof.y)
			"deep":
				# The ribs of something that died holding the roof up, over the far side of the boss's site.
				_stand("hw_g_arch", h.at + along * 27.0, along, 4.0)
				for side: float in [-1.0, 1.0]:
					var foot: Vector2 = h.at + along * 27.0 + across * side * 15.0
					taken.append(Vector3(foot.x, foot.y, 4.5))

	## A piece whose front (+z) looks away from `dir`.
	func _stand(id: String, at: Vector2, dir: Vector2, radius: float) -> void:
		var rot := _facing(dir)
		# Out of every gallery's way, and where the ground under all of it is nearest to the ground under its middle: it
		# may step a little aside.
		var side := dir.orthogonal()
		var best := at
		var worst := INF
		for step: Vector2 in [Vector2.ZERO, -dir * 1.5, -dir * 3.0, side * 2.0, -side * 2.0, -dir * 5.0,
				side * 4.0 - dir * 2.0, -side * 4.0 - dir * 2.0, -dir * 7.5, side * 7.0, -side * 7.0,
				side * 7.0 - dir * 5.0, -side * 7.0 - dir * 5.0, side * 10.0, -side * 10.0, dir * 3.0, dir * 6.0,
				dir * 6.0 + side * 7.0, dir * 6.0 - side * 7.0, dir * 9.0]:
			var there := at + step
			var deep := layout.terrain_at(there.x, there.y) - _ground_under(id, there, rot)
			var shut := _narrows(id, there, rot) or _on_flat(id, there, rot)
			var bad := maxf(deep - SINK, 0.0) + (100.0 if shut else 0.0)
			if bad < worst - 0.2:
				worst = bad
				best = there
			if worst <= 0.0:
				break
		_put(id, best, rot, minf(_ground_under(id, best, rot) + HOVER, layout.terrain_at(best.x, best.y)))
		taken.append(Vector3(best.x, best.y, radius))

	## `inset` metres off the wall of hall `h` towards `dir`.
	func _against(h: RefCounted, dir: Vector2, inset: float) -> Vector2:
		var far := _wall(h.at + dir * (h.r * 0.5), dir, h.r)
		return h.at + dir * (h.r * 0.5 + (far if far >= 0.0 else h.r * 0.5) - inset)

	# --- scenes set together by hand -----------------------------------------------------------------------------

	func _scenes(id: String) -> void:
		var h: RefCounted = plan.halls[id]
		match h.kind:
			"mouth":
				_scattered(h, "hw_sc_fallroof", 2, 4.5, 0.55, 0.85)
				_along_walls(h, "hw_sc_cairn", 1, 2.0, 4.0)
				_along_walls(h, "hw_sc_strangled", 1, 3.5, 3.5)
			"fork":
				if id == "left":
					_along_walls(h, "hw_flowstone", 3, 3.6, 1.5)
					_along_walls(h, "hw_sc_mushlog", 1, 4.5, 4.0)
					_scattered(h, "hw_sc_cairn", 1, 2.0, 0.4, 0.6)
				else:
					_scattered(h, "hw_sc_camp", 1, 4.0, 0.3, 0.7)
					_scattered(h, "hw_sc_sledge", 1, 3.5, 0.35, 0.65)
					_along_walls(h, "hw_sc_stair", 1, 4.0, 4.0)
			"lake":
				_along_walls(h, "hw_flowstone", 4, 3.6, 1.5)
				_scattered(h, "hw_sc_beast", 1, 5.0, 0.68, 0.82)
				_along_walls(h, "hw_sc_mushlog", 1, 4.5, 4.0)
				_along_walls(h, "hw_sc_shrine", 1, 3.0, 3.5)
			"quarry":
				_benches(h, id)
				_scattered(h, "hw_sc_sledge", 2, 3.5, 0.3, 0.7)
				_along_walls(h, "hw_sc_stair", 1, 4.0, 4.0)
				_along_walls(h, "hw_sc_camp", 1, 4.0, 4.0)
			"forest":
				_scattered(h, "hw_sc_strangled", 3, 3.5, 0.4, 0.85)
				_scattered(h, "hw_sc_mushlog", 2, 4.5, 0.45, 0.8)
				_along_walls(h, "hw_sc_shrine", 1, 3.0, 3.5)
			"nest":
				_scattered(h, "hw_clutch", 4, 4.0, 0.25, 0.7)
				_scattered(h, "hw_sc_brood", 4, 3.5, 0.3, 0.75)
				_along_walls(h, "hw_sc_beast", 1, 5.0, 5.0)
			"deep":
				_scattered(h, "hw_sc_shrine", 2, 3.0, 0.8, 0.9)
				_scattered(h, "hw_sc_strangled", 2, 3.5, 0.78, 0.9)
				_along_walls(h, "hw_flowstone", 4, 3.6, 1.5)
			"nook":
				if id == "nook_a":
					_along_walls(h, "hw_sc_shrine", 1, 3.0, 3.5)
				else:
					_scattered(h, "hw_sc_wellhead", 1, 3.0, 0.2, 0.5)

	## The benches the ancients cut into the wall of their quarry, side by side.
	func _benches(h: RefCounted, id: String) -> void:
		var face: Vector2 = plan.free_way(id, -(plan.along as Vector2), 0.7)
		var done := 0
		for step: float in [0.62, -0.62, 1.05, -1.05, 1.5, -1.5]:
			if done >= 4:
				break
			var dir := face.rotated(step)
			if _clear_of_doors(id, dir, 0.45):
				var at := _against(h, dir, 3.6)
				if _free(at, 3.0):
					_stand("hw_bench" if done % 2 == 0 else "hw_cutface", at, dir, 4.5)
					done += 1

	# --- what grows and lies in each hall ------------------------------------------------------------------------

	func _hall(id: String) -> void:
		var h: RefCounted = plan.halls[id]
		match h.kind:
			"mouth":
				# Blocks of the roof and young stone half way out, between the four ways one first looks.
				for k in 4:
					var dir := Vector2.from_angle(PI * 0.25 + PI * 0.5 * k + rng.randf_range(-0.15, 0.15))
					_put_free(["hw_boulders_a", "hw_teeth_b", "hw_boulders_c", "hw_flowstone"][k],
						h.at + dir * rng.randf_range(18.5, 20.0), 3.0, _facing(dir))
				_along_walls(h, "hw_lamp", 3, 1.0, 5.0)
				_along_walls(h, "hw_boulders_a", 3, 3.6, 3.0)
				_along_walls(h, "hw_boulders_b", 2, 3.2, 3.0)
				_along_walls(h, "hw_caps_b", 3, 3.0, 2.5)
				_hang(h, 9)
			"fork":
				_along_walls(h, "hw_lamp", 2, 1.0, 3.0)
				_along_walls(h, "hw_boulders_c", 2, 3.4, 2.5)
				_along_walls(h, "hw_teeth_a", 2, 3.2, 2.5)
				_along_walls(h, "hw_caps_a", 2, 2.4, 2.0)
				_hang(h, 5)
			"lake":
				_scattered(h, "hw_teeth_b", 3, 3.2, 0.65, 0.85)
				_scattered(h, "hw_pillar_b", 3, 2.6, 0.6, 0.85)
				_along_walls(h, "hw_caps_tall", 4, 3.0, 3.0)
				_along_walls(h, "hw_caps_a", 6, 2.4, 2.5)
				_along_walls(h, "hw_boulders_b", 2, 3.2, 3.0)
				_hang(h, 14)
			"quarry":
				_scattered(h, "hw_winch", 1, 4.5, 0.2, 0.55)
				_along_walls(h, "hw_woodpile", 3, 3.6, 4.0)
				_scattered(h, "hw_cut_b", 3, 3.2, 0.3, 0.75)
				_scattered(h, "hw_cut_a", 3, 3.8, 0.4, 0.8)
				_scattered(h, "hw_lamp", 5, 1.0, 0.3, 0.8)
				_scattered(h, "hw_pillar_a", 1, 4.0, 0.55, 0.75)
				_hang(h, 6)
			"nest":
				_scattered(h, "hw_sacs_b", 3, 3.0, 0.3, 0.85)
				_along_walls(h, "hw_sacs_a", 4, 2.4, 3.0)
				_along_walls(h, "hw_root_c", 4, 3.6, 3.0)
				_scattered(h, "hw_root_a", 2, 4.0, 0.45, 0.75)
				_along_walls(h, "hw_caps_b", 4, 3.0, 2.5)
				_hang(h, 9)
			"forest":
				_scattered(h, "hw_root_b", 6, 2.6, 0.3, 0.88)
				_scattered(h, "hw_root_a", 3, 4.0, 0.35, 0.85)
				_scattered(h, "hw_pillar_b", 4, 2.6, 0.45, 0.9)
				_scattered(h, "hw_pillar_a", 2, 4.0, 0.55, 0.85)
				_along_walls(h, "hw_caps_a", 4, 2.4, 2.5)
				_scattered(h, "hw_caps_tall", 4, 3.0, 0.15, 0.6)
				_scattered(h, "hw_caps_b", 5, 3.0, 0.2, 0.8)
				_hang(h, 10)
			"deep":
				_scattered(h, "hw_pillar_a", 6, 4.0, 0.7, 0.88)
				_scattered(h, "hw_root_b", 6, 2.6, 0.6, 0.88)
				_along_walls(h, "hw_root_a", 4, 4.0, 3.5)
				_scattered(h, "hw_lamp", 6, 1.0, 0.52, 0.7)
				_along_walls(h, "hw_caps_tall", 4, 3.0, 3.0)
				_hang(h, 16)
			"nook":
				_along_walls(h, "hw_caps_tall", 2, 3.0, 2.5)
				_along_walls(h, "hw_lamp", 1, 1.0, 2.5)
				_along_walls(h, "hw_sacs_b", 1, 3.0, 2.5)
				_hang(h, 3)
		if id == "low":
			for k in 7:
				var at: Vector2 = plan.well + Vector2.from_angle(TAU * k / 7.0 + 0.4) * (well_r + 3.4)
				_rest("hw_caps_b", at, rng.randi() % 4, SINK)

	## Along the galleries: the ancients' marks and lamps on the way down, what they left, arches of root over some,
	## ribs of rock over the ribbed ones, teeth overhead. The deeper, the more mushrooms.
	func _passages() -> void:
		for pair: String in ["left>west", "right>east"]:
			var leg: Array = plan.legs[pair]
			_ribs(leg)
			# A lamp of the ancients where the way bends, to tell the bend from afar.
			var bend: Vector2 = leg[1]
			var inward: Vector2 = ((leg[0] - bend).normalized() + (leg[2] - bend).normalized()).normalized()
			for c: RefCounted in plan.ways:
				if c.b.distance_to(bend) < 1.0:
					_put_aside("hw_lamp", bend, -inward, float(c.r), 0.8)
		var scenes: Array[String] = ["hw_sc_cairn", "hw_sc_strangled", "hw_sc_cairn", "hw_sc_sledge", "hw_sc_mushlog",
			"hw_sc_cairn", "hw_sc_beast", "hw_sc_stair"]
		var next := rng.randi() % scenes.size()
		var index := 0
		for c: RefCounted in plan.ways:
			var span: Vector2 = c.b - c.a
			var length := span.length()
			var way := span / maxf(length, 0.01)
			var side := way.orthogonal()
			var run := 8.0
			var flip := 1.0
			if index % 3 == 2 and length > 30.0:
				_arch(c)
			while run < length - 5.0:
				var t := run / length
				var mid: Vector2 = c.a + way * run
				var floor_y: float = c.floor_at(t)
				var deep := clampf(-floor_y / 40.0, 0.0, 1.0)
				flip = -flip
				var out: Vector2 = side * flip
				var reach := float(c.r)
				var roll := rng.randf()
				var placed := false
				if roll < 0.34:
					var id: String = scenes[next % scenes.size()]
					var radius := 1.8 if id == "hw_sc_cairn" else 2.6
					placed = _put_aside(id, mid, out, reach, radius, _facing(out))
					if placed:
						next += 1
				if not placed:
					if roll < 0.3 + 0.35 * deep:
						_put_aside("hw_caps_a" if rng.randf() < 0.5 else "hw_caps_b", mid, out, reach, 1.6)
					elif roll < 0.62:
						_put_aside("hw_boulders_c" if rng.randf() < 0.6 else "hw_teeth_a", mid, out, reach, 2.2)
					elif roll < 0.86:
						_put_aside("hw_lamp", mid, out, reach, 0.8)
					else:
						_put_aside("hw_root_c", mid, out, reach, 2.4)
				if rng.randf() < 0.55:
					_put_hung("hw_hang_a" if rng.randf() < 0.5 else "hw_hang_b", mid + side * rng.randf_range(-3.0, 3.0))
				run += rng.randf_range(10.0, 14.0)
			index += 1

	## An arch of root over the middle of a gallery, before anything else is set along it: its feet count as things that
	## stand, so that nothing is put facing them.
	func _arch(c: RefCounted) -> void:
		var from: Vector2 = c.a
		var span: Vector2 = c.b - from
		var at := from + span * 0.5
		# The arch spans along its own x: turned across the way.
		var rot := 1 if absf(span.x) > absf(span.y) else 0
		var feet_of: Array[Vector3] = []
		for b: Array in (by_id.hw_arch as LevelPieceDef).rotated_boxes(rot):
			var foot := at + Vector2(float(b[0]), float(b[2]))
			var reach := maxf(float(b[3]), float(b[5])) * 0.5
			if not _free(foot, reach):
				return
			feet_of.append(Vector3(foot.x, foot.y, reach))
		if _rest("hw_arch", at, rot, SINK):
			taken.append_array(feet_of)

	## Ribs of rock across a ribbed gallery, under the dips of its vault. Seen only: their feet are in the walls.
	func _ribs(leg: Array) -> void:
		for i in 2:
			var from: Vector2 = leg[i]
			var to: Vector2 = leg[i + 1]
			var length := from.distance_to(to)
			var way := (to - from) / maxf(length, 0.01)
			var every: float = plan.RIB_EVERY
			var s := every
			while s < length - 3.0:
				var at := from + way * s
				if _far_from_halls(at, 2.0):
					var ground := layout.terrain_at(at.x, at.y)
					var over := layout.vault_at(at.x, at.y)
					if over - ground > 4.0 and over - ground < 14.0:
						var turn := atan2(way.x, way.y)
						var basis := Basis(Vector3.UP, turn).scaled(Vector3(1.0, (over - ground) / 8.0, 1.0))
						_model("rib_%s" % ["a", "b"][int(s / every) % 2], Transform3D(basis, Vector3(at.x, ground, at.y)))
				s += every

	func _far_from_halls(at: Vector2, more: float) -> bool:
		for h: RefCounted in plan.halls.values():
			if at.distance_to(h.at) < h.r + more:
				return false
		return true

	# --- loose things --------------------------------------------------------------------------------------------

	## What lies on the floor and stops nobody: stone banked at the foot of the walls, young teeth and root backs in
	## groups with bare floor between them, the ancients' flagstones in the quarry, fallen rock and pale grass under the
	## holes to the sky.
	func _litter() -> void:
		var own := RandomNumberGenerator.new()
		own.seed = plan.seed + 2
		for id: String in plan.halls:
			var h: RefCounted = plan.halls[id]
			var groups := ceili(float(h.r) / 5.0)
			var turn := own.randf() * TAU
			for k in groups:
				var dir := Vector2.from_angle(turn + TAU * k / groups + own.randf_range(-0.2, 0.2))
				var wall := _wall(h.at, dir, h.r + 9.0)
				if wall < 0.0:
					continue
				_drop("hw_scree_a" if own.randf() < 0.6 else "hw_scree_b", h.at + dir * (wall - 1.2), _facing(dir))
				if k % 3 == 1:
					_drop("hw_terrace_a" if own.randf() < 0.5 else "hw_terrace_b", h.at + dir.rotated(-2.0 / h.r) * (wall - 2.6),
						_facing(dir))
				elif k % 3 == 2:
					_drop("hw_fan_a" if own.randf() < 0.6 else "hw_fan_b", h.at + dir.rotated(3.0 / h.r) * (wall - 3.0),
						_facing(dir))
				if own.randf() < 0.75:
					_drop("hw_scree_b", h.at + dir.rotated(5.0 / h.r) * (wall - 1.8), _facing(dir))
				if own.randf() < 0.65:
					_drop("hw_stubs_a" if own.randf() < 0.5 else "hw_stubs_b",
						h.at + dir.rotated(-4.0 / h.r) * (wall - 4.5), own.randi() % 4)
			for k in groups / 2 + 2:
				var at: Vector2 = h.at + Vector2.from_angle(own.randf() * TAU) * (h.r * own.randf_range(0.35, 0.75))
				if h.kind in ["mouth", "deep"] and at.distance_to(h.at) < 17.0:
					continue
				var roll := own.randf()
				var what := "hw_ridge" if roll < 0.4 else ("hw_stubs_b" if roll < 0.65 else ("hw_slabs" if roll < 0.8 \
					else "hw_scree_b"))
				_drop(what, at, own.randi() % 4)
			# Old pools out on the floor.
			for k in 1 + int(float(h.r) / 12.0):
				var at: Vector2 = h.at + Vector2.from_angle(own.randf() * TAU) * (h.r * own.randf_range(0.3, 0.7))
				if not (h.kind in ["mouth", "deep"] and at.distance_to(h.at) < 17.0):
					_drop("hw_rims_a" if own.randf() < 0.5 else "hw_rims_b", at, own.randi() % 4)
			if h.kind == "quarry":
				for k in 12:
					var at: Vector2 = h.at + Vector2.from_angle(own.randf() * TAU) * (h.r * own.randf_range(0.1, 0.7))
					_drop("hw_slabs", at, own.randi() % 4)
		# The landing itself: clusters of broken stone and root backs about it, with bare floor between.
		var arrive: Vector2 = plan.halls.mouth.at
		var first := own.randf() * TAU
		for k in 5:
			var dir := Vector2.from_angle(first + TAU * k / 5.0 + own.randf_range(-0.25, 0.25))
			var at := arrive + dir * own.randf_range(7.5, 11.0)
			_drop(["hw_scree_b", "hw_ridge", "hw_stubs_b", "hw_scree_a", "hw_ridge"][k], at, _facing(dir))
			_drop("hw_tuft_b" if k % 2 == 0 else "hw_stubs_a", at + dir.orthogonal() * 3.0 + dir * 2.0, own.randi() % 4)
		# Rock come down with the roof, in a broken ring under each hole, and pale grass that found the light.
		for hole: Array in [[plan.halls.mouth, 15.0, 30], [plan.halls.deep, 11.0, 12]]:
			var h: RefCounted = hole[0]
			var turn := own.randf() * TAU
			for k in 9:
				if k % 4 == 3:
					continue
				var dir := Vector2.from_angle(turn + TAU * k / 9.0 + own.randf_range(-0.2, 0.2))
				_drop("hw_scree_a", h.at + dir * (float(hole[1]) + own.randf_range(1.5, 4.0)), _facing(dir))
			for k in int(hole[2]):
				var far := float(hole[1]) * sqrt(own.randf()) * 1.15
				if far < 4.5:
					continue
				var at: Vector2 = h.at + Vector2.from_angle(own.randf() * TAU) * far
				_drop("hw_tuft_a" if own.randf() < 0.6 else "hw_tuft_b", at, own.randi() % 4)
		for c: RefCounted in plan.ways:
			var span: Vector2 = c.b - c.a
			var length := span.length()
			var way := span / maxf(length, 0.01)
			var side := way.orthogonal()
			var run := own.randf_range(3.0, 7.0)
			var flip := 1.0
			while run < length - 4.0:
				flip = -flip
				var mid: Vector2 = c.a + way * run
				var dir := side * flip
				var wall := _wall(mid, dir, c.r + 8.0)
				if wall > 0.0:
					var roll := own.randf()
					if roll < 0.55:
						_drop("hw_scree_a" if own.randf() < 0.5 else "hw_scree_b", mid + dir * (wall - 1.1), _facing(dir))
					elif roll < 0.75:
						_drop("hw_stubs_b", mid + dir * (wall - 2.0), _facing(dir))
					elif roll < 0.9:
						_drop("hw_ridge", mid + dir * (wall - 2.6), _facing(dir))
				run += own.randf_range(6.0, 10.0)

	# --- the far things, only seen -------------------------------------------------------------------------------

	## Galleries the ancients cut high in the walls, a sealed gate, curtains of stone that fell like water, bridges of
	## rock under the vault, fans of root, keepers in niches, the chains of the way down and, past the holes, what stands
	## on the skin of the planet.
	func _far_things() -> void:
		var along: Vector2 = plan.along
		var across: Vector2 = plan.across
		var halls: Dictionary = plan.halls
		for id: String in halls:
			var h: RefCounted = halls[id]
			match h.kind:
				"deep":
					_on_wall(h, "gate", along, 0.0, -0.6)
					for angle: float in [0.75, -0.75]:
						_on_wall(h, "balcony", along.rotated(angle), 8.5, 0.0)
					_on_wall(h, "falls", across, 0.0, -0.6)
					_on_wall(h, "rootfan", -across, 9.0, 0.0)
					_on_wall(h, "stair", along.rotated(-1.9), 2.0, 0.0)
				"quarry":
					var face: Vector2 = plan.free_way(id, -along, 0.7)
					_on_wall(h, "balcony", plan.free_way(id, face.rotated(1.9), 0.4), 5.5, 0.0)
					_on_wall(h, "stair", plan.free_way(id, face.rotated(-1.9), 0.4), 1.5, 0.0)
				"lake":
					_on_wall(h, "falls", plan.free_way(id, across, 0.5), 0.0, -0.8)
					_on_wall(h, "falls", plan.free_way(id, -along, 0.5), 0.0, -0.8)
					_on_wall(h, "balcony", plan.free_way(id, along, 0.5), 6.0, 0.0)
					_bridge(h, across, 0.4)
				"forest":
					_bridge(h, along.rotated(0.6), -0.35)
					for k in 3:
						_on_wall(h, "rootfan", plan.free_way(id, Vector2.from_angle(TAU * k / 3.0), 0.4), 7.0, 0.0)
				"nest":
					for k in 3:
						_on_wall(h, "rootfan", plan.free_way(id, Vector2.from_angle(TAU * k / 3.0 + 1.0), 0.4), 5.0, 0.0)
				"fork":
					_on_wall(h, "niche", plan.free_way(id, h.at - halls.mouth.at, 0.6), 2.4, 0.0)
					_on_wall(h, "falls" if id == "left" else "balcony", plan.free_way(id, across * (1.0 if id == "left"
						else -1.0), 0.6), 0.0 if id == "left" else 4.6, -0.6 if id == "left" else 0.0)
				"nook":
					_on_wall(h, "niche", plan.free_way(id, h.at - halls.mouth.at, 0.6), 1.4, 0.0)
				"mouth":
					_on_wall(h, "balcony", -along.rotated(0.7), 5.0, 0.0)
					_on_wall(h, "niche", -along.rotated(-0.7), 3.0, 0.0)
		# The chains of the way down hang through the hole over its frame.
		var mouth: RefCounted = halls.mouth
		var drop: Vector2 = mouth.at - along * 13.5
		_model("chains", Transform3D(Basis(Vector3.UP, atan2(along.x, along.y)), Vector3(drop.x, mouth.floor_y + 19.0,
			drop.y)))

	## A far thing with its back in the wall of hall `h` towards `dir`, its foot `up` metres over the floor there.
	func _on_wall(h: RefCounted, what: String, dir: Vector2, up: float, sink: float) -> void:
		var from: Vector2 = h.at + dir * (h.r * 0.5)
		var far := _wall(from, dir, h.r)
		if far < 0.0:
			return
		# The wall leans back as it rises: on until the rock stands as high as the thing's foot.
		var at := from + dir * far
		var goal: float = h.floor_y + up + sink
		var on := 0.0
		while layout.terrain_at(at.x, at.y) < goal and layout.vault_at(at.x, at.y) > goal + 1.0:
			on += 0.5
			if on > 10.0:
				return
			at += dir * 0.5
		at += dir * 0.6
		var basis := Basis(Vector3.UP, atan2(-dir.x, -dir.y))
		var place := Transform3D(basis, Vector3(at.x, h.floor_y + up + sink, at.y))
		# Roots lie a hand thick on the wall: sunk as far as the rest, they are wholly in it.
		if what == "rootfan":
			var out := 0
			while _shown(place) < FAN_SHOWN and out < 16:
				place.origin -= Vector3(dir.x, 0.0, dir.y) * 0.3
				out += 1
			if _shown(place) < FAN_SHOWN:
				return
		_model(what, place)

	## The share of a root fan set at `place` that stands out of the rock.
	func _shown(place: Transform3D) -> float:
		var shown := 0
		for x: float in [-3.5, -1.75, 0.0, 1.75, 3.5]:
			for y: float in [2.0, 4.0, 6.0, 8.0]:
				var p := place * Vector3(x, y, 0.4)
				shown += int(p.y > layout.terrain_at(p.x, p.z) and p.y < layout.vault_at(p.x, p.z))
		return shown / 20.0

	## A bridge of rock across hall `h` high under its vault, `aside` of its radius off the middle.
	func _bridge(h: RefCounted, dir: Vector2, aside: float) -> void:
		var at: Vector2 = h.at + dir.orthogonal() * (h.r * aside)
		var high: float = h.floor_y + h.high * 0.66
		var wide: float = (h.r * 2.0 + 6.0) / 60.0
		var basis := Basis(Vector3.UP, -dir.angle()) * Basis.from_scale(Vector3(wide, 1.0, 1.0))
		_model("bridge", Transform3D(basis, Vector3(at.x, high, at.y)))

	func _model(what: String, place: Transform3D) -> void:
		layout.models.append({"path": VISTA + what + ".glb", "transform": place})

	# --- the ways of placing -------------------------------------------------------------------------------------

	func _along_walls(h: RefCounted, id: String, count: int, radius: float, inset: float) -> void:
		var done := 0
		for attempt in count * 12:
			if done >= count:
				break
			var dir := Vector2.from_angle(rng.randf() * TAU)
			var far: float = h.r * 0.5
			while far < h.r + 8.0 and _open(h.at + dir * (far + 1.0), h.floor_y):
				far += 1.0
			if _put_free(id, h.at + dir * (far - inset), radius, _facing(dir)):
				done += 1

	func _scattered(h: RefCounted, id: String, count: int, radius: float, near: float, far: float) -> void:
		var done := 0
		for attempt in count * 12:
			if done >= count:
				break
			var at: Vector2 = h.at + Vector2.from_angle(rng.randf() * TAU) * (h.r * rng.randf_range(near, far))
			if _open(at, h.floor_y) and _put_free(id, at, radius, rng.randi() % 4):
				done += 1

	func _hang(h: RefCounted, count: int) -> void:
		# Fewer than a fringe: each cluster is seen by itself.
		for i in ceili(count * 0.7):
			var at: Vector2 = h.at + Vector2.from_angle(rng.randf() * TAU) * (h.r * sqrt(rng.randf()) * 0.92)
			_put_hung("hw_hang_a" if rng.randf() < 0.55 else "hw_hang_b", at)

	## Whether the floor at `at` is about that of the space there, with room over it.
	func _open(at: Vector2, floor_y: float) -> bool:
		var ground := layout.terrain_at(at.x, at.y)
		return absf(ground - floor_y) < 2.6 and layout.vault_at(at.x, at.y) - ground > 5.0

	func _clear_of_doors(id: String, dir: Vector2, apart: float) -> bool:
		for door: float in plan.doors(id):
			if absf(angle_difference(dir.angle(), door)) < apart:
				return false
		return true

	func _free(at: Vector2, radius: float) -> bool:
		for t in taken:
			if at.distance_to(Vector2(t.x, t.y)) < radius + t.z:
				return false
		return true

	func _put_free(id: String, at: Vector2, radius: float, rot: int = -1) -> bool:
		var ground := layout.terrain_at(at.x, at.y)
		if layout.vault_at(at.x, at.y) - ground < 5.0:
			return false
		if not id.begins_with("hw_caps") and plan.from_ways(at) < radius + LANE:
			return false
		# Not on a bank, where half of it would be under the floor.
		for off: Vector2 in [Vector2(1.8, 0.0), Vector2(-1.8, 0.0), Vector2(0.0, 1.8), Vector2(0.0, -1.8)]:
			if absf(layout.terrain_at(at.x + off.x, at.y + off.y) - ground) > 1.1:
				return false
		if not _free(at, radius) or not _rest(id, at, rng.randi() % 4 if rot < 0 else rot, SINK):
			return false
		taken.append(Vector3(at.x, at.y, radius))
		return true

	## Against the wall of a gallery `reach` wide to a side, `out` of its middle: 8 m of way stay clear on the other
	## side of it.
	func _put_aside(id: String, mid: Vector2, out: Vector2, reach: float, radius: float, rot: int = -1) -> bool:
		var at := mid + out * (reach - radius * 0.5)
		if layout.vault_at(at.x, at.y) - layout.terrain_at(at.x, at.y) < 4.0:
			return false
		if plan.from_ways(at) < radius + maxf(8.0 - reach, 1.0) or not _free(at, radius) or _faced(at, out, radius) \
				or not _rest(id, at, rng.randi() % 4 if rot < 0 else rot, SINK):
			return false
		taken.append(Vector3(at.x, at.y, radius))
		return true

	## Whether something that stands faces a thing of `radius` at `at` from `-out`, across a way, with less than 8 m
	## between them.
	func _faced(at: Vector2, out: Vector2, radius: float) -> bool:
		for t in taken:
			var between := at - Vector2(t.x, t.y)
			var across := between.dot(out)
			if across > 0.0 and across - radius - t.z < 8.0 and absf(between.dot(out.orthogonal())) < radius + t.z:
				return true
		return false

	## Whether something solid of a piece at `at` would stand on the flat of the landing or of the boss's site.
	func _on_flat(id: String, at: Vector2, rot: int) -> bool:
		var piece: LevelPieceDef = by_id.get(id)
		if piece == null:
			return false
		for b: Array in piece.rotated_boxes(rot):
			if b.size() > 6 and not bool(b[6]):
				continue
			var mid := at + Vector2(float(b[0]), float(b[2]))
			var half := Vector2(float(b[3]), float(b[5])) * 0.5
			for hall: String in ["mouth", "deep"]:
				var flat: Vector2 = plan.halls[hall].at
				if flat.distance_to(flat.clamp(mid - half, mid + half)) < FLAT:
					return true
		return false

	## Whether something solid of a piece at `at` leaves a gallery less than 8 m wide on both sides of it.
	func _narrows(id: String, at: Vector2, rot: int) -> bool:
		var piece: LevelPieceDef = by_id.get(id)
		if piece == null:
			return false
		for b: Array in piece.rotated_boxes(rot):
			if b.size() > 6 and not bool(b[6]) or float(b[1]) - float(b[4]) * 0.5 > 3.0:
				continue
			var mid := at + Vector2(float(b[0]), float(b[2]))
			for c: RefCounted in plan.ways:
				var from: Vector2 = c.a
				var span: Vector2 = c.b - from
				var length := span.length()
				var way := span / maxf(length, 0.01)
				var along := (mid - from).dot(way)
				if along < 0.0 or along > length:
					continue
				var side := way.orthogonal()
				var off := (mid - from).dot(side)
				var half := (absf(side.x) * float(b[3]) + absf(side.y) * float(b[5])) * 0.5
				var deep := (absf(way.x) * float(b[3]) + absf(way.y) * float(b[5])) * 0.5
				var r := float(c.r)
				if absf(off) - half >= r + 3.0:
					continue
				for at_along: float in [along - deep, along, along + deep]:
					var across := from + way * clampf(at_along, 0.0, length)
					if not _far_from_halls(across, 0.0):
						continue
					var floor_of := _breadth(across, side, r)
					var left := off - half - floor_of.x
					var right := floor_of.y - off - half
					var whole := floor_of.y - floor_of.x
					if off + half > floor_of.x and off - half < floor_of.y and maxf(left, right) < minf(8.0, whole - 0.9):
						return true
		return false

	## How far the floor of a gallery runs to either side of `mid`: Vector2(to the left, below 0; to the right).
	func _breadth(mid: Vector2, side: Vector2, r: float) -> Vector2:
		var floor_y := layout.terrain_at(mid.x, mid.y)
		var out := Vector2.ZERO
		for k in 2:
			var dir := -1.0 if k == 0 else 1.0
			var off := 0.0
			while off < r + 3.0:
				var p := mid + side * (dir * (off + 0.5))
				var ground := layout.terrain_at(p.x, p.y)
				if absf(ground - floor_y) >= 2.5 or layout.vault_at(p.x, p.y) - ground < 3.0:
					break
				off += 0.5
			out[k] = dir * off
		return out

	## Hung so high that every tooth of it starts in the rock; not at all by a hole to the sky.
	func _put_hung(id: String, at: Vector2) -> void:
		var over := layout.vault_at(at.x, at.y)
		if is_inf(over) or over - layout.terrain_at(at.x, at.y) < 8.5:
			return
		var rot := rng.randi() % 4
		var roof := _roof_over(id, at, rot)
		if roof.y - roof.x > ROOF_UNEVEN or roof.y + float(feet[id].low) - layout.terrain_at(at.x, at.y) < 3.5:
			return
		_put(id, at, rot, roof.y)

	## A point of a piece's footprint ([x, z, y]) turned `rot` quarter turns and set at `at`, on the map.
	func _turned(at: Vector2, point: Array, rot: int) -> Vector2:
		return at + Vector2(float(point[0]), float(point[1])).rotated(-rot * PI * 0.5)

	## The lowest the ground runs under the feet of a piece set at `at`: the height of its origin at which the foot
	## over the lowest ground just touches it.
	func _ground_under(id: String, at: Vector2, rot: int) -> float:
		var low := INF
		for p: Vector3 in _soles(id, rot):
			low = minf(low, layout.terrain_at(at.x + p.x, at.y + p.y) - p.z)
		return layout.terrain_at(at.x, at.y) if low == INF else low

	## Where the ground is felt under a piece turned `rot` quarter turns: Vector3(x, z, the foot's height) from its
	## origin, one to a cell of half a metre, with the highest foot near it. A step about every foot too: at the lip of
	## a ledge the ground falls within a hand of it.
	func _soles(id: String, rot: int) -> PackedVector3Array:
		var key := "%s %d" % [id, rot]
		if not soles.has(key):
			var cells := {}
			for p: Array in feet[id].foot:
				var on := _turned(Vector2.ZERO, p, rot)
				for near: Vector2 in [Vector2.ZERO, Vector2(0.3, 0.0), Vector2(-0.3, 0.0), Vector2(0.0, 0.3), Vector2(0.0, -0.3)]:
					var q := on + near
					var cell := Vector2i((q * 2.0).round())
					if not cells.has(cell) or float(p[2]) > (cells[cell] as Vector3).z:
						cells[cell] = Vector3(q.x, q.y, float(p[2]))
			soles[key] = PackedVector3Array(cells.values())
		return soles[key]

	## The least and the most height of its origin at which each top point of a hung piece meets the vault. Under open
	## sky the most is INF.
	func _roof_over(id: String, at: Vector2, rot: int) -> Vector2:
		var out := Vector2(INF, -INF)
		for p: Array in feet[id].top:
			var on := _turned(at, p, rot)
			var origin := layout.vault_at(on.x, on.y) - float(p[2])
			out = Vector2(minf(out.x, origin), maxf(out.y, origin))
		return out

	## Sets a standing piece with no foot in the air, sunk at most `sink` below the ground at its middle; a column only
	## where it reaches the vault. False where it cannot.
	func _rest(id: String, at: Vector2, rot: int, sink: float) -> bool:
		if not feet.has(id):
			return false
		at = at.snappedf(Level.HCELL)
		if _narrows(id, at, rot) or _on_flat(id, at, rot):
			return false
		var middle := layout.terrain_at(at.x, at.y)
		var piece: LevelPieceDef = by_id.get(id)
		if piece and piece.has_tag(LevelPieceDef.TAG_DRAPE):
			# Its model follows the ground (LevelDrape): only not over a bank, up which it would be drawn out.
			if not _even(id, at, rot, middle):
				return false
			_put(id, at, rot, middle)
			return true
		var lift := minf(_ground_under(id, at, rot) + HOVER, middle)
		if middle - lift > sink:
			return false
		if id.begins_with("hw_pillar") and layout.vault_at(at.x, at.y) > lift + float(feet[id].tall) - 0.4:
			return false
		_put(id, at, rot, lift)
		return true

	## Whether the ground under a loose thing runs no farther than STEEP_LOOSE from the height at its middle.
	func _even(id: String, at: Vector2, rot: int, middle: float) -> bool:
		for p: Vector3 in _soles(id, rot):
			if absf(layout.terrain_at(at.x + p.x, at.y + p.y) - middle) > STEEP_LOOSE:
				return false
		return true

	## Metres from `from` towards `dir` to where the ground starts up as a wall, or -1 with none within `far`.
	func _wall(from: Vector2, dir: Vector2, far: float) -> float:
		var was := layout.terrain_at(from.x, from.y)
		var step := 1.0
		while step <= far:
			var at := from + dir * step
			var ground := layout.terrain_at(at.x, at.y)
			if ground - was > 1.2 or layout.vault_at(at.x, at.y) - ground < 2.0:
				return step - 1.0
			was = ground
			step += 1.0
		return -1.0

	## The quarter turn that puts the back of a piece towards `dir`, its front (+z) inward.
	func _facing(dir: Vector2) -> int:
		if absf(dir.x) > absf(dir.y):
			return 1 if dir.x < 0.0 else 3
		return 0 if dir.y < 0.0 else 2

	## A loose thing that stops nobody: only where the floor about it is even.
	func _drop(id: String, at: Vector2, rot: int) -> void:
		var ground := layout.terrain_at(at.x, at.y)
		if layout.vault_at(at.x, at.y) - ground < 3.0 or at.distance_to(plan.well) < well_r + 3.5 \
				or layout.is_water(at.x, at.y, 0.5):
			return
		_rest(id, at, rot, 0.0)

	## `lift`: the height of the piece's origin (_rest, _roof_over).
	func _put(id: String, at: Vector2, rot: int, lift: float) -> void:
		var piece: LevelPieceDef = by_id.get(id)
		if piece == null:
			return
		# On the lattice of the enemies' grid, so that a cell of the model is a cell of the world's.
		at = at.snappedf(Level.HCELL)
		var half := layout.outer_half()
		var size := Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size
		layout.placements.append({"id": id, "cell": Vector2i(floori((at.x + half) / LevelPieceDef.BLOCK),
			floori((at.y + half) / LevelPieceDef.BLOCK)), "rot": rot, "size": size, "center": Vector3(at.x, 0.0, at.y),
			"kind": "piece", "lift": lift, "props": true})
		for b: Array in piece.rotated_boxes(rot):
			if b.size() < 7 or bool(b[6]):
				layout.boxes.append([at.x + float(b[0]), float(b[1]) + lift, at.y + float(b[2]), b[3], b[4], b[5]])
