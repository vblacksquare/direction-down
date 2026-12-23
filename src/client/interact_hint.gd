class_name InteractHint
## What the interact key would do for the local player right now, as the HUD words it ("" = nothing).
## The same order as World.player_interact: a fallen teammate, else the nearer of a pickup and an object,
## else the way off the planet.


static func text(world: World, p: Player) -> String:
	var key := Binds.text(Binds.event_of("interact"))
	var fallen := Revival.nearest(world, p)
	if fallen:
		return Describe.t("HUD_REVIVE") % [key, fallen.player_name]
	var pickup := world.pickups.nearest(p.position)
	var object := world.objects.nearest(p.position)
	if not pickup.is_empty() and (object.is_empty()
			or p.position.distance_squared_to(pickup.pos) <= p.position.distance_squared_to(object.pos)):
		var item: ItemDef = Content.items.get(pickup.item)
		return Describe.t("HUD_TAKE_ITEM") % [key, Describe.label(item.name_key, item.id)] if item else ""
	if object.is_empty():
		return world.evacuation_view.prompt(p) if world.evacuation_view else ""
	var def := MapObjects.def_of(object)
	var name := Describe.label(def.name_key, def.id)
	if def.hint.is_valid():
		return "[%s] %s" % [key, def.hint.call(world, p, object)]
	if def.cost > 0.0:
		return Describe.t("HUD_OPEN_OBJECT_COST") % [key, name, world.objects.cost_of(object)]
	return Describe.t("HUD_OPEN_OBJECT") % [key, name]
