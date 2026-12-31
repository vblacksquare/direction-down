extends RefCounted
## Client, looks only: the black hole over the Threshold, and what is in its light (threshold_hole_view.gd draws it). The
## Holder and the finale move it by the calls below; where nothing is drawn (a server, a test) they only take note.

const Site := preload("threshold_site.gd")
const View := preload("threshold_hole_view.gd")

## How many times its angle the hole has grown to when the station is gone.
const GROWN := 3.0

## The last calls, kept for a view that is not there yet (a late joiner's level still being built).
static var _pull := 0.0
static var _pull_seconds := 0.0
static var _swallow := 0.0
static var _view: WeakRef


static func register(api: ModApi) -> void:
	api.on("level.dressed", func(ctx: Dictionary) -> void: _dress(ctx))
	api.on("client.tick", func(ctx: Dictionary) -> void: _hold(ctx))
	api.on("client.run_started", func(ctx: Dictionary) -> void: _begin(ctx))


## For `seconds` the hole draws harder, up to `amount` (0 to 1): the Holder lets the chains run out.
static func pull(amount: float, seconds: float) -> void:
	_pull = clampf(amount, 0.0, 1.0)
	_pull_seconds = maxf(seconds, 0.0)
	var view := current()
	if view:
		view.pull(_pull, _pull_seconds)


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


static func _hold(ctx: Dictionary) -> void:
	var view := current()
	if view:
		view.held = (ctx.world as World).paused


## The next run of the same match comes to a station that is whole.
static func _begin(ctx: Dictionary) -> void:
	if not bool(ctx.joined):
		_pull = 0.0
		_swallow = 0.0
		var view := current()
		if view:
			view.swallow(0.0)
