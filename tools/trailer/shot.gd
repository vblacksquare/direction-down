class_name TrailerShot
extends RefCounted
## One shot of the trailer: who plays, what comes at them and where the camera goes. Shots override what they need.

## The Trailer autoload.
var stage: Node
var rng := RandomNumberGenerator.new()
## Seconds the scene stands ready before the shot: grass grows in, the crowd gets moving. Cut off.
var preroll := 3.0
var length := 5.0
## Where the run's clock stands (the sky, the weather, the threat go by it).
var run_time := 30.0
var weather := "clear"
var numbers := false
## Shown as it is played: the game's own camera and interface, real cooldowns, mana and damage.
var played := false
var _springs := {}


## Server, once, at tick 0.
func begin(_w: World) -> void:
	pass


## Server, every tick. t < 0 is the preroll.
func direct(_w: World, _t: float) -> void:
	pass


## The input frame of a player: [seq, right, back, yaw, pitch, buttons, pressed abilities].
func input(p: Player, _t: float, _delta: float) -> Array:
	return frame(p)


## How fast the game's time runs, 0.02 to 1.
func speed(_t: float) -> float:
	return 1.0


## Round where the plants are laid out at once.
func scenery(w: World) -> Vector3:
	return w.local_player.position


## The filming client, once before the first frame and then every frame.
func film_begin(_w: World) -> void:
	pass


func film(_w: World, _t: float, _delta: float) -> void:
	pass


# --- Tools -----------------------------------------------------------------------

## The yaw and the pitch with which a player's sight lies on a point.
func sight(p: Player, target: Vector3) -> Vector2:
	var from := shoulder(p, p.yaw)
	from = shoulder(p, PlayerMotor.yaw_to(from, target))
	var to := target - from
	return Vector2(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))


func shoulder(p: Player, yaw: float) -> Vector3:
	return SurfaceWalk.eye(p.position, yaw, 1.0, p.motor) if SurfaceWalk.can(p.stats) else PlayerMotor.aim_origin(p.position, yaw)


## The nearest enemy as this player's client sees it, no nearer than `least`: its middle, or INF.
func prey(p: Player, least := 0.0, most := 70.0) -> Vector3:
	var out := Vector3.INF
	for slot: int in p.world.enemy_view.cur:
		var at: Variant = p.world.enemy_view.centre_of(slot)
		if at == null:
			continue
		var d := p.position.distance_to(at)
		if d < most and d > least:
			most = d
			out = at
	return out


## Turns a player's sight to a point without a jerk: [yaw, pitch].
func turn(p: Player, target: Vector3, delta: float, pull := 9.0) -> Vector2:
	var to := sight(p, target)
	var k := minf(delta * pull, 1.0)
	return Vector2(lerp_angle(p.yaw, to.x, k), lerpf(p.pitch, to.y, k))


## Fights whatever is near, from where it stands: `post` is kept to. Spearmen throw lightning and spears, walkers fire.
func fight(p: Player, t: float, delta: float, post := Vector2.INF, least := 0.0) -> Array:
	var foe := prey(p, least)
	var pressed: Array = []
	var see := Vector2(p.yaw, p.pitch)
	if foe != Vector3.INF:
		see = turn(p, foe, delta)
		var off := sight(p, foe)
		if absf(angle_difference(see.x, off.x)) < 0.15:
			var beat := fmod(t + p.peer_id % 7 * 0.21, 3.0)
			if p.character == "hex":
				pressed.append_array([turret("rail"), ability("twin_guns")] if beat < 0.1 else [ability("twin_guns")])
			elif beat < 0.5:
				pressed.append(ability("spear_throw"))
			elif fmod(beat, 0.6) < 0.1:
				pressed.append(ability("hand_bolt"))
	var move := Vector2.ZERO
	if post != Vector2.INF:
		var home := post - Vector2(p.position.x, p.position.z)
		if home.length() > 1.2:
			var way := Basis(Vector3.UP, -see.x) * Vector3(home.x, 0.0, home.y).normalized()
			move = Vector2(way.x, way.z)
	var buttons := NetConst.BTN_RELOAD if p.character != "hex" and fmod(t + p.peer_id % 5 * 0.3, 1.5) < 0.05 else 0
	return frame(p, move, see.x, see.y, buttons, pressed)


## Server, every tick of a played shot: hurt, but nobody falls.
func spare(w: World, least := 0.3) -> void:
	for p: Player in w.players.values():
		p.hp = maxf(p.hp, p.stats["max_health"] * least)


## A push of the stick towards a direction of the world, for a player who looks along `yaw`.
static func stick(way: Vector2, yaw: float) -> Vector2:
	var local := Basis(Vector3.UP, -yaw) * Vector3(way.x, 0.0, way.y)
	return Vector2(local.x, local.z)


## Input that runs to a point (sprinting), looking where it runs.
func run_to(p: Player, to: Vector2, delta: float, buttons := NetConst.BTN_SPRINT) -> Array:
	var way := to - Vector2(p.position.x, p.position.z)
	if way.length() < 0.8:
		return frame(p)
	return frame(p, Vector2(0.0, -1.0), lerp_angle(p.yaw, yaw_of(way), minf(delta * 8.0, 1.0)), 0.0, buttons)


## A crowd of `kinds` ({kind: count}) scattered over a ring sector round `middle`.
func crowd(w: World, kinds: Dictionary, middle: Vector2, from: float, to: float, angle := 0.0, spread := TAU) -> void:
	for kind: String in kinds:
		for i: int in kinds[kind]:
			var a := angle + rng.randf_range(-0.5, 0.5) * spread
			spawn(w, kind, middle + Vector2.from_angle(a) * rng.randf_range(from, to))


## The spear of this player that is in the air or stuck, as the client draws it; null: none.
func spear(w: World, name: String) -> ThrownView.Weapon:
	for s: ThrownView.Weapon in w.thrown_view._weapons:
		if is_instance_valid(s.player) and s.player.player_name == name:
			return s
	return null

func frame(p: Player, move := Vector2.ZERO, yaw := NAN, pitch := NAN, buttons := 0, pressed: Array = []) -> Array:
	return [p.seq, move.x, move.y, p.yaw if is_nan(yaw) else wrapf(yaw, -PI, PI), p.pitch if is_nan(pitch) else pitch, buttons, pressed, p._view_tick()]


func who(w: World, name: String) -> Player:
	for p: Player in w.players.values():
		if p.player_name == name:
			return p
	return null


func place(w: World, name: String, at: Vector2, lift := 0.05) -> void:
	who(w, name).teleport(on_ground(w, at, lift))


func on_ground(w: World, at: Vector2, lift := 0.0) -> Vector3:
	return Vector3(at.x, w.level.height_at(at.x, at.y) + lift, at.y)


func spawn(w: World, kind: String, at: Vector2, lift := 0.3) -> int:
	return w.enemies.spawn(kind, on_ground(w, at, lift), {}, 1.0)


## Where a line from one point to another meets the walls of the level: [point, normal], or [].
func wall(w: World, from: Vector3, to: Vector3) -> Array:
	var hit := w.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
	return [hit.position, hit.normal] if not hit.is_empty() else []


## Hangs a walker on the wall that the line meets; it holds on once its player runs into it.
func hang(w: World, name: String, from: Vector3, to: Vector3) -> void:
	var met := wall(w, from, to)
	if met.is_empty():
		printerr("[trailer] no wall for %s" % name)
		return
	who(w, name).teleport(met[0] + met[1] * 0.75 - Vector3.UP * SurfaceWalk.RIDE)
	print("[trailer] %s hangs at %s, normal %s" % [name, met[0], met[1]])


func ability(id: String) -> int:
	return Abilities.index_of(id)


## Hex's ultimate with this turret: "rotary", "rail" or "mortar".
func turret(id: String) -> int:
	var names := (Content.abilities.overrun as AbilityDef).choices.map(func(c: Dictionary) -> String: return c.id)
	return Abilities.chosen("overrun", names.find(id))


static func yaw_of(dir: Vector2) -> float:
	return atan2(-dir.x, -dir.y)


## Points the camera from `at` to `look`; `roll` in radians.
func aim(at: Vector3, look: Vector3, fov := 50.0, roll := 0.0) -> void:
	var c: Camera3D = stage.cam
	c.global_transform = Transform3D(Basis.IDENTITY, at).looking_at(look)
	c.rotate_object_local(Vector3.BACK, roll)
	c.fov = fov


## `to`, followed by a spring: the same name keeps its state from frame to frame.
func ease_to(name: String, to: Vector3, delta: float, pull := 8.0) -> Vector3:
	if not _springs.has(name) or (_springs[name][0] as Vector3).distance_to(to) > 15.0:
		_springs[name] = [to, Vector3.ZERO]
	var s: Array = _springs[name]
	s[1] += ((to - s[0]) * pull * pull - s[1] * 2.0 * pull) * delta
	s[0] += s[1] * delta
	return s[0]


## A smooth curve through keys [time, value], values of any kind that adds and scales.
static func curve(keys: Array, t: float) -> Variant:
	var i := 0
	while i < keys.size() - 2 and t >= keys[i + 1][0]:
		i += 1
	var k: Array = []
	for j in range(i - 1, i + 3):
		k.append(keys[clampi(j, 0, keys.size() - 1)])
	var t1: float = k[1][0]
	var t2: float = k[2][0]
	var h := t2 - t1
	var p1: Variant = k[1][1]
	var p2: Variant = k[2][1]
	if h <= 0.0:
		return p2
	var m1: Variant = (p2 - k[0][1]) / maxf(t2 - float(k[0][0]), 0.001) * h
	var m2: Variant = (k[3][1] - p1) / maxf(float(k[3][0]) - t1, 0.001) * h
	var u := clampf((t - t1) / h, 0.0, 1.0)
	return p1 * (2.0 * u * u * u - 3.0 * u * u + 1.0) + m1 * (u * u * u - 2.0 * u * u + u) \
		+ p2 * (-2.0 * u * u * u + 3.0 * u * u) + m2 * (u * u * u - u * u)


## A breath of a hand-held camera, on top of the pose just set.
func sway(t: float, amount := 0.004) -> void:
	var c: Camera3D = stage.cam
	c.basis *= Basis.from_euler(Vector3(sin(t * 0.9) + 0.5 * sin(t * 2.1), sin(t * 0.7 + 1.0) + 0.5 * sin(t * 1.7), 0.6 * sin(t * 0.6)) * amount)
