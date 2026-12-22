extends RefCounted
## The base game's elites: the items only they carry and the modifiers built from them. Registered like any
## mod's content. Numbers are placeholders until balancing.

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_stats()
	_items()
	_elites()
	api.on("damage.after", _on_hit)


func _stats() -> void:
	api.stat({"id": BarrierPulse.STAT, "group": "body", "default": 0.0, "min": 0.0, "percent": true})


## Never shown as items: chests never give them, and the director rolls them only as part of an elite.
func _items() -> void:
	var own := {"rarity": "yellow", "hidden": true}
	var item := func(d: Dictionary) -> void:
		d.merge(own)
		api.item(d)
	item.call({"id": "ember_heart", "values": {"power": [100.0, 25.0, "%"]}})
	item.call({"id": "aegis_core", "stats": {BarrierPulse.STAT: 30.0}})
	item.call({"id": "overclock_core", "stats": {"move_speed_pct": 45.0, "attack_speed_pct": 35.0}})


func _elites() -> void:
	api.elite({"id": "fiery", "items": {"ember_heart": 1}, "color": Color(1.0, 0.55, 0.05), "cost_mult": 2.5,
		"weight": 1.0, "min_difficulty": 1.5, "health_mult": 2.0, "gold_mult": 2.5, "control_resist": 30.0})
	api.elite({"id": "shielded", "items": {"aegis_core": 1}, "color": Color(0.25, 0.55, 1.0), "cost_mult": 3.0,
		"weight": 0.8, "min_difficulty": 2.0, "health_mult": 2.0, "gold_mult": 3.0, "control_resist": 40.0})
	api.elite({"id": "fast", "items": {"overclock_core": 1}, "color": Color(0.75, 1.0, 0.2), "cost_mult": 2.0,
		"weight": 1.0, "min_difficulty": 1.3, "health_mult": 1.5, "gold_mult": 2.0, "control_resist": 30.0})


## The ember heart: its carrier's attacks set alight what they hit.
func _on_hit(ctx: Dictionary) -> void:
	if ctx.proc <= 0.0 or ctx.killed:
		return
	var world: World = ctx.world
	var stacks := world.ref_stacks(ctx.attacker, "ember_heart")
	if stacks > 0:
		var def: ItemDef = Content.items["ember_heart"]
		Effects.apply(world, ctx.attacker, ctx.target, "burn", -1.0, def.value("power", stacks) / 100.0, 1,
			"ember_heart")
