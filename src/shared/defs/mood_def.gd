class_name MoodDef
extends RefCounted
## A way an enemy on its own acts for a while (EnemyTactics): press on, circle, hang back, run off... Which one is
## chosen goes by weight: the enemy's own ("moods" of EnemyDef.tactics), else this mood's weight for its kind of body.

## The kinds of body `weights` speaks of: melee, ranged (it has a projectile) and flying (fly_height above 0).
const KINDS: Array[String] = ["melee", "ranged", "flyer"]

var id := ""
## func(turn: EnemyTurn) -> void. Server only, a few times a second while the mood lasts: turn.direction holds where the
## game would go by itself; leave it or set another (flat, 1 long for full speed). turn.side, turn.reach and turn.keep
## help, and a flyer may set turn.lift. It may cast() and use_ability(); the basic attack is the game's to start.
var steer := Callable()
## The least and the most seconds it lasts.
var seconds := Vector2(2.0, 4.0)
## Whether the enemy starts its basic attack while in it. One that does not never follows another such, and ends as soon
## as the enemy is hurt.
var strikes := true
## How many times as fast a melee enemy's basic attack comes round in it (a ranged one shoots as ever).
var haste := 1.0
## Taken only when a player runs straight at the enemy, by the "enemy_flee_chance" rule.
var on_charge := false
## Kind of body ("melee", "ranged", "flyer") -> weight, for enemies that name no weights of their own.
var weights: Dictionary = {}
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	steer = d.get("steer", steer)
	var lasts: Variant = d.get("seconds", seconds)
	if lasts is Array and (lasts as Array).size() == 2:
		lasts = Vector2(float(lasts[0]), float(lasts[1]))
	if lasts is Vector2:
		seconds = lasts
	strikes = bool(d.get("strikes", strikes))
	haste = maxf(float(d.get("haste", haste)), 0.0)
	on_charge = bool(d.get("on_charge", on_charge))
	weights = d.get("weights", weights)
	mod_id = p_mod_id
