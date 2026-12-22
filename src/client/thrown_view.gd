class_name ThrownView
extends Node3D
## Client side of ThrownWeapons: draws what each player has thrown from the moment it leaves the hand until the reload
## brings it back. It flies by itself (ProjectileMotion), stays where the server says it stuck, riding the enemy it
## stuck in, and comes back butt first into the left hand, wherever that is by then. When it goes back it takes
## from the thrower's magazine (WeaponDef), which the owner predicts and the others get with every snapshot.
## In flight it trails ghostly liquid (GhostTrail), which splashes (World.fx_splash) off every body it goes through and
## off the one it sticks in.
## It also raises the hand for the next one (PlayerAnimator.catch_weapon), be it a fresh one or one coming back.

## From the polearm's own origin (the left hand's grip) to the blade's point, metres.
const TIP := 1.537
## How deep the blade goes in.
const DEPTH := 0.35
## The weapon is drawn from the hand, not from the aim's origin over the shoulder: seconds until it is on its path.
const JOIN := 0.18
## Out this long with the magazine full, a weapon is in the hand, whatever events were lost.
const LOST_AFTER := 0.5
## A weapon whose flight is over waits this long for the server's word where it stuck.
const WAIT := 1.0
## Several come back one after another, this many seconds apart.
const STAGGER := 0.05
## The shaft shivers after it sticks: degrees, turns a second, how fast it dies down.
const SHIVER := 5.0
const SHIVER_RATE := 14.0
const SHIVER_DECAY := 9.0
## The way back rises in the middle by this part of its length, at most ARC_MAX metres.
const ARC := 0.08
const ARC_MAX := 1.0
const FALL_SPEED := 9.0

enum Phase { FLY, LANDED, STUCK, BACK }

var world: World
var paused := false
## Everything thrown and not back yet.
var _weapons: Array[Weapon] = []
## Peer id -> true while the hand is up for the next one.
var _catching: Dictionary = {}
## The liquid behind what flies or has just stopped: a trail outlives its flight by a moment.
var _trails: Array[GhostTrail] = []


class Weapon:
	var player: Player
	var def: ProjectileDef
	var node: Node3D
	var trail: GhostTrail
	var splash: GhostSplash  # off the body it stuck in
	var phase := Phase.FLY
	var pos := Vector3.ZERO  # of the blade's point
	var vel := Vector3.ZERO
	var dir := Vector3.FORWARD
	var age := 0.0
	var data: Dictionary = {}  # for "projectile.draw" handlers
	var offset := Vector3.ZERO  # from the path to the hand it left
	var since := 0.0  # seconds since it stuck
	var waited := 0.0  # for the server's word, where its flight ended
	var left := 0.0  # until it is caught
	var back := 0.0  # how long the way back takes
	var slot := -1  # the enemy it stuck in
	var gen := -1
	var in_body := Vector3.ZERO  # where in that enemy
	var fell := false  # that enemy is gone
	var start := Transform3D()  # where the way back began


func launch(p: Player, def: ProjectileDef, from: Vector3, velocity: Vector3) -> void:
	var w := Weapon.new()
	w.player = p
	w.def = def
	w.pos = from
	w.vel = velocity
	w.dir = velocity.normalized()
	w.node = _model(p, def)
	add_child(w.node)
	w.offset = p.weapon_pose().origin - _place(w, 0.0).origin
	w.node.global_transform = _place(w, 0.0).translated(w.offset)
	if not world.is_bot and float(Settings.values.effects_intensity) > 0.0:
		w.trail = GhostTrail.new()
		add_child(w.trail)
		_trails.append(w.trail)
	_weapons.append(w)


## The server: one stuck at `at`, flying along `dir`, in `body` (World.encode_ref; 0 for the level), or, `loose`, ended
## in the air and falls. Which one is told by where it is drawn: the nearest still flying.
func stick(peer: int, at: Vector3, dir: Vector3, body: int, loose: bool) -> void:
	var w := _nearest_flying(peer, at)
	if w == null:
		return
	w.phase = Phase.STUCK
	w.pos = at
	w.dir = dir
	w.offset = Vector3.ZERO
	w.since = 0.0
	w.fell = loose
	if body < 0:
		w.slot = (-body - 1) % 65536
		var centre: Variant = world.enemy_view.centre_of(w.slot)
		if centre == null:
			w.slot = -1
			w.fell = true
		else:
			w.gen = world.enemy_view.cur[w.slot][0]
			w.in_body = at - centre
			w.splash = world.fx_splash(at + _to_skin(w), dir)
	elif body > 0:
		world.fx_splash(at - dir * ThrownWeapons.PLAYER_RADIUS, dir)
	if not loose and w.def.hit_sound != "":
		Sfx.play_at(w.def.hit_sound, at)


## The server: this player's weapon hit a body at `at` (its skin) and flies on along `dir`.
func pierce(at: Vector3, dir: Vector3) -> void:
	world.fx_splash(at, dir)


## From where the point is in the enemy to where it went in.
func _to_skin(w: Weapon) -> Vector3:
	return w.dir * -world.enemy_view.types()[world.enemy_view.cur[w.slot][1]].radius


## The server: a throw drawn already did not happen.
func unthrow(peer: int, at: Vector3) -> void:
	var w := _nearest_flying(peer, at)
	if w:
		_remove(w)


func _nearest_flying(peer: int, at: Vector3) -> Weapon:
	var best: Weapon = null
	for w in _weapons:
		if is_instance_valid(w.player) and w.player.peer_id == peer and w.phase < Phase.STUCK \
				and (best == null or w.pos.distance_squared_to(at) < best.pos.distance_squared_to(at)):
			best = w
	return best


## How many of this player's weapons are drawn out of the hand.
func out(peer: int) -> int:
	return _weapons.filter(func(w: Weapon) -> bool: return is_instance_valid(w.player) and w.player.peer_id == peer).size()


func _process(delta: float) -> void:
	if paused:
		return
	for p: Player in world.players.values():
		_tend_hand(p)
	for w: Weapon in _weapons.duplicate():
		if not is_instance_valid(w.player) or not w.player.alive or _advance(w, delta):
			_remove(w)
	for trail: GhostTrail in _trails.duplicate():
		if trail.advance(delta):
			_trails.erase(trail)
			trail.queue_free()


## The state of the player's throwing weapon: [WeaponDef, entry of ability_state], or [].
static func _magazine(p: Player) -> Array:
	for id: String in p.ability_state:
		var w := (Content.abilities[id] as AbilityDef).weapon
		if w and w.kind == "throwing":
			return [w, p.ability_state[id]]
	return []


## The left hand goes up a moment before the next one is in it, and what is out is called back as the reload ends.
func _tend_hand(p: Player) -> void:
	var held := _magazine(p)
	if held.is_empty() or not p.alive:
		_catching.erase(p.peer_id)
		return
	var s: Array = held[1]
	var speed := p.attack_speed()
	var reload := float(s[WeaponDef.RELOAD]) / speed
	if not Abilities.hand_empty(p.ability_state):
		_catching.erase(p.peer_id)
	elif not _catching.has(p.peer_id) and p.animator:
		var next := reload if reload > 0.0 else float(s[WeaponDef.WAIT]) / speed
		if next > 0.0 and next <= ThrowLayer.CATCH_AT:
			_catching[p.peer_id] = true
			p.animator.catch_weapon()
	if reload > 0.0 and reload <= ThrownWeapons.RECALL:
		var n := 0
		for w in _weapons:
			if w.player != p:
				continue
			if w.phase != Phase.BACK:
				w.phase = Phase.BACK
				w.start = w.node.global_transform
				w.left = maxf(reload - n * STAGGER, 0.05)
				w.back = w.left
			n += 1


## True when it is back in the hand.
func _advance(w: Weapon, delta: float) -> bool:
	w.age += delta
	if w.phase != Phase.BACK and w.age > LOST_AFTER:
		var held := _magazine(w.player)
		if held.is_empty() or int(held[1][WeaponDef.ROUNDS]) >= int(held[1][WeaponDef.TOP]):
			return true
	match w.phase:
		Phase.FLY:
			_fly(w, delta)
		Phase.LANDED:
			w.waited += delta
			if w.waited > WAIT:
				return true
		Phase.STUCK:
			w.since += delta
			_ride(w, delta)
		Phase.BACK:
			w.left -= delta
			if w.left <= 0.0:
				return true
			_come_back(w)
			return false
	var shiver := 0.0
	if w.phase == Phase.STUCK:
		shiver = deg_to_rad(SHIVER) * exp(-SHIVER_DECAY * w.since) * sin(TAU * SHIVER_RATE * w.since)
	w.node.global_transform = _place(w, shiver).translated(w.offset * (1.0 - smoothstep(0.0, JOIN, w.age)))
	if w.trail and w.phase == Phase.FLY:
		w.trail.follow(w.node.global_transform, TIP)
	return false


func _fly(w: Weapon, delta: float) -> void:
	if Hooks.has_handlers("projectile.draw"):
		var ctx := ProjectileView.draw_context(world, w.def, {"kind": "player", "id": w.player.peer_id}, w.data)
		ctx.merge({"thrown": true, "position": w.pos, "velocity": w.vel, "age": w.age, "dt": delta}, true)
		Hooks.emit("projectile.draw", ctx)
		w.pos = ctx.position
		w.vel = ctx.velocity
	var from := w.pos
	var moved := ProjectileMotion.advance(w.pos, w.vel, w.def.gravity, delta)
	w.pos = moved[0]
	w.vel = moved[1]
	if w.vel.length_squared() > 0.0001:
		w.dir = w.vel.normalized()
	var stop: Variant = ThrownWeapons.wall(get_world_3d().direct_space_state, from, w.pos)
	if stop != null:
		w.pos = stop
	if stop != null or w.age > w.def.life:
		w.phase = Phase.LANDED  # the server's word comes in a moment


## Stuck in an enemy it goes where that goes; when the enemy is gone it drops to the ground.
func _ride(w: Weapon, delta: float) -> void:
	if w.slot >= 0:
		var centre: Variant = world.enemy_view.centre_of(w.slot)
		if centre != null and world.enemy_view.cur[w.slot][0] == w.gen:
			w.pos = centre + w.in_body
			if is_instance_valid(w.splash):
				w.splash.global_position = w.pos + _to_skin(w)
			return
		w.slot = -1
		w.fell = true
	if w.fell:
		var ground := world.level.height_at(w.pos.x, w.pos.z)
		if w.pos.y > ground:
			w.pos.y = maxf(ground, w.pos.y - FALL_SPEED * delta)


func _come_back(w: Weapon) -> void:
	var t := 1.0 - w.left / maxf(w.back, 0.01)
	var k := lerpf(t * t, smoothstep(0.0, 1.0, t), 0.4)  # torn out, then faster and faster
	var hand := w.player.weapon_pose()
	var way := w.start.origin - hand.origin
	var to := _facing(way) if way.length() > 0.5 else hand.basis
	# Butt first through the air; in the hand's own turn at the end.
	var turned := w.start.basis.slerp(to, smoothstep(0.0, 0.35, t)).slerp(hand.basis, smoothstep(0.7, 1.0, t))
	var at := w.start.origin.lerp(hand.origin, k)
	at.y += minf(way.length() * ARC, ARC_MAX) * sin(PI * k)
	w.node.global_transform = Transform3D(turned, at)


## The polearm's place with its point where the weapon is, shaken by `shiver` radians about the point.
func _place(w: Weapon, shiver: float) -> Transform3D:
	var b := _facing(w.dir)
	if shiver != 0.0:
		b = Basis(b.x, shiver) * b
	return Transform3D(b, w.pos - b.y * (TIP - (DEPTH if w.phase == Phase.STUCK else 0.0)))


## A basis whose Y, the shaft toward the blade, goes along dir.
static func _facing(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var x := y.cross(Vector3.UP)
	x = x.normalized() if x.length() > 0.01 else Vector3.RIGHT
	return Basis(x, y, x.cross(y)).orthonormalized()


func _model(p: Player, def: ProjectileDef) -> Node3D:
	var model := Models.polearm(p.visual) if p.visual else null
	if model:
		if p.accessories:
			p.accessories.follow_weapon(model)
		return model
	# The hero's model is missing: a plain rod.
	var rod := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.02
	mesh.bottom_radius = 0.02
	mesh.height = 2.4
	rod.mesh = mesh
	rod.position.y = 0.3
	rod.material_override = Palette.glow(def.color, 3.0)
	var root := Node3D.new()
	root.add_child(rod)
	return root


func _remove(w: Weapon) -> void:
	w.node.queue_free()
	_weapons.erase(w)
