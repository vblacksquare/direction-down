extends TrailerShot
## A spear held back until it glows, let go, and the camera flies behind it through a pack of spiders into a golem.

const HOME := Vector2(-14.0, 14.0)
const WAY := Vector2(-0.94, 0.33)
const LET_GO := 1.3
var _flown := false
var _hit_at := -1.0
var _last := Vector3.ZERO
var _dir := Vector3.FORWARD


func _init() -> void:
	preroll = 1.5
	length = 3.6


func begin(w: World) -> void:
	place(w, "ASH", HOME)
	place(w, "KORA", HOME + Vector2(12.0, -14.0))
	place(w, "VOLT", HOME + Vector2(16.0, -8.0))
	place(w, "MIRA", HOME + Vector2(16.0, 12.0))
	var side := WAY.orthogonal()
	for i in 6:
		spawn(w, "spider", HOME + WAY * (17.0 + i * 4.0) + side * rng.randf_range(-0.2, 0.2))
	spawn(w, "golem", HOME + WAY * 44.0)
	for i in 60:
		var far := rng.randf_range(22.0, 60.0)
		var off := rng.randf_range(2.2, 16.0) * (1.0 if i % 2 else -1.0)
		spawn(w, "spider" if i % 9 else "golem", HOME + WAY * far + side * off)


func input(p: Player, t: float, delta: float) -> Array:
	if p.player_name != "ASH":
		return frame(p)
	var at := HOME + WAY * 27.0
	var see := sight(p, Vector3(at.x, p.world.level.height_at(at.x, at.y) + 0.75, at.y))
	return frame(p, Vector2.ZERO, see.x, see.y, 0, [ability("spear_throw")] if t > -0.1 and t < LET_GO else [])


func speed(t: float) -> float:
	var out := LET_GO + 0.1
	return curve([[0.0, 0.8], [out - 0.15, 0.6], [out, 0.18], [out + 0.5, 0.18], [out + 0.62, 0.4], [out + 1.0, 0.7], [out + 1.6, 1.0]], t)


func film(w: World, t: float, delta: float) -> void:
	var p := who(w, "ASH")
	var way := Vector3(WAY.x, 0.0, WAY.y)
	var side := way.cross(Vector3.UP)
	var head := p.render_cur + Vector3.UP * 1.5
	var s := spear(w, "ASH")
	if s == null or s.phase == ThrownView.Phase.FLY and s.flown < 0.004:
		# From the front past the glowing point round to his shoulder.
		var a: float = curve([[0.0, 1.2], [0.7, 1.9], [LET_GO + 0.1, 2.75]], t)
		var r: float = curve([[0.0, 2.1], [LET_GO + 0.1, 2.3]], t)
		var at := head + (way * cos(a) + side * sin(a)) * r + Vector3.UP * lerpf(-0.5, 0.35, clampf(t / LET_GO, 0.0, 1.0))
		_last = at
		aim(at, head + way * lerpf(0.2, 4.0, clampf(t / LET_GO, 0.0, 1.0)) + Vector3.UP * 0.1, 52.0)
		return
	if s.phase == ThrownView.Phase.FLY:
		_dir = s.dir
	elif _hit_at < 0.0:
		_hit_at = t
	var gone := t - _hit_at if _hit_at >= 0.0 else 0.0
	var back := 2.9 + gone * 3.5
	var turn_by := 0.62 + gone * 0.7
	var off := (-_dir * cos(turn_by) + _dir.cross(Vector3.UP) * sin(turn_by)) * back + Vector3.UP * (0.75 + gone * 1.1)
	var want := s.pos + off
	_last = _last.lerp(want, 1.0 - exp(-delta * 60.0)) if delta > 0.0 else want
	var c: Camera3D = stage.cam
	aim(_last, s.pos + _dir * lerpf(3.0, 0.0, clampf(gone * 4.0, 0.0, 1.0)), 66.0, 0.06)
