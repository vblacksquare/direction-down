extends Node
## Nobody gets out of the Hollow by the two holes to the sky: a body that runs up walls (Hex) and one that flies (Ruda)
## are steered at them from under each, eight ways, by the game's own motor, and stay under the lid, over the ground
## and on the cave's side of its vault. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/hollow_climb.gd

const Plan := preload("res://mods/core/hollow_plan.gd")
const Chimney := preload("res://mods/core/hollow_chimney.gd")

const DT := NetConst.PHYS_DT
const SEEDS := [20, 40]
const SECONDS := 30.0
const WAYS := 8
## Metres under the ground or over the vault of its own spot that a body may be: on a wall as steep as these the rock a
## body hangs beside stands that far over its feet.
const SLACK := 3.0

var _worlds: Array[World] = []
var _frames := 0
var _peers := 1
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")


func _physics_process(_delta: float) -> void:
	_frames += 1
	# A world at a time, each given a few frames for its collision to be there.
	var turn := (_frames - 1) / 6
	if turn >= SEEDS.size():
		print("[test] hollow_climb: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
		get_tree().quit(1 if _failed > 0 else 0)
		return
	match (_frames - 1) % 6:
		0:
			_open(SEEDS[turn])
		4:
			_climb(SEEDS[turn])
		5:
			_worlds.pop_back().queue_free()


func _open(run_seed: int) -> void:
	Hooks.on("level.choose", func(ctx: Dictionary) -> void:
		ctx.planet = "hollow"
		ctx.seed = run_seed)
	var world := World.new()
	add_child(world)
	world.setup_server(run_seed)
	world.set_physics_process(false)
	world.set_process(false)
	world.invulnerable = true
	world.ready_peers[1] = true
	_worlds.append(world)


func _climb(run_seed: int) -> void:
	var world := _worlds[-1]
	var plan := Plan.draw(run_seed)
	for who: String in ["hex", "ruda"]:
		for hole: Array in [["mouth", Plan.MOUTH_OPEN], ["deep", Plan.BREACH_OPEN]]:
			var hall: Plan.Hall = plan.halls[hole[0]]
			var highest := -INF
			var out := ""
			for way in WAYS:
				var at := _run(world, who, hall.at, way)
				highest = maxf(highest, float(at[0]) - hall.floor_y)
				if out == "":
					out = at[1]
			var label := "seed %d, %s under the %s" % [run_seed, who, hole[0]]
			_check(label + ": stays in the cave", out == "", out)
			_check(label + ": stays under the lid", highest < Chimney.LID, "%.1f m over the floor" % highest)
			if who == "hex":
				_check(label + ": and did climb", highest > 12.0, "%.1f m over the floor" % highest)


## One body from the floor under a hole, going one way for SECONDS: [the highest it got, what went wrong or ""].
func _run(world: World, who: String, from: Vector2, way: int) -> Array:
	var level := world.level
	_peers += 1
	var p := world._create_player(_peers, "T%d" % _peers, false, Vector3.ZERO)
	world.set_character(p, who)
	p.recompute_stats()
	p.position = Vector3(from.x, level.height_at(from.x, from.y) + 0.2, from.y)
	p.velocity = Vector3.ZERO
	p.yaw = TAU * way / WAYS
	var highest := -INF
	var wrong := ""
	for i in roundi(SECONDS / DT):
		var t := i * DT
		var buttons := 0
		if who == "ruda":
			buttons = NetConst.BTN_JUMP_HELD | (NetConst.BTN_JUMP if i == 0 else 0)
		elif way % 2 == 1 and i % 90 == 0:
			buttons = NetConst.BTN_JUMP | NetConst.BTN_JUMP_HELD
		# Ruda rises first and only then goes at the rock.
		var ahead := 1.0 if who == "hex" or t > 8.0 else 0.0
		p.last_received_seq += 1
		p.input_queue.append([p.last_received_seq, 0.0, -ahead, p.yaw, p.pitch, buttons, [], 0])
		p.server_tick(DT)
		world.run_time += DT
		world.tick += 1
		highest = maxf(highest, p.position.y)
		var vault := level.layout.vault_at(p.position.x, p.position.z)
		# The land itself: what stands on it is in the height map too.
		var ground := level.layout.terrain_at(p.position.x, p.position.z)
		if p.position.y < level.layout.lowest - 30.0:
			wrong = "fell out of the world, way %d after %.1f s" % [way, t]
			break
		if wrong == "" and ((not is_inf(vault) and p.position.y > vault + SLACK) or p.position.y < ground - SLACK):
			wrong = "in the rock, way %d after %.1f s at %s" % [way, t, p.position]
	world.players.erase(p.peer_id)
	p.queue_free()
	return [highest, wrong]


func _check(what: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("[test] ok: %s" % what)
		return
	_failed += 1
	print("[test] FAILED: %s (%s)" % [what, detail])
