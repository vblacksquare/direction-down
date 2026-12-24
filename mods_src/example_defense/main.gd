extends ModBase
## Example mod: a defence mode. Waves of enemies walk at a lamp in the middle of a field of its own; the party holds
## it, and between waves buys towers and puts them on the pads round it. Holding the last wave wins, losing the lamp
## loses. Play it with `--mode=example_defense` or pick its card in the lobby.

const MODE := "example_defense"
const PLANET := "example_defense_field"
const LAMP := "example_defense_lamp"
const PAD := "example_defense_pad"
const BOLT := "example_defense_bolt"
## Tower kinds: what a pad may become. Price of level 1; an upgrade costs the same again for every level it has.
const TOWERS := {
	"gun": {"entity": "example_defense_gun", "price": 30, "health": 220.0, "range": 16.0, "every": 0.6,
		"damage": 9.0, "color": Color(0.55, 0.85, 1.0)},
	"frost": {"entity": "example_defense_frost", "price": 40, "health": 260.0, "range": 8.0, "every": 0.8,
		"damage": 3.0, "color": Color(0.7, 0.95, 1.0)},
}
const MAX_LEVEL := 3
## Pads stand on a ring round the lamp, enemies come from a wider one.
const PADS := 8
const PAD_RING := 9.0
const SPAWN_RING := 34.0
## A player nearer than this draws an enemy off the lamp.
const DISTRACT := 7.0
## Gold every player has as a match begins, to put up the first tower.
const START_GOLD := 60.0

## Server: "build" or "wave", the wave on or coming (from 1), seconds left of the building time.
var _phase := "build"
var _wave := 0
var _left := 0.0
var _clock := 0.0
## Server: [slot, gen] of the enemies of this wave still to die.
var _enemies: Array = []
## Server: the lamp's entity id; pad entity id -> tower entity id (0: empty).
var _lamp := -1
var _pads: Dictionary = {}
var _built := 0
## What every client is told: phase, wave, waves, left, alive, lamp (0..1).
var _state: SyncedState
## Client: the line at the top.
var _banner: Label


func _mod_init() -> void:
	api.setting({"id": "waves", "type": "number", "default": 5.0, "min": 1.0, "max": 20.0, "step": 1.0, "server": true})
	api.setting({"id": "build_time", "type": "number", "default": 30.0, "min": 3.0, "max": 120.0, "step": 1.0,
		"server": true})
	api.setting({"id": "lamp_health", "type": "number", "default": 3000.0, "min": 500.0, "max": 100000.0, "step": 500.0,
		"server": true})
	_state = api.synced("wave", {"phase": "build", "wave": 0, "waves": 0, "left": 0, "alive": 0, "lamp": 1.0})
	api.projectile({"id": BOLT, "speed": 40.0, "radius": 0.15, "life": 0.7, "color": Color(0.55, 0.85, 1.0)})
	api.planet({"id": PLANET, "journey_order": -1, "weather": {"clear": 1.0}, "boss": [], "generator": _field})
	api.entity({"id": LAMP, "health": 3000.0, "radius": 1.3, "height": 3.6, "solid": true,
		"model": "models/lamp.glb", "color": Color(1.0, 0.8, 0.45)})
	api.entity({"id": PAD, "radius": 0.9, "height": 0.2, "model": "models/pad.glb", "color": Color(0.5, 0.55, 0.65),
		"use": _use_pad, "hint": "EXAMPLE_DEFENSE_PAD", "use_reach": 2.0, "mark": ""})
	for kind: String in TOWERS:
		var tower: Dictionary = TOWERS[kind]
		api.entity({"id": tower.entity, "health": tower.health, "radius": 0.6, "height": 2.0, "solid": true,
			"model": "models/%s.glb" % kind, "color": tower.color, "tick": _tower_tick.bind(kind),
			"on_death": _tower_fell, "use": _use_tower, "hint": "EXAMPLE_DEFENSE_UPGRADE", "use_reach": 2.0})
	api.screen({"id": "example_defense_shop", "build": _build_shop})
	api.mode({"id": MODE, "tab": "trial", "order": 120, "planet": PLANET, "director": false, "boss": false,
		"journey": false, "run_modifiers": false, "records": false, "lose_when_all_dead": true,
		"options": ["waves", "build_time", "lamp_health"], "hooks": {
			"run.started": _on_run_started,
			"run.tick": _on_tick,
			"enemy.target": _on_target,
			"run.summary": _on_summary,
		}})
	api.receive_on_server("build", _on_build)
	api.receive_on_client("shop", func(ctx: Dictionary) -> void: ModScreen.open("example_defense_shop", ctx.data))
	api.on("hud.ready", _on_hud_ready)
	api.on("client.tick", _on_client_tick)


# --- The field --------------------------------------------------------------------

## Both sides: a flat round of ground with a few broken walls between the lamp and where the enemies come from.
func _field(_run_seed: int, _pieces: Array, _rules: Dictionary) -> LevelGenerator.Layout:
	var layout := LevelGenerator.blank(10, 2)
	for k in 6:
		var angle := TAU * (k + 0.5) / 6.0
		var at := Vector3(cos(angle), 0.0, sin(angle)) * 20.0
		# Low enough to shoot over, and long across the way out.
		var size := Vector3(5.0, 1.2, 1.0) if absf(sin(angle)) > 0.7 else Vector3(1.0, 1.2, 5.0)
		layout.add_box(at + Vector3(0.0, 0.6, 0.0), size, Color(0.22, 0.25, 0.3))
	return layout


# --- The server -------------------------------------------------------------------

func _on_run_started(ctx: Dictionary) -> void:
	var world: World = ctx.world
	_phase = "build"
	_wave = 0
	_built = 0
	_clock = 0.0
	_enemies.clear()
	_pads.clear()
	_left = api.setting_value("build_time")
	var middle := _ground(world, Vector3.ZERO)
	var health: float = api.setting_value("lamp_health")
	_lamp = world.entities.spawn(LAMP, middle, {"health": health})
	for k in PADS:
		var angle := TAU * k / PADS
		var id := world.entities.spawn(PAD, _ground(world, Vector3(cos(angle), 0.0, sin(angle)) * PAD_RING))
		_pads[id] = 0
	for p: Player in world.players.values():
		p.gold = maxf(p.gold, START_GOLD)
	world.objectives.set_objective(LAMP, {"text": "EXAMPLE_DEFENSE_GOAL", "position": middle + Vector3(0.0, 4.0, 0.0),
		"progress": 1.0, "color": Color(1.0, 0.8, 0.45)})
	_publish(world)


func _on_tick(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if world.run_over:
		return
	var lamp := world.entities.info(_lamp)
	if lamp.is_empty():
		world.finish_run(false)
		return
	_clock += ctx.delta
	if _clock < 0.5:
		return
	var passed := _clock
	_clock = 0.0
	if _phase == "build":
		_left -= passed
		if _left <= 0.0:
			_start_wave(world)
	else:
		_enemies = _enemies.filter(func(e: Array) -> bool:
			return world.enemies.alive[e[0]] == 1 and world.enemies.gen[e[0]] == e[1])
		if _enemies.is_empty():
			_end_wave(world)
	if not world.run_over:
		world.objectives.set_objective(LAMP, {"progress": snappedf(lamp.health / lamp.max_health, 0.01)})
		_publish(world)


func _start_wave(world: World) -> void:
	_wave += 1
	_phase = "wave"
	var players := maxi(world.alive_player_count(), 1)
	var squad: Array[String] = []
	for k in 6 + 3 * _wave:
		squad.append("spider")
	for k in _wave - 1:
		squad.append("wisp")
	for k in int(_wave / 2.0):
		squad.append("golem")
	# From one side the first time, from two later, from all round at the end.
	var sides := mini(1 + _wave / 2, 4)
	var turn := world.rng.randf() * TAU
	var hp_mult := (1.0 + 0.15 * (_wave - 1)) * (1.0 + 0.5 * (players - 1))
	for k in squad.size():
		var angle := turn + TAU * (k % sides) / sides + world.rng.randf_range(-0.35, 0.35)
		var at := _ground(world, Vector3(cos(angle), 0.0, sin(angle)) * (SPAWN_RING + world.rng.randf_range(0.0, 6.0)))
		var slot := world.enemies.spawn(squad[k], at, {}, hp_mult)
		if slot >= 0:
			_enemies.append([slot, world.enemies.gen[slot]])
	if world.chat:
		world.chat.system("EXAMPLE_DEFENSE_WAVE_CALL", [str(_wave)])


func _end_wave(world: World) -> void:
	if _wave >= int(api.setting_value("waves")):
		world.finish_run(true)
		return
	_phase = "build"
	_left = api.setting_value("build_time")
	for p: Player in world.players.values():
		if not p.alive:
			world.revive_player({"kind": "player", "id": p.peer_id}, {"kind": "none"}, 1.0)
		p.gold += 10.0 + 5.0 * _wave


## The enemies of this mode march on the lamp; a player close by, or a tower in the way, takes them off it.
func _on_target(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if world.enemies.side_of(ctx.enemy) == "players" or world.entities.info(_lamp).is_empty():
		return
	var here: Vector3 = world.enemies.pos[ctx.enemy]
	var chosen: Dictionary = ctx.target
	if chosen.kind != "none" and here.distance_to(world.ref_pos(chosen)) <= DISTRACT:
		return
	ctx.target = Entities.ref(_lamp)


func _tower_tick(world: World, e: Dictionary, delta: float, kind: String) -> void:
	e.memory.wait = float(e.memory.get("wait", 0.0)) - delta
	if e.memory.wait > 0.0:
		return
	var tower: Dictionary = TOWERS[kind]
	var level: int = e.state.get("level", 1)
	var me := Entities.ref(e.id)
	var muzzle: Vector3 = e.position + Vector3(0.0, 1.7, 0.0)
	var reach: float = tower.range + 2.0 * (level - 1)
	var hurt: float = tower.damage * (1.0 + 0.7 * (level - 1))
	if kind == "frost":
		var near := world.enemies.nearest(e.position, reach, 12)
		for i: int in near:
			var body := {"kind": "enemy", "id": i}
			Combat.deal(world, me, body, hurt, "magical", 0.0)
			Effects.apply(world, me, body, "slow")
		if near.is_empty():
			return
		world.push_event(["burst", muzzle, reach * 0.5, tower.color])
	else:
		var near := world.enemies.nearest(muzzle, reach, 1)
		if near.is_empty():
			return
		var to := world.enemies.center_of(near[0]) - muzzle
		world.entities.turn(e.id, atan2(-to.x, -to.z))
		world.projectiles.spawn(BOLT, me, muzzle, to.normalized() * 40.0, hurt)
	e.memory.wait = tower.every


func _tower_fell(world: World, e: Dictionary, _attacker: Dictionary) -> void:
	for pad: int in _pads:
		if _pads[pad] == e.id:
			_pads[pad] = 0
	world.push_event(["burst", e.position + Vector3(0.0, 1.0, 0.0), 2.0, Color(1.0, 0.6, 0.3)])


func _use_pad(_world: World, player: Player, e: Dictionary) -> void:
	if _pads.get(e.id, -1) == 0:
		api.send_to_client(player.peer_id, "shop", {"pad": e.id, "gold": int(player.gold)})


func _use_tower(_world: World, player: Player, e: Dictionary) -> void:
	for pad: int in _pads:
		if _pads[pad] == e.id:
			api.send_to_client(player.peer_id, "shop", {"pad": pad, "gold": int(player.gold),
				"kind": _kind_of(e.def), "level": e.state.get("level", 1)})


## A client asked to build or to upgrade: {"pad", "kind"}. Everything it says is checked.
func _on_build(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if world == null or typeof(ctx.data) != TYPE_DICTIONARY or typeof(ctx.data.get("pad")) != TYPE_INT \
			or not TOWERS.has(ctx.data.get("kind")) or not world.players.has(ctx.player.id):
		return
	var player: Player = world.players[ctx.player.id]
	var pad: int = ctx.data.pad
	var spot := world.entities.info(pad)
	if not player.alive or not _pads.has(pad) or spot.is_empty() \
			or player.stats.is_empty() or player.position.distance_to(spot.position) > 5.0:
		return
	build(world, player, pad, ctx.data.kind)


## Server: puts a tower of `kind` on a pad, or raises the one there by a level. False if it cannot be paid for.
func build(world: World, player: Player, pad: int, kind: String) -> bool:
	var standing := world.entities.info(_pads.get(pad, 0))
	if not standing.is_empty() and _kind_of(standing.def) != kind:
		return false
	var level: int = 0 if standing.is_empty() else standing.state.get("level", 1)
	if level >= MAX_LEVEL:
		return false
	var price: int = TOWERS[kind].price * (level + 1)
	if player.gold < price:
		api.send_to_client(player.peer_id, "shop", {"pad": pad, "gold": int(player.gold), "poor": true,
			"kind": kind if level > 0 else "", "level": level})
		return false
	player.gold -= price
	if level == 0:
		_pads[pad] = world.entities.spawn(TOWERS[kind].entity, world.entities.info(pad).position,
			{"owner": {"kind": "player", "id": player.peer_id}, "state": {"level": 1}})
		_built += 1
	else:
		world.entities.set_state(standing.id, {"level": level + 1})
		world.ref_heal(Entities.ref(standing.id), standing.max_health)
	return true


func _on_summary(ctx: Dictionary) -> void:
	ctx.title = "EXAMPLE_DEFENSE_WON" if ctx.won else "EXAMPLE_DEFENSE_LOST"
	ctx.lines.append(["EXAMPLE_DEFENSE_HELD", _wave if ctx.won else maxi(_wave - 1, 0)])
	ctx.lines.append(["EXAMPLE_DEFENSE_BUILT", _built])


func _publish(world: World) -> void:
	var lamp := world.entities.info(_lamp)
	_state.set_value("phase", _phase)
	_state.set_value("wave", _wave)
	_state.set_value("waves", int(api.setting_value("waves")))
	_state.set_value("left", int(ceilf(maxf(_left, 0.0))))
	_state.set_value("alive", _enemies.size())
	_state.set_value("lamp", 0.0 if lamp.is_empty() else snappedf(lamp.health / lamp.max_health, 0.01))


func _ground(world: World, at: Vector3) -> Vector3:
	return Vector3(at.x, world.level.height_at(at.x, at.z), at.z)


func _kind_of(def_id: String) -> String:
	for kind: String in TOWERS:
		if TOWERS[kind].entity == def_id:
			return kind
	return ""


# --- The client -------------------------------------------------------------------

func _on_hud_ready(ctx: Dictionary) -> void:
	if GameModeDef.now().id != MODE:
		return
	_banner = Label.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 56.0
	_banner.offset_left = -260.0
	_banner.offset_right = 260.0
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_size_override("font_size", 22)
	(ctx.hud as Hud).add("example_defense_banner", _banner)


func _on_client_tick(_ctx: Dictionary) -> void:
	if not is_instance_valid(_banner):
		return
	var wave: int = _state.value("wave", 0)
	var waves: int = _state.value("waves", 0)
	if _state.value("phase", "build") == "build":
		_banner.text = tr("EXAMPLE_DEFENSE_BANNER_BUILD") % [wave + 1, waves, _state.value("left", 0)]
	else:
		_banner.text = tr("EXAMPLE_DEFENSE_BANNER_WAVE") % [wave, waves, _state.value("alive", 0)]


## The page of a pad: two towers to choose from, or an upgrade of the one that stands there.
func _build_shop(box: VBoxContainer, data: Dictionary, screen: ModScreen) -> void:
	var gold := Label.new()
	gold.text = tr("EXAMPLE_DEFENSE_GOLD") % data.get("gold", 0)
	box.add_child(gold)
	if data.get("poor", false):
		var poor := Label.new()
		poor.text = tr("EXAMPLE_DEFENSE_POOR")
		box.add_child(poor)
	var standing: String = data.get("kind", "")
	var level: int = data.get("level", 0)
	for kind: String in TOWERS:
		if standing != "" and kind != standing:
			continue
		var price: int = TOWERS[kind].price * (level + 1)
		var button := Button.new()
		if level >= MAX_LEVEL:
			button.text = tr("EXAMPLE_DEFENSE_MAX")
			button.disabled = true
		else:
			var key := "EXAMPLE_DEFENSE_RAISE_" if standing != "" else "EXAMPLE_DEFENSE_BUY_"
			button.text = tr(key + kind.to_upper()) % price
			button.pressed.connect(func() -> void:
				api.send_to_server("build", {"pad": data.pad, "kind": kind})
				screen.close())
		box.add_child(button)
