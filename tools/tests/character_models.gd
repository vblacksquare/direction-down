extends Node
## Characters with a model of their own: any figure plays its own clips, one on the hero's skeleton fights like the
## hero, a broken one gives the hero, and every client shows the model of the character each player picked.
## The models are written here and read as they are, like a pack's. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/character_models.gd

const STEP := 1.0 / 60.0

var _failed := 0
var _dir := OS.get_temp_dir().path_join("dd_characters_%d" % OS.get_process_id())


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	_check("the base game has no problems", Mods.problems, [])
	DirAccess.make_dir_recursive_absolute(_dir)
	_figure(_dir.path_join("figure.glb"), ["idle", "run", "attack"])
	_figure(_dir.path_join("statue.glb"), [])
	FileAccess.open(_dir.path_join("broken.glb"), FileAccess.WRITE).store_string("not a model")
	DirAccess.copy_absolute(ProjectSettings.globalize_path(Models.PLAYER), _dir.path_join("hero.glb"))
	_register()
	_check_figure()
	_check_others()
	_check_match()
	_check_menu()
	for f in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	print("[test] character_models: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _register() -> void:
	var info := ModInfo.new()
	info.id = "test"
	info.dir = _dir
	var api := ModApi.new(info)
	_check("the model is looked for in the mod", api.character({"id": "t_figure", "model": "figure.glb"}).model,
		_dir.path_join("figure.glb"))
	_check("a missing one is left out", api.character({"id": "t_lost", "model": "lost.glb"}).model, "")
	_check("... and reported", Mods.problems, ["test: character t_lost: no file %s" % _dir.path_join("lost.glb")])
	api.character({"id": "t_painted", "surfaces": {"steel": {"shine": 1.0, "shin": 1.0}}})
	_check("a key of a surface nobody knows is reported", (Mods.problems[-1] as String).begins_with(
		"test: character t_painted: surface steel: unknown field \"shin\""), true)
	_check("whose model", [Models.path_of("t_figure"), Models.path_of("t_lost"), Models.path_of("spearman"), Models.path_of("?")],
		[_dir.path_join("figure.glb"), Models.PLAYER, Models.PLAYER, Models.PLAYER])


func _check_figure() -> void:
	var model := _model("figure.glb")
	var surface := (model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).get_active_material(0)
	_check("its body takes the game's material", surface, _body)
	var animator := PlayerAnimator.new(Models.animation_player(model))
	var blows: Array = []
	animator.struck.connect(func() -> void: blows.append(true))
	var play := func(seconds: float, speed: float, burst: String) -> String:
		for i in roundi(seconds / STEP):
			_at.z -= speed * STEP
			animator.update(STEP, _at, Vector3.FORWARD, true, burst)
			animator.player.advance(STEP)
		return animator.player.current_animation
	_check("it stands", play.call(0.3, 0.0, ""), "idle")
	_check("it runs", play.call(0.5, 5.0, ""), "run")
	_check("it dashes as it runs", play.call(0.2, 20.0, "dash"), "run")
	_check("... without starting over every frame", animator.player.current_animation_position > 0.1, true)
	play.call(0.5, 0.0, "")
	animator.attack(false, 1.0, 0, 0.5)
	_check("it strikes with its own clip", animator.player.current_animation, "attack")
	var lands := SwingLayer.hit_delay(0, 0.5, 1.0)
	play.call(lands - 0.05, 0.0, "")
	_check("the blow has not landed yet", blows.size(), 0)
	play.call(0.1, 0.0, "")
	_check("... now it has, once", blows.size(), 1)
	_check("then it stands again", play.call(1.5, 0.0, ""), "idle")
	_check("what it cannot do it refuses", [animator.cast(), animator.throw_weapon()], [false, false])
	model.free()


func _check_others() -> void:
	var statue := _model("statue.glb")
	_check("a figure without clips stands there", [statue != null, Models.animation_player(statue)], [true, null])
	statue.free()
	var broken := _model("broken.glb")
	_check("a broken one gives the hero", Models.is_hero(_skeleton(broken)), true)
	broken.free()
	var hero := _model("hero.glb")
	_check("one on the hero's skeleton is a hero", Models.is_hero(_skeleton(hero)), true)
	var animator := PlayerAnimator.new(Models.animation_player(hero))
	_check("... with his sweeps, throws and casts", [animator._swing != null, animator.throw_weapon()], [true, true])
	hero.free()


## The server names each player's character, and the client builds that one's model.
func _check_match() -> void:
	var world := World.new()
	add_child(world)
	world._s_spawn_player(5, "Figure", {}, Vector3.ZERO, 0.0, 0.0, "t_figure")
	world._s_spawn_player(6, "Hero", {}, Vector3.ZERO, 0.0, 0.0, "spearman")
	var figure: Player = world.players[5]
	_check("each player has the model of their character", [Models.is_hero(figure._skeleton),
		Models.is_hero((world.players[6] as Player)._skeleton)], [false, true])
	figure.play_swing(0.5, 2.0, 60.0, "hit")
	figure.play_throw()
	figure.play_cast()
	figure.play_hurt()
	figure.set_ghost_presence(0.5)
	_check("its hand has a stand-in", figure.hand_position(Vector3.ONE), Vector3.ONE)
	_check("... and its weapon", figure.weapon_pose() != Transform3D.IDENTITY, true)
	world.free()


func _check_menu() -> void:
	var stage := MenuStage.new()
	add_child(stage)
	stage.show_model(Models.path_of("t_figure"))
	_check("the menu shows it", Models.is_hero(_skeleton(stage.hero)), false)
	stage.preview("attack")
	_check("... striking", stage.animator.player.current_animation, "attack")
	stage.preview("throw")
	stage.show_model(Models.PLAYER)
	_check("... and the hero again", Models.is_hero(_skeleton(stage.hero)), true)
	stage.free()


# --- Helpers -------------------------------------------------------------------

var _at := Vector3.ZERO
var _body := Palette.solid(Color.RED)


func _model(file: String) -> Node3D:
	var model := Models.player(_body, Palette.solid(Color.CYAN), _dir.path_join(file))
	add_child(model)
	return model


func _skeleton(model: Node) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0]


## A box on one bone, with these clips, each a second long.
func _figure(path: String, clips: Array) -> void:
	var root := Node3D.new()
	var sk := Skeleton3D.new()
	sk.name = "Skeleton3D"
	root.add_child(sk)
	sk.add_bone("trunk")
	var box := BoxMesh.new()
	var arrays := box.get_mesh_arrays()
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	var bones := PackedInt32Array()
	bones.resize(count * 4)
	var weights := PackedFloat32Array()
	weights.resize(count * 4)
	for v in count:
		weights[v * 4] = 1.0
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.resource_name = "body"
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	sk.add_child(mi)
	mi.skin = sk.create_skin_from_rest_transforms()
	mi.skeleton = NodePath("..")
	if not clips.is_empty():
		var player := AnimationPlayer.new()
		root.add_child(player)
		var library := AnimationLibrary.new()
		for clip: String in clips:
			var anim := Animation.new()
			anim.length = 1.0
			var track := anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(track, "Skeleton3D:trunk")
			anim.rotation_track_insert_key(track, 0.0, Quaternion.IDENTITY)
			anim.rotation_track_insert_key(track, 1.0, Quaternion(Vector3.UP, 1.0))
			library.add_animation(clip, anim)
		player.add_animation_library("", library)
	add_child(root)
	for node: Node in root.find_children("*", "", true, false):
		node.owner = root
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	document.append_from_scene(root, state)
	document.write_to_filesystem(state, path)
	root.free()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
