extends TrailerShot
## As it is played: the Walker shoots its way through a crowd, shells it and brings the slam down on it.

const HOME := Vector2(-20.0, 0.0)
const WAY := Vector2(-0.976, 0.218)
const ITEMS := {"power_cell": 2, "targeting_module": 1, "armor_plate": 2, "lucky_chip": 1, "overload_coil": 1, "nanobots": 1,
	"reflex_booster": 2, "combat_stimulant": 1, "executioner_eye": 1}


func _init() -> void:
	preroll = 7.0
	length = 13.0
	run_time = 158.0
	numbers = true
	played = true


func begin(w: World) -> void:
	place(w, "KORA", HOME)
	place(w, "ASH", HOME + Vector2(7.0, 11.0))
	place(w, "VOLT", HOME + Vector2(7.0, -12.0))
	place(w, "MIRA", HOME + Vector2(13.0, 5.0))
	stage.outfit(w, who(w, "KORA"), who(w, "KORA").items.merged(ITEMS))
	for p: Player in w.players.values():
		p.gold = 118.0
		p.hp = p.stats["max_health"] * 0.8
	crowd(w, {"spider": 130, "golem": 6}, HOME, 18.0, 58.0, WAY.angle(), 1.2)


func direct(w: World, _t: float) -> void:
	spare(w, 0.35)


func input(p: Player, t: float, delta: float) -> Array:
	if t < -0.4:
		return frame(p, Vector2.ZERO, yaw_of(WAY), -0.05)
	if p.player_name != "KORA":
		return fight(p, t, delta) if t > 3.0 else frame(p)
	var foe := prey(p)
	if foe == Vector3.INF:
		return frame(p)
	var see := turn(p, foe, delta, 6.0)
	var pressed: Array = [ability("twin_guns")]
	var way := WAY.orthogonal() * sin(t * 0.8) - WAY * 0.35
	if absf(t - 1.8) < 0.05 or absf(t - 5.2) < 0.05:
		pressed = [turret("rail"), ability("twin_guns")]
	if t > 2.7 and t < 3.9:
		see = turn(p, on_ground(p.world, Vector2(p.position.x, p.position.z) + WAY * 19.0, 0.3), delta, 9.0)
		pressed = [turret("mortar"), ability("twin_guns")] if t > 3.2 and t < 3.3 else []
	if t > 6.2:
		way = WAY * (0.8 if t < 7.6 else 0.2) + WAY.orthogonal() * sin(t * 0.7) * 0.7
	if absf(t - 7.6) < 0.05:
		pressed = [ability("stomp"), turret("rotary")]
	return frame(p, stick(way.limit_length(1.0), see.x), see.x, see.y, 0, pressed)
