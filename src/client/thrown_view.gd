class_name ThrownView
extends Node3D
## Client side of ThrownWeapons: draws each player's thrown weapon from the moment it leaves the hand until it is
## caught again. It flies by itself (ProjectileMotion), stays where the server says it stuck, riding the enemy it
## stuck in, and comes back butt first into the left hand, wherever that is by then. While a weapon is here the
## hero's hands are empty (out(), PlayerAnimator.set_empty).

## From the polearm's own origin (the left hand's grip) to the blade's point, metres.
const TIP := 1.537
## How deep the blade goes in.
const DEPTH := 0.35
## The weapon is drawn from the hand, not from the aim's origin over the shoulder: seconds until it is on its path.
const JOIN := 0.18
## Out this long, a weapon whose charge is back is in the hand, whatever events were lost.
const LOST_AFTER := 0.5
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
## Peer id -> Weapon.
var _weapons: Dictionary = {}


class Weapon:
	var player: Player
	var def: ProjectileDef
	var node: Node3D
	var phase := Phase.FLY
	var pos := Vector3.ZERO  # of the blade's point
	var vel := Vector3.ZERO
	var dir := Vector3.FORWARD
	var age := 0.0
	var data: Dictionary = {}  # for "projectile.draw" handlers
	var offset := Vector3.ZERO  # from the path to the hand it left
	var since := 0.0  # seconds since it stuck
	var left := 0.0  # until it is caught
	var back := 0.0  # of that, the way back
	var slot := -1  # the enemy it stuck in
	var gen := -1
	var in_body := Vector3.ZERO  # where in that enemy
	var fell := false  # that enemy is gone
	var start := Transform3D()  # where the way back began
	var catching := false


func launch(p: Player, def: ProjectileDef, from: Vector3, velocity: Vector3) -> void:
	_remove(p.peer_id)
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
	_weapons[p.peer_id] = w


## The server: it stuck at `at`, flying along `dir`, in `body` (World.encode_ref; 0 for the level), stays `stuck`
## seconds and takes `back` seconds to return.
func stick(peer: int, at: Vector3, dir: Vector3, body: int, stuck: float, back: float) -> void:
	var w: Weapon = _weapons.get(peer)
	if w == null:
		return
	w.phase = Phase.STUCK
	w.pos = at
	w.dir = dir
	w.offset = Vector3.ZERO
	w.since = 0.0
	w.left = stuck + back
	w.back = back
	if body < 0:
		w.slot = (-body - 1) % 65536
		var centre: Variant = world.enemy_view.centre_of(w.slot)
		if centre == null:
			w.slot = -1
			w.fell = true
		else:
			w.gen = world.enemy_view.cur[w.slot][0]
			w.in_body = at - centre
	if stuck > 0.0 and w.def.hit_sound != "":
		Sfx.play_at(w.def.hit_sound, at)


## Whether this player's weapon is out of the hand.
func out(peer: int) -> bool:
	return _weapons.has(peer)


func _process(delta: float) -> void:
	if paused:
		return
	for peer: int in _weapons.keys():
		var w: Weapon = _weapons[peer]
		if not is_instance_valid(w.player) or not w.player.alive or _advance(w, delta):
			_remove(peer)


## True when it is back in the hand.
func _advance(w: Weapon, delta: float) -> bool:
	w.age += delta
	var state := w.player.ability_state
	if w.age > LOST_AFTER and not Abilities.weapon_out(state) and (w.player.is_local or w.phase < Phase.STUCK):
		return true
	match w.phase:
		Phase.FLY:
			_fly(w, delta)
		Phase.STUCK:
			_count_down(w, delta)
			_ride(w, delta)
			if w.left <= w.back:
				w.phase = Phase.BACK
				w.start = w.node.global_transform
				return false
		Phase.BACK:
			_count_down(w, delta)
			if w.left <= 0.0:
				return true
			_come_back(w)
			return false
	var shiver := 0.0
	if w.phase == Phase.STUCK:
		shiver = deg_to_rad(SHIVER) * exp(-SHIVER_DECAY * w.since) * sin(TAU * SHIVER_RATE * w.since)
	w.node.global_transform = _place(w, shiver).translated(w.offset * (1.0 - smoothstep(0.0, JOIN, w.age)))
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


## The owner goes by its own prediction of the charge, so the weapon is in the hand when it can be thrown again.
func _count_down(w: Weapon, delta: float) -> void:
	w.since += delta
	w.left -= delta
	if w.player.is_local:
		for id: String in w.player.ability_state:
			var s: Array = w.player.ability_state[id]
			if (Content.abilities[id] as AbilityDef).thrown and int(s[0]) < 1 and float(s[1]) < Abilities.OUT:
				w.left = minf(w.left, float(s[1]))
	if not w.catching and w.left <= ThrowLayer.CATCH_AT:
		w.catching = true
		if w.player.animator:
			w.player.animator.catch_weapon()


## Stuck in an enemy it goes where that goes; when the enemy is gone it drops to the ground.
func _ride(w: Weapon, delta: float) -> void:
	if w.slot >= 0:
		var centre: Variant = world.enemy_view.centre_of(w.slot)
		if centre != null and world.enemy_view.cur[w.slot][0] == w.gen:
			w.pos = centre + w.in_body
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


func _remove(peer: int) -> void:
	if _weapons.has(peer):
		(_weapons[peer] as Weapon).node.queue_free()
		_weapons.erase(peer)
