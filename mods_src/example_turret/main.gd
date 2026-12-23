extends ModBase
## Example mod: entities. A kit puts down a turret that shoots for its owner and that enemies attack; on every level a
## cart rolls along its points while somebody stands by it, shown as an objective.

## The turret: seconds it stands, metres it sees, seconds between shots, damage of one.
const LIFETIME := 30.0
const RANGE := 18.0
const SHOT_EVERY := 0.5
const DAMAGE := 8.0
## The cart: how near a player pushes it, metres, the legs of its way and the length of one, gold for bringing it there.
const PUSH_REACH := 5.0
const LEGS := 3
const LEG := 14.0
const REWARD := 40.0
const BOLT := "example_turret_bolt"


func _mod_init() -> void:
	api.projectile({"id": BOLT, "speed": 45.0, "radius": 0.15, "life": 0.6, "color": Color(0.5, 0.9, 1.0)})
	api.entity({"id": "example_turret", "health": 150.0, "radius": 0.45, "height": 1.1, "solid": true,
		"lifetime": LIFETIME, "tick": _turret_tick, "on_death": _turret_broke, "view": _turret_view,
		"use": _pick_up, "hint": _pick_up_hint, "color": Color(0.4, 0.85, 1.0)})
	api.entity({"id": "example_cart", "radius": 0.9, "height": 1.0, "solid": true, "speed": 1.6, "tick": _cart_tick,
		"view": _cart_view, "color": Color(1.0, 0.75, 0.3)})
	api.ability({"id": "example_turret_deploy", "cooldown": 20.0, "mana_cost": 30.0, "use": _deploy,
		"color": Color(0.4, 0.85, 1.0)})
	api.pack({"id": "example_turret", "weight": 10.0})
	api.item({"id": "example_turret_kit", "pack": "example_turret", "rarity": "green",
		"ability": "example_turret_deploy", "enemy_allowed": false})
	api.on("run.started", func(ctx: Dictionary) -> void: place_cart(ctx.world))
	api.on("level.changed", func(ctx: Dictionary) -> void: place_cart(ctx.world))


# --- The turret -------------------------------------------------------------------

func _deploy(world: World, caster: Dictionary, _stacks: int) -> void:
	var aim := world.ref_aim(caster)
	var ahead := Vector3(aim.dir.x, 0.0, aim.dir.z).normalized()
	var feet: Vector3 = (world.players[caster.id] as Player).position if caster.kind == "player" \
		else world.ref_pos(caster)
	var at := feet + ahead * 2.0
	at.y = world.level.height_at(at.x, at.z)
	# Not up a wall or down a pit: then right where its owner stands.
	if absf(at.y - feet.y) > 1.0:
		at = feet
	# One per owner: the old one goes.
	for id: int in world.entities.list.keys():
		var other := world.entities.info(id)
		if other.def == "example_turret" and other.owner == world.encode_ref(caster):
			world.entities.remove(id)
	world.entities.spawn("example_turret", at, {"owner": caster, "yaw": atan2(-ahead.x, -ahead.z)})


func _turret_tick(world: World, e: Dictionary, delta: float) -> void:
	e.memory.wait = float(e.memory.get("wait", 0.0)) - delta
	if e.memory.wait > 0.0:
		return
	var muzzle: Vector3 = e.position + Vector3(0.0, 0.9, 0.0)
	var me := Entities.ref(e.id)
	for i: int in world.enemies.nearest(muzzle, RANGE, 4):
		if world.enemies.side_of(i) == "players":
			continue
		var to := world.enemies.center_of(i) - muzzle
		# Only what it can see: a wall or a friend's solid body hides an enemy.
		if world.shot_ray(me, muzzle, to, to.length() + 1.0).body != {"kind": "enemy", "id": i}:
			continue
		world.entities.turn(e.id, atan2(-to.x, -to.z))
		world.projectiles.spawn(BOLT, me, muzzle, to.normalized() * 45.0, DAMAGE)
		e.memory.wait = SHOT_EVERY
		return
	# In a mode with teams the players of the others are fair game too.
	for p: Player in world.players.values():
		var body := {"kind": "player", "id": p.peer_id}
		var to := p.middle() - muzzle
		if not p.alive or to.length() > RANGE or not world.hostile(me, body) \
				or world.shot_ray(me, muzzle, to, to.length() + 1.0).body != body:
			continue
		world.entities.turn(e.id, atan2(-to.x, -to.z))
		world.projectiles.spawn(BOLT, me, muzzle, to.normalized() * 45.0, DAMAGE)
		e.memory.wait = SHOT_EVERY
		return


func _turret_broke(world: World, e: Dictionary, _attacker: Dictionary) -> void:
	world.push_event(["burst", e.position + Vector3(0.0, 0.5, 0.0), 1.5, Color(0.4, 0.85, 1.0)])


func _pick_up(world: World, player: Player, e: Dictionary) -> void:
	# The key comes from a client: check who asks.
	if e.owner == player.peer_id:
		world.entities.remove(e.id)


func _pick_up_hint(_world: World, player: Player, e: Dictionary) -> String:
	return tr("EXAMPLE_TURRET_PICK_UP") if e.owner == player.peer_id else ""


func _turret_view(def: EntityDef, _e: Dictionary) -> Node3D:
	var root := Node3D.new()
	_part(root, Vector3(0.7, 0.25, 0.7), Vector3(0.0, 0.125, 0.0), Color(0.2, 0.22, 0.26))
	_part(root, Vector3(0.45, 0.45, 0.5), Vector3(0.0, 0.75, 0.0), def.color)
	_part(root, Vector3(0.14, 0.14, 0.6), Vector3(0.0, 0.9, -0.5), Color(0.2, 0.22, 0.26))
	_part(root, Vector3(0.18, 0.4, 0.18), Vector3(0.0, 0.4, 0.0), Color(0.3, 0.32, 0.36))
	return root


# --- The cart ---------------------------------------------------------------------

## Server: a cart where the players come in, and the points it is to pass.
func place_cart(world: World) -> int:
	var start := world.level.player_spawn_point(world.rng)
	var points: Array[Vector3] = []
	var from := start
	var heading := world.rng.randf() * TAU
	for leg in LEGS:
		var to := from
		# A few tries for a leg over ground it can roll on.
		for attempt in 12:
			var way := Vector3(cos(heading + attempt * 0.9), 0.0, sin(heading + attempt * 0.9))
			var spot := from + way * LEG
			spot.y = world.level.height_at(spot.x, spot.z)
			if _rolls(world, from, spot):
				to = spot
				heading += attempt * 0.9
				break
		if to == from:
			break
		points.append(to)
		from = to
	if points.is_empty():
		return -1
	var id := world.entities.spawn("example_cart", start + Vector3(2.0, 0.0, 0.0))
	if id < 0:
		return -1
	var memory: Dictionary = world.entities.info(id).memory
	memory.points = points
	memory.next = 0
	_show(world, world.entities.info(id))
	return id


func _rolls(world: World, from: Vector3, to: Vector3) -> bool:
	var last := from.y
	for k in range(1, 15):
		var at := from.lerp(to, k / 14.0)
		var floor_y := world.level.height_at(at.x, at.z)
		if absf(floor_y - last) > 0.6 or world.level.distance_outside(at) > 0.0 or world.level.is_water(at.x, at.z):
			return false
		last = floor_y
	return true


func _cart_tick(world: World, e: Dictionary, _delta: float) -> void:
	var points: Array = e.memory.get("points", [])
	var next: int = e.memory.get("next", 0)
	if next >= points.size():
		return
	if not e.has("moving") and e.position.distance_to(points[next]) < 0.3:
		next += 1
		e.memory.next = next
		if next >= points.size():
			for p: Player in world.players.values():
				p.gold += REWARD
		_show(world, e)
		return
	var pushed := world.players.values().any(func(p: Player) -> bool:
		return p.alive and p.position.distance_to(e.position) <= PUSH_REACH)
	if pushed and not e.has("moving"):
		var to: Vector3 = points[next]
		world.entities.turn(e.id, atan2(e.position.x - to.x, e.position.z - to.z))
		world.entities.move(e.id, to)
	elif not pushed and e.has("moving"):
		world.entities.move(e.id, e.position, 0.0)
	_show(world, e)


func _show(world: World, e: Dictionary) -> void:
	var points: Array = e.memory.points
	var next: int = e.memory.next
	var done := next >= points.size()
	var left: float = 0.0 if done else e.position.distance_to(points[next]) + LEG * (points.size() - next - 1)
	# The mark moves in whole metres: an objective is sent each time it changes.
	world.objectives.set_objective("example_cart", {"text": "EXAMPLE_CART_DONE" if done else "EXAMPLE_CART_OBJECTIVE",
		"position": e.position.snapped(Vector3.ONE), "progress": 1.0 - left / (LEG * points.size()), "done": done})


func _cart_view(def: EntityDef, _e: Dictionary) -> Node3D:
	var root := Node3D.new()
	_part(root, Vector3(1.3, 0.45, 1.7), Vector3(0.0, 0.65, 0.0), Color(0.3, 0.24, 0.18))
	_part(root, Vector3(1.0, 0.3, 1.3), Vector3(0.0, 1.0, 0.0), def.color)
	for side in [-0.7, 0.7]:
		for end in [-0.6, 0.6]:
			_part(root, Vector3(0.15, 0.55, 0.55), Vector3(side, 0.28, end), Color(0.15, 0.16, 0.18))
	return root


func _part(root: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.material_override = Palette.solid(color)
	root.add_child(mi)
