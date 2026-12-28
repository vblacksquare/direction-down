class_name Threat
extends RefCounted
## What the difficulty means to a player, on the client: which stage of threat (ThreatDef) it is, how far the next
## one is, and what each does, worked out from the same rules, dials and definitions the server goes by.

## Seconds of the run the pace of growth is measured over, and the least that is trusted.
const WINDOW := 30.0
const TRUSTED := 8.0

## The model of a hero that power() measures the threat against (docs/rebalance/pace.md, "The threat in units"): what
## a hero holding so many units deals to a lone enemy and takes, next to a hero with none. A sixth of the units are
## levels, which raise damage; the rest are cards, spread as the real packs spread them: percentage damage, crit,
## damage as a share of a hit, flat damage (small on a lone enemy, against the heroes' own blows), health and armor.
const LEVEL_SHARE := 1.0 / 6.0
const PER_LEVEL := 0.04
const PERCENT_PER_UNIT := 0.112 / 30.0
const CRIT_PER_UNIT := 0.136 * 0.1
const HIT_SHARE_PER_UNIT := 0.093 * 0.6 * 0.1
const FLAT_PER_UNIT := 0.01686
const HEALTH_PER_UNIT := 0.101 * 0.125
const ARMOR_PER_UNIT := 0.101 * 0.12
## What one card an enemy carries gives on average, as a share, by the pools the director rolls from (docs/rebalance/
## pace.md, "What an enemy's card gives"): damage (percentage cards, bonuses against a hurt hero, damage over time),
## crits, how often it strikes, and health (armor, counted against the two heroes of three who strike with steel). The
## behaviour of a card is taken at a quarter of the time where it waits for something.
const ITEM_DAMAGE := 0.036
const ITEM_CRIT := 0.006
const ITEM_SPEED := 0.026
const ITEM_HEALTH := 0.017

## [run time, difficulty] of the last WINDOW seconds, the oldest first.
var _samples: Array = []


## The stages, the calmest first; empty when no mod has any.
static func stages() -> Array:
	var out: Array = Content.threats.values()
	out.sort_custom(func(a: ThreatDef, b: ThreatDef) -> bool: return a.from < b.from if a.from != b.from else a.id < b.id)
	return out


## The index in stages() of the stage at `difficulty`; -1 when there are no stages.
static func stage_at(difficulty: float) -> int:
	var list := stages()
	var out := mini(0, list.size() - 1)
	for i in list.size():
		if difficulty >= (list[i] as ThreatDef).from:
			out = i
	return out


## How far `difficulty` is from its stage to the next one, 0..1; 1 past the last.
static func progress(difficulty: float) -> float:
	var list := stages()
	var i := stage_at(difficulty)
	if i < 0 or i + 1 >= list.size():
		return 1.0
	var from: float = (list[i] as ThreatDef).from
	return clampf((difficulty - from) / maxf((list[i + 1] as ThreatDef).from - from, 0.001), 0.0, 1.0)


# --- How fast it grows ---------------------------------------------------------

## The growth a second the rules give: per minute, the chosen difficulty's share of it, the players of the run and
## the stage of the journey (World._compute_difficulty).
static func rule_rate(players: int, journey_stage: int) -> float:
	var rate := Dials.of("difficulty_per_minute") / 60.0 * Dials.of("difficulty_growth") \
		* (1.0 + Dials.of("difficulty_per_player") * (maxi(players, 1) - 1))
	return rate * (1.0 + Dials.of("difficulty_per_stage") * journey_stage) if Journey.on() else rate


## Called every frame with what the server says, to see how fast it really grows: it can stand still (a fixed
## difficulty, a player who left) and a mod may change the sum (hook "difficulty.compute").
func observe(run_time: float, difficulty: float, expected: float) -> void:
	if not _samples.is_empty():
		var last: Array = _samples.back()
		var passed: float = run_time - last[0]
		# A new run, or a jump (a newcomer, another planet): what was measured is of no use.
		if passed < 0.0 or absf(difficulty - float(last[1])) > 3.0 * expected * passed + 0.05:
			_samples.clear()
		elif passed < 1.0:
			return
	_samples.append([run_time, difficulty])
	while _samples.size() > 2 and run_time - float(_samples[1][0]) >= WINDOW:
		_samples.pop_front()


## The growth a second: what was seen, else what the rules give. 0: it stands.
func rate(expected: float) -> float:
	if _samples.size() < 2 or float(_samples.back()[0]) - float(_samples[0][0]) < TRUSTED:
		return expected
	return maxf(float(_samples.back()[1]) - float(_samples[0][1]), 0.0) \
		/ (float(_samples.back()[0]) - float(_samples[0][0]))


# --- What it does -------------------------------------------------------------

## The health of an enemy that appears at `difficulty`, next to its definition's: 1.5 is half as much again.
static func enemy_health(difficulty: float) -> float:
	return Dials.enemy_health_growth(difficulty) * Dials.of("enemy_health")


## What an enemy's blow does at `difficulty`, next to its definition's, their items aside.
static func enemy_damage(difficulty: float) -> float:
	return Dials.enemy_damage_growth(difficulty) * Dials.of("enemy_damage")


## What the director earns next to what it earned at the start of the run: how many more come.
static func director_income(difficulty: float) -> float:
	return Dials.director_rate(difficulty) / maxf(Dials.director_rate(1.0), 0.001)


## The threat in the unit of the cards (docs/balance-units.md): how many units a hero would need to stand against what
## comes at `difficulty` as the hero of the start, with none, stands against the first planet; `players`: how many
## heroes are alive and share what comes. It is the mean of two sides:
## - the health that comes a second (enemy health, its cards' share of it, times the director's income) against what a
##   hero deals with so many units;
## - the health taken a minute (enemy blows, their cards' damage, crits and haste, times the income) against what a hero
##   bears.
## Both by the rules and dials in force, "spawn_rate", "enemy_health" and "enemy_damage" among them.
## It is the first wave of a planet, not its average minute: the waves (SpawnWaves) are left out because every planet has
## the same ones, from the first wave's size at its start to about one and a half times it in the middle and twice at its
## end. A hero who is level by this number is level with the first wave and behind in the later ones. Nor is what a mod
## does in a hook known here, or the cards a mod adds.
static func power(difficulty: float, players: int = 1) -> float:
	var n := maxi(players, 1)
	var bodies := director_income(difficulty) * Dials.of("spawn_rate") \
		* (1.0 + Dials.of("director_rate_per_player") * (n - 1)) / n
	var cards := enemy_items(difficulty)
	var health := enemy_health(difficulty) * bodies * (1.0 + ITEM_HEALTH * cards)
	var harm := enemy_damage(difficulty) * bodies * (1.0 + ITEM_DAMAGE * cards) * (1.0 + ITEM_CRIT * cards) \
		* (1.0 + ITEM_SPEED * cards)
	return (_units_to_kill(health) + _units_to_bear(harm)) / 2.0


## Damage a hero with `units` deals to a lone enemy, next to one with none.
static func _damage_of(units: float) -> float:
	var cards := units * (1.0 - LEVEL_SHARE)
	var percent := 1.0 + PERCENT_PER_UNIT * cards
	return (1.0 + CRIT_PER_UNIT * cards) * (1.0 + PER_LEVEL * units * LEVEL_SHARE) \
		* (pow(percent, 3.0) * (1.0 + HIT_SHARE_PER_UNIT * cards) + FLAT_PER_UNIT * cards * percent)


## The units that deal `times` the damage; 0 for no more than a hero with none deals.
static func _units_to_kill(times: float) -> float:
	if times <= 1.0:
		return 0.0
	var low := 0.0
	var high := 64.0
	while _damage_of(high) < times and high < 1.0e9:
		high *= 2.0
	for i in 40:
		var middle := (low + high) / 2.0
		if _damage_of(middle) < times:
			low = middle
		else:
			high = middle
	return low


## The units that bear `times` the harm: health and armor multiply, so it is a square equation of the cards.
static func _units_to_bear(times: float) -> float:
	if times <= 1.0:
		return 0.0
	var square := HEALTH_PER_UNIT * ARMOR_PER_UNIT
	var linear := HEALTH_PER_UNIT + ARMOR_PER_UNIT
	var cards := (sqrt(linear * linear + 4.0 * square * (times - 1.0)) - linear) / (2.0 * square)
	return cards / (1.0 - LEVEL_SHARE)


## The chance of each enemy bought being an elite, 0 while the difficulty allows none.
static func elite_chance(difficulty: float) -> float:
	for def: EliteDef in Content.elites.values():
		if def.min_difficulty <= difficulty and def.weight > 0.0:
			return clampf((difficulty - 1.0) * Dials.of("elite_chance_per_difficulty"), 0.0, Dials.of("elite_chance_max"))
	return 0.0


## Items an enemy carries on average.
static func enemy_items(difficulty: float) -> float:
	var chance := clampf((difficulty - 1.0) * Dials.of("enemy_item_chance_per_difficulty"), 0.0,
		Dials.of("enemy_item_chance_max"))
	return chance * int(difficulty * Dials.of("enemy_item_rolls_per_difficulty"))


## Prices and what containers pay, next to difficulty 1 (MapObjects.price). What a player has bought comes on top.
static func prices(difficulty: float) -> float:
	return pow(difficulty, MapObjects.PRICE_POWER)


static func kill_gold(difficulty: float) -> float:
	return pow(difficulty, Dials.of("kill_gold_exponent"))


static func alarm_at(def: AlarmDef) -> float:
	return def.difficulty * Dials.of("alarm_difficulty_scale")


## Whether an alarm holds this enemy back at `difficulty`. `raised`: ids of the alarms that are up whatever it is.
static func held_back(def: EnemyDef, difficulty: float, raised: Array) -> bool:
	if def.faction == "":
		return false
	var held := false
	for alarm: AlarmDef in Content.alarms.values():
		if def.faction in alarm.factions:
			if alarm.id in raised or alarm_at(alarm) <= difficulty:
				return false
			held = true
	return held


## The enemies of `planet` that come at `to` and do not at `from`, weakest first.
static func joining(planet: String, from: float, to: float, raised: Array) -> Array:
	var out: Array = []
	for id: String in Fauna.of(planet):
		var def: EnemyDef = Content.enemies[id]
		var now := def.min_difficulty <= from and not held_back(def, from, raised)
		if not now and def.min_difficulty <= to and not held_back(def, to, raised):
			out.append(def)
	out.sort_custom(func(a: EnemyDef, b: EnemyDef) -> bool: return a.min_difficulty < b.min_difficulty)
	return out


# --- The tip ------------------------------------------------------------------

## The tip (HoverTip) over the difficulty: what the stage does now and what the next one will. `state`:
## {difficulty, players (of the run), alive, journey_stage, planet, raised (alarm ids), rate (growth a second),
## options (RunOptions.state())}.
static func tip(state: Dictionary) -> Dictionary:
	var list := stages()
	var difficulty: float = state.difficulty
	var i := stage_at(difficulty)
	var kind: PackedStringArray = [Describe.t("HUD_DIFFICULTY") % difficulty]
	var chosen := RunOptions.text_of(state.get("options", {}))
	if chosen != "":
		kind.append(chosen)
	var out := {"title": Describe.t((list[i] as ThreatDef).name_key) if i >= 0 else kind[0],
		"color": (list[i] as ThreatDef).color if i >= 0 else UiStyle.bone, "kind": " · ".join(kind),
		"stats": _now_lines(state),
		"foot": Describe.t("THREAT_TIP_POWER") % roundi(power(difficulty, int(state.get("alive", 1))))}
	if i < 0:
		return out
	if i + 1 >= list.size():
		out["next_title"] = Describe.t("THREAT_TIP_LAST")
		out["upgrades"] = PackedStringArray([Describe.t("THREAT_TIP_LAST_ABOUT")])
		return out
	var next: ThreatDef = list[i + 1]
	out["next_title"] = Describe.t("THREAT_TIP_NEXT") % [Describe.t(next.name_key), _when(state, next.from)]
	out["upgrades"] = _next_lines(state, next.from)
	return out


static func _percent(mult: float) -> String:
	return Describe.amount(roundf((mult - 1.0) * 100.0), "%", true) if roundf((mult - 1.0) * 100.0) != 0.0 else "0%"


static func _times(mult: float) -> String:
	return "×" + Describe.number(snappedf(mult, 0.1))


static func _share(chance: float) -> String:
	return "%d%%" % roundi(chance * 100.0)


static func _now_lines(state: Dictionary) -> PackedStringArray:
	var d: float = state.difficulty
	var lines: PackedStringArray = [Describe.t("THREAT_TIP_HEALTH") % _percent(enemy_health(d))]
	lines.append(Describe.t("THREAT_TIP_DAMAGE") % _percent(enemy_damage(d)))
	lines.append(Describe.t("THREAT_TIP_SPAWN") % _times(director_income(d)))
	var alive := maxi(int(state.get("alive", 1)), 1)
	if alive > 1:
		lines.append(Describe.t("THREAT_TIP_PLAYERS")
			% [alive, _percent(1.0 + Dials.of("director_rate_per_player") * (alive - 1))])
	if elite_chance(d) > 0.0:
		lines.append(Describe.t("THREAT_TIP_ELITE") % _share(elite_chance(d)))
	else:
		lines.append(Describe.t("THREAT_TIP_NO_ELITE"))
	lines.append(Describe.t("THREAT_TIP_ITEMS") % Describe.number(snappedf(enemy_items(d), 0.1)))
	# Gold grows with the difficulty only where a mod asks for it.
	if MapObjects.PRICE_POWER == 0.0 and Dials.of("kill_gold_exponent") == 0.0:
		lines.append(Describe.t("THREAT_TIP_PRICES_FLAT"))
	else:
		lines.append(Describe.t("THREAT_TIP_PRICES") % [_times(prices(d)), _times(kill_gold(d))])
	return lines


static func _next_lines(state: Dictionary, to: float) -> PackedStringArray:
	var d: float = state.difficulty
	var raised: Array = state.get("raised", [])
	var lines: PackedStringArray = [
		Describe.t("THREAT_TIP_HEALTH") % "%s → %s" % [_percent(enemy_health(d)), _percent(enemy_health(to))],
		Describe.t("THREAT_TIP_DAMAGE") % "%s → %s" % [_percent(enemy_damage(d)), _percent(enemy_damage(to))],
		Describe.t("THREAT_TIP_SPAWN") % "%s → %s" % [_times(director_income(d)), _times(director_income(to))],
	]
	if elite_chance(to) > 0.0:
		lines.append(Describe.t("THREAT_TIP_ELITE") % "%s → %s" % [_share(elite_chance(d)), _share(elite_chance(to))])
	lines.append(Describe.t("THREAT_TIP_ITEMS") % "%s → %s" % [Describe.number(snappedf(enemy_items(d), 0.1)),
		Describe.number(snappedf(enemy_items(to), 0.1))])
	if not is_equal_approx(prices(d), prices(to)):
		lines.append(Describe.t("THREAT_TIP_PRICES_NEXT") % "%s → %s" % [_times(prices(d)), _times(prices(to))])
	var enemies: PackedStringArray = []
	for def: EnemyDef in joining(str(state.get("planet", "")), d, to, raised):
		enemies.append(Describe.enemy_name(def, null))
	if not enemies.is_empty():
		lines.append(Describe.t("THREAT_TIP_NEW_ENEMIES") % ", ".join(enemies))
	var elites: PackedStringArray = []
	for def: EliteDef in Content.elites.values():
		if def.min_difficulty > d and def.min_difficulty <= to and def.weight > 0.0:
			elites.append(Describe.label(def.name_key, def.id).get_slice("|", 0))
	if not elites.is_empty():
		lines.append(Describe.t("THREAT_TIP_NEW_ELITES") % ", ".join(elites))
	for alarm: AlarmDef in Content.alarms.values():
		if alarm.id not in raised and alarm_at(alarm) > d and alarm_at(alarm) <= to and alarm.message_key != "":
			lines.append(Describe.t("THREAT_TIP_ALARM") % [Describe.t(alarm.message_key),
				Describe.number(snappedf(alarm_at(alarm), 0.1))])
	return lines


## "через ≈4 мин" for the difficulty `to`.
static func _when(state: Dictionary, to: float) -> String:
	var rate: float = state.get("rate", 0.0)
	if rate <= 0.000001:
		return Describe.t("THREAT_TIP_STANDS")
	var seconds := maxf(to - float(state.difficulty), 0.0) / rate
	if seconds < 60.0:
		return Describe.t("THREAT_TIP_SOON")
	return Describe.t("THREAT_TIP_IN") % ceili(seconds / 60.0)
