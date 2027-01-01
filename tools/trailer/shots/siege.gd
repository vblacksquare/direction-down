extends TrailerShot
## The squad on top of a rock, and spiders come up its walls from every side.

var place_at := Vector2(36.0, 63.6)
var top := 0.0


func _init() -> void:
	preroll = 6.0
	length = 8.0


func begin(w: World) -> void:
	var met := wall(w, Vector3(place_at.x, 90.0, place_at.y), Vector3(place_at.x, -20.0, place_at.y))
	top = met[0].y
	print("[siege] top %.1f over ground %.1f" % [top, on_ground(w, place_at + Vector2(12.0, 0.0)).y])
	place_top(w, "ASH", 0.5)
	place_top(w, "VOLT", -0.5)
	var y := on_ground(w, place_at + Vector2(12.0, 0.0)).y
	hang(w, "KORA", Vector3(60.0, y + 17.0, place_at.y), Vector3(place_at.x, y + 17.0, place_at.y))
	hang(w, "MIRA", Vector3(60.0, y + 21.0, place_at.y - 0.4), Vector3(place_at.x, y + 21.0, place_at.y - 0.4))
	crowd(w, {"spider": 260}, place_at, 9.0, 44.0)


func place_top(w: World, name: String, off: float) -> void:
	who(w, name).teleport(Vector3(place_at.x, top + 0.3, place_at.y + off))


func input(p: Player, t: float, delta: float) -> Array:
	if p.character != "hex":
		return frame(p)
	if t < -4.0:
		return frame(p, Vector2(0.0, -1.0), yaw_of(Vector2(-1.0, 0.0)), 0.0)
	var foe := prey(p, 4.0)
	if foe == Vector3.INF or t < -0.5:
		return frame(p)
	var see := turn(p, foe, delta)
	var beat := fmod(t + (0.8 if p.player_name == "MIRA" else 0.0), 1.6)
	return frame(p, Vector2.ZERO, see.x, see.y, 0, [turret("rail"), ability("twin_guns")] if beat < 0.1 else [ability("twin_guns")])


func film(w: World, t: float, _delta: float) -> void:
	var met := wall(w, Vector3(place_at.x, 90.0, place_at.y), Vector3(place_at.x, -20.0, place_at.y))
	var y: float = met[0].y
	if int(t * 60.0) % 60 == 0:
		var high := 0
		for s: int in w.enemy_view.cur:
			if (w.enemy_view.cur[s][2] as Vector3).y > on_ground(w, place_at + Vector2(12.0, 0.0)).y + 2.5:
				high += 1
		print("[siege] %.0f: %d of %d are up" % [t, high, w.enemy_view.cur.size()])
	var a := -0.25 + t * 0.09
	var far := lerpf(19.0, 24.0, clampf(t / length, 0.0, 1.0))
	var g := on_ground(w, place_at + Vector2.from_angle(a) * far).y
	aim(Vector3(place_at.x + cos(a) * far, g + lerpf(2.6, 8.0, clampf(t / length, 0.0, 1.0)), place_at.y + sin(a) * far), Vector3(place_at.x, g + lerpf(8.5, 14.5, smoothstep(0.5, length, t)), place_at.y), 64.0)
	sway(t, 0.005)
