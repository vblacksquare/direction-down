class_name FlightBoard
extends Node3D
## Client: a board on the wall of the ship's compartment (ShipBayView): one player's run so far, drawn as a piece of the
## interface into a texture once, not every frame. Damage first, then what else they did, and what they carry.

## Metres on the wall, and pixels of the picture.
const SIZE := Vector2(3.1, 2.3)
const PIXELS := Vector2i(744, 552)
const PADDING := 26
## Frames in which a new picture settles (layout, then drawing).
const SETTLE := 3
## The ground of a board, and how bright the picture stands in the dim room.
const GROUND := Color(0.05, 0.068, 0.1)
const BRIGHT := 1.45
## Room for the items, pixels, and the sizes their icons may have: the biggest at which all fit.
const ITEMS_ROOM := Vector2(692, 136)
const ICON_SCALES: Array[float] = [1.7, 1.3, 1.0, 0.8, 0.65]

var _view: SubViewport
var _page: Control
var _frames := 0
## What show_player was last given.
var _entry: Dictionary = {}
var _own := false


func _init() -> void:
	_view = SubViewport.new()
	_view.size = PIXELS
	_view.disable_3d = true
	_view.gui_disable_input = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	var screen := MeshInstance3D.new()
	screen.name = "Screen"
	var quad := QuadMesh.new()
	quad.size = SIZE
	screen.mesh = quad
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _view.get_texture()
	m.albedo_color = Color(BRIGHT, BRIGHT, BRIGHT)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	screen.material_override = m
	add_child(screen)
	Relang.watch(self, func() -> void:
		if _page:
			show_player(_entry, _own))


## `entry`: one of RunStats.boards; `own`: this computer's player.
func show_player(entry: Dictionary, own: bool) -> void:
	_entry = entry
	_own = own
	if _page:
		_page.queue_free()
	_page = page(entry, own)
	_view.add_child(_page)
	_frames = SETTLE
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _process(_delta: float) -> void:
	if _frames > 0:
		_frames -= 1
		if _frames == 0:
			_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


## What the board shows, as a control of PIXELS.
static func page(entry: Dictionary, own: bool) -> Control:
	var out := PanelContainer.new()
	out.custom_minimum_size = PIXELS
	out.size = PIXELS
	var back := StyleBoxFlat.new()
	back.bg_color = GROUND
	back.set_content_margin_all(PADDING)
	out.add_theme_stylebox_override("panel", back)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	out.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	box.add_child(head)
	var title := HudStyle.caption(62, UiStyle.spirit if own else UiStyle.bone)
	title.name = "Player"
	title.text = str(entry.name).to_upper()
	title.clip_text = true
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var character: CharacterDef = Content.characters.get(entry.get("character", ""))
	if character:
		var who := HudStyle.caption(32, UiStyle.dim)
		who.text = Describe.label(character.name_key, character.id).to_upper()
		who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(who)

	var share := clampf(float(entry.get("share", 0.0)), 0.0, 1.0)
	var dealt := HBoxContainer.new()
	dealt.add_theme_constant_override("separation", 16)
	box.add_child(dealt)
	var damage := HudStyle.caption(108, UiStyle.bone)
	damage.name = "Damage"
	damage.text = spaced(int(entry.damage))
	dealt.add_child(damage)
	var about := VBoxContainer.new()
	about.add_theme_constant_override("separation", -2)
	about.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dealt.add_child(about)
	about.add_child(_text(Describe.t("RUN_DAMAGE"), 34, UiStyle.bone))
	about.add_child(_text(Describe.t("FLIGHT_BOARD_SHARE") % roundi(share * 100.0), 30, UiStyle.dim))
	var bar := HudWidgets.ThinBar.new(UiStyle.spirit if own else UiStyle.bone, 12)
	bar.set_ratio(share)
	box.add_child(bar)

	var numbers := HBoxContainer.new()
	numbers.add_theme_constant_override("separation", 0)
	box.add_child(numbers)
	for row: Array in [["RUN_KILLS", "kills"], ["FLIGHT_BOARD_TAKEN", "taken"], ["RUN_DEATHS", "deaths"],
			["FLIGHT_BOARD_PICKED", "picked"]]:
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", -6)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		numbers.add_child(cell)
		var value := HudStyle.caption(58)
		value.name = str(row[1]).to_pascal_case()
		value.text = spaced(int(entry[row[1]]))
		cell.add_child(value)
		cell.add_child(_text(Describe.t(row[0]), 26, UiStyle.dim))

	var best: Array = entry.best
	var best_def: ItemDef = Content.items.get(best[0]) if not best.is_empty() else null
	if best_def:
		var line := HudStyle.caption(32, Content.rarity_color(best_def.rarity))
		line.name = "Best"
		line.text = Describe.t("FLIGHT_BOARD_BEST") % [Describe.label(best_def.name_key, best_def.id), spaced(int(best[1]))]
		line.clip_text = true
		box.add_child(line)

	var items: Array = entry["items"]
	if items.is_empty():
		box.add_child(_text(Describe.t("FLIGHT_BOARD_NO_ITEMS"), 30, UiStyle.dim))
	else:
		box.add_child(_items(items, int(entry.more_items), ITEMS_ROOM - Vector2(0.0, 30.0 * entry.lines.size())))
	for line: Variant in entry.lines:
		var said := _text(Describe.t(line) if line is String else Describe.t(line[0]).format(line.slice(1)), 26, UiStyle.bone)
		said.clip_text = true
		box.add_child(said)
	return out


## The icons of the items in rows, as big as `room` lets them be; `more`: how many are not shown.
static func _items(items: Array, more: int, room: Vector2) -> Control:
	var out := Control.new()
	out.name = "Items"
	var places := items.size() + (1 if more > 0 else 0)
	var zoom := 1.0
	var across := 1
	for k in ICON_SCALES:
		zoom = k
		var cell := HudWidgets.ItemIcon.SIDE * k + 8.0
		across = maxi(int((room.x + 8.0) / cell), 1)
		if ceilf(float(places) / across) * cell <= room.y + 8.0:
			break
	var step := HudWidgets.ItemIcon.SIDE * zoom + 8.0
	for i in places:
		var c: Control
		if i < items.size():
			c = HudWidgets.ItemIcon.new(Content.items.get(items[i][0]), int(items[i][1]))
			c.scale = Vector2.ONE * zoom
		else:
			c = HudStyle.caption(roundi(30 * zoom), UiStyle.dim)
			(c as Label).text = "+%d" % more
		c.position = Vector2(i % across, i / across) * step
		out.add_child(c)
	out.custom_minimum_size = Vector2(0.0, ceilf(float(places) / across) * step)
	return out


## 1234567 -> "1 234 567".
static func spaced(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = " " + digits.right(3) + out
		digits = digits.left(-3)
	return ("-" if n < 0 else "") + digits + out


static func _text(text: String, font_size: int, color: Color) -> Label:
	var label := HudStyle.label(font_size, 400, color)
	label.text = text
	return label
