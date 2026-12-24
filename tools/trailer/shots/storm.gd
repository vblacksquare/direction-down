extends TrailerShot
## Night of a storm: they stand back to back, and it comes from everywhere.

const HOME := Vector2(-14.0, 4.0)


func _init() -> void:
	preroll = 3.0
	length = 10.0
	weather = "storm"


func begin(w: World) -> void:
	for i in 4:
		place(w, ["VOLT", "KORA", "ASH", "MIRA"][i], HOME + Vector2.from_angle(i * TAU / 4.0 + 0.4) * 2.6)
	crowd(w, {"spider": 420, "golem": 14, "wisp": 5, "army_bulwark": 10, "army_stinger": 8}, HOME, 20.0, 62.0)
	for i in 9:
		var at := HOME + Vector2.from_angle(i * TAU / 9.0) * 22.0
		w.enemies.spawn("golem" if i % 3 == 0 else "spider", on_ground(w, at, 0.3), {}, 1.0, ["fiery", "shielded", "fast"][i % 3])


func input(p: Player, t: float, delta: float) -> Array:
	var out := fight(p, t, delta)
	if t > 1.0 and p.player_name == "KORA" and t < 1.1 or t > 5.5 and p.player_name == "MIRA" and t < 5.6:
		out[NetConst.F_ABILITIES] = [ability("overrun")]
	if t > 3.0 and p.player_name == "ASH" and t < 3.1 or t > 7.4 and p.player_name == "VOLT" and t < 7.5:
		out[NetConst.F_ABILITIES] = [ability("ghost_grasp")]
	return out


func film(w: World, t: float, _delta: float) -> void:
	var mid := on_ground(w, HOME)
	var a := 0.2 + t * 0.32
	var r: float = curve([[0.0, 6.5], [4.0, 11.0], [length, 17.0]], t)
	aim(mid + Vector3(cos(a) * r, float(curve([[0.0, 1.5], [4.0, 3.4], [length, 7.5]], t)), sin(a) * r), mid + Vector3.UP * 1.6, 62.0)
	sway(t, 0.007)
