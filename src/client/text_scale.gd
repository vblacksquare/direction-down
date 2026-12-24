class_name TextScale
extends Node
## Settings.text_scale: scales every font size. The theme's own sizes go through px() (UiTheme); sizes set on a
## single control or a Label3D, the mods' too, are caught as the node enters the tree. Custom drawing uses px().

const KEYS: PackedStringArray = ["font_size", "normal_font_size", "bold_font_size", "italics_font_size",
	"bold_italics_font_size", "mono_font_size"]

static var instance: TextScale


static func factor() -> float:
	return float(Settings.values.text_scale)


## A font size of `n` pixels as the player wants it.
static func px(n: float) -> int:
	return maxi(1, roundi(n * factor()))


## Sets a size that changes after the control is made (a layout that fits itself to the canvas): `base` as if the text
## were not scaled, so the scaling is never applied twice.
static func set_size(control: Control, base: float, key: String = "font_size") -> void:
	var size := px(roundf(base))
	control.set_meta("_text_" + key, Vector2i(roundi(base), size))
	control.add_theme_font_size_override(key, size)


static func ensure_added(parent: Node) -> TextScale:
	if instance == null or not is_instance_valid(instance):
		instance = TextScale.new()
		instance.name = "TextScale"
		parent.add_child(instance)
	return instance


## After the setting has changed: the theme and everything on screen anew.
static func refresh() -> void:
	if UiTheme.installed:
		UiTheme.apply()
	if instance and is_instance_valid(instance) and instance.is_inside_tree():
		instance._walk(instance.get_tree().root)


func _ready() -> void:
	get_tree().node_added.connect(_added)
	_walk(get_tree().root)


func _walk(node: Node) -> void:
	_scale(node)
	for child in node.get_children(true):
		_walk(child)


func _added(node: Node) -> void:
	if node is Control or node is Label3D:
		# Once it is set up: overrides are often set after the node is added.
		_scale.call_deferred(node)


func _scale(node: Variant) -> void:
	if not is_instance_valid(node):
		return
	if node is Label3D:
		var label: Label3D = node
		var size := _scaled(label, "font_size", label.font_size)
		if size != label.font_size:
			label.font_size = size
	elif node is Control:
		var control: Control = node
		for key in KEYS:
			if control.has_theme_font_size_override(key):
				var now := control.get_theme_font_size(key)
				var size := _scaled(control, key, now)
				if size != now:
					control.add_theme_font_size_override(key, size)


## The size to have now, remembering the one that was asked for: a size set anew since is a new one to scale.
func _scaled(node: Node, key: String, now: int) -> int:
	var meta := "_text_" + key
	var base := now
	if node.has_meta(meta):
		var kept: Vector2i = node.get_meta(meta)
		if now == kept.y:
			base = kept.x
	var size := px(base)
	node.set_meta(meta, Vector2i(base, size))
	return size
