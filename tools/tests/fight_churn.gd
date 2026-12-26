extends Node
## What a fight may not make too much of: nodes, materials and meshes per second of the run, with every card of every
## pack in hand, a knot of enemies kept up and the hero using all he has. A node, a material or a mesh made anew for
## every hit is what freezes a frame in chaos. Counted, so it says the same on a busy machine. A match with a local
## server, headless. Exits with code 1 if a count is over its limit; which cards make what:
## tools/tests/perf/card_churn.gd.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/fight_churn.gd
## PORT=... in the environment picks the port of the server.

const Churn := preload("res://tools/tests/lib/churn.gd")
const Fight := preload("res://tools/tests/lib/fight.gd")
const TIME_LIMIT := 300.0
const SECONDS := 10.0
## Per second of the run. Most of it is the hero's own: with three of all 185 cards he strikes half as often again as he
## did with three of the 121 there were until December 2026 (then 320 nodes and 90 materials), and runs over more grass.
## With the stronger legendary cards of the epic rarity he casts more again (three Mirror Nerves reach the cap of the
## recharge): 470 nodes and 130 materials, where it was 350 and 90.
const LIMITS := {"nodes": 520.0, "materials": 145.0, "meshes": 50.0}

var _failed := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var fight := Fight.new()
	add_child(fight)
	if not await fight.begin("fight_churn"):
		get_tree().quit(1)
		return
	var cards: Array = Content.items.values().filter(func(d: ItemDef) -> bool:
		return d.pack != "" and not d.hidden and d.chest_allowed).map(func(d: ItemDef) -> String: return d.id)
	await fight.deal(cards, 3)
	var churn := Churn.new()
	churn.start(get_tree())
	var spent := await fight.run(SECONDS)
	var made := churn.take()
	churn.stop()
	for what: String in LIMITS:
		var per_second: float = made[what] / spent
		var within := per_second <= float(LIMITS[what])
		_failed += 0 if within else 1
		print("%s: %s made per second: %.1f, at most %.0f" % ["ok" if within else "FAIL", what, per_second, LIMITS[what]])
	print("[test] the most made: " + Churn.top(made.kinds, 8))
	fight.end()
	print("[test] fight_churn: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)
