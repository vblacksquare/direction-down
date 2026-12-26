class_name ThrownView
extends Node3D
## Client side of ThrownWeapons: draws what each player has thrown from the moment it leaves the hand until the reload
## brings it back. It flies by itself (ProjectileMotion), stays where the server says it stuck, riding the enemy it
## stuck in, and is brought back by a ghost hand into the bundle at the waist (GhostReturn). When it goes back it takes
## from the thrower's magazine (WeaponDef), which the owner predicts and the others get with every snapshot.
## In flight it trails ghostly liquid (GhostTrail), which splashes (World.fx_splash) off every body it goes through and
## off the one it sticks in.
## It also says when the hand takes the next one out of the bundle (PlayerAnimator.draw_weapon) and how many are in it.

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
## Several come back one after another, this many seconds apart, but the last not later than this share of the time.
const STAGGER := 0.12
const STAGGERED := 0.4
## After a throw the arm follows through for this share of the time the next one takes to draw.
const FOLLOW := 0.28
## The shaft shivers after it sticks: degrees, turns a second, how fast it dies down.
const SHIVER := 5.0
const SHIVER_RATE := 14.0
const SHIVER_DECAY := 9.0
const FALL_SPEED := 9.0
## How much more a fully charged one trails.
const CHARGED_TRAIL := 1.2

enum Phase { FLY, LANDED, STUCK, BACK }

var world: World
var paused := false
## Everything thrown and not back yet.
var _weapons: Array[Weapon] = []
## Peer id -> true once the hand has gone for the next one.
var _drawing: Dictionary = {}
## Peer id -> how many this reload has put away so far.
var _stowed: Dictionary = {}
## The ghost hands at work, or fading after it.
var _hands: Array[GhostReturn] = []
## The liquid behind what flies or has just stopped: a trail outlives its flight by a moment.
var _trails: Array[GhostTrail] = []


class Weapon:
	var player: Player
	var def: ProjectileDef
	var node: Node3D
	var own_view := false  # node is of a mod's view
	var trail: GhostTrail
	var splash: GhostSplash  # off the body it stuck in
	var phase := Phase.FLY
	var pos := Vector3.ZERO  # of the blade's point
	var vel := Vector3.ZERO
	var dir := Vector3.FORWARD
	var age := 0.0
	var size := 1.0
	var flown := 0.0  # seconds of flight, at the pace of projectiles
	var data: Dictionary = {}  # for "projectile.draw" handlers
	var offset := Vector3.ZERO  # from the path to the hand it left
	var since := 0.0  # seconds since it stuck
	var waited := 0.0  # for the server's word, where its flight ended
	var back: GhostReturn
	var slot := -1  # the enemy it stuck in
	var gen := -1
	var in_body := Vector3.ZERO  # where in that enemy
	var fell := false  # that enemy is gone


func _ready() -> void:
	GhostHand.prepare()


## Another level: what flew or stuck in the last one is gone.
func level_changed() -> void:
	for w: Weapon in _weapons.duplicate():
		_remove(w)
	for node: Node3D in _hands + _trails:
		node.queue_free()
	_hands.clear()
	_trails.clear()
	_drawing.clear()
	_stowed.clear()


## charge: of the throw, 0 to 1: the more, the more liquid it tears along.
func launch(p: Player, def: ProjectileDef, from: Vector3, velocity: Vector3, charge: float = 0.0,
		size: float = 1.0) -> void:
	var w := Weapon.new()
	w.size = size
	w.player = p
	w.def = def
	w.pos = from
	w.vel = velocity
	w.dir = velocity.normalized()
	w.node = _own_model(p, def)
	w.own_view = w.node != null
	if w.node == null:
		w.node = _model(p, def)
	add_child(w.node)
	w.offset = p.weapon_pose().origin - _place(w, 0.0).origin
	w.node.global_transform = _place(w, 0.0).translated(w.offset)
	if not world.is_bot and float(Settings.values.effects_intensity) > 0.0:
		w.trail = GhostTrail.new()
		w.trail.power = 1.0 + CHARGED_TRAIL * charge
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
	if w.own_view:
		ViewNodes.tell(w.node, &"on_hit", [at])
	if body <= -Entities.REF_BASE:
		# An entity may move away or go: what hits one drops at its side.
		w.fell = true
	elif body < 0:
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
		world.fx_splash(at - dir * ThrownWeapons.PLAYER_RADIUS * world.size_of_player(body), dir)
	if not loose and w.def.hit_sound != "":
		Sfx.play_at(w.def.hit_sound, at)


## The server: this player's weapon hit a body at `at` (its skin) and flies on along `dir`.
func pierce(at: Vector3, dir: Vector3) -> void:
	world.fx_splash(at, dir)


## From where the point is in the enemy to where it went in.
func _to_skin(w: Weapon) -> Vector3:
	return w.dir * -world.enemy_view.radius_of(w.slot)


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
	for hand: GhostReturn in _hands.duplicate():
		if not is_instance_valid(hand.whose) or hand.advance(delta):
			_hands.erase(hand)
			hand.queue_free()
	for trail: GhostTrail in _trails.duplicate():
		if trail.advance(delta):
			_trails.erase(trail)
			trail.queue_free()


## The state of the player's throwing weapon: [WeaponDef, entry of ability_state, seconds of its whole reload], or [].
static func _magazine(p: Player) -> Array:
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities[id]
		if def.weapon and def.weapon.kind == "throwing":
			return [def.weapon, p.ability_state[id], def.reload_at(p.level_of(id, "reload"))]
	return []


## How many of the player's throwing weapons are in the bundle, the one in the hand not counted; -1: the player has no
## throwing weapon.
func stock(p: Player) -> int:
	var held := _magazine(p)
	if held.is_empty():
		return -1
	var s: Array = held[1]
	var count := int(s[WeaponDef.ROUNDS])
	if count > 0 and float(s[WeaponDef.WAIT]) <= 0.0:
		count -= 1
	if float(s[WeaponDef.RELOAD]) > 0.0:
		count += int(_stowed.get(p.peer_id, 0))
	return count


## The hand goes for the next one in time to have it ready, and what is out is called back as the reload ends.
func _tend_hand(p: Player) -> void:
	var held := _magazine(p)
	if held.is_empty() or not p.alive:
		_drawing.erase(p.peer_id)
		_stowed.erase(p.peer_id)
		return
	var weapon: WeaponDef = held[0]
	var s: Array = held[1]
	var speed := p.attack_speed() * maxf(p.time_rate(), 0.01)
	var reload := float(s[WeaponDef.RELOAD])
	var whole: float = held[2]
	if reload <= 0.0:
		_stowed.erase(p.peer_id)
	if not Abilities.hand_empty(p.ability_state):
		_drawing.erase(p.peer_id)
	elif not _drawing.has(p.peer_id) and p.animator:
		var next := reload if reload > 0.0 else float(s[WeaponDef.WAIT])
		if next > 0.0 and next <= (weapon.stowed_at(whole) if reload > 0.0 else weapon.draw_time * (1.0 - FOLLOW)):
			_drawing[p.peer_id] = true
			p.animator.draw_weapon(next / speed)
	if reload > 0.0 and reload <= weapon.recall_at(whole):
		_call_back(p, maxf(reload - weapon.stowed_at(whole), 0.05) / speed)


## Sends a ghost hand for everything of the player's that is still out: the last is put away `seconds` from now.
func _call_back(p: Player, seconds: float) -> void:
	var mine := _weapons.filter(func(w: Weapon) -> bool: return w.player == p)
	var apart := minf(STAGGER, seconds * STAGGERED / maxi(mine.size() - 1, 1))
	for i in mine.size():
		var w: Weapon = mine[i]
		if w.phase == Phase.BACK:
			continue
		w.phase = Phase.BACK
		w.back = GhostReturn.new(p, w.node, seconds - (mine.size() - 1 - i) * apart,
			func() -> Transform3D: return p.visual.global_transform if p.visual else p.global_transform,
			func() -> float: return p.animator.shoulder_height() if p.animator else PlayerAnimator.STANDING_SHOULDERS,
			_home_of.bind(p, w))
		add_child(w.back)
		_hands.append(w.back)


## Where a weapon on its way back belongs: in the bundle, after those that get there first. Without a bundle, the hand.
func _home_of(p: Player, w: Weapon) -> Transform3D:
	var at := p.animator.stow_pose(_ahead_of(w)) if p.animator else Transform3D.IDENTITY
	return p.weapon_pose() if at == Transform3D.IDENTITY else at


func _ahead_of(w: Weapon) -> int:
	if w not in _weapons:
		return -1  # it is in there, the last one so far
	var ahead := 0
	for other in _weapons:
		if other == w:
			break
		if other.player == w.player and other.phase == Phase.BACK:
			ahead += 1
	return ahead


## True when it is not to be drawn any more: put away, or lost.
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
			if w.back.stowed():
				_stowed[w.player.peer_id] = int(_stowed.get(w.player.peer_id, 0)) + 1
				return true
			return false
	var shiver := 0.0
	if w.phase == Phase.STUCK:
		shiver = deg_to_rad(SHIVER) * exp(-SHIVER_DECAY * w.since) * sin(TAU * SHIVER_RATE * w.since)
	w.node.global_transform = _place(w, shiver).translated(w.offset * (1.0 - smoothstep(0.0, JOIN, w.age)))
	if w.trail and w.phase == Phase.FLY:
		w.trail.follow(w.node.global_transform, TIP)
	return false


func _fly(w: Weapon, delta: float) -> void:
	delta *= Dials.of("projectile_time")
	w.flown += delta
	if Hooks.has_handlers("projectile.draw"):
		var ctx := ProjectileView.draw_context(world, w.def, {"kind": "player", "id": w.player.peer_id}, w.data)
		ctx.merge({"thrown": true, "position": w.pos, "velocity": w.vel, "age": w.age, "dt": delta}, true)
		Hooks.emit("projectile.draw", ctx)
		w.pos = ctx.position
		w.vel = ctx.velocity
	var from := w.pos
	var moved := ProjectileMotion.advance(w.pos, w.vel, w.def.gravity * Dials.of("gravity"), delta)
	w.pos = moved[0]
	w.vel = moved[1]
	if w.vel.length_squared() > 0.0001:
		w.dir = w.vel.normalized()
	var stop: Variant = ThrownWeapons.wall(get_world_3d().direct_space_state, from, w.pos)
	if stop != null:
		w.pos = stop
	if stop != null or w.flown > w.def.life:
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


## The polearm's place with its point where the weapon is, shaken by `shiver` radians about the point.
func _place(w: Weapon, shiver: float) -> Transform3D:
	var b := facing(w.dir)
	if shiver != 0.0:
		b = Basis(b.x, shiver) * b
	return Transform3D(b.scaled(Vector3.ONE * w.size), w.pos - b.y * (TIP * w.size - (DEPTH if w.phase == Phase.STUCK else 0.0)))


## A basis whose Y, the shaft toward the blade, goes along dir.
static func facing(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var x := y.cross(Vector3.UP)
	x = x.normalized() if x.length() > 0.01 else Vector3.RIGHT
	return Basis(x, y, x.cross(y)).orthonormalized()


## The node of the projectile's view, or else of the weapon's, in the space of the weapon in the hand (+Y to the
## point, which is TIP metres from the origin); null when neither has one.
func _own_model(p: Player, def: ProjectileDef) -> Node3D:
	var view := def.view
	var held := _magazine(p)
	if not view.is_valid() and not held.is_empty():
		view = (held[0] as WeaponDef).view
	if not view.is_valid():
		return null
	return ViewNodes.make(view, world, {"kind": "thrown", "def_id": def.id, "color": def.color,
		"player": p.peer_id})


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
	if w.back and not w.back.stowed():
		_hands.erase(w.back)
		w.back.queue_free()
	w.node.queue_free()
	_weapons.erase(w)
