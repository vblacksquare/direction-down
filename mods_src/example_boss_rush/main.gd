extends ModBase
## Example mod: several boss fights in one run (since API 1.18). The game's two bosses come one after the other, then
## both at once under one bar, with a rest between the fights to open chests in; the last fight wins the run.

const WAVES: Array = [["rotten_treant"], ["drowned_keeper"], ["rotten_treant", "drowned_keeper"]]
## Seconds before the first fight, and between the fights.
const FIRST_REST := 30.0
const REST := 45.0
## No build-up before them: the bosses have less than at the end of a journey.
const HEALTH := 0.5
## Metres between two that come at once.
const APART := 18.0

## The fight of WAVES that is on or comes next, the seconds until it begins (0: it has), and its fights not yet won.
var wave := 0
var rest := 0
var left: Array = []


func _mod_init() -> void:
	api.mode({"id": "boss_rush", "tab": "trial", "boss": false, "journey": false,
		"hooks": {"run.started": _on_run, "boss.killed": _on_killed}})


func _on_run(ctx: Dictionary) -> void:
	wave = 0
	left.clear()
	_rest(ctx.world, FIRST_REST)
	api.after(1.0, _tick.bind(ctx.world), true)


func _rest(world: World, seconds: float) -> void:
	rest = int(seconds)
	_tell(world)


func _tick(world: World) -> void:
	if rest <= 0 or not world.is_server or world.run_over:
		return
	rest -= 1
	if rest > 0:
		_tell(world)
	else:
		_call_wave(world)


func _tell(world: World) -> void:
	if rest > 0:
		world.objectives.set_objective("boss_rush", {"text": "BOSS_RUSH_REST", "values": [rest]})
	else:
		world.objectives.set_objective("boss_rush", {"text": "BOSS_RUSH_FIGHT", "values": [wave + 1, WAVES.size()]})


## The bosses of one fight, side by side where the boss point would be. Those that come together share one bar: a "group".
func _call_wave(world: World) -> void:
	var bosses: Array = WAVES[wave]
	var at := world.boss_fight.point()
	left.clear()
	for i in bosses.size():
		var aside := Vector3((i - (bosses.size() - 1) * 0.5) * APART, 0.0, 0.0)
		var fight := world.boss_fight.call_boss(bosses[i], at + aside,
			{"health_mult": HEALTH, "group": "both" if bosses.size() > 1 else ""})
		if fight >= 0:
			left.append(fight)
	_tell(world)


func _on_killed(ctx: Dictionary) -> void:
	if not left.has(ctx.fight):
		return
	left.erase(ctx.fight)
	if not left.is_empty():
		return
	var world: World = ctx.world
	wave += 1
	if wave >= WAVES.size():
		world.objectives.remove("boss_rush")
		world.finish_run(true)
	else:
		_rest(world, REST)
