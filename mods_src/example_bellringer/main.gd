extends ModBase
## Example mod: a whole hero. The Bellringer carries a bell on his back: he throws its ringing from a tuning rod,
## drops out of the air with its weight, and with the Great Toll changes the rules of the fight for the whole party.
## His cooldowns are drawn his own way, as chimes under the crosshair.

const HERO := "example_bellringer"
const RING := "example_bellringer_ring"
const TOLL := "example_bellringer_toll"
## The mod's key: in the air, it drops him like the bell.
const SLAM := "example_bellringer_slam"
const SLAM_SPEED := 26.0
const SLAM_RADIUS := 5.0
const SLAM_DAMAGE := 30.0
## The Great Toll: seconds it rings, and what it does to the match meanwhile.
const TOLL_TIME := 8.0
const TOLL_ENEMY_PACE := 0.55
const TOLL_GRAVITY := 0.55
const TOLL_REVIVE := 1.0
const TOLL_BARRIER := 60.0

## Server: the landed slams already answered, peer id -> count.
var _slams: Dictionary = {}
## Server: the number of the toll that rings; an older one's end is not the newer one's.
var _toll := 0
## What every client is told of the toll: who rang it and until when (run time), "" for nobody.
var _rung: SyncedState
## Client: the chimes under the crosshair and the line on top while a toll rings.
var _chimes: Chimes
var _banner: Label


func _mod_init() -> void:
	_rung = api.synced("toll", {"name": "", "until": 0.0})
	# The bell's weight is a stat only this hero has: the movement hooks, which run for every player, go by it.
	api.stat({"id": "example_bellringer_weight", "default": 0.0, "max": 1.0, "flag": true})
	api.action({"id": SLAM, "bind": "X", "hold": false, "pad": "dpad_down"})
	api.motor_state({"bell_falling": false, "bell_slams": 0})
	api.on("move.velocity", _move)
	api.on("move.after", _land)

	api.projectile({"id": RING, "speed": 34.0, "radius": 0.45, "life": 1.4, "color": Color(1.0, 0.78, 0.4),
		"view": _ring_view})
	api.ability({"id": "example_bellringer_rod", "bind": "mouse_left", "reach": 24.0, "color": Color(1.0, 0.78, 0.4),
		"weapon": {"class": "bow", "projectile": RING, "damage": 34.0, "charge_time": 0.9, "min_power": 0.35,
			"pierce": 3, "charge_move": 0.7, "interval": 0.35}})
	api.ability({"id": TOLL, "bind": "F", "cooldown": 45.0, "mana_cost": 60.0, "special": true, "use": _ring,
		"color": Color(1.0, 0.78, 0.4), "facts": [{"name": "time", "value": TOLL_TIME, "unit": "UNIT_SECONDS"}]})
	for pair: Array in [["example_bellringer_tuning_rod", "example_bellringer_rod"],
			["example_bellringer_clapper", TOLL]]:
		api.item({"id": pair[0], "ability": pair[1], "rarity": "innate", "hidden": true, "chest_allowed": false,
			"enemy_allowed": false})
	api.character({"id": HERO, "model": "models/bellringer.glb", "color": Color(1.0, 0.72, 0.35),
		"items": {"example_bellringer_tuning_rod": 1, "example_bellringer_clapper": 1},
		"without": ["skill_slide"],
		"stats": {"example_bellringer_weight": 1.0, "max_health": 140.0, "move_speed": 4.6, "max_mana": 120.0}})

	api.on("run.started", _on_run_started)
	api.on("run.tick", _on_tick)
	api.on("hud.ready", _on_hud_ready)
	api.on("hud.update", _on_hud_update)


# --- Movement: the fall of the bell -----------------------------------------------

## Server and owning client: only what the step itself needs.
func _move(ctx: Dictionary) -> void:
	if ctx.stats.get("example_bellringer_weight", 0.0) <= 0.0:
		return
	var body: CharacterBody3D = ctx.body
	if ActionDef.pressed(ctx.frame, SLAM) and not ctx.motor.get("grounded", false):
		ctx.motor.bell_falling = true
	if ctx.motor.bell_falling:
		ctx.velocity = Vector3(ctx.velocity.x * 0.4, -SLAM_SPEED, ctx.velocity.z * 0.4)
		body.velocity = ctx.velocity


func _land(ctx: Dictionary) -> void:
	if ctx.motor.get("bell_falling", false) and ctx.motor.get("grounded", false):
		ctx.motor.bell_falling = false
		ctx.motor.bell_slams += 1


# --- The server -------------------------------------------------------------------

func _on_run_started(_ctx: Dictionary) -> void:
	_slams.clear()
	_rung.set_value("name", "")
	_rung.set_value("until", 0.0)


## A move hook may not touch the world (it is run again when the client is corrected): the blow is struck from here,
## once for every landing the movement has counted.
func _on_tick(ctx: Dictionary) -> void:
	var world: World = ctx.world
	for p: Player in world.players.values():
		var landed: int = p.motor.get("bell_slams", 0)
		if landed != _slams.get(p.peer_id, 0):
			if landed > int(_slams.get(p.peer_id, 0)) and p.alive:
				_quake(world, p)
			_slams[p.peer_id] = landed


func _quake(world: World, p: Player) -> void:
	var me := {"kind": "player", "id": p.peer_id}
	for i: int in world.enemies.nearest(p.position, SLAM_RADIUS, 24):
		Combat.deal(world, me, {"kind": "enemy", "id": i}, SLAM_DAMAGE, "physical", 0.0,
			{"impact": {"push": 7.0, "lift": 5.0, "force": "heavy"}})
	world.push_event(["vfx", "shockwave", p.position, {"radius": SLAM_RADIUS, "color": Color(1.0, 0.75, 0.35)}])


## The Great Toll: for a while the whole fight goes by the bell.
func _ring(world: World, caster: Dictionary, _stacks: int) -> void:
	var ringer: Player = world.players.get(caster.id)
	if ringer == null:
		return
	_toll += 1
	var mine := _toll
	world.set_dial("enemy_time", TOLL_ENEMY_PACE, api.mod.id)
	world.set_dial("gravity", TOLL_GRAVITY, api.mod.id)
	world.set_rule("revive_time", TOLL_REVIVE, api.mod.id)
	for p: Player in world.players.values():
		if p.alive:
			Barriers.add(world, {"kind": "player", "id": p.peer_id}, TOLL_BARRIER, "any", TOLL_TIME)
	world.push_event(["vfx", "shockwave", ringer.position, {"radius": 18.0, "color": Color(1.0, 0.75, 0.35)}])
	_rung.set_value("name", ringer.player_name)
	_rung.set_value("until", world.run_time + TOLL_TIME)
	# api.after, not world.after: the end must come even if the party has gone on to another level meanwhile.
	api.after(TOLL_TIME, func() -> void:
		if mine != _toll:
			return
		world.set_dial("enemy_time", 1.0, api.mod.id)
		world.set_dial("gravity", 1.0, api.mod.id)
		world.reset_rule("revive_time", api.mod.id)
		_rung.set_value("name", ""))


# --- The client -------------------------------------------------------------------

func _on_hud_ready(ctx: Dictionary) -> void:
	_chimes = Chimes.new()
	_chimes.set_anchors_preset(Control.PRESET_CENTER)
	_chimes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(ctx.hud as Hud).add("example_bellringer_chimes", _chimes)
	_banner = Label.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 92.0
	_banner.offset_left = -260.0
	_banner.offset_right = 260.0
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_size_override("font_size", 22)
	_banner.add_theme_color_override("font_color", Color(1.0, 0.8, 0.45))
	(ctx.hud as Hud).add("example_bellringer_banner", _banner)


func _on_hud_update(ctx: Dictionary) -> void:
	if not is_instance_valid(_chimes):
		return
	var world: World = ctx.world
	var left: float = float(_rung.value("until", 0.0)) - world.run_time
	_banner.text = tr("EXAMPLE_BELLRINGER_RINGS") % [_rung.value("name", ""), ceili(left)] \
		if _rung.value("name", "") != "" and left > 0.0 else ""
	var player: Player = ctx.player
	_chimes.visible = player.character == HERO and player.alive
	if not _chimes.visible:
		return
	var rings: Array = []
	for ability: Dictionary in ctx.abilities:
		if ability.id == TOLL:
			var cooldown: float = maxf(ability.cooldown, 0.01)
			rings.append({"share": 1.0 if ability.charges > 0 else 1.0 - ability.recharge / cooldown,
				"ready": ability.charges > 0 and ctx.vitals.mana >= ability.mana_cost, "key": ability.key})
	_chimes.rings = rings
	_chimes.queue_redraw()


## Kept a class of its own: the mod draws its cooldowns itself.
class Chimes extends Control:
	var rings: Array = []

	func _draw() -> void:
		for k in rings.size():
			var at := Vector2((k - (rings.size() - 1) / 2.0) * 46.0, 58.0)
			var color := Color(1.0, 0.8, 0.45) if rings[k].ready else Color(0.55, 0.55, 0.62)
			draw_arc(at, 14.0, 0.0, TAU, 32, Color(0.0, 0.0, 0.0, 0.5), 5.0)
			draw_arc(at, 14.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(rings[k].share, 0.0, 1.0), 32, color, 3.0)
			# The bell itself: a dome and a lip.
			draw_arc(at + Vector2(0.0, 1.0), 6.0, PI, TAU, 12, color, 2.5)
			draw_line(at + Vector2(-8.0, 3.0), at + Vector2(8.0, 3.0), color, 2.0)
			var font := ThemeDB.fallback_font
			draw_string(font, at + Vector2(-20.0, 32.0), str(rings[k].key), HORIZONTAL_ALIGNMENT_CENTER, 40.0, 13, color)


## The ringing in flight: two rings of light across the way.
func _ring_view(_world: World, info: Dictionary) -> Node3D:
	var root := Node3D.new()
	for k in 2:
		var torus := TorusMesh.new()
		torus.inner_radius = info.radius * (0.9 - 0.3 * k)
		torus.outer_radius = info.radius * (1.1 - 0.3 * k)
		var ring := MeshInstance3D.new()
		ring.mesh = torus
		# A torus lies flat; stand it across the flight, which is the node's -Z.
		ring.rotation.x = PI / 2.0
		ring.position.z = 0.35 * k
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.albedo_color = info.color
		ring.material_override = paint
		root.add_child(ring)
	return root
