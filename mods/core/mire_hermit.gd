extends RefCounted
## The Warm Mire's boss, the Hermit of the Mire (Топный отшельник): a great stooped fish of the bog with its house on
## its back and a warm light in the window. The light is what leads people off the paths.
##
## No phases. It lunges down a lane with its jaws, sweeps its tail at whoever gets behind it (it turns slowly), throws
## logs from its own walls as it walks, bursts the mud up under everybody and leaves pools that hold the legs, blazes its
## window to draw in whoever looks at it, and, its signature, puts the light out and goes under the bog: only the light
## is seen, coming for whoever is nearest, and where it arrives the jaws come up. Shoot the light down and it comes up
## choking, open to every blow. The rules of the fight are docs/bosses/mire_hermit.md.
##
## The model is tools/blender/mire_hermit.py, its clips mire_hermit_anim.py. A telegraphed attack names a clip as it
## is, so each attack has a twin for every look of the house (_dress picks it); standing and walking the game picks by
## EnemyDef.bearings. The house wears down with health: a look only. Health is counted in docs/rebalance/bosses.md.

const Looks := preload("mire_hermit_fx.gd")

const ID := "mire_hermit"
const PLANET := "warm_mire"
## The yellow item every living player gets when it falls.
const DROP := "mire_hermit_window"
## The light out of its window while it is under the bog: a small enemy that can be shot down.
const LIGHT := "mire_hermit_light"

const LUNGE := "mire_hermit_lunge"
const TAIL := "mire_hermit_tail"
const TIMBER := "mire_hermit_timber"
const BOG := "mire_hermit_bog"
const LURE := "mire_hermit_lure"
const DIVE := "mire_hermit_dive"
const SURFACE := "mire_hermit_surface"
const CHOKE := "mire_hermit_choke"
const POOL := "mire_hermit_pool"
## Health (share) under which the house is broken open, and under which it is gutted. Looks only.
const BROKEN := 0.66
const GUTTED := 0.33
## The attacks that have a twin for a worn look, and the looks of each beyond its own (mire_hermit_anim.py).
const LOOKS := {LUNGE: [2, 3], TAIL: [2, 3], TIMBER: [2, 3], BOG: [2, 3], LURE: [2, 3], DIVE: [2, 3], SURFACE: [2, 3],
	CHOKE: [2, 3]}

## Radians a second it turns: slowly enough that a player can get behind it, which is what the tail is for.
const TURN := 1.7
## The tail is swept when somebody stands this far off its front, degrees, and this near, metres of its ordinary size.
const BEHIND := 105.0
const TAIL_REACH := 7.0
## The lunge, in metres of its ordinary size: the lane, where it starts from its middle, how far the body carries itself
## at most and how short of the target it stops. It goes at this speed, m/s.
const LANE_LENGTH := 13.0
const LANE_WIDTH := 4.0
const LANE_FROM := 1.5
const TRAVEL := 5.0
const CLOSE := 4.0
const LUNGE_SPEED := 24.0
## The light in the window, and once out of the house, metres from the feet of one of ordinary size.
const WINDOW := Vector3(0.0, 6.9, -1.0)
const LAMP := Vector3(0.0, 6.6, -5.0)

## The blazing window draws in whoever looks its way, this far off its view, degrees, and no farther than this, metres;
## the pull, m/s along the ground and up.
const GAZE := 60.0
const SEES := 45.0
const DRAG := 17.0
const DRAG_UP := 4.0

## The pools the burst mud leaves: how long they lie, how often they bite, how high the feet may be and still be in one,
## and how many lie at once at most.
const POOL_TIME := 7.0
const POOL_EVERY := 1.0
const POOL_DEEP := 0.8
const POOL_MOST := 12

## Under the bog: seconds into the fight before it first goes, how long the light drifts at most, how near a hero it
## has to come, how deep the body lies meanwhile, the light's health as a share of its own, and what more it takes while
## it chokes.
const FIRST_DIVE := 14.0
const DRIFT := 5.0
const ARRIVE := 2.2
const DEPTH := 20.0
## A hero faster than this has not run but been moved, m/s; and how far ahead of one the jaws and the mud are aimed, as
## a share of the windup and in metres at most.
const LEAPT := 25.0
const LEAD := 0.75
const LEAD_MOST := 9.0
## How long the body takes back up: the clients carry an enemy on past where it was last heard of, so a jump of 20 m
## would leave it hanging in the air. It comes to a stop instead.
const RISE := 0.4
const LIGHT_SHARE := 0.025
const CHOKE_TAKES := 0.3

var api: ModApi
## slot -> [enemy's generation, the look its house has been torn to: 1 whole, 2 broken open, 3 gutted]
var _torn: Dictionary = {}
## slot -> what is under the bog: {"gen", "light", "light_gen", "time", "at": where the light is, "seen": run time,
## and once it is on its way up "up" (0..1) and "lit" (the light was not shot down)}
var _dives: Dictionary = {}
## slot -> [generation, run time until which it chokes]
var _open: Dictionary = {}
## Pools that lie: [telegraph id, owner slot, owner generation].
var _pools: Array = []
## peer -> run time a pool last bit them.
var _bitten: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	_shapes()
	_attacks()
	_items()
	_hermit()
	_light()
	api.effect({"id": "mire_mud", "color": Color(0.36, 0.24, 0.1), "priority": 25, "duration": 0.4, "control": true,
		"move_speed_pct": -40.0})
	api.vfx({"id": "mire_hermit_splinters", "color": Looks.WOOD, "play": Looks.splinters})
	api.on("enemy.telegraph", _dress)
	api.on("damage.before", _on_blow)
	api.on("damage.after", _on_damage)
	api.on("boss.choose", _choose)
	api.on("enemy.killed", _on_death)
	api.on("run.started", _forget)


func _forget(_ctx: Dictionary) -> void:
	_torn.clear()
	_dives.clear()
	_open.clear()
	_pools.clear()
	_bitten.clear()


## The game's own recordings, under names of their own for their own captions.
func _sounds() -> void:
	var own := func(id: String, of: String, count: int, volume_db: float, caption: String) -> void:
		var files: Array = []
		for i in count:
			files.append("%s_%02d.wav" % [of, i + 1])
		api.sound({"id": id, "subtitle": caption, "files": files, "volume_db": volume_db, "pitch_random": 0.03,
			"max_voices": 2, "min_interval": 0.1, "priority": 1, "max_distance": 110.0})
	own.call("mire_hermit_call", "sounds/boss/boss_call", 2, 0.5, "CAPTION_MIRE_HERMIT_CALL")
	own.call("mire_hermit_roar", "sounds/boss/treant_roar_wounded", 2, 0.0, "CAPTION_MIRE_HERMIT_ROAR")
	own.call("mire_hermit_warn_jaws", "sounds/boss/boss_warning", 3, -1.0, "CAPTION_MIRE_HERMIT_JAWS")
	own.call("mire_hermit_warn_tail", "sounds/boss/treant_warn_vines", 2, -2.0, "CAPTION_MIRE_HERMIT_TAIL")
	own.call("mire_hermit_warn_timber", "sounds/boss/treant_creak", 3, 1.0, "CAPTION_MIRE_HERMIT_TIMBER")
	own.call("mire_hermit_warn_bog", "sounds/boss/treant_rumble", 2, -1.0, "CAPTION_MIRE_HERMIT_BOG")
	own.call("mire_hermit_warn_lure", "sounds/keeper/keeper_warn_lamp", 1, -1.0, "CAPTION_MIRE_HERMIT_LURE")
	own.call("mire_hermit_warn_dark", "level/warm_mire/sounds/bubbles", 3, 4.0, "CAPTION_MIRE_HERMIT_DARK")
	own.call("mire_hermit_warn_rise", "sounds/boss/treant_warn_wave", 2, 0.0, "CAPTION_MIRE_HERMIT_RISE")
	own.call("mire_hermit_choke", "level/warm_mire/sounds/breath", 3, 5.0, "CAPTION_MIRE_HERMIT_CHOKE")
	api.sound({"id": "mire_hermit_light_gone", "subtitle": "CAPTION_MIRE_HERMIT_LIGHT_GONE",
		"files": ["level/warm_mire/sounds/wisp_gone.wav"], "volume_db": 2.0, "priority": 1, "pitch_random": 0.02,
		"max_distance": 90.0})


func _shapes() -> void:
	api.attack_shape({"id": "mire_lane", "outline": _lane, "aim": _aim_lane, "hold": _lunge})
	api.attack_shape({"id": "mire_behind", "outline": _behind_outline, "aim": _aim_behind})
	api.attack_shape({"id": "mire_bursts", "outline": _disc, "aim": _aim_bursts, "strike": _spill})
	api.attack_shape({"id": "mire_pool", "outline": _disc, "hold": _wallow, "draw": Looks.pool})
	api.attack_shape({"id": "mire_lure", "outline": _nowhere, "aim": _aim_lure, "strike": _draw_in})
	api.attack_shape({"id": "mire_dark", "outline": _nowhere, "aim": _aim_lure, "strike": _go_under, "hold": _dive})
	api.attack_shape({"id": "mire_open", "outline": _nowhere, "hold": _choking})


func _attacks() -> void:
	api.projectile({"id": "mire_hermit_log", "speed": 27.0, "gravity": 9.0, "radius": 0.6, "life": 4.0,
		"splash_radius": 1.8, "glow": 0.0, "shape": "rock", "color": Color(0.38, 0.24, 0.12),
		"hit_sound": "boulder_impact", "view": Looks.log_view})
	var attack := func(d: Dictionary) -> void:
		d.merge({"warn_sound": "mire_hermit_warn_jaws", "hit_sound": "boss_slam", "mark": "", "shove": true})
		api.enemy_attack(d)
		for look: int in LOOKS.get(d.id, []):
			var worn := d.duplicate(true)
			worn.id = "%s_%d" % [d.id, look]
			worn.anim = "%s@%d" % [str(d.anim).get_slice("@", 0), look]
			api.enemy_attack(worn)
	# It was a house standing in the bog until it stood up.
	attack.call({"id": "mire_hermit_arrival", "anim": "arrival", "shape": "circle", "radius": 8.0, "damage": 26.0,
		"windup": 3.6, "recover": 1.4, "knock": 13.0, "knock_up": 8.0, "hit_sound": "treant_erupt",
		"warn_sound": "mire_hermit_call"})
	attack.call({"id": LUNGE, "anim": "lunge", "shape": "mire_lane", "damage": 25.0, "windup": 1.0, "recover": 0.9,
		"duration": 0.6, "cooldown": 5.0, "min_range": 3.0, "max_range": 12.0, "knock": 12.0, "knock_up": 5.0,
		"hit_sound": "treant_swing", "values": {"length": LANE_LENGTH, "width": LANE_WIDTH}})
	# Only when somebody is behind it (_walk). It sweeps low: a jump clears it.
	attack.call({"id": TAIL, "anim": "tail", "shape": "mire_behind", "damage": 24.0, "height": 1.4, "windup": 0.85,
		"recover": 0.8, "cooldown": 5.0, "knock": 15.0, "knock_up": 5.0, "hit_sound": "treant_swing",
		"warn_sound": "mire_hermit_warn_tail", "values": {"reach": TAIL_REACH}})
	attack.call({"id": TIMBER, "anim": "timber", "shape": "volley", "projectile": "mire_hermit_log",
		"salvos": [1, 2, 1], "duration": 0.8, "spread": 9.0, "muzzle": Vector3(2.2, 7.4, -1.5), "damage": 9.0,
		"windup": 1.2, "recover": 0.7, "cooldown": 7.0, "min_range": 9.0, "max_range": 70.0, "moves": 0.5,
		"knock": 9.0, "knock_up": 4.0, "shove": false, "warn_sound": "mire_hermit_warn_timber",
		"hit_sound": "boulder_impact"})
	attack.call({"id": BOG, "anim": "bog", "shape": "mire_bursts", "values": {"radius": 2.8}, "damage": 30.0,
		"windup": 1.4, "recover": 0.8, "cooldown": 10.0, "max_range": 40.0, "knock": 3.0, "knock_up": 12.0,
		"shove": false, "hit_sound": "treant_erupt", "warn_sound": "mire_hermit_warn_bog", "strike_view": Looks.mud})
	attack.call({"id": LURE, "anim": "lure", "shape": "mire_lure", "damage": 20.0, "damage_type": "magical",
		"windup": 1.6, "recover": 0.6, "cooldown": 12.0, "min_range": 9.0, "max_range": 40.0, "grows": false,
		"moves": 0.4, "air": true, "shove": false, "hit_sound": "fireball_impact",
		"warn_sound": "mire_hermit_warn_lure", "warn_view": _flare, "strike_view": Looks.blaze})
	attack.call({"id": DIVE, "anim": "dive", "shape": "mire_dark", "damage": 0.0, "windup": 1.8, "duration": DRIFT + 2.0,
		"recover": 5.0, "cooldown": 32.0, "max_range": 60.0, "grows": false, "air": true, "shove": false,
		"hit_sound": "mire_fisher_splash", "warn_sound": "mire_hermit_warn_dark", "warn_view": Looks.gutter,
		"strike_view": Looks.splash})
	# The two ways up again: the light got to somebody, or it was shot down.
	attack.call({"id": SURFACE, "anim": "surface", "shape": "circle", "radius": 6.0, "damage": 32.0, "windup": 1.3,
		"recover": 1.8, "knock": 10.0, "knock_up": 11.0, "reach_up": 14.0, "grows": false, "air": true,
		"hit_sound": "treant_erupt", "warn_sound": "mire_hermit_warn_rise", "warn_view": Looks.rising,
		"strike_view": Looks.breach})
	attack.call({"id": CHOKE, "anim": "choke", "shape": "mire_open", "damage": 0.0, "windup": 0.6, "duration": 2.4,
		"recover": 0.4, "shove": false, "hit_sound": "", "warn_sound": "mire_hermit_choke"})
	# A pool is nobody's once it lies, so its bite has the boss's 30% written into it.
	api.enemy_attack({"id": POOL, "shape": "mire_pool", "values": {"radius": 2.8}, "damage": 5.2, "windup": 0.4,
		"duration": POOL_TIME, "recover": 0.0, "reach_up": POOL_DEEP, "grows": false, "warn_sound": "",
		"hit_sound": "mire_fisher_splash"})


func _items() -> void:
	var item := func(d: Dictionary) -> void:
		d.merge({"rarity": "yellow", "hidden": true})
		api.item(d)
	item.call({"id": "mire_hermit_jaws", "enemy_attacks": [LUNGE, TIMBER]})
	item.call({"id": "mire_hermit_mud", "enemy_attacks": [BOG]})
	item.call({"id": "mire_hermit_lamp", "enemy_attacks": [LURE, DIVE]})
	# What it leaves behind: the light out of its window.
	# "power" by the ruler (docs/balance-units.md): 7.2 bursts a minute of 40 and a hold, 2, over 4 m.
	api.item({"id": DROP, "rarity": "yellow", "power": 11.3, "enemy_allowed": false, "chest_allowed": false,
		"values": {"chance": [12.0, 4.0, "%"], "damage": [40.0, 35.0, ""], "radius": [4.0, 0.0, "UNIT_METRES"]}})
	api.on("damage.after", _on_hit)


func _hermit() -> void:
	# What goes well after what: the drag into the jaws, the mud under slowed feet into the logs, the logs that push a
	# hero off into the light.
	var chains := {
		LURE: [LUNGE, BOG],
		BOG: [TIMBER, LUNGE],
		TIMBER: [LURE, BOG],
	}
	api.enemy({
		"id": ID,
		"faction": Fauna.FACTION,
		"health": 4000.0,
		"speed": 3.4,
		"behavior": _walk,
		"attack_range": 6.0,
		"radius": 2.8,
		"height": 10.0,
		"stats": {"size_pct": 50.0, "damage_pct": 30.0},
		"cost": 0.0,
		"weight": 0.0,
		"gold": 220.0,
		"control_resist": 80.0,
		"tide_proof": true,
		"color": Color(1.0, 0.72, 0.3),
		"model": "models/mire_hermit.glb",
		"bearings": [BROKEN, GUTTED],
		"tracks": "treant_track",
		"death_sound": "boss_death",
		"boss": {
			"planets": [PLANET],
			"phases": [
				{"below": 1.0, "items": {"mire_hermit_jaws": 1, "mire_hermit_mud": 1, "mire_hermit_lamp": 1}},
			],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind).
			"chains": chains,
			# How a thinking one weighs them. No "stance": it walks by its own behaviour, turning slowly.
			"nature": {
				"chains": chains,
				"against": {
					"navij": {BOG: 1.3, LURE: 0.8},
					"hex": {LURE: 1.3, DIVE: 1.2},
					"ruda": {TIMBER: 1.3, LURE: 1.3},
					"toll": {BOG: 1.3, LURE: 0.8},
				},
			},
			"arrival": "mire_hermit_arrival",
			"roar": "mire_hermit_roar",
			"line_key": "ENEMY_MIRE_HERMIT_LINE",
			"director_rate": 0.25,
			"drops": {DROP: 1},
			"finale": "evacuation",
		},
	})


## Its light on its own: it floats at whoever is nearest, up to their height, and can be shot down.
func _light() -> void:
	api.enemy({
		"id": LIGHT,
		"faction": Fauna.FACTION,
		"health": 100.0,
		"speed": 5.5,
		"damage": 0.0,
		"attack_range": 0.0,
		"radius": 0.8,
		"height": 1.4,
		"fly_height": 1.2,
		"cost": 0.0,
		"weight": 0.0,
		"gold": 0.0,
		"control_resist": 100.0,
		"tide_proof": true,
		"color": Looks.LIGHT,
		"behavior": _drift,
		# Never taught a mind: nothing that cannot be pushed is (control_resist), so it keeps its drift.
		"warband": true,
		"tactics": "none",
		"appear": {"time": 0.0},
		"view": Looks.lamp,
		"view_range": 200.0,
		"death": "none",
		"death_sound": "mire_hermit_light_gone",
		"remains": "",
	})


# ---------------------------------------------------------------- how it behaves


## Comes at its target, turning no faster than TURN, and sweeps its tail at whoever stands behind it. Its other blows
## are those its items give it.
func _walk(turn: EnemyTurn) -> bool:
	var c: Dictionary = turn.world.enemy_attacks.carriers.get(turn.enemy, {})
	if not c.is_empty() and not turn.memory.has("hermit_waits"):
		# Nobody is to meet the dark before they have seen the light.
		turn.memory.hermit_waits = true
		c.cooldowns[DIVE] = maxf(float(c.cooldowns.get(DIVE, 0.0)), FIRST_DIVE)
		turn.world.enemies.cool_down(turn.enemy, DIVE, FIRST_DIVE)
	_watch(turn)
	var want := turn.way() if turn.distance > turn.world.enemies.attack_range_of(turn.enemy) else turn.to_target()
	var have := PlayerMotor.aim_dir(turn.yaw, 0.0)
	var angle := have.signed_angle_to(want, Vector3.UP) if want != Vector3.ZERO else 0.0
	var most := TURN * turn.delta * turn.pace
	var look := have.rotated(Vector3.UP, clampf(angle, -most, most))
	turn.facing = look
	if _is_behind(turn.world, turn.enemy) and turn.cast(TAIL):
		return true
	if turn.distance > turn.world.enemies.attack_range_of(turn.enemy):
		turn.direction = look
	return true


## How the one it goes for has been moving: its jaws and its mud are aimed ahead of them.
func _watch(turn: EnemyTurn) -> void:
	var memory := turn.memory
	var at := turn.target_position
	var going: Vector3 = memory.get("hermit_going", Vector3.ZERO)
	if int(memory.get("hermit_prey", 0)) != turn.target:
		going = Vector3.ZERO
	elif turn.delta > 0.0:
		var step: Vector3 = (at - (memory.hermit_at as Vector3)) / turn.delta
		step.y = 0.0
		# Put somewhere else at once, they did not run there.
		going = Vector3.ZERO if step.length() > LEAPT else going.lerp(step, minf(turn.delta * 5.0, 1.0))
	memory.hermit_prey = turn.target
	memory.hermit_at = at
	memory.hermit_going = going


## Whether a player stands behind it within the tail's reach.
func _is_behind(world: World, slot: int) -> bool:
	var e := world.enemies
	var ahead := PlayerMotor.aim_dir(e.yaw[slot], 0.0)
	var reach := TAIL_REACH * e.scale_of(slot)
	return e.sides.aimed(slot, world.alive_player_targets()).any(func(target: Array) -> bool:
		var d: Vector3 = (target[1] as Vector3) - e.pos[slot]
		var flat := Vector2(d.x, d.z)
		return flat.length() <= reach and absf(d.y) < 3.0 \
			and rad_to_deg(absf(Vector2(ahead.x, ahead.z).angle_to(flat))) > BEHIND)


## Hook "boss.choose": what each blow is worth against the one it is meant for. A hidden one is not drawn in by a light
## they cannot see, but the light can go round to them; one at its legs gets the mud, one who circles it too, one who
## has just used something gets the jaws.
func _choose(ctx: Dictionary) -> void:
	if ctx.def_id != ID:
		return
	var world: World = ctx.world
	var slot: int = ctx.enemy
	for id: String in ctx.scores:
		var p: Player = world.players.get(int(ctx.targets.get(id, 0)))
		if p == null:
			continue
		var to: Vector3 = p.position - world.enemies.pos[slot]
		var flat := Vector2(to.x, to.z).length()
		var across := absf(p.velocity.x * to.z - p.velocity.z * to.x) / maxf(flat, 1.0)
		var worth := 1.0
		match id:
			LURE:
				if flat < 10.0 or not _sees(world, _lamp_at(world, slot), p):
					worth = 0.0
				elif flat > 20.0:
					worth = 1.4
			DIVE:
				if not _sees(world, _lamp_at(world, slot), p):
					worth = 1.8
			BOG:
				if flat < 9.0 or across > 4.0:
					worth = 1.5
			LUNGE:
				if _spent(p):
					worth = 1.4
			TIMBER:
				if flat > 22.0:
					worth = 1.2
		ctx.scores[id] = float(ctx.scores[id]) * worth


## Whether one of their abilities is away for a while: the dash that would have got them out of the lane, perhaps.
static func _spent(p: Player) -> bool:
	return p.ability_state.values().any(func(state: Array) -> bool: return int(state[0]) == 0 and float(state[1]) > 1.0)


## How its house looks at this health: 1 whole, 2 broken open, 3 gutted. The clients read the same from EnemyDef.bearings.
static func _look_at(world: World, slot: int) -> int:
	var share := world.enemies.hp[slot] / maxf(world.enemies.max_hp[slot], 1.0)
	return 3 if share < GUTTED else (2 if share < BROKEN else 1)


static func _is_hermit(world: World, slot: int) -> bool:
	var e := world.enemies
	return slot >= 0 and e.alive[slot] == 1 and e.defs[e.etype[slot]].id == ID


## The clients play the clip the telegraph's attack names: the twin of the attack made for the house as it is now.
func _dress(ctx: Dictionary) -> void:
	var looks: Array = LOOKS.get(ctx.attack, [])
	if looks.is_empty() or not _is_hermit(ctx.world, ctx.enemy):
		return
	var look := _look_at(ctx.world, ctx.enemy)
	if look in looks:
		ctx.telegraph.attack = "%s_%d" % [ctx.attack, look]


## Under the bog nothing reaches it; up and choking, everything reaches further.
func _on_blow(ctx: Dictionary) -> void:
	if ctx.target.get("kind", "") != "enemy":
		return
	var world: World = ctx.world
	var slot: int = ctx.target.id
	if _is_under(world, slot):
		ctx.cancel = true
		return
	var open: Array = _open.get(slot, [])
	if not open.is_empty() and open[0] == world.enemies.gen[slot] and world.run_time < open[1]:
		ctx.amount *= 1.0 + CHOKE_TAKES


## Whether the enemy in `slot` is under the bog now.
func _is_under(world: World, slot: int) -> bool:
	var d: Dictionary = _dives.get(slot, {})
	# Told apart by when it was last kept down: an attack that was called off leaves nothing behind it.
	return not d.is_empty() and d.gen == world.enemies.gen[slot] and world.run_time - float(d.seen) < 0.5


## Its house comes apart as it is worn down: pieces fly, and it bellows. Nothing of the fight changes with it.
func _on_damage(ctx: Dictionary) -> void:
	if ctx.target.get("kind", "") != "enemy":
		return
	var world: World = ctx.world
	var slot: int = ctx.target.id
	if not _is_hermit(world, slot):
		return
	var e := world.enemies
	var torn: Array = _torn.get(slot, [])
	if torn.is_empty() or torn[0] != e.gen[slot]:
		torn = [e.gen[slot], 1]
		_torn[slot] = torn
	var look := _look_at(world, slot)
	if look <= int(torn[1]) or e.hp[slot] <= 0.0:
		return
	torn[1] = look
	world.push_event(["vfx", "mire_hermit_splinters", e.pos[slot] + Vector3.UP * 7.0 * e.scale_of(slot),
		{"size": e.scale_of(slot)}])
	world.push_event(["bosssfx", "mire_hermit_roar", e.pos[slot]])


## When it falls, its light goes out and its pools drain.
func _on_death(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var slot: int = ctx.enemy
	var d: Dictionary = _dives.get(slot, {})
	if not d.is_empty() and d.gen == world.enemies.gen[slot]:
		_snuff(world, d)
		_dives.erase(slot)
	for pool: Array in _pools.duplicate():
		if pool[1] == slot and pool[2] == world.enemies.gen[slot]:
			world.enemy_attacks.end_casts_of(-1, pool[0])
			_pools.erase(pool)


# ---------------------------------------------------------------- shapes


## A flat circle of `values.radius`.
static func _disc(telegraph: Dictionary) -> PackedVector2Array:
	var radius := float(telegraph.values.get("radius", telegraph.radius))
	var out := PackedVector2Array()
	for i in 32:
		out.append(Vector2.from_angle(TAU * i / 32.0) * radius)
	return out


## No ground at all: what such a blow does it does by itself.
static func _nowhere(_telegraph: Dictionary) -> Array:
	return []


## The strip its jaws go down. `values` are already as large as it is (_aim_lane).
static func _lane(telegraph: Dictionary) -> PackedVector2Array:
	var half := float(telegraph.values.width) * 0.5
	var near := LANE_FROM * float(telegraph.size)
	var far := float(telegraph.values.length)
	return PackedVector2Array([Vector2(-half, near), Vector2(half, near), Vector2(half, far), Vector2(-half, far)])


## The living heroes as [[peer, feet], ...], where they will be as the blow lands. The game's own boss mind says so as
## it casts (aims_at). The smart one (warband) does not, and leads only the game's own shapes: then it is read off how
## the one it goes for has been running.
static func _led(world: World, t: Dictionary) -> Array:
	var aimed := world.enemy_attacks.aims_at()
	var slot := int(t.enemy)
	if slot < 0 or aimed != world.alive_player_targets():
		return aimed
	var memory: Dictionary = world.enemies.memories[slot]
	var way := ((memory.get("hermit_going", Vector3.ZERO) as Vector3) * float(t.windup) * LEAD).limit_length(LEAD_MOST)
	return aimed.map(func(target: Array) -> Array:
		if target[0] != memory.get("hermit_prey", 0):
			return target
		return [target[0], world.level.clamp_inside(target[1] + way)])


static func _aim_lane(world: World, t: Dictionary) -> void:
	var size := float(t.size)
	var from: Vector3 = t.points[0]
	var near := INF
	var led := _led(world, t)
	var prey := int(world.enemies.memories[int(t.enemy)].get("hermit_prey", 0)) if int(t.enemy) >= 0 else 0
	for target: Array in led:
		var feet: Vector3 = target[1]
		if target[0] == prey and led != world.enemy_attacks.aims_at():
			t.yaw = atan2(from.x - feet.x, from.z - feet.z)
		near = minf(near, Vector2(feet.x - from.x, feet.z - from.z).length())
	t.values.length = float(t.values.length) * size
	t.values.width = float(t.values.width) * size
	t.values.travel = clampf(near - CLOSE * size, 0.0, TRAVEL * size) if near < INF else TRAVEL * size


## Carries its body down the lane after the blow, along the ground.
func _lunge(world: World, telegraph: Dictionary, slot: int, dt: float) -> bool:
	var e := world.enemies
	if slot < 0 or e.fx_stun[slot] == 1:
		return false
	var gone := float(telegraph.get("gone", 0.0))
	var step := minf(LUNGE_SPEED * dt, float(telegraph.values.travel) - gone)
	if step <= 0.0:
		return false
	var at := e.pos[slot]
	var next := world.level.clamp_inside(at + PlayerMotor.aim_dir(float(telegraph.yaw), 0.0) * step)
	next.y = world.level.ground_along(at, next.x, next.z)
	if absf(next.y - at.y) > 1.5:
		return false
	e.pos[slot] = next
	telegraph.gone = gone + step
	return true


## Behind the way it faces, wider than half a circle's share: from 80 degrees off its front round to the other side.
static func _behind_outline(telegraph: Dictionary) -> PackedVector2Array:
	var reach := float(telegraph.values.reach)
	var out := PackedVector2Array([Vector2.ZERO])
	for i in 21:
		var a := deg_to_rad(80.0 + 10.0 * i)
		out.append(Vector2(sin(a), cos(a)) * reach)
	return out


## It does not turn to strike: what is behind it stays behind it.
static func _aim_behind(world: World, t: Dictionary) -> void:
	if int(t.enemy) >= 0:
		t.yaw = world.enemies.yaw[t.enemy]
	t.values.reach = float(t.values.reach) * float(t.size)


## Under every player, and a few more round it.
static func _aim_bursts(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var points: Array = []
	var targets := _led(world, t)
	for target: Array in targets:
		points.append(_ground(world, target[1]))
	for i in 3 + targets.size() / 2:
		var out := Vector3.FORWARD.rotated(Vector3.UP, world.rng.randf() * TAU) \
			* world.rng.randf_range(5.0 * float(t.size), 15.0)
		points.append(_ground(world, world.level.clamp_inside(from + out)))
	t.points = points


static func _ground(world: World, p: Vector3) -> Vector3:
	return Vector3(p.x, world.level.height_at(p.x, p.z), p.z)


## The burst mud does not drain at once: a pool is left where each came up.
func _spill(world: World, t: Dictionary, slot: int) -> void:
	var def: EnemyAttackDef = Content.enemy_attacks.get(POOL)
	for at: Vector3 in t.points:
		while _pools.size() >= POOL_MOST:
			world.enemy_attacks.end_casts_of(-1, _pools.pop_front()[0])
		if world.enemy_attacks.cast(def, -1, at):
			_pools.append([world.enemy_attacks.casts.back().telegraph.id, slot,
				world.enemies.gen[slot] if slot >= 0 else 0])


## Whoever has their feet in a pool wades, and now and then it pulls at them: one bite a second however many overlap.
## A jump clears it.
func _wallow(world: World, telegraph: Dictionary, _slot: int, _dt: float) -> bool:
	var at: Vector3 = telegraph.points[0]
	var def: EnemyAttackDef = Content.enemy_attacks.get(POOL)
	var reach := float(telegraph.values.radius) + EnemyAttacks.PLAYER_RADIUS
	for target: Array in world.alive_player_targets():
		var feet: Vector3 = target[1]
		if Vector2(feet.x - at.x, feet.z - at.z).length() > reach \
				or feet.y - world.level.height_at(feet.x, feet.z) > POOL_DEEP:
			continue
		var peer: int = target[0]
		var body := {"kind": "player", "id": peer}
		Effects.apply(world, {"kind": "none", "id": 0}, body, "mire_mud")
		if world.run_time - float(_bitten.get(peer, -INF)) >= POOL_EVERY:
			_bitten[peer] = world.run_time
			Combat.deal(world, {"kind": "none", "id": 0}, body, def.damage, def.damage_type, 1.0, {"enemy_attack": POOL})
	return true


## Where its light is now: in the window, or before its face once the house is gutted.
func _lamp_at(world: World, slot: int) -> Vector3:
	var e := world.enemies
	var local := LAMP if _look_at(world, slot) == 3 else WINDOW
	return e.pos[slot] + Basis(Vector3.UP, e.yaw[slot]) * local * e.scale_of(slot)


func _aim_lure(world: World, t: Dictionary) -> void:
	var slot := int(t.enemy)
	if slot >= 0:
		t.values.from = _lamp_at(world, slot)
		t.values.gutted = _look_at(world, slot) == 3


## Whether the light is in their view: not behind their back.
static func looks_at(yaw: float, feet: Vector3, source: Vector3) -> bool:
	var to := Vector2(source.x - feet.x, source.z - feet.z)
	if to.length() < 1.0:
		return true
	var ahead := PlayerMotor.aim_dir(yaw, 0.0)
	return absf(Vector2(ahead.x, ahead.z).angle_to(to)) <= deg_to_rad(GAZE)


## Whether nothing of the level stands between them and the light.
static func _sees(world: World, source: Vector3, p: Player) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(p.position + Vector3(0.0, 1.5, 0.0), source, 1)
	return world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Clients: the window swells with light, with a thread to it for as long as the local player would be drawn in.
func _flare(world: World, data: Dictionary, node: Node3D) -> void:
	var slot := int(data.enemy)
	var seen_at: Vector3 = data.values.get("from", data.points[0])
	var local := LAMP if data.values.get("gutted", false) else WINDOW
	Looks.flare(node, float(data.windup), func() -> Array:
		# A client has only the boss as it is drawn: it walks on while the window swells.
		var source := seen_at
		var drawn: Dictionary = world.enemy_view.drawn(slot) if world.enemy_view else {}
		if not drawn.is_empty():
			source = (drawn.position as Vector3) + Basis(Vector3.UP, drawn.yaw) * local * float(drawn.size)
		var p: Player = world.local_player
		var caught := p != null and p.position.distance_to(source) <= SEES \
			and looks_at(p.yaw, p.position, source) and _sees(world, source, p)
		return [source, p.position + Vector3.UP if caught else null])


## The window blazes: whoever is looking at it, with nothing in between, is drawn off their feet towards it.
func _draw_in(world: World, telegraph: Dictionary, slot: int) -> void:
	if slot < 0:
		return
	var def: EnemyAttackDef = Content.enemy_attacks.get(LURE)
	var source := _lamp_at(world, slot)
	for target: Array in world.alive_player_targets():
		var p: Player = world.players.get(target[0])
		if p == null or p.position.distance_to(source) > SEES or not looks_at(p.yaw, p.position, source) \
				or not _sees(world, source, p):
			continue
		var to: Vector3 = world.enemies.pos[slot] - p.position
		var flat := Vector3(to.x, 0.0, to.z)
		var pull := flat.normalized() * minf(DRAG, flat.length() * 1.5) + Vector3(0.0, DRAG_UP, 0.0)
		var hit := Combat.deal(world, {"kind": "enemy", "id": slot}, {"kind": "player", "id": p.peer_id}, def.damage,
			def.damage_type, 1.0, {"enemy_attack": LURE, "knock": pull})
		if not hit.is_empty() and not hit.cancel and not hit.evaded and not hit.killed:
			p.knock(hit.tags.get("knock", Vector3.ZERO))


# ---------------------------------------------------------------- under the bog


## The light stays up over the bog when the body goes under.
func _go_under(world: World, _telegraph: Dictionary, slot: int) -> void:
	if slot < 0:
		return
	var e := world.enemies
	var from := _lamp_at(world, slot)
	var light := e.spawn(LIGHT, e.pos[slot])
	if light < 0:
		return
	e.pos[light] = from
	e.max_hp[light] = maxf(e.max_hp[slot] * LIGHT_SHARE, 1.0)
	e.hp[light] = e.max_hp[light]
	_dives[slot] = {"gen": e.gen[slot], "light": light, "light_gen": e.gen[light], "time": 0.0, "at": e.pos[slot],
		"seen": world.run_time}
	_keep_down(world, slot, e.pos[slot])


## The body is held under `over`, where no blow reaches it and it is in nobody's way; `deep` is the share of DEPTH.
func _keep_down(world: World, slot: int, over: Vector3, deep: float = 1.0) -> void:
	var e := world.enemies
	var at := _ground(world, world.level.clamp_inside(over)) - Vector3(0.0, DEPTH * deep, 0.0)
	e.pos[slot] = at
	e.vel[slot] = Vector3.ZERO
	e.hold_time[slot] = 0.5
	e.hold_at[slot] = at
	e.hold_pull[slot] = 0.0


## Only the light is seen. Shot down, or come to somebody, or drifted long enough: up it comes.
func _dive(world: World, _telegraph: Dictionary, slot: int, dt: float) -> bool:
	var e := world.enemies
	var d: Dictionary = _dives.get(slot, {})
	if slot < 0 or d.is_empty() or d.gen != e.gen[slot]:
		return false
	d.seen = world.run_time
	if d.has("up"):
		return _surfacing(world, slot, d, dt)
	d.time = float(d.time) + dt
	var lit: bool = e.alive[d.light] == 1 and e.gen[d.light] == d.light_gen
	if lit:
		d.at = e.pos[d.light]
	var arrived: bool = lit and d.time > 1.0 and _somebody_near(world, d.at)
	if lit and not arrived and d.time < DRIFT:
		_keep_down(world, slot, d.at)
		return true
	_snuff(world, d)
	d.up = 0.0
	d.lit = lit
	return true


func _somebody_near(world: World, at: Vector3) -> bool:
	return world.alive_player_targets().any(func(target: Array) -> bool:
		var feet: Vector3 = target[1]
		return Vector2(feet.x - at.x, feet.z - at.z).length() <= ARRIVE and absf(feet.y + 1.0 - at.y) <= 3.0)


func _snuff(world: World, d: Dictionary) -> void:
	var e := world.enemies
	if e.alive[d.light] == 1 and e.gen[d.light] == d.light_gen:
		e.kill(d.light)


## Up under where the light was, slowing as it gets there: then with its jaws open if the light got to somebody,
## choking if it was shot down.
func _surfacing(world: World, slot: int, d: Dictionary, dt: float) -> bool:
	d.up = minf(float(d.up) + dt / RISE, 1.0)
	_keep_down(world, slot, d.at, pow(1.0 - float(d.up), 3.0))
	if float(d.up) < 1.0:
		return true
	_dives.erase(slot)
	_rise(world, slot, d.lit)
	return false


func _rise(world: World, slot: int, lit: bool) -> void:
	var e := world.enemies
	var ground := e.pos[slot]
	e.hold_time[slot] = 0.0
	var targets := world.alive_player_targets()
	if not targets.is_empty():
		var near: Vector3 = targets[0][1]
		for target: Array in targets:
			if ground.distance_squared_to(target[1]) < ground.distance_squared_to(near):
				near = target[1]
		var to := near - ground
		if Vector2(to.x, to.z).length_squared() > 0.01:
			e.yaw[slot] = atan2(-to.x, -to.z)
	var def: EnemyAttackDef = Content.enemy_attacks.get(SURFACE if lit else CHOKE)
	if not lit:
		_open[slot] = [e.gen[slot], world.run_time + def.windup + def.duration]
	world.enemy_attacks.cast(def, slot, ground)


func _choking(_world: World, _telegraph: Dictionary, _slot: int, _dt: float) -> bool:
	return true


## The light goes after whoever is nearest. One whose owner is gone goes out.
func _drift(turn: EnemyTurn) -> bool:
	var mine := _dives.values().any(func(d: Dictionary) -> bool:
		return d.light == turn.enemy and d.light_gen == turn.world.enemies.gen[turn.enemy] \
			and turn.world.run_time - float(d.seen) < 1.0)
	if not mine:
		turn.world.enemies.kill(turn.enemy)
		return true
	turn.direction = turn.to_target()
	turn.facing = turn.direction
	return true


# ---------------------------------------------------------------- what it leaves


## What it leaves behind (yellow): a blow may burst into a light that hurts its target and those round it.
func _on_hit(ctx: Dictionary) -> void:
	if ctx.proc <= 0.0 or ctx.target.get("kind", "") != "enemy":
		return
	var world: World = ctx.world
	var stacks := world.ref_stacks(ctx.attacker, DROP)
	if stacks <= 0:
		return
	var def: ItemDef = Content.items[DROP]
	if world.rng.randf() >= def.value("chance", stacks) / 100.0 * float(ctx.proc):
		return
	var e := world.enemies
	var target: int = ctx.target.id
	var radius := def.value("radius", stacks)
	world.push_event(["vfx", "burst", e.center_of(target), {"color": Color(1.0, 0.72, 0.3), "size": radius * 0.6}])
	var round_it := e.nearest(e.pos[target], radius, 12, [target])
	round_it.append(target)
	for i: int in round_it:
		Combat.deal(world, ctx.attacker, {"kind": "enemy", "id": i}, def.value("damage", stacks), "magical", 0.0,
			{"source": DROP})
