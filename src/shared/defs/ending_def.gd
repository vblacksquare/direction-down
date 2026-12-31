class_name EndingDef
extends RefCounted
## How a run ends before the table of results (EndingScreen): a picture, a few lines and the condition they are for.
## Of those whose side and condition fit the run, the one with the highest priority is shown; of equal ones the last
## registered. No fitting ending: the results come at once.
##
## "Facts" of the run, what conditions are about and what {..} in a line may name:
## {won, journey, teams, mode, planet (the one the run ended on, "" the first), burned (planet ids in the order burned),
##  planets (how many), lost (names of those who did not come back), held (names of those who stayed to hold the boss
##  point, Evacuation; they are not among the lost), players (the size of the party), time (seconds)}.

## A picture: aboard the ship with the planet going dark (EndingShip), over the fallen with the camera rising
## (EndingWorld), where somebody stayed to hold (EndingHold), or none but what `build` draws.
const PICTURES := ["ship", "world", "hold", ""]
## The keys of a condition, see holds().
const CONDITIONS := ["journey", "teams", "mode", "planet", "burned", "planets_min", "planets_max", "lost_min",
	"lost_max", "held_min", "held_max", "players_min", "players_max", "time_min", "time_max"]

var id := ""
## Whether it is for a run that was won or one that was lost.
var won := false
## A condition (holds) on top of `won`.
var when: Variant = {}
var priority := 0
var picture := "world"
## One entry per line said, in order: [translation key, seconds, condition] (the last may be left out), or a list of
## such, of which the first that fits is said.
var lines: Array = []
## Optional Callable(screen: EndingScreen), called as it starts: a mod draws its own picture on it.
var build := Callable()
## Seconds it lasts; 0: as long as the picture and the lines take. Never longer than EndingScreen.LONGEST.
var length := 0.0
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = d.get("id", "")
	won = bool(d.get("won", false))
	when = d.get("when", {})
	priority = int(d.get("priority", 0))
	picture = str(d.get("picture", "ship" if won else "world"))
	lines = d.get("lines", [])
	build = d.get("build", Callable())
	length = float(d.get("length", 0.0))
	mod_id = p_mod_id


## Whether `condition` holds for the run: a Callable(facts) -> bool, or a Dictionary of CONDITIONS, all of which have to.
static func holds(condition: Variant, facts: Dictionary) -> bool:
	if condition is Callable:
		return (condition as Callable).is_valid() and bool((condition as Callable).call(facts))
	if not condition is Dictionary:
		return false
	for key: String in condition:
		var wanted: Variant = condition[key]
		var bound := key.ends_with("_min") or key.ends_with("_max")
		var fact := key.left(-4) if bound else key
		var got: Variant = facts.get(fact)
		if fact in ["lost", "held"]:
			got = (facts.get(fact, []) as Array).size()
		if key.ends_with("_min"):
			if float(got if got != null else 0.0) < float(wanted):
				return false
		elif key.ends_with("_max"):
			if float(got if got != null else 0.0) > float(wanted):
				return false
		elif key == "burned":
			if not (facts.get("burned", []) as Array).has(wanted):
				return false
		elif wanted is Array:
			if not (wanted as Array).has(got):
				return false
		elif got != wanted:
			return false
	return true


## The one of `endings` that is shown for this run, null for none.
static func choose(endings: Array, facts: Dictionary) -> EndingDef:
	var best: EndingDef = null
	for def: EndingDef in endings:
		if def.won == bool(facts.get("won", false)) and holds(def.when, facts) \
				and (best == null or def.priority >= best.priority):
			best = def
	return best


## What is said for this run: [[translation key, seconds], ...].
func said(facts: Dictionary) -> Array:
	var out: Array = []
	for entry: Array in lines:
		var choices: Array = entry if not entry.is_empty() and entry[0] is Array else [entry]
		for line: Array in choices:
			if line.size() < 3 or holds(line[2], facts):
				out.append([line[0], float(line[1])])
				break
	return out


## The text of a line with what it names of the run filled in: {names} (of the lost), {held}, {planets}, {minutes}.
static func worded(text: String, facts: Dictionary) -> String:
	return text.format({"names": ", ".join(PackedStringArray(facts.get("lost", []))),
		"held": ", ".join(PackedStringArray(facts.get("held", []))),
		"planets": int(facts.get("planets", 0)), "minutes": roundi(float(facts.get("time", 0.0)) / 60.0)})


## What is wrong with the lines and conditions of a mod's ending, for its author.
func problems() -> Array[String]:
	var out: Array[String] = []
	if picture not in PICTURES:
		out.append("no picture \"%s\": %s" % [picture, ", ".join(PICTURES)])
	_check_condition(when, out)
	for entry: Variant in lines:
		if not entry is Array or entry.is_empty():
			out.append("a line is [translation key, seconds, condition], not %s" % [entry])
			continue
		for line: Variant in (entry if entry[0] is Array else [entry]):
			if not (line is Array and line.size() >= 2 and line.size() <= 3 and line[0] is String
					and (line[1] is float or line[1] is int)):
				out.append("a line is [translation key, seconds, condition], not %s" % [line])
			elif line.size() == 3:
				_check_condition(line[2], out)
	return out


static func _check_condition(condition: Variant, out: Array[String]) -> void:
	if condition is Callable:
		return
	if not condition is Dictionary:
		out.append("a condition is a Dictionary or a Callable(facts), not %s" % [condition])
		return
	for key: Variant in condition:
		if str(key) not in CONDITIONS:
			out.append("unknown condition \"%s\": %s" % [key, ", ".join(CONDITIONS)])
