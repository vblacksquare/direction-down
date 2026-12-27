extends RefCounted
## The base game's elites: the items only they carry and the modifiers built from them. Registered like any
## mod's content. Numbers are placeholders until balancing.

const Powers := preload("elite_powers.gd")
## Every elite of the game rolls a size between these, times the size elites used to be drawn at (EliteDef.scale).
const SIZE := [1.5, 2.0]

var api: ModApi
var powers: Powers


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_stats()
	_items()
	powers = Powers.new(api)
	powers.register()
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


## Fewer than there used to be (the rules "elite_chance_*"), bigger (each rolls its own size) and worth more for it:
## the director pays `cost_mult` times the enemy and it gives `gold_mult` times its gold, the two alike, so what a run
## pays stays what it was. A split one gives the rest through the three it leaves. `cost_mult` stays within 30% of
## what the health and the power multiply the threat by (docs/rebalance/enemies.md).
func _elites() -> void:
	_elite("fiery", "ember_heart", Color(1.0, 0.55, 0.05), ["e69f00", "e69f00", "ff7a3d"],
		{"mark": "triangle", "feature": "flames", "cost_mult": 4.0, "gold_mult": 4.0, "health_mult": 3.5, "weight": 1.0,
		"min_difficulty": 1.5, "control_resist": 30.0})
	_elite("shielded", "aegis_core", Color(0.25, 0.55, 1.0), ["0072b2", "0072b2", "2e86c8"],
		{"mark": "square", "feature": "plates", "cost_mult": 3.0, "gold_mult": 3.0, "health_mult": 3.5, "weight": 0.8,
		"min_difficulty": 2.0, "control_resist": 40.0})
	_elite("fast", "overclock_core", Color(0.75, 1.0, 0.2), ["f0e442", "f0e442", "d8f26a"],
		{"mark": "diamond", "feature": "fins", "cost_mult": 3.0, "gold_mult": 3.0, "health_mult": 2.5, "weight": 1.0,
		"min_difficulty": 1.3, "control_resist": 30.0})
	_elite("splitting", "split_core", Color(0.78, 0.55, 0.36), ["a67c52", "a67c52", "c48a6a"],
		{"mark": "circle", "feature": "lumps", "cost_mult": 4.0, "gold_mult": 1.0, "health_mult": 2.5, "weight": 0.8,
		"min_difficulty": 1.6, "control_resist": 30.0})
	_elite("mending", "mend_gland", Color(0.2, 0.9, 0.45), ["9fe8d0", "9fe8d0", "3ddc97"],
		{"mark": "cross", "feature": "lantern", "cost_mult": 4.0, "gold_mult": 4.0, "health_mult": 3.0, "weight": 0.7,
		"min_difficulty": 2.0, "control_resist": 40.0})
	_elite("grasping", "grasp_coil", Color(0.62, 0.32, 1.0), ["7b5cff", "7b5cff", "b06ad6"],
		{"mark": "star", "feature": "claws", "cost_mult": 3.5, "gold_mult": 3.5, "health_mult": 3.5, "weight": 0.7,
		"min_difficulty": 2.0, "control_resist": 50.0})
	_elite("frosty", "rime_heart", Color(0.62, 0.95, 1.0), ["9fd8ff", "9fd8ff", "a6f0e0"],
		{"mark": "hexagon", "feature": "ice", "cost_mult": 3.5, "gold_mult": 3.5, "health_mult": 3.0, "weight": 0.9,
		"min_difficulty": 1.4, "control_resist": 30.0})
	_elite("blinking", "flicker_shard", Color(1.0, 0.45, 0.85), ["cc79a7", "cc79a7", "ff9bd0"],
		{"mark": "diamond", "feature": "rings", "cost_mult": 3.0, "gold_mult": 3.0, "health_mult": 2.5, "weight": 0.9,
		"min_difficulty": 1.6, "control_resist": 30.0})
	_elite("mirrored", "mirror_shell", Color(0.72, 0.76, 0.84), ["c9ccd4", "c9ccd4", "c9ccd4"],
		{"mark": "square", "feature": "mirror", "cost_mult": 3.5, "gold_mult": 3.5, "health_mult": 3.0, "weight": 0.7,
		"min_difficulty": 2.2, "control_resist": 40.0})
	_elite("bloated", "bloat_sac", Color(0.55, 0.6, 0.12), ["8a7a10", "8a7a10", "8a8f3a"],
		{"mark": "hexagon", "feature": "sacs", "cost_mult": 3.0, "gold_mult": 3.0, "health_mult": 3.0, "weight": 0.9,
		"min_difficulty": 1.4, "control_resist": 30.0})
	_elite("leeching", "leech_maw", Color(0.08, 0.62, 0.62), ["008a74", "008a74", "1f9e9e"],
		{"mark": "circle", "feature": "orb", "cost_mult": 3.5, "gold_mult": 3.5, "health_mult": 3.0, "weight": 0.6,
		"min_difficulty": 2.2, "control_resist": 40.0})


func _elite(id: String, item: String, color: Color, blind: Array, rest: Dictionary) -> void:
	var d := {"id": id, "items": {item: 1}, "color": color, "size": SIZE, "blind_colors": {"protan": Color(blind[0]),
		"deutan": Color(blind[1]), "tritan": Color(blind[2])}}
	d.merge(rest)
	api.elite(d)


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
