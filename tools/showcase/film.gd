extends Node
## The one camera of the showcase film and what lies over the picture: the fades and the title.
## KEYS is the flight; the camera passes through every key on a smooth curve and never cuts.

## Each key: [time, what it hangs on, place, what it looks at, the point there, field of view].
## "hero": metres right of, above and ahead of the hero on his first way (HEADING), the camera goes along with
## him; "face": the same from the front of his face; "with": metres (x, y, z) off him, who fights;
## "world": x, metres above GROUND, z.
const HEADING := Vector2(-60, -36)
const KEYS := [
	[-4.0, "face", Vector3(0.03, -0.06, 0.13), "face", Vector3(0.0, -0.05, -0.1), 34.0],
	[0.6, "face", Vector3(0.03, -0.06, 0.15), "face", Vector3(0.0, -0.05, -0.1), 34.0],
	[2.2, "face", Vector3(0.12, 0.0, 0.62), "face", Vector3(0.0, -0.03, -0.1), 36.0],
	[4.2, "hero", Vector3(1.4, 1.5, 3.0), "hero", Vector3(0.3, 1.2, 0.0), 44.0],
	[6.0, "hero", Vector3(3.4, 1.0, 6.4), "hero", Vector3(1.0, 1.1, -0.8), 48.0],
	[7.2, "hero", Vector3(4.2, 0.8, 6.0), "hero", Vector3(0.6, 1.1, 0.0), 50.0],
	[8.4, "hero", Vector3(3.8, 0.65, 3.2), "hero", Vector3(0.0, 0.75, 0.6), 46.0],
	[9.6, "hero", Vector3(3.1, 0.75, 1.7), "hero", Vector3(0.0, 0.55, 0.2), 46.0],
	[10.8, "hero", Vector3(4.0, 1.5, -0.6), "hero", Vector3(0.0, 0.8, 1.6), 52.0],
	[13.0, "hero", Vector3(5.5, 5.0, -7.0), "hero", Vector3(0.0, 1.0, 7.0), 58.0],
	[15.4, "hero", Vector3(2.5, 9.0, -12.0), "hero", Vector3(1.0, 1.0, 11.0), 60.0],
	[17.8, "hero", Vector3(3.0, 11.0, -11.0), "hero", Vector3(4.0, 2.0, 14.0), 60.0],
	[19.8, "world", Vector3(-100.5, 19.0, -78.0), "world", Vector3(-110.0, 13.0, -122.0), 62.0],
	[21.1, "world", Vector3(-109.0, 17.5, -98.0), "world", Vector3(-111.0, 11.0, -135.0), 66.0],
	[22.0, "world", Vector3(-110.5, 14.5, -112.0), "world", Vector3(-120.0, 7.0, -134.0), 68.0],
	[22.9, "world", Vector3(-113.5, 6.5, -121.5), "world", Vector3(-129.0, 4.0, -118.0), 64.0],
	[23.7, "world", Vector3(-113.0, 2.0, -121.5), "world", Vector3(-112.0, 3.0, -104.0), 60.0],
	[24.5, "world", Vector3(-112.6, 1.2, -121.0), "world", Vector3(-109.5, 2.2, -110.0), 58.0],
	[26.0, "with", Vector3(-2.8, 1.3, -4.6), "with", Vector3(0.0, 1.1, 0.0), 54.0],
	[28.0, "with", Vector3(-4.9, 1.5, -2.2), "with", Vector3(0.0, 1.1, 0.0), 52.0],
	[31.0, "with", Vector3(-1.2, 1.1, -5.2), "with", Vector3(0.0, 1.2, 0.0), 54.0],
	[34.0, "with", Vector3(4.4, 1.7, -3.4), "with", Vector3(0.0, 1.1, 0.0), 52.0],
	[37.0, "with", Vector3(5.2, 2.0, 1.8), "with", Vector3(0.0, 1.1, 0.0), 56.0],
	[40.5, "with", Vector3(1.0, 2.2, 4.5), "with", Vector3(0.0, 1.4, 0.0), 62.0],
	[50.0, "world", Vector3(-108.0, 7.0, -141.0), "world", Vector3(-116.0, 1.0, -125.0), 62.0],
	[53.0, "world", Vector3(-113.0, 9.5, -142.0), "world", Vector3(-126.0, 2.0, -118.0), 62.0],
	[56.0, "world", Vector3(-122.0, 6.5, -135.0), "world", Vector3(-129.0, 3.0, -113.0), 58.0],
	[59.5, "world", Vector3(-129.0, 3.0, -124.0), "world", Vector3(-129.0, 3.4, -112.5), 56.0],
	[63.0, "world", Vector3(-123.6, 3.4, -118.0), "world", Vector3(-127.5, 3.0, -112.8), 56.0],
	[66.5, "world", Vector3(-120.8, 5.5, -112.5), "world", Vector3(-127.0, 4.6, -111.5), 60.0],
	[70.0, "world", Vector3(-121.0, 12.0, -120.5), "world", Vector3(-129.0, 3.0, -112.0), 60.0],
	[74.0, "world", Vector3(-116.0, 25.0, -134.0), "world", Vector3(-128.0, 2.0, -114.0), 62.0],
	[77.5, "world", Vector3(-103.0, 32.0, -146.0), "world", Vector3(-126.0, 12.0, -117.0), 60.0],
	[81.0, "world", Vector3(-92.5, 30.5, -151.0), "world", Vector3(-123.0, 36.0, -121.0), 60.0],
	[84.0, "world", Vector3(-89.0, 28.0, -152.5), "world", Vector3(-124.0, 45.0, -121.0), 62.0],
	[90.5, "world", Vector3(-85.0, 25.5, -154.5), "world", Vector3(-120.0, 45.0, -123.0), 58.0],
]
## The player's own camera (and the HUD) takes over in between: fade in, on, fade out, off.
const PLAY := [40.0, 42.5, 47.6, 50.6]
const TITLE_AT := 82.5
## World keys count their height from here: the ground round the gate.
const GROUND := -0.8

var cam: Camera3D
## What carries the camera, eased points: [where it is, how fast it goes, how hard it is pulled along].
var _anchors := {"hero": [Vector3.ZERO, Vector3.ZERO, 14.0], "face": [Vector3.ZERO, Vector3.ZERO, 6.0],
	"with": [Vector3.ZERO, Vector3.ZERO, 3.5]}
## The player's camera is turned this far from the film's, radians, not wrapped.
var _apart := 0.0
var _black: ColorRect
var _title: Control
var _log := Net.has_arg("log-hero")
var _started := false


func _ready() -> void:
	process_priority = 1000


func _process(delta: float) -> void:
	var w := Showcase.world()
	if w == null or w.local_player == null or Showcase.tick < 0:
		return
	var hero := w.local_player
	var t := Showcase.show_time()
	if _log:
		_print_hero(w, hero, t)
		return
	if not _started:
		_start(w, hero)
	_follow(hero, delta)
	var play := smoothstep(PLAY[0], PLAY[1], t) * (1.0 - smoothstep(PLAY[2], PLAY[3], t))
	_fly(w, hero, t, play)
	w.hud.get_child(0).modulate.a = smoothstep(0.6, 1.0, play)
	w.hud.visible = play > 0.6
	Settings.values.damage_numbers = play > 0.5
	# Price tags belong to the game's view: the film's camera passes close by them.
	for c: Dictionary in w.chests.values():
		for tag: Node in c.node.find_children("*", "Label3D", true, false):
			tag.visible = play > 0.5 and not c.opened
	_black.color.a = maxf(1.0 - smoothstep(0.0, 1.4, t), smoothstep(Showcase.LENGTH - 1.6, Showcase.LENGTH - 0.1, t))
	_title.modulate.a = smoothstep(TITLE_AT, TITLE_AT + 1.6, t)
	_title.scale = Vector2.ONE * lerpf(1.0, 1.04, inverse_lerp(TITLE_AT, Showcase.LENGTH, maxf(t, TITLE_AT)))
	if Showcase.tick == Showcase.PREROLL:
		print("[film] starts at movie frame %d" % Engine.get_process_frames())


func _start(w: World, hero: Player) -> void:
	_started = true
	# The interface is laid out for this height and scaled to the movie's.
	get_window().content_scale_size = Vector2i(1152, 648)
	cam = Camera3D.new()
	cam.near = 0.03
	cam.far = Level.CAMERA_FAR
	w.add_child(cam)
	cam.make_current()
	for on: String in _anchors:
		_anchors[on][0] = _carrier(on, hero)
	w.level.fill_scatter(hero.position)
	var over := CanvasLayer.new()
	over.layer = 50
	add_child(over)
	_title = VBoxContainer.new()
	_title.alignment = BoxContainer.ALIGNMENT_CENTER
	_title.add_theme_constant_override("separation", 0)
	over.add_child(_title)
	_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title.pivot_offset = Vector2(576, 324)
	_title.add_child(_line("DIRECTION DOWN", 118, Ink.BONE))
	_title.add_child(_line("КООПЕРАТИВНЫЙ РОУГЛАЙК", 30, Ink.SPIRIT))
	_black = ColorRect.new()
	_black.color = Color.BLACK
	over.add_child(_black)
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _line(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", HudStyle.display())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(Ink.INK, 0.45))
	l.add_theme_constant_override("shadow_outline_size", 12)
	return l


func _carrier(on: String, hero: Player) -> Vector3:
	if on == "face":
		var sk := hero._skeleton
		var bone := sk.find_bone("head")
		return sk.global_transform * (sk.get_bone_global_pose(bone) * sk.get_bone_global_rest(bone).affine_inverse() * FaceSteam.FACE_FRONT)
	return hero.visual.global_position


## Eases the carriers after the hero, so his starts, blows and dashes don't jerk the camera.
func _follow(hero: Player, delta: float) -> void:
	for on: String in _anchors:
		var a: Array = _anchors[on]
		var to := _carrier(on, hero)
		if to.distance_to(a[0]) > 12.0:
			a[0] = to
			a[1] = Vector3.ZERO
		a[1] += ((to - a[0]) * a[2] * a[2] - a[1] * 2.0 * a[2]) * delta
		a[0] += a[1] * delta


## One smooth curve through the keys, turned into the player's own camera by `play`.
func _fly(w: World, hero: Player, t: float, play: float) -> void:
	var i := 0
	while i < KEYS.size() - 2 and t >= KEYS[i + 1][0]:
		i += 1
	var near: Array = []
	for k in range(i - 1, i + 3):
		near.append(KEYS[clampi(k, 0, KEYS.size() - 1)])
	var at: Vector3 = _curve(near, t, func(k: Array) -> Variant: return _place(k[1], k[2]))
	var look: Vector3 = _curve(near, t, func(k: Array) -> Variant: return _place(k[3], k[4]))
	var fov: float = _curve(near, t, func(k: Array) -> Variant: return k[5])
	at.y = maxf(at.y, w.level.height_at(at.x, at.z) + 0.35)
	var pose := Transform3D(Basis.IDENTITY, at).looking_at(look)
	if play > 0.0:
		var own := hero.camera.global_transform
		var ours := pose.basis.get_euler()
		var theirs := own.basis.get_euler()
		# Followed from frame to frame, never taken anew the short way round: with the two looking opposite
		# ways that way flips from one side to the other, which would be a cut.
		_apart += angle_difference(_apart, theirs.y - ours.y)
		pose = Transform3D(Basis.from_euler(Vector3(lerpf(ours.x, theirs.x, play), ours.y + _apart * play, theirs.z * play)),
			pose.origin.lerp(own.origin, play))
		fov = lerpf(fov, hero.camera.fov, play)
	# A breath of a hand-held camera.
	var sway := 0.0035 * smoothstep(3.0, 7.0, t) * (1.0 - play)
	pose.basis *= Basis.from_euler(Vector3(sin(t * 0.9) + 0.5 * sin(t * 2.1), sin(t * 0.7 + 1.0) + 0.5 * sin(t * 1.7), 0.6 * sin(t * 0.6)) * sway)
	if Net.has_arg("log-camera") and Showcase.tick > 1:
		var moved := pose.origin.distance_to(cam.position) * 60.0
		var turned := rad_to_deg(pose.basis.get_rotation_quaternion().angle_to(cam.basis.get_rotation_quaternion())) * 60.0
		print("[camera] %.3f %.2f %.2f" % [t, moved, turned])
	cam.global_transform = pose
	cam.fov = fov


func _place(on: String, p: Vector3) -> Vector3:
	if on == "world":
		return Vector3(p.x, p.y + GROUND, p.z)
	if on == "with":
		return _anchors[on][0] + p
	var ahead := Vector3(HEADING.x, 0.0, HEADING.y).normalized()
	return _anchors[on][0] + ahead.cross(Vector3.UP) * p.x + Vector3.UP * p.y + ahead * p.z


## A cubic Hermite curve through keys 1 and 2 of four, its slopes from their neighbours.
static func _curve(k: Array, t: float, value: Callable) -> Variant:
	var t1: float = k[1][0]
	var t2: float = k[2][0]
	var h := t2 - t1
	var p1: Variant = value.call(k[1])
	var p2: Variant = value.call(k[2])
	if h <= 0.0:
		return p2
	var m1: Variant = (p2 - value.call(k[0])) / maxf(t2 - float(k[0][0]), 0.001) * h
	var m2: Variant = (value.call(k[3]) - p1) / maxf(float(k[3][0]) - t1, 0.001) * h
	if k[0][0] == t1:
		m1 = m1 * 0.0
	if k[3][0] == t2:
		m2 = m2 * 0.0
	var u := clampf((t - t1) / h, 0.0, 1.0)
	return p1 * (2.0 * u * u * u - 3.0 * u * u + 1.0) + m1 * (u * u * u - 2.0 * u * u + u) \
		+ p2 * (-2.0 * u * u * u + 3.0 * u * u) + m2 * (u * u * u - u * u)


## Rehearsals (--log-hero): where everybody is, twice a second.
func _print_hero(w: World, hero: Player, t: float) -> void:
	if Showcase.tick % 30 != 0:
		return
	var others := ""
	for p: Player in w.players.values():
		if p != hero:
			others += " (%.0f,%.0f)" % [p.position.x, p.position.z]
	print("[hero] %.1f %s v=%.1f slide=%s enemies=%d%s" % [t, hero.position.round(), Vector2(hero.velocity.x, hero.velocity.z).length(),
		hero.motor["slide_vel"] != Vector3.ZERO, w.enemy_view.cur.size(), others])
