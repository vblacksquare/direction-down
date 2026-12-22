extends Node
## The sliding kneepads (invulnerable and longer slides) on a real server-side World: stacking, the
## invulnerability window, slide spam, the owning client's prediction under lag, and the texts and icon of
## every one of the base game's ten items. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/kneepads.gd

const DT := NetConst.PHYS_DT
## A flat floor high above the level: its top, metres.
const FLOOR := 100.0
## One-way lag of the prediction check, frames (100 ms).
const LAG := 6
const TEN := ["leg_servos", "jump_implant", "armor_plate", "nanobots", "targeting_module", "dash_accelerator",
	"sliding_kneepads", "incendiary_rounds", "blood_circuit", "chain_discharger"]

var _world: World
var _frames := 0
var _failed := 0
var _peers := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Nothing moves on its own: no director, no enemy AI, no snapshots.
	_world.set_physics_process(false)
	var floor_body := StaticBody3D.new()
	floor_body.position = Vector3(0.0, FLOOR - 0.5, 0.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160.0, 1.0, 160.0)
	shape.shape = box
	floor_body.add_child(shape)
	add_child(floor_body)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_stacking()
	_check_window()
	_check_spam()
	_check_lagged_prediction()
	_check_ward()
	_check_ten_items()
	_check_enemy_arcs()
	print("[test] kneepads: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_stacking() -> void:
	var one := StatBlock.compute({}, {"sliding_kneepads": 1})
	var three := StatBlock.compute({}, {"sliding_kneepads": 3})
	_check("one copy: invulnerable, slows down 30% longer",
		[one.slide_invulnerable > 0.0, one.slide_duration_pct], [true, 30.0])
	_check("three copies: the same per copy", [three.slide_invulnerable > 0.0, three.slide_duration_pct], [true, 90.0])

	# Frames a slide from a standstill loses speed for, by copies held.
	var slowing: Array = []
	for copies in 4:
		var p := _player({"sliding_kneepads": copies} if copies > 0 else {})
		_land(p)
		var n := 0
		while _sliding(p) and n < 2000:
			n += 1 if float(p.motor["slide_push"]) <= 0.0 else 0
			_tick(p, NetConst.BTN_CROUCH)
		slowing.append(n)
	print("         frames slowing down with 0 to 3 copies: ", slowing)
	for copies in range(1, 4):
		_check("%d copies slide longer, linearly" % copies, slowing[copies],
			slowing[0] * (1.0 + 0.3 * copies), 2.0)


func _check_window() -> void:
	var plain := _player({})
	_land(plain)
	_steps(plain, 20, NetConst.BTN_CROUCH)
	_check("without the item a slide does not protect", [_sliding(plain), _hurts(plain)], [true, true])
	_check("... and the next one waits the usual rest", plain.motor["slide_rest"], PlayerMotor.SLIDE_REST, 0.001)

	var p := _player({"sliding_kneepads": 1})
	_check("before the slide the hero can be hurt", _hurts(p), true)
	_land(p)
	_check("invulnerable from the slide's first step", [_sliding(p), _hurts(p)], [true, false])
	var me := {"kind": "player", "id": p.peer_id}
	_check("... status effects do not take either", Effects.apply(_world, {"kind": "none", "id": 0}, me, "burn"), false)
	var held := true
	var n := 0
	while _sliding(p) and n < 2000:
		held = held and not _hurts(p)
		n += 1
		_tick(p, NetConst.BTN_CROUCH)
	_check("... all the way through it", held, true)
	_check("and no longer: the slide's last step has passed", _hurts(p), true)

	_steps(p, 200, 0)
	_land(p)
	_steps(p, 5, NetConst.BTN_CROUCH)
	_tick(p, 0)
	_check("letting go of crouch ends it at once", [_sliding(p), _hurts(p)], [false, true])
	_steps(p, 200, 0)
	_land(p)
	_tick(p, NetConst.BTN_CROUCH | NetConst.BTN_JUMP)
	_tick(p, NetConst.BTN_CROUCH)
	_check("so does a jump out of it", [_sliding(p), _hurts(p)], [false, true])


## Sliding, hopping up and sliding again for two minutes: however many copies are held, each slide is followed
## by at least as long without one, so the protected share of the time stays under a half.
func _check_spam() -> void:
	for copies: int in [1, 3, 20]:
		var p := _player({"sliding_kneepads": copies})
		# [first frame, frame after the last] of every slide.
		var slides: Array = []
		var protected := 0
		var was := false
		for i in 7200:
			var buttons := NetConst.BTN_CROUCH
			if bool(p.motor["grounded"]) and not _sliding(p):
				buttons |= NetConst.BTN_JUMP
			_tick(p, buttons, Vector2(0.0, -1.0), i * 0.02)
			if _sliding(p) and not was:
				slides.append([i, i])
			if _sliding(p):
				slides[-1][1] = i + 1
			protected += 0 if _hurts(p) else 1
			was = _sliding(p)
		var rested := true
		var covered := 0
		for k in slides.size() - 1:
			var length: int = slides[k][1] - slides[k][0]
			rested = rested and slides[k + 1][0] - slides[k][1] >= length
			covered += length
		# Up to the start of the last slide, so that every slide counted has its rest after it.
		var share: float = float(covered) / float(slides[-1][0])
		print("         %d copies: %d slides, protected %.0f%% of the time" % [copies, slides.size(), share * 100.0])
		_check("%d copies: every slide is followed by at least as long without one" % copies, rested, true)
		_check("... so spam never protects more than half of the time", share <= 0.5, true)
		_check("... and it keeps sliding", slides.size() > 3 and protected > 0, true)


## The server gets each frame LAG frames after the client predicted it and its answer takes as long back.
func _check_lagged_prediction() -> void:
	var server := _player({"sliding_kneepads": 3})
	var client := _player({"sliding_kneepads": 3})
	var frames: Array = []
	for i in 900:
		var buttons := NetConst.BTN_SPRINT
		# Crouch held long enough for slides to run out, let go now and then; hops at odd times.
		if (i / 200) % 4 != 3:
			buttons |= NetConst.BTN_CROUCH
		if i % 130 == 0:
			buttons |= NetConst.BTN_JUMP
		frames.append([server.last_received_seq + i + 1, 0.0, -1.0, wrapf(i * 0.02, -PI, PI), 0.0, buttons, [], 0])
	var snapshots: Array = []
	var client_protected := {}
	var server_protected := {}
	for t in frames.size() + LAG * 2:
		if t < frames.size():
			client.history.append(frames[t])
			client._predict(frames[t], DT)
			client_protected[frames[t][0]] = float(client.motor["invuln_time"]) > 0.0
		if t >= LAG and t - LAG < frames.size():
			server.receive_input([frames[t - LAG]])
			server.server_tick(DT)
			server_protected[server.last_processed_seq] = _world.ref_invulnerable({"kind": "player", "id": server.peer_id})
			snapshots.append([t + LAG, server.snapshot()])
		while not snapshots.is_empty() and snapshots[0][0] <= t:
			client._reconcile(snapshots.pop_front()[1])
	var protected := server_protected.values().count(true)
	_check("under lag the server protected the hero at times", protected > 100 and protected < 800, true)
	_check("... in exactly the frames the client predicted", client_protected, server_protected)
	_check("... and never had to move the client", client.corrections, 0)
	_check("... both end in the same place", client.position.distance_to(server.position), 0.0, 0.0001)
	_check("... in the same movement state", PlayerMotor.pack_state(client.motor), PlayerMotor.pack_state(server.motor))


func _check_ward() -> void:
	var ward := SlideWard.new()
	add_child(ward)
	_check("the shell is away", ward.visible, false)
	var look := ward.material_override as ShaderMaterial
	_check("its shader compiles", look.shader.get_shader_uniform_list().size(), 2)
	ward.advance(1.0, true)
	_check("... closes over a protected hero", [ward.visible, ward.strength], [true, 1.0])
	ward.advance(1.0, false)
	_check("... and clears", ward.visible, false)


func _check_ten_items() -> void:
	for id: String in TEN:
		var def: ItemDef = Content.items.get(id)
		if def == null:
			_check("item " + id + " is registered", false, true)
			continue
		var missing: Array = []
		for key: String in [def.name_key, def.short_key, def.lore_key]:
			if Describe.t(key) == key:
				missing.append(key)
		if HudStyle.icon(def.mod_id, def.id) == null:
			missing.append("icon")
		if def.stats.is_empty() and Describe.t(def.desc_key) == def.desc_key:
			missing.append(def.desc_key)
		_check("%s has its name, short phrase, lore and icon" % id, missing, [])
		_check("... picking it up shows the short phrase", Describe.short(def, 2), Describe.t(def.short_key))
		var text := Describe.item(def, 3)
		var wrong: Array = []
		for stat_id: String in def.stats:
			var stat: StatDef = Content.stats[stat_id]
			if stat.flag:
				continue
			for amount: float in [def.stats[stat_id] * 3.0, float(def.stats[stat_id])]:
				if Describe.amount(amount, stat.unit, true) not in text:
					wrong.append([stat_id, amount])
		for name: String in def.values:
			if Describe.value_text(def, name, 3) not in text:
				wrong.append(name)
		if "{" in text:
			wrong.append("unfilled {}")
		_check("... its description gives the numbers per copy and in total", wrong, [])

	var charges: ItemDef = Content.items["dash_accelerator"]
	for copies: int in [1, 3]:
		var state := {}
		Abilities.sync(state, {"skill_dash": 1, "dash_accelerator": copies})
		_check("%d accelerators give the charges their text promises" % copies, state["dash"][2],
			1 + int(charges.value("charges", copies)))


## An enemy with the chain discharger strikes the players nearest to the one it hit, however they joined.
func _check_enemy_arcs() -> void:
	for p: Player in _world.players.values():
		p.alive = false
	# Joined in this order, at these distances from the one who is hit.
	var at := {}
	for x: float in [0.0, 8.0, 6.0, 2.0, 4.0]:
		var p := _player({})
		p.position.x = x
		at[x] = p
	var enemy := {"kind": "enemy", "id": _world.enemies.spawn("spider", Vector3(0.0, FLOOR, 1.0),
		{"chain_discharger": 1}, 1.0)}
	var def: ItemDef = Content.items["chain_discharger"]
	var always: Array = def.values["chance"]
	def.values["chance"] = [100.0, 0.0, "%"]
	Combat.deal(_world, enemy, {"kind": "player", "id": at[0.0].peer_id}, 1.0, "pure")
	def.values["chance"] = always
	var struck: Array = []
	for x: float in at:
		if x > 0.0 and at[x].hp < at[x].stats["max_health"]:
			struck.append(x)
	struck.sort()
	_check("an enemy's lightning takes the three nearest other players", struck, [2.0, 4.0, 6.0])


# --- Helpers -------------------------------------------------------------------

## A player with the movement skills and `items`, standing on the flat floor.
func _player(items: Dictionary) -> Player:
	_peers += 1
	var p := _world._create_player(_peers, "T%d" % _peers, false, Vector3(0.0, FLOOR, 0.0))
	p.items = Content.innate_items()
	p.items.merge(items)
	p.recompute_stats()
	_steps(p, 5, 0)
	return p


## One frame, run at once as the server does.
func _tick(p: Player, buttons: int, move: Vector2 = Vector2.ZERO, yaw: float = 0.0) -> void:
	p.receive_input([[p.last_received_seq + 1, move.x, move.y, wrapf(yaw, -PI, PI), 0.0, buttons, [], 0]])
	p.server_tick(DT)


func _steps(p: Player, n: int, buttons: int) -> void:
	for i in n:
		_tick(p, buttons)


## Jumps in place with crouch held, up to the step that lands.
func _land(p: Player) -> void:
	_tick(p, NetConst.BTN_CROUCH | NetConst.BTN_JUMP)
	var air := 0
	while not p.motor["grounded"] and air < 300:
		_tick(p, NetConst.BTN_CROUCH)
		air += 1


func _sliding(p: Player) -> bool:
	return p.motor["slide_vel"] != Vector3.ZERO


## Whether a hit gets through, the way any damage is dealt. Health is put back.
func _hurts(p: Player) -> bool:
	p.hp = p.stats["max_health"]
	var hit := Combat.deal(_world, {"kind": "none", "id": 0}, {"kind": "player", "id": p.peer_id}, 1.0, "pure", 0.0)
	p.hp = p.stats["max_health"]
	return not hit.is_empty()


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
