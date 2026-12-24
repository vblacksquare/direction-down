extends TrailerShot
## Finds places for the shots: takes the pictures named in $SCOUT (JSON: a list of {"name", "from", "to", "fov", "clear", "ortho"},
## metres; a height given as "+3" is over the ground) into $TRAILER_OUT.

var _list: Array = []
var _wait := 0


func _init() -> void:
	preroll = 0.0
	length = 60.0


func film_begin(w: World) -> void:
	_list = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("SCOUT")))
	for n: Node in w.level.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = n
		var box := m.global_transform * m.get_aabb()
		if box.size.y > 25.0 and box.size.x < 60.0 and absf(box.get_center().x) < 220.0 and absf(box.get_center().z) < 220.0:
			print("[tall] %s %s" % [m.name, box])
	print("[boss point] ", w.boss_view.point())


func _point(w: World, p: Array) -> Vector3:
	var y: float = w.level.height_at(p[0], p[2]) + float(p[1].substr(1)) if p[1] is String else float(p[1])
	return Vector3(p[0], y, p[2])


func film(w: World, _t: float, _delta: float) -> void:
	if _list.is_empty():
		return
	var c: Dictionary = _list[0]
	var cam: Camera3D = stage.cam
	if _wait == 0:
		if c.get("ortho", 0.0) > 0.0:
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = c.ortho
			cam.global_transform = Transform3D(Basis.IDENTITY, _point(w, c.from)).looking_at(_point(w, c.to), Vector3.FORWARD)
		else:
			cam.projection = Camera3D.PROJECTION_PERSPECTIVE
			aim(_point(w, c.from), _point(w, c.to), c.get("fov", 60.0))
		w.level.fill_scatter(cam.global_position)
	_wait += 1
	if _wait == 20:
		_wait = 0
		var picture := cam.get_viewport().get_texture().get_image()
		picture.resize(960, 540)
		picture.save_jpg(OS.get_environment("TRAILER_OUT").path_join(c.name + ".jpg"), 0.88)
		_list.pop_front()
