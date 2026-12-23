class_name PlatformPath
## Where a moving platform (Platforms) is at a time of the server's clock. Pure: the same data give the same pose on
## the server and on every client, so only the path is sent, once.

const LOOPS: Array[String] = ["loop", "pingpong", "once"]
const EASES: Array[String] = ["linear", "smooth"]
const MAX_POINTS := 64
const LEG_SECONDS := 4.0
const MIN_LEG := 0.05


## The path as it is sent: {"knots": [[time, center, yaw]], "total", "cycle", "smooth"} or {"func", "args", "center",
## "yaw"}. `d`: path (Array of Vector3 or {center, yaw, time, wait}, or {"func": id, "args"}), loop, ease, time (seconds
## of a leg), wait (seconds at every point). {} and a warning if it is not one.
static func compile(d: Dictionary, center: Vector3, yaw: float) -> Dictionary:
	var path: Variant = d.get("path")
	if path == null or (path is Array and (path as Array).is_empty()):
		return {"knots": [[0.0, center, yaw]], "total": 0.0, "cycle": false, "smooth": false}
	if path is Dictionary:
		var id := str((path as Dictionary).get("func", ""))
		if not Content.platform_paths.has(id):
			push_warning("[platforms] no path function '%s' (api.platform_path)" % id)
			return {}
		return {"func": id, "args": (path as Dictionary).get("args"), "center": center, "yaw": yaw}
	var mode: Variant = d.get("loop", "loop")
	if mode is bool:
		mode = "loop" if mode else "once"
	var ease_name := str(d.get("ease", "linear"))
	var leg := float(d.get("time", LEG_SECONDS))
	var rest := float(d.get("wait", 0.0))
	if not path is Array or (path as Array).size() > MAX_POINTS or str(mode) not in LOOPS or ease_name not in EASES \
			or not is_finite(leg) or not is_finite(rest):
		push_warning("[platforms] not a path: at most %d points, loop one of %s, ease one of %s" % [MAX_POINTS, LOOPS,
			EASES])
		return {}
	var points: Array = []
	var turn := yaw
	for p: Variant in path:
		var at: Variant = p if p is Vector3 else (p as Dictionary).get("center") if p is Dictionary else null
		if not (at is Vector3 and (at as Vector3).is_finite()):
			push_warning("[platforms] not a path point: %s" % [p])
			return {}
		var spec: Dictionary = p if p is Dictionary else {}
		turn = float(spec.get("yaw", turn))
		var seconds := float(spec.get("time", leg))
		var stay := float(spec.get("wait", rest))
		if not is_finite(turn) or not is_finite(seconds) or not is_finite(stay):
			push_warning("[platforms] not a path point: %s" % [p])
			return {}
		points.append([at, turn, maxf(seconds, MIN_LEG), maxf(stay, 0.0)])
	var knots := _knots(points, str(mode))
	return {"knots": knots, "total": float(knots[-1][0]), "cycle": str(mode) != "once", "smooth": ease_name == "smooth"}


## The knots of one cycle: the path stands at a point between two knots of the same place.
static func _knots(points: Array, mode: String) -> Array:
	var order: Array[int] = []
	for i in points.size():
		order.append(i)
	if mode == "pingpong":
		for i in range(points.size() - 2, -1, -1):
			order.append(i)
	elif mode == "loop" and points.size() > 1:
		order.append(0)
	var out: Array = []
	var t := 0.0
	var turn := float(points[0][1])
	for n in order.size():
		var p: Array = points[order[n]]
		if n > 0:
			# The leg into a point takes that point's time; there and back takes the same both ways.
			var back := n >= points.size() and mode == "pingpong"
			t += float(points[order[n - 1]][2] if back else p[2])
			# Back to the start of a loop it turns the shorter way; a spin is told by the points.
			turn = turn + angle_difference(turn, p[1]) if mode == "loop" and n == points.size() else float(p[1])
		out.append([t, p[0], turn])
		# The stay at the point; the last one of a cycle is the first of the next.
		if float(p[3]) > 0.0 and not (n == order.size() - 1 and mode != "once"):
			t += float(p[3])
			out.append([t, p[0], turn])
	return out


## [center, yaw] after `t` seconds on the path; before its start it stands at the first point.
static func pose(spec: Dictionary, t: float) -> Array:
	if spec.has("func"):
		return _called(spec, maxf(t, 0.0))
	var knots: Array = spec.knots
	var total := float(spec.total)
	if total <= 0.0 or t <= 0.0:
		return [knots[0][1], knots[0][2]]
	t = fposmod(t, total) if spec.cycle else minf(t, total)
	var i := 1
	while i < knots.size() - 1 and float(knots[i][0]) < t:
		i += 1
	var a: Array = knots[i - 1]
	var b: Array = knots[i]
	var k := clampf((t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.000001), 0.0, 1.0)
	if spec.smooth:
		k = k * k * (3.0 - 2.0 * k)
	return [(a[1] as Vector3).lerp(b[1], k), lerpf(a[2], b[2], k)]


static func _called(spec: Dictionary, t: float) -> Array:
	var fn: Variant = Content.platform_paths.get(spec.func)
	var out: Variant = (fn as Callable).call(t, spec.args) if fn is Callable and (fn as Callable).is_valid() else null
	var center: Variant = spec.center
	var yaw := float(spec.yaw)
	if out is Vector3:
		center = out
	elif out is Array and (out as Array).size() == 2:
		center = out[0]
		yaw = float(out[1])
	elif out is Dictionary:
		center = (out as Dictionary).get("center", center)
		yaw = float((out as Dictionary).get("yaw", yaw))
	if not (center is Vector3 and (center as Vector3).is_finite()) or not is_finite(yaw):
		return [spec.center, spec.yaw]
	return [center, yaw]
