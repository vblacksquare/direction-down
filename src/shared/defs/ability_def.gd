class_name AbilityDef
extends RefCounted
## An active ability. Players get it from items (ItemDef.ability); extra copies of the item
## can add charges or make it stronger. A character's weapons are abilities too (an attack: no mana,
## held down it repeats, its cooldown follows attack speed).

var id := ""
var name_key := ""
var desc_key := ""
var color := Color(0.2, 0.95, 1.0)
var mana_cost := 0.0
## Seconds to restore one charge.
var cooldown := 1.0
var charges := 1
var charges_per_extra_copy := 0
## Held down, it goes off again as soon as it is ready (weapons). Otherwise once per press.
var hold := false
## A weapon attack: attack speed shortens its cooldown.
var attack := false
## A blow made with the whole body (Player.play_swing). A dash or a slide has no room for one: it is refused until
## that is over, so a blow of the series is never spent unseen.
var swing := false
## A weapon that leaves the hand (ThrownWeapons): its charge does not come back with time but with the weapon,
## when that has flown, stuck and returned. `cooldown` is then only what the descriptions show.
var thrown := false
## Needs the weapon in hand: refused while the player's thrown weapon is away. By default every `attack` does.
var armed := false
## Key it gets when the player has not bound it: "mouse_left", "mouse_right", "mouse_middle" or a key
## name ("Q", "F"). Taken or empty: the first free key of AbilityBinds.DEFAULT_KEYS.
var bind := ""
## A movement skill (the dash): the HUD shows it on its own, apart from the weapons and other abilities.
var movement := false
## How far it reaches, metres; 0 = not aimed at anything. The test bot uses it to pick what to press.
var reach := 0.0
## > 0: an enemy that carries the item uses it on its cooldown, at the nearest player within this many metres
## (EnemyAttacks). `use` then gets an enemy as its caster; the rest here is for players.
var enemy_range := 0.0
## func(motor: Dictionary, frame: Array, stats: Dictionary, stacks: int)
## Movement part. Runs on the server AND on the owning client (prediction), so it may only
## read its arguments and change `motor` (see PlayerMotor.burst).
var predict := Callable()
## func(world: World, caster: Dictionary, stacks: int). Server only: damage, effects, spawns.
var use := Callable()
## func(player: Player). Clients only, looks only: animation, sound, effects. Runs on the owning client the
## moment it predicts the ability (not again when it replays input) and on the others when the server says
## it was used. Without it every client shows a ring where it was used.
var play := Callable()
## Sound id (SoundDef) played where it is used, at the same moments as `play`; "" for none.
var sound := ""
## What the hero does when the character selection shows the ability off: "attack" (the light polearm
## combo), "heavy", "throw", "cast" or "" (nothing to show). A weapon attack shows "attack" unless told otherwise.
var preview := ""
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "ABILITY_" + id.to_upper() + "_NAME"))
	desc_key = str(d.get("desc_key", "ABILITY_" + id.to_upper() + "_DESC"))
	color = d.get("color", color)
	mana_cost = float(d.get("mana_cost", mana_cost))
	cooldown = maxf(float(d.get("cooldown", cooldown)), 0.05)
	charges = maxi(int(d.get("charges", charges)), 1)
	charges_per_extra_copy = int(d.get("charges_per_extra_copy", charges_per_extra_copy))
	hold = bool(d.get("hold", hold))
	attack = bool(d.get("attack", attack))
	swing = bool(d.get("swing", swing))
	thrown = bool(d.get("thrown", thrown))
	armed = bool(d.get("armed", attack))
	bind = str(d.get("bind", bind))
	movement = bool(d.get("movement", movement))
	reach = float(d.get("reach", reach))
	enemy_range = float(d.get("enemy_range", enemy_range))
	predict = d.get("predict", predict)
	use = d.get("use", use)
	play = d.get("play", play)
	sound = str(d.get("sound", sound))
	preview = str(d.get("preview", "attack" if attack else ""))
	mod_id = p_mod_id


func max_charges(stacks: int) -> int:
	return charges + charges_per_extra_copy * maxi(stacks - 1, 0)
