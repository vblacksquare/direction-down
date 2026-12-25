extends RefCounted
## The Pawnbroker's attack from afar: two graphs plotted over the ground along the way to her target, y = sin x and, as
## soon as that one strikes, y = cos x in the same axes. The scale of x is chosen so that a zero of the sine lies under the
## target: whoever stands still is hit by the first line, whoever steps aside too far runs into the second. Between the
## two lines it is safe, and both are low enough to jump over.
##
## The attack shape "pawn_graph". The attack's `values`: `fn` ("sin" or "cos"), `amplitude` in metres, `then`: the attack
## that follows from the same place in the same axes ("" for none). The server adds `k`, radians to a metre, and makes the
## amplitude as many times larger as she is, like the rest of the attack.

const SHAPE := "pawn_graph"
## The lines start this far from the feet of one of ordinary size, metres: where the axe reaches.
const START := 2.6
## Metres from one corner of an outline to the next.
const STEP := 0.7
## The sharpest bend there may be, as a share of the line's half width to the bend's radius: from 1 on its inner edge
## would cross itself.
const SHARPEST := 0.8

var _api: ModApi
## Enemy slot -> [k, yaw] of the axes it has just drawn (server).
var _axes: Dictionary = {}


func _init(api: ModApi) -> void:
	_api = api


func register() -> void:
	_api.attack_shape({"id": SHAPE, "drape": true, "outline": outline, "aim": _aim, "strike": _follow})


## How far from her feet the lines of this telegraph start.
static func start_of(t: Dictionary) -> float:
	return START * float(t.get("size", 1.0))


## How far to the right of the axis the graph is `x` metres along it. Up the axis of y is to her left, as on paper.
static func across(t: Dictionary, x: float) -> float:
	var v: Dictionary = t.values
	var angle := float(v.get("k", 0.4)) * x
	return -float(v.get("amplitude", 5.0)) * (cos(angle) if v.get("fn", "sin") == "cos" else sin(angle))


## Points of the graph from start_of to its end, x to the right of the way she faces and y ahead.
static func line(t: Dictionary, step := STEP) -> PackedVector2Array:
	var out := PackedVector2Array()
	var start := start_of(t)
	var steps := maxi(ceili((float(t.length) - start) / step), 1)
	for i in steps + 1:
		var x := lerpf(start, float(t.length), float(i) / steps)
		out.append(Vector2(across(t, x), x))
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


func _aim(world: World, t: Dictionary) -> void:
	var slot := int(t.enemy)
	t.values.amplitude = float(t.values.get("amplitude", 5.0)) * float(t.get("size", 1.0))
	if t.values.get("fn", "sin") == "cos" and _axes.has(slot):
		t.values.k = _axes[slot][0]
		t.yaw = _axes[slot][1]
		return
	var from: Vector3 = t.points[0]
	var way := Vector3(-sin(t.yaw), 0.0, -cos(t.yaw))
	var distance := 20.0
	var best := INF
	for target: Array in world.alive_player_targets():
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


## The first line has struck: the second is plotted at once, before she turns.
func _follow(world: World, t: Dictionary, slot: int) -> void:
	var next: EnemyAttackDef = Content.enemy_attacks.get(str(t.values.get("then", "")))
	if slot >= 0 and next:
		world.enemy_attacks.cast(next, slot, t.points[0])
	_axes.erase(slot)
