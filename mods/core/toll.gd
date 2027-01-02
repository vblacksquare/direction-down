extends RefCounted
## Toll: a dead knight in a hooded robe with a two-handed sword, the one hero who has to come close. Two cuts and a
## wide blow; a chain that takes him to whoever it meets, up into the air as well, holds him there for two seconds and is
## ready again if that one dies in them; a run that makes a ghost of him; a debt: most of what a blow took he can strike back
## out of whoever is near; and a duel with the strongest of them on a graveyard that rises round the two, which leaves its
## mark on his sword for the rest of the run if he wins it.
## His body, his clips and his look are made by tools/blender/toll.py, what is seen of his abilities is toll_fx.gd.
## The numbers and what they are worth: docs/rebalance/toll.md. What a dead star makes of his abilities: star_toll.gd.

const TollFx := preload("toll_fx.gd")
const TollDebtBar := preload("toll_debt_bar.gd")

const COLOR := Color(0.52, 0.55, 0.47)
const STEEL := Color(0.80, 0.84, 0.80)
const SOUL := Color(0.72, 0.86, 0.80)

## The blows of the combo in their order: a cut to his left, one back to his right and the wide one, which turns him round.
enum Blow { CUT, BACK, WIDE }
const DAMAGE := [55.0, 55.0, 92.0]
const REACH := [4.5, 4.5, 5.5]
## Half the angle each reaches, degrees.
const ANGLE := [60.0, 60.0, 90.0]
## Seconds to the next blow, and from the press to the moment the blade lands, at attack speed 1. The clips are made for it.
## Slow to begin, for the sword has to be heaved up; the blow itself is over in a tenth of a second, and then it drags him along.
const PERIOD := [0.85, 0.85, 1.5]
const LANDS := [0.55, 0.55, 0.75]
const CLIPS := ["toll_cut", "toll_back", "toll_wide"]
## How hard each falls into the ground: how much earth flies, how the view shakes.
const STRIKES := [1.2, 1.0, 1.4]
## The cut out of the wide blow, which has left him on his knee, begun no later than so many seconds after it.
const FROM_KNEE := "toll_up"
const KNEELS := 1.8
const FROM_ABOVE := "toll_down"
## Which way the blade goes as it lands: 1 to his right, -1 to his left.
const SWEEP := [-1.0, 1.0, -1.0]
## The sword as he was born with it. What a dead star makes of it changes some of this (sword()): "one": there is only the cut,
## "steady": the wide blow comes after two cuts at the air as well, "pace": how fast the clips go, "from_above": the cut comes down over his head. And, all func(world, p, ...):
## "whom" (reach) -> whom a blow meets, "before" (reach) shortly before it lands, "landed" (blow, damage, reach, met) as it does.
const SWORD := {"period": PERIOD, "lands": LANDS, "pace": 1.0, "one": false, "steady": false, "from_above": false}
## Seconds before a blow lands that "before" is called.
const BEFORE := 0.3
## Seconds without a blow after which the combo begins anew.
const LULL := 1.6

## The chain: how far it reaches, how near the ray has to pass, m/s of what it pulls, how far from the other's side that ends,
## and how long it holds him there.
const CHAIN_REACH := 25.0
const CHAIN_WIDE := 0.8
const CHAIN_DAMAGE := 10.0
const CHAIN_MANA := 10.0
const CHAIN_COOLDOWN := 5.0
const CHAIN_OUT := 0.12
const PULL_SPEED := 32.0
const PULL_ENDS := 2.2
const CHAIN_HOLD := 2.0
## The longest he can be on his way: a wall may hold him up.
const PULL_MOST := 1.0
## Whoever is this far off by now has torn himself loose.
const PULL_LOST := 9.0
## Let go in the air he goes up a little (m/s), and after a kill he falls no faster than this for so many seconds: time to
## throw the chain at the next one.
const HOP := 7.0
const FLOAT_TIME := 1.2
const FLOAT_FALL := 3.0

## The ghost run: seconds of running before it, how long it holds, how long until the next, and what a blow that met
## somebody takes off that. In the air he is no ghost: his bones are seen and can be broken, and the time runs on. Off the
## ground for less than AIR_GRACE seconds, over a step or an edge, is not in the air.
const RUN_FIRST := 2.0
const GHOST_TIME := 4.0
const GHOST_REST := 6.0
const REST_CUT := 1.0
const AIR_GRACE := TollFx.AIR_GRACE

## The debt: the share of a blow's damage that is written into it, never more than his full health; the percent of what
## he was owed after the last blow on him that burns off every second (10: gone in 10 s); and the share of it that any healing but the levy's brings on top, once in a while.
const DEBT_SHARE := 60.0
const DEBT_BURN := 10.0
const DEBT_AMP := 10.0
const AMP_EVERY := 1.0
## The levy: the share of the debt that one blow of his that met somebody takes, and the percent more than that it heals.
const LEVY_BACK := 10.0
const LEVY_GAIN := 25.0

## The duel: how far it finds the strongest, how long it lasts, how far the graveyard reaches, which nobody else gets into,
## and how far from its middle the bound one gets before the chain takes it back. Whoever stands at the fence can still
## strike over it, and shoot: the graveyard keeps them out, it does not shield him.
const DUEL_REACH := 25.0
const DUEL_TIME := 8.0
const DUEL_FIELD := 4.0
const DUEL_ROOM := 3.5
## Seconds between two looks at who has got in, m/s of who is thrown out, and how deep inside one has to be for that: less
## deep it is only held at the fence.
const DUEL_LOOK := 0.05
const DUEL_THROW := 16.0
const DUEL_DEEP := 1.0
const DUEL_MANA := 20.0
const DUEL_COOLDOWN := 30.0
## Plain damage every blow of the sword has more for each duel he has won: over the 56 blows he deals in a minute 11 of the
## 150 damage of a white card.
const DUEL_PRIZE := 0.2
## ... and health: a tenth of a white card, whose worth is 25.
const DUEL_HEALTH := 2.5

## What each is worth at its first level (ItemDef.power), and his body. A hero who fights hand to hand gets an advance of two
## legendary cards: the ruler counts every second as a second of hitting, and he spends some of them on the way.
const POWER := {"toll_blade": 45.5, "toll_chain": 9.0, "toll_run": 12.6, "toll_debt": 7.2, "toll_levy": 5.9, "toll_duel": 9.0}
const MELEE_ADVANCE := 36.0
const BODY_POWER := CharacterDef.BODY_POWER - MELEE_ADVANCE

const BLADE_LEVELS := {"damage": [DAMAGE[Blow.CUT], 1.5], "wide_damage": [DAMAGE[Blow.WIDE], 2.5], "reach": [REACH[Blow.CUT], 0.1, "UNIT_METRES", 6.0]}
const CHAIN_LEVELS := {"damage": [CHAIN_DAMAGE, 4.0], "reach": [CHAIN_REACH, 1.0, "UNIT_METRES", 40.0],
	"cooldown": [CHAIN_COOLDOWN, -0.2, "UNIT_SECONDS", 2.5]}
const RUN_LEVELS := {"time": [GHOST_TIME, 0.0, "UNIT_SECONDS"], "rest": [GHOST_REST, -0.2, "UNIT_SECONDS", 4.0], "first": [RUN_FIRST, 0.0, "UNIT_SECONDS"]}
const DEBT_LEVELS := {"share": [DEBT_SHARE, 1.5, "%", 75.0], "amp": [DEBT_AMP, 0.5, "%", 20.0], "drain": [DEBT_BURN, -0.5, "%", 4.0]}
const LEVY_LEVELS := {"back": [LEVY_BACK, 1.0, "%", 40.0], "gain": [LEVY_GAIN, 0.0, "%"]}
const DUEL_LEVELS := {"time": [DUEL_TIME, 0.0, "UNIT_SECONDS"], "reach": [DUEL_REACH, 0.0, "UNIT_METRES"], "field": [DUEL_FIELD, 0.0, "UNIT_METRES"],
	"cooldown": [DUEL_COOLDOWN, -0.75, "UNIT_SECONDS", 20.0]}

## His cloth, bones and leather and his sword in the game's cel shading (CharacterDef.surfaces). The occlusion in the sword's
## picture is only where it is bare steel, for the glint: the wrapped handle has none.
const LOOK := {
	"toll_cloth": {"albedo": Color(1.0, 0.975, 0.9), "brightness": 0.86, "occlusion": 0.6, "relief": 0.45},
	"toll_bones": {"albedo": Color(1.0, 0.955, 0.9), "brightness": 0.74, "occlusion": 0.0, "relief": 0.0},
	"toll_sword": {"brightness": 1.0, "occlusion": 0.0, "relief": 0.0, "shine": 0.3},
}
## What hangs on him (CharacterDef.swings): the robe below the thighs, which the clips lay over his legs, and the torn edges
## of the mantle and of the sleeves, which no clip moves (tools/blender/toll_rags.py). All of it is light and loose: it
## flies out in a blow or a turn, swings on after it and stirs in the wind while he stands.
const ROBE := {"chains": ["robe_f_1", "robe_fr_1", "robe_r_1", "robe_br_1", "robe_b_1", "robe_bl_1", "robe_l_1", "robe_fl_1"],
	"stiffness": 1.3, "drag": 0.16, "gravity": 0.4, "wind": 0.65, "radius": 0.02, "tip": 0.06, "floor": 0.04, "fall": 3.0,
	"off": {"thigh.R": 0.09, "thigh.L": 0.09, "shin.R": 0.075, "shin.L": 0.075}}
## How many chains there are of each, and what each keeps clear of.
const RAGS := {"mantle": 23, "cuff": 8}
const RAG := {"stiffness": 1.0, "drag": 0.14, "gravity": 0.35, "wind": 0.75, "radius": 0.01, "tip": 0.07, "fall": 3.0}
const RAG_OFF := {
	"mantle": {"upper_arm.R": 0.06, "upper_arm.L": 0.06, "spine": 0.12, "chest": 0.12},
	"cuff": {"upper_arm.R": 0.03, "upper_arm.L": 0.03, "forearm.R": 0.03, "forearm.L": 0.03, "spine": 0.12}}

var api: ModApi
## Ability id -> how the sword is swung (SWORD), and what is special about the duel (bout()).
var _swords := {"toll_blade": SWORD}
var _kinds := {"toll_duel": {}}
## Item id -> func(world, p, owed, met): what a blow does with the debt in place of healing him.
var debts := {}
## Server: player id -> the part of a health that has left his debt and is not yet a whole one.
var _loose := {}
## Server: player id -> what he was owed after the last blow on him: the measure of the burning.
var _noted := {}
## Server: player id -> the seconds until healing brings part of the debt with it again.
var _amp_rest := {}
## Server: [world, peer] -> {"slot", "gen", "at": the middle of the graveyard, "left": seconds, "wait": until the chain may
## take it back again, "look": until the next look at who has got in}.
var _duels: Dictionary = {}
## Server: [world, peer] -> {"body", "gen", "side": the way from it to him, "room": how far from its middle he hangs}.
var _hooked: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	TollFx.register(api)
	# ripe: a cut has met somebody, the wide blow may come. lull: seconds until the combo is forgotten. run, ghost, rest: the seconds of the ghost run.
	# air: seconds he has been off the ground. pull: seconds the chain still draws him to toll_to; hold: seconds it holds him there after that; float: seconds he falls slowly.
	api.motor_state({"toll_ripe": false, "toll_lull": 0.0, "toll_run": 0.0, "toll_ghost": 0.0, "toll_rest": 0.0, "toll_air": 0.0,
		"toll_pull": 0.0, "toll_hold": 0.0, "toll_float": 0.0, "toll_to": Vector3.ZERO})
	api.animation({"id": "toll_cut", "clip": "attack", "blend": 0.12, "upper": true, "aim": true, "legs": 1.0})
	api.animation({"id": "toll_up", "clip": "attack_up", "blend": 0.12, "upper": true, "aim": true, "legs": 1.0})
	api.animation({"id": "toll_down", "clip": "attack_down", "blend": 0.12, "upper": true, "aim": true, "legs": 1.0})
	api.animation({"id": "toll_back", "clip": "attack_back", "blend": 0.10, "upper": true, "aim": true, "legs": 1.0})
	api.animation({"id": "toll_wide", "clip": "attack_wide", "blend": 0.12, "upper": true, "legs": 1.0})
	api.animation({"id": "toll_throw", "clip": "chain", "blend": 0.05, "upper": true, "aim": true, "legs": 0.6})
	# Both only tell the clients and the player what is with him: what they do is done here.
	api.effect({"id": "toll_ghost", "color": SOUL, "tint": 0.0, "duration": GHOST_TIME, "max_stacks": 1, "buff": true})
	api.effect({"id": "toll_debt", "color": Color(0.72, 0.16, 0.12), "tint": 0.0, "duration": EffectDef.LASTING, "max_stacks": 1,
		"buff": true})
	api.effect({"id": "toll_duel", "color": STEEL, "tint": 0.0, "duration": DUEL_TIME, "max_stacks": 1, "buff": true})
	api.effect({"id": "toll_bound", "color": SOUL, "priority": 55, "tint": 0.35, "duration": DUEL_TIME, "max_stacks": 1})
	_sounds()
	_abilities()
	_items()
	api.character({"id": "toll", "power": BODY_POWER, "color": COLOR, "model": "models/toll.glb",
		"without": ["skill_sprint", "skill_slide", "skill_dash"],
		"items": {"toll_blade": 1, "toll_chain": 1, "toll_run": 1, "toll_debt": 1, "toll_levy": 1, "toll_duel": 1},
		"animations": {"attack": "toll_cut"}, "aura": "toll_shroud", "own_steps": true,
		"surfaces": LOOK, "swings": _swings(), "stance": {"clip": "stance"}})
	api.on("ability.check", _on_check)
	api.on("move.velocity", _on_velocity)
	api.on("run.tick", _on_tick)
	api.on("object.used", _on_object_used)
	api.on("enemy.killed", _on_kill)
	api.on("heal.before", _on_heal)
	api.on("hud.update", TollDebtBar.update)


static func _swings() -> Array:
	var out: Array = [ROBE]
	for kind: String in RAGS:
		out.append(RAG.merged({"chains": range(int(RAGS[kind])).map(func(i: int) -> String: return "%s_%d_0" % [kind, i]),
			"off": RAG_OFF[kind]}))
	return out


func _sounds() -> void:
	var take := func(path: String, count: int) -> Array:
		return range(1, count + 1).map(func(i: int) -> String: return "sounds/%s_%02d.wav" % [path, i])
	api.sound({"id": "toll_swing", "files": take.call("weapons/spear_swing", 4), "volume_db": -9.0, "pitch_random": 0.08})
	# The weight under a blow, and the whole of the wide one.
	api.sound({"id": "toll_heave", "files": take.call("keeper/keeper_swing", 3), "volume_db": -11.0, "pitch_random": 0.08, "max_distance": 50.0})
	# The blade in the ground.
	api.sound({"id": "toll_thump", "files": take.call("guardian/guardian_slam", 3), "volume_db": -13.0, "pitch_random": 0.08, "max_distance": 60.0})
	api.sound({"id": "toll_step", "files": take.call("guardian/guardian_slam", 3), "volume_db": -21.0, "pitch_random": 0.1, "max_distance": 25.0})
	# His skull as it falls, and the flower as it opens.
	api.sound({"id": "toll_skull", "files": take.call("weapons/spear_hit", 4), "volume_db": -16.0, "pitch_random": 0.08, "max_distance": 25.0})
	api.sound({"id": "toll_bloom", "files": take.call("guardian/guardian_bell", 3), "volume_db": -21.0, "pitch_random": 0.02, "max_distance": 30.0})
	api.sound({"id": "toll_bite", "files": take.call("weapons/spear_hit", 4), "volume_db": -7.0, "pitch_random": 0.1})
	api.sound({"id": "toll_links", "files": take.call("keeper/keeper_chain", 3), "volume_db": -10.0, "pitch_random": 0.08, "max_distance": 60.0})
	api.sound({"id": "toll_earth", "files": take.call("guardian/guardian_warn_crack", 2), "volume_db": -9.0, "pitch_random": 0.05, "max_distance": 70.0})
	api.sound({"id": "toll_bell", "files": take.call("guardian/guardian_bell", 3), "volume_db": -5.0, "pitch_random": 0.02, "priority": 1,
		"max_distance": 90.0})


func _abilities() -> void:
	api.ability({"id": "toll_blade", "attack": true, "swing": true, "hold": true, "bind": "mouse_left", "cooldown": PERIOD[Blow.CUT],
		"reach": REACH[Blow.CUT], "color": STEEL, "preview": "attack", "upgrades": BLADE_LEVELS,
		"can_use": _hands_free, "predict": _predict_blow.bind("toll_blade"), "tick": _tick_run, "use": _use_blow.bind("toll_blade"),
		"play": _play_blow.bind("toll_blade"),
		"impact": {"push": 3.0, "force": "normal"},
		"facts": [{"name": "damage", "value": DAMAGE[Blow.CUT]}, {"name": "wide_damage", "value": DAMAGE[Blow.WIDE], "damage": true},
			{"name": "range", "value": REACH[Blow.CUT], "unit": "UNIT_METRES"}]})
	api.ability({"id": "toll_chain", "swing": true, "bind": "mouse_right", "mana_cost": CHAIN_MANA, "cooldown": CHAIN_COOLDOWN,
		"reach": CHAIN_REACH, "color": SOUL, "sound": "toll_links", "preview": "cast", "upgrades": CHAIN_LEVELS, "animation": "toll_throw",
		"can_use": _hands_free, "predict": predict_chain, "use": _use_chain, "play": thrown, "gauge": _gauge_chain,
		"facts": [{"name": "damage", "value": CHAIN_DAMAGE}, {"name": "range", "value": CHAIN_REACH, "unit": "UNIT_METRES"},
			{"name": "hold", "value": CHAIN_HOLD, "unit": "UNIT_SECONDS"}]})
	api.ability({"id": "toll_duel", "special": true, "swing": true, "bind": "F", "mana_cost": DUEL_MANA, "cooldown": DUEL_COOLDOWN, "reach": DUEL_REACH,
		"color": SOUL, "sound": "toll_links", "preview": "cast", "upgrades": {"cooldown": DUEL_LEVELS.cooldown}, "animation": "toll_throw",
		"can_use": _hands_free, "predict": predict_chain, "use": use_duel.bind("toll_duel"), "play": thrown, "tally": _tally_duel,
		"facts": [{"name": "time", "value": DUEL_TIME, "unit": "UNIT_SECONDS"}, {"name": "range", "value": DUEL_REACH, "unit": "UNIT_METRES"}]})


func _items() -> void:
	_item("toll_blade", {"ability": "toll_blade", "values": {"damage": BLADE_LEVELS.damage, "wide_damage": BLADE_LEVELS.wide_damage}})
	_item("toll_chain", {"ability": "toll_chain", "values": {"reach": CHAIN_LEVELS.reach, "damage": CHAIN_LEVELS.damage,
		"hold": [CHAIN_HOLD, 0.0, "UNIT_SECONDS"]}})
	_item("toll_run", {"stats": {"sprint": 1.0}, "growth": {"sprint": 0.0, "sprint_pct": 5.0}, "ends": {"sprint_pct": 100.0},
		"values": RUN_LEVELS})
	_item("toll_debt", {"values": DEBT_LEVELS, "triggers": {"hurt": owe}})
	_item("toll_levy", {"values": LEVY_LEVELS})
	_item("toll_duel", {"ability": "toll_duel", "counts": "toll_won", "values": DUEL_LEVELS.merged({"prize": [DUEL_PRIZE, 0.0], "health": [DUEL_HEALTH, 0.0]})})
	# The duels he has won: an item, so that it is saved with the run. In no pack: the tip of the duel tells what they brought.
	api.item({"id": "toll_won", "rarity": "innate", "hidden": true, "droppable": false, "enemy_allowed": false, "power": 0.2,
		"stats": {"max_health": DUEL_HEALTH}})


func _item(id: String, d: Dictionary) -> void:
	d.merge({"id": id, "pack": "innate", "rarity": "innate", "hidden": true, "levels": true, "power": POWER[id], "enemy_allowed": false,
		"droppable": false})
	api.item(d)


static func _number(ability: String, what: String, level: int) -> float:
	return (Content.abilities[ability] as AbilityDef).upgrade(what, level)


## A number of one of his items, or of what a dead star has made of it, at the level this player has it; `other` without it.
static func _value(p: Player, root: String, what: String, other: float) -> float:
	var item := p.variation_of(root)
	return (Content.items[item] as ItemDef).value(what, maxi(p.item_level(item, what), 1)) if item != "" else other


# --- The sword ---------------------------------------------------------------

## On his way along the chain he can do nothing; where it holds him he can.
func _hands_free(p: Player, _stacks: int) -> bool:
	return float(p.motor.get("toll_pull", 0.0)) <= 0.0


## Another sword (star_toll.gd): how it differs from SWORD. What its ability needs of it; `use` is told a Trigger.
func sword(id: String, how: Dictionary) -> Dictionary:
	_swords[id] = SWORD.merged(how, true)
	return {"predict": _predict_blow.bind(id), "play": _play_blow.bind(id), "impact": {"push": 3.0, "force": "normal"},
		"use": func(t: ItemTriggers.Trigger) -> void: _use_blow(t.world, t.owner, t.stacks, id)}


## The blow that comes next. Out of the ghost run it is the wide one at once; else it takes a cut that has met somebody.
static func next_blow(motor: Dictionary, how: Dictionary = SWORD) -> int:
	if how.one:
		return Blow.CUT
	if float(motor["toll_ghost"]) > 0.0:
		return Blow.WIDE
	match int(motor["combo"]):
		Blow.CUT:
			return Blow.BACK
		Blow.BACK:
			return Blow.WIDE if motor["toll_ripe"] or how.steady else Blow.CUT
	return Blow.CUT


## The wide blow takes longer than a cut. Asked before `predict` has counted the blow.
func _on_check(ctx: Dictionary) -> void:
	var how: Dictionary = _swords.get(ctx.ability, {})
	if not how.is_empty():
		ctx.cooldown *= how.period[next_blow((ctx.body as Player).motor, how)] / PERIOD[Blow.CUT]


func _predict_blow(motor: Dictionary, _frame: Array, _stats: Dictionary, _stacks: int, id: String) -> void:
	var blow := next_blow(motor, _swords[id])
	motor["combo"] = blow
	motor["toll_lull"] = LULL
	end_ghost(motor, Abilities.predicting)
	if blow == Blow.WIDE:
		motor["toll_ripe"] = false


static func _reach_of(blow: int, id: String, level: int) -> float:
	return (Content.abilities[id] as AbilityDef).at("reach", level, REACH[Blow.CUT]) + REACH[blow] - REACH[Blow.CUT]


## The chain itself is what is seen as he throws it, not the ring of an ability that has no look of its own.
static func thrown(_p: Player) -> void:
	pass


func _use_blow(world: World, caster: Dictionary, level: int, id: String) -> void:
	var p: Player = world.players.get(caster.id)
	if p == null:
		return
	var blow := int(p.motor["combo"])
	var what := "wide_damage" if blow == Blow.WIDE else "damage"
	var how: Dictionary = _swords[id]
	var damage := _number(id, what, world.stat_level(caster, id, what, level)) \
		+ DUEL_PRIZE * int(p.items.get("toll_won", 0))
	var reach := _reach_of(blow, id, world.stat_level(caster, id, "reach", level))
	if how.has("before"):
		world.after(maxf(how.lands[blow] / p.attack_speed() - BEFORE, 0.0), func() -> void:
			if _able(world.players.get(caster.id)):
				how.before.call(world, world.players[caster.id], reach))
	world.after(how.lands[blow] / p.attack_speed(), func() -> void:
		var now: Player = world.players.get(caster.id)
		if not _able(now):
			return
		var met: Array[Dictionary] = how.whom.call(world, now, reach) if how.has("whom") else world.melee_bodies(now, reach, ANGLE[blow])
		for body in met:
			Combat.deal(world, caster, body, damage, "physical", 1.0, {"melee": true, "source": id, "ability": id,
				"impact": {"push": 6.0, "force": "heavy"} if blow == Blow.WIDE else {"push": 3.0, "force": "normal"}})
		if how.has("landed"):
			how.landed.call(world, now, blow, damage, reach, met)
		if not met.is_empty():
			_met(world, now, blow, met))


## Whether he can go on with a blow he has begun.
static func _able(p: Player) -> bool:
	return p != null and p.alive and float(p.motor["stun_time"]) <= 0.0 and not PlayerMotor.carried(p.motor)


## A blow has met somebody: the wide one may come, the ghost is nearer, and part of the debt is his again.
func _met(world: World, p: Player, blow: int, met: Array[Dictionary]) -> void:
	if blow != Blow.WIDE:
		p.motor["toll_ripe"] = true
	p.motor["toll_rest"] = maxf(float(p.motor["toll_rest"]) - REST_CUT, 0.0)
	_collect(world, p, met)


func _play_blow(p: Player, id: String) -> void:
	if p.animator == null:
		return
	var blow := int(p.motor["combo"])
	var how: Dictionary = _swords[id]
	var reach := _reach_of(blow, id, p.level_of(id, "reach"))
	var pace: float = p.attack_speed() * how.pace
	var lands: float = how.lands[blow] / p.attack_speed()
	var now := Time.get_ticks_msec() * 0.001
	var kneels: bool = blow == Blow.CUT and now < float(p.get_meta("toll_kneels", 0.0))
	p.set_meta("toll_kneels", now + KNEELS / pace if blow == Blow.WIDE else 0.0)
	p.animator.play_action(FROM_ABOVE if how.from_above else FROM_KNEE if kneels else CLIPS[blow], pace)
	TollFx.swing(p, blow == Blow.WIDE, reach, lands, pace)
	TollFx.strikes(p, STRIKES[blow] if not how.from_above else 1.4)
	var sweep: float = SWEEP[blow] if not how.from_above else -0.4
	# He is heard as the blade comes round, not while he heaves it up.
	var heard := p.create_tween()
	heard.tween_interval(maxf(lands - 0.14 / pace, 0.0))
	heard.tween_callback(func() -> void:
		if p.alive:
			Sfx.play_at("toll_swing", p.position)
			Sfx.play_at("toll_heave", p.position, 0.0 if blow == Blow.WIDE else -7.0))
	if not p.is_local:
		p.create_tween().tween_callback(func() -> void:
			if p.alive:
				TollFx.land(p, blow == Blow.WIDE, sweep, false)).set_delay(lands)
		return
	# What the blade meets is felt as it lands: the server's word on it comes a moment later.
	var wait := p.create_tween()
	wait.tween_interval(lands)
	wait.tween_callback(func() -> void:
		if not p.alive or PlayerMotor.carried(p.motor):
			return
		var way := 1.0 if blow == Blow.BACK else -1.0
		var power := 1.5 if blow == Blow.WIDE else 1.0
		var hits := p.world.fx_melee(p, reach, ANGLE[blow], p.blow_side(0 if blow == Blow.BACK else 1), power, "hit")
		TollFx.land(p, blow == Blow.WIDE, sweep, hits > 0)
		p.kick_camera(Vector3(-16.0 if how.from_above else -7.0, 15.0 * way, 18.0 * way) * power)
		if hits > 0:
			Sfx.play_at("toll_bite", p.position, 2.0 if blow == Blow.WIDE else 0.0)
			p.animator.stop((0.15 if blow == Blow.WIDE else 0.09) * float(Settings.values.hit_stop))
			p.shake = maxf(p.shake, 0.65 if blow == Blow.WIDE else 0.4))


# --- The chain ---------------------------------------------------------------

func predict_chain(motor: Dictionary, _frame: Array, _stats: Dictionary, _stacks: int) -> void:
	end_ghost(motor, Abilities.predicting)


## It takes him to whoever it meets, on the ground or in the air, and holds him there.
func _use_chain(world: World, caster: Dictionary, level: int) -> void:
	var damage := _number("toll_chain", "damage", world.stat_level(caster, "toll_chain", "damage", level))
	var reach := _number("toll_chain", "reach", world.stat_level(caster, "toll_chain", "reach", level))
	world.after(CHAIN_OUT, func() -> void:
		var p: Player = world.players.get(caster.id)
		if p == null or not p.alive or float(p.motor["stun_time"]) > 0.0:
			return
		var aim := world.ref_aim(caster)
		var hit := world.shot_ray(caster, aim.origin, aim.dir, reach, CHAIN_WIDE)
		var body: Dictionary = hit.body
		var at: Vector3 = hit.position if body.kind == "none" else world.ref_pos(body)
		var holds: bool = body.kind != "none" and body.kind != "player"
		var seen := {"to": at, "peer": p.peer_id, "met": body.kind != "none", "important": true}
		if holds:
			hook(world, p, body)  # before the damage: one that dies of it counts
			seen.merge({"slot": int(body.id) if body.kind == "enemy" else -1, "seconds": float(p.motor["toll_pull"]) + CHAIN_HOLD, "holds": true})
		world.push_event(["vfx", "toll_chain", p.middle(), seen])
		if body.kind != "none":
			Combat.deal(world, caster, body, damage, "physical", 1.0, {"source": "toll_chain", "ability": "toll_chain",
				"impact": {"push": 0.0, "force": "light"}}))


func hook(world: World, p: Player, body: Dictionary) -> void:
	var at := world.ref_pos(body)
	var side := Vector3(p.position.x - at.x, 0.0, p.position.z - at.z)
	var wide: float = world.enemies.radius_of(body.id) if body.kind == "enemy" else 0.5
	var hooked := {"body": body, "gen": world.enemies.gen[body.id] if body.kind == "enemy" else 0,
		"side": side.normalized() if side.length() > 0.1 else PlayerMotor.aim_dir(p.yaw, 0.0) * -1.0,
		"room": clampf(side.length(), wide + 1.0, wide + PULL_ENDS)}
	_hooked[[world.get_instance_id(), p.peer_id]] = hooked
	var to := _beside(world, hooked)
	p.motor["toll_to"] = to
	p.motor["toll_pull"] = minf(p.position.distance_to(to) / PULL_SPEED + 0.1, PULL_MOST)
	p.motor["toll_hold"] = CHAIN_HOLD
	p.motor["toll_float"] = 0.0


## Where he hangs beside the one he is chained to: on the ground beside a walker, before the body of one that flies.
static func _beside(world: World, hooked: Dictionary) -> Vector3:
	var body: Dictionary = hooked.body
	var at := world.ref_pos(body)
	var to: Vector3 = at + hooked.side * float(hooked.room)
	if body.kind == "enemy" and world.enemies.defs[world.enemies.etype[body.id]].fly_height > 0.0:
		to.y = world.enemies.center_of(body.id).y - 1.1
	to.y = maxf(to.y, world.level.height_at(to.x, to.z)) if world.level else to.y
	return to


## Server, every tick: whoever it holds him to takes him along.
func _step_hooked(world: World) -> void:
	for key: Array in _hooked.keys():
		if key[0] != world.get_instance_id():
			continue
		var p: Player = world.players.get(key[1])
		var hooked: Dictionary = _hooked[key]
		if p == null or not p.alive or float(p.motor["toll_hold"]) <= 0.0:
			_hooked.erase(key)
		elif not _still(world, hooked):
			_hooked.erase(key)
			p.motor["toll_pull"] = 0.0
			p.motor["toll_hold"] = 0.0
		else:
			p.motor["toll_to"] = _beside(world, hooked)


static func _still(world: World, hooked: Dictionary) -> bool:
	return world.ref_alive(hooked.body) and (hooked.body.kind != "enemy" or world.enemies.gen[hooked.body.id] == hooked.gen)


## The one it held him to has fallen by his hand: the chain is ready again and has cost nothing, and in the air he has time
## for the next.
func _unhook(world: World, p: Player) -> void:
	_hooked.erase([world.get_instance_id(), p.peer_id])
	p.motor["toll_pull"] = 0.0
	p.motor["toll_hold"] = 0.0
	if not bool(p.motor["grounded"]):
		p.motor["toll_float"] = FLOAT_TIME
	var id := p.variation_of("toll_chain")
	var state: Array = p.ability_state.get(id, [])
	if not state.is_empty() and int(state[0]) < int(state[2]):
		state[0] = int(state[0]) + 1
		if int(state[0]) >= int(state[2]):
			state[1] = 0.0
	p.mana = minf(p.mana + (Content.abilities[id] as AbilityDef).mana_cost if id != "" else p.mana, float(p.stats["max_mana"]))
	world.push_event(["vfx", "toll_loose", p.middle(), {"peer": p.peer_id, "important": true}])


## Server: whom the chain holds him to, {} for nobody.
func held_to(world: World, p: Player) -> Dictionary:
	return _hooked.get([world.get_instance_id(), p.peer_id], {}).get("body", {})


func _gauge_chain(p: Player) -> Dictionary:
	var left := float(p.motor.get("toll_hold", 0.0))
	return {"value": left / CHAIN_HOLD, "color": SOUL} if left > 0.0 else {}


## A duel's chain takes the light ones off their feet and before him, one that flies too.
func bring(world: World, slot: int, at: Vector3) -> void:
	var from := world.enemies.pos[slot]
	# throw_at puts one that flies its own height over the place: it has to end before the sword and not above it.
	var flies: float = world.enemies.defs[world.enemies.etype[slot]].fly_height
	if flies > 0.0:
		at.y += 1.0 - flies
	world.enemies.throw_at(slot, at, maxf(from.distance_to(at) / PULL_SPEED, 0.15))


## The place before him, on the side where `from` is.
static func before(world: World, p: Player, from: Vector3) -> Vector3:
	var way := Vector3(from.x - p.position.x, 0.0, from.z - p.position.z)
	var at := p.position + (way.normalized() if way.length() > 0.1 else PlayerMotor.aim_dir(p.yaw, 0.0)) * minf(PULL_ENDS, maxf(way.length(), 1.0))
	at.y = maxf(world.level.height_at(at.x, at.z), p.position.y)
	return at


## ... and him to all others.
func go(world: World, p: Player, body: Dictionary) -> void:
	var at := world.ref_pos(body)
	var room := PULL_ENDS + (world.enemies.radius_of(body.id) if body.kind == "enemy" else 0.5)
	var way := Vector3(at.x - p.position.x, 0.0, at.z - p.position.z)
	if way.length() <= room:
		return
	var to := p.position + way.normalized() * (way.length() - room)
	to.y = maxf(world.level.height_at(to.x, to.z), minf(at.y, p.position.y + way.length() * 0.6))
	p.motor["toll_to"] = to
	p.motor["toll_pull"] = minf(p.position.distance_to(to) / PULL_SPEED + 0.1, PULL_MOST)


## Both sides, in the step itself: the chain draws him in a straight line and holds him at its end. A jump lets go.
func _on_velocity(ctx: Dictionary) -> void:
	var motor: Dictionary = ctx.motor
	if not motor.has("toll_pull"):
		return
	var delta := float(ctx.delta)
	var pull := float(motor["toll_pull"])
	var hold := float(motor["toll_hold"])
	if pull <= 0.0 and hold <= 0.0:
		_fall_slowly(ctx, motor, delta)
		return
	var way: Vector3 = motor["toll_to"] - (ctx.body as Node3D).position
	if float(motor["stun_time"]) > 0.0 or pull <= 0.0 and way.length() > PULL_LOST:
		motor["toll_pull"] = 0.0
		motor["toll_hold"] = 0.0
		return
	if pull > 0.0:
		if pull > delta and way.length() >= 0.6:
			motor["toll_pull"] = pull - delta
			ctx.velocity = way.normalized() * minf(PULL_SPEED, way.length() / delta)
			return
		motor["toll_pull"] = 0.0
		if hold <= 0.0:
			ctx.velocity = way.limit_length(3.0)
			return
	if int(ctx.frame[5]) & NetConst.BTN_JUMP != 0:
		motor["toll_hold"] = 0.0
		ctx.velocity = Vector3(0.0, HOP, 0.0)
		return
	motor["toll_hold"] = maxf(hold - delta, 0.0)
	ctx.velocity = way.normalized() * minf(PULL_SPEED, way.length() * 14.0)


static func _fall_slowly(ctx: Dictionary, motor: Dictionary, delta: float) -> void:
	var left := float(motor["toll_float"])
	if left <= 0.0:
		return
	if left >= FLOAT_TIME:
		ctx.velocity.y = maxf(ctx.velocity.y, HOP)
	elif bool(motor["grounded"]):
		motor["toll_float"] = 0.0
		return
	ctx.velocity.y = maxf(ctx.velocity.y, -FLOAT_FALL)
	motor["toll_float"] = maxf(left - delta, 0.0)


# --- The ghost run -----------------------------------------------------------

## Whether he is at a run: long enough on the move, or with the sprint key.
static func running(p: Player, frame: Array) -> bool:
	var fast := int(frame[5]) & NetConst.BTN_SPRINT != 0 \
		or float(p.motor["run_time"]) >= PlayerMotor.tuned(p.stats, "auto_run_delay") - 0.001
	return fast and not bool(p.motor["crouching"]) and float(p.motor["stun_time"]) <= 0.0 \
		and Vector2(p.velocity.x, p.velocity.z).length() > 1.0


## Whether he is a ghost this moment: seen through and out of harm's way.
static func haunts(motor: Dictionary) -> bool:
	return float(motor["toll_ghost"]) > 0.0 and float(motor["toll_air"]) <= AIR_GRACE


## The ghost is over and the wait for the next begins; the run has to begin anew as well.
static func end_ghost(motor: Dictionary, p: Player) -> void:
	motor["toll_run"] = 0.0
	if float(motor["toll_ghost"]) <= 0.0:
		return
	motor["toll_ghost"] = 0.0
	motor["toll_rest"] = _value(p, "toll_run", "rest", GHOST_REST) if p else GHOST_REST


## Both sides, every input frame. The run counts while the last ghost is still rested from, so whoever keeps running is one
## again the moment it is over.
func _tick_run(motor: Dictionary, frame: Array, _held: bool, delta: float, p: Player) -> void:
	motor["toll_rest"] = maxf(float(motor["toll_rest"]) - delta, 0.0)
	motor["toll_air"] = 0.0 if bool(motor["grounded"]) else float(motor["toll_air"]) + delta
	if float(motor["toll_lull"]) > 0.0:
		motor["toll_lull"] = maxf(float(motor["toll_lull"]) - delta, 0.0)
		if float(motor["toll_lull"]) <= 0.0:
			motor["toll_ripe"] = false
			motor["combo"] = -1
	if p.variation_of("toll_run") == "" or not running(p, frame):
		end_ghost(motor, p)
		return
	if float(motor["toll_ghost"]) > 0.0:
		var left := float(motor["toll_ghost"]) - delta
		if left <= 0.0:
			end_ghost(motor, p)
			return
		motor["toll_ghost"] = left
	else:
		var first := _value(p, "toll_run", "first", RUN_FIRST)
		motor["toll_run"] = minf(float(motor["toll_run"]) + delta, first)
		if float(motor["toll_run"]) < first or float(motor["toll_rest"]) > 0.0 or float(motor["toll_air"]) > AIR_GRACE:
			return
		motor["toll_ghost"] = _value(p, "toll_run", "time", GHOST_TIME)
	if not haunts(motor):
		return
	# A little more than the frame, for the blows that land between two of them.
	motor["invuln_time"] = maxf(float(motor["invuln_time"]), delta * 3.0)


## Server: everybody sees by an effect that he is a ghost. Put on by hand: nothing is applied to who can't be hurt.
func _on_tick(ctx: Dictionary) -> void:
	var world: World = ctx.world
	_step_hooked(world)
	_step_duels(world, float(ctx.delta))
	_burn_debts(world, float(ctx.delta))
	var e := Effects.index_of("toll_ghost")
	for p: Player in world.players.values():
		if p.variation_of("toll_run") == "":
			continue
		var left := float(p.motor["toll_ghost"]) if p.alive and haunts(p.motor) else 0.0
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

## A share of what a blow took is written into his debt: the effect's stacks are the health.
func owe(t: ItemTriggers.Trigger) -> void:
	var p: Player = t.world.players.get(t.owner.id)
	if p == null:
		return
	var more := roundi(t.amount * t.value("share") / 100.0)
	if more > 0:
		var total := mini(owed_to(p) + more, floori(float(p.stats["max_health"])))
		_noted[p.peer_id] = total
		_set_debt(t.world, p, total)


## The levy: a blow that met somebody takes back part of the debt as health.
func _collect(world: World, p: Player, met: Array[Dictionary]) -> void:
	var owed := owed_to(p)
	if owed <= 0 or p.variation_of("toll_levy") == "":
		return
	var other: Callable = debts.get(p.variation_of("toll_levy"), Callable())
	if other.is_valid():
		other.call(world, p, owed, met)
		return
	levy(world, p, won_back(owed, _value(p, "toll_levy", "back", LEVY_BACK)), _value(p, "toll_levy", "gain", LEVY_GAIN))


## Takes `amount` out of the debt as health, `gain` percent more of it than is taken. Returns what of the debt there was
## room for.
func levy(world: World, p: Player, amount: int, gain := 0.0) -> float:
	var more := 1.0 + gain / 100.0
	var healed := clampf(float(p.stats["max_health"]) - p.hp, 0.0, amount * more)
	var ref := {"kind": "player", "id": p.peer_id}
	world.ref_heal(ref, amount * more, ref, "toll_levy")
	write_off(world, p, healed / more)
	return healed / more


## What one blow brings back of a debt: `share` percent of it.
static func won_back(owed: int, share: float) -> int:
	return mini(owed, ceili(owed * share / 100.0))


## Server: whatever else heals him brings part of the debt on top, and that much is no longer owed.
func _on_heal(ctx: Dictionary) -> void:
	var target: Dictionary = ctx.target
	if ctx.cancel or ctx.reason == "toll_levy" or float(ctx.amount) <= 0.0 or target.get("kind", "") != "player":
		return
	var p: Player = (ctx.world as World).players.get(target.id)
	if p == null or owed_to(p) <= 0 or float(_amp_rest.get(p.peer_id, 0.0)) > 0.0:
		return
	var room := floori(float(p.stats["max_health"]) - p.hp - float(ctx.amount))
	var more := mini(ceili(owed_to(p) * _value(p, "toll_debt", "amp", DEBT_AMP) / 100.0), room)
	if more <= 0:
		return
	_amp_rest[p.peer_id] = AMP_EVERY
	ctx.amount = float(ctx.amount) + more
	write_off(ctx.world, p, more)


## Server: the debt burns down evenly.
func _burn_debts(world: World, delta: float) -> void:
	for id: int in _amp_rest:
		_amp_rest[id] = float(_amp_rest[id]) - delta
	for p: Player in world.players.values():
		if owed_to(p) > 0:
			write_off(world, p, _burn_rate(p) * delta)


## Health a second that burns off his debt: the same all the way down from the last blow on him.
func _burn_rate(p: Player) -> float:
	return float(_noted.get(p.peer_id, owed_to(p))) * _value(p, "toll_debt", "drain", DEBT_BURN) / 100.0


## So much of what he is owed is gone: healed, spent or burnt.
func write_off(world: World, p: Player, amount: float) -> void:
	var owed := owed_to(p)
	if owed <= 0 or amount <= 0.0:
		return
	var gone: float = float(_loose.get(p.peer_id, 0.0)) + amount
	_loose[p.peer_id] = gone - floorf(gone)
	if gone >= 1.0:
		_set_debt(world, p, owed - floori(gone))


func _set_debt(world: World, p: Player, owed: int) -> void:
	var e := Effects.index_of("toll_debt")
	if owed <= 0:
		_loose.erase(p.peer_id)
		if p.effects.has(e):
			p.effects[e][0] = 0.001
			p.effects[e][1] = 0
		return
	if not p.effects.has(e):
		_loose.erase(p.peer_id)
		p.add_effect(e, EffectDef.LASTING, 1, 1.0, world.encode_ref({"kind": "player", "id": p.peer_id}))
	# Set here and not by add_effect: a debt as large as his health is more than an effect may pile up.
	p.effects[e][0] = EffectDef.LASTING
	p.effects[e][1] = owed


## The health he is owed now.
static func owed_to(p: Player) -> int:
	var e := Effects.index_of("toll_debt")
	return int(p.effects[e][1]) if p.effects.has(e) else 0


# --- The duel ----------------------------------------------------------------

## The strongest enemy round him is chained to him. With nobody there it costs nothing.
func use_duel(world: World, caster: Dictionary, _level: int, id: String) -> void:
	world.after(CHAIN_OUT, func() -> void:
		var p: Player = world.players.get(caster.id)
		if p == null or not p.alive:
			return
		var slot := strongest(world, p.position)
		if slot < 0:
			var state: Array = p.ability_state.get(id, [])
			if not state.is_empty():
				state[0] = 1
				state[1] = 0.0
			p.mana = minf(p.mana + DUEL_MANA, float(p.stats["max_mana"]))
			return
		_end_duel(world, p)
		var foe := {"kind": "enemy", "id": slot}
		# The light ones come to him, to the others he goes: the graveyard is where they meet.
		var comes := world.enemies.movable(slot) and world.enemies.shoves.light(slot)
		var spot := before(world, p, world.enemies.pos[slot])
		var time := _value(p, "toll_duel", "time", DUEL_TIME)
		var field := _value(p, "toll_duel", "field", DUEL_FIELD)
		var middle := (p.position + spot) * 0.5 if comes else world.enemies.pos[slot]
		_duels[[world.get_instance_id(), p.peer_id]] = {"slot": slot, "gen": world.enemies.gen[slot], "at": middle, "left": time, "wait": 1.0,
			"look": 0.0, "field": field, "how": _kinds[id], "enemy": world.enemies.defs[world.enemies.etype[slot]].id}
		p.add_effect(Effects.index_of("toll_duel"), time, 1, 1.0, world.encode_ref(caster))
		Effects.apply(world, caster, foe, "toll_bound", time, 1.0, 1, id)
		world.push_event(["vfx", "toll_chain", p.middle(), {"to": world.ref_pos(foe), "peer": p.peer_id, "met": true, "slot": slot,
			"seconds": time, "important": true}])
		world.push_event(["vfx", "toll_grave", middle, {"peer": p.peer_id, "seconds": time, "yaw": p.yaw, "radius": field, "important": true}])
		if comes:
			bring(world, slot, spot)
		else:
			go(world, p, foe)
		_tell(world, p, _duels[[world.get_instance_id(), p.peer_id]], "began"))


## Another duel (star_toll.gd). how: "open": nobody is kept out; and, each func(world, p, duel): "began", "each" every
## DUEL_LOOK seconds, "won", "over" when the time is up and the bound one lives.
func bout(id: String, how: Dictionary) -> Dictionary:
	_kinds[id] = how
	return {"predict": predict_chain, "play": thrown, "use": func(t: ItemTriggers.Trigger) -> void: use_duel(t.world, t.owner, t.stacks, id)}


static func _tell(world: World, p: Player, duel: Dictionary, what: String) -> void:
	if duel.how.has(what):
		duel.how[what].call(world, p, duel)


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
		var room: float = duel.field - DUEL_FIELD + DUEL_ROOM
		duel.left -= delta
		duel.wait -= delta
		if duel.left <= 0.0 or not p.alive or world.enemies.alive[slot] == 0 or world.enemies.gen[slot] != duel.gen:
			_end_duel(world, p)
			if p.alive and world.enemies.alive[slot] == 1 and world.enemies.gen[slot] == duel.gen:
				_tell(world, p, duel, "over")
			continue
		duel.look -= delta
		if duel.look <= 0.0:
			duel.look = DUEL_LOOK
			if not duel.how.get("open", false):
				_keep_out(world, duel)
			_tell(world, p, duel, "each")
			if not _duels.has(key):
				continue
		if duel.wait <= 0.0 and world.enemies.movable(slot) and _flat(world.enemies.pos[slot], duel.at) > room:
			# Back before him, or into the middle while he is not there himself.
			duel.wait = 1.0
			var to: Vector3 = before(world, p, world.enemies.pos[slot]) if _flat(p.position, duel.at) < room else duel.at
			var off := Vector3(to.x - duel.at.x, 0.0, to.z - duel.at.z).limit_length(room - 0.5)
			bring(world, slot, Vector3(duel.at.x + off.x, to.y, duel.at.z + off.z))


## All other enemies are thrown out of the graveyard, and held at its fence when they come back. Not a boss, nor what is
## built where it stands, nor whoever is in a duel of his own.
func _keep_out(world: World, duel: Dictionary) -> void:
	var foes := world.enemies
	var middle: Vector3 = duel.at
	var field: float = duel.field
	for i in foes.size:
		if foes.alive[i] == 0 or absf(foes.pos[i].x - middle.x) > field or absf(foes.pos[i].z - middle.z) > field:
			continue
		var far := _flat(foes.pos[i], middle)
		if far >= field or foes.appearing[i] > 0.0 or foes.tossed[i] != 0 or not foes.movable(i) or foes.sides.is_ally(i) or _bound(world, i):
			continue
		var out := Vector3(foes.pos[i].x - middle.x, 0.0, foes.pos[i].z - middle.z)
		out = out / far if far > 0.1 else Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		if field - far < DUEL_DEEP:
			foes.pos[i] += out * (field - far)
			continue
		var to := middle + out * (field + DUEL_DEEP)
		to.y = world.level.height_at(to.x, to.z) if world.level else middle.y
		foes.throw_at(i, to, maxf((field + DUEL_DEEP - far) / DUEL_THROW, 0.3))


## Whom he has called to a duel, {} for nobody.
func bound_to(world: World, peer: int) -> Dictionary:
	var duel: Dictionary = _duels.get([world.get_instance_id(), peer], {})
	return {"kind": "enemy", "id": duel.slot} if not duel.is_empty() else {}


func _bound(world: World, slot: int) -> bool:
	for key: Array in _duels:
		if key[0] == world.get_instance_id() and _duels[key].slot == slot:
			return true
	return false


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _end_duel(world: World, p: Player) -> void:
	_duels.erase([world.get_instance_id(), p.peer_id])
	var e := Effects.index_of("toll_duel")
	if p.effects.has(e):
		p.effects[e][0] = minf(float(p.effects[e][0]), 0.001)


func _on_kill(ctx: Dictionary) -> void:
	if ctx.attacker.get("kind") != "player" or _duels.is_empty() and _hooked.is_empty():
		return
	var world: World = ctx.world
	var p: Player = world.players.get(ctx.attacker.id)
	if p == null:
		return
	var key := [world.get_instance_id(), p.peer_id]
	var hooked: Dictionary = _hooked.get(key, {})
	if not hooked.is_empty() and hooked.body.kind == "enemy" and hooked.body.id == ctx.enemy:
		_unhook(world, p)
	var duel: Dictionary = _duels.get(key, {})
	if not duel.is_empty() and duel.slot == ctx.enemy:
		_win(world, p, duel)


## The bound one has fallen by his own hand: from now on he and every blow of his are a little stronger.
func _win(world: World, p: Player, duel: Dictionary) -> void:
	_end_duel(world, p)
	world.give_item(p, "toll_won", 1)
	world.push_event(["vfx", "toll_won", duel.at, {"peer": p.peer_id, "important": true}])
	_tell(world, p, duel, "won")


## What the duels of this run have brought him, in the tip of the duel.
func _tally_duel(p: Player) -> Array:
	return winnings(int(p.items.get("toll_won", 0)))


static func winnings(won: int) -> Array:
	if won <= 0:
		return []
	var out := []
	for gain: Array in [["TOLL_WON_DAMAGE", DUEL_PRIZE, STEEL], ["TOLL_WON_HEALTH", DUEL_HEALTH, Color(0.90, 0.40, 0.33)]]:
		var number := Describe.number(gain[1] * won)
		out.append({"text": TranslationServer.translate(gain[0]) % number, "tip": true, "color": gain[2]})
	return out
