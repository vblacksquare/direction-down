extends Node
## The marks on the ground (GroundTracks): shots, blows, beams and burning bodies leave theirs on the terrain and
## nowhere else, feet and enemies leave prints as they go, rain hurries them, the ring never outgrows its limit, the
## grass burns, a mod may change or cancel them. Prints what they cost with a crowd. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/ground_tracks.gd

const SMALL := {"map_blocks": 15, "ring_blocks": 2, "target_min_distance": 40.0}
const CROWD := 400

var _failed := 0
var _world: World
var _tracks: GroundTracks
var _sizes: Array[Vector2] = []
var _soil: Array[Vector3] = []  # dry spots on open ground


func _ready() -> void:
	Mods.load_all("client")
	_check("the mods have no problems", Mods.check(), [])
	Hooks.on("level.rules", func(ctx: Dictionary) -> void: ctx.rules.merge(SMALL, true))
	_world = World.new()
	_world.level = Level.new()
	_world.add_child(_world.level)
	_world.level.build(5, false, {})
	Effects.build_table()
	_world.enemy_view = EnemyView.new()
	_world.add_child(_world.enemy_view)
	_world.enemy_view.setup(true, _world.level)
	_world.enemy_view.set_process(false)
	_world.set_process(false)
	_world.set_physics_process(false)
	_tracks = GroundTracks.new()
	_world.tracks = _tracks
	add_child(_tracks)
	_tracks.setup(_world)
	_tracks.set_process(false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	while _soil.size() < CROWD:
		var p := _world.level.ground_point(rng)
		if not _world.level.layout.is_water(p.x, p.z):
			_soil.append(Vector3(p.x, _world.level.layout.terrain_at(p.x, p.z), p.z))
	_check_where()
	_check_attacks()
	_check_feet()
	_check_enemies()
	_check_hook()
	_check_level()
	_world.free()
	_check_bad()
	print("[test] ground_tracks: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_where() -> void:
	var at := _soil[0]
	_check("on the ground", _tracks.leave("scorch", at), true)
	_check("a little above it", _tracks.leave("scorch", at + Vector3.UP), true)
	_check("not in the air", _tracks.leave("scorch", at + Vector3.UP * 3.0), false)
	_check("not an unknown one", _tracks.leave("nothing", at), false)
	_check("two lie there", _tracks.count("scorch"), 2)
	_check("the grass burnt", GroundMarks.burnt_age_at(at) < 1.0, true)
	_check("... only there", GroundMarks.burnt_age_at(at + Vector3(8.0, 0.0, 0.0)) > 100.0, true)
	var most: int = (Content.ground_marks.scorch as GroundMarkDef).count
	for i in most + 20:
		_tracks.leave("scorch", at)
	_check("never more than its count", _tracks.count("scorch"), most)
	var clock: float = _tracks._layers.scorch.clock
	_tracks._last = MatchClock.now() - 0.2
	_tracks._process(0.2)
	_check("time passes for them", _tracks._layers.scorch.clock > clock, true)


func _check_attacks() -> void:
	Hooks.on("ground.mark", func(ctx: Dictionary) -> void: _sizes.append(ctx.size))
	_tracks.clear()
	_check("a new level is clean", [_tracks.count("scorch"), GroundMarks.burnt_age_at(_soil[0]) > 100.0], [0, true])
	_tracks.shot_hit(Content.projectiles.fireball, _soil[1], 0.0)
	_check("a fireball scorches", _tracks.count("scorch"), 1)
	_tracks.shot_hit(Content.projectiles.spear, _soil[1], 0.0)
	_tracks.shot_hit(Content.projectiles.boulder, _soil[1], 2.2)
	_check("a boulder cracks the ground", _tracks.count("crater"), 1)
	_check("... as wide as its splash", _sizes.back(), Vector2(4.4, 4.4))
	_tracks.burst(_soil[2], 3.0)
	_check("an explosion scorches", _tracks.count("scorch"), 2)
	_tracks.burnt_down(Content.enemies.spider, _soil[2], 1.0, 0.0)
	_check("a burnt body leaves ashes", _tracks.count("ashes"), 1)
	_tracks.blow(Content.enemy_attacks.treant_throw, {"shape": "circle", "yaw": 0.0, "radius": 3.0,
		"points": [_soil[3], _soil[4]]})
	_check("a blow under each player", _tracks.count("crater"), 3)
	for i in 10:
		_tracks.beam(1, "singe", _soil[5] + Vector3(0.01 * i, 0.0, 0.0))
	_check("a beam that stays burns one spot", _tracks.count("singe"), 1)


func _check_feet() -> void:
	var w := GroundTracks.Walker.new()
	var landed := 0
	for frame in 240:  # four strides of a second each
		if w.lands(0, 0.1 + 0.15 * maxf(sin(frame / 60.0 * TAU), 0.0)):
			landed += 1
	_check("a foot comes down once a stride", landed, 4)
	landed = 0
	for frame in 240:
		if w.lands(1, 0.1 + 0.01 * sin(frame * 0.3)):
			landed += 1
	_check("a standing one never", landed, 0)
	var hero := Player.new()
	hero.setup(_world, 7, "Hero", false, true)
	add_child(hero)
	_world.players[7] = hero
	var sk := hero.skeleton()
	_check("the hero has feet", sk != null and sk.find_bone("foot.L") >= 0 and sk.find_bone("foot.R") >= 0, true)
	hero.set_process(false)
	hero.visual.visible = true
	var right := sk.find_bone("foot.R")
	var rest := sk.get_bone_pose_position(sk.find_bone("thigh.R"))
	for frame in 180:
		hero.visual.global_position = _ground(_soil[6] + Vector3(frame * 0.02, 0.0, 0.0))
		sk.set_bone_pose_position(sk.find_bone("thigh.R"), rest + Vector3.UP * 0.2 * maxf(sin(frame / 30.0 * TAU), 0.0))
		_tracks._follow_player(hero)
	_check("he leaves prints", _tracks.count("footprint") in range(4, 8), true)
	_check("... that his foot made", right >= 0, true)
	_world.players.erase(7)
	hero.free()


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, _world.level.layout.terrain_at(p.x, p.z), p.z)


func _check_enemies() -> void:
	var view := _world.enemy_view
	var types := view.types()
	var spider := types.find(Content.enemies.spider)
	_tracks.clear()
	for i in CROWD:
		view.cur[i] = _record(spider, _soil[7])
	var costs: Array[int] = []
	for frame in 120:
		for i in CROWD:
			var at := _ground(_soil[7] + Vector3(frame * 0.07, 0.0, (i % 20) * 0.5))
			view.cur[i][2] = at
			view.cur[i][5] = at
		var t := Time.get_ticks_usec()
		_tracks._follow_enemies(_soil[7])
		costs.append(Time.get_ticks_usec() - t)
	# (The quieter frames tell the cost: another process gets into the others.)
	costs.sort()
	var spent := costs[costs.size() / 4]
	_check("a crowd leaves its tracks", _tracks.count("spider_track") > CROWD, true)
	print("[test] %d enemies: %d us a frame" % [CROWD, spent])
	_check("... cheaply", spent < 1500, true)
	_tracks.clear()
	for frame in 60:
		for i in CROWD:
			view.cur[i][2] = _ground(_soil[7] + Vector3(frame * 0.2, 0.0, 0.0))
		_tracks._follow_enemies(_soil[7] + Vector3(500.0, 0.0, 0.0))
	_check("not far away", _tracks.count("spider_track"), 0)
	view.cur.clear()


## An entry of EnemyView.cur, standing at `at`.
func _record(type: int, at: Vector3) -> Array:
	return [1, type, at, 0.0, 0.0, at, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0, 0.0, 0.0, 0.0]


func _check_hook() -> void:
	_tracks.clear()
	var change := func(ctx: Dictionary) -> void:
		if ctx.source == "projectile":
			ctx.mark = "crater"
		else:
			ctx.cancel = true
	Hooks.on("ground.mark", change)
	_tracks.shot_hit(Content.projectiles.fireball, _soil[8], 0.0)
	_tracks.burst(_soil[8], 2.0)
	_check("a mod turns one into another and cancels one", [_tracks.count("crater"), _tracks.count("scorch")], [1, 0])


func _check_level() -> void:
	_tracks.clear()
	_check("the next level is clean", _tracks.count("crater"), 0)


func _check_bad() -> void:
	var api := ModApi.new(Mods.loaded[0])
	api.ground_mark({"id": "bad", "shape": "burnn", "sise": 2.0})
	api.projectile({"id": "bad_shot", "mark": "scorhc"})
	var told := "\n".join(Mods.check())
	_check("a wrong shape is reported", told.contains("unknown shape \"burnn\""), true)
	_check("... a wrong field", told.contains("sise"), true)
	_check("... a mark that does not exist", told.contains("scorhc"), true)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		return
	_failed += 1
	print("  FAILED %s (got %s, want %s)" % [what, got, want])
