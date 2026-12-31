extends Node
## The Holder, the boss of the Threshold (mods/core/threshold_holder.gd, docs/bosses/threshold_holder.md), on a real
## server-side World: one phase with every ability from its first health to its last; each blow is shown first, hits who
## stays and can be got out of; the darkness draws and falls in; the pull is stopped by the lee of a stone and ended by
## damage; nothing lingers past its death; a client shows the blows; and the link it leaves behind stuns.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/threshold_holder.gd

const Holder := preload("res://mods/core/threshold_holder.gd")

const DT := NetConst.PHYS_DT
const ID := "threshold_holder"
const ABILITIES := ["holder_sweep", "holder_palm", "holder_lash", "holder_stones", "holder_press", "holder_haul",
	"holder_letgo"]

var _world: World
var _a: Player
var _b: Player
var _at := Vector3.ZERO
var _slot := -1
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_a = _player(1)
	_b = _player(2)
	_at = _open_place()
	_check("the mods have no problems", Mods.check(), [] as Array[String])
	_check_registry()
	_slot = _spawn()
	_check_one_phase()
	_check_walking()
	_check_blows()
	_check_lash()
	_check_stones()
	_check_darkness()
	_check_haul()
	_check_let_go()
	_check_choice()
	_check_death()
	await _check_client()
	_check_drop()
	print("[test] threshold_holder: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	var def: EnemyDef = Content.enemies.get(ID)
	_check("it is a boss with a model, a name, lore and a line", [not def.boss.is_empty(),
		ResourceLoader.exists(def.model), _said("ENEMY_THRESHOLD_HOLDER"), _said("ENEMY_THRESHOLD_HOLDER_LORE"),
		_said(def.boss.line_key)], [true, true, true, true, true])
	_check("its own model", def.model.get_file(), "threshold_holder.glb")
	var items := ["holder_hands", "holder_dark_hand", "holder_unbinding", "holder_link"]
	_check("its items have texts", items.filter(func(id: String) -> bool: return not (
		_said("ITEM_%s_NAME" % id.to_upper()) and _said("ITEM_%s_LORE" % id.to_upper())
		and _said("ITEM_%s_DESC" % id.to_upper()))), [])
	_check("its captions and its effect have texts", ["CAPTION_HOLDER_CALL", "CAPTION_HOLDER_ROAR",
		"CAPTION_HOLDER_CHAIN", "CAPTION_HOLDER_STONE", "CAPTION_HOLDER_DARK", "EFFECT_HOLDER_UNBOUND_NAME",
		"EFFECT_HOLDER_UNBOUND_DESC"].filter(func(k: String) -> bool: return not _said(k)), [])
	var rules: Dictionary = def.boss.evacuation
	_check("it ends the chapter's way: an evacuation to the landing", [def.boss.finale, rules.at, rules.leaves,
		rules.time, rules.charge, rules.end, rules.hold_radius], ["evacuation", "landing", true, 75.0, 5.0,
		"swallowed", 6.0])
	_check("it is the boss of the Threshold and no other", [def.boss.planets, BossFight.bosses("threshold")],
		[["threshold"], [ID]])
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(def.model.get_basename() + ".anim.json"))
	if data == null:
		_check("the model is animated", false, true)
		return
	var clips := ["idle", "idle@3", "walk", "walk@3", "arrival", "roar", "death", "attack", "wait", "wake"]
	var missing: Array = []
	for attack: String in Content.enemy_attacks:
		var a: EnemyAttackDef = Content.enemy_attacks[attack]
		if not attack.begins_with("holder_") or a.anim == "":
			continue
		clips.append(a.anim)
		if a.shape == "volley":
			clips.append_array([a.anim + "_loop", a.anim + "_end"])
		elif not (data.sockets as Dictionary).has(a.anim):
			missing.append("socket " + a.anim)
	missing.append_array(clips.filter(func(c: String) -> bool: return not (data.clips as Dictionary).has(c)))
	_check("every clip and socket is in the model", missing, [])
	if (data.clips as Dictionary).has("stones_loop"):
		var loop: Dictionary = data.clips.stones_loop
		_check("its stones are thrown as long as the loop of the clip", is_equal_approx(float(loop.frames) / loop.fps,
			(Content.enemy_attacks["holder_stones"] as EnemyAttackDef).duration), true)


func _said(key: String) -> bool:
	return tr(key) != key


func _check_one_phase() -> void:
	var boss: Dictionary = (Content.enemies[ID] as EnemyDef).boss
	_check("one phase, unnamed, no looks by health", [(boss.phases as Array).size(), boss.phases[0].below,
		boss.phases[0].has("name_key"), (Content.enemies[ID] as EnemyDef).bearings.size()], [1, 1.0, false, 0])
	var want := ABILITIES.duplicate()
	want.sort()
	for share: float in [1.0, 0.5, 0.02]:
		_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot] * share
		var got := _world.enemy_attacks.attacks_of(_slot)
		got.sort()
		_check("every ability is there at %d%% health" % roundi(share * 100.0), got, want)
	_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot]
	var over: Array = []
	var quick: Array = []
	for id: String in Content.enemy_attacks:
		if not id.begins_with("holder_"):
			continue
		var a: EnemyAttackDef = Content.enemy_attacks[id]
		# What is cast in nobody's name has the boss's 30% written into it.
		var nobodys := id in ["holder_well", "holder_block"]
		if a.damage > (32.0 * 1.3 if nobodys else 32.0):
			over.append(id)
		if a.windup <= 1.1 and a.damage > 25.0:
			quick.append(id)
	_check("no blow of its is written over 32 before the boss's 30%", [over, quick], [[], []])


## Each blow on the ground: shown before it hurts, hits who stays in it, misses who got out of it.
## It walks as it strikes with a `moves` attack, and the chain never lets it far from its point.
func _check_walking() -> void:
	_fresh()
	_world.enemies.memories[_slot]["holder_home"] = _at
	_place(_a, Vector3(40.0, 0.0, 0.0))
	_place(_b, Vector3(40.0, 0.0, 3.0))
	_cast("holder_sweep")
	for k in 40:
		_tick()
		_world.enemies.step(DT)
	_check("it walks as it reaps", _world.enemies.pos[_slot].distance_to(_at) > 0.2, true)
	for k in roundi(16.0 / DT):
		_fresh_hp()
		_tick()
		_world.enemies.step(DT)
	var gone := Vector2(_world.enemies.pos[_slot].x - _at.x, _world.enemies.pos[_slot].z - _at.z).length()
	# 14 m of chain (the design's figure), and a step over it before it turns back.
	_check("... and the chain holds it by its point", [gone > 6.0, gone < 15.5], [true, true])
	_fresh()


func _check_blows() -> void:
	# [attack, where one stands in it, where one gets to, out of it]
	for row: Array in [["holder_arrival", Vector3(6.0, 0.0, 0.0), Vector3(22.0, 0.0, 0.0)],
			["holder_sweep", Vector3(0.0, 0.0, -9.0), Vector3(0.0, 0.0, 9.0)],
			["holder_sweep", Vector3(0.0, 0.0, -9.0), Vector3(0.0, 2.6, -9.0)],
			["holder_palm", Vector3(0.0, 0.0, -10.0), Vector3(10.0, 0.0, -10.0)],
			["holder_haulback", Vector3(0.0, 0.0, -14.0), Vector3(0.0, 2.6, -14.0)],
			["holder_block", Vector3(0.0, 0.0, -10.0), Vector3(8.0, 0.0, -10.0)]]:
		_fresh()
		_place(_a, row[1])
		_place(_b, row[1])
		if row[0] == "holder_block":
			Holder._made.set("_tell", {"at": _a.position})
		_check("%s begins" % row[0], _cast(row[0]), true)
		_tick()
		_place(_b, row[2])
		_until_struck()
		_check("... shown before it hurts anybody", [_hurt(_a), _hurt(_b)], [false, false])
		# (A jump is held up while the ring runs under it.)
		for k in roundi(2.5 / DT):
			_hold_up(_b, row[2])
			_tick()
		_check("... it hits who stays, not who got out (%s)" % row[2], [_hurt(_a), _hurt(_b)], [true, false])


func _check_lash() -> void:
	for row: Array in [["beside the lane", Vector3(9.0, 0.0, -20.0)], ["above the wave", Vector3(0.0, 2.6, -20.0)]]:
		_fresh()
		_place(_a, Vector3(0.0, 0.0, -20.0))
		_place(_b, Vector3(0.0, 0.0, -20.0))
		_check("holder_lash begins", _cast("holder_lash"), true)
		_tick()
		_place(_b, row[1])
		_until_struck()
		_tick()
		_check("... not the whole lane at once", [_hurt(_a), _hurt(_b)], [false, false])
		for k in roundi(2.0 / DT):
			_hold_up(_b, row[1])
			_tick()
		_check("... the wave reaches who stays, not who is %s" % row[0], [_hurt(_a), _hurt(_b)], [true, false])


func _check_stones() -> void:
	_fresh()
	_place(_a, Vector3(20.0, 12.0, 0.0))
	_place(_b, Vector3(-26.0, 0.0, 6.0))
	_check("holder_stones begins", _cast("holder_stones"), true)
	_until_struck()
	_check("... shown before it hurts anybody", [_hurt(_a), _hurt(_b)], [false, false])
	for k in roundi(4.5 / DT):
		_hold_up(_a, Vector3(20.0, 12.0, 0.0))
		_tick()
	_check("... they reach who hangs 12 m up, and who is far off", [_hurt(_a), _hurt(_b)], [true, true])
	_fresh()
	_place(_a, Vector3(30.0, 0.0, 0.0))
	_place(_b, Vector3(-30.0, 0.0, 0.0))
	_cast("holder_stones")
	var seen := 0
	var steps := 0
	for k in roundi(6.0 / DT):
		_tick()
		if _world.projectiles.count > seen:
			steps += 1
			_place(_a, Vector3(30.0, 0.0, 6.0 * steps))
			_place(_b, Vector3(-30.0, 0.0, -6.0 * steps))
		seen = _world.projectiles.count
	_check("... a side step after each one is enough", [steps >= 4, _hurt(_a), _hurt(_b)], [true, false, false])


func _check_darkness() -> void:
	_fresh()
	_place(_a, Vector3(0.0, 0.0, -18.0))
	_place(_b, Vector3(0.0, 0.0, -18.0))
	var mark := _a.position
	_check("holder_press begins", _cast("holder_press"), true)
	_until_struck()
	_run(0.1)
	var stood := Holder.wells(_world)
	_check("... it leaves a point of darkness where the hero stood",
		[stood.size(), stood.size() == 1 and stood[0].points[0].distance_to(mark) < 2.0], [1, true])
	var feet := mark + Vector3(8.0, 0.0, 0.0)
	var drawn := _world.current_at(feet)
	_check("... which draws towards itself, gently enough to walk out",
		[drawn.x < -1.0, drawn.length() < 4.0, _world.current_at(mark + Vector3(20.0, 0.0, 0.0))],
		[true, true, Vector3.ZERO])
	var toward := Holder.bent([mark], mark + Vector3(6.0, 1.5, 0.0), Vector3(0.0, 0.0, 30.0), 0.2)
	_check("... and bends what is shot past it, no faster", [toward.x < -1.0, is_equal_approx(toward.length(), 30.0)],
		[true, true])
	_place(_b, Vector3(14.0, 0.0, -18.0))
	_run(Holder.WELL_SECONDS + 0.3)
	_check("... it falls in on who stayed, not on who walked out", [_hurt(_a), _hurt(_b)], [true, false])
	_check("... and is gone", [Holder.wells(_world).size(), _world.current_at(feet)], [0, Vector3.ZERO])


func _check_haul() -> void:
	_fresh()
	_place(_a, Vector3(10.0, 0.0, 10.0))
	_place(_b, Vector3(-10.0, 0.0, 10.0))
	_check("holder_haul begins", _cast("holder_haul"), true)
	_until_struck()
	_place(_b, Vector3(-10.0, 2.0, 10.0))
	_b.velocity = Vector3.ZERO
	_tick()
	_tick()
	_check("... who stands on the deck is flung north, who has jumped is not",
		[_a.velocity.z < -8.0, _b.velocity.z < -1.0, _hurt(_a)], [true, false, false])


func _check_let_go() -> void:
	_fresh()
	_let_go()
	_check("... the stumps stand", Holder.stumps(_world).size() >= 4, true)
	var stumps := Holder.stumps(_world)
	var south: Dictionary = stumps.filter(func(s: Dictionary) -> bool: return s.center.z > _at.z + 20.0)[0]
	var lee := Vector3(south.center.x, _world.level.height_at(south.center.x, south.center.z + 3.0),
		south.center.z + 3.0)
	var open := lee + Vector3(5.5, 0.0, 0.0)
	_check("... it draws north who stands in the open, not who is in the lee of a stone",
		[_world.current_at(open).z < -1.0, absf(_world.current_at(open).x) < 0.2, _world.current_at(lee)],
		[true, true, Vector3.ZERO])
	var first := _world.current_at(open).length()
	_check("... and draws the flying harder", _world.current_at(open + Vector3(0.0, 8.0, 0.0)).length() > first * 1.3,
		true)
	for k in roundi(7.0 / DT):
		_fresh_hp()
		_tick()
	_check("... harder and harder", [first < 2.5, _world.current_at(open).length() > 4.0], [true, true])
	for k in roundi(2.5 / DT):
		_fresh_hp()
		_tick()
	_check("... and at the end it hauls the chain back itself", [_casting("holder_haulback"),
		_world.current_at(open)], [true, Vector3.ZERO])
	_fresh()
	_let_go()
	# About 4% of its health is meant (the design's figure, said here on its own).
	_world.enemies.hp[_slot] -= _world.enemies.max_hp[_slot] * 0.03
	_run(0.2)
	_check("... a little damage does not stop it", _casting("holder_pull_1"), true)
	_world.enemies.hp[_slot] -= _world.enemies.max_hp[_slot] * 0.02
	_run(0.2)
	_check("... enough of it makes it catch the chain: the pull is over", [_casting("holder_catch"),
		_casting("holder_pull_1"), _casting("holder_block"), _world.current_at(open), _casting("holder_haulback")],
		[true, false, false, Vector3.ZERO, false])
	_fresh()
	_let_go()
	var blocks := 0
	var seen := 0
	for k in roundi(8.0 / DT):
		_fresh_hp()
		_tick()
		var now := _world.enemy_attacks.casts.filter(
			func(c: Dictionary) -> bool: return c.def.id == "holder_block").size()
		if now > seen:
			blocks += 1
		seen = now
	_check("... blocks fly by while it lasts", blocks, Holder.BLOCKS.size())


func _check_choice() -> void:
	_fresh()
	var memory := _world.enemies.memories[_slot]
	memory.erase("holder_pull")
	memory.holder_since = _world.run_time
	_check("it does not let go at once", _chosen(["holder_letgo", "holder_sweep"]).has("holder_letgo"), false)
	memory.holder_since = _world.run_time - 60.0
	var scores := _chosen(["holder_letgo", "holder_sweep"])
	_check("... later it does as soon as it may", scores.get("holder_letgo", 0.0) > scores.holder_sweep + 4.0, true)
	for i in Holder.MOST_WELLS:
		_world.enemy_attacks.cast(Content.enemy_attacks["holder_well"], -1, _at + Vector3(20.0 * i, 0.0, -20.0))
	_check("no third point of darkness", _chosen(["holder_press", "holder_sweep"]).has("holder_press"), false)
	_fresh()
	memory.holder_pull = {"gone": 0.0, "hp": _world.enemies.hp[_slot], "step": 0, "blocks": 0}
	var busy := _chosen(ABILITIES)
	var left := busy.keys()
	left.sort()
	_check("with the chain gone it only does what a free hand does", left,
		["holder_palm", "holder_stones", "holder_sweep"])
	memory.erase("holder_pull")


func _chosen(ids: Array) -> Dictionary:
	var scores := {}
	for id: String in ids:
		scores[id] = 1.0
	Hooks.emit("boss.choose", {"world": _world, "enemy": _slot, "def_id": ID, "last": "", "scores": scores,
		"targets": {}})
	return scores


func _check_death() -> void:
	_fresh()
	_let_go()
	_cast("holder_press")
	_world.enemy_attacks.cast(Content.enemy_attacks["holder_well"], -1, _at + Vector3(0.0, 0.0, -20.0))
	_run(0.3)
	var alive_pull := _casting("holder_pull_1") and _casting("holder_well")
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": _slot}, 1.0e9, "pure")
	_run(0.2)
	_check("when it dies the pull and the darkness go with it", [alive_pull, _casting("holder_pull_1"),
		_casting("holder_well"), _casting("holder_block"), _world.current_at(_at + Vector3(5.0, 0.0, -20.0))],
		[true, false, false, false, Vector3.ZERO])
	var marks: Array = _world.solids.list.values().filter(
		func(s: Dictionary) -> bool: return (s.data as Dictionary).has(Holder.REMNANT_KEY))
	_check("... and a mark of its body is left under the deck for who joins later",
		[marks.size(), marks.size() == 1 and marks[0].center.y < _at.y - 10.0], [1, true])
	_slot = _spawn()
	_fresh()


## A client draws each blow: the telegraphs of the server, on the client's view of the fight.
func _check_client() -> void:
	var view := BossView.new()
	_world.add_child(view)
	view.set_process(false)
	view.setup(_world)
	_world.tracks = GroundTracks.new()
	_world.add_child(_world.tracks)
	_world.tracks.setup(_world)
	var unseen: Array = []
	for id: String in ["holder_arrival", "holder_sweep", "holder_palm", "holder_lash", "holder_well",
			"holder_block", "holder_haulback", "holder_haul"]:
		_fresh()
		_place(_a, Vector3(0.0, 0.0, -14.0))
		_place(_b, Vector3(3.0, 0.0, -14.0))
		_cast(id)
		var telegraph: Dictionary = _world.enemy_attacks.casts[-1].telegraph
		var before := _world.fx_root().get_child_count()
		view.add_telegraph(telegraph.duplicate(true))
		view._process(float(telegraph.windup) + 0.05)
		var entry: Dictionary = view.telegraphs.get(telegraph.id, {})
		var def: EnemyAttackDef = Content.enemy_attacks[id]
		var shows := def.strike_view.is_valid() or def.mark != "" or def.shape == "volley"
		if entry.is_empty() or not entry.blown or not shows or entry.node == null:
			unseen.append(id)
		if id == "holder_lash" and _world.fx_root().get_child_count() <= before:
			unseen.append("the wave of the lash")
		view.end_telegraphs([telegraph.id], [telegraph.id])
	_check("a client draws the warning and the blow of every attack", unseen, [])
	await _check_looks(view)
	view.queue_free()


## What a client sees only while something of its stands.
func _check_looks(view: BossView) -> void:
	_fresh()
	_place(_a, Vector3(0.0, 0.0, -14.0))
	_cast("holder_well")
	var well: Dictionary = _world.enemy_attacks.casts[-1].telegraph
	await get_tree().process_frame
	var before := Hooks.has_handlers("projectile.draw")
	view.add_telegraph(well.duplicate(true))
	var during := Hooks.has_handlers("projectile.draw")
	view.end_telegraphs([well.id])
	await get_tree().process_frame
	await get_tree().process_frame
	_check("the shots a client draws curve into the darkness, and only while one stands",
		[before, during, Hooks.has_handlers("projectile.draw")], [false, true, false])
	_fresh()
	_let_go()
	var pull: Dictionary = _world.enemy_attacks.casts.filter(
		func(c: Dictionary) -> bool: return c.def.id == "holder_pull_1")[0].telegraph
	var anim := EnemyAnim.of((Content.enemies[ID] as EnemyDef).model)
	var chained: EnemyAnim.Clip = anim.clips.idle
	view.add_telegraph(pull.duplicate(true))
	var shown: Node3D = view.telegraphs[pull.id].node
	var free_now: bool = anim.clips.idle == anim.clips["idle@3"] and anim.clips.sweep == anim.clips["sweep@3"]
	var parts := shown.get_child_count()
	var chain := _world.fx_root().get_node_or_null("HolderChain")
	view.end_telegraphs([pull.id])
	await get_tree().process_frame
	await get_tree().process_frame
	_check("while it has let go its arms are drawn free of the chain, and chained again after",
		[free_now, anim.clips.idle == chained], [true, true])
	_check("... its chain is there to run out, and each stone shows its still air",
		[chain != null, parts > Holder.STUMPS.size()], [true, true])
	var point := _world.boss_fight.point()
	var near: Vector3 = Holder.Fx.rest_spot(point, point + Vector3(2.0, 0.0, 3.0), [])
	_check("dead, it kneels clear of its point, the way to the hole",
		[point.z - near.z >= 19.9, Holder.Fx.rest_spot(point, point + Vector3(0.0, 0.0, -35.0), []).z - point.z],
		[true, -35.0])


func _check_drop() -> void:
	_world.boss_fight.reset()
	_world.enemy_attacks.end_casts()
	_world.enemies.clear()
	var target := _world.enemies.spawn("golem", _at)
	_world.enemies.appearing[target] = 0.0
	_a.items["holder_link"] = 30
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": target}, 1.0, "physical")
	_check("a hit with the Last Link chains the target", Effects.stacks(_world, {"kind": "enemy", "id": target},
		"stun") > 0, true)


func _spawn() -> int:
	var def: EnemyDef = Content.enemies[ID]
	var slot := _world.enemies.spawn(ID, _at, (def.boss.phases[0].items as Dictionary).duplicate(), 1.0)
	_world.enemies.appearing[slot] = 0.0
	_world.enemy_attacks.watch(slot)
	return slot


func _fresh() -> void:
	_world.enemy_attacks.end_casts()
	_world.projectiles.clear()
	_world.solids.clear()
	_world.enemies.pos[_slot] = _at
	_world.enemies.vel[_slot] = Vector3.ZERO
	_world.enemies.yaw[_slot] = 0.0
	_world.enemies.rooted[_slot] = 0.0
	_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot]
	_world.enemies.memories[_slot].erase("holder_pull")
	_world.enemy_attacks.carriers[_slot].wait = 1.0e9
	_fresh_hp()


func _fresh_hp() -> void:
	for p: Player in [_a, _b]:
		p.hp = p.stats.max_health


## `off`: metres from the boss (it faces -z), y over the ground there.
func _place(p: Player, off: Vector3) -> void:
	var at := _world.level.clamp_inside(_at + Vector3(off.x, 0.0, off.z))
	p.teleport(Vector3(at.x, _world.level.height_at(at.x, at.z) + off.y, at.z))
	p.velocity = Vector3.ZERO


## Somebody in the air is kept there.
func _hold_up(p: Player, off: Vector3) -> void:
	if off.y > 0.0:
		_place(p, off)


## It lets go of the chain, and is left doing nothing else.
func _let_go() -> void:
	_place(_a, Vector3(36.0, 0.0, 0.0))
	_place(_b, Vector3(-36.0, 0.0, 0.0))
	_cast("holder_letgo")
	_until_struck()
	_run(0.1)


## Only the casts asked for here: after each the boss would take up its own again.
func _cast(id: String) -> bool:
	var slot := -1 if id in ["holder_well", "holder_block"] else _slot
	var done: bool = _world.enemy_attacks.cast(Content.enemy_attacks[id], slot, _world.enemies.pos[_slot])
	_world.enemy_attacks.carriers[_slot].wait = 1.0e9
	return done


func _casting(id: String) -> bool:
	return _world.enemy_attacks.casts.any(func(c: Dictionary) -> bool: return c.def.id == id)


func _until_struck() -> void:
	var c: Dictionary = _world.enemy_attacks.casts[-1]
	while c.time > DT * 1.5:
		_tick()


## One tick of what the fight does, the enemies' own walking left out.
func _tick() -> void:
	_world.run_time += DT
	Hooks.emit("run.tick", {"world": _world, "delta": DT, "time": _world.run_time})
	_world.enemy_attacks.step(DT)
	if _world.enemy_attacks.carriers.has(_slot):
		_world.enemy_attacks.carriers[_slot].wait = 1.0e9
	_world.projectiles.step(DT)


func _run(seconds: float) -> void:
	for k in roundi(seconds / DT):
		_tick()


func _hurt(p: Player) -> bool:
	return p.hp < p.stats.max_health - 0.5


## A level spot with room round it.
func _open_place() -> Vector3:
	var best := Vector3.ZERO
	var least := INF
	for x in range(-40, 41, 10):
		for z in range(-40, 41, 10):
			var here := _world.level.height_at(x, z)
			var worst := 0.0
			for k in 24:
				for r: float in [6.0, 10.0, 14.0, 18.0, 22.0, 27.0, 33.0]:
					var out := Vector2.from_angle(TAU * k / 12.0) * r
					worst = maxf(worst, absf(_world.level.height_at(x + out.x, z + out.y) - here))
			if worst < least and not _world.level.is_water(x, z):
				least = worst
				best = Vector3(x, here, z)
	return best


func _player(peer: int) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, Vector3(0.0, 0.1, 0.0))
	p.set_process(false)
	p.set_physics_process(false)
	return p


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
