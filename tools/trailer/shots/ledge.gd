extends TrailerShot
## Half-way up a rock: spiders come over the edge of the ledge the spearmen stand on, walkers fire from the wall above.

const ROCK := Vector2(36.0, 63.6)

var low := 0.0


func _init() -> void:
	preroll = 5.0
	length = 6.0


func begin(w: World) -> void:
	low = on_ground(w, ROCK + Vector2(12.0, 0.0)).y
	place_on_ledge(w, "ASH", -0.35)
	place_on_ledge(w, "VOLT", 0.45)
	hang(w, "KORA", Vector3(60.0, low + 15.5, ROCK.y - 0.6), Vector3(ROCK.x, low + 15.5, ROCK.y - 0.6))
	hang(w, "MIRA", Vector3(60.0, low + 19.0, ROCK.y + 0.4), Vector3(ROCK.x, low + 19.0, ROCK.y + 0.4))
	crowd(w, {"spider": 260}, ROCK, 9.0, 40.0)


## The highest flat step that sticks out on this side.
func place_on_ledge(w: World, name: String, angle: float) -> void:
	for i in 60:
		var at := ROCK + Vector2.from_angle(angle) * (6.0 - i * 0.08)
		var met := wall(w, Vector3(at.x, low + 40.0, at.y), Vector3(at.x, low - 2.0, at.y))
		if not met.is_empty() and met[0].y > low + 7.0 and met[1].y > 0.8:
			print("[ledge] %s stands %.1f over the ground, %.1f from the middle" % [name, met[0].y - low, at.distance_to(ROCK)])
			at = ROCK + Vector2.from_angle(angle) * (6.0 - i * 0.08 - 0.45)
			who(w, name).teleport(Vector3(at.x, met[0].y + 0.1, at.y))
			return
	printerr("[ledge] nowhere for %s" % name)


func input(p: Player, t: float, delta: float) -> Array:
	if p.character == "walker" and t < -4.0:
		return frame(p, Vector2(0.0, -1.0), yaw_of(Vector2(-1.0, 0.0)), 0.0)
	return fight(p, t, delta) if t > -1.0 else frame(p)


func film(w: World, t: float, _delta: float) -> void:
	low = on_ground(w, ROCK + Vector2(12.0, 0.0)).y
	var k: float = curve([[0.0, 0.0], [length, 1.0]], t)
	var a := lerpf(-0.75, 0.15, k)
	var far := lerpf(15.0, 12.0, k)
	aim(Vector3(ROCK.x + cos(a) * far, low + lerpf(4.0, 12.5, k), ROCK.y + sin(a) * far), Vector3(ROCK.x + 1.0, low + lerpf(9.0, 10.5, k), ROCK.y), 62.0)
	sway(t, 0.005)
