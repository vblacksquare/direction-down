extends RefCounted
## The creatures of Storm Roost, the nesting cliffs over a storm: whoever lives there flies.
##
## The storm moth is a caster. It stops, plants its staff in the air, a line of light comes down to it from the clouds, and
## lightning falls where its target stood, ringed on the ground first. Struck while it calls, it drops low for a moment,
## within reach of a blade, though what it has already called still falls; killed, it takes its call with it. However
## many there are, they take turns: one call at a time, and a breath after it.
##
## They live only where a planet names them (Fauna), so their own weight is 0.

const StormFx := preload("storm_fx.gd")
const Windborne := preload("storm_windborne.gd")

## It calls the lightning from within this, metres, likes to hang about this far off and backs away from nearer.
const CALL_FAR := 21.0
const KEEP_FAR := 14.0
const KEEP_NEAR := 8.0
## Seconds between the lightning of one moth and the next one starting to call.
const CALL_GAP := 1.3
## Struck while calling, it sinks to this far over the ground in this long and hangs there, seconds.
const DROP_OVER := 0.15
const DROP_PULL := 0.3
const DROP_TIME := 1.8
## The height it flies at.
const FLY := 1.8
## The light in its eyes.
const AMBER := Color(1.0, 0.72, 0.25)
## On a match's enemies: the run's time when a moth last began to call. They share it, so that they take turns.
const CALLED := "storm_called"

var api: ModApi
## The planet's boss, which its creatures' file brings in.
var _boss: Windborne


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_register_sounds()
	_register_attacks()
	_register_enemies()
	api.on("damage.after", _on_hit)
	api.fauna("storm_roost", {"storm_moth": 0.27})
	_boss = Windborne.new(api)
	_boss.register()


## The game's own recordings, chosen for the sky's voice.
func _register_sounds() -> void:
	api.sound({"id": "storm_gather", "files": _takes("sounds/effects/chain_arc", 4), "volume_db": -2.0,
		"max_voices": 3, "min_interval": 0.2, "max_distance": 50.0, "priority": 1, "subtitle": "CAPTION_STORM_GATHER"})
	api.sound({"id": "storm_strike", "files": _takes("sounds/world/thunder", 4), "volume_db": -5.0,
		"max_voices": 3, "min_interval": 0.1, "max_distance": 80.0, "priority": 1, "pitch_random": 0.15,
		"subtitle": "CAPTION_STORM_STRIKE"})


func _takes(path: String, count: int) -> Array:
	var out: Array = []
	for i in count:
		out.append("%s_%02d.wav" % [path, i + 1])
	return out


func _register_attacks() -> void:
	api.vfx({"id": "storm_warm", "play": StormFx.warm})
	# Down out of the clouds on where the target stood: jumping is no answer, a step aside is.
	api.enemy_attack({"id": "storm_call", "shape": "circle", "at": "target", "radius": 2.6, "damage": 30.0,
		"damage_type": "magical", "windup": 1.6, "cooldown": 6.0, "recover": 0.8, "max_range": CALL_FAR,
		"reach_up": 14.0, "anim": "call", "warn_sound": "storm_gather", "hit_sound": "storm_strike", "mark": "scorch",
		"warn_view": StormFx.calling, "strike_view": StormFx.bolt})


func _register_enemies() -> void:
	api.enemy({
		"id": "storm_moth",
		"faction": Fauna.FACTION,
		"health": 90.0,
		"speed": 4.2,
		# The staff, swept at whoever walks up to it.
		"damage": 9.0,
		"attack_range": 2.3,
		"attack_cooldown": 2.0,
		"preferred_range": KEEP_FAR,
		"fly_height": FLY,
		"radius": 0.6,
		# The top of its staff and feelers; the body itself is some two metres.
		"height": 2.7,
		"cost": 40.0,
		"gold": 10.0,
		"min_difficulty": 1.5,
		"weight": 0.0,
		"color": AMBER,
		"model": "models/storm_moth.glb",
		"behavior": _moth,
		"attack_sound": "army_strike",
		"death_sound": "wisp_death",
		"remains": "ashes",
	})


## Hangs off its target and calls lightning on it when it is its turn; sweeps the staff at one who came close.
func _moth(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
	if turn.distance <= CALL_FAR and _may_call(turn.world) and turn.cast("storm_call"):
		turn.world.enemies.set_meta(CALLED, turn.world.run_time)
		return true
	turn.attack()
	if turn.distance > KEEP_FAR + 2.0:
		turn.direction = turn.way()
		turn.facing = Vector3.ZERO
	elif turn.distance < KEEP_NEAR and turn.distance > turn.reach:
		turn.direction = -turn.to_target() * 0.7
	else:
		# A slow drift round, every other one the other way.
		var side := 1.0 if turn.enemy % 2 == 0 else -1.0
		turn.direction = turn.to_target().rotated(Vector3.UP, PI * 0.5 * side) * 0.3
	return true


## Whether no moth has called lately. A new run starts its clock again, and so the turns.
func _may_call(world: World) -> bool:
	var windup: float = Content.enemy_attacks["storm_call"].windup
	var called := float(world.enemies.get_meta(CALLED, -1000.0))
	return world.run_time >= called + windup + CALL_GAP or world.run_time < called


## A moth struck while it calls drops low for a moment, once a call.
func _on_hit(ctx: Dictionary) -> void:
	if ctx.target.get("kind", "") != "enemy" or ctx.tags.get("dot", false) or ctx.killed or ctx.amount <= 0.0:
		return
	var world: World = ctx.world
	var slot: int = ctx.target.id
	var e := world.enemies
	if e.alive[slot] == 0 or e.def_of(slot).id != "storm_moth":
		return
	for cast: Dictionary in world.enemy_attacks.casts:
		if cast.slot != slot or cast.def.id != "storm_call" or cast.time <= 0.0:
			continue
		var memory: Dictionary = e.memories[slot]
		if memory.get("dropped", -1) == cast.telegraph.id:
			return
		memory.dropped = cast.telegraph.id
		var at: Vector3 = e.pos[slot]
		at.y = world.level.height_at(at.x, at.z) + DROP_OVER
		e.hold(slot, at, DROP_TIME, DROP_PULL)
		return
