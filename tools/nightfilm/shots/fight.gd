extends "res://tools/nightfilm/base.gd"
## As it is played, from Navij's own camera, with the interface: a chest, and what comes while it is opened.

const HOME := Vector2(-4.0, 10.0)
const WAY := Vector2(-0.98, 0.19)
const ITEMS := {"targeting_module": 2, "power_cell": 1, "leg_servos": 2, "armor_plate": 1, "vitality_gel": 1, "mana_cell": 2,
	"living_tissue": 1, "weakness_scanner": 1, "overload_coil": 1, "titan_heart": 1}

var chest := HOME + WAY * 9.0
var _opened := false


func _init() -> void:
	preroll = 2.5
	length = 14.0
	run_time = 104.0
	numbers = true
	played = true
	weather = "clear"


func begin(w: World) -> void:
	for def: ItemDef in Content.items.values():
		if not FileAccess.file_exists("res://mods/%s/icons/%s.png" % [def.mod_id, def.id]):
			def.chest_allowed = false
	place(w, NAVIJ, HOME)
	place(w, HEX, HOME + Vector2(7.0, -10.0))
	place(w, RUDA, HOME + Vector2(8.0, 9.0))
	place(w, SPARE, HOME + Vector2(13.0, 3.0))
	stage.outfit(w, who(w, NAVIJ), who(w, NAVIJ).items.merged(ITEMS))
	for p: Player in w.players.values():
		p.gold = 187.0
		p.hp = p.stats["max_health"] * (0.86 if p.player_name == NAVIJ else 0.7)
	w.objects.add("chest_large", on_ground(w, chest))
	crowd(w, {"spider": 70, "golem": 3}, HOME, 34.0, 56.0, WAY.angle(), 0.8)
	crowd(w, {"wisp": 8}, HOME, 30.0, 40.0, WAY.angle(), 1.2)


func direct(w: World, _t: float) -> void:
	spare(w, 0.35)


func input(p: Player, t: float, delta: float) -> Array:
	if t < 0.0:
		return frame(p, Vector2.ZERO, yaw_of(WAY), -0.06)
	if p.player_name != NAVIJ:
		return _mate(p, t, delta)
	var here := Vector2(p.position.x, p.position.z)
	if t < 3.0 and not _opened:
		var way := chest - here
		if way.length() > 2.0:
			return frame(p, Vector2(0.0, -1.0), lerp_angle(p.yaw, yaw_of(way), minf(delta * 8.0, 1.0)), lerpf(p.pitch, -0.12, delta * 4.0), NetConst.BTN_SPRINT)
		if t > 1.9:
			_opened = true
		return frame(p, Vector2.ZERO, p.yaw, lerpf(p.pitch, -0.2, delta * 5.0), NetConst.BTN_INTERACT if t > 1.9 else 0)
	var found := _loot(p)
	if t < 4.6 and found != Vector2.INF:
		var to := (found - here).normalized()
		return frame(p, stick(to, p.yaw), lerp_angle(p.yaw, yaw_of(to), minf(delta * 3.0, 1.0)), lerpf(p.pitch, -0.15, delta * 5.0),
			NetConst.BTN_INTERACT if fmod(t, 0.2) < 0.05 and here.distance_to(found) < 1.8 else 0)
	if t < 2.6:
		return frame(p, stick((WAY + WAY.orthogonal() * (0.9 if t < 2.4 else 0.0)).normalized(), p.yaw), p.yaw, lerpf(p.pitch, -0.05, delta * 5.0))
	var foe := prey(p)
	if foe == Vector3.INF:
		return frame(p)
	var see := turn(p, foe, delta, 7.0)
	var pressed: Array = []
	var buttons := 0
	var way := WAY.orthogonal() * (1.0 if t < 6.0 or t > 9.0 else -1.0)
	if foe.distance_to(p.position) < 5.0:
		way -= WAY
	if t > 3.0 and fmod(t - 3.0, 2.9) < 0.75 and t < 6.6 or t > 8.0 and fmod(t - 3.0, 2.9) < 0.75:
		pressed.append(ability("spear_throw"))
	elif t > 3.0 and fmod(t - 3.0, 2.9) > 1.3 and fmod(t - 3.0, 2.9) < 1.35:
		buttons |= NetConst.BTN_RELOAD
	if fmod(t, 0.9) < 0.1:
		pressed.append(ability("hand_bolt"))
	if absf(t - 5.6) < 0.05 or absf(t - 10.6) < 0.05:
		pressed.append(ability("dash"))
	if t > 6.8 and t < 7.5:
		see = turn(p, on_ground(p.world, Vector2(foe.x, foe.z) + (Vector2(foe.x, foe.z) - here).normalized() * 3.0, 0.3), delta, 9.0)
		if t > 7.2 and t < 7.3:
			pressed.append(ability("ghost_grasp"))
	if absf(t - 8.6) < 0.05:
		buttons |= NetConst.BTN_JUMP
	return frame(p, stick(way.normalized(), see.x), see.x, see.y, buttons, pressed)


## The others: they join in a little later, Ruda with her beam.
func _mate(p: Player, t: float, delta: float) -> Array:
	if p.player_name != RUDA:
		return fight(p, t, delta) if t > 3.5 else frame(p)
	var foe := prey(p)
	if foe == Vector3.INF:
		return frame(p)
	var look := turn(p, foe, delta)
	return frame(p, Vector2.ZERO, look.x, look.y, 0, [ability("artery")] if t > 6.0 and fmod(t, 3.0) < 1.8 else [])


func _loot(p: Player) -> Vector2:
	for item: Dictionary in p.world.pickups.list.values():
		var at: Vector3 = item.pos
		if at.distance_to(p.position) < 9.0:
			return Vector2(at.x, at.z)
	return Vector2.INF
