extends Node
## What each pack and each card makes in a fight, per second of the run: nodes, new materials, new meshes. A match
## with a local server, headless, a knot of enemies kept up, the hero hitting all the time. Not a test: a table.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/perf/card_churn.gd
##   --packs=base,brink   only these (else every pack)
##   --cards              every card of them by itself too
##   --all                every card of every pack at once, for twice as long
##   --seconds=6          of each measurement
## PORT=... in the environment picks the port of the server.

const Churn := preload("res://tools/tests/lib/churn.gd")
const Fight := preload("res://tools/tests/lib/fight.gd")
const TIME_LIMIT := 1500.0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var fight := Fight.new()
	add_child(fight)
	if not await fight.begin("card_churn"):
		get_tree().quit(1)
		return
	var seconds := float(Net.arg("seconds", "6"))
	var churn := Churn.new()
	churn.start(get_tree())
	var packs: Dictionary = {}
	for def: ItemDef in Content.items.values():
		if def.pack != "" and not def.hidden and def.chest_allowed:
			(packs.get_or_add(def.pack, []) as Array).append(def.id)
	var only := Net.arg("packs", "").split(",", false)
	await _measure(fight, churn, "no cards", [], seconds)
	if Net.has_arg("all"):
		var all: Array = []
		for pack: String in packs:
			all.append_array(packs[pack])
		await _measure(fight, churn, "every card", all, seconds * 2.0)
	for pack: String in packs:
		if not only.is_empty() and pack not in only:
			continue
		await _measure(fight, churn, "pack " + pack, packs[pack], seconds)
		if Net.has_arg("cards"):
			for id: String in packs[pack]:
				await _measure(fight, churn, "card " + id, [id], seconds)
	fight.end()
	get_tree().quit(0)


func _measure(fight: Fight, churn: Churn, name: String, cards: Array, seconds: float) -> void:
	await fight.deal(cards, 3)
	churn.take()
	var spent := await fight.run(seconds)
	var made := churn.take()
	print("[churn] %-34s nodes/s %6.0f  materials/s %6.1f  meshes/s %6.1f  | %s" % [name, made.nodes / spent,
		made.materials / spent, made.meshes / spent, Churn.top(made.kinds, 5)])
