extends RefCounted
## The mage: a faceless metal heroine of fire and blood who floats instead of walking. She has no weapon, no sprint, slide
## or strafe: every blow is a spell with a cooldown, paid for with mana or with her own blood. Her movement is the
## "flight" stat (PlayerMotor), her looks tools/blender/mage.py, the light of her spells MageFx.

const MageFx := preload("mage_fx.gd")

const FIRE := Color(1.0, 0.36, 0.08)
const BLOOD := Color(0.85, 0.05, 0.07)

## Seconds from the click until the fire leaves the hand, the hand is flung up, the arms are thrown open
## (tools/blender/mage_clips.py: cast and lance, call, burst).
const RELEASE := 0.18
const CALL_AT := 0.45
const BURST_AT := 0.30

## More mana comes back than others get: she has no weapon that would bring any.
const MANA_REGEN := 3.0

const ORB_DAMAGE := 40.0
const ORB_RADIUS := 3.0
const ORB_SPEED := 34.0
const ORB_BURN := 2
const ORB_MANA := 6.0
const ORB_COOLDOWN := 2.0
const ORB_CHARGES := 2

const LANCE_DAMAGE := 60.0
const LANCE_REACH := 45.0
## Metres beside its line at which the lance still catches a body.
const LANCE_WIDE := 0.5
const LANCE_BLEED := 3
## Health it costs, never the last of it, and how much every body it pierces gives back, at most so many of them.
const LANCE_PRICE := 8.0
const LANCE_HEAL := 4.0
const LANCE_FED := 5
const LANCE_COOLDOWN := 4.0

const PILLAR_DAMAGE := 85.0
const PILLAR_RADIUS := 4.5
const PILLAR_REACH := 40.0
const PILLAR_BURN := 4
const PILLAR_MANA := 14.0
const PILLAR_COOLDOWN := 8.0

const BURST_DAMAGE := 90.0
const BURST_RADIUS := 10.0
const BURST_BLEED := 5
const BURST_HEAL := 5.0
const BURST_FED := 10
const BURST_MANA := 20.0
const BURST_COOLDOWN := 30.0

## More damage from her to whoever burns and bleeds at once, percent.
const UNION := 30.0

## How she is carried in the air (CharacterDef.lean) and how her cloak hangs (CharacterDef.swings).
const LEAN := {"forward": 34.0, "back": 16.0, "side": 20.0, "bank": 14.0, "climb": 10.0, "speed": 5.0, "ground": 0.45, "look": 0.5}
## Her metal and her cloak in the game's cel shading (CharacterDef.surfaces): dark steel with a hard glint and blood that
## beats through its tubes and runes, cloth whose torn hem smoulders.
const LOOK := {
	"mage_steel": {"tone": Color(0.293, 0.301, 0.328, 0.25), "brightness": 0.52, "occlusion": 0.6, "shine": 0.6, "glow": 4.1,
		"pulse": 1.0},
	"mage_cloth": {"tone": Color(0.248, 0.233, 0.276, 0.3), "brightness": 1.16, "relief": 0.5, "embers": 1.25},
}
const CLOAK := {"chains": ["cloak_in_0.R", "cloak_out_0.R", "cloak_in_0.L", "cloak_out_0.L"], "stiffness": 1.4, "drag": 0.22,
	"gravity": 0.9, "radius": 0.02, "tip": 0.16, "floor": 0.07, "behind": {"hips": 0.03},
	"off": {"hips": 0.11, "thigh.R": 0.085, "thigh.L": 0.085, "shin.R": 0.06, "shin.L": 0.06}}

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	api.projectile({"id": "mage_orb", "speed": ORB_SPEED, "gravity": 0.0, "radius": 0.3, "life": 2.5,
		"damage_type": "magical", "effect": "burn", "effect_stacks": ORB_BURN, "splash_radius": ORB_RADIUS,
		"color": FIRE, "hit_sound": "fireball_impact", "mark": "scorch"})
	api.vfx({"id": "mage_lance", "play": MageFx.lance})
	api.vfx({"id": "mage_ring", "play": MageFx.hand_ring})
	api.vfx({"id": "mage_circle", "play": MageFx.circle})
	api.vfx({"id": "mage_pillar", "play": MageFx.pillar})
	api.vfx({"id": "mage_burst", "play": MageFx.burst})
	# The spells of one hand are cast from the waist up while she flies on; the burst takes all of her.
	for clip: String in ["cast", "lance", "call"]:
		api.animation({"id": "mage_" + clip, "clip": clip, "blend": 0.1, "upper": true, "aim": true, "flare": 1.0})
	api.animation({"id": "mage_burst", "clip": "burst", "blend": 0.08, "flare": 1.0})
	api.animation({"id": "mage_hurt", "clip": "hurt", "upper": true})
	_register_abilities()
	_register_items()
	api.character({"id": "mage", "color": FIRE, "model": "models/mage.glb",
		"without": ["skill_sprint", "skill_slide", "skill_dash"],
		"animations": {"hurt": "mage_hurt", "cast": "mage_cast", "attack_heavy": "mage_burst"}, "lean": LEAN, "swings": [CLOAK],
		"surfaces": LOOK,
		"items": {"mage_orb": 1, "mage_lance": 1, "mage_pillar": 1, "mage_levitation": 1, "mage_union": 1, "mage_burst": 1}})
	api.on("damage.before", _on_damage_before)


func _register_abilities() -> void:
	api.ability({"id": "fire_orb", "bind": "mouse_left", "mana_cost": ORB_MANA, "cooldown": ORB_COOLDOWN, "charges": ORB_CHARGES,
		"charges_per_extra_copy": 1, "reach": 60.0, "color": FIRE, "effects": {"burn": ORB_BURN}, "use": _use_orb,
		"play": _play_orb, "animation": "mage_cast", "preview": "cast", "sound": "mage_orb"})
	api.ability({"id": "blood_lance", "bind": "mouse_right", "cooldown": LANCE_COOLDOWN, "reach": LANCE_REACH, "color": BLOOD,
		"effects": {"bleed": LANCE_BLEED}, "use": _use_lance, "play": _play_lance, "animation": "mage_lance", "preview": "cast",
		"sound": "mage_lance"})
	api.ability({"id": "fire_pillar", "bind": "C", "mana_cost": PILLAR_MANA, "cooldown": PILLAR_COOLDOWN, "reach": PILLAR_REACH,
		"zone": PILLAR_RADIUS, "color": FIRE, "effects": {"burn": PILLAR_BURN}, "use": _use_pillar, "play": _play_pillar,
		"animation": "mage_call", "preview": "cast", "sound": "mage_pillar"})
	api.ability({"id": "blood_burst", "special": true, "bind": "F", "mana_cost": BURST_MANA, "cooldown": BURST_COOLDOWN,
		"reach": BURST_RADIUS, "color": BLOOD, "effects": {"bleed": BURST_BLEED}, "use": _use_burst, "play": _play_burst,
		"animation": "mage_burst", "preview": "heavy", "sound": "mage_burst"})


func _register_items() -> void:
	_item("mage_orb", {"ability": "fire_orb", "values": {"damage": ORB_DAMAGE, "radius": [ORB_RADIUS, 0.0, "UNIT_METRES"],
		"burn": ORB_BURN}})
	_item("mage_lance", {"ability": "blood_lance", "values": {"damage": LANCE_DAMAGE, "price": LANCE_PRICE, "heal": LANCE_HEAL,
		"bleed": LANCE_BLEED}})
	_item("mage_pillar", {"ability": "fire_pillar", "values": {"damage": PILLAR_DAMAGE,
		"radius": [PILLAR_RADIUS, 0.0, "UNIT_METRES"], "burn": PILLAR_BURN}})
	_item("mage_levitation", {"stats": {"flight": 1.0, "mana_regen": MANA_REGEN},
		"values": {"height": [PlayerMotor.FLIGHT_CEILING, 0.0, "UNIT_METRES"], "mana": MANA_REGEN}})
	_item("mage_union", {"values": {"damage": [UNION, 0.0, "%"]}})
	_item("mage_burst", {"ability": "blood_burst", "values": {"damage": BURST_DAMAGE,
		"radius": [BURST_RADIUS, 0.0, "UNIT_METRES"], "bleed": BURST_BLEED, "heal": BURST_HEAL}})


func _item(id: String, d: Dictionary) -> void:
	d.merge({"id": id, "pack": "innate", "rarity": "innate", "hidden": true})
	api.item(d)


## Fire and blood feed each other.
func _on_damage_before(ctx: Dictionary) -> void:
	if ctx.attacker.kind != "player":
		return
	var world: World = ctx.world
	if world.ref_stacks(ctx.attacker, "mage_union") > 0 and Effects.stacks(world, ctx.target, "burn") > 0 \
			and Effects.stacks(world, ctx.target, "bleed") > 0:
		ctx.amount *= 1.0 + UNION / 100.0


## Server: runs fn(player) after `seconds`, if the caster is still alive then.
func _cast(world: World, caster: Dictionary, seconds: float, fn: Callable) -> void:
	world.after(seconds, func() -> void:
		var p: Player = world.players.get(caster.id)
		if p and p.alive:
			fn.call(p))


## Client: the same for what is only seen.
func _later(p: Player, seconds: float, fn: Callable) -> void:
	var wait := p.create_tween()
	wait.tween_interval(seconds)
	wait.tween_callback(func() -> void:
		if p.alive:
			fn.call())


## Client: rings of runes round the hand that casts.
func _ring(p: Player, color: Color, seconds: float) -> void:
	if p.world.fx_root():
		Fx.play("mage_ring", p.world.fx_root(), {"position": p.hand_position(p.middle()), "color": color, "duration": seconds,
			"player": p, "important": p.is_local})


# --- Fire --------------------------------------------------------------------

func _use_orb(world: World, caster: Dictionary, _stacks: int) -> void:
	_cast(world, caster, RELEASE, func(_p: Player) -> void:
		var aim := world.ref_aim(caster)
		world.projectiles.spawn("mage_orb", caster, aim.origin, (aim.dir as Vector3) * ORB_SPEED, ORB_DAMAGE,
			{"tags": {"source": "mage_orb"}}))


func _play_orb(p: Player) -> void:
	_ring(p, FIRE, 0.42)
	_later(p, RELEASE, func() -> void: p.kick_camera(Vector3(12.0, randf_range(-4.0, 4.0), 0.0)))


func _use_pillar(world: World, caster: Dictionary, _stacks: int) -> void:
	var at := world.zone_point(caster, PILLAR_REACH)
	world.push_event(["vfx", "mage_circle", at, {"radius": PILLAR_RADIUS, "duration": CALL_AT, "color": FIRE, "important": true}])
	_cast(world, caster, CALL_AT, func(_p: Player) -> void:
		world.push_event(["vfx", "mage_pillar", at, {"radius": PILLAR_RADIUS, "color": FIRE}])
		for body in _around(world, at + Vector3.UP, PILLAR_RADIUS):
			Combat.deal(world, caster, body, PILLAR_DAMAGE, "magical", 1.0, {"source": "mage_pillar", "explosion": true})
			Effects.apply(world, caster, body, "burn", -1.0, 1.0, PILLAR_BURN, "mage_pillar"))


func _play_pillar(p: Player) -> void:
	_ring(p, FIRE, 0.75)


# --- Blood -------------------------------------------------------------------

func _use_lance(world: World, caster: Dictionary, _stacks: int) -> void:
	var payer: Player = world.players.get(caster.id)
	if payer:
		payer.hp = maxf(payer.hp - LANCE_PRICE, minf(payer.hp, 1.0))
	_cast(world, caster, RELEASE, func(p: Player) -> void:
		world.counters.shots += 1
		var aim := world.ref_aim(caster)
		var from: Vector3 = aim.origin
		var way: Vector3 = aim.dir
		var wall := p.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, from + way * LANCE_REACH, 1))
		var far := LANCE_REACH if wall.is_empty() else from.distance_to(wall.position)
		world.objects.strike_ray(p, from, from + way * far)
		world.push_event(["shot", caster.id, from, from + way * far, "mage_lance"])
		# The first as the player saw it, the ones behind where they stand.
		var first := world.shot_ray(caster, from, way, far, LANCE_WIDE)
		var hits: Array[Dictionary] = []
		if first.body.kind != "none":
			hits.append(first.body)
		for i in world.enemies.size:
			if world.enemies.alive[i] == 0 or first.enemy == i:
				continue
			var to := world.enemies.center_of(i) - from
			var along := to.dot(way)
			if along > 0.0 and along < far and (to - way * along).length() < world.enemies.radius_of(i) * 1.2 + LANCE_WIDE:
				hits.append({"kind": "enemy", "id": i})
		for body in hits:
			Combat.deal(world, caster, body, LANCE_DAMAGE, "magical", 1.0, {"source": "mage_lance"})
			Effects.apply(world, caster, body, "bleed", -1.0, 1.0, LANCE_BLEED, "mage_lance")
		world.ref_heal(caster, LANCE_HEAL * mini(hits.size(), LANCE_FED)))


func _play_lance(p: Player) -> void:
	_ring(p, BLOOD, 0.42)
	_later(p, RELEASE, func() -> void:
		if p.is_local:  # the others draw the server's "shot"
			p.world.fx_shot(p, LANCE_REACH, "mage_lance")
			p.kick_camera(Vector3(20.0, randf_range(-6.0, 6.0), 0.0)))


func _use_burst(world: World, caster: Dictionary, _stacks: int) -> void:
	_cast(world, caster, BURST_AT, func(p: Player) -> void:
		var at := p.middle()
		world.push_event(["vfx", "mage_burst", at, {"radius": BURST_RADIUS, "color": BLOOD, "important": true}])
		var bodies := _around(world, at, BURST_RADIUS)
		for body in bodies:
			Combat.deal(world, caster, body, BURST_DAMAGE, "magical", 1.0, {"source": "mage_burst", "explosion": true})
			Effects.apply(world, caster, body, "bleed", -1.0, 1.0, BURST_BLEED, "mage_burst")
		world.ref_heal(caster, BURST_HEAL * mini(bodies.size(), BURST_FED)))


func _play_burst(p: Player) -> void:
	_later(p, BURST_AT, func() -> void: p.kick_camera(Vector3(-40.0, 0.0, 10.0)))


## The enemies a blast of this radius reaches.
func _around(world: World, at: Vector3, radius: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in world.enemies.size:
		if world.enemies.alive[i] == 1 and world.enemies.center_of(i).distance_to(at) <= radius + world.enemies.radius_of(i):
			out.append({"kind": "enemy", "id": i})
	return out
