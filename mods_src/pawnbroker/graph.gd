extends RefCounted
## The Pawnbroker's graphs: y = sin x and y = cos x plotted over the ground along the way to her target, the cosine as
## soon as the sine has struck. The scale of x is chosen so that a zero of the sine lies under the target: whoever stands
## still is hit by the first line, whoever steps aside too far runs into the second. Then both lines start to move: they
## slide along their axis away from her for a few seconds, so the safe places move too, and each of them sweeps across
## the ground. Every line is low enough to jump over.
##
## The attack shapes "pawn_graph" (the plotting) and "pawn_run" (the sliding, cast in nobody's name, so that she is free
## meanwhile). The attack's `values`: `fn` ("sin" or "cos"), `amplitude` in metres, `then`: the attack that follows from
## the same place in the same axes ("" for none). The server adds `k`, radians to a metre, and makes the amplitude as many
## times larger as she is, like the rest of the attack.

const SHAPE := "pawn_graph"
const RUN := "pawn_run"
## The lines start this far from the feet of one of ordinary size, metres: where the axe reaches.
const START := 2.6
## Metres from one corner of an outline to the next.
const STEP := 0.7
## The sharpest bend there may be, as a share of the line's half width to the bend's radius: from 1 on its inner edge
## would cross itself.
const SHARPEST := 0.8
## Metres a second the lines slide along the axis, and how often the same hero can be struck by them.
const SPEED := 6.0
const AGAIN := 1.2
## How high a sliding line reaches, metres: a jump clears it.
const HIGH := 1.0
## Half the width of a player, as the game's own blows count it.
const BODY := 0.4

var _api: ModApi
## Enemy slot -> [k, yaw] of the axes it has just drawn (server).
var _axes: Dictionary = {}
## The axes the sliding lines are about to be cast in: {"k", "amplitude", "yaw"} (server).
var _next: Dictionary = {}
## Ids of the sliding lines that are on (server): they go when she falls.
var running: Array = []


func _init(api: ModApi) -> void:
	_api = api


func register() -> void:
	_api.attack_shape({"id": SHAPE, "drape": true, "outline": outline, "aim": _aim, "strike": _follow})
	_api.attack_shape({"id": RUN, "outline": _nowhere, "aim": _aim_run, "hold": _slide})


## How far from her feet the lines of this telegraph start.
static func start_of(t: Dictionary) -> float:
	return START * float(t.get("size", 1.0))


## How far to the right of the axis the graph is `x` metres along it, when it has slid `slide` metres. Up the axis of y is
## to her left, as on paper.
static func across(t: Dictionary, x: float, slide: float = 0.0, fn: String = "") -> float:
	var v: Dictionary = t.values
	var angle := float(v.get("k", 0.4)) * (x - slide)
	var which := fn if fn != "" else str(v.get("fn", "sin"))
	return -float(v.get("amplitude", 5.0)) * (cos(angle) if which == "cos" else sin(angle))


## Points of the graph from start_of to its end, x to the right of the way she faces and y ahead.
static func line(t: Dictionary, step := STEP, slide: float = 0.0, fn: String = "") -> PackedVector2Array:
	var out := PackedVector2Array()
	var start := start_of(t)
	var steps := maxi(ceili((float(t.length) - start) / step), 1)
	for i in steps + 1:
		var x := lerpf(start, float(t.length), float(i) / steps)
		out.append(Vector2(across(t, x, slide, fn), x))
	return out


## The line as wide as the attack.
static func outline(t: Dictionary) -> Array:
	var middle := line(t)
	var half := float(t.width) * 0.5
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in middle.size():
		var way := (middle[mini(i + 1, middle.size() - 1)] - middle[maxi(i - 1, 0)]).normalized()
		var side := Vector2(-way.y, way.x) * half
		left.append(middle[i] + side)
		right.append(middle[i] - side)
	right.reverse()
	left.append_array(right)
	return [left]


## Radians to a metre with which a zero of the sine falls `distance` metres away, as many waves as the line can bend for.
static func scale_for(distance: float, amplitude: float, width: float) -> float:
	var most := sqrt(SHARPEST / maxf(amplitude * width * 0.5, 0.01))
	return PI * maxi(floori(distance * most / PI), 1) / maxf(distance, PI / most)


## A point `x` metres to the right and `ahead` metres along the axis of a telegraph, at the height of its first point.
static func spot(t: Dictionary, x: float, ahead: float) -> Vector3:
	var yaw := float(t.yaw)
	return (t.points[0] as Vector3) + PlayerMotor.aim_dir(yaw - PI / 2.0, 0.0) * x + PlayerMotor.aim_dir(yaw, 0.0) * ahead


## How near the nearer of the two sliding lines is to `feet`, level, metres.
static func gap(t: Dictionary, feet: Vector3, slide: float) -> float:
	var d := Basis(Vector3.UP, float(t.yaw)).inverse() * (feet - (t.points[0] as Vector3))
	var at := Vector2(d.x, -d.z)
	var start := start_of(t)
	var out := INF
	if at.y < start - 2.0 or at.y > float(t.length) + 2.0:
		return out
	# The piece of each line within a few metres along the axis: enough for the steepest it can be.
	var from := clampf(at.y - 6.0, start, float(t.length))
	var to := clampf(at.y + 6.0, start, float(t.length))
	var steps := maxi(ceili((to - from) / STEP), 1)
	for fn: String in ["sin", "cos"]:
		var last := Vector2(across(t, from, slide, fn), from)
		for i in range(1, steps + 1):
			var x := lerpf(from, to, float(i) / steps)
			var next := Vector2(across(t, x, slide, fn), x)
			out = minf(out, Geometry2D.get_closest_point_to_segment(at, last, next).distance_to(at))
			last = next
	return out


## Ends the sliding lines.
func stop(world: World) -> void:
	for id: int in running:
		world.enemy_attacks.end_casts_of(-1, id)
	running.clear()


func forget() -> void:
	_axes.clear()
	_next.clear()
	running.clear()


func _aim(world: World, t: Dictionary) -> void:
	var slot := int(t.enemy)
	t.values.amplitude = float(t.values.get("amplitude", 5.0)) * float(t.get("size", 1.0))
	if t.values.get("fn", "sin") == "cos" and _axes.has(slot):
		t.values.k = _axes[slot][0]
		t.yaw = _axes[slot][1]
		return
	var from: Vector3 = t.points[0]
	var way := PlayerMotor.aim_dir(t.yaw, 0.0)
	var distance := 20.0
	var best := INF
	for target: Array in world.enemy_attacks.aims_at():
		var to: Vector3 = target[1] - from
		to.y = 0.0
		# The telegraph already looks at the one it is meant for.
		var off := to.length() * (2.0 - to.normalized().dot(way))
		if off < best:
			best = off
			distance = to.length()
	t.values.k = scale_for(distance, t.values.amplitude, float(t.width))
	if slot >= 0:
		_axes[slot] = [t.values.k, t.yaw]


## The line has struck. After the sine the cosine is plotted at once, before she turns; after the cosine both start to
## slide.
func _follow(world: World, t: Dictionary, slot: int) -> void:
	var next: EnemyAttackDef = Content.enemy_attacks.get(str(t.values.get("then", "")))
	if slot >= 0 and next:
		world.enemy_attacks.cast(next, slot, t.points[0])
		return
	_axes.erase(slot)
	var run: EnemyAttackDef = Content.enemy_attacks.get(RUN)
	# An ally's lines hurt nobody.
	if slot < 0 or run == null or t.get("friendly", false):
		return
	_next = {"k": t.values.k, "amplitude": t.values.amplitude, "yaw": t.yaw}
	world.enemy_attacks.cast(run, -1, t.points[0], float(t.get("size", 1.0)))
	_next = {}


static func _nowhere(_telegraph: Dictionary) -> Array:
	return []


func _aim_run(world: World, t: Dictionary) -> void:
	if _next.is_empty():
		t.values.k = scale_for(20.0, float(t.values.get("amplitude", 5.0)), float(t.width))
	else:
		t.values.k = _next.k
		t.values.amplitude = _next.amplitude
		t.yaw = _next.yaw
	t.values.age = 0.0
	t.values.total = float(t.active)
	t.values.hits = {}
	running = running.filter(func(id: int) -> bool:
		return world.enemy_attacks.casts.any(func(c: Dictionary) -> bool: return c.telegraph.id == id))
	running.append(int(t.id))


## One tick of the lines sliding: whoever stands on the ground in one is struck, once in a while.
func _slide(world: World, t: Dictionary, _slot: int, dt: float) -> bool:
	var def: EnemyAttackDef = Content.enemy_attacks.get(RUN)
	t.values.age = float(t.values.age) + dt
	var slide := float(t.values.age) * SPEED
	var hits: Dictionary = t.values.hits
	for peer: int in hits.keys():
		hits[peer] = float(hits[peer]) - dt
		if hits[peer] <= 0.0:
			hits.erase(peer)
	for target: Array in world.alive_player_targets():
		var peer: int = target[0]
		var feet: Vector3 = target[1]
		var rise := feet.y - world.level.ground_along(t.points[0], feet.x, feet.z)
		if hits.has(peer) or rise > HIGH or rise < -EnemyAttacks.REACH_Y:
			continue
		if gap(t, feet, slide) <= float(t.width) * 0.5 + BODY * world.size_of_player(peer):
			hits[peer] = AGAIN
			# Nobody's blow: what she has over her attacks is written into the damage.
			Combat.deal(world, {"kind": "none", "id": 0}, {"kind": "player", "id": peer}, def.damage, def.damage_type, 1.0,
				{"enemy_attack": RUN})
	return true
