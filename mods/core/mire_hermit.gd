extends RefCounted
## The Warm Mire's boss, the Hermit of the Mire (Топный отшельник): a great stooped fish of the bog with its house on
## its back and a warm light in the window. The light is what leads people off the paths.
##
## Three phases by health, and the house pays for each. Whole: it lunges down a lane with its jaws, sweeps its tail at
## whoever gets behind it (it turns slowly) and wrenches logs out of its own walls to throw, which also reaches those
## in the air. Broken open: it drives its hands into the bog and the mud bursts up under everybody. Gutted: the light
## leaves the house and hangs before its face, and it sends lights of its own wandering out to burst where players are.
##
## The model is tools/blender/mire_hermit.py, its clips mire_hermit_anim.py. A telegraphed attack names a clip as it
## is, so each attack has a twin for every look of the house (_dress picks it); standing and walking the game picks by
## EnemyDef.bearings. Health and blows are counted in
## docs/rebalance/bosses.md.

const Looks := preload("mire_hermit_fx.gd")

const ID := "mire_hermit"
const PLANET := "warm_mire"
## The yellow item every living player gets when it falls.
const DROP := "mire_hermit_window"
## Health (share) under which the house is broken open, and under which it is gutted.
const BROKEN := 0.66
const GUTTED := 0.33
## The attacks that have a twin for a worn look, and the looks of each beyond its own (mire_hermit_anim.py).
const LOOKS := {"mire_hermit_lunge": [2, 3], "mire_hermit_tail": [2, 3], "mire_hermit_timber": [2, 3],
	"mire_hermit_bog": [3]}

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
## Its light once out of the house, metres from its feet.
const LAMP := Vector3(0.0, 7.0, -5.3)

var api: ModApi
## slot -> [enemy's generation, the look its house has been torn to: 1 whole, 2 broken open, 3 gutted]
var _torn: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	_shapes()
	_attacks()
	_items()
	_hermit()
	api.on("enemy.telegraph", _dress)
	api.on("damage.after", _on_damage)


## The game's own recordings, under names of their own for their own captions.
func _sounds() -> void:
	var own := func(id: String, of: String, count: int, volume_db: float, caption: String) -> void:
		var files: Array = []
		for i in count:
			files.append("sounds/%s_%02d.wav" % [of, i + 1])
		api.sound({"id": id, "subtitle": caption, "files": files, "volume_db": volume_db, "pitch_random": 0.03,
			"max_voices": 2, "min_interval": 0.1, "priority": 1, "max_distance": 110.0})
	own.call("mire_hermit_call", "boss/boss_call", 2, 0.5, "CAPTION_MIRE_HERMIT_CALL")
	own.call("mire_hermit_roar", "boss/treant_roar_wounded", 2, 0.0, "CAPTION_MIRE_HERMIT_ROAR")
	own.call("mire_hermit_warn_jaws", "boss/boss_warning", 3, -1.0, "CAPTION_MIRE_HERMIT_JAWS")
	own.call("mire_hermit_warn_tail", "boss/treant_warn_vines", 2, -2.0, "CAPTION_MIRE_HERMIT_TAIL")
	own.call("mire_hermit_warn_timber", "boss/treant_creak", 3, 1.0, "CAPTION_MIRE_HERMIT_TIMBER")
	own.call("mire_hermit_warn_bog", "boss/treant_rumble", 2, -1.0, "CAPTION_MIRE_HERMIT_BOG")
	own.call("mire_hermit_warn_lights", "keeper/keeper_warn_lamp", 1, -3.0, "CAPTION_MIRE_HERMIT_LIGHTS")


func _shapes() -> void:
	api.attack_shape({"id": "mire_lane", "outline": _lane, "aim": _aim_lane, "hold": _lunge})
	api.attack_shape({"id": "mire_behind", "outline": _behind_outline, "aim": _aim_behind})
	api.attack_shape({"id": "mire_bursts", "outline": _disc, "aim": _aim_bursts})
	api.attack_shape({"id": "mire_wisps", "outline": _disc, "aim": _aim_wisps})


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
	attack.call({"id": "mire_hermit_lunge", "anim": "lunge", "shape": "mire_lane", "damage": 25.0, "windup": 1.0,
		"recover": 0.9, "duration": 0.6, "cooldown": 6.0, "min_range": 3.0, "max_range": 12.0, "knock": 12.0,
		"knock_up": 5.0, "hit_sound": "treant_swing", "values": {"length": LANE_LENGTH, "width": LANE_WIDTH}})
	# Only when somebody is behind it (_walk).
	attack.call({"id": "mire_hermit_tail", "anim": "tail", "shape": "mire_behind", "damage": 24.0, "windup": 0.85,
		"recover": 0.8, "cooldown": 5.0, "knock": 15.0, "knock_up": 5.0, "hit_sound": "treant_swing",
		"warn_sound": "mire_hermit_warn_tail", "values": {"reach": TAIL_REACH}})
	attack.call({"id": "mire_hermit_timber", "anim": "timber", "shape": "volley", "projectile": "mire_hermit_log",
		"salvos": [1, 2, 1], "duration": 0.8, "spread": 9.0, "muzzle": Vector3(2.2, 7.4, -1.5), "damage": 8.0,
		"windup": 1.2, "recover": 0.9, "cooldown": 7.0, "min_range": 9.0, "max_range": 70.0, "knock": 9.0,
		"knock_up": 4.0, "shove": false, "warn_sound": "mire_hermit_warn_timber", "hit_sound": "boulder_impact"})
	attack.call({"id": "mire_hermit_bog", "anim": "bog@2", "shape": "mire_bursts", "values": {"radius": 2.8},
		"damage": 26.0, "windup": 1.4, "recover": 1.0, "cooldown": 8.0, "max_range": 40.0, "knock": 3.0,
		"knock_up": 12.0, "shove": false, "hit_sound": "treant_erupt", "warn_sound": "mire_hermit_warn_bog",
		"strike_view": Looks.mud})
	attack.call({"id": "mire_hermit_lights", "anim": "lights@3", "shape": "mire_wisps", "values": {"radius": 2.8},
		"damage": 28.0, "damage_type": "magical", "windup": 2.0, "recover": 1.0, "cooldown": 9.0, "max_range": 70.0,
		"knock": 8.0, "knock_up": 5.0, "shove": false, "hit_sound": "fireball_impact",
		"warn_sound": "mire_hermit_warn_lights", "warn_view": Looks.wisps, "strike_view": Looks.flashes})
	# The moments the house comes apart: it throws itself about, and whoever stands near is thrown off.
	for look: int in [2, 3]:
		attack.call({"id": "mire_hermit_break%d" % look, "anim": "break%d" % look, "shape": "circle", "radius": 6.0,
			"damage": 10.0, "windup": 1.6, "recover": 0.8, "cooldown": 999.0, "knock": 16.0, "knock_up": 7.0,
			"hit_sound": "boss_slam", "warn_sound": "mire_hermit_roar", "strike_view": Looks.splinters})


func _items() -> void:
	var item := func(d: Dictionary) -> void:
		d.merge({"rarity": "yellow", "hidden": true})
		api.item(d)
	item.call({"id": "mire_hermit_jaws", "enemy_attacks": ["mire_hermit_lunge", "mire_hermit_timber"]})
	item.call({"id": "mire_hermit_mud", "enemy_attacks": ["mire_hermit_bog"]})
	item.call({"id": "mire_hermit_lamp", "enemy_attacks": ["mire_hermit_lights"],
		"stats": {"attack_speed_pct": 20.0, "move_speed_pct": 15.0}})
	# What it leaves behind: the light out of its window.
	# "power" by the ruler (docs/balance-units.md): 7.2 bursts a minute of 40 and a hold, 2, over 4 m.
	api.item({"id": DROP, "rarity": "yellow", "power": 11.3, "enemy_allowed": false, "chest_allowed": false,
		"values": {"chance": [12.0, 4.0, "%"], "damage": [40.0, 35.0, ""], "radius": [4.0, 0.0, "UNIT_METRES"]}})
	api.on("damage.after", _on_hit)


func _hermit() -> void:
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
				{"below": 1.0, "items": {"mire_hermit_jaws": 1}, "name_key": "PHASE_MIRE_HERMIT_WHOLE"},
				{"below": BROKEN, "items": {"mire_hermit_mud": 1}, "name_key": "PHASE_MIRE_HERMIT_BROKEN"},
				{"below": GUTTED, "items": {"mire_hermit_lamp": 1}, "name_key": "PHASE_MIRE_HERMIT_LIGHT"},
			],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind).
			"chains": {
				"mire_hermit_timber": ["mire_hermit_lunge", "mire_hermit_bog"],
				"mire_hermit_bog": ["mire_hermit_lunge", "mire_hermit_lights"],
				"mire_hermit_lights": ["mire_hermit_bog", "mire_hermit_timber"],
			},
			"arrival": "mire_hermit_arrival",
			"roar": "mire_hermit_roar",
			"line_key": "ENEMY_MIRE_HERMIT_LINE",
			"director_rate": 0.25,
			"drops": {DROP: 1},
			"finale": "evacuation",
		},
	})


# ---------------------------------------------------------------- how it behaves


## Comes at its target, turning no faster than TURN, and sweeps its tail at whoever stands behind it. Its other blows
## are those its items give it.
func _walk(turn: EnemyTurn) -> bool:
	var want := turn.way() if turn.distance > turn.world.enemies.attack_range_of(turn.enemy) else turn.to_target()
	var have := PlayerMotor.aim_dir(turn.yaw, 0.0)
	var angle := have.signed_angle_to(want, Vector3.UP) if want != Vector3.ZERO else 0.0
	var most := TURN * turn.delta * turn.pace
	var look := have.rotated(Vector3.UP, clampf(angle, -most, most))
	turn.facing = look
	if _is_behind(turn.world, turn.enemy) and turn.cast("mire_hermit_tail"):
		return true
	if turn.distance > turn.world.enemies.attack_range_of(turn.enemy):
		turn.direction = look
	return true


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


## Passing into a new phase it breaks off whatever it was at and tears its house apart.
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
	var def: EnemyAttackDef = Content.enemy_attacks.get("mire_hermit_break%d" % look)
	if def:
		world.enemy_attacks.end_casts_of(slot)
		world.enemy_attacks.cast(def, slot, e.pos[slot])


# ---------------------------------------------------------------- shapes


## A flat circle of `values.radius`.
static func _disc(telegraph: Dictionary) -> PackedVector2Array:
	var radius := float(telegraph.values.get("radius", telegraph.radius))
	var out := PackedVector2Array()
	for i in 32:
		out.append(Vector2.from_angle(TAU * i / 32.0) * radius)
	return out


## The strip its jaws go down. `values` are already as large as it is (_aim_lane).
static func _lane(telegraph: Dictionary) -> PackedVector2Array:
	var half := float(telegraph.values.width) * 0.5
	var near := LANE_FROM * float(telegraph.size)
	var far := float(telegraph.values.length)
	return PackedVector2Array([Vector2(-half, near), Vector2(half, near), Vector2(half, far), Vector2(-half, far)])


static func _aim_lane(world: World, t: Dictionary) -> void:
	var size := float(t.size)
	var from: Vector3 = t.points[0]
	var near := INF
	for target: Array in world.enemy_attacks.aims_at():
		var feet: Vector3 = target[1]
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
	var targets := world.enemy_attacks.aims_at()
	for target: Array in targets:
		points.append(_ground(world, target[1]))
	for i in 3 + targets.size() / 2:
		var out := Vector3.FORWARD.rotated(Vector3.UP, world.rng.randf() * TAU) \
			* world.rng.randf_range(5.0 * float(t.size), 15.0)
		points.append(_ground(world, world.level.clamp_inside(from + out)))
	t.points = points


## Where every player is, up in the air too, and beside some of them, so that a step aside has to be chosen.
static func _aim_wisps(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var points: Array = []
	var targets := world.enemy_attacks.aims_at()
	for target: Array in targets:
		points.append(target[1])
	for i in clampi(6 - points.size(), 2, 4):
		if targets.is_empty():
			break
		var near: Vector3 = targets[i % targets.size()][1]
		var out := Vector3.FORWARD.rotated(Vector3.UP, world.rng.randf() * TAU) * world.rng.randf_range(4.0, 7.0)
		points.append(_ground(world, world.level.clamp_inside(near + out)))
	t.points = points
	t.values.from = from + Basis(Vector3.UP, float(t.yaw)) * LAMP * float(t.size)


static func _ground(world: World, p: Vector3) -> Vector3:
	return Vector3(p.x, world.level.height_at(p.x, p.z), p.z)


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
