extends ModBase
## Example mod: a run of its own. The Salt Flats are a planet built of the mod's pieces. The party gathers salt off
## what it kills, trades some of it, and pays the rest at an altar to call the Salt Idol; breaking it wins the run.

const MODE := "example_saltflat"
const PLANET := "example_saltflat"
const SALT := "example_saltflat_salt"
const IDOL := "example_saltflat_idol"
const ALTAR := "example_saltflat_altar"
const TRADER := "example_saltflat_trader"
const STORM := "example_saltflat_storm"
const OBJECTIVE := "example_saltflat"
const MUSIC := "example_saltflat"
## Salt a kill pays its killer; anything not named pays 1.
const PAYS := {"golem": 5.0, "wisp": 2.0}
const IDOL_PAYS := 20.0

## Server: the altar of this run (an object's id), 0 for none.
var _altar := 0
var _left_to_end := 0.0
## What every client is told: 0 gathering, 1 the idol stands, 2 it has shed its crust, 3 broken.
var _fight: SyncedState


func _mod_init() -> void:
	_fight = api.synced("fight", {"stage": 0})
	api.currency({"id": SALT, "color": Color(0.96, 0.82, 0.84), "keep": true})
	_land()
	_sky()
	_songs()
	_idol()
	_stalls()
	api.mode({"id": MODE, "tab": "trial", "order": 60, "planet": PLANET, "journey": false, "boss": false,
		"run_modifiers": false, "hooks": {
			"run.started": _on_run_started,
			"run.tick": _on_tick,
			"enemy.killed": _on_killed,
			"object.pay": _share_the_price,
			"boss.phase": _on_phase,
			"boss.killed": _on_broken,
		}})
	api.on("music.update", _on_music)


# --- The planet, its weather and its music ----------------------------------------

func _land() -> void:
	# level/blocks.json and its models: tools/blender/example_mods.py writes them.
	api.planet({"id": PLANET, "blocks": "level", "common_pieces": false, "journey_order": -1,
		"rules": {"river": false},
		"weather": {"clear": 3.0, STORM: 1.0},
		"fauna": {"spider": 1.0, "wisp": 0.35, "golem": 0.12},
		"atmosphere": {
			"meadow_green": Color(0.5, 0.47, 0.45), "meadow_moss": Color(0.56, 0.52, 0.5),
			"meadow_dry": Color(0.62, 0.55, 0.52), "soil_color": Color(0.4, 0.34, 0.33), "grass_amount": 0.06,
			"rock_color": Color(0.55, 0.5, 0.5), "water_color": Color(0.3, 0.2, 0.23),
			"fog_color": Color(0.62, 0.55, 0.58), "border_color": Color(0.7, 0.62, 0.64),
			"sky_zenith": Color(0.24, 0.24, 0.38), "sky_horizon": Color(0.68, 0.56, 0.58),
			"sky_ground": Color(0.4, 0.33, 0.35), "sky_cloud": Color(0.72, 0.62, 0.64),
			"sun_pitch": -13.0, "sun_color": Color(1.0, 0.84, 0.78), "saturation": 0.82,
		}})


func _sky() -> void:
	# A dry gale of salt: nearly flat streaks, the far land gone, a crust settling on the ground.
	api.weather({"id": STORM, "weight": 0.0, "wind": 1.8, "cover": 0.55, "cover_color": Color(0.82, 0.74, 0.75),
		"air": {"fog_end": 0.14, "sun_energy": 0.55, "mist_density": 2.5, "cloud_cover": 1.6,
			"fog_color": Color(1.05, 0.95, 0.95)},
		"fall": {"count": 11000, "width": 0.025, "length": 0.34, "speed": 3.0, "wind": 17.0, "sway": 0.25,
			"color": Color(0.95, 0.88, 0.88, 0.75)}})


func _songs() -> void:
	# tools/example_music.py writes the two loops.
	api.music({"id": "example_saltflat_drone", "track": MUSIC, "file": "music/salt_drone.wav", "bpm": 72,
		"beats": 32, "volume_db": -5.0})
	api.music({"id": "example_saltflat_pulse", "track": MUSIC, "file": "music/salt_pulse.wav", "bpm": 72,
		"beats": 32, "intensity": 0.45, "volume_db": -5.0})


func _on_music(ctx: Dictionary) -> void:
	if GameModeDef.now().id == MODE and ctx.track != "menu":
		ctx.track = MUSIC
		if _fight.value("stage", 0) in [1, 2]:
			ctx.intensity = 1.0


# --- The mini-boss ----------------------------------------------------------------

func _idol() -> void:
	api.enemy_attack({"id": "example_saltflat_stamp", "shape": "circle", "radius": 7.5, "height": 0.8,
		"damage": 22.0, "windup": 1.3, "cooldown": 6.0, "max_range": 12.0, "anim": "slam",
		"warn_sound": "boss_warning", "hit_sound": "boss_slam", "knock": 9.0, "knock_up": 5.0})
	api.enemy_attack({"id": "example_saltflat_spikes", "shape": "circle", "at": "players", "count": 4,
		"radius": 2.6, "damage": 18.0, "windup": 1.2, "cooldown": 4.5, "anim": "roar",
		"warn_sound": "boss_warning", "hit_sound": "boss_slam", "knock_up": 7.0})
	for pair: Array in [["example_saltflat_crust", "example_saltflat_stamp"],
			["example_saltflat_bared_heart", "example_saltflat_spikes"]]:
		api.item({"id": pair[0], "enemy_attacks": [pair[1]], "hidden": true, "chest_allowed": false,
			"enemy_allowed": false})
	api.look({"id": "example_saltflat_bared", "tint": Color(1.35, 0.82, 0.78), "glow": Color(0.8, 0.3, 0.25),
		"glow_energy": 0.6})
	# Weight 0: the director never buys it, only the altar calls it.
	api.enemy({"id": IDOL, "health": 1300.0, "speed": 3.0, "damage": 24.0, "attack_range": 3.4,
		"attack_cooldown": 2.2, "radius": 1.5, "height": 4.8, "cost": 60.0, "weight": 0.0, "gold": 60.0,
		"control_resist": 70.0, "color": Color(0.85, 0.78, 0.78), "model": "models/salt_idol.glb",
		"boss": {"mini": true, "health_per_player": 0.7, "roar": "boss_roar", "phases": [
			{"below": 1.0, "items": {"example_saltflat_crust": 1}},
			{"below": 0.5, "items": {"example_saltflat_bared_heart": 1}},
		]}})


# --- The trader and the altar -----------------------------------------------------

func _stalls() -> void:
	api.map_object({"id": TRADER, "count": 0, "uses": 3, "cost": 8.0, "currency": SALT, "mark": "chest",
		"model": "models/trader.glb", "body_size": Vector3(2.4, 1.6, 1.4), "upright": true, "obstacle": true,
		"rarities": {"white": 70.0, "green": 30.0}, "sound": "chest_open",
		"hint": func(_world: World, _player: Player, _object: Dictionary) -> String:
			return tr("EXAMPLE_SALTFLAT_TRADE")})
	api.map_object({"id": ALTAR, "count": 0, "cost": 25.0, "currency": SALT, "mark": "altar",
		"model": "models/altar.glb", "body_size": Vector3(2.4, 1.2, 2.4), "upright": true, "obstacle": true,
		"sound": "boss_call", "on_use": _call_the_idol,
		"hint": func(_world: World, _player: Player, _object: Dictionary) -> String:
			return tr("EXAMPLE_SALTFLAT_OFFER")})


# --- The run (server) -------------------------------------------------------------

func _on_run_started(ctx: Dictionary) -> void:
	var world: World = ctx.world
	_fight.set_value("stage", 0)
	_left_to_end = 0.0
	var start := Vector3.ZERO
	for p: Player in world.players.values():
		start = p.position
		break
	world.objects.add(TRADER, _on_the_ground(world, start + Vector3(-9.0, 0.0, -7.0)))
	_altar = world.objects.add(ALTAR, _on_the_ground(world, start + Vector3(9.0, 0.0, -11.0)))


func _held(world: World) -> float:
	var held := 0.0
	for p: Player in world.players.values():
		held += world.currencies.of(p, SALT)
	return held


func _on_the_ground(world: World, at: Vector3) -> Vector3:
	return Vector3(at.x, world.level.height_at(at.x, at.z), at.z)


func _on_tick(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if _left_to_end > 0.0:
		_left_to_end -= ctx.delta
		if _left_to_end <= 0.0:
			world.finish_run(true)
		return
	# Twice a second is often enough for a line on the screen.
	if Engine.get_physics_frames() % 30 != 0 or _fight.value("stage", 0) != 0:
		return
	var altar: Dictionary = world.objects.list.get(_altar, {})
	if altar.is_empty() or world.players.is_empty():
		return
	var held := _held(world)
	# The price grows with the difficulty, so ask for it.
	var price: float = world.objects.price_of(world.players.values()[0], altar).price
	world.objectives.set_objective(OBJECTIVE, {"text": "EXAMPLE_SALTFLAT_GATHER", "values": [int(held), int(price)],
		"position": altar.pos, "progress": clampf(held / maxf(price, 1.0), 0.0, 1.0)})


func _on_killed(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if ctx.attacker.get("kind") != "player" or ctx.def_id == IDOL:
		return
	var killer: Player = world.players.get(ctx.attacker.id)
	if killer:
		world.currencies.add(killer, SALT, PAYS.get(ctx.def_id, 1.0), "kill", ctx.position)


## The altar is the party's: everybody pays into it by what they hold.
func _share_the_price(ctx: Dictionary) -> void:
	if ctx.def_id != ALTAR:
		return
	var world: World = ctx.world
	var held := _held(world)
	if held < ctx.price:
		return
	ctx.payers.clear()
	for p: Player in world.players.values():
		var share: float = ctx.price * world.currencies.of(p, SALT) / held
		if share > 0.0:
			ctx.payers.append({"peer": p.peer_id, "amount": share})


func _call_the_idol(world: World, _player: Player, altar: Dictionary) -> void:
	var at := _on_the_ground(world, altar.pos + Vector3(0.0, 0.0, -9.0))
	if world.enemies.spawn(IDOL, at) < 0:
		return
	_fight.set_value("stage", 1)
	world.objectives.set_objective(OBJECTIVE, {"text": "EXAMPLE_SALTFLAT_BREAK", "values": [], "position": at,
		"progress": 0.0})


func _on_phase(ctx: Dictionary) -> void:
	if ctx.def_id != IDOL or ctx.phase < 2:
		return
	var world: World = ctx.world
	_fight.set_value("stage", 2)
	world.set_look({"kind": "enemy", "id": ctx.enemy}, "example_saltflat_bared")
	# The crust comes off it and fills the air.
	world.set_weather(STORM)


func _on_broken(ctx: Dictionary) -> void:
	if ctx.def_id != IDOL:
		return
	var world: World = ctx.world
	_fight.set_value("stage", 3)
	for p: Player in world.players.values():
		world.currencies.add(p, SALT, IDOL_PAYS, "idol")
	world.objectives.set_objective(OBJECTIVE, {"done": true, "progress": 1.0})
	world.set_weather("clear")
	_left_to_end = 6.0
