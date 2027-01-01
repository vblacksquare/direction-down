extends RefCounted
## Ruda, the mage: a faceless metal heroine of fire and blood who floats instead of walking. She has no weapon, no
## sprint, slide or strafe. Fire lights everyone round her; a beam of arterial blood runs for as long as it is held and
## paid for with mana; what her blood hurts is defiled: slow, and weak against magic. What dies defiled and burning leaves
## her mana for the rest of the run, and with it a stronger beam. Her ultimate sinks the ground in venous blood, where one
## fire lights all.
## Her movement is the "flight" stat (PlayerMotor), her looks tools/blender/ruda.py, the light of her spells RudaFx.

const RudaFx := preload("ruda_fx.gd")
const RudaBeam := preload("ruda_beam.gd")
const RudaSea := preload("ruda_sea.gd")
const RudaGather := preload("ruda_gather.gd")
const RudaWake := preload("ruda_wake.gd")
const RudaHoard := preload("ruda_hoard.gd")

const FIRE := Color(1.0, 0.36, 0.08)
## Arterial blood, full of air, and venous blood, dark and thick.
const BLOOD := Color(0.95, 0.04, 0.05)
const VEIN := Color(0.42, 0.02, 0.07)

## Seconds from the click until the fire is torn out of the ground and until the arms are thrown open: in the clips
## (tools/blender/ruda_clips.py: CALL_AT, BURST_AT), and how much faster the game plays the first.
const CALL_AT := 0.45
const CALL_SPEED := 1.6
const FIRE_AT := CALL_AT / CALL_SPEED
const BURST_AT := 0.50
## The spells of items (Player.play_cast) leave her hand then (cast in the clips).
const RELEASE := 0.18

## Her own body (CharacterDef.stats): how fast she goes, in the air as over the ground, climbs and sinks, m/s, and how high
## over the ground she can get, metres.
const BODY := {"move_speed": 6.0, "flight_climb": 7.2, "flight_sink": 9.6, "flight_ceiling": 36.0,
	"flight_over_land": 1.0}

## More mana comes back than others get: she has no weapon that would bring any.
const MANA_REGEN := 3.0

const FIRE_DAMAGE := 8.0
const FIRE_RADIUS := 10.0
## Every fire leaves all the stacks a burning can have, weak ones (FIRE_LEVELS "burn"): a shorter cooldown has no more
## stacks to pile up, and they do not prolong a stronger burning (Effects.lasts).
const FIRE_BURN := 5
const FIRE_COOLDOWN := 3.75
## Lights many at once: it sets off what items do on a hit half as often.
const FIRE_PROC := 0.5
## Metres up and down from the ground under her that her circles still reach.
const REACH_UP := 16.0

## Per second, the second a share of her full mana, percent.
const BEAM_DAMAGE := 50.0
## What a level adds to the first of them.
const BEAM_STEP := 3.0
const BEAM_SHARE := 20.0
const SHARE_STEP := 5.0
## Mana a second, what a level takes off it and where that ends.
const BEAM_MANA := 12.0
const MANA_STEP := -0.5
const MANA_END := 8.0
const BEAM_REACH := 30.0
## Seconds between its pulses.
const BEAM_PULSE := 0.1

## Defilement: what a stack does, percent, how many there may be, how long they last and how often her blood adds one to
## the same body, seconds.
const DEFILED_SLOW := 12.0
const DEFILED_MAGIC := 10.0
const DEFILED_STACKS := 5
const DEFILED_TIME := 8.0
const DEFILED_EVERY := 2.0
## How much of a stack's own is left in a variation of it (star_ruda.gd).
const STAR_FAINT := 0.4
## The stats a stack takes from an enemy beyond what the effect does by itself, as levels add to it (_bind). The first,
## the slow, is not set as a stat: it counts with the effects' slows (EnemyWorld.slow_more).
const BOUND := ["move_speed_pct", "attack_speed_pct", "damage_pct"]
const BOUND_BY := "core:ruda_defiled"

## Full mana for every enemy she kills that is defiled and burns. Handed out together this often, seconds: a horde dies at once; of so
## many of them the blood is seen flying to her.
const HOARD := 1.0
const HOARD_EVERY := 1.0
const HOARD_SEEN := 6
## What a kill the hoard counts gives besides, from nothing: health, and mana back.
const KILL_LEVELS := {"kill_heal": [0.0, 2.0], "kill_mana": [0.0, 1.0]}

## The field round her in which enemy shots fly slower by FIELD_SLOW % (the stats "shot_field" and "shot_field_slow"): its
## radius, metres, wide enough that one of 18 m/s takes a second from its edge to her; how much wider a level and each
## point of hoarded mana make it, and where it ends.
const FIELD := 9.0
const FIELD_SLOW := 50.0
const FIELD_LEVEL := 0.5
const FIELD_STEP := 0.01
const FIELD_END := 15.0
## What a level adds to the slow of the shots and where that ends; and to how much less a shot that ends in the field
## deals (the stat "shot_field_less"), which starts at nothing.
const SLOW_STEP := 2.5
const SLOW_END := 75.0
const LESS_STEP := 15.0
const LESS_END := 60.0
## The names are those of the stats, so that a level raises each of them alone.
const FIELD_LEVELS := {"radius": [FIELD, FIELD_LEVEL, "UNIT_METRES", FIELD_END],
	"shot_field_slow": [FIELD_SLOW, SLOW_STEP, "%", SLOW_END], "shot_field_less": [0.0, LESS_STEP, "%", LESS_END]}

const SEA_RADIUS := 18.0
const SEA_TIME := 15.0
const SEA_COOLDOWN := 45.0
const SEA_BURN := 5
## Seconds between two waves of fire drawn over the same blood.
const SEA_WAVE := 0.5
## Slow in the sea ("slow" in SEA_LEVELS): a stack of "sea_drag" is this much, percent. Whoever wades has as many as the
## level says, anew this often, seconds, and keeps them this long out of it.
const DRAG_STACK := 5.0
const DRAG_EVERY := 0.5
const DRAG_TIME := 0.7
## One fire in the sea that lights this many is a deed (the achievement "ruda_pyre").
const PYRE := 12
## Fire runs outward: it gets to the bodies in so many steps, on time with the front that is seen (RudaFx.wave).
const FRONT_STEPS := 7

## What grows with a level of each ability and passive: [at level 1, each further level, unit, where it stops]. The
## ability and its card share them. A step is half a level (StatLevels.points). "burn": how strong the burning is that
## the fire leaves, percent.
## A step of 0: no level raises it, it would be worth too little (docs/rebalance/heroes.md).
## The beam's "damage" and "mana_cost" are those of one pulse.
const BEAM_LEVELS := {"damage": [BEAM_DAMAGE * BEAM_PULSE, BEAM_STEP * BEAM_PULSE], "reach": [BEAM_REACH, 0.0, "UNIT_METRES"],
	"mana_cost": [BEAM_MANA * BEAM_PULSE, MANA_STEP * BEAM_PULSE, "", MANA_END * BEAM_PULSE],
	"mana_share": [BEAM_SHARE, SHARE_STEP, "%"]}
const FIRE_LEVELS := {"damage": [FIRE_DAMAGE, 1.25], "burn": [20.0, 2.0, "%"], "radius": [FIRE_RADIUS, 2.5, "UNIT_METRES", 20.0],
	"cooldown": [FIRE_COOLDOWN, -0.2, "UNIT_SECONDS", 2.95]}
const SEA_LEVELS := {"radius": [SEA_RADIUS, 0.0, "UNIT_METRES"], "burn": [80.0, 4.0, "%"],
	"time": [SEA_TIME, 1.0, "UNIT_SECONDS", 25.0], "cooldown": [SEA_COOLDOWN, -2.5, "UNIT_SECONDS", 30.0],
	"slow": [0.0, 5.0, "%", 40.0]}
## A stack of defilement, percent: the magic damage taken, the slow, and how much more seldom and weaker the enemy hits.
const DEFILED_LEVELS := {"magic": [DEFILED_MAGIC, 1.0, "%", 18.0], "defiled_slow": [DEFILED_SLOW, 1.5, "%", 18.0],
	"defiled_haste": [0.0, 1.0, "%", 8.0], "defiled_damage": [0.0, 1.0, "%", 8.0]}
const DEFILED_TIME_LEVELS := [DEFILED_TIME, 0.0, "UNIT_SECONDS"]
const HOARD_LEVELS := [HOARD, 0.125]
## What each of her own is worth at its first level (ItemDef.power), and her body (CharacterDef.power):
## docs/balance-units.md, section 7.
const POWER := {"ruda_fire": 8.2, "ruda_beam": 9.7, "ruda_levitation": 9.0, "ruda_defilement": 8.7,
	"ruda_hoard": 0.4, "ruda_field": 9.0, "ruda_sea": 8.0}
const BODY_POWER := 13.5
## What each further copy of the levitation adds. Her speed has to have an end: this much over the first copy, m/s.
const FLIGHT_STEP := {"flight": 0.0, "mana_regen": 0.25, "move_speed": 0.35, "flight_climb": 0.0, "armor": 2.0,
	"max_mana": 6.0}
const FLIGHT_ENDS := {"move_speed": 7.0}

## How she is carried in the air (CharacterDef.lean), how her body answers going, stopping and turning with the "sway_"
## clips of her model (CharacterDef.sway) and how her cloak hangs (CharacterDef.swings).
const LEAN := {"forward": 32.0, "back": 20.0, "side": 27.0, "bank": 20.0, "climb": 12.0, "speed": 6.0, "ground": 0.45, "look": 0.5}
const SWAY := {"speed": 6.0, "climb": 5.0, "turn": 3.5, "ground": 0.45}
## Her metal and her cloak in the game's cel shading (CharacterDef.surfaces): dark steel with a hard glint and blood that
## beats through its tubes and runes, cloth whose torn hem smoulders.
const LOOK := {
	"ruda_steel": {"brightness": 0.82, "occlusion": 0.55, "relief": 0.2, "shine": 0.4, "glow": 4.1, "pulse": 1.0},
	"ruda_cloth": {"tone": Color(0.248, 0.233, 0.276, 0.3), "brightness": 1.16, "relief": 0.5, "embers": 1.25},
}
const CLOAK := {"chains": ["cloak_in_1.R", "cloak_out_1.R", "cloak_in_1.L", "cloak_out_1.L"], "stiffness": 1.4, "drag": 0.22,
	"gravity": 0.9, "radius": 0.02, "tip": 0.16, "floor": 0.07, "fall": 2.5, "behind": {"hips": 0.03},
	"off": {"hips": 0.11, "thigh.R": 0.085, "thigh.L": 0.085, "shin.R": 0.06, "shin.L": 0.06}}

var api: ModApi
## What a dead star makes of her abilities: star_ruda.gd, set by dead_star.gd.
var star: Object
## [player, body] (World.encode_ref) -> run time from which her blood adds the next stack.
var _defiles_at: Dictionary = {}
## Peer id -> mana won and not handed out yet.
var _won: Dictionary = {}
## The same keys -> the part of a point of mana that is not handed out yet.
var _left: Dictionary = {}
## World.encode_ref of a defiled enemy -> what one stack takes from it, percent, in the order of BOUND: the most of all who
## defiled it.
var _bound: Dictionary = {}
## The ground sunk in blood: {"world", "at", "radius", "until": run time, "burn": how strong its fire is, "lit": encoded body -> true: set on fire this tick,
## "drawn": run time of its last wave of fire, "drag": stacks of "sea_drag" on who wades in it}.
var _seas: Array[Dictionary] = []
## A front of fire gets to a body now: what it lights sets no blood on fire, its spell has seen to that.
var _running := false


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	api.damage_type({"id": "blood", "color": Color(1.0, 0.24, 0.24), "flash": Color(2.4, 0.7, 0.7), "defence": "magic", "barrier": "magical"})
	# Not control: what resists control would not be weaker against magic either.
	api.effect({"id": "defiled", "color": Color(0.52, 0.0, 0.016), "priority": 35, "tint": 0.4, "coils": true, "duration": DEFILED_TIME,
		"max_stacks": DEFILED_STACKS, "move_speed_pct": -DEFILED_SLOW, "magic_resist": -DEFILED_MAGIC, "mark": "blood"})
	api.effect({"id": "sea_drag", "color": VEIN, "tint": 0.0, "duration": DRAG_TIME,
		"max_stacks": roundi(SEA_LEVELS.slow[3] / DRAG_STACK), "move_speed_pct": -DRAG_STACK})
	api.ground_mark({"id": "blood", "size": 0.7, "color": Color(0.2, 0.006, 0.014, 0.9), "life": 18.0, "dry": 0.5, "wash": 1.5, "count": 256})
	api.vfx({"id": "ruda_gather", "play": RudaGather.play})
	api.vfx({"id": "ruda_wave", "play": RudaFx.wave})
	api.vfx({"id": "ruda_beam", "play": RudaBeam.play})
	api.vfx({"id": "ruda_sea", "play": RudaSea.play})
	api.vfx({"id": "ruda_wake", "play": RudaWake.play})
	api.vfx({"id": "ruda_lift", "play": RudaWake.lift})
	api.vfx({"id": "ruda_hoard", "play": RudaHoard.play})
	api.vfx({"id": "ruda_hoarded", "play": _tell_hoarded, "warmup": false})
	# The spells are cast from the waist up while she flies on, and with all of her where she hangs still; the ultimate takes
	# all of her anyway.
	api.animation({"id": "ruda_cast", "clip": "cast", "blend": 0.1, "upper": true, "aim": true, "legs": 0.6, "flare": 1.0})
	api.animation({"id": "ruda_call", "clip": "call", "speed": CALL_SPEED, "blend": 0.08, "upper": true, "legs": 1.0, "flare": 1.0})
	api.animation({"id": "ruda_channel", "clip": "channel", "blend": 0.12, "upper": true, "aim": true, "legs": 0.8, "flare": 1.0, "held": 0.35})
	api.animation({"id": "ruda_burst", "clip": "burst", "blend": 0.08, "flare": 1.0})
	api.animation({"id": "ruda_hurt", "clip": "hurt", "upper": true})
	_register_abilities()
	_register_items()
	api.character({"id": "ruda", "power": BODY_POWER, "color": FIRE, "model": "models/ruda.glb", "stats": BODY,
		"without": ["skill_sprint", "skill_slide", "skill_dash"], "no_growth": ["skill_jump"],
		"animations": {"hurt": "ruda_hurt", "cast": "ruda_cast", "attack_heavy": "ruda_burst"}, "lean": LEAN, "sway": SWAY,
		"swings": [CLOAK],
		"surfaces": LOOK, "aura": "ruda_wake", "stance": {"clip": "call", "at": 0.5, "then": "ready"},
		"items": {"ruda_beam": 1, "ruda_fire": 1, "ruda_levitation": 1, "ruda_defilement": 1, "ruda_hoard": 1, "ruda_field": 1,
			"ruda_sea": 1}})
	api.on("damage.before", _on_damage_before)
	api.on("damage.after", _on_damage_after)
	api.on("effect.apply", _on_effect, 100)
	api.on("effect.expire", _on_expire)
	api.on("enemy.killed", _on_kill)
	api.on("run.started", _on_run)
	api.on("level.changed", _forget)


func _register_abilities() -> void:
	api.ability({"id": "artery", "bind": "mouse_left", "armed": false, "mana_cost": BEAM_MANA * BEAM_PULSE, "reach": BEAM_REACH,
		"upgrades": BEAM_LEVELS,
		"color": BLOOD, "effects": {"defiled": 1}, "vfx": {"beam": "ruda_beam"}, "animation": "ruda_channel", "preview": "cast",
		"impact": {"force": "light", "stop": 0.0},  # a stream: it never stops anything
		"weapon": {"class": "beam", "damage": BEAM_DAMAGE * BEAM_PULSE, "scaling": {"max_mana": BEAM_SHARE / 100.0 * BEAM_PULSE},
			"damage_type": "blood", "proc": 0.25, "reach": BEAM_REACH, "interval": BEAM_PULSE, "heat_time": 0.0, "ramp_damage": 1.0,
			"loop_sound": "ruda_beam", "mark": "blood"}})
	api.ability({"id": "ignition", "bind": "mouse_right", "hold": true, "cooldown": FIRE_COOLDOWN, "reach": FIRE_RADIUS, "color": FIRE,
		"effects": {"burn": FIRE_BURN}, "use": _use_fire, "play": _play_fire, "animation": "ruda_call", "preview": "cast",
		"sound": "ruda_fire", "upgrades": FIRE_LEVELS,
		"facts": [{"name": "damage", "value": FIRE_DAMAGE}, {"name": "radius", "value": FIRE_RADIUS, "unit": "UNIT_METRES"}]})
	api.ability({"id": "blood_sea", "special": true, "bind": "F", "cooldown": SEA_COOLDOWN, "reach": SEA_RADIUS, "color": VEIN,
		"use": _use_sea, "play": _play_sea, "animation": "ruda_burst", "preview": "heavy", "sound": "ruda_sea",
		"upgrades": SEA_LEVELS,
		"facts": [{"name": "radius", "value": SEA_RADIUS, "unit": "UNIT_METRES"}, {"name": "time", "value": SEA_TIME, "unit": "UNIT_SECONDS"}]})


func _register_items() -> void:
	_item("ruda_fire", {"ability": "ignition", "values": {"damage": FIRE_LEVELS.damage, "radius": FIRE_LEVELS.radius,
		"burn": FIRE_LEVELS.burn, "stacks": FIRE_BURN}})
	_item("ruda_beam", {"ability": "artery", "values": {"damage": [BEAM_DAMAGE, BEAM_STEP], "mana_share": BEAM_LEVELS.mana_share,
		"mana_cost": [BEAM_MANA, MANA_STEP, "", MANA_END], "every": [DEFILED_EVERY, 0.0, "UNIT_SECONDS"]}})
	_item("ruda_levitation", {"stats": {"flight": 1.0, "mana_regen": MANA_REGEN}, "growth": FLIGHT_STEP,
		"ends": FLIGHT_ENDS,
		"values": {"height": [BODY.flight_ceiling, 0.0, "UNIT_METRES"], "regen": [MANA_REGEN, FLIGHT_STEP.mana_regen]}})
	_item("ruda_defilement", {"values": DEFILED_LEVELS.merged({"stacks": DEFILED_STACKS, "time": DEFILED_TIME_LEVELS})})
	_item("ruda_hoard", {"counts": "ruda_hoarded", "values": KILL_LEVELS.merged({"mana": HOARD_LEVELS})})
	_item("ruda_field", {"stats": {ProjectileWorld.FIELD: FIELD},
		"growth": {ProjectileWorld.FIELD: FIELD_LEVEL, ProjectileWorld.FIELD_SLOW: SLOW_STEP, ProjectileWorld.FIELD_LESS: LESS_STEP},
		"ends": {ProjectileWorld.FIELD: FIELD_END, ProjectileWorld.FIELD_SLOW: SLOW_END - FIELD_SLOW,
			ProjectileWorld.FIELD_LESS: LESS_END},
		"values": FIELD_LEVELS.merged({"step": [FIELD_STEP * 100.0, 0.0, "UNIT_CENTIMETRES"]})})
	_item("ruda_sea", {"ability": "blood_sea", "values": {"radius": SEA_LEVELS.radius,
		"time": SEA_LEVELS.time, "burn": SEA_LEVELS.burn, "slow": SEA_LEVELS.slow, "stacks": SEA_BURN}})
	# What the hoard has gathered: an item, so that it is saved with the run and both sides count the same full mana. In no
	# pack: nobody is told of it, the hoard's icon shows how many there are.
	api.item({"id": "ruda_hoarded", "rarity": "innate", "hidden": true, "droppable": false, "power": 0.0,
		"stats": {"max_mana": 1.0, ProjectileWorld.FIELD: FIELD_STEP}})


func _item(id: String, d: Dictionary) -> void:
	d.merge({"id": id, "pack": "innate", "rarity": "innate", "hidden": true, "levels": true, "power": POWER[id]})
	api.item(d)


## Nothing of the last run or level goes on.
func _forget(ctx: Dictionary) -> void:
	_defiles_at.clear()
	_bound.clear()
	_seas = _seas.filter(func(sea: Dictionary) -> bool: return is_instance_valid(sea.world) and sea.world != ctx.world)


func _on_run(ctx: Dictionary) -> void:
	_forget(ctx)
	_won.clear()
	_left.clear()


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


## Where the ground is under a player, however high she is.
func _under(p: Player) -> Vector3:
	return Vector3(p.position.x, p.world.level.height_at(p.position.x, p.position.z), p.position.z)


## The enemies in a circle on the ground, at whatever height in it.
func _around(world: World, at: Vector3, radius: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in world.enemies.size:
		if world.enemies.alive[i] == 1 and _within(world, i, at, radius):
			out.append({"kind": "enemy", "id": i})
	return out


func _within(world: World, i: int, at: Vector3, radius: float) -> bool:
	# (At its height nearest to there: the middle of the largest is far above the ground its feet burn on.)
	var way := world.enemies.body_at(i, at) - at
	return absf(way.y) <= REACH_UP and _flat(way) <= radius + world.enemies.radius_of(i)


# --- Fire --------------------------------------------------------------------

func _use_fire(world: World, caster: Dictionary, level: int) -> void:
	var fire: AbilityDef = Content.abilities.ignition
	var radius := fire.upgrade("radius", world.stat_level(caster, fire.id, "radius", level))
	_cast(world, caster, FIRE_AT, func(p: Player) -> void:
		var at := _under(p)
		for sea in _seas_of(world):
			# The blood under them catches fire once, from the nearest of them, however many are lit.
			var lit := _around(world, at, radius).filter(func(body: Dictionary) -> bool: return _within(world, body.id, sea.at, sea.radius))
			if lit.is_empty():
				continue
			var far := func(body: Dictionary) -> float: return _flat(world.enemies.pos[body.id] - at)
			var first: Dictionary = lit.reduce(func(a: Dictionary, b: Dictionary) -> Dictionary: return a if far.call(a) <= far.call(b) else b)
			var bodies := {}
			for body: Dictionary in lit:
				bodies[body.id] = true
			var from := world.enemies.pos[first.id]
			world.after(RudaFx.front_at(far.call(first), radius), func() -> void: _run_fire(world, sea, caster, bodies, from))
		_spread(world, at, radius, at, func(body: Dictionary) -> void:
			Combat.deal(world, caster, body, fire.upgrade("damage", world.stat_level(caster, fire.id, "damage", level)), "magical", FIRE_PROC, {"source": "ruda_fire", "explosion": true})
			Effects.apply(world, caster, body, "burn", -1.0, fire.upgrade("burn", world.stat_level(caster, fire.id, "burn", level)) / 100.0, FIRE_BURN, "ruda_fire")))


## A front of fire runs over the circle from the point `from` in it: fn(body) for every enemy as it gets there, each once.
func _spread(world: World, at: Vector3, radius: float, from: Vector3, fn: Callable) -> void:
	var reach := radius + _flat(from - at)
	var met := {}
	for k in range(1, FRONT_STEPS + 1):
		var gone := float(k) / FRONT_STEPS
		world.after(RudaFx.front_time(radius) * gone, func() -> void:
			_running = true
			for body in _around(world, at, radius):
				if not met.has(body.id) and (k == FRONT_STEPS or _within(world, body.id, from, reach * (1.0 - pow(1.0 - gone, 2.0)))):
					met[body.id] = true
					fn.call(body)
			_running = false)


static func _flat(way: Vector3) -> float:
	return Vector2(way.x, way.z).length()


func _play_fire(p: Player) -> void:
	if p.world.fx_root() == null:
		return
	Fx.play("ruda_gather", p.world.fx_root(), {"position": p.position, "player": p, "seconds": FIRE_AT, "important": p.is_local})
	_later(p, FIRE_AT, func() -> void:
		Fx.play("ruda_wave", p.world.fx_root(), {"position": _under(p),
			"radius": (Content.abilities.ignition as AbilityDef).upgrade("radius", p.level_of("ignition", "radius")), "important": p.is_local})
		p.kick_camera(Vector3(-14.0, 0.0, randf_range(-4.0, 4.0))))


# --- Blood -------------------------------------------------------------------

## A level of "mana_share" raises the share of full mana her beam hits with; the weapon's own scaling stays the first.
func _on_damage_before(ctx: Dictionary) -> void:
	if ctx.tags.get("source", "") != "artery" or ctx.attacker.kind != "player":
		return
	var p: Player = (ctx.world as World).players.get(ctx.attacker.id)
	if p == null:
		return
	var def: AbilityDef = Content.abilities.artery
	var more := def.upgrade("mana_share", p.level_of(def.id, "mana_share")) / BEAM_SHARE - 1.0
	if more <= 0.0:
		return
	var whole := def.weapon_damage(p.level_of(def.id, "damage"), p.stats)
	ctx.amount *= 1.0 + more * float(def.weapon.scaling.max_mana) * float(p.stats.max_mana) / whole


## Whatever her blood hurts is defiled, by one stack in DEFILED_EVERY seconds however often it is hit.
func _on_damage_after(ctx: Dictionary) -> void:
	if ctx.type != "blood" or ctx.killed or ctx.evaded or ctx.amount <= 0.0:
		return
	var world: World = ctx.world
	var own := world.ref_variation(ctx.attacker, "ruda_defilement")
	if own == "":
		return
	var key := [world.encode_ref(ctx.attacker), world.encode_ref(ctx.target)]
	# A clean body may be another one in the same slot.
	var clean := Effects.stacks(world, ctx.target, "defiled") == 0
	if not clean and world.run_time < float(_defiles_at.get(key, 0.0)):
		return
	var def: ItemDef = Content.items.ruda_defilement
	# What a dead star has made of it is weaker of itself, and does more (star_ruda.gd): it has numbers of its own, the
	# same gains on a fainter stack. One of a mod may have none.
	var changed := own != def.id
	var numbers: ItemDef = Content.items[own]
	var faint := 1.0
	if not numbers.values.has("magic"):
		numbers = def
		faint = STAR_FAINT
	var told := func(name: String) -> float: return numbers.value(name, world.ref_stacks(ctx.attacker, own, name))
	var time := def.value("time", world.ref_stacks(ctx.attacker, own, "" if changed else "time"))
	if Effects.apply(world, ctx.attacker, ctx.target, "defiled", time, told.call("magic") / DEFILED_MAGIC * faint, 1, own):
		_defiles_at[key] = world.run_time + DEFILED_EVERY
		if ctx.target.kind == "enemy":
			_bind(world, ctx.target, clean, [maxf(told.call("defiled_slow") - DEFILED_SLOW, 0.0),
				told.call("defiled_haste"), told.call("defiled_damage")])
		if changed:
			star.defiled(world, ctx.attacker, ctx.target, Effects.stacks(world, ctx.target, "defiled"), own)


## What levels add to a stack that the effect has no numbers for, set on the enemy for as long as it is defiled.
## each: of one stack, in the order of BOUND.
func _bind(world: World, target: Dictionary, clean: bool, each: Array) -> void:
	var code := world.encode_ref(target)
	var had: Array = [] if clean else _bound.get(code, [])
	for i in had.size():
		each[i] = maxf(each[i], had[i])
	if each.max() <= 0.0:
		return
	_bound[code] = each
	var stacks := Effects.stacks(world, target, "defiled")
	var stats := {}
	for i in range(1, BOUND.size()):
		if each[i] > 0.0:
			stats[BOUND[i]] = -each[i] * stacks
	world.set_modifier(target, BOUND_BY, stats)
	# A stat would multiply with the effects' slows: with another one on the enemy the two would pass their limit.
	world.enemies.slow_more(int(target.id), each[0] * stacks)


func _on_expire(ctx: Dictionary) -> void:
	if ctx.effect != "defiled" or ctx.target.kind != "enemy" or _bound.is_empty():
		return
	var world: World = ctx.world
	if _bound.erase(world.encode_ref(ctx.target)):
		world.set_modifier(ctx.target, BOUND_BY, {})
		world.enemies.slow_more(int(ctx.target.id), 0.0)


## An enemy that dies both defiled and burning leaves her mana, whatever killed it. The blow that kills brings its own half:
## her fire's touch counts as burning, her beam as defilement, for neither lays its effect on the dead.
func _on_kill(ctx: Dictionary) -> void:
	if ctx.attacker.get("kind") != "player":
		return
	var world: World = ctx.world
	var held := world.ref_variation(ctx.attacker, "ruda_hoard")
	if held == "":
		return
	var body := {"kind": "enemy", "id": ctx.enemy}
	var source := str(ctx.tags.get("source", ""))
	var root := Content.root_of(source)
	var burnt: bool = ctx.tags.get("effect", "") == "burn" or root == "ruda_fire" or Effects.stacks(world, body, "burn") > 0
	var defiled := source == "artery" or root == "ruda_beam" or Effects.stacks(world, body, "defiled") > 0
	if not (burnt and defiled):
		return
	var peer: int = ctx.attacker.id
	var key := [world.get_instance_id(), peer]
	_won[key] = int(_won.get(key, 0)) + 1
	if _won[key] <= HOARD_SEEN and held == "ruda_hoard":
		world.push_event(["vfx", "ruda_hoard", world.enemies.center_of(ctx.enemy), {"peer": peer}])
	if _won[key] == 1:
		world.after(HOARD_EVERY, func() -> void:
			var won := int(_won.get(key, 0))
			_won.erase(key)
			var p: Player = world.players.get(peer)
			var id := p.variation_of("ruda_hoard") if p else ""
			if won <= 0 or id == "":
				return
			# What a dead star has made of the hoard feeds her all the same.
			var hoard: ItemDef = Content.items[id]
			_feed(world, p, hoard, won)
			if id != "ruda_hoard":
				return
			# In whole points of mana: what is left of one goes into the next.
			var mana := won * hoard.value("mana", p.item_level(id, "mana")) + float(_left.get(key, 0.0))
			var whole := floori(mana + 0.001)
			_left[key] = mana - whole
			world.give_item(p, "ruda_hoarded", whole)
			api.count(peer, "core:ruda_hoard", whole)
			world.push_event(["vfx", "ruda_hoarded", p.middle(), {"peer": peer, "mana": float(whole), "important": true}]))


## Health and mana back for so many kills the hoard counts; a plain heal, not lifesteal.
func _feed(world: World, p: Player, hoard: ItemDef, won: int) -> void:
	if not p.alive:
		return
	var me := {"kind": "player", "id": p.peer_id}
	var heal := won * hoard.value("kill_heal", p.item_level(hoard.id, "kill_heal"))
	var back := won * hoard.value("kill_mana", p.item_level(hoard.id, "kill_mana"))
	if heal > 0.0:
		world.ref_heal(me, heal, me)
	if back > 0.0:
		world.restore_mana(me, back, me, "ruda_hoard")


## How much more mana she has now, for her alone.
static func _tell_hoarded(parent: Node3D, args: Dictionary) -> Node:
	var world := parent.get_parent() as World
	var p: Player = world.players.get(int(args.get("peer", 0))) if world else args.get("player")
	if p == null or not p.is_local:
		return null
	return Fx.show("damage_number", parent, {"position": p.middle() + Vector3.UP * 0.8, "color": UiStyle.mana, "duration": 1.9,
		"size": 1.2, "text": p.tr("RUDA_HOARDED") % roundi(float(args.get("mana", HOARD)))})


# --- The sea of blood --------------------------------------------------------

func _use_sea(world: World, caster: Dictionary, level: int) -> void:
	var def: AbilityDef = Content.abilities.blood_sea
	var radius := def.upgrade("radius", world.stat_level(caster, def.id, "radius", level))
	var time := def.upgrade("time", world.stat_level(caster, def.id, "time", level))
	_cast(world, caster, BURST_AT, func(p: Player) -> void:
		var at := _under(p)
		var sea := {"world": world, "at": at, "radius": radius, "until": world.run_time + time,
			"burn": def.upgrade("burn", world.stat_level(caster, def.id, "burn", level)) / 100.0, "lit": {}, "drawn": -INF,
			"drag": roundi(def.upgrade("slow", world.stat_level(caster, def.id, "slow", level)) / DRAG_STACK)}
		_seas.append(sea)
		if sea.drag > 0:
			_drag(world, sea, caster)
		world.push_event(["vfx", "ruda_sea", at, {"radius": radius, "duration": time, "important": true}]))


## Whoever wades in the blood is slowed by it for as long as it lies.
func _drag(world: World, sea: Dictionary, source: Dictionary) -> void:
	if not _seas_of(world).any(func(other: Dictionary) -> bool: return is_same(other, sea)):
		return
	for body in _around(world, sea.at, sea.radius):
		var short: int = sea.drag - Effects.stacks(world, body, "sea_drag")
		if short > 0:
			Effects.apply(world, source, body, "sea_drag", DRAG_TIME, 1.0, short)
		else:
			Effects.prolong(world, body, "sea_drag", DRAG_TIME)
	world.after(DRAG_EVERY, func() -> void: _drag(world, sea, source))


func _play_sea(p: Player) -> void:
	if p.world.fx_root() == null:
		return
	Fx.play("ruda_gather", p.world.fx_root(), {"position": p.position, "player": p, "seconds": BURST_AT, "blood": true, "size": 1.7,
		"important": true})
	_later(p, BURST_AT, func() -> void: p.kick_camera(Vector3(-40.0, 0.0, 10.0)))


## Somebody is set on fire, by whatever a player does: if he stands in the blood, the fire runs over all of it.
func _on_effect(ctx: Dictionary) -> void:
	if ctx.effect != "burn" or _seas.is_empty() or _running or ctx.cancel or ctx.source.get("kind") != "player" \
			or ctx.target.get("kind") != "enemy" or int(ctx.stacks) <= 0:
		return
	var world: World = ctx.world
	for sea in _seas_of(world):
		if not _within(world, ctx.target.id, sea.at, sea.radius):
			continue
		sea.lit[ctx.target.id] = true
		if sea.lit.size() == 1:
			var source: Dictionary = ctx.source
			var from := world.enemies.pos[ctx.target.id]
			# On the next tick, once for all who were lit in this one: an explosion of fire is one spark, not twenty.
			world.after(0.0, func() -> void:
				var lit: Dictionary = sea.lit
				sea.lit = {}
				_run_fire(world, sea, source, lit, from))


## The seas of this world that have not drained yet.
func _seas_of(world: World) -> Array[Dictionary]:
	_seas = _seas.filter(func(sea: Dictionary) -> bool: return is_instance_valid(sea.world) and sea.until > sea.world.run_time)
	return _seas.filter(func(sea: Dictionary) -> bool: return sea.world == world)


## The fire runs over the blood from the point `from`: one more stack of burning for everyone in it; only for the others, if
## it was one body that caught fire. lit: those who did, by their index.
func _run_fire(world: World, sea: Dictionary, source: Dictionary, lit: Dictionary, from: Vector3) -> void:
	var gets := func(body: Dictionary) -> bool: return lit.size() > 1 or not lit.has(body.id)
	var around := _around(world, sea.at, sea.radius)
	if not around.any(gets):
		return
	if around.size() >= PYRE:  # all who stand in the blood burn by it, the one that set it off too
		api.count(source.id, "core:ruda_pyre")
	_spread(world, sea.at, sea.radius, from, func(body: Dictionary) -> void:
		if gets.call(body):
			Effects.apply(world, source, body, "burn", -1.0, sea.burn, SEA_BURN, "ruda_sea"))
	if world.run_time - float(sea.drawn) >= SEA_WAVE:
		sea.drawn = world.run_time
		world.push_event(["vfx", "ruda_wave", sea.at, {"radius": sea.radius, "from": from, "lift": RudaSea.LEVEL + 0.08, "sound": "ruda_spread"}])
