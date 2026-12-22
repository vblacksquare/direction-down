extends Node
## The showcase film: a real match (a server and four clients) played by a script and shot by one flying
## camera, in a single take. record.sh runs it on a copy of the game (prepare.sh) where this is an autoload.
##
## Every process waits for the others after each physics tick (_step_together), so the film stays smooth
## however long a frame takes to draw. show_time() is the film's time in all of them, seconds.

const SQUAD: Array[String] = ["ASH", "KORA", "VOLT", "MIRA"]
## Ticks the world stands ready before the film starts: grass grows in, the steam rises.
const PREROLL := 180
const LENGTH := 90.0

## The way of the hero (x, z): across the spawn's paving, over the river, under the ring gate.
const PATH: Array[Vector2] = [Vector2(13, 7.8), Vector2(-60, -36), Vector2(-98, -68), Vector2(-109, -98), Vector2(-110, -127)]
## Where the others go beside him, metres right and ahead of his way.
const FORMATION := {"ASH": Vector2(0, 0), "KORA": Vector2(-2.4, -1.3), "VOLT": Vector2(2.3, -1.7), "MIRA": Vector2(4.6, -3.2)}
## Where each holds the ground in the fight, off the end of the path (x, z).
const POSTS := {"ASH": Vector2(0, 0), "KORA": Vector2(-6, 2), "VOLT": Vector2(6, 1), "MIRA": Vector2(1, 7)}
## The last stand: from STAND_AT they fall back up the stair of the ring's western pillar (its foot, its head) to
## the ledge four metres up, a metre wide, where each has his place (x, z). The horde has to climb.
const STAND_AT := 50.2
const STAIR: Array[Vector2] = [Vector2(-130.0, -123.5), Vector2(-130.0, -113.6)]
const LEDGE := {"ASH": Vector2(-128.3, -112.5), "KORA": Vector2(-131.4, -112.5), "VOLT": Vector2(-126.6, -112.5), "MIRA": Vector2(-129.9, -112.5)}
const LEDGE_Y := 2.8
const RUN_AT := 6.4
## When a jump starts; crouch is held from then on for this long: he lands into a slide.
const SLIDES: Array[Vector2] = [Vector2(6.9, 3.4), Vector2(19.8, 2.4)]
const JUMPS: Array[float] = [14.9]
const DASHES: Array[float] = [16.1]
## When the hero goes to open the chest by the gate.
const CHEST_AT := 44.5
## The near edge (z) of the step under the ring.
const GATE_SILL := -107.5

var tick := -1
var film: Node
var _role := ""
var _port := 0
var _listener: TCPServer
var _peers: Array[StreamPeerTCP] = []
var _link: StreamPeerTCP
var _rng := RandomNumberGenerator.new()
var _waves := [
	# time, kind, count, x spread, z of the middle, z spread, x of the middle
	[13.5, "spider", 70, 40.0, -166.0, 14.0, -110.0],
	[15.0, "spider", 150, 62.0, -192.0, 18.0, -110.0],
	[27.0, "spider", 60, 50.0, -172.0, 10.0, -110.0],
	[36.0, "wisp", 2, 30.0, -152.0, 8.0, -110.0],
	# Late: a golem's boulder glows white and up close covers half the frame.
	[70.0, "golem", 5, 40.0, -160.0, 6.0, -115.0],
]
## The horde closes in from all round HORDE_ON: from, to (s), spiders a second; no more than HORDE_MOST at once.
const HORDE := Vector3(36.0, 74.0, 48.0)
const HORDE_ON := Vector2(-120.0, -117.0)
const HORDE_MOST := 850
var _horde_due := 0.0
## Next moment each player may throw a bolt; its aim now.
var _bolt_at := 0.0
## How fast he is turning in the fight, radians a second.
var _turn_speed := 0.0
var _way := 0
## Physics ticks spent waiting for the match.
var _waited := 0
## On the way to the ledge: 0 to the stair's foot, 1 up it, 2 there.
var _climbed := 0


func _ready() -> void:
	if not Net.has_arg("showcase"):
		set_physics_process(false)
		return
	process_physics_priority = 1000
	_port = int(Net.arg("showcase"))
	_role = "server" if Net.has_arg("server") else Net.arg("name")
	_rng.seed = hash(_role)
	seed(hash(_role))
	if _role == "server":
		_listener = TCPServer.new()
		_listener.listen(_port, "127.0.0.1")
	elif Net.has_arg("film"):
		film = load("res://tools/showcase/film.gd").new()
		add_child(film)


func show_time() -> float:
	return (tick - PREROLL) / 60.0


func world() -> World:
	var main := get_tree().root.get_node_or_null("Main")
	return main.get("world") if main else null


func _physics_process(_delta: float) -> void:
	if _role == "server":
		_serve()
	else:
		_follow()


# --- Lockstep ------------------------------------------------------------------

func _serve() -> void:
	if _peers.size() < SQUAD.size():
		while _listener.is_connection_available():
			var c := _listener.take_connection()
			c.set_no_delay(true)
			_peers.append(c)
		if _peers.size() < SQUAD.size():
			return
		Engine.max_fps = 0
	for c in _peers:
		if not _wait(c, 1):
			get_tree().quit()
			return
		c.get_u8()
	tick += 1
	_direct()
	for c in _peers:
		c.put_32(tick)
	if show_time() > LENGTH + 0.5:
		get_tree().quit()


func _follow() -> void:
	if _link == null:
		var w := world()
		if w == null or w.local_player == null or w.players.size() < SQUAD.size():
			_waited += 1
			if _waited > 3600:
				printerr("[showcase] %s never got into the match" % _role)
				get_tree().quit(1)
			return
		_link = StreamPeerTCP.new()
		_link.connect_to_host("127.0.0.1", _port)
		while _link.get_status() == StreamPeerTCP.STATUS_CONNECTING:
			OS.delay_usec(200)
			_link.poll()
		_link.set_no_delay(true)
	_link.put_u8(1)
	if not _wait(_link, 4):
		get_tree().quit()
		return
	tick = _link.get_32()
	if show_time() >= LENGTH:
		get_tree().quit()


func _wait(c: StreamPeerTCP, bytes: int) -> bool:
	while c.get_available_bytes() < bytes:
		c.poll()
		if c.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return false
		OS.delay_usec(40)
	return true


# --- The server: where everyone starts and what comes at them -------------------------

func _direct() -> void:
	var w := world()
	var t := show_time()
	if tick == 0:
		# The run starts with the film, not with the time it took everyone to load.
		w.run_time = 0.0
		for p: Player in w.players.values():
			var at := start_of(p.player_name)
			p.teleport(Vector3(at.x, w.level.height_at(at.x, at.y) + 0.05, at.y))
	for p: Player in w.players.values():
		p.hp = maxf(p.hp, float(p.stats["max_health"]) * 0.62)
	for wave: Array in _waves:
		if wave[0] >= 0.0 and t >= wave[0]:
			wave[0] = -1.0
			for i in int(wave[2]):
				_spawn(w, wave[1], Vector2(wave[6] + _rng.randf_range(-1, 1) * wave[3], wave[4] + _rng.randf_range(-1, 1) * wave[5]))
	if t >= HORDE.x and t < HORDE.y:
		_horde_due += HORDE.z / 60.0
		while _horde_due >= 1.0:
			_horde_due -= 1.0
			if w.enemies.alive_count >= HORDE_MOST:
				continue
			var a := _rng.randf() * TAU
			_spawn(w, "spider", HORDE_ON + Vector2(cos(a), sin(a)) * _rng.randf_range(48.0, 62.0))
	# The wisps leave before the camera goes in among the horde: their fire would fill the picture.
	if t >= STAND_AT:
		for i in w.enemies.size:
			if w.enemies.alive[i] == 1 and w.enemies.defs[w.enemies.etype[i]].id == "wisp":
				w.enemies.kill(i)
	if tick % 120 == 0:
		_count(w, t)


## How the horde does, for the log: alive, up on something higher than a spider, and the highest.
func _count(w: World, t: float) -> void:
	var up := 0
	var top := 0.0
	for i in w.enemies.size:
		if w.enemies.alive[i] == 1 and w.enemies.defs[w.enemies.etype[i]].climbs:
			var p := w.enemies.pos[i]
			# Off the open ground round the gate, all of it below zero there.
			var h := p.y + 1.2
			if Vector2(p.x, p.z).distance_to(HORDE_ON) < 20.0 and h > 0.6:
				up += 1
				top = maxf(top, h)
	print("[horde] %.0f alive=%d up=%d top=%.1f" % [t, w.enemies.alive_count, up, top])


func _spawn(w: World, kind: String, at: Vector2) -> void:
	w.enemies.spawn(kind, Vector3(at.x, w.level.height_at(at.x, at.y) + (3.0 if kind == "wisp" else 0.3), at.y), {}, 1.0)


# --- The players -----------------------------------------------------------------

static func beside(who: String, on: Vector2, dir: Vector2) -> Vector2:
	var f: Vector2 = FORMATION[who]
	return on + Vector2(-dir.y, dir.x) * f.x + dir * f.y


static func start_of(who: String) -> Vector2:
	return beside(who, PATH[0], (PATH[1] - PATH[0]).normalized())


## Input frame of this process's player (Player._bot_input in the copy).
func input(p: Player, delta: float) -> Array:
	var t := show_time()
	var who := p.player_name
	var lag: float = {"ASH": 0.0, "KORA": 0.12, "VOLT": 0.2, "MIRA": 0.33}.get(who, 0.0)
	var at := Vector2(p.position.x, p.position.z)
	var start_dir := (PATH[1] - PATH[0]).normalized()
	if t < RUN_AT + lag:
		var yaw := atan2(-start_dir.x, -start_dir.y)
		return [p.seq, 0.0, 0.0, yaw, 0.0, 0, []]
	if t >= STAND_AT + lag:
		return _stand(p, who, at, delta)
	var goal := _next_point(who, at)
	if _way >= PATH.size():
		return _fight(p, who, at, delta)
	var want := atan2(-(goal - at).x, -(goal - at).y)
	var yaw := _turn(p.yaw, want, delta * 3.0)
	var buttons := NetConst.BTN_SPRINT
	var pressed: Array = []
	for s in SLIDES:
		var since := t - lag - s.x
		if since >= 0.0 and since < 0.034:
			buttons |= NetConst.BTN_JUMP
		if since >= 0.05 and since < s.y:
			buttons |= NetConst.BTN_CROUCH
	for j in JUMPS:
		if t - lag - j >= 0.0 and t - lag - j < 0.034:
			buttons |= NetConst.BTN_JUMP
	# Over the sill of the gate.
	if at.y < GATE_SILL + 3.6 and at.y > GATE_SILL + 0.5:
		buttons = (buttons | NetConst.BTN_JUMP) & ~NetConst.BTN_CROUCH
	for d in DASHES:
		if t - lag - d >= 0.0 and t - lag - d < 0.05:
			pressed.append(Abilities.index_of("dash"))
	return [p.seq, 0.0, -1.0, yaw, 0.0, buttons, pressed]


## The point of the path this player heads for, with his place beside the leader.
func _next_point(who: String, at: Vector2) -> Vector2:
	while _way < PATH.size():
		var dir := (PATH[_way] - PATH[maxi(_way - 1, 0)]).normalized() if _way > 0 else (PATH[1] - PATH[0]).normalized()
		var goal := beside(who, PATH[_way], dir)
		if _way > 0 and at.distance_to(goal) > 3.0 and (goal - at).dot(dir) > 0.0:
			return goal
		_way += 1
	return PATH[-1]


## Up the stair to his place on the ledge, and holds it.
func _stand(p: Player, who: String, at: Vector2, delta: float) -> Array:
	var up := p.position.y > LEDGE_Y - 0.3
	var goal: Vector2 = LEDGE[who]
	if up:
		_climbed = 2
	elif _climbed == 2:
		_climbed = 0
	if not up:
		goal = STAIR[_climbed]
		if _climbed == 0 and at.distance_to(goal) < 1.2:
			_climbed = 1
			goal = STAIR[1]
	var off := goal - at
	if not up or off.length() > 1.5:
		var want := atan2(-off.x, -off.y)
		var yaw := _swing(p.yaw, want, delta) if _climbed == 0 else _turn(p.yaw, want, delta * 9.0)
		var buttons := NetConst.BTN_SPRINT if not up and _climbed == 0 else 0
		# A step the stair is too steep for is jumped.
		if _climbed == 1 and Vector2(p.velocity.x, p.velocity.z).length() < 1.5 and Engine.get_physics_frames() % 12 == 0:
			buttons |= NetConst.BTN_JUMP
		return [p.seq, 0.0, -1.0, yaw, lerpf(p.pitch, -0.1, delta * 4.0), buttons, []]
	var frame := _fight(p, who, at, delta)
	# On a ledge a metre wide he only steps back to his place.
	var way := Basis(Vector3.UP, -float(frame[3])) * Vector3(off.x, 0.0, off.y)
	frame[1] = clampf(way.x * 1.5, -0.5, 0.5) if off.length() > 0.12 else 0.0
	frame[2] = clampf(way.z * 1.5, -0.5, 0.5) if off.length() > 0.12 else 0.0
	return frame


## Holds his post: the spear for what is close, the lightning for the rest.
func _fight(p: Player, who: String, at: Vector2, delta: float) -> Array:
	var t := show_time()
	var post: Vector2 = PATH[-1] + POSTS[who]
	var near: Vector3 = Vector3.INF
	var far: Vector3 = Vector3.INF
	var near_d := INF
	var far_score := INF
	var facing := Vector2(-sin(p.yaw), -cos(p.yaw))
	for id: int in p.world.enemy_view.cur:
		var e: Vector3 = p.world.enemy_view.cur[id][2]
		var to := Vector2(e.x, e.z) - at
		var d := to.length()
		# What he already faces first, so he doesn't spin.
		var score := d + (1.0 - facing.dot(to / maxf(d, 0.01))) * 1.4
		if score < near_d and absf(e.y - p.position.y) < 2.5:
			near_d = score
			near = e
		if d > 6.0 and d < 34.0 and score < far_score:
			far_score = score
			far = e
	var yaw := p.yaw
	var pitch := lerpf(p.pitch, -0.08, minf(delta * 5.0, 1.0))
	var pressed: Array = []
	var mv := Vector2.ZERO
	var home := post - at
	if who == "ASH" and t < STAND_AT and t > CHEST_AT and t < CHEST_AT + 4.0:
		var chest := p.world.nearest_closed_chest(p.position, 14.0)
		if not chest.is_empty() and p.gold >= World.chest_cost(chest.tier, p.world.difficulty):
			yaw = _swing(p.yaw, PlayerMotor.yaw_to(p.position, chest.pos), delta)
			var close := p.position.distance_to(chest.pos) < 1.9
			return [p.seq, 0.0, 0.0 if close else -1.0, yaw, lerpf(p.pitch, -0.2, delta * 3.0), NetConst.BTN_INTERACT if close and Engine.get_physics_frames() % 20 == 0 else 0, []]
	var reach := Vector2(near.x, near.z).distance_to(at) if near != Vector3.INF else INF
	var target := near if reach < 6.5 else far
	if target != Vector3.INF:
		var from := PlayerMotor.aim_origin(p.position, p.yaw)
		yaw = _swing(p.yaw, PlayerMotor.yaw_to(p.position if reach < 6.5 else from, target), delta)
		if reach >= 6.5:
			var flat := Vector2(target.x - from.x, target.z - from.z).length()
			pitch = lerpf(p.pitch, atan2(target.y + 0.4 - from.y, flat), minf(delta * 9.0, 1.0))
	else:
		yaw = _swing(p.yaw, 0.0, delta)
	if reach < 3.1:
		pressed.append(Abilities.index_of("spear_thrust"))
		mv = Vector2(0.0, -0.4)
	elif reach < 6.5 and home.length() < 5.0:
		mv = Vector2(0.0, -1.0)
	elif target != Vector3.INF and t >= _bolt_at and absf(angle_difference(yaw, PlayerMotor.yaw_to(PlayerMotor.aim_origin(p.position, p.yaw), target))) < 0.09:
		pressed.append(Abilities.index_of("hand_bolt"))
		_bolt_at = t + _rng.randf_range(0.6, 1.1)
	if home.length() > (5.0 if reach < 6.5 else 1.5):
		var way := Basis(Vector3.UP, -yaw) * Vector3(home.x, 0.0, home.y).normalized()
		mv = Vector2(way.x, way.z)
	return [p.seq, mv.x, mv.y, yaw, pitch, 0, pressed]


## Turns like a hand on the mouse: it speeds up and settles, never jerks (the player's camera shows it).
func _swing(from: float, to: float, delta: float) -> float:
	const PULL := 5.5
	_turn_speed += (angle_difference(from, to) * PULL * PULL - _turn_speed * 2.0 * PULL) * delta
	return wrapf(from + _turn_speed * delta, -PI, PI)


static func _turn(from: float, to: float, most: float) -> float:
	return wrapf(from + clampf(angle_difference(from, to), -most, most), -PI, PI)
