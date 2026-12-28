class_name GoldExchange
## Server: as the party leaves a planet for the next one (Journey.go_on), each hero's leftover gold becomes that hero's
## own experience and the purse starts empty on the new planet. It is counted at the price of the planet left: where
## things cost twice as much, two gold are worth what one was on the first. Where a mod makes kills pay more with the
## difficulty (rule "kill_gold_exponent"), that is taken back too.
##
## Rules (Dials): "gold_to_xp", the experience one gold is worth on the first planet (0: nothing is exchanged), and
## "gold_xp_levels", the most levels one exchange brings (0: no limit). Hook: "gold.exchange".


## `stage`: that of the planet they fly to; the levels the exchange brings count among that planet's
## (rule "xp_planet_levels").
static func depart(world: World, stage: int) -> void:
	if world.run_over:
		return
	for p: Player in world.players.values():
		var deal := _deal(world, p.peer_id, p.player_name, p.gold, p.hero_level, p.xp)
		if deal.is_empty():
			continue
		p.gold -= deal.gold
		p.planet_stage = stage
		p.planet_levels = 0
		world.experience.gain(p, deal.xp, "gold")
		world.tell_gold_exchange(p, int(deal.gold), roundi(deal.xp))
	# Those who are gone for the moment get theirs where it waits for them.
	for pname: String in world.saved_players:
		var state: Dictionary = world.saved_players[pname]
		var deal := _deal(world, 0, pname, float(state.get("gold", 0.0)), int(state.get("hero_level", 1)),
			float(state.get("xp", 0.0)))
		if not deal.is_empty():
			_keep_for(state, deal, stage)


## {"gold": what is taken, "xp": what it makes}, or {} if nothing is exchanged.
static func _deal(world: World, peer: int, pname: String, gold: float, level: int, xp: float) -> Dictionary:
	var rate := Dials.of("gold_to_xp")
	if gold <= 0.0 or rate <= 0.0:
		return {}
	# By the price of this planet (MapObjects.planet_step): the same leftover share of a chest early and late.
	var worth := gold / world.objects.planet_step() / pow(maxf(world.difficulty, 1.0), Dials.of("kill_gold_exponent")) \
		* rate * Dials.of("xp")
	var most := int(Dials.of("gold_xp_levels"))
	if most > 0:
		# A hair over, so that rounding does not leave the last level a fraction short.
		var room := 0.001 - xp
		for i in most:
			room += Experience.needed(level + i)
		worth = minf(worth, maxf(room, 0.0))
	var ctx := {"world": world, "player": {"kind": "player", "id": peer}, "name": pname, "gold": gold, "xp": worth,
		"cancel": false}
	if Hooks.has_handlers("gold.exchange"):
		Hooks.emit("gold.exchange", ctx)
	var taken := clampf(float(ctx.gold), 0.0, gold)
	var got := float(ctx.xp)
	if ctx.cancel or not is_finite(taken) or not is_finite(got) or taken <= 0.0 and got <= 0.0:
		return {}
	return {"gold": taken, "xp": maxf(got, 0.0)}


## The same for a player's kept state (Player.save_state): the cards of the levels are offered when they are back.
static func _keep_for(state: Dictionary, deal: Dictionary, stage: int) -> void:
	state["gold"] = float(state.gold) - deal.gold
	var level := int(state.get("hero_level", 1))
	var xp := float(state.get("xp", 0.0)) + float(deal.xp)
	var gained := 0
	while gained < Experience.MOST_AT_ONCE and xp >= Experience.needed(level):
		xp -= Experience.needed(level)
		level += 1
		gained += 1
	state["hero_level"] = level
	state["xp"] = minf(xp, Experience.needed(level))
	state["choices"] = int(state.get("choices", 0)) + gained
	state["planet_stage"] = stage
	state["planet_levels"] = gained
