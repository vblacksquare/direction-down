extends Node
## A mod's visual effects and hero animations: it draws over a built-in effect, adds its own and replaces actions of
## the hero; effects follow the intensity setting and are drawn as a match loads; without a mod the game's own are
## used. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_effects.gd

const STEP := 1.0 / 60.0

var _failed := 0
var _api: ModApi
var _stage: Node3D
var _drawn: Array = []  # [id, args] of every mod effect drawn
var _at := Vector3.ZERO


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	Settings.values = Settings.defaults()
	_check("the base game has no problems", Mods.problems, [])
	# It adds effects of its own (the Walker's, the mage's), but draws over none of the game's.
	_check("... and changes none of the game's effects and animations",
		[Content.vfx.keys().filter(func(id: String) -> bool: return id in Fx.BUILTIN),
			Content.animations.values().filter(func(def: AnimationDef) -> bool: return def.state != "")], [[], []])
	_stage = Node3D.new()
	add_child(_stage)
	var info := ModInfo.new()
	info.id = "test_fx"
	info.dir = "res://tools/tests"
	_api = ModApi.new(info)
	_check_builtins()
	_check_own()
	_check_hook_and_event()
	_check_reports()
	_check_warmup()
	_check_animations()
	_check_player()
	print("[test] mod_effects: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _record(id: String) -> Callable:
	return func(parent: Node3D, args: Dictionary) -> Node:
		_drawn.append([id, args])
		var node := Node3D.new()
		parent.add_child(node)
		node.position = args.position
		return node


func _last_child() -> Node:
	return _stage.get_child(_stage.get_child_count() - 1)


## The radius and the colour of the wave on the ground drawn last.
func _ring() -> Array:
	var mi := _last_child() as MeshInstance3D
	return [(mi.mesh as PlaneMesh).size.x * 0.5, (mi.material_override as ShaderMaterial).get_shader_parameter("color")]


func _check_builtins() -> void:
	Fx.ability(_stage, Vector3.ZERO, Color.GREEN)
	_check("the game's ring", snappedf(_ring()[0], 0.01), Fx.FRONT_RADIUS)
	Fx.shockwave(_stage, Vector3.ZERO, 2.0)
	_check("... and its shockwave", _ring(), [2.0, Color(0.7, 0.92, 1.0, 1.0)])

	_api.vfx({"id": "shockwave", "color": Color.RED})
	Fx.shockwave(_stage, Vector3.ZERO, 2.0)
	_check("a mod recolours a built-in effect, also for existing Fx calls", _ring()[1], Color(1.0, 0.0, 0.0, 1.0))
	_api.vfx({"id": "ability", "size": 2.0})
	Fx.ability(_stage, Vector3.ZERO, Color.GREEN)
	_check("... or resizes one", snappedf(_ring()[0], 0.01), Fx.FRONT_RADIUS * 2.0)
	_api.vfx({"id": "ability", "duration": 3.0})
	_check("... a later change keeps the earlier", [Content.vfx.ability.size, Content.vfx.ability.duration], [2.0, 3.0])

	_api.vfx({"id": "tracer", "play": _record("tracer")})
	_drawn.clear()
	Fx.tracer(_stage, Vector3.ZERO, Vector3.ONE, 0.7)
	_check("a mod replaces a built-in effect", [_drawn.size(), _drawn[0][1].from, _drawn[0][1].to, _drawn[0][1].shine],
		[1, Vector3.ZERO, Vector3.ONE, 0.7])
	_check("... the game's own stays at hand", Fx.draw_builtin("tracer", _stage, _drawn[0][1]) is MeshInstance3D, true)
	_api.vfx({"id": "damage_number", "color": Color.YELLOW})
	Fx.damage_number(_stage, Vector3.ZERO, 12.0, 0, false, "physical")
	_check("damage numbers too", (_last_child() as Label3D).modulate, Color.YELLOW)
	# Every built-in one can be drawn by id with nothing but a position.
	for id: String in Fx.BUILTIN:
		if id not in ["dash_trail", "tracer", "slide_ward", "slide_slick", "slide_cut", "blade_trail"]:
			Fx.show(id, _stage, {"position": Vector3.ZERO, "to": Vector3.ONE, "amount": 3.0})
	for id in ["ghost_lightning", "ghost_splash"]:
		_api.vfx({"id": id, "color": Color.RED})
		var node := Fx.show(id, _stage, {"position": Vector3.ZERO, "from": Vector3.ZERO, "to": Vector3.ONE * 3.0}) as MeshInstance3D
		_check("%s takes a colour" % id, (node.material_override as ShaderMaterial).get_shader_parameter("tint"), Color.RED)
	_api.vfx({"id": "water_splash", "color": Color.RED})
	var splash := Fx.show("water_splash", _stage, {"position": Vector3.ZERO}) as WaterSplash
	_check("water_splash takes a colour", (splash.material_override as ShaderMaterial).get_shader_parameter("color"), Color.RED)
	_api.vfx({"id": "slide_ward", "color": Color.RED})
	var ward := SlideWard.new()
	_check("a look that stays on the hero takes it too",
		(ward.material_override as ShaderMaterial).get_shader_parameter("color"), Color.RED)
	ward.free()


func _check_own() -> void:
	_drawn.clear()
	_api.vfx({"id": "t_boom", "size": 2.0, "color": Color.BLUE, "play": _record("t_boom")})
	var node := Fx.play("t_boom", _stage, {"position": Vector3(100.0, 0.0, 0.0), "size": 3.0})
	_check("a mod's own effect is played by id", [node != null, _drawn[0][1].size, _drawn[0][1].color, _drawn[0][1].duration],
		[true, 6.0, Color.BLUE, 1.0])
	Settings.values.effects_intensity = 0.0
	_drawn.clear()
	_check("with the effects turned down it is left out", [Fx.play("t_boom", _stage), _drawn.size()], [null, 0])
	_check("... unless it matters", Fx.play("t_boom", _stage, {"important": true}) != null, true)
	Settings.values.effects_intensity = 1.0
	EffectLoad.level = 0.5
	_drawn.clear()
	for i in 200:
		Fx.play("t_boom", _stage, {"position": Vector3(100.0, 0.0, 0.0)})
	_check("a busy fight thins it out", _drawn.size() > 40 and _drawn.size() < 160, true)
	EffectLoad.reset()
	_api.vfx({"id": "t_fire", "base": "shockwave", "color": Color.ORANGE, "size": 2.0})
	var fire := Fx.play("t_fire", _stage, {"radius": 3.0}) as MeshInstance3D
	_check("a new one made of a built-in", (fire.material_override as ShaderMaterial).get_shader_parameter("color"),
		Color(Color.ORANGE, 1.0))
	_check("an unknown id draws nothing", Fx.play("t_nothing", _stage), null)
	_api.vfx({"id": "burst_frost", "play": _record("burst_frost")})
	_drawn.clear()
	Fx.burst(_stage, Vector3.ZERO, "frost")
	Fx.burst(_stage, Vector3.ZERO, "shock")
	_check("a burst of its own kind", _drawn.map(func(d: Array) -> String: return d[0]), ["burst_frost"])


func _check_hook_and_event() -> void:
	var seen: Array = []
	var change := func(ctx: Dictionary) -> void:
		seen.append(ctx.id)
		if ctx.id == "impact":
			ctx.id = "t_boom"
		elif ctx.id == "arcs":
			ctx.cancel = true
	Hooks.on("vfx.play", change)
	_drawn.clear()
	Fx.impact(_stage, Vector3.ZERO, Vector3.RIGHT, 1.0)
	var before := _stage.get_child_count()
	Fx.arcs(_stage, Vector3.ZERO, [Vector3.ONE])
	_check("the hook changes and cancels an effect", [_drawn.size(), _stage.get_child_count(), seen],
		[1, before, ["impact", "arcs"]])
	Hooks.off("vfx.play", change)

	var world := World.new()
	add_child(world)
	world._fx_root = Node3D.new()
	world.add_child(world._fx_root)
	_drawn.clear()
	world._client_event(["vfx", "t_boom", Vector3(1.0, 2.0, 3.0), {"size": 0.5}])
	_check("the server plays one for every client", [_drawn.size(), _drawn[0][1].position, _drawn[0][1].size],
		[1, Vector3(1.0, 2.0, 3.0), 1.0])
	world.free()


func _check_reports() -> void:
	var found := Mods.problems.size()
	_api.vfx({"id": "t_lost"})
	_api.vfx({"id": "t_wrong", "base": "shockwav", "play": _record("t_wrong")})
	_api.vfx({"id": "t_typo", "base": "impact", "colour": Color.RED})
	_api.animation({"id": "t_bad", "state": "runn"})
	_api.animation({"id": "t_nofile", "state": "run", "file": "lost.glb"})
	_check("mistakes are reported", Mods.problems.slice(found), [
		"test_fx: effect look t_lost: no play and no base, and the game has none of this name",
		"test_fx: effect look t_wrong: unknown base \"shockwav\" (did you mean \"shockwave\"?)",
		"test_fx: effect look t_typo: unknown field \"colour\" (did you mean \"color\"?)",
		"test_fx: animation t_bad: unknown state \"runn\" (did you mean \"run\"?)",
		"test_fx: animation t_nofile: no file res://tools/tests/lost.glb"])
	Mods.problems.resize(found)
	for id in ["t_lost", "t_typo"]:
		Content.vfx.erase(id)


func _check_warmup() -> void:
	var drawn: Array = []
	_api.vfx({"id": "t_warm", "play": func(_p: Node3D, args: Dictionary) -> Node:
		drawn.append(args.warmup)
		return null})
	_api.vfx({"id": "t_cold", "warmup": false, "play": _record("t_cold")})
	_drawn.clear()
	var world := World.new()
	world.level = Level.new()
	world.enemy_view = EnemyView.new()
	world.add_child(world.enemy_view)
	world.enemy_view.setup(true, world.level)
	world.projectile_view = ProjectileView.new()
	world.add_child(world.projectile_view)
	world.projectile_view.setup(world.level)
	var warmup := EffectWarmup.new()
	warmup.setup(world)
	add_child(warmup)
	warmup._play()
	_check("a mod's effect is drawn as the match loads", drawn, [true])
	var ids := _drawn.map(func(d: Array) -> String: return d[0])
	_check("... a replaced built-in too, one that asks not to is left", ["tracer" in ids, "t_cold" in ids], [true, false])
	warmup.free()
	world.free()


## A clip that turns the chest, for the hero's skeleton.
func _turn(length: float) -> Animation:
	var anim := Animation.new()
	anim.length = length
	var track := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(track, "Armature/Skeleton3D:chest")
	anim.rotation_track_insert_key(track, 0.0, Quaternion.IDENTITY)
	anim.rotation_track_insert_key(track, length, Quaternion(Vector3.UP, 1.0))
	return anim


func _check_animations() -> void:
	var made := func(length: float) -> Callable:
		return func(_model: Node3D) -> Animation: return _turn(length)
	_api.animation({"id": "t_run", "state": "run", "build": made.call(1.0), "speed": 2.0, "blend": 0.3})
	_api.animation({"id": "t_idle_fast", "state": "idle", "speed": 1.5})
	_api.animation({"id": "t_walk", "state": "walk", "file": Models.PLAYER, "clip": "run"})
	_api.animation({"id": "t_dance", "build": made.call(0.5)})
	_api.animation({"id": "t_attack", "state": "attack", "build": made.call(1.0)})
	_api.animation({"id": "t_throw", "state": "throw", "build": made.call(1.0)})
	_api.animation({"id": "t_death", "state": "death", "build": made.call(0.4)})
	_api.animation({"id": "t_slide", "build": made.call(1.0), "loop": true})
	_api.character({"id": "t_dancer", "items": {}, "animations": {"slide": "t_slide"}})

	var model := Models.player(Palette.solid(Color.RED), Palette.solid(Color.CYAN))
	_stage.add_child(model)
	var animator := PlayerAnimator.new(Models.animation_player(model))
	var play := func(seconds: float, speed: float, burst: String = "") -> String:
		for i in roundi(seconds / STEP):
			_at.z -= speed * STEP
			animator.update(STEP, _at, Vector3.FORWARD, true, burst)
			animator.player.advance(STEP)
		return animator.player.current_animation
	_check("an untouched action keeps its clip", animator._clip("jump"), "jump")
	_check("speed alone changes the model's own clip", [play.call(0.3, 0.0), animator.player.get_playing_speed()],
		["idle", 1.5])
	_check("a mod's run takes the game's place", play.call(0.5, 5.0), "mod/t_run")
	_check("... at its speed, looping, over the real pace", [snappedf(animator.player.get_playing_speed(), 0.1),
		animator.player.get_animation("mod/t_run").loop_mode], [2.0, Animation.LOOP_LINEAR])
	_check("a clip out of a file", [play.call(0.4, 1.0), animator.player.get_animation("mod/t_walk").length
		== animator.player.get_animation("run").length], ["mod/t_walk", true])
	_check("the model's own clip is not touched", animator.player.has_animation("run"), true)
	_check("a character's animation is only theirs", play.call(0.3, 10.0, "slide").begins_with("mod/"), false)
	play.call(1.0, 0.0)

	var blows: Array = []
	animator.struck.connect(func() -> void: blows.append(true))
	animator.attack(false, 1.0, 0, 0.5)
	_check("a mod's attack", String(animator.player.current_animation), "mod/t_attack")
	play.call(SwingLayer.hit_delay(0, 0.5, 1.0) + 0.05, 0.0)
	_check("... still lands when the server deals it", blows.size(), 1)
	play.call(1.2, 0.0)
	var throws: Array = []
	animator.thrown.connect(func() -> void: throws.append(true))
	_check("a mod's throw", [animator.throw_weapon(-1, 0.2), String(animator.player.current_animation)], [true, "mod/t_throw"])
	play.call(0.25, 0.0)
	_check("... lets go when the game's would", throws.size(), 1)
	play.call(1.2, 0.0)
	_check("an animation played by id", [animator.play_action("t_dance"), String(animator.player.current_animation)],
		[true, "mod/t_dance"])
	_check("... once, then he stands", play.call(1.0, 0.0), "idle")
	_check("... none by that name", animator.play_action("t_nothing"), false)
	animator.die()
	_check("a mod's death", [String(animator.player.current_animation), animator.shows_death()], ["mod/t_death", true])
	model.free()

	var own := Models.player(Palette.solid(Color.RED), Palette.solid(Color.CYAN))
	_stage.add_child(own)
	animator = PlayerAnimator.new(Models.animation_player(own), "t_dancer")
	_check("the character's takes its place", [animator._clip("slide"), animator._clip("run")], ["mod/t_slide", "mod/t_run"])
	own.free()


## A player in a match: the effects and animations his character and abilities name.
func _check_player() -> void:
	_drawn.clear()
	_api.vfx({"id": "t_trail", "play": _record("t_trail")})
	_api.character({"id": "t_styled", "items": {}, "vfx": {"dash_trail": "t_trail", "tracer": "t_fire"}})
	_api.ability({"id": "t_cast", "animation": "t_dance", "vfx": {"use": "t_boom"}, "play": func(_p: Player) -> void: pass})
	var world := World.new()
	add_child(world)
	world._fx_root = Node3D.new()
	world.add_child(world._fx_root)
	world._s_spawn_player(5, "Styled", {}, Vector3.ZERO, 0.0, 0.0, "t_styled")
	var p: Player = world.players[5]
	var def: AbilityDef = Content.abilities.t_cast
	_check("its character's effects stand for the game's", [p.vfx_id("tracer"), p.vfx_id("impact")], ["t_fire", "impact"])
	_check("... and an ability's for those", p.vfx_id("use", def), "t_boom")
	p.play_dash()
	_check("its dash leaves the character's trail", _drawn.map(func(d: Array) -> Variant: return [d[0], d[1].player]),
		[["t_trail", p]])
	_drawn.clear()
	p.is_local = true
	p.show_ability(def)
	_check("an ability shows its effect and animation", [_drawn.map(func(d: Array) -> String: return d[0]),
		String(p.animator.player.current_animation)], [["t_boom"], "mod/t_dance"])
	world.free()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = is_equal_approx(got, want) if got is float else got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
