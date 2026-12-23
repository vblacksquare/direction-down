extends ModBase
## Example mod: a hero with two forms. Hurting enemies fills essence (motor state, so the owner's prediction knows it);
## with enough of it they turn into a walking machine for as long as they like, and back. Shows AbilityDef.can_use,
## a character that cannot be picked, World.set_character with keep_items and a status effect that carries stats.

const HERO := "shapeshifter"
const BEAST := "shifted_machine"
const ESSENCE := "shapeshifter_essence"
const COST := 50.0
const FULL := 100.0
## Essence for each point of damage dealt.
const GAIN := 0.25


func _mod_init() -> void:
	api.motor_state({ESSENCE: 0.0})
	api.effect({"id": "shift_rush", "duration": 8.0, "buff": true, "stats": {"attack_speed_pct": 40.0, "move_speed": 1.5}})
	api.ability({"id": "shift", "bind": "Z", "cooldown": 4.0, "can_use": _can_shift, "predict": _spend, "use": _shift,
		"gauge": _gauge})
	api.ability({"id": "shift_back", "bind": "Z", "cooldown": 4.0, "use": _shift_back})
	for ability: String in ["shift", "shift_back"]:
		# Innate and hidden: part of the character, never in a chest.
		api.item({"id": ability + "_item", "ability": ability, "pack": "innate", "rarity": "innate", "hidden": true,
			"chest_allowed": false, "enemy_allowed": false})
	_register_forms()
	api.on("damage.after", _on_damage_after)


## The bodies and weapons of two of the game's characters, so the example needs no models of its own.
func _register_forms() -> void:
	var man: CharacterDef = Content.characters["spearman"]
	var machine: CharacterDef = Content.characters["walker"]
	api.character({"id": HERO, "color": Color(0.75, 0.35, 0.9), "stats": man.stats,
		"items": man.items.merged({"shift_item": 1})})
	api.character({"id": BEAST, "selectable": false, "color": machine.color, "model": machine.model, "rig": machine.rig,
		"vfx": machine.vfx, "without": machine.without, "stats": machine.stats,
		"items": machine.items.merged({"shift_back_item": 1})})


## Server and owning client: only reads what both of them have.
func _can_shift(player: Player, _stacks: int) -> bool:
	return float(player.motor.get(ESSENCE, 0.0)) >= COST


## Server and owning client: the essence is spent the moment the key goes down.
func _spend(motor: Dictionary, _frame: Array, _stats: Dictionary, _stacks: int) -> void:
	motor[ESSENCE] = float(motor.get(ESSENCE, 0.0)) - COST


func _shift(world: World, caster: Dictionary, _stacks: int) -> void:
	var player: Player = world.players.get(caster.id)
	if player == null:
		return
	world.set_character(player, BEAST, true)
	Effects.apply(world, caster, caster, "shift_rush")


func _shift_back(world: World, caster: Dictionary, _stacks: int) -> void:
	var player: Player = world.players.get(caster.id)
	if player:
		world.set_character(player, HERO, true)


## Client: what the slot of "shift" shows filled.
func _gauge(player: Player) -> Dictionary:
	var essence := float(player.motor.get(ESSENCE, 0.0))
	return {"value": essence / FULL, "color": Color(0.75, 0.35, 0.9), "text": str(roundi(essence))}


func _on_damage_after(ctx: Dictionary) -> void:
	if ctx.attacker.kind != "player" or ctx.amount <= 0.0:
		return
	var player: Player = ctx.world.players.get(ctx.attacker.id)
	if player and player.character == HERO:
		player.motor[ESSENCE] = minf(float(player.motor.get(ESSENCE, 0.0)) + float(ctx.amount) * GAIN, FULL)
