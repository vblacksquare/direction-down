class_name SpectatorPanel
extends InkPanel
## HUD while the local player is not alive: why, who is watched, and how to switch. The rest of the HUD is the watched
## player's meanwhile (Hud.seen_player): their health, purse, cards and abilities.

var _title: Label
var _watched: Label
var _hint: Label
var _box: VBoxContainer
## Who was last announced to the mods: [shown, the watched player or null].
var _told: Array = [false, null]


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right"]:
		add_theme_constant_override("margin_" + side, 36)
	add_theme_constant_override("margin_top", 2)
	add_theme_constant_override("margin_bottom", 8)
	cut = Vector2(14, 14)
	seed = 7
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -1)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_box = box
	_title = _line(box, HudStyle.caption(18, UiStyle.dim))
	_watched = _line(box, HudStyle.caption(26))
	_hint = _line(box, HudStyle.caption(14, UiStyle.dim))
	visible = false


func update(world: World) -> void:
	var me := world.local_player
	visible = me != null and not me.alive and not world.run_over
	if not visible:
		_told = [false, null]
		return
	# Death itself is loud; being brought back or only watching is not.
	var fallen: bool = me.revive_progress <= 0.0 and not me.waiting
	_title.add_theme_font_size_override("font_size", 32 if fallen else 19)
	_title.add_theme_color_override("font_color", UiStyle.blood if fallen else UiStyle.dim)
	if me.revive_progress > 0.0:
		_title.text = (tr("HUD_BEING_REVIVED") % roundi(me.revive_progress * 100.0)).to_upper()
	else:
		_title.text = tr("HUD_WAITING" if me.waiting else "HUD_YOU_DIED").to_upper()
	var p: Player = world.spectator.target() if world.spectator else null
	if _told != [true, p]:
		_told = [true, p]
		Hooks.emit("spectator.changed", {"world": world, "panel": self, "box": _box, "player": p})
	for c: Control in [_watched, _hint]:
		c.visible = p != null
	if p == null:
		return
	_watched.text = (tr("HUD_WATCHING") % p.player_name).to_upper()
	var hint := tr("HUD_SPECTATE_HINT") if not Gamepad.active else tr("PAD_SPECTATE_HINT") % [
		PadGlyphs.button(JOY_BUTTON_LEFT_SHOULDER), PadGlyphs.button(JOY_BUTTON_RIGHT_SHOULDER)]
	_hint.text = hint.to_upper()


func _line(box: VBoxContainer, label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	return label
