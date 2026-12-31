extends RefCounted
## Client, looks only: the black hole over the Threshold, and what is in its light (threshold_hole_view.gd draws it). The
## Holder and the finale move it by the calls below; where nothing is drawn (a server, a test) they only take note.

const Site := preload("threshold_site.gd")
const View := preload("threshold_hole_view.gd")
const Table := preload("threshold_hole_table.gd")

## What the glass of the ship shows as it leaves the station, and the way to it from the back of the hall.
const WINDOW := "res://mods/core/threshold_hole_window.gdshader"
const WINDOW_WAY := Vector3(0.43, 0.27, -1.0)
## On the way here it is ahead and a little to the left, clear of the planet burning on the right.
const APPROACH := "res://mods/core/threshold_hole_approach.gdshader"
const AHEAD_WAY := Vector3(-0.35, 0.4, -0.93)
## Metres inside the anchor's edge those who stay stand.
const BRINK := 3.5
## How far the station is shown swallowed once somebody holds it: it is taken no further.
const HELD := 0.12

## How many times its angle the hole has grown to when the station is gone.
const GROWN := 3.0

## The last calls, kept for a view that is not there yet (a late joiner's level still being built).
static var _pull := 0.0
## When the pull last asked for is over, seconds of the engine's ticks.
static var _pull_until := 0.0
static var _swallow := 0.0
static var _view: WeakRef


static func register(api: ModApi) -> void:
	# Made while the game starts, on a thread of its own, where there is a picture to show them in.
	if DisplayServer.get_name() != "headless":
		Table.prepare()
	# Drawn by nobody but the loading's warm-up (and the tests): what the first sight of the sky has to compile.
	api.vfx({"id": "threshold_sky", "play": _warm})
	api.on("level.dressed", func(ctx: Dictionary) -> void: _dress(ctx))
	api.on("client.tick", func(ctx: Dictionary) -> void: _hold(ctx))
	api.on("client.run_started", func(ctx: Dictionary) -> void: _begin(ctx))
	api.on("flight.look", func(ctx: Dictionary) -> void:
		_window(ctx.look, str(ctx.get("from", "")), str(ctx.get("to", ""))))
	api.on("ending.hold", func(ctx: Dictionary) -> void: _watch(ctx))


## For `seconds` the hole draws harder, up to `amount` (0 to 1): the Holder lets the chains run out.
static func pull(amount: float, seconds: float) -> void:
	_pull = clampf(amount, 0.0, 1.0)
	_pull_until = _now() + maxf(seconds, 0.0)
	var view := current()
	if view:
		view.pull(_pull, maxf(seconds, 0.0))


## The end of the station: how far the hole has swallowed it, 0 to 1. Said as often as liked, with the value of now.
static func swallow(share: float) -> void:
	_swallow = clampf(share, 0.0, 1.0)
	var view := current()
	if view:
		view.swallow(_swallow)


## The times its angle the hole has grown to at this share of the station swallowed.
static func grown(share: float) -> float:
	return 1.0 + (GROWN - 1.0) * pow(clampf(share, 0.0, 1.0), 1.25)


## How far the station is swallowed, as last said.
static func swallowed() -> float:
	return _swallow


## What draws the hole, or null.
static func current() -> View:
	return _view.get_ref() as View if _view else null


## A view that goes takes what was said to it: the next station is whole.
static func forget(view: View) -> void:
	if current() == view:
		_view = null
		_pull = 0.0
		_pull_until = 0.0
		_swallow = 0.0


static func _dress(ctx: Dictionary) -> void:
	if PlanetDef.current == null or PlanetDef.current.id != Site.ID:
		return
	var view := View.new()
	view.name = "ThresholdHole"
	_view = weakref(view)
	view.gone.connect(forget)
	(ctx.level as Level).add_child(view)
	view.setup(ctx)
	view.swallow(_swallow)
	# Said before there was anything to show it: what is left of it.
	if _pull_until > _now():
		view.pull(_pull, _pull_until - _now())


## Everything the sky of this planet draws with, once, on things too small to see: no shader of it is compiled as the
## level comes. The hole itself fills the picture; the rest are slivers of each.
static func _warm(parent: Node3D, args: Dictionary) -> void:
	if not args.get("warmup", false):
		return
	Table.prepare()
	var sliver := BoxMesh.new()
	sliver.size = Vector3.ONE * 0.01
	for path: String in View.SHADERS:
		var material := ShaderMaterial.new()
		material.shader = load(path)
		var drawn: GeometryInstance3D
		if path == View.HOLE:
			material.set_shader_parameter("lens", Table.lens())
			material.set_shader_parameter("streaks", Table.streaks())
			material.set_shader_parameter("cloud", Table.cloud())
			var quad := QuadMesh.new()
			quad.size = Vector2(2.0, 2.0)
			var sheet := MeshInstance3D.new()
			sheet.mesh = quad
			drawn = sheet
		else:
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.use_custom_data = true
			many.mesh = sliver
			many.instance_count = 1
			var one := MultiMeshInstance3D.new()
			one.multimesh = many
			drawn = one
		drawn.material_override = material
		drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		drawn.custom_aabb = AABB(Vector3.ONE * -9000.0, Vector3.ONE * 18000.0)
		parent.add_child(drawn)


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## The ship's glass: on the way here the hole ahead, and on the way home from here (`to` is nowhere) the hole left
## behind, with its light.
static func _window(look: Dictionary, from: String, to: String) -> void:
	if to == Site.ID:
		_way_there(look)
	elif to.is_empty() and from == Site.ID:
		_way_home(look)


## Small among the stars at first, then larger and larger, and its light creeping over the floor.
static func _way_there(look: Dictionary) -> void:
	var toward := AHEAD_WAY.normalized()
	look.window = APPROACH
	look.window_params = _sky(toward, 0.016)
	look.window_approach = {"radius": [0.016, 0.098]}
	look.ahead_color = Color(1.0, 0.72, 0.36)
	look.ahead_energy = 5.5
	look.ahead_dir = Vector3(toward.x, toward.y + 0.2, toward.z)


## In the glass, and its light on their backs, gold going out (EndingShip).
static func _way_home(look: Dictionary) -> void:
	look.window = WINDOW
	look.window_params = _sky(WINDOW_WAY.normalized(), 0.125)
	look.fire_color = Color(1.0, 0.7, 0.34)
	look.ending_light = Color(1.0, 0.68, 0.32)
	look.ending_light_from = 4.0
	look.ending_light_to = 0.25


static func _sky(toward: Vector3, angle: float) -> Dictionary:
	return {"lens": Table.lens(), "streaks": Table.streaks(), "cloud": Table.cloud(), "hole_dir": toward,
		"radius": angle, "plain": not bool(Settings.values.far_scenery)}


## Who stays to hold (EndingHold) stands at the anchor's far edge facing the hole, which grows quiet as they turn to
## stone.
static func _watch(ctx: Dictionary) -> void:
	if PlanetDef.current == null or PlanetDef.current.id != Site.ID:
		return
	ctx.at = Vector3(Site.ANCHOR.x, 0.0, Site.ANCHOR.y - Site.ANCHOR_RADIUS + BRINK)
	ctx.toward = Site.HOLE_DIR
	ctx.edge = BRINK - 0.4
	ctx.settle = func(quiet: float) -> void:
		var view := current()
		if view:
			# Held: whatever the finale's clock went on to say of it.
			view.keep(HELD if quiet >= 0.0 else -1.0)
			view.calm = maxf(quiet, 0.0)


static func _hold(ctx: Dictionary) -> void:
	var view := current()
	if view:
		view.held = (ctx.world as World).paused


## The next run of the same match comes to a station that is whole.
static func _begin(ctx: Dictionary) -> void:
	if not bool(ctx.joined):
		_pull = 0.0
		_pull_until = 0.0
		_swallow = 0.0
		var view := current()
		if view:
			view.swallow(0.0)
