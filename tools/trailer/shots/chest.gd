extends TrailerShot
## Three chests, opened one after the other, and what flies out of them.

const HOME := Vector2(-30.0, 40.0)
const KINDS := ["chest_small", "chest_large", "chest_rare"]
const WHO := ["VOLT", "KORA", "ASH"]


func _init() -> void:
	preroll = 1.5
	length = 5.0


func begin(w: World) -> void:
	# Only what has a picture falls out: the rest is a plain sign so far.
	for def: ItemDef in Content.items.values():
		if not FileAccess.file_exists("res://mods/%s/icons/%s.png" % [def.mod_id, def.id]):
			def.chest_allowed = false
	for i in 3:
		var at := HOME + Vector2(0.0, (i - 1) * 2.6)
		w.objects.add(KINDS[i], on_ground(w, at))
		place(w, WHO[i], at + Vector2(1.9, 0.0))
		who(w, WHO[i]).gold = 9999.0
	place(w, "MIRA", HOME + Vector2(40.0, 0.0))


func input(p: Player, t: float, _delta: float) -> Array:
	var i := WHO.find(p.player_name)
	if i < 0:
		return frame(p)
	var open := t > 0.5 + i * 0.5 and t < 0.6 + i * 0.5
	return frame(p, Vector2.ZERO, yaw_of(Vector2(-1.0, 0.0)), -0.2, NetConst.BTN_INTERACT if open else 0)


func film(w: World, t: float, _delta: float) -> void:
	var mid := on_ground(w, HOME)
	var k: float = curve([[0.0, 0.0], [length, 1.0]], t)
	aim(mid + Vector3(lerpf(-3.6, -4.2, k), lerpf(0.8, 1.6, k), lerpf(-3.2, 1.6, k)), mid + Vector3(0.6, 1.0, 0.0), 58.0)
	sway(t)
