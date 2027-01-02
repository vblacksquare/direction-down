class_name InteractHint
## What the interact key would do for the local player right now, as the HUD words it ("" = nothing).
## The same order as World.player_interact: a fallen teammate, else the nearest of a mod's candidate (Interact), a
## pickup and an object, else the way off the planet.


static func text(world: World, p: Player) -> String:
	var view := world.evacuation_view
	var place := view.hold_prompt(p) if view else ""
	# Whoever holds the boss point can do nothing but let go of it.
	if p.motor.get("holding", false):
		return place
	var other := _other(world, p)
	return other + "\n" + place if other != "" and place != "" else other + place


## What a press of the key would do, apart from the boss point's place, which takes a long one.
static func _other(world: World, p: Player) -> String:
	var key := Binds.hint("interact")
	var fallen := Revival.nearest(world, p)
	if fallen:
		return Describe.t("HUD_REVIVE") % [key, fallen.player_name]
	var pickup := world.pickups.nearest(p.position)
	var object := world.objects.nearest(p.position)
	var own := Interact.pick(world, p, pickup, object)
	if not own.is_empty():
		return "[%s] %s" % [key, String(TranslationServer.translate(str(own.get("hint", ""))))]
	if not pickup.is_empty() and (object.is_empty()
			or p.position.distance_squared_to(pickup.pos) <= p.position.distance_squared_to(object.pos)):
		var item: ItemDef = Content.items.get(pickup.item)
		return Describe.t("HUD_TAKE_ITEM") % [key, Describe.label(item.name_key, item.id)] if item else ""
	if object.is_empty():
		return world.evacuation_view.prompt(p) if world.evacuation_view else ""
	var def := MapObjects.def_of(object)
	var name := Describe.label(def.name_key, def.id)
	if def.hint.is_valid():
		var words := str(def.hint.call(world, p, object))
		return "[%s] %s" % [key, words] if words != "" else ""
	var asked := world.objects.price_of(p, object)
	if asked.price > 0:
		var currency: CurrencyDef = Content.currencies.get(asked.currency)
		if currency:
			return Describe.t("HUD_OPEN_OBJECT_CURRENCY") % [key, name, asked.price, Describe.t(currency.name_key)]
		return Describe.t("HUD_OPEN_OBJECT_COST") % [key, name, asked.price]
	return Describe.t("HUD_OPEN_OBJECT") % [key, name]
