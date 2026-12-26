extends RefCounted
## Which boss waits at the boss point. The players call it, as ever; Claude only says which one it will be.

var world: World
## EnemyDef id, "" for the planet's own.
var choice := ""


func _init(p_world: World) -> void:
	world = p_world


func choose(id: String) -> Dictionary:
	if id == "":
		return listed()
	if world.boss_fight.stage != "idle":
		return {"error": "the boss has been called already"}
	if id == "own":
		choice = ""
	elif id in _open():
		choice = id
	else:
		return {"error": "boss is own or one of %s" % ", ".join(_open())}
	return listed()


func listed() -> Dictionary:
	var own := _own()
	return {"stage": world.boss_fight.stage, "own": own, "to_choose_from": _open().map(func(id: String) -> Dictionary:
		return {"id": id, "name": str(TranslationServer.translate(Content.enemies[id].name_key))}),
		"will_come": choice if choice != "" else ("one of the planet's own" if own.size() > 1 else "".join(own))}


## The hook "boss.activate".
func activate(ctx: Dictionary) -> void:
	if choice != "" and ctx.fight == 0 and choice in _open():
		ctx.def_id = choice


func _own() -> Array[String]:
	return BossFight.bosses(str(world.level_info().get("planet", "")))


## Those that can take the place of the planet's own: with the same end to the fight. One that lies asleep under its square
## is not to be exchanged, for its body is there for all to see.
func _open() -> Array[String]:
	var own := _own()
	if own.is_empty() or own.any(func(id: String) -> bool: return Content.enemies[id].boss.has("sleeps")):
		return own
	var out: Array[String] = own.duplicate()
	var finale := str(Content.enemies[own[0]].boss.get("finale", "victory"))
	for def: EnemyDef in Content.enemies.values():
		if not def.boss.is_empty() and not def.is_mini() and def.id not in out and str(def.boss.get("finale", "victory")) == finale:
			out.append(def.id)
	return out
