class_name EffectWarmup
extends SubViewport
## Client: draws once, out of sight, everything that otherwise first shows in the middle of a fight (shots, blows,
## lightning, slides, flames, enemies, what comes out of a container), and loads the icons and sounds that go with it.
## The first draw of a new kind of material makes the renderer build its pipelines, which froze the game for a moment
## at the first use of every effect; here it happens as the match loads. A new effect belongs in here too. The mods'
## effects are drawn once as well (VfxDef.warmup).

## Far under the map: the camera of this viewport shares the world, and so its environment, with the player's.
const PLACE := Vector3(0.0, -400.0, 0.0)
const SIDE := 64
## The effects start anew in each of a few frames: some last a few hundredths of a second, and the frames of the
## loading are longer than that.
const PLAYS := 3
## What is new in one frame is compiled in that frame: at most this many pieces of the preparation go into one, and it
## stops sooner when the frame has been worked on long enough (LoadBudget).
const STEPS_A_FRAME := 3
## It draws for at least this many frames and seconds after that, then goes.
const FRAMES := 8
const SECONDS := 1.0
## The effects _play() draws itself; a mod's change to one of them is drawn by that. "dash_trail" needs a hero who
## runs: the trail itself is drawn over each hero's body (_add_heroes).
const DRAWN := ["damage_number", "tracer", "burst", "arcs", "impact", "shockwave", "ability", "treasure",
	"ghost_lightning", "dash_trail", "gain", "enemy_rise", "enemy_condense", "water_splash", "projectile_impact"]

## The materials of everything drawn here, kept while the match lasts (until the next warm-up): the renderer lets a
## built-in material's shader and its pipelines go with the last material that uses them, and the next one of that kind,
## a blow's red area for one, would have it all built again in the middle of the fight.
static var _kept: Dictionary = {}

var _world: World
var _hero: Node3D
## Every hero's body as a teammate shows it, drawn half there and then whole.
var _bodies: Array[Node3D] = []
var _stage: Node3D
## What is still to be put on the stage, in the order it is done.
var _todo: Array[Callable] = []
## A step has asked for the rest of the steps to wait for the next frame (_next_frame).
var _frame_over := false
## The effects to play, a group a frame (_group_plays).
var _groups: Array[Callable] = []
var _frames := 0
var _time := 0.0
## All has been drawn: the stage is being taken down, a few things a frame.
var _leaving := false
## What a hero leaves behind him in a slide: advanced every frame, as he would.
var _slick: GhostSlick
var _cut: BladeCut
## What a thrown weapon tears along behind it.
var _trail: GhostTrail
## What gathers on a weapon held back for a throw.
var _charge: ThrowCharge


## hero: a model of the local player's character, whose weapon is drawn as it looks when thrown; may be null. One that
## is nobody's yet is drawn here too, half there as when he comes into being, then whole, and goes with this.
func setup(world: World, hero: Node3D = null) -> void:
	_world = world
	_hero = hero
	name = "EffectWarmup"
	size = Vector2i(SIDE, SIDE)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_match_window()
	_stage = Node3D.new()
	_stage.position = PLACE
	add_child(_stage)
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 1.0, 4.0)
	camera.far = 10.0
	_stage.add_child(camera)
	camera.make_current()
	_todo.clear()
	_kept = {}
	# A few sounds at a time: with a loading that read them aside (MatchPrep) this is quick.
	var sounds := _sounds()
	for i in range(0, sounds.size(), 8):
		var some := sounds.slice(i, i + 8)
		_todo.append(func() -> void: Sfx.prepare(some))
	_add_pickup()
	_add_crowds()
	_add_lasting()
	_add_weather()
	_add_life()
	for def: GroundMarkDef in Content.ground_marks.values():
		_todo.append(func() -> void: _stage.add_child(GroundTracks.sample(def)))
	_groups = _group_plays()


## Whether everything is on the stage.
func prepared() -> bool:
	return _todo.is_empty()


## A step that ends the frame. What a new kind of thing costs comes after the scripts of the frame (its shader and
## pipelines, made as it is first drawn), where the budget cannot see it: so such pieces are kept apart.
func _next_frame() -> void:
	_frame_over = true


## Does all that is left of the preparation at once (tests).
func prepare_now() -> void:
	while not _todo.is_empty():
		_prepare_next()


## The next piece of the preparation. One that returns false has more to do (Models.player_steps): it stays first.
func _prepare_next() -> void:
	var step: Callable = _todo.pop_front()
	var got: Variant = step.call()
	if got is bool and not got:
		_todo.push_front(step)


func _process(delta: float) -> void:
	if _leaving:
		_take_down()
		return
	if not _todo.is_empty():
		var done := 0
		_frame_over = false
		while not _todo.is_empty() and done < STEPS_A_FRAME and not _frame_over and (done == 0 or not LoadBudget.spent()):
			Perf.step("warm-up: preparing")
			_prepare_next()
			done += 1
		Perf.step()
		return
	_frames += 1
	_time += delta
	Perf.step("warm-up: a frame of effects")
	# Every group plays in PLAYS frames in a row, one group later than the one before.
	for i in _groups.size():
		if _frames > i and _frames <= i + PLAYS:
			_groups[i].call()
	var shown := _groups.size() + PLAYS
	# The heroes, drawn half there since they were put up, become whole one a frame: what a whole body is drawn with is
	# much to build at once.
	var whole: Array[Node3D] = []
	if _hero and _stage.is_ancestor_of(_hero):
		whole.append(_hero)
	whole.append_array(_bodies)
	if _frames <= whole.size():
		Models.set_formed(whole[_frames - 1], 1.0)
	var at := PLACE + Vector3(0.0, 0.0, -0.1 * _frames)
	_slick.advance(delta, true, at, Vector3.FORWARD)
	_cut.advance(delta, true, at, Vector3.FORWARD, at)
	_trail.follow(Transform3D(Basis.IDENTITY, at), 1.0)
	_trail.advance(delta)
	_charge.advance(delta, Transform3D(Basis.IDENTITY, PLACE), 1.0, true)
	_keep_materials()
	_leaving = _frames > maxi(FRAMES, maxi(shown, whole.size())) and _time > SECONDS
	Perf.step()


## Freeing all of it in one frame takes several frames' worth of time: a few things a frame, then itself.
func _take_down() -> void:
	Perf.step("warm-up: taking down")
	for node: Node in _stage.get_children():
		if node is Camera3D:
			continue
		node.free()
		if LoadBudget.spent():
			Perf.step()
			return
	queue_free()
	Perf.step()


func _keep_materials() -> void:
	for node: GeometryInstance3D in _stage.find_children("*", "GeometryInstance3D", true, false):
		var materials: Array = [node.material_override, node.material_overlay]
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = (node as MeshInstance3D).mesh
			for i in node.get_surface_override_material_count():
				materials.append((node as MeshInstance3D).get_surface_override_material(i))
		elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh:
			mesh = (node as MultiMeshInstance3D).multimesh.mesh
		elif node is CPUParticles3D:
			mesh = (node as CPUParticles3D).mesh
		elif node is GPUParticles3D:
			mesh = (node as GPUParticles3D).draw_pass_1
			materials.append((node as GPUParticles3D).process_material)
		if mesh:
			for i in mesh.get_surface_count():
				materials.append(mesh.surface_get_material(i))
		for material: Variant in materials:
			if material:
				_kept[material] = true


## Pipelines belong to a format of the picture: it has to be that of the window.
func _match_window() -> void:
	var window := (Engine.get_main_loop() as SceneTree).root
	msaa_3d = window.msaa_3d
	screen_space_aa = window.screen_space_aa
	use_taa = window.use_taa
	use_hdr_2d = window.use_hdr_2d
	scaling_3d_mode = window.scaling_3d_mode
	scaling_3d_scale = window.scaling_3d_scale


func _add_pickup() -> void:
	var items := _items()
	if items.is_empty():
		return
	for i in range(0, items.size(), 8):
		var some := items.slice(i, i + 8)
		_todo.append(func() -> void:
			for def: ItemDef in some:
				HudStyle.icon(def.mod_id, def.id))
	_todo.append(_add_pickup_view.bind(items))


func _add_pickup_view(items: Array[ItemDef]) -> void:
	var pickup := PickupView.new()
	pickup.set_meta("warmup", true)  # not a drop: mods are not told of it
	pickup.setup(_world, items[0])
	pickup.set_process(false)
	_stage.add_child(pickup)
	# Every letter of every name, so that none is drawn into the font's atlas later.
	var names := "".join(items.map(func(def: ItemDef) -> String: return Describe.label(def.name_key, def.id)))
	var label := PickupView.make_label(names, Color.WHITE)
	label.position.y = 1.0
	_stage.add_child(label)


## One of each of what the match draws in crowds: those layers are there from the start, but empty.
func _add_crowds() -> void:
	for view: Node in [_world.enemy_view, _world.projectile_view, _world.get_node_or_null("Flames"), _world.get_node_or_null("Coils")]:
		if view == null:
			continue
		var layers: Array[Node] = view.find_children("*", "MultiMeshInstance3D", true, false)
		if view is MultiMeshInstance3D:
			layers.append(view)
		for layer: MultiMeshInstance3D in layers:
			_todo.append(func() -> void: _add_one(layer.multimesh, layer))
	_todo.append(func() -> void: _add_one(AreaParticles.make_multimesh(1), null))


func _add_one(crowd: MultiMesh, layer: MultiMeshInstance3D) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = crowd.transform_format
	mm.use_colors = crowd.use_colors
	mm.use_custom_data = crowd.use_custom_data
	mm.mesh = crowd.mesh
	mm.instance_count = 1
	# A boss would stand round the camera: all of them a metre big.
	var side := maxf(crowd.mesh.get_aabb().get_longest_axis_size(), 0.01)
	mm.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE / side), Vector3.ZERO))
	if mm.use_colors:
		mm.set_instance_color(0, Color.WHITE)
	if mm.use_custom_data:
		mm.set_instance_custom_data(0, Color(0.0, 0.0, 0.0, 0.0))
	var one := MultiMeshInstance3D.new()
	one.multimesh = mm
	if layer:
		one.material_override = layer.material_override
		one.material_overlay = layer.material_overlay
		one.cast_shadow = layer.cast_shadow
	else:
		one.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stage.add_child(one)


## What stays until this goes.
func _add_lasting() -> void:
	_todo.append(func() -> void:
		if _hero and _hero.get_parent() == null:
			_stage.add_child(_hero)
			Models.set_ghost_presence(_hero, 0.5)
			Models.set_formed(_hero, 0.5))
	_add_heroes()
	_todo.append(func() -> void:
		_slick = GhostSlick.new()
		_stage.add_child(_slick)
		_cut = BladeCut.new()
		_stage.add_child(_cut)
		_trail = GhostTrail.new()
		_stage.add_child(_trail))
	_todo.append(_next_frame)
	_todo.append(func() -> void:
		var ward := SlideWard.new()
		_stage.add_child(ward)
		ward.advance(SlideWard.FADE * 0.5, true)
		GhostGrasp.sample(_stage, PLACE))
	_todo.append(_next_frame)
	_todo.append(func() -> void:
		ZoneAim.sample(_stage)
		UnderwaterView.sample(_stage, PLACE)
		BossView.sample(_stage))
	_add_finale()
	_todo.append(_next_frame)
	_add_ship()
	_todo.append(_next_frame)
	_todo.append(func() -> void:
		_charge = ThrowCharge.new()
		_stage.add_child(_charge)
		var weapon := Models.polearm(_hero) if _hero else null
		if weapon:
			_stage.add_child(weapon))


## A teammate may be any of the heroes, and anyone may choose another mid-match: each body is drawn, with all of its
## rig's turrets, coming into being and then whole.
func _add_heroes() -> void:
	for def: CharacterDef in Content.characters.values():
		if not def.selectable:
			continue
		var path := Models.path_of(def.id)
		for step: Callable in Models.player_steps(path):
			_todo.append(step)
		# The body in one step, what its rig puts on it in the next.
		var made: Array[Node3D] = []
		_todo.append(func() -> void:
			var body := Models.player(Palette.solid(Palette.PLAYER_BODY), Palette.glow(Palette.PLAYER_NEON, 2.5), path)
			if body:
				_stage.add_child(body)
				made.append(body))
		_todo.append(func() -> void:
			if made.is_empty():
				return
			var body := made[0]
			WalkerRig.make(body, def.rig)
			var mount := body.find_child("TurretMount", true, false)
			for turret: Node3D in mount.get_children() if mount else []:
				turret.show()  # hidden until its ability is taken
			Models.set_formed(body, 0.5)
			DashTrail.sample(_stage, body)
			_bodies.append(body))
		# A teammate's too: the first other weapon taken into its hand would have the mesh read back mid-match.
		_todo.append(func() -> bool: return made.is_empty() or Models.unarmed_step(made[0]))


## The sight, the shot and the landing zone, a hundredth of their size, and the void fog and the fire, which cover
## nothing yet.
func _add_finale() -> void:
	_todo.append(_add_sight)
	_todo.append(func() -> void:
		var fog := VoidFog.new()
		_stage.add_child(fog)
		fog.show())
	_todo.append(func() -> void:
		var front := SwallowFront.new()
		_stage.add_child(front)
		front.sample())
	_todo.append(func() -> void:
		var fire := Hellfire.new()
		_stage.add_child(fire)
		fire.warm())


## The ship's hall of the flight between planets, small enough for the camera to see all of it.
func _add_ship() -> void:
	var made: Array[ShipBayView] = []
	_todo.append(func() -> void:
		var bay := ShipBayView.new()
		_stage.add_child(bay)
		bay.sample()
		bay.scale = Vector3.ONE * 0.13  # the whole room in view
		bay.position = Vector3.ZERO
		made.append(bay))
	# The chart table is a second roomful of new shaders.
	_todo.append(_next_frame)
	_todo.append(func() -> void: made[0].sample_chart())


func _add_sight() -> void:
	var sight := OrbitalSight.new()
	sight.scale = Vector3.ONE * 0.01
	_stage.add_child(sight)
	sight.show_sight(1.0, 0.0, 1.0)
	sight.show_shot(OrbitalSight.SHOT_HOLD)
	sight.show_zone(1.0, OrbitalSight.SHOT_RADIUS)
	# Its lights would light up the player's world too.
	for light: Node3D in sight.find_children("*", "OmniLight3D", true, false):
		light.hide()


## The small life of the place.
func _add_life() -> void:
	if AmbientLife.enabled():
		for def: LifeDef in Content.ambient_life.values():
			_todo.append(func() -> void: AmbientLife.sample(_stage, def))


## What every weather lets fall: it sets in in the middle of a fight. In view: their shaders put them round the camera.
func _add_weather() -> void:
	for def: WeatherDef in Content.weathers.values():
		if not def.fall.is_empty():
			_todo.append(func() -> void:
				var fall := WeatherFall.make(def, false)
				_stage.add_child(fall)
				fall.show_share(1.0))


## Plays every effect once (tests; the loading plays them a group a frame).
func _play() -> void:
	for group in _group_plays():
		group.call()


## The effects in groups of a few materials each.
func _group_plays() -> Array[Callable]:
	var side := Vector3(1.0, 0.5, 0.0)
	var groups: Array[Callable] = [
		func() -> void:
			Fx.tracer(_stage, -side, side)
			Fx.arcs(_stage, Vector3.ZERO, [side]),
		func() -> void:
			Fx.burst(_stage, Vector3.ZERO, "shock")
			Fx.impact(_stage, Vector3.ZERO, Vector3.RIGHT, 1.0),
		func() -> void:
			# Where a shot ends: a ball, and the ring of one that bursts.
			for radius: float in [0.0, 1.0]:
				Fx.show("projectile_impact", _stage, {"position": Vector3.ZERO, "radius": radius, "warmup": true}),
		_play_shot,
		func() -> void:
			Fx.shockwave(_stage, Vector3.ZERO, 1.0)
			Fx.ability(_stage, Vector3.ZERO, Color.WHITE)
			Fx.treasure(_stage, Vector3.ZERO, Color.WHITE),
		func() -> void:
			Fx.show("gain", _stage, {"position": Vector3.ZERO, "amount": 1234567890.0, "warmup": true}),
		_play_appear.bind(EnemyAppear.RISE),
		_play_appear.bind(EnemyAppear.CONDENSE),
		func() -> void:
			# A bolt a metre high, without its flash, which would light up the player's world too.
			var tiny := Node3D.new()
			tiny.scale = Vector3.ONE / LightningStroke.HEIGHT
			_stage.add_child(tiny)
			LightningStroke.strike(tiny, Vector3.ZERO, Vector3(0.0, 0.0, 200.0), 1, 0.0),
		func() -> void: Fx.show("ghost_lightning", _stage, {"from": PLACE - side, "to": PLACE + side}),
		func() -> void: Fx.show("water_splash", _stage, {"position": PLACE}),
		func() -> void:
			if _world.projectile_view:
				_world.projectile_view.stop(-1, PLACE, 0.0)
			var trail := BladeTrail.new()
			_stage.add_child(trail)
			for i in 3:
				trail.push(PLACE + Vector3(0.2 * i, 0.0, 0.0), PLACE + Vector3(0.2 * i, 1.0, 0.0), 0.1 * i),
	]
	# Every digit in both sizes, an ordinary hit's and a critical one's: a few letters a frame, the font draws each the
	# first time it is asked for.
	for crits: int in [0, 2]:
		for amount: float in [123.0, 456.0, 7890.0]:
			groups.append(func() -> void:
				Fx.damage_number(_stage, Vector3.ZERO, amount, crits, false, "physical"))
	# The mods' own drawings, one a frame: some of them alone take most of one.
	for id: String in _mod_drawings():
		groups.append(func() -> void: _play_mod(id, side))
	return groups


## The mods' own drawings (VfxDef.play) that are not reached above.
static func _mod_drawings() -> Array[String]:
	var out: Array[String] = []
	for id: String in Content.vfx:
		var def: VfxDef = Content.vfx[id]
		if def.warmup and def.play.is_valid() and id not in DRAWN:
			out.append(id)
	return out


## A shot of light in flight, a node of its own (a lobbed one) and as one of a MultiMesh.
func _play_shot() -> void:
	var def := ProjectileDef.new()
	var ball := MeshInstance3D.new()
	ball.mesh = ProjectileLook.mesh(def, def.radius)
	ProjectileLook.dress(ball, def)
	_stage.add_child(ball)
	var many := MultiMeshInstance3D.new()
	many.multimesh = MultiMesh.new()
	many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	many.multimesh.mesh = ball.mesh
	many.multimesh.instance_count = 1
	ProjectileLook.dress(many, def)
	_stage.add_child(many)


## One way an enemy comes, a group of its own: its motes and its veil are much to make at once.
func _play_appear(id: String) -> void:
	Fx.show(id, _stage, {"position": Vector3.ZERO, "radius": 0.5, "height": 1.0, "seconds": 1.0, "warmup": true})


## args.warmup tells them apart from the real thing; there is no player. A change of colour or size alone brings
## nothing new to prepare.
func _play_mod(id: String, side: Vector3) -> void:
	Fx.show(id, _stage, {"position": Vector3.ZERO, "from": -side, "to": side, "targets": [side],
		"dir": Vector3.RIGHT, "power": 1.0, "radius": 1.0, "amount": 1.0, "color": Color.WHITE, "player": null,
		"warmup": true})


## What a container may throw out.
static func _items() -> Array[ItemDef]:
	var out: Array[ItemDef] = []
	for def: ItemDef in Content.items.values():
		if def.chest_allowed and def.pack != "" and not def.hidden:
			out.append(def)
	return out


## All but those that loop: they start with what they belong to, not in a fight.
static func _sounds() -> Array[String]:
	var out: Array[String] = []
	for def: SoundDef in Content.sounds.values():
		if not def.loop:
			out.append(def.id)
	return out
