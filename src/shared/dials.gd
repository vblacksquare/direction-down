class_name Dials
## The dials of the match: multipliers of its time, sizes, damage and the rest, 1 each in the ordinary game. The same on
## the server and on every client, which predict and draw by them: the server decides and World sends every change.
##
## A dial is turned by several at once: each source (a mod, the mode, the console, whoever calls set_value) has a value of
## its own, and they are multiplied. So two mods that both touch one dial do not undo each other, and taking a source
## away leaves the rest as they were. The product stays within the dial's limits.
##
## A rule is the other kind of number the match goes by: a plain value with its own default (seconds, metres,
## chances), read the same way (of). Plain values cannot be multiplied together, so the one with the highest rank
## counts: the console's over what server code set (the latest of those), over the run's difficulty and modifiers
## ("options"), over the mode's, over the mods' as they load (the one loaded last), over the default. Sources, replication and what outlives a run are as for dials.

## The game's own: id -> [least, most]. Mods add theirs with ModApi.dial.
const GAME := {
	# Time. "time" runs the whole match, sounds and effects apart; the others only their part of it, on top.
	"time": [0.1, 4.0], "player_time": [0.1, 4.0], "enemy_time": [0.0, 4.0], "projectile_time": [0.0, 4.0],
	# Sizes, with what is hit and what is drawn alike; of pickups only the looks.
	"player_size": [0.2, 5.0], "enemy_size": [0.2, 5.0], "projectile_size": [0.1, 10.0], "pickup_size": [0.2, 5.0],
	# Fighting.
	"player_damage": [0.0, 100.0], "enemy_damage": [0.0, 100.0], "player_health": [0.01, 100.0],
	"enemy_health": [0.01, 100.0], "player_attack_speed": [0.1, 5.0], "cooldown_speed": [0.0, 20.0],
	"knockback": [0.0, 10.0],
	# Movement.
	"player_speed": [0.0, 5.0], "enemy_speed": [0.0, 5.0], "gravity": [0.05, 5.0],
	# The run.
	"spawn_rate": [0.0, 20.0], "gold": [0.0, 100.0], "xp": [0.0, 100.0], "difficulty_growth": [0.0, 20.0],
}
## The game's own rules: id -> [default, least, most]. Each has a description, RULE_<ID>. Mods add theirs with
## ModApi.dial and a "default".
const RULES := {
	# Revival: seconds of holding the key, metres from the body, share of health.
	"revive_time": [4.0, 0.1, 60.0], "revive_range": [2.5, 0.5, 30.0], "revive_health": [0.5, 0.01, 1.0],
	# Joining: seconds of the run during which a newcomer still spawns alive.
	"late_join_grace": [60.0, 0.0, 3600.0],
	# Difficulty: per minute, and how much faster with every player after the first (a share of that).
	"difficulty_per_minute": [0.15, 0.0, 10.0], "difficulty_per_player": [0.1, 0.0, 5.0],
	# On a journey every further planet makes the difficulty this share higher.
	"difficulty_per_stage": [0.2, 0.0, 5.0],
	# The director's income a second: base + per difficulty, times 1 + per player after the first; and how many
	# enemies it may buy in one tick.
	"director_rate_base": [1.25, 0.0, 100.0], "director_rate_per_difficulty": [1.25, 0.0, 100.0],
	"director_rate_per_player": [0.25, 0.0, 10.0], "spawn_burst": [8.0, 1.0, 64.0],
	# How the director's income bends with the difficulty (director_rate); 1: a straight line. Below 1 the later
	# planets bring fewer bodies, each stronger, and a kill pays that much more (director_scarcity).
	"director_rate_difficulty_power": [0.45, 0.1, 3.0],
	# The pace of a level (SpawnWaves): the seconds of calm it begins with and the share of the income that comes in
	# them; then the seconds from wave to wave (0: an even stream), the share of the income that comes in waves, how long
	# one takes to arrive, how much larger than the first each further one is, and at most.
	"calm_time": [60.0, 0.0, 3600.0], "calm_rate": [0.25, 0.0, 10.0],
	"spawn_wave_every": [35.0, 0.0, 3600.0], "spawn_wave_share": [0.7, 0.0, 1.0], "spawn_wave_time": [6.0, 0.0, 600.0],
	"spawn_wave_growth": [0.1, 0.0, 10.0], "spawn_wave_growth_max": [1.0, 0.0, 100.0],
	# Where enemies appear: metres from a player, tries to find a place out of sight, and half the view cone
	# (degrees) that counts as sight.
	"enemy_spawn_near": [25.0, 0.0, 200.0], "enemy_spawn_far": [40.0, 1.0, 200.0],
	"enemy_spawn_tries": [12.0, 1.0, 64.0], "enemy_spawn_view_angle": [70.0, 0.0, 180.0],
	# Enemies as difficulty grows above 1: health and what their blows do (each 1 + per_difficulty * the points above
	# 1 to its power, see enemy_health_growth), elites, items.
	# Health, blows and the director's income are fitted to the units a hero holds by that time, so that with no dial turned
	# the threat (Threat.power) keeps level with them (docs/rebalance/pace.md).
	"enemy_health_per_difficulty": [1.8, 0.0, 10.0], "enemy_health_difficulty_power": [1.15, 0.1, 5.0],
	"enemy_damage_per_difficulty": [0.25, 0.0, 10.0], "enemy_damage_difficulty_power": [0.8, 0.1, 5.0],
	"elite_chance_per_difficulty": [0.05, 0.0, 1.0], "elite_chance_max": [0.12, 0.0, 1.0],
	"enemy_item_chance_per_difficulty": [0.15, 0.0, 1.0], "enemy_item_chance_max": [0.8, 0.0, 1.0],
	"enemy_item_rolls_per_difficulty": [1.0, 0.0, 5.0],
	# Alarms (AlarmDef) go up at their difficulty times this.
	"alarm_difficulty_scale": [1.0, 0.1, 100.0],
	# Camps (CampDef) on a level: their counts times this. From the next level or run.
	"camp_count_scale": [1.0, 0.0, 5.0],
	# What the behaviour of items (damage, effects) is worth on an enemy that carries them, next to a player.
	"item_proc_enemy_share": [0.35, 0.0, 10.0],
	# The share of their two radii enemies may sink into each other before they are moved apart (1: not at all).
	"enemy_overlap": [0.1, 0.0, 1.0],
	# Seconds a melee enemy may get no closer to its target before it tries another way (0: never).
	"enemy_stall_time": [2.0, 0.0, 30.0],
	# The share of melee climbers that go up after a player on a wall or a height; the rest wait below.
	"enemy_climb_share": [0.6, 0.0, 1.0],
	# Tactics (EnemyTactics): how long the moods of a lone enemy last, times this (0: no moods, straight at the player);
	# the chance that one runs off when charged; how many round one player make a swarm (0: never); how many after one
	# make a horde, which has no tactics (0: never); and the seconds of a swarm's waves of attack and of the lulls
	# between them (0: no lulls).
	"enemy_mood_time": [1.0, 0.0, 10.0], "enemy_flee_chance": [0.12, 0.0, 1.0], "enemy_swarm_from": [8.0, 0.0, 1000.0],
	"enemy_horde_from": [40.0, 0.0, 100000.0],
	"enemy_wave_time": [6.0, 1.0, 60.0], "enemy_lull_time": [1.4, 0.0, 30.0],
	# The swarm mind (SwarmMind): how many of a swarming kind near each other are one swarm (0: no swarms), how near
	# (metres), how far a swarm opens to close in from two sides (0: straight), and the share of it lost at once that
	# breaks it apart for a moment (0: never).
	"enemy_flock_from": [8.0, 0.0, 1000.0], "enemy_flock_link": [3.5, 1.0, 10.0], "enemy_flock_wings": [1.0, 0.0, 2.0],
	"enemy_flock_losses": [0.34, 0.0, 1.0], "enemy_flock_bite": [1.3, 0.5, 3.0],
	# A climber goes round a spire that rises more than this over its prey (metres), where the way round is open.
	"enemy_spire_over": [16.0, 0.0, 1000.0],
	# 0: a body that runs on walls cannot hold on to a teammate (TeammateHold).
	"climb_teammates": [1.0, 0.0, 1.0],
	# Enemy attacks: seconds between two, before the first, and before a beam hits the same player again.
	"enemy_attack_pause": [1.2, 0.0, 30.0], "enemy_attack_first_delay": [1.0, 0.0, 30.0],
	"enemy_beam_rehit": [0.8, 0.1, 30.0],
	# A chest's price rises with every chest its buyer has bought in the run (MapObjectDef.price_curve): the first price
	# times 1 + price_step * n + price_bend * (n / price_bend_at) ^ price_bend_power, a straight part and then a bend
	# that takes over at about "price_bend_at" chests (docs/rebalance/pace.md).
	"price_step": [0.05, 0.0, 100.0], "price_bend": [0.7, 0.0, 1000.0],
	"price_bend_at": [20.0, 1.0, 100000.0], "price_bend_power": [4.0, 1.0, 10.0],
	# Every such rise, the straight "price_growth" of an object too, times this; 0: prices do not rise.
	"price_growth_scale": [1.0, 0.0, 100.0],
	# What kills, containers, camps and altars pay: the plain gold times "gold_pay_start" times the pay step of the
	# planet, 1 + gold_pay_step * b + gold_pay_bend * b ^ gold_pay_bend_power with b planets left behind
	# (MapObjects.pay_step). Cards that name gold take the step alone.
	"gold_pay_start": [0.7, 0.0, 100.0], "gold_pay_step": [0.2, 0.0, 100.0],
	"gold_pay_bend": [0.3, 0.0, 100.0], "gold_pay_bend_power": [2.5, 1.0, 10.0],
	# On the way to the next planet leftover gold becomes experience (GoldExchange): what one gold is worth at
	# the first planet (0: the gold is kept), and the most levels one exchange brings (0: no limit).
	"gold_to_xp": [0.125, 0.0, 100.0], "gold_xp_levels": [1.0, 0.0, 100.0],
	# Gold for a kill is the enemy's gold times difficulty to this power (0: the same all run).
	"kill_gold_exponent": [0.0, 0.0, 3.0],
	# A kill pays less the more enemies the director sends for each hero (Director.crowd): the gold is divided by that
	# number to this power, so that gold follows the threat and larger waves do not bring a flood of it; 0: not divided.
	"kill_gold_crowd_power": [1.0, 0.0, 3.0],
	# Experience (Experience): what the first level takes, the share of that each further one takes more, and the part by
	# which a kill's worth is divided for every living hero after the first (0: each gets the whole, 1: it is shared out).
	"xp_first": [25.0, 1.0, 1000000.0], "xp_growth": [0.0, 0.0, 10.0], "xp_split": [1.0, 0.0, 1.0],
	# The steep start: how many times as dear the levels get over the first few (1: no steeper than "xp_growth" makes
	# them) and the level from which they are that dear. A wave or a camp then brings one level, not five.
	"xp_slowdown": [8.0, 1.0, 100.0], "xp_slowdown_level": [4.0, 2.0, 1000.0],
	# The bend far up: a level costs 1 + (levels behind it / "xp_bend_at") ^ "xp_bend_power" times as much on top, so
	# that later planets, whose enemies are worth more, do not bring levels faster. 0 as "xp_bend_at": no bend.
	"xp_bend_at": [20.0, 0.0, 1000000.0], "xp_bend_power": [2.0, 1.0, 10.0],
	# The most levels a hero gains on one planet at the full pace (0: no limit) and the share of a kill's experience
	# that counts from then on, until the next planet: a safety net above the usual 5 to 8.
	"xp_planet_levels": [12.0, 0.0, 1000.0], "xp_over_share": [0.1, 0.0, 1.0],
	# The cards of a level (Experience): how often each comes in each rarity, next to the other rarities, and the points
	# one of that rarity gives its number (StatLevels): a point is half a level, one copy of the item.
	"upgrade_white_weight": [75.0, 0.0, 1000000.0], "upgrade_green_weight": [20.0, 0.0, 1000000.0],
	"upgrade_epic_weight": [4.0, 0.0, 1000000.0], "upgrade_red_weight": [1.0, 0.0, 1000000.0],
	"upgrade_white_points": [1.0, 1.0, 100.0], "upgrade_green_points": [2.0, 1.0, 100.0],
	"upgrade_epic_points": [4.0, 1.0, 100.0], "upgrade_red_points": [10.0, 1.0, 100.0],
	# Lifesteal brings a hero, or an ally, at most this share of full health (percent) a second; 0: no end.
	"lifesteal_cap": [2.0, 0.0, 100.0],
	# Fighting: how much each point of armor counts, and the periodic barrier of "barrier_pulse_pct".
	"armor_strength": [0.06, 0.0, 1.0],
	"barrier_pulse_period": [8.0, 0.5, 120.0], "barrier_pulse_time": [4.0, 0.1, 120.0],
	# Whether chests may stand on platforms that are reached by jumping, and whether the living can revive the fallen
	# (and a journey's next planet does): 1 yes, 0 no.
	"chests_on_heights": [1.0, 0.0, 1.0], "revival_allowed": [1.0, 0.0, 1.0],
	# The boss point: metres from which a player activates it.
	"boss_activate_range": [4.0, 1.0, 50.0],
	# The share of its health every boss and mini-boss (EnemyDef.boss) has, a mod's too, on every difficulty: over what
	# its definition, the difficulty and the players make of it.
	"boss_health": [0.85, 0.01, 100.0],
	# The most allies of the players alive at once (EnemyWorld.set_side), apart from the director's limit.
	"ally_max": [40.0, 0.0, 500.0],
	# The most networked things of mods at once (Entities).
	"entity_max": [128.0, 0.0, 1000.0],
	# Teams (ModApi.team): 1 yes, 0 no. Gold of a kill or an object goes to the team that earned it; items pass, and
	# pings are seen, only within a team; the health of the other teams is shown.
	"team_gold": [1.0, 0.0, 1.0], "team_items": [1.0, 0.0, 1.0], "team_pings": [1.0, 0.0, 1.0],
	"team_health": [0.0, 0.0, 1.0],
	# Evacuation (see Evacuation.defaults), read when the boss dies; evacuation_height is read as it goes.
	"evacuation_charge": [3.0, 0.0, 60.0], "evacuation_radius": [9.0, 1.0, 100.0],
	"evacuation_height": [12.0, 1.0, 200.0], "evacuation_time": [180.0, 1.0, 3600.0],
	"evacuation_ready_time": [3.0, 0.0, 3600.0], "evacuation_hold_ready_time": [10.0, 0.0, 3600.0],
	"evacuation_poison_time": [60.0, 0.0, 3600.0], "evacuation_poison_every": [10.0, 0.5, 600.0],
	"evacuation_rush": [1.6, 0.1, 10.0], "evacuation_burn": [5.0, 0.0, 60.0],
	# The flight between two planets (ShipFlight), read as it begins: whether there is one (1 yes, 0 no: the next planet
	# follows at once), seconds from the first player on the hatch to the jump, and from the moment all of them are.
	"flight_allowed": [1.0, 0.0, 1.0], "flight_jump_time": [30.0, 0.0, 600.0], "flight_ready_time": [3.0, 0.0, 60.0],
}
## The sources that outlive a run; the others are gone with it.
const LASTING: Array[String] = ["console", "mode", "options"]

## Raised by every change: World sends the state and tells the bodies when it sees another number.
static var revision := 0
## Source -> {dial id: value}, besides what mods set as they load (Content.dial_base).
static var _turned: Dictionary = {}
## On a client: the server's Content.dial_base, which counts instead of its own. Null: its own.
static var _served_base: Variant = null
## Dial id -> the product, only of those that are not 1; rule id -> its value, only of those turned or a mod's own.
static var _values: Dictionary = {}
## Rule id -> {source: value}, the latest set last, besides what mods set as they load (Content.rule_base).
static var _ruled: Dictionary = {}
## Rule id -> value, those of _values that are rules. A client is sent these instead of working them out.
static var _rules: Dictionary = {}
static var _served_rules: Variant = null


## What a dial or a rule stands at.
static func of(id: String) -> float:
	var value: Variant = _values.get(id)
	if typeof(value) != TYPE_NIL:
		return value
	var rule: Variant = RULES.get(id)
	return 1.0 if typeof(rule) == TYPE_NIL else rule[0]


## What the director earns a second for a lone hero at this difficulty, before the waves and the dials (rules
## "director_rate_*"): "base + per_difficulty" at difficulty 1, then bent by the power.
static func director_rate(difficulty: float) -> float:
	return of("director_rate_base") + of("director_rate_per_difficulty") \
		* (1.0 + pow(maxf(difficulty - 1.0, 0.0), of("director_rate_difficulty_power")))


## How many times fewer bodies come at this difficulty than if the income grew in a straight line with it. Gold and
## experience are counted by that line, so the kill of one the waves sent pays this much more (Director.wave_pay).
static func director_scarcity(difficulty: float) -> float:
	var rate := director_rate(difficulty)
	var straight := of("director_rate_base") + of("director_rate_per_difficulty") * maxf(difficulty, 1.0)
	return straight / rate if rate > 0.0 else 1.0


## The health of an enemy that comes at this difficulty, next to its definition's: 1 at difficulty 1, then ever
## faster (rules "enemy_health_*"). Everything that makes an enemy, and the threat panel, goes by it.
static func enemy_health_growth(difficulty: float) -> float:
	return 1.0 + of("enemy_health_per_difficulty") \
		* pow(maxf(difficulty - 1.0, 0.0), of("enemy_health_difficulty_power"))


## The same for what enemies' blows do (rules "enemy_damage_*"); Combat applies it.
static func enemy_damage_growth(difficulty: float) -> float:
	return 1.0 + of("enemy_damage_per_difficulty") \
		* pow(maxf(difficulty - 1.0, 0.0), of("enemy_damage_difficulty_power"))


## Every dial there is: id -> [least, most].
static func limits() -> Dictionary:
	var out := GAME.duplicate()
	for def: DialDef in Content.dials.values():
		if not def.rule:
			out[def.id] = [def.min_value, def.max_value]
	return out


## Every rule there is: id -> [default, least, most].
static func rules() -> Dictionary:
	var out := RULES.duplicate()
	for def: DialDef in Content.dials.values():
		if def.rule:
			out[def.id] = [def.default_value, def.min_value, def.max_value]
	return out


## The translation key of what a rule is for.
static func rule_desc_key(id: String) -> String:
	var def: DialDef = Content.dials.get(id)
	return def.desc_key if def else "RULE_" + id.to_upper()


## Sets a rule for one source. False if there is no such rule or the value is no number.
static func set_rule(id: String, value: float, source: String = "mod") -> bool:
	if not rules().has(id) or not is_finite(value):
		push_error("[dials] no rule '%s', or a bad value %s" % [id, value])
		return false
	var own: Dictionary = _ruled.get(id, {})
	if own.get(source) == value and own.keys().back() == source:
		return true
	own.erase(source)
	own[source] = value
	_ruled[id] = own
	refresh()
	return true


## Takes back what a source set a rule to.
static func reset_rule(id: String, source: String = "mod") -> bool:
	if not rules().has(id):
		push_error("[dials] no rule '%s'" % id)
		return false
	if _drop_rule(id, source):
		refresh()
	return true


static func _drop_rule(id: String, source: String) -> bool:
	var own: Dictionary = _ruled.get(id, {})
	if not own.erase(source):
		return false
	if own.is_empty():
		_ruled.erase(id)
	return true


## Every rule a source sets, in place of what it set before (a mode's).
static func set_all_rules(values: Dictionary, source: String) -> void:
	if _served_rules != null:
		return
	var had := {}
	for id: String in _ruled:
		if _ruled[id].has(source):
			had[id] = _ruled[id][source]
	if had == values:
		return
	for id: String in had:
		_drop_rule(id, source)
	for id: String in values:
		set_rule(id, float(values[id]), source)
	refresh()


## Turns a dial for one source; 1 takes that source's part back. False if there is no such dial or the value is no number.
static func set_value(id: String, value: float, source: String = "mod") -> bool:
	if not limits().has(id) or not is_finite(value):
		push_error("[dials] no dial '%s', or a bad value %s" % [id, value])
		return false
	var own: Dictionary = _turned.get(source, {})
	if float(own.get(id, 1.0)) == value:
		return true
	if value == 1.0:
		own.erase(id)
	else:
		own[id] = value
	if own.is_empty():
		_turned.erase(source)
	else:
		_turned[source] = own
	refresh()
	return true


## Everything a source sets, in place of what it set before.
static func set_all(values: Dictionary, source: String) -> void:
	# A client goes by the server's word once it has it.
	if _served_base != null or values == _turned.get(source, {}):
		return
	_turned.erase(source)
	for id: String in values:
		set_value(id, float(values[id]), source)
	refresh()


## Takes back everything a source has set, dials and rules.
static func clear(source: String) -> void:
	var changed := _turned.erase(source)
	for id: String in _ruled.keys():
		changed = _drop_rule(id, source) or changed
	if changed:
		refresh()


## Another run: what was turned during the last one is back.
static func new_run() -> void:
	var sources: Array = _turned.keys()
	for own: Dictionary in _ruled.values():
		sources.append_array(own.keys())
	for source: String in sources:
		if source not in LASTING:
			clear(source)


## The match is over for this process: only what its own mods set as they loaded is left.
static func restore() -> void:
	_turned = {}
	_served_base = null
	_ruled = {}
	_served_rules = null
	refresh()


static func state() -> Dictionary:
	return {"base": Content.dial_base, "turned": _turned, "rules": _rules}


## Client: the server's dials.
static func take_state(s: Dictionary) -> void:
	_served_base = s.base
	_turned = s.turned
	_served_rules = s.rules
	refresh()


## Works the products out anew.
static func refresh() -> void:
	var known := limits()
	var base: Dictionary = Content.dial_base if _served_base == null else _served_base
	_values = {}
	for own: Dictionary in base.values() + _turned.values():
		for id: String in own:
			_values[id] = of(id) * float(own[id])
	for id: String in _values.keys():
		# A server mod's own dial has no limits here: the server keeps to them, and its value is only read there.
		if known.has(id):
			_values[id] = clampf(_values[id], known[id][0], known[id][1])
	_refresh_rules()
	revision += 1
	MatchClock.set_speed(of("time"))


static func _refresh_rules() -> void:
	var known := rules()
	_rules = {}
	for id: String in known:
		var own_def: bool = not RULES.has(id)
		var value: float = known[id][0]
		if _served_rules != null:
			value = _served_rules.get(id, value)
		else:
			value = clampf(_resolve_rule(id, value), known[id][1], known[id][2])
		if own_def or value != known[id][0]:
			_rules[id] = value
	# A server mod's own rule is unknown to a client: nothing there reads it.
	_values.merge(_rules)


static func _resolve_rule(id: String, value: float) -> float:
	for own: Dictionary in Content.rule_base.values():
		value = own.get(id, value)
	var set_by: Dictionary = _ruled.get(id, {})
	value = set_by.get("mode", value)
	value = set_by.get("options", value)
	for source: String in set_by:
		if source not in LASTING:
			value = set_by[source]
	return set_by.get("console", value)
