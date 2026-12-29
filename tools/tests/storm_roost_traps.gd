extends Node
## The Storm Roost holds nobody: on seeds 1-60 and 101-112 there is no place the spearman or the walker on walls can get
## into and not leave. The ground's height samples are searched for two kinds of place, with a looser rule than the one
## the planet's plan makes them by: a slot, a sample that stands over 45 degrees under both its sides; and a patch of
## floor (no steeper than 45 degrees) with no walk back to the landing and no chain of slides down that ends in one.
## Every place found is then tried with the game's own movement code on the built level: a slot is dropped into, and
## whoever stays off the floor, or stands in a patch, walks, jumps and dashes to get away. Exits with code 1 if anybody
## cannot.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/storm_roost_traps.gd
## [--seeds=12,14]

const Plan := preload("res://mods/core/storm_roost_plan.gd")

const ID := "storm_roost"
const TIME_LIMIT := 1800.0
const DT := 1.0 / 60.0
## The spearman and Hex, as the stats their bodies move by; both jump 1.5 m.
const BODIES := {"Navij": 0.0, "Hex": 1.0}
## Rise over run a hero stands on: CharacterBody3D.floor_max_angle.
const STEEP := 1.0
## Slots this near each other are one place, metres; patches tried of one seed, the largest first.
const APART := 2.5
const PATCHES := 8

var _frames := 0
var _world: World
var _view: SubViewport
var _player: Player
var _level: Level
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	Hooks.on("level.choose", func(ctx: Dictionary) -> void:
		ctx.planet = ID
		ctx.seed = 6)
	PlanetDef.current = Content.planets[ID]


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 1:
		_world = World.new()
		add_child(_world)
		_world.setup_server(6)
		_world.set_physics_process(false)
	if _frames != 3:
		return
	set_physics_process(false)
	_run()


func _run() -> void:
	var seeds: Array = range(1, 61) + range(101, 113)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="):
			seeds = Array(a.get_slice("=", 1).split(",")).map(func(v: String) -> int: return int(v))
	_view = SubViewport.new()
	_view.own_world_3d = true
	add_child(_view)
	_player = Player.new()
	_player.setup(_world, 2, "T", false, false)
	_view.add_child(_player)
	var pieces := PlanetDef.pieces_of(Content.planets[ID])
	var tried := 0
	for s: int in seeds:
		var layout := Plan.generate(s, pieces, {})
		var slots := _slots(layout)
		var held := _patches(layout)
		var patches: Array = held[0]
		if slots.is_empty() and patches.is_empty():
			continue
		_level = Level.new()
		_view.add_child(_level)
		_level.build(s, false, {"planet": ID})
		for i in 3:
			await get_tree().physics_frame
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var caught := []
		for body: String in BODIES:
			_dress(BODIES[body])
			for slot: Vector3 in slots:
				var rest: Variant = _dropped(slot, rng)
				if rest == null:
					continue
				tried += 1
				if not _leaves(rest, held[1], layout, rng):
					caught.append("%s wedged at %s" % [body, (rest as Vector3).snapped(Vector3.ONE * 0.1)])
			for patch: Dictionary in patches:
				var from: Vector3 = patch.at
				_place(from + Vector3.UP * 0.6)
				_settle(60)
				tried += 1
				if not _leaves(_player.position, held[1], layout, rng):
					caught.append("%s held in %d m2 at %s" % [body, patch.size, from.snapped(Vector3.ONE * 0.1)])
		_check("seed %d holds nobody" % s, caught.slice(0, 6), [])
		_level.free()
		await get_tree().physics_frame
	print("[test] storm_roost_traps: %d places tried with a body; %s" % [tried,
		"ok" if _failed == 0 else "%d failed" % _failed])
	get_tree().quit(1 if _failed > 0 else 0)


## Where the hero can wedge: samples standing more than 45 degrees under the ground on both their sides.
func _slots(layout: LevelGenerator.Layout) -> Array[Vector3]:
	var n := layout.samples()
	var h := layout.terrain
	var outer := layout.outer_half()
	var out: Array[Vector3] = []
	var first := int(LevelPieceDef.BLOCK)
	for z in range(first, n - first):
		for x in range(first, n - first):
			var k := z * n + x
			var here := h[k]
			var shut := false
			for d: int in [1, n, n + 1, n - 1]:
				var over := here + STEEP * (1.0 if d == 1 or d == n else 1.414)
				if h[k - d] > over and (h[k + d] > over or (h[k + d] < here + 0.2 and h[k + 2 * d] > over)):
					shut = true
					break
			if not shut:
				continue
			var at := Vector3(x - outer, here, z - outer)
			if not out.any(func(o: Vector3) -> bool: return Vector2(o.x - at.x, o.z - at.z).length() < APART):
				out.append(at)
	return out


## [patches of floor with no way home, each {at: its lowest square, size: square metres}; per square: 1 if it is floor
## that walks to the landing].
func _patches(layout: LevelGenerator.Layout) -> Array:
	var n := layout.samples()
	var h := layout.terrain
	var outer := layout.outer_half()
	var first := int(LevelPieceDef.BLOCK)
	var floor_at := PackedByteArray()
	floor_at.resize(n * n)
	var level := PackedFloat32Array()
	level.resize(n * n)
	for z in range(first, n - 1 - first):
		for x in range(first, n - 1 - first):
			var k := z * n + x
			var a := h[k]
			var b := h[k + 1]
			var c := h[k + n]
			var d := h[k + n + 1]
			level[k] = (a + d) * 0.5
			floor_at[k] = int((b - a) * (b - a) + (d - b) * (d - b) <= STEEP * STEEP
				and (d - c) * (d - c) + (c - a) * (c - a) <= STEEP * STEEP)
	var middle := (n / 2) * n + n / 2
	var home := PackedByteArray()
	home.resize(n * n)
	home[middle] = 1
	var queue := PackedInt32Array([middle])
	var at := 0
	while at < queue.size():
		var u := queue[at]
		at += 1
		for v: int in [u - 1, u + 1, u - n, u + n]:
			if floor_at[v] == 1 and home[v] == 0:
				home[v] = 1
				queue.append(v)
	# Backwards from home: who gets to a square that gets home, by a step on floor or by a slide from a steep one.
	var gets := home.duplicate()
	at = 0
	while at < queue.size():
		var v := queue[at]
		at += 1
		for u: int in [v - 1, v + 1, v - n, v + n, v - n - 1, v - n + 1, v + n - 1, v + n + 1]:
			if gets[u] == 1 or u % n < first or u / n < first or u % n >= n - 1 - first or u / n >= n - 1 - first:
				continue
			var side := absi(u - v) == 1 or absi(u - v) == n
			var moves := false
			if floor_at[u] == 1:
				# A step on to the next floor, or over its edge on to a steeper, lower square.
				moves = side and (floor_at[v] == 1 or level[v] < level[u])
			else:
				moves = level[v] < level[u] and v == _lowest(level, n, first, u)
			if moves:
				gets[u] = 1
				queue.append(u)
	var done := PackedByteArray()
	done.resize(n * n)
	var patches: Array = []
	for start in n * n:
		if floor_at[start] == 0 or gets[start] == 1 or done[start] == 1:
			continue
		var cells := PackedInt32Array([start])
		done[start] = 1
		var i := 0
		var low := start
		while i < cells.size():
			var u := cells[i]
			i += 1
			if level[u] < level[low]:
				low = u
			for v: int in [u - 1, u + 1, u - n, u + n]:
				if floor_at[v] == 1 and gets[v] == 0 and done[v] == 0:
					done[v] = 1
					cells.append(v)
		patches.append({"at": Vector3(low % n + 0.5 - outer, level[low], low / n + 0.5 - outer), "size": cells.size()})
	patches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.size > b.size)
	return [patches.slice(0, PATCHES), home]


## The lowest of the squares round `u`, itself if none is lower.
func _lowest(level: PackedFloat32Array, n: int, first: int, u: int) -> int:
	var best := u
	for v: int in [u - 1, u + 1, u - n, u + n, u - n - 1, u - n + 1, u + n - 1, u + n + 1]:
		if v % n < first or v / n < first or v % n >= n - 1 - first or v / n >= n - 1 - first:
			continue
		if level[v] < level[best]:
			best = v
	return best


func _dress(surface_walk: float) -> void:
	_player.recompute_stats()
	_player.stats["jump_height"] = 1.5
	_player.stats["extra_jumps"] = 0.0
	_player.stats["sprint"] = 1.0
	_player.stats["surface_walk"] = surface_walk
	_player.stats["flight"] = 0.0
	_player._fit_body()


func _place(at: Vector3) -> void:
	_player.position = at
	_player.velocity = Vector3.ZERO
	_player.motor = PlayerMotor.new_state()
	_player.force_update_transform()


func _step(yaw: float, move: bool, buttons: int) -> void:
	PlayerMotor.step(_player, [0, 0.0, -1.0 if move else 0.0, yaw, 0.0, buttons, []], _player.stats, _player.motor, DT,
		Callable(), _level.map_half, _level.fog_depth())


func _settle(frames: int) -> void:
	for i in frames:
		_step(0.0, false, 0)


## Drops the body into a slot; where it comes to rest off the floor, or null if it stands.
func _dropped(slot: Vector3, rng: RandomNumberGenerator) -> Variant:
	var rim := slot.y
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			rim = maxf(rim, _level.layout.terrain_at(slot.x + dx, slot.z + dz))
	for t in 4:
		var by := Vector2.ZERO if t == 0 else Vector2(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6))
		_place(Vector3(slot.x + by.x, rim + 1.0, slot.z + by.y))
		# Not to begin inside stone.
		if _player.test_move(_player.global_transform, Vector3(0.0, 0.001, 0.0), null, 0.001, true):
			continue
		var off := 0
		for i in 240:
			_step(0.0, false, 0)
			off = 0 if _player.is_on_floor() else off + 1
		if off >= 90:
			return _player.position
	return null


## Whether the body gets from `at` to floor that walks to the landing: straight runs with jumps and dashes in 16 ways,
## the same after letting go with a crouch (how the walker on walls comes off one), then long wandering.
func _leaves(at: Vector3, home: PackedByteArray, layout: LevelGenerator.Layout, rng: RandomNumberGenerator) -> bool:
	for turn in 16 * 3:
		_place(at)
		_settle(6)
		var yaw := (turn % 16) * TAU / 16.0
		for i in 240:
			var buttons := NetConst.BTN_SPRINT | NetConst.BTN_JUMP_HELD
			if i % 20 == 3:
				buttons |= NetConst.BTN_JUMP
			if turn >= 32 and i < 30:
				buttons = NetConst.BTN_CROUCH
			_step(yaw, true, buttons)
			if turn >= 16 and i % 60 == 40:
				PlayerMotor.burst(_player.motor, Basis(Vector3.UP, yaw) * Vector3.FORWARD, 30.0, 0.3)
			if i % 5 == 0 and _home(at, home, layout):
				return true
	for t in 12:
		_place(at)
		_settle(6)
		var yaw := 0.0
		for i in 1200:
			if i % 45 == 0:
				yaw = rng.randf() * TAU
			var buttons := NetConst.BTN_SPRINT | NetConst.BTN_JUMP_HELD
			if i % 22 == 3:
				buttons |= NetConst.BTN_JUMP
			_step(yaw, true, buttons)
			if i % 5 == 0 and _home(at, home, layout):
				return true
	return false


func _home(from: Vector3, home: PackedByteArray, layout: LevelGenerator.Layout) -> bool:
	var p := _player.position
	if not _player.is_on_floor() or Vector2(p.x - from.x, p.z - from.z).length() < 3.0:
		return false
	var n := layout.samples()
	var x := floori(p.x + layout.outer_half())
	var z := floori(p.z + layout.outer_half())
	return x >= 0 and z >= 0 and x < n - 1 and z < n - 1 and home[z * n + x] == 1 \
		and p.y > layout.terrain_at(p.x, p.z) - 0.5


func _check(what: String, got: Variant, want: Variant) -> void:
	if str(got) != str(want):
		_failed += 1
		printerr("[test] FAIL %s: got %s, want %s" % [what, str(got), str(want)])
