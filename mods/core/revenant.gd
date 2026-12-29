extends RefCounted
## The revenant: a dead knight in a hooded robe with a two-handed sword, the one hero who has to come close. Two cuts and a
## wide blow that nothing hurts him through; a chain that brings the light ones to him and him to the heavy ones; a run that
## makes a ghost of him; a debt: half of what a blow took he can strike back out of whoever is near; and a duel with the
## strongest of them, which leaves its mark on his sword for the rest of the run if he wins it.
## His body, his clips and his look are made by tools/blender/revenant.py, what is seen of his abilities is revenant_fx.gd.
## The numbers and what they are worth: docs/rebalance/revenant.md.

const RevenantFx := preload("revenant_fx.gd")

const COLOR := Color(0.52, 0.55, 0.47)
const STEEL := Color(0.80, 0.84, 0.80)
const SOUL := Color(0.72, 0.86, 0.80)

## The blows of the combo in their order: two cuts and the wide one.
enum Blow { CUT, BACK, WIDE }
const DAMAGE := [48.0, 48.0, 80.0]
const REACH := [4.5, 4.5, 5.5]
## Half the angle each reaches, degrees.
const ANGLE := [60.0, 60.0, 90.0]
## Seconds to the next blow, and from the press to the moment the blade lands, at attack speed 1. The clips are made for it.
const PERIOD := [0.7, 0.7, 1.2]
const LANDS := [0.25, 0.25, 0.32]
const CLIPS := ["revenant_cut", "revenant_back", "revenant_wide"]
## Nothing hurts him for so long from the beginning of the wide blow. It gets shorter as the blow gets faster, or enough
## attack speed would make him invulnerable for good.
const SAFE := 0.5
## Seconds without a blow after which the combo begins anew.
const LULL := 1.6

## The chain: how far it reaches, how near the ray has to pass, m/s of what it pulls, and where what it pulled ends.
const CHAIN_REACH := 25.0
const CHAIN_WIDE := 0.8
const CHAIN_DAMAGE := 10.0
const CHAIN_MANA := 10.0
const CHAIN_COOLDOWN := 5.0
const CHAIN_OUT := 0.12
const PULL_SPEED := 32.0
const PULL_ENDS := 2.2
## The longest he can be on his way: a wall may hold him up.
const PULL_MOST := 1.0

## The ghost run: seconds of running before it, how long it holds, how long until the next, and what a blow that met
## somebody takes off that.
const RUN_FIRST := 2.0
const GHOST_TIME := 4.0
const GHOST_REST := 6.0
const REST_CUT := 1.0

## The debt: the share of a blow's damage that he may win back, for how long, and how much of his full health one blow of
## his that met somebody brings at most.
const DEBT_SHARE := 50.0
const DEBT_TIME := 3.0
const DEBT_BACK := 10.0

## The duel: how far it finds the strongest, how long it lasts, how much weaker the blows of all the others are, and how far
## from him the bound one gets before the chain takes it back.
const DUEL_REACH := 25.0
const DUEL_TIME := 8.0
const DUEL_SHIELD := 70.0
const DUEL_ROOM := 7.0
const DUEL_MANA := 20.0
const DUEL_COOLDOWN := 30.0
## Plain damage every blow of the sword has more for each duel he has won: a tenth of a white card, 15 of its 150 damage a
## minute, over the 69 blows he deals in one.
const DUEL_PRIZE := 0.2
## ... and health: a fifth of a white card, whose worth is 25.
const DUEL_HEALTH := 5.0

## What each is worth at its first level (ItemDef.power), and his body. A hero who fights hand to hand gets an advance of two
## legendary cards: the ruler counts every second as a second of hitting, and he spends some of them on the way.
const POWER := {"revenant_blade": 50.6, "revenant_chain": 9.0, "revenant_run": 12.6, "revenant_debt": 9.0, "revenant_duel": 9.0}
const MELEE_ADVANCE := 36.0
const BODY_POWER := CharacterDef.BODY_POWER - MELEE_ADVANCE

const BLADE_LEVELS := {"damage": [DAMAGE[Blow.CUT], 1.5], "wide_damage": [DAMAGE[Blow.WIDE], 2.5], "reach": [REACH[Blow.CUT], 0.1, "UNIT_METRES", 6.0]}
const CHAIN_LEVELS := {"damage": [CHAIN_DAMAGE, 4.0], "reach": [CHAIN_REACH, 1.0, "UNIT_METRES", 40.0],
	"cooldown": [CHAIN_COOLDOWN, -0.2, "UNIT_SECONDS", 2.5]}
const RUN_LEVELS := {"time": [GHOST_TIME, 0.0, "UNIT_SECONDS"], "rest": [GHOST_REST, -0.2, "UNIT_SECONDS", 4.0], "first": [RUN_FIRST, 0.0, "UNIT_SECONDS"]}
const DEBT_LEVELS := {"share": [DEBT_SHARE, 1.5, "%", 75.0], "back": [DEBT_BACK, 0.5, "%", 20.0], "time": [DEBT_TIME, 0.0, "UNIT_SECONDS"]}
const DUEL_LEVELS := {"time": [DUEL_TIME, 0.0, "UNIT_SECONDS"], "reach": [DUEL_REACH, 0.0, "UNIT_METRES"], "shield": [DUEL_SHIELD, 1.0, "%", 85.0],
	"cooldown": [DUEL_COOLDOWN, -0.75, "UNIT_SECONDS", 20.0]}

## His cloth, bones and leather and his sword in the game's cel shading (CharacterDef.surfaces). The occlusion in the sword's
## picture is only where it is bare steel, for the glint: the wrapped handle has none.
const LOOK := {
	"revenant_cloth": {"albedo": Color(1.0, 0.975, 0.9), "brightness": 0.86, "occlusion": 0.6, "relief": 0.45},
	"revenant_bones": {"albedo": Color(1.0, 0.955, 0.9), "brightness": 0.74, "occlusion": 0.0, "relief": 0.0},
	"revenant_sword": {"brightness": 1.0, "occlusion": 0.0, "relief": 0.0, "shine": 0.3},
}
## The robe below the thighs (CharacterDef.swings). The clips lay it over his legs; the springs only let it lag behind.
const ROBE := {"chains": ["robe_f_1", "robe_fr_1", "robe_r_1", "robe_br_1", "robe_b_1", "robe_bl_1", "robe_l_1", "robe_fl_1"],
	"stiffness": 2.6, "drag": 0.35, "gravity": 0.5, "radius": 0.02, "tip": 0.06, "floor": 0.04, "fall": 3.0,
	"off": {"thigh.R": 0.09, "thigh.L": 0.09, "shin.R": 0.075, "shin.L": 0.075}}

var api: ModApi
## Server: [world, peer] -> {"slot", "gen", "left": seconds, "wait": until the chain may take it back again}.
var _duels: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	RevenantFx.register(api)
	# ripe: a cut has met somebody, the wide blow may come. lull: seconds until the combo is forgotten. run, ghost, rest: the seconds of the ghost run. pull: seconds the
	# chain still draws him, to pull_to.
	api.motor_state({"revenant_ripe": false, "revenant_lull": 0.0, "revenant_run": 0.0, "revenant_ghost": 0.0, "revenant_rest": 0.0,
		"revenant_pull": 0.0, "revenant_to": Vector3.ZERO})
	api.animation({"id": "revenant_cut", "clip": "attack", "blend": 0.06, "upper": true, "aim": true, "legs": 1.0})
	api.animation({"id": "revenant_back", "clip": "attack_back", "blend": 0.06, "upper": true, "aim": true, "legs": 1.0})
	api.animation({"id": "revenant_wide", "clip": "attack_wide", "blend": 0.06, "upper": true, "legs": 1.0})
	api.animation({"id": "revenant_throw", "clip": "chain", "blend": 0.05, "upper": true, "aim": true, "legs": 0.6})
	# Both only tell the clients and the player what is with him: what they do is done here.
	api.effect({"id": "revenant_ghost", "color": SOUL, "tint": 0.0, "duration": GHOST_TIME, "max_stacks": 1, "buff": true})
	api.effect({"id": "revenant_debt", "color": Color(0.72, 0.16, 0.12), "tint": 0.0, "duration": DEBT_TIME, "max_stacks": 255,
		"buff": true})
	api.effect({"id": "revenant_duel", "color": STEEL, "tint": 0.0, "duration": DUEL_TIME, "max_stacks": 1, "buff": true})
	api.effect({"id": "revenant_bound", "color": SOUL, "priority": 55, "tint": 0.35, "duration": DUEL_TIME, "max_stacks": 1})
	_abilities()
	_items()
	api.character({"id": "revenant", "power": BODY_POWER, "color": COLOR, "model": "models/revenant.glb",
		"without": ["skill_sprint", "skill_slide", "skill_dash"],
		"items": {"revenant_blade": 1, "revenant_chain": 1, "revenant_run": 1, "revenant_debt": 1, "revenant_duel": 1},
		"animations": {"attack": "revenant_cut"}, "aura": "revenant_shroud",
		"surfaces": LOOK, "swings": [ROBE], "stance": {"clip": "stance"}})
	api.on("ability.check", _on_check)
	api.on("move.velocity", _on_velocity)
	api.on("run.tick", _on_tick)
	api.on("object.used", _on_object_used)
	api.on("damage.before", _on_damage)
	api.on("enemy.killed", _on_kill)


func _abilities() -> void:
	api.ability({"id": "revenant_blade", "attack": true, "swing": true, "hold": true, "bind": "mouse_left", "cooldown": PERIOD[Blow.CUT],
		"reach": REACH[Blow.CUT], "color": STEEL, "sound": "spear_swing", "preview": "attack", "upgrades": BLADE_LEVELS,
		"can_use": _hands_free, "predict": _predict_blow, "tick": _tick_run, "use": _use_blow, "play": _play_blow,
		"impact": {"push": 3.0, "force": "normal"},
		"facts": [{"name": "damage", "value": DAMAGE[Blow.CUT]}, {"name": "wide_damage", "value": DAMAGE[Blow.WIDE], "damage": true},
			{"name": "range", "value": REACH[Blow.CUT], "unit": "UNIT_METRES"},
			{"name": "safe", "value": SAFE, "unit": "UNIT_SECONDS"}]})
	api.ability({"id": "revenant_chain", "swing": true, "bind": "mouse_right", "mana_cost": CHAIN_MANA, "cooldown": CHAIN_COOLDOWN,
		"reach": CHAIN_REACH, "color": SOUL, "sound": "ghost_grasp", "preview": "cast", "upgrades": CHAIN_LEVELS, "animation": "revenant_throw",
		"can_use": _hands_free, "predict": _predict_chain, "use": _use_chain,
		"facts": [{"name": "damage", "value": CHAIN_DAMAGE}, {"name": "range", "value": CHAIN_REACH, "unit": "UNIT_METRES"}]})
	api.ability({"id": "revenant_duel", "special": true, "swing": true, "bind": "F", "mana_cost": DUEL_MANA, "cooldown": DUEL_COOLDOWN, "reach": DUEL_REACH,
		"color": SOUL, "sound": "ghost_grasp", "preview": "cast", "upgrades": {"cooldown": DUEL_LEVELS.cooldown}, "animation": "revenant_throw",
		"can_use": _hands_free, "predict": _predict_chain, "use": _use_duel,
		"facts": [{"name": "time", "value": DUEL_TIME, "unit": "UNIT_SECONDS"}, {"name": "range", "value": DUEL_REACH, "unit": "UNIT_METRES"}]})


func _items() -> void:
	_item("revenant_blade", {"ability": "revenant_blade", "values": {"damage": BLADE_LEVELS.damage, "wide_damage": BLADE_LEVELS.wide_damage,
		"safe": [SAFE, 0.0, "UNIT_SECONDS"]}})
	_item("revenant_chain", {"ability": "revenant_chain", "values": {"reach": CHAIN_LEVELS.reach, "damage": CHAIN_LEVELS.damage}})
	_item("revenant_run", {"stats": {"sprint": 1.0}, "growth": {"sprint": 0.0, "sprint_pct": 5.0}, "ends": {"sprint_pct": 100.0},
		"values": RUN_LEVELS})
	_item("revenant_debt", {"values": DEBT_LEVELS, "triggers": {"hurt": _owe}})
	_item("revenant_duel", {"ability": "revenant_duel", "counts": "revenant_won", "values": DUEL_LEVELS.merged({"prize": [DUEL_PRIZE, 0.0], "health": [DUEL_HEALTH, 0.0]})})
	# The duels he has won: an item, so that it is saved with the run. In no pack: the icon of the duel shows how many.
	api.item({"id": "revenant_won", "rarity": "innate", "hidden": true, "droppable": false, "enemy_allowed": false, "power": 0.3,
		"stats": {"max_health": DUEL_HEALTH}})


func _item(id: String, d: Dictionary) -> void:
	d.merge({"id": id, "pack": "innate", "rarity": "innate", "hidden": true, "levels": true, "power": POWER[id], "enemy_allowed": false,
		"droppable": false})
	api.item(d)


static func _number(ability: String, what: String, level: int) -> float:
	return (Content.abilities[ability] as AbilityDef).upgrade(what, level)


## A number of one of his passives at the level this player has it; `other` without the passive.
static func _value(p: Player, item: String, what: String, other: float) -> float:
	return (Content.items[item] as ItemDef).value(what, maxi(p.item_level(item, what), 1)) if p.items.has(item) else other


# --- The sword ---------------------------------------------------------------

func _hands_free(p: Player, _stacks: int) -> bool:
	return float(p.motor.get("revenant_pull", 0.0)) <= 0.0


## The blow that comes next. Out of the ghost run it is the wide one at once; else it takes a cut that has met somebody, so
## that swinging at the air never makes him safe.
static func next_blow(motor: Dictionary) -> int:
	if float(motor["revenant_ghost"]) > 0.0:
		return Blow.WIDE
	match int(motor["combo"]):
		Blow.CUT:
			return Blow.BACK
		Blow.BACK:
			return Blow.WIDE if motor["revenant_ripe"] else Blow.CUT
	return Blow.CUT


## The wide blow takes longer than a cut. Asked before `predict` has counted the blow.
func _on_check(ctx: Dictionary) -> void:
	if ctx.ability == "revenant_blade":
		ctx.cooldown *= PERIOD[next_blow((ctx.body as Player).motor)] / PERIOD[Blow.CUT]


func _predict_blow(motor: Dictionary, _frame: Array, _stats: Dictionary, _stacks: int) -> void:
	var blow := next_blow(motor)
	motor["combo"] = blow
	motor["revenant_lull"] = LULL
	end_ghost(motor, Abilities.predicting)
	if blow != Blow.WIDE:
		return
	motor["revenant_ripe"] = false
	var pace := Abilities.predicting.attack_speed() if Abilities.predicting else 1.0
	motor["invuln_time"] = maxf(float(motor["invuln_time"]), SAFE / pace)


static func _reach_of(blow: int, level: int) -> float:
	return _number("revenant_blade", "reach", level) + REACH[blow] - REACH[Blow.CUT]


func _use_blow(world: World, caster: Dictionary, level: int) -> void:
	var p: Player = world.players.get(caster.id)
	if p == null:
		return
	var blow := int(p.motor["combo"])
	var what := "wide_damage" if blow == Blow.WIDE else "damage"
	var damage := _number("revenant_blade", what, world.stat_level(caster, "revenant_blade", what, level)) \
		+ DUEL_PRIZE * int(p.items.get("revenant_won", 0))
	var reach := _reach_of(blow, world.stat_level(caster, "revenant_blade", "reach", level))
	world.after(LANDS[blow] / p.attack_speed(), func() -> void:
		var now: Player = world.players.get(caster.id)
		if now == null or not now.alive or float(now.motor["stun_time"]) > 0.0 or PlayerMotor.carried(now.motor):
			return
		var met := world.melee_bodies(now, reach, ANGLE[blow])
		for body in met:
			Combat.deal(world, caster, body, damage, "physical", 1.0, {"melee": true, "source": "revenant_blade", "ability": "revenant_blade",
				"impact": {"push": 6.0, "force": "heavy"} if blow == Blow.WIDE else {"push": 3.0, "force": "normal"}})
		if not met.is_empty():
			_met(world, now, blow))


## A blow has met somebody: the wide one may come, the ghost is nearer, and part of the debt is his again.
func _met(world: World, p: Player, blow: int) -> void:
	if blow != Blow.WIDE:
		p.motor["revenant_ripe"] = true
	p.motor["revenant_rest"] = maxf(float(p.motor["revenant_rest"]) - REST_CUT, 0.0)
	_collect(world, p)


func _play_blow(p: Player) -> void:
	if p.animator == null:
		return
	var blow := int(p.motor["combo"])
	var reach := _reach_of(blow, p.level_of("revenant_blade", "reach"))
	var pace := p.attack_speed()
	p.animator.play_action(CLIPS[blow], pace)
	RevenantFx.swing(p, blow == Blow.WIDE, reach, LANDS[blow] / pace, pace)
	if not p.is_local:
		return
	# What the blade meets is felt as it lands: the server's word on it comes a moment later.
	var wait := p.create_tween()
	wait.tween_interval(LANDS[blow] / pace)
	wait.tween_callback(func() -> void:
		if not p.alive or PlayerMotor.carried(p.motor):
			return
		var way := 1.0 if blow == Blow.BACK else -1.0
		var power := 1.5 if blow == Blow.WIDE else 1.0
		var hits := p.world.fx_melee(p, reach, ANGLE[blow], p.blow_side(0 if blow == Blow.BACK else 1), power, "hit")
		p.kick_camera(Vector3(-8.0, 12.0 * way, 14.0 * way) * power)
		if hits > 0:
			p.animator.stop((0.09 if blow == Blow.WIDE else 0.05) * float(Settings.values.hit_stop))
			p.shake = maxf(p.shake, 0.5 if blow == Blow.WIDE else 0.3))


# --- The chain ---------------------------------------------------------------

func _predict_chain(motor: Dictionary, _frame: Array, _stats: Dictionary, _stacks: int) -> void:
	end_ghost(motor, Abilities.predicting)


## Whoever the chain finds comes to him if he is light enough for it, a flyer too; to all others he goes himself.
func _use_chain(world: World, caster: Dictionary, level: int) -> void:
	var damage := _number("revenant_chain", "damage", world.stat_level(caster, "revenant_chain", "damage", level))
	var reach := _number("revenant_chain", "reach", world.stat_level(caster, "revenant_chain", "reach", level))
	world.after(CHAIN_OUT, func() -> void:
		var p: Player = world.players.get(caster.id)
		if p == null or not p.alive or float(p.motor["stun_time"]) > 0.0:
			return
		var aim := world.ref_aim(caster)
		var hit := world.shot_ray(caster, aim.origin, aim.dir, reach, CHAIN_WIDE)
		var body: Dictionary = hit.body
		var at: Vector3 = hit.position if body.kind == "none" else world.ref_pos(body)
		world.push_event(["vfx", "revenant_chain", p.middle(), {"to": at, "peer": p.peer_id, "met": body.kind != "none", "important": true}])
		if body.kind == "none":
			return
		var comes: bool = body.kind == "enemy" and world.enemies.shoves.light(body.id) and world.enemies.movable(body.id)
		Combat.deal(world, caster, body, damage, "physical", 1.0, {"source": "revenant_chain", "ability": "revenant_chain",
			"impact": {"push": 0.0, "force": "light"}})
		if comes:
			_bring(world, p, body)
		elif body.kind != "player":
			_go(world, p, body))


func _bring(world: World, p: Player, body: Dictionary) -> void:
	if not world.ref_alive(body):
		return
	var from := world.enemies.pos[body.id]
	var way := Vector3(from.x - p.position.x, 0.0, from.z - p.position.z)
	if way.length() <= PULL_ENDS:
		return
	var at := p.position + way.normalized() * PULL_ENDS
	at.y = maxf(world.level.height_at(at.x, at.z), p.position.y)
	# throw_at puts one that flies its own height over the place: it has to end before the sword and not above it.
	var flies: float = world.enemies.defs[world.enemies.etype[body.id]].fly_height
	if flies > 0.0:
		at.y += 1.0 - flies
	world.enemies.throw_at(body.id, at, maxf(from.distance_to(at) / PULL_SPEED, 0.15))


func _go(world: World, p: Player, body: Dictionary) -> void:
	var at := world.ref_pos(body)
	var room := PULL_ENDS + (world.enemies.radius_of(body.id) if body.kind == "enemy" else 0.5)
	var way := Vector3(at.x - p.position.x, 0.0, at.z - p.position.z)
	if way.length() <= room:
		return
	var to := p.position + way.normalized() * (way.length() - room)
	to.y = maxf(world.level.height_at(to.x, to.z), minf(at.y, p.position.y + way.length() * 0.6))
	p.motor["revenant_to"] = to
	p.motor["revenant_pull"] = minf(p.position.distance_to(to) / PULL_SPEED + 0.1, PULL_MOST)


## Both sides, in the step itself: the chain draws him in a straight line.
func _on_velocity(ctx: Dictionary) -> void:
	var motor: Dictionary = ctx.motor
	var left := float(motor.get("revenant_pull", 0.0))
	if left <= 0.0:
		return
	var way: Vector3 = motor["revenant_to"] - (ctx.body as Node3D).position
	if left <= float(ctx.delta) or way.length() < 0.6 or float(motor["stun_time"]) > 0.0:
		motor["revenant_pull"] = 0.0
		ctx.velocity = way.limit_length(3.0)
		return
	motor["revenant_pull"] = left - float(ctx.delta)
	ctx.velocity = way.normalized() * minf(PULL_SPEED, way.length() / float(ctx.delta))


# --- The ghost run -----------------------------------------------------------

## Whether he is at a run: long enough on the move, or with the sprint key.
static func running(p: Player, frame: Array) -> bool:
	var fast := int(frame[5]) & NetConst.BTN_SPRINT != 0 \
		or float(p.motor["run_time"]) >= PlayerMotor.tuned(p.stats, "auto_run_delay") - 0.001
	return fast and not bool(p.motor["crouching"]) and float(p.motor["stun_time"]) <= 0.0 \
		and Vector2(p.velocity.x, p.velocity.z).length() > 1.0


## The ghost is over and the wait for the next begins; the run has to begin anew as well.
static func end_ghost(motor: Dictionary, p: Player) -> void:
	motor["revenant_run"] = 0.0
	if float(motor["revenant_ghost"]) <= 0.0:
		return
	motor["revenant_ghost"] = 0.0
	motor["revenant_rest"] = _value(p, "revenant_run", "rest", GHOST_REST) if p else GHOST_REST


## Both sides, every input frame. The run counts while the last ghost is still rested from, so whoever keeps running is one
## again the moment it is over.
func _tick_run(motor: Dictionary, frame: Array, _held: bool, delta: float, p: Player) -> void:
	motor["revenant_rest"] = maxf(float(motor["revenant_rest"]) - delta, 0.0)
	if float(motor["revenant_lull"]) > 0.0:
		motor["revenant_lull"] = maxf(float(motor["revenant_lull"]) - delta, 0.0)
		if float(motor["revenant_lull"]) <= 0.0:
			motor["revenant_ripe"] = false
			motor["combo"] = -1
	if not p.items.has("revenant_run") or not running(p, frame):
		end_ghost(motor, p)
		return
	if float(motor["revenant_ghost"]) > 0.0:
		var left := float(motor["revenant_ghost"]) - delta
		if left <= 0.0:
			end_ghost(motor, p)
			return
		motor["revenant_ghost"] = left
	else:
		var first := _value(p, "revenant_run", "first", RUN_FIRST)
		motor["revenant_run"] = minf(float(motor["revenant_run"]) + delta, first)
		if float(motor["revenant_run"]) < first or float(motor["revenant_rest"]) > 0.0:
			return
		motor["revenant_ghost"] = _value(p, "revenant_run", "time", GHOST_TIME)
	# A little more than the frame, for the blows that land between two of them.
	motor["invuln_time"] = maxf(float(motor["invuln_time"]), delta * 3.0)


## Server: everybody sees by an effect that he is a ghost. Put on by hand: nothing is applied to who can't be hurt.
func _on_tick(ctx: Dictionary) -> void:
	var world: World = ctx.world
	_step_duels(world, float(ctx.delta))
	var e := Effects.index_of("revenant_ghost")
	for p: Player in world.players.values():
		if not p.items.has("revenant_run"):
			continue
		var left := float(p.motor["revenant_ghost"]) if p.alive else 0.0
		if left > 0.0 and not p.effects.has(e):
			p.add_effect(e, left, 1, 1.0, world.encode_ref({"kind": "player", "id": p.peer_id}))
		elif left <= 0.0 and p.effects.has(e):
			p.effects[e][0] = minf(float(p.effects[e][0]), 0.001)


## Server: a ghost opens nothing and stays one.
func _on_object_used(ctx: Dictionary) -> void:
	var ref: Dictionary = ctx.get("player", {})
	var p: Player = (ctx.world as World).players.get(ref.id) if ref.get("kind", "") == "player" else null
	if p:
		end_ghost(p.motor, p)


# --- The debt ----------------------------------------------------------------

## Half of what a blow took is owed to him: the effect's stacks are the health, its time how long.
func _owe(t: ItemTriggers.Trigger) -> void:
	var p: Player = t.world.players.get(t.owner.id)
	if p == null:
		return
	var more := roundi(t.amount * t.value("share") / 100.0)
	if more > 0:
		p.add_effect(Effects.index_of("revenant_debt"), t.value("time"), mini(more, 255), 1.0, t.world.encode_ref(t.owner))


## A blow that met somebody takes back what it can of it.
func _collect(world: World, p: Player) -> void:
	var e := Effects.index_of("revenant_debt")
	if not p.effects.has(e):
		return
	var owed := int(p.effects[e][1])
	var back := mini(owed, ceili(float(p.stats["max_health"]) * _value(p, "revenant_debt", "back", DEBT_BACK) / 100.0))
	var ref := {"kind": "player", "id": p.peer_id}
	world.ref_heal(ref, back, ref, "revenant_debt")
	if back >= owed:
		p.effects[e][0] = minf(float(p.effects[e][0]), 0.001)
	else:
		p.effects[e][1] = owed - back


# --- The duel ----------------------------------------------------------------

## The strongest enemy round him is chained to him. With nobody there it costs nothing.
func _use_duel(world: World, caster: Dictionary, _level: int) -> void:
	world.after(CHAIN_OUT, func() -> void:
		var p: Player = world.players.get(caster.id)
		if p == null or not p.alive:
			return
		var slot := strongest(world, p.position)
		if slot < 0:
			var state: Array = p.ability_state.get("revenant_duel", [])
			if not state.is_empty():
				state[0] = 1
				state[1] = 0.0
			p.mana = minf(p.mana + DUEL_MANA, float(p.stats["max_mana"]))
			return
		_end_duel(world, p)
		var foe := {"kind": "enemy", "id": slot}
		_duels[[world.get_instance_id(), p.peer_id]] = {"slot": slot, "gen": world.enemies.gen[slot], "left": DUEL_TIME, "wait": 1.0}
		p.add_effect(Effects.index_of("revenant_duel"), DUEL_TIME, 1, 1.0, world.encode_ref(caster))
		Effects.apply(world, caster, foe, "revenant_bound", DUEL_TIME, 1.0, 1, "revenant_duel")
		world.push_event(["vfx", "revenant_chain", p.middle(), {"to": world.ref_pos(foe), "peer": p.peer_id, "met": true, "slot": slot,
			"seconds": DUEL_TIME, "important": true}])
		if world.enemies.movable(slot) and world.enemies.shoves.light(slot):
			_bring(world, p, foe)
		else:
			_go(world, p, foe))


## Bosses before all others, then whoever has the most health in full; -1 with nobody within DUEL_REACH.
static func strongest(world: World, at: Vector3) -> int:
	var best := -1
	var most := 0.0
	for i in world.enemies.size:
		if world.enemies.alive[i] == 0 or world.enemies.appearing[i] > 0.0 or world.enemies.pos[i].distance_to(at) > DUEL_REACH \
				or world.enemies.sides.is_ally(i):
			continue
		var strength := world.enemies.max_hp[i] * (1.0 if world.enemies.defs[world.enemies.etype[i]].boss.is_empty() else 1000.0)
		if strength > most:
			most = strength
			best = i
	return best


func _step_duels(world: World, delta: float) -> void:
	for key: Array in _duels.keys():
		if key[0] != world.get_instance_id():
			continue
		var duel: Dictionary = _duels[key]
		var p: Player = world.players.get(key[1])
		if p == null:
			_duels.erase(key)
			continue
		var slot: int = duel.slot
		duel.left -= delta
		duel.wait -= delta
		if duel.left <= 0.0 or not p.alive or world.enemies.alive[slot] == 0 or world.enemies.gen[slot] != duel.gen:
			_end_duel(world, p)
		elif duel.wait <= 0.0 and world.enemies.movable(slot) and world.enemies.pos[slot].distance_to(p.position) > DUEL_ROOM:
			duel.wait = 1.0
			_bring(world, p, {"kind": "enemy", "id": slot})


func _end_duel(world: World, p: Player) -> void:
	_duels.erase([world.get_instance_id(), p.peer_id])
	var e := Effects.index_of("revenant_duel")
	if p.effects.has(e):
		p.effects[e][0] = minf(float(p.effects[e][0]), 0.001)


## While it lasts the blows of all other enemies are weaker for him.
func _on_damage(ctx: Dictionary) -> void:
	if _duels.is_empty() or ctx.target.get("kind") != "player" or ctx.attacker.get("kind") != "enemy":
		return
	var world: World = ctx.world
	var duel: Dictionary = _duels.get([world.get_instance_id(), ctx.target.id], {})
	if duel.is_empty() or duel.slot == ctx.attacker.id:
		return
	ctx.amount *= 1.0 - _value(world.players[ctx.target.id], "revenant_duel", "shield", DUEL_SHIELD) / 100.0


## The bound one has fallen by his own hand: from now on he and every blow of his are a little stronger.
func _on_kill(ctx: Dictionary) -> void:
	if _duels.is_empty() or ctx.attacker.get("kind") != "player":
		return
	var world: World = ctx.world
	var p: Player = world.players.get(ctx.attacker.id)
	var duel: Dictionary = _duels.get([world.get_instance_id(), ctx.attacker.id], {})
	if p == null or duel.is_empty() or duel.slot != ctx.enemy:
		return
	_end_duel(world, p)
	world.give_item(p, "revenant_won", 1)
	world.push_event(["vfx", "revenant_won", p.middle(), {"peer": p.peer_id, "important": true}])
