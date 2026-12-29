extends RefCounted
## The shard of a dead star, which a boss leaves behind, and what it makes of the inborn abilities: five other workings of
## each, not only stronger or weaker but played another way (Variations, ItemDef.variant_of). They are described by the
## hero they belong to: star_navij.gd, star_ruda.gd, star_hex.gd, star_toll.gd.

const Star := preload("star_tools.gd")
const StarFx := preload("star_fx.gd")
const StarNavij := preload("star_navij.gd")
const StarRuda := preload("star_ruda.gd")
const StarHex := preload("star_hex.gd")
const StarToll := preload("star_toll.gd")

const SHARD := "dead_star_shard"

var navij: StarNavij
var ruda: StarRuda
var hex: StarHex
var toll: StarToll


## core: the mod's main script, what the originals are done with; p_ruda, p_hex, p_toll: ruda.gd, hex.gd and
## toll.gd.
func _init(api: ModApi, core: Object, p_ruda: Object, p_hex: Object, p_toll: Object) -> void:
	Star.api = api
	StarFx.register(api)
	api.rarity({"id": "star", "power": 0.0, "color": Star.STAR, "weight": 0.0, "pickup_sound": "pickup_yellow", "mark": "star", "announce": true})
	api.item({"id": SHARD, "rarity": "star", "reforges": true, "boss_drop": 1, "chest_allowed": false, "enemy_allowed": false,
		"view": StarFx.shard})
	# A mark of theirs on a body, whatever a variation counts there or means by it.
	api.effect({"id": "star_mark", "color": Star.STAR, "priority": 45, "duration": 12.0, "max_stacks": 5, "tint": 0.25})
	navij = StarNavij.new(api, core)
	ruda = StarRuda.new(api, p_ruda)
	hex = StarHex.new(api, p_hex)
	toll = StarToll.new(api, p_toll)
	p_ruda.star = ruda
	p_hex.star = hex
	api.on("items.changed", _on_items)


## What a variation has lent its owner goes with it.
func _on_items(ctx: Dictionary) -> void:
	var def: ItemDef = Content.items.get(ctx.item)
	if def and def.variant_of != "" and int(ctx.after) == 0:
		ctx.world.set_modifier(ctx.player, def.id, {})
		ctx.world.set_targeting(ctx.player, {}, def.id)
