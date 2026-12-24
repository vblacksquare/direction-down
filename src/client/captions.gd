class_name Captions
extends VBoxContainer
## HUD: subtitles for the sounds that matter (SoundDef.subtitle), with where they come from. They show with the
## sound muted or missing too. Settings.subtitles turns them on. Hook "caption.show" {world, id, text, cancel}.

## Seconds a line stays after the last time its sound was heard.
const STAYS := 3.0
const MOST := 4
## From this far a sound is "far off", metres.
const FAR := 30.0

var world: World
## Lines at once: the HUD lowers it where there is no room for MOST.
var most := MOST
## Lines on screen, oldest first: {key, label, left}.
var _lines: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 2)


func _ready() -> void:
	Sfx.sounded.connect(_on_sounded)


## `at`: a Vector3, or null for a sound with no place.
func _on_sounded(def: SoundDef, at: Variant) -> void:
	if not Settings.values.subtitles or def.subtitle == "" or world == null:
		return
	var view := world.view_player()
	if view == null:
		return
	var where := ""
	if at != null:
		var to: Vector3 = at - view.position
		# Written as far as it is heard.
		if to.length() > def.max_distance:
			return
		where = direction(to, view.yaw)
	var text := Describe.t(def.subtitle)
	if where != "":
		text = Describe.t("CAPTION_FROM") % [text, where]
	if Hooks.has_handlers("caption.show"):
		var ctx := Hooks.emit("caption.show", {"world": world, "id": def.id, "text": text, "cancel": false})
		if ctx.cancel:
			return
		text = ctx.text
	# The same sound from the same side is one line, however many made it.
	var key := def.id + "|" + where
	for line: Dictionary in _lines:
		if line.key == key:
			line.left = STAYS
			return
	var label := HudStyle.label(17, 600, UiStyle.bone)
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(label)
	_lines.append({"key": key, "label": label, "left": STAYS})
	while _lines.size() > most:
		_drop(0)


## Where `to` (from the listener) lies for one looking along `yaw`: "" right under the listener.
static func direction(to: Vector3, yaw: float) -> String:
	var flat := Vector3(to.x, 0.0, to.z)
	if flat.length() < 2.0:
		return ""
	var ahead := PlayerMotor.aim_dir(yaw, 0.0)
	var right := ahead.cross(Vector3.UP)
	var angle := atan2(flat.dot(right), flat.dot(ahead))
	var key := "CAPTION_AHEAD"
	if absf(angle) > PI * 0.75:
		key = "CAPTION_BEHIND"
	elif absf(angle) > PI * 0.25:
		key = "CAPTION_RIGHT" if angle > 0.0 else "CAPTION_LEFT"
	var out := Describe.t(key)
	return out if flat.length() < FAR else Describe.t("CAPTION_FAR") % out


## Takes every line away: the words are of another language now.
func clear() -> void:
	for i in range(_lines.size() - 1, -1, -1):
		_drop(i)


## The lines on screen.
func texts() -> PackedStringArray:
	return PackedStringArray(_lines.map(func(l: Dictionary) -> String: return (l.label as Label).text))


func _process(delta: float) -> void:
	for i in range(_lines.size() - 1, -1, -1):
		_lines[i].left -= delta
		if _lines[i].left <= 0.0 or not Settings.values.subtitles:
			_drop(i)


func _drop(i: int) -> void:
	var label: Label = _lines[i].label
	_lines.remove_at(i)
	remove_child(label)
	label.queue_free()
