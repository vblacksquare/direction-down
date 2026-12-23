extends ModBase
## Example mod: a second currency. Elites and bosses drop "echoes" for everybody alive; a well sells a card for them,
## and a player short of gold pays for a chest in echoes instead. The HUD, the character sheet and the end screen
## show them by themselves.

const ECHO := "example_echo"
const ELITE_DROP := 3.0
const BOSS_DROP := 20.0
## Gold one echo stands for, at a chest.
const GOLD_PER_ECHO := 6.0
const COLOR := Color(0.55, 0.9, 1.0)


func _mod_init() -> void:
	api.currency({"id": ECHO, "color": COLOR})
	api.map_object({"id": "example_echo_well", "count": 2, "cost": 9.0, "currency": ECHO, "rarity": "green",
		"rarities": {"green": 1.0},
		"mark": "altar", "bot": false, "color": Color(0.2, 0.25, 0.3), "glow": COLOR, "body_size": Vector3(1.2, 1.0, 1.2)})
	api.on("enemy.killed", _on_killed)
	api.on("object.price", _on_price)


func _on_killed(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var drop := BOSS_DROP if world.boss_fight.is_boss(ctx.enemy) else ELITE_DROP if ctx.elite != "" else 0.0
	if drop <= 0.0:
		return
	for p: Player in world.players.values():
		if p.alive:
			world.currencies.add(p, ECHO, drop, "kill")


## Asked on the server and on the clients alike: a chest a player cannot pay in gold costs them echoes, if they
## have enough.
func _on_price(ctx: Dictionary) -> void:
	var def: MapObjectDef = Content.map_objects.get(ctx.def_id)
	var player: Player = ctx.player
	if def == null or def.group != "chest" or ctx.currency != "" or player == null or player.gold >= ctx.price:
		return
	var echoes := maxi(ceili(float(ctx.price) / GOLD_PER_ECHO), 1)
	if ctx.world.currencies.of(player, ECHO) >= echoes:
		ctx.currency = ECHO
		ctx.price = echoes
