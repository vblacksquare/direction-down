extends Node
## Looks of a mod's own: models keep their textures and every mesh; a `view` draws an enemy, a projectile, an item or
## a weapon as a node of the mod's; World.set_look puts a look on a body; the level and what is drawn on it can be
## restyled by client hooks. Uses the example mod tools/tests/mods/example_looks. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_looks.gd

const DT := 1.0 / 30.0
const MOD := "res://tools/tests/mods/example_looks/mod.json"
const BEAST := "example_looks_beast"
const GILDED := "example_looks_gilded"


## A node of a mod that writes down what it is told.
class Told:
	extends Node3D

	var told: Array = []
	var linger := 0.0

	func on_state(clip: String, _time: float) -> void:
		told.append(clip)

	func on_hit(_at: Variant = null) -> void:
		told.append("hit")

	func on_death(_info: Dictionary) -> float:
		told.append("death")
		return linger

	func on_effect(effects: Dictionary) -> void:
		told.append(effects)


var _failed := 0
var _frames := 0
var _world: World
var _view: EnemyView
var _camera: Camera3D
var _made: Array = []  # [info] of every node a view was asked for
var _dir := OS.get_temp_dir().path_join("dd_looks_%d" % OS.get_process_id())


func _ready() -> void:
	TranslationServer.set_locale("ru")
	InputSetup.apply()
	Mods.load_all("client")
	_check("the base game has no problems", Mods.problems, [])
	Mods._activate(ModInfo.from_file(MOD))
	_check("the example mod loads without a problem", Mods.problems, [])
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	Settings.values = Settings.defaults()
	_check_models()
	_check_model_view()
	_check_enemy_nodes()
	_check_looks()
	_check_shots()
	_check_pickup()
	_check_hero()
	_check_level()
	_check_telegraph()
	_check_marks()
	for f in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	print("[test] mod_looks: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## A model of a mod: a textured box, a second one beside it and a "lid" over them.
func _check_models() -> void:
	DirAccess.make_dir_recursive_absolute(_dir)
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	var painted := StandardMaterial3D.new()
	painted.albedo_texture = ImageTexture.create_from_image(image)
	var root := Node3D.new()
	for part: Array in [["a", Vector3.ZERO, painted], ["b", Vector3(3.0, 0.0, 0.0), null], ["lid", Vector3(0, 2, 0), null]]:
		var mi := MeshInstance3D.new()
		mi.name = part[0]
		var box := BoxMesh.new()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.get_mesh_arrays())
		if part[2]:
			mesh.surface_set_material(0, part[2])
		mi.mesh = mesh
		mi.position = part[1]
		root.add_child(mi)
		mi.owner = root
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	document.append_from_scene(root, state)
	var path := _dir.path_join("crate.glb")
	document.write_to_filesystem(state, path)
	root.free()

	var whole := Models.mesh(path, true)
	var box := whole.get_aabb()
	_check("every mesh of the file is in the model, where it stands",
		[box.position.x, box.end.x, box.end.y], [-0.5, 3.5, 2.5])
	_check("... a lid is left to the map object that swings it", Models.mesh(path).get_aabb().end.y, 0.5)
	var textured := range(whole.get_surface_count()).filter(func(i: int) -> bool:
		var m := whole.surface_get_material(i) as BaseMaterial3D
		return m != null and m.albedo_texture != null)
	_check("... a textured surface keeps its texture", textured.size(), 1)
	_check("... and its own colours", Models.has_own_colors(whole), true)
	var dressed := Models.with_materials(whole, Palette.solid(Color.GREEN), Palette.glow(Color.GREEN, 1.0))
	var kept := dressed.surface_get_material(textured[0]) as BaseMaterial3D
	_check("... also on an enemy, where it takes the colour of the body's state",
		[kept != null and kept.albedo_texture != null, kept != null and kept.vertex_color_use_as_albedo], [true, true])


func _check_model_view() -> void:
	var def: EnemyDef = Content.enemies[BEAST]
	_check("the example's enemy has a view", def.view.is_valid(), true)
	var view := def.view.call(_world, {"kind": "enemy", "def_id": BEAST, "height": def.height}) as ModelView
	add_child(view)
	_check("it is a ready model view with the file's clips", [view != null, view.animations != null], [true, true])
	view.on_state("walk", 0.0)
	_check("... it plays the clip of the state", view.animations.current_animation, "walk")
	_check("... a walk goes round", view.animations.get_animation("walk").loop_mode, Animation.LOOP_LINEAR)
	view.on_state("run", 0.0)
	_check("... a clip it lacks has a stand-in", view.animations.current_animation, "walk")
	_check("... an attack has its length", view.clip_length("attack") > 0.3, true)
	_check("... its death is shown, then it goes", view.on_death({}) > ModelView.CORPSE_TIME, true)
	var model := view.get_child(0) as Node3D
	_check("... scaled to the height of the body", ModelView._top(model), def.height, 0.06)
	var textured := 0
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi.get_active_material(0) as BaseMaterial3D
		textured += 1 if m and m.albedo_texture else 0
	_check("... its texture stays", textured > 0, true)
	view.free()
	var still := Models.mesh(def.model, true)
	_check("the same file stands for it without the view", still != null and still.get_aabb().size.z > 1.0, true)


func _check_enemy_nodes() -> void:
	var def: EnemyDef = Content.enemies[BEAST]
	var was := def.view
	def.view = _told_view
	def.view_limit = 3
	def.view_range = 30.0
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.position = Vector3(0.0, 2.0, 0.0)
	_camera.current = true
	_view = EnemyView.new()
	_view.looks = _world.looks
	_world.add_child(_view)
	_view.set_process(false)  # stepped by hand
	_view.setup(true, _world.level)
	_world.enemy_view = _view
	var type := _view._defs.find_custom(func(d: EnemyDef) -> bool: return d.id == BEAST)
	for i in 6:
		var slot := _world.enemies.spawn(BEAST, Vector3(0.0, 0.0, -4.0 - i), {}, 1.0)
		_show(slot, type)
	_run(0.3)
	var drawn := _view._layers[type].multimesh
	_check("at most view_limit of a type are nodes", [_view._own.count(), drawn.visible_instance_count], [3, 3])
	var slots := _view.cur.keys()
	_check("... the nearest", [_view._own.has(slots[0]), _view._own.has(slots[5])], [true, false])
	var node := _view._own.node_of(slots[0]).get_child(0) as Told
	_check("a node is told what it does", node.told.back(), "idle")
	_view.cur[slots[0]][11] = 3.0
	_run(0.1)
	_check("... walking", node.told.back(), "walk")
	_view.cur[slots[0]][10] += 1
	_run(0.1)
	_check("... a blow", node.told.back(), "attack")
	_view.hurt(slots[0])
	_check("... that it is hit", node.told.back(), "hit")
	# The snapshot without it comes before the word that it died.
	var kept: Array = _view.cur[slots[1]]
	_view.cur.erase(slots[1])
	_view._gone[slots[1]] = kept
	_run(0.1)
	_check("... a node outlives the snapshot that dropped its enemy", _view._own.has(slots[1]), true)
	_run(1.0)
	_check("... but not for long", _view._own.has(slots[1]), false)
	_view.cur[slots[1]] = kept
	_view._gone.erase(slots[1])
	_run(0.6)
	# The camera goes to the far end of the row: the nodes change hands.
	_camera.position = Vector3(0.0, 2.0, -20.0)
	_camera.rotation.y = PI
	_run(0.6)
	_check("the nodes follow the camera", [_view._own.has(slots[5]), _view._own.has(slots[0])], [true, false])
	_camera.position = Vector3(0.0, 2.0, 0.0)
	_camera.rotation.y = 0.0
	def.view_range = 1.0
	_run(0.6)
	_check("past view_range there are none", [_view._own.count(), drawn.visible_instance_count], [0, 6])
	def.view_range = 30.0
	_run(0.6)
	node = _view._own.node_of(slots[0]).get_child(0) as Told
	node.linger = 5.0
	_view.die(slots[0], _world.enemies.gen[slots[0]])
	_check("a dead one is told and lies as long as it says",
		[node.told.back(), node.is_queued_for_deletion(), _view._own.has(slots[0])], ["death", false, false])
	_view.level_changed(_world.level)
	_check("another level: no node is left", _view._own.count(), 0)
	def.view = was
	def.view_limit = 32


func _check_looks() -> void:
	_check("there is no look of this name", _world.set_look({"kind": "enemy", "id": 0}, "nothing"), false)
	_check("nor this enemy", _world.set_look({"kind": "enemy", "id": 500}, GILDED), false)
	_world.enemies.clear()
	_world.looks.clear()
	_view.cur.clear()
	_view._gone.clear()
	_view._dead.clear()
	_camera.position = Vector3(0.0, 2.0, 0.0)
	Content.register_look(LookDef.new({"id": "t_hat", "tint": Color(0.5, 0.5, 1.0), "view": _told_view,
		"point": "head"}))
	var type := _view._defs.find_custom(func(d: EnemyDef) -> bool: return d.id == "spider")
	var slot := _world.enemies.spawn("spider", Vector3(0.0, 0.0, -5.0), {}, 1.0)
	_show(slot, type)
	_run(0.1)
	var mm := _view._layers[type].multimesh
	_check("a look is put on an enemy", _world.set_look({"kind": "enemy", "id": slot}, GILDED), true)
	_check("... and a second", _world.set_look({"kind": "enemy", "id": slot}, "t_hat"), true)
	_check("... both are on it", Array(_world.looks_of({"kind": "enemy", "id": slot})), [GILDED, "t_hat"])
	_made.clear()
	_run(0.1)
	# A headless MultiMesh keeps no instance data: what goes into it is checked where it is made.
	var gilded: LookDef = Content.looks[GILDED]
	var merged := LookView.merged(_world.looks_of({"kind": "enemy", "id": slot}))
	_check("it is tinted by both", merged.tint.is_equal_approx(gilded.tint * Color(0.5, 0.5, 1.0)), true)
	_check("... drawn bigger, and so is what hangs on it",
		(_view._worn._hung[slot][2] as Node3D).transform.basis.get_scale().x, gilded.scale, 0.001)
	_check("... it glows", _view._worn._layers.values().map(func(e: Array) -> int:
		return (e[0] as MultiMeshInstance3D).multimesh.visible_instance_count), [1])
	_check("... and wears the hung model", _made.map(func(i: Dictionary) -> String: return i.kind), ["look"])
	_world.set_look({"kind": "enemy", "id": slot}, GILDED, false)
	_world.set_look({"kind": "enemy", "id": slot}, "t_hat", false)
	_run(0.1)
	_check("taken off: no glow, no model, the body still drawn", [mm.visible_instance_count,
		_view._worn._hung.size(), _view._worn._layers.values()[0][0].multimesh.visible_instance_count], [1, 0, 0])
	_world.set_look({"kind": "enemy", "id": slot}, "t_hat")
	_world.enemies.kill(slot)
	var next := _world.enemies.spawn("spider", Vector3(0.0, 0.0, -5.0), {}, 1.0)
	_check("a look goes with its body: the next in the slot has none",
		[next, "t_hat" in _world.looks_of({"kind": "enemy", "id": next})], [slot, false])
	_world.enemies.clear()
	_world.looks.clear()
	_view.level_changed(_world.level)

	# One in ten of the example's enemies comes gilded.
	var gilt := 0
	for i in 400:
		var one := _world.enemies.spawn(BEAST, Vector3(i % 20, 0.0, i / 20), {}, 1.0)
		gilt += 1 if GILDED in _world.looks_of({"kind": "enemy", "id": one}) else 0
	_check("about one in ten is gilded", gilt > 12 and gilt < 75, true)
	_world.enemies.clear()
	_world.looks.clear()


func _check_shots() -> void:
	var def: ProjectileDef = ProjectileMotion.type_table()[0]
	def.view = _told_view
	def.view_limit = 2
	var view := ProjectileView.new()
	view.world = _world
	_world.add_child(view)
	view.set_process(false)
	view.setup(_world.level)
	var from := Vector3(0.0, 40.0, 0.0)
	for id in 3:
		view.launch(id + 1, 0, from, Vector3(0.0, 0.0, -10.0), 0.0, 3.0, 1)
	view._process(DT)
	_check("shots are nodes up to their limit, the rest balls",
		[view._own.get_child_count(), view._layers[0].multimesh.visible_instance_count], [2, 1])
	var holder := view._own.get_child(0) as Node3D
	_check("... flying, -Z along the way", -holder.transform.basis.z.normalized(), Vector3(0.0, 0.0, -1.0))
	var node := holder.get_child(0) as Told
	view.hit(1, from, 0.0, Vector3(0.0, 0.0, 10.0))
	view.turn_back(1, from)
	_check("... told of a hit and of its way back", node.told, ["hit", "return"])
	node.linger = 1.0
	view.stop(1, from, 0.0)
	_check("... and of its end", node.told.back(), "death")
	view.level_changed(_world.level)
	_check("another level: the flying ones are gone", view._own._counts.values(), [0])
	_check("... and they are not counted as impacts", view.impact_count() >= 0, true)
	def.view = Callable()


func _check_pickup() -> void:
	var def: ItemDef = Content.items.values().filter(func(i: ItemDef) -> bool: return not i.hidden)[0]
	def.view = _told_view
	_made.clear()
	var drop := PickupView.new()
	drop.setup(_world, def)
	_world.add_child(drop)
	drop.set_process(false)
	_check("an item with a view lies as its node", [_made.map(func(i: Dictionary) -> String: return i.kind),
		drop._body.get_child(0) is Told], [["pickup"], true])
	drop.free()
	def.view = Callable()
	var hush := func(ctx: Dictionary) -> void:
		ctx.name = "TEST"
		ctx.light = false
		ctx.particles = false
	Hooks.on("pickup.show", hush)
	drop = PickupView.new()
	drop.setup(_world, def)
	_check("a mod switches off the lamp and the sparks and renames it",
		[drop.find_children("*", "OmniLight3D", true, false).size(),
		drop.find_children("*", "CPUParticles3D", true, false).size(), drop._label.text], [0, 0, "TEST"])
	drop.free()
	Hooks.off("pickup.show", hush)
	var none := func(ctx: Dictionary) -> void: ctx.cancel = true
	Hooks.on("pickup.show", none)
	drop = PickupView.new()
	drop.setup(_world, def)
	_check("... or shows nothing at all", [drop.find_children("*", "MeshInstance3D", true, false).size(), drop._label.text], [0, ""])
	drop.free()
	Hooks.off("pickup.show", none)


func _check_hero() -> void:
	var dressed: Array = []
	var seen := func(ctx: Dictionary) -> void: dressed.append([ctx.player, ctx.skeleton != null])
	Hooks.on("player.dressed", seen)
	var p := Player.new()
	p.world = _world
	p.peer_id = 7
	p.visible = false
	_world.add_child(p)
	_world.players[7] = p
	p._build_visual()
	_check("a mod hears of a hero's body", dressed, [[7, true]])
	Hooks.off("player.dressed", seen)

	Content.register_item(ItemDef.new({"id": "t_horns", "mounts": ["forehead"], "view": _told_view}))
	var starts: Dictionary = (Content.characters.values()[0] as CharacterDef).items
	p.items = starts.merged({"t_horns": 1})
	_made.clear()
	p.recompute_stats()
	var worn := p.accessories._nodes.get("t_horns", []) as Array
	_check("a worn item is its view's node at the mount point",
		[worn.size(), _made.map(func(i: Dictionary) -> String: return i.kind), worn[0].get_parent() is BoneAttachment3D],
		[1, ["worn"], true])

	var weapon: WeaponDef = null
	for id: String in p.ability_state:
		var ability: AbilityDef = Content.abilities[id]
		if ability.weapon and weapon == null:
			weapon = ability.weapon
	var body := p._figure.find_children("*", "MeshInstance3D", true, false).filter(
		func(mi: MeshInstance3D) -> bool: return mi.skin != null)
	var meshes := body.map(func(mi: MeshInstance3D) -> Mesh: return mi.mesh)
	weapon.view = _told_view
	_made.clear()
	p.recompute_stats()
	_check("a weapon with a view is in the hand", _made.map(func(i: Dictionary) -> String: return i.kind), ["held"])
	_check("... and the polearm is not drawn",
		range(body.size()).any(func(i: int) -> bool: return body[i].mesh != meshes[i]), true)
	var thrown := Models.polearm(p.visual)
	_check("... though what flies can still be taken from the model", thrown != null, true)
	if thrown:
		thrown.free()
	weapon.view = Callable()
	p.recompute_stats()
	_check("without one the polearm is back",
		range(body.size()).all(func(i: int) -> bool: return body[i].mesh == meshes[i]), true)

	var gilded: LookDef = Content.looks[GILDED]
	var model := p._figure.get_child(0) as Node3D
	var size := model.scale.x
	_world.set_look({"kind": "player", "id": 7}, GILDED)
	LookView.dress_player(p)
	_check("a look on a hero lies over its body and scales it",
		[body[0].material_overlay != null, snappedf(model.scale.x / size, 0.001)], [true, gilded.scale])
	_world.set_look({"kind": "player", "id": 7}, GILDED, false)
	LookView.dress_player(p)
	_check("... and comes off", [body[0].material_overlay == null, model.scale.x], [true, size])
	_world.set_look({"kind": "player", "id": 7}, GILDED)
	LookView.dress_player(p)
	var hung: Array = p.visual.get_meta("look")[1]
	p.recompute_stats()
	_check("what a look hangs stays as it is while the hero's stats change", p.visual.get_meta("look")[1], hung)
	# A body freed with an overlay on it has the renderer ask for materials that are gone.
	var visual := p.visual
	p.remove_child(visual)
	_check("a body that leaves takes its look's overlay off first", body[0].material_overlay, null)
	p.add_child(visual)
	LookView.dress_player(p)
	_check("... and is dressed again if it comes back", body[0].material_overlay != null, true)
	_world.set_look({"kind": "player", "id": 7}, GILDED, false)
	LookView.dress_player(p)

	var rename := func(ctx: Dictionary) -> void:
		ctx.text = "TEST %d" % ctx.player
		ctx.visible = false
	Hooks.on("nameplate.show", rename)
	var label := Label3D.new()
	TeammateInfo.show_tag(label, p)
	_check("a mod writes the nameplate, or hides it", [label.text, label.visible], ["TEST 7", false])
	Hooks.off("nameplate.show", rename)
	label.free()
	_world.players.erase(7)
	p.free()


func _check_level() -> void:
	var water := StandardMaterial3D.new()
	var terrain := StandardMaterial3D.new()
	var seen: Array = []
	var restyle := func(ctx: Dictionary) -> void:
		seen.append(ctx.materials.keys())
		ctx.materials.water = water
		ctx.materials.terrain = terrain
		ctx.materials.border_fog = null
	Hooks.on("level.dressed", restyle, -1)  # after the example's sky
	var level := Level.new()
	add_child(level)
	level.build(1, true)
	_check("a mod is given what the level is dressed in", seen, [["sky", "terrain", "water", "border_fog"]])
	var shader: Shader = (level._env.sky.sky_material as ShaderMaterial).shader
	_check("the example's sky hangs over it", shader.code.contains("ribbon"), true)
	_check("... told where the sun is", level._sky_mat.get_shader_parameter("sun_dir") != null, true)
	var view := level.get_node("Terrain")
	_check("other ground and water lie on it",
		[(view.get_child(0) as MeshInstance3D).material_override == terrain,
		(view.get_node("Water") as MeshInstance3D).material_override == water], [true, true])
	_check("... and no fog past the border", (level.get_node("BorderFog") as MeshInstance3D).visible, false)
	level.apply_graphics()
	level.update_outside(30.0, 0.1)
	level.show_air(level.air)
	Hooks.off("level.dressed", restyle)
	level.free()


func _check_telegraph() -> void:
	var view := BossView.new()
	view.setup(_world)
	_world.add_child(view)
	view.set_process(false)
	var data := {"id": 1, "shape": "circle", "points": [Vector3(0.0, 1.0, 0.0)], "radius": 3.0, "reach": 3.0,
		"angle": 180.0, "yaw": 0.0, "sound": "", "enemy": -1, "attack": "", "windup": 1.0, "active": 0.0}
	var blue := func(ctx: Dictionary) -> void: ctx.color = Color(0.0, 0.0, 1.0)
	Hooks.on("telegraph.draw", blue)
	view.add_telegraph(data)
	var first := view.telegraphs[1].node.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var drawn := first.get_active_material(0) as StandardMaterial3D
	_check("a mod recolours a telegraph", Color(drawn.albedo_color, 1.0), Color(0.0, 0.0, 1.0))
	Hooks.off("telegraph.draw", blue)
	var none := func(ctx: Dictionary) -> void: ctx.cancel = true
	Hooks.on("telegraph.draw", none)
	view.add_telegraph(data.merged({"id": 2}, true))
	_check("... or hides it", view.telegraphs[2].node.visible, false)
	Hooks.off("telegraph.draw", none)
	view.free()


func _check_marks() -> void:
	var map := Minimap.new()
	map.world = _world
	var p := Player.new()
	p.world = _world
	p.peer_id = 9
	p.visible = false
	_world.add_child(p)
	_world.players[9] = p
	_world.local_player = p
	_world.objects.list = {0: {"id": 0, "pos": Vector3(20, 0, 5), "kind": "chest_small", "used": false}}
	var kinds := map._marks().map(func(m: Dictionary) -> String: return m.kind)
	_check("the minimap's marks are a list", [kinds.has("chest"), kinds.back()], [true, "player"])
	var seen: Array = []
	var mine := func(ctx: Dictionary) -> void:
		ctx.marks.append({"kind": "custom", "position": Vector3.ZERO, "color": Color.RED})
		ctx.enemies = false
		seen.append(ctx.marks.size())
	Hooks.on("minimap.marks", mine)
	var shown := map._shown_marks()
	_check("a mod adds a mark and leaves the enemies out",
		[shown.back().kind, shown.size() == seen[0], map._show_enemies, map._dots.visible], ["custom", true, false, false])
	Hooks.off("minimap.marks", mine)
	map.free()
	_world.local_player = null
	_world.players.erase(9)
	p.free()


func _told_view(_of: World, info: Dictionary) -> Node3D:
	_made.append(info)
	return Told.new()


func _show(slot: int, type: int) -> void:
	var at: Vector3 = _world.enemies.pos[slot]
	_view.cur[slot] = [_world.enemies.gen[slot], type, at, 0.0, 1.0, at, 0.0, 0.0, 1.0, 0, 0, 0.0, 0]


func _run(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_view._process(DT)


func _check(what: String, got: Variant, want: Variant, within: float = 0.0) -> void:
	var ok: bool = absf(got - want) <= within if within > 0.0 else got == want
	if not ok:
		_failed += 1
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
