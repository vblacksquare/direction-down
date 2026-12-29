extends RefCounted
## Interest: the Pawnbroker's coins that are left lying on the ground, out of the craters of her axe and where her thrown
## ones miss. A coin grows while it lies: worth 1, after a while 2, at last 4. A hero who walks over one takes it, and it
## goes towards their debts (boss.gd). What nobody takes she calls back in: along a line from every coin to her feet,
## shown before it strikes, wider and harder for a grown one.
##
## The attack shape "pawn_collect"; its `values`: `coins`, [[right, ahead, level], ...] from where she stands, set by the
## server. What clients draw of the coins they read from the synced state "coins": id -> [place, level, called].

const SHAPE := "pawn_collect"
## Coins that lie at once, at most.
const MOST := 10
## Seconds after which a coin is worth more.
const GROWS := [7.0, 15.0]
## By level: what it pays, how large it lies (radius, metres), how wide the line is that it comes home along, and the
## damage a hero takes on that line on top of the attack's own.
const VALUE := [1, 2, 4]
const SIZE := [0.36, 0.48, 0.64]
const WIDE := [1.6, 2.3, 3.2]
const EXTRA := [0.0, 4.0, 10.0]
## How near, level, and how high above or below a hero has to be to take one.
const TAKE := 1.5
const HIGH := 2.2
## The lines end this far from her, metres for one of ordinary size.
const HOME := 2.2
## Coins nearer each other than this are not dropped twice.
const APART := 2.0

var _api: ModApi
var state: SyncedState
## Id -> {"at", "age", "level", "slot", "gen", "called": the id of the telegraph that fetches it, 0: none} (server).
var lying: Dictionary = {}
var _next := 0
## func(world: World, peer: int, value: int): a hero has taken a coin.
var taken := Callable()


func _init(api: ModApi) -> void:
	_api = api


func register() -> void:
	state = _api.synced("coins")
	_api.attack_shape({"id": SHAPE, "drape": true, "outline": outline, "aim": _aim, "strike": _come_home})
	_api.on("run.tick", func(ctx: Dictionary) -> void: _tick(ctx.world, ctx.delta))


## The polygon of the line each coin comes home along.
static func outline(t: Dictionary) -> Array:
	var out: Array = []
	for c: Array in t.values.get("coins", []):
		var strip := _strip(t, c)
		if not strip.is_empty():
			out.append(strip)
	return out


static func _strip(t: Dictionary, c: Array) -> PackedVector2Array:
	var from := Vector2(c[0], c[1])
	var home := HOME * float(t.get("size", 1.0))
	if from.length() <= home + 0.5:
		return PackedVector2Array()
	var to := from.normalized() * home
	var side := (to - from).normalized().orthogonal() * float(WIDE[int(c[2])]) * 0.5
	var back := (from - to).normalized() * float(SIZE[int(c[2])])
	return PackedVector2Array([from + back - side, from + back + side, to + side, to - side])


## The coins that the Pawnbroker in `slot` could call in now.
func of(slot: int) -> Array:
	return lying.keys().filter(func(id: int) -> bool: return lying[id].slot == slot and lying[id].called == 0)


## What lies of hers is worth, all told.
func worth(slot: int) -> int:
	var out := 0
	for id: int in of(slot):
		out += int(VALUE[lying[id].level])
	return out


## A coin of the Pawnbroker in `slot` comes to lie at `at`. Returns its id, 0 if there is no room.
func drop(world: World, slot: int, at: Vector3, level: int = 0) -> int:
	if slot < 0 or world.enemies.alive[slot] == 0 or lying.size() >= MOST:
		return 0
	at = world.level.clamp_inside(at)
	at.y = world.level.height_at(at.x, at.z)
	for id: int in lying:
		if Vector2(at.x - lying[id].at.x, at.z - lying[id].at.z).length() < APART:
			return 0
	_next += 1
	lying[_next] = {"at": at, "age": 0.0 if level == 0 else float(GROWS[level - 1]), "level": level, "slot": slot,
		"gen": int(world.enemies.gen[slot]), "called": 0}
	_tell(_next)
	return _next


## Takes away the coins of the Pawnbroker in `slot`, or all of them with -1.
func clear(slot: int = -1) -> void:
	for id: int in lying.keys():
		if slot < 0 or lying[id].slot == slot:
			_remove(id)


func forget() -> void:
	lying.clear()
	if state:
		state.clear()


func _remove(id: int) -> void:
	lying.erase(id)
	state.erase(str(id))


func _tell(id: int) -> void:
	var c: Dictionary = lying[id]
	state.set_value(str(id), [c.at, c.level, c.called != 0])


func _tick(world: World, dt: float) -> void:
	if lying.is_empty():
		return
	var heroes := world.alive_player_targets()
	for id: int in lying.keys():
		var c: Dictionary = lying.get(id, {})
		if c.is_empty():
			continue
		if world.enemies.alive[c.slot] == 0 or world.enemies.gen[c.slot] != c.gen:
			_remove(id)
			continue
		if c.called != 0:
			# Whatever was to fetch it is over without it.
			if not world.enemy_attacks.casts.any(func(x: Dictionary) -> bool: return x.telegraph.id == c.called):
				c.called = 0
				_tell(id)
			continue
		c.age += dt
		var level := 0
		for after: float in GROWS:
			if c.age >= after:
				level += 1
		if level != c.level:
			c.level = level
			_tell(id)
		for hero: Array in heroes:
			var peer: int = hero[0]
			var feet: Vector3 = hero[1]
			var size := world.size_of_player(peer)
			if Vector2(feet.x - c.at.x, feet.z - c.at.z).length() > TAKE * size or absf(feet.y - c.at.y) > HIGH * size \
					or world.scenes.shields(peer):
				continue
			var value := int(VALUE[c.level])
			world.push_event(["vfx", "pawn_taken", c.at, {"level": c.level}])
			_remove(id)
			if taken.is_valid():
				taken.call(world, peer, value)
			break


## The coins it calls are fixed as the telegraph appears, and nobody can take them any more.
func _aim(world: World, t: Dictionary) -> void:
	var slot := int(t.enemy)
	var from: Vector3 = t.points[0]
	var turn := Basis(Vector3.UP, float(t.yaw)).inverse()
	var coins: Array = []
	if slot >= 0 and not t.get("friendly", false):
		for id: int in of(slot):
			var d: Vector3 = turn * (lying[id].at - from)
			coins.append([d.x, -d.z, lying[id].level])
			lying[id].called = int(t.id)
			_tell(id)
	t.values.coins = coins


## The blow has landed: the coins are home, and who stood in the way of a grown one takes more.
func _come_home(world: World, t: Dictionary, slot: int) -> void:
	var from: Vector3 = t.points[0]
	if slot >= 0 and not t.get("friendly", false):
		for hero: Array in world.alive_player_targets():
			var peer: int = hero[0]
			var feet: Vector3 = hero[1]
			if absf(feet.y - world.level.ground_along(from, feet.x, feet.z)) > EnemyAttacks.REACH_Y:
				continue
			var level := -1
			var d := Basis(Vector3.UP, float(t.yaw)).inverse() * (feet - from)
			for c: Array in t.values.get("coins", []):
				var strip := _strip(t, c)
				if int(c[2]) > level and not strip.is_empty() and _touches(strip, Vector2(d.x, -d.z), 0.4 * world.size_of_player(peer)):
					level = int(c[2])
			if level > 0:
				Combat.deal(world, {"kind": "enemy", "id": slot}, {"kind": "player", "id": peer}, float(EXTRA[level]), "physical",
					1.0, {"enemy_attack": "pawn_collect"})
	for id: int in lying.keys():
		if lying[id].called == int(t.id):
			_remove(id)


static func _touches(polygon: PackedVector2Array, at: Vector2, radius: float) -> bool:
	if Geometry2D.is_point_in_polygon(at, polygon):
		return true
	for i in polygon.size():
		if Geometry2D.get_closest_point_to_segment(at, polygon[i], polygon[(i + 1) % polygon.size()]).distance_to(at) <= radius:
			return true
	return false
