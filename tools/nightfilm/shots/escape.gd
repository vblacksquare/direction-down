extends "res://tools/nightfilm/base.gd"
## As it is played: the zone under the ship's sight, the last one walks in, the count falls to three, the ship leaves,
## and the compartment between the planets.

const WISH := 0.5


func _init() -> void:
	preroll = 6.0
	length = 18.0
	run_time = 612.0
	played = true
	weather = "clear"


func begin(w: World) -> void:
	w.director.enabled = false
	var c := w.boss_fight.point()
	w.evacuation.start(c, {"charge": 0.2, "time": 90.0})
	place(w, NAVIJ, Vector2(c.x + 4.0, c.z + 16.0))
	place(w, HEX, Vector2(c.x - 3.0, c.z + 2.0))
	place(w, RUDA, Vector2(c.x + 3.5, c.z + 0.5))
	place(w, SPARE, Vector2(c.x - 0.5, c.z - 2.5))


var _told := -1


func direct(w: World, t: float) -> void:
	spare(w, 1.0)
	if once("wish", t, WISH):
		w.evacuation.try_leave(who(w, HEX))
	if int(t) != _told:
		_told = int(t)
		var s := w.evacuation.state()
		var line := "%d %s" % [_told, s.stage]
		for p: Player in w.players.values():
			line += " %s %.1f/%.1f %s" % [p.player_name, Vector2(p.position.x - s.center.x, p.position.z - s.center.z).length(),
				p.position.y - s.center.y, p.alive]
		print("[escape] ", line, " last ", who(w, HEX).last_frame)


func input(p: Player, t: float, delta: float) -> Array:
	var w := p.world
	var c := w.boss_view.point() if not w.is_server else w.boss_fight.point()
	if p.position.y > 500.0:
		var off := p.position - ShipBay.ORIGIN
		var forward := yaw_of(Vector2(0.0, -1.0))
		if p.player_name == NAVIJ and off.z > ShipBay.SPOT_RADIUS - 0.9:
			return frame(p, Vector2(0.0, -0.45), lerp_angle(p.yaw, forward, minf(delta * 3.0, 1.0)), lerpf(p.pitch, 0.06, delta * 2.0))
		return frame(p, Vector2.ZERO, lerp_angle(p.yaw, forward, minf(delta * 3.0, 1.0)), lerpf(p.pitch, 0.06, delta * 2.0))
	if t < 0.0:
		var face_in := yaw_of(Vector2(c.x - p.position.x, c.z - p.position.z))
		return frame(p, Vector2.ZERO, face_in if p.player_name == NAVIJ else face_in + PI, -0.05)
	if p.player_name == NAVIJ and t > 1.0:
		return go(p, Vector2(c.x + 0.8, c.z + 4.0), delta, 0.5, 0.06)
	return frame(p, Vector2.ZERO, p.yaw, 0.06 if p.player_name == NAVIJ else p.pitch)
