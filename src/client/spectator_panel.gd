class_name SpectatorPanel
extends InkPanel
## HUD while the local player is not alive: why, who is watched and their health, and how to switch.

var _title: Label
var _watched: Label
var _health: Label
var _bar: HudWidgets.ThinBar
var _hint: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right"]:
		add_theme_constant_override("margin_" + side, 40)
	add_theme_constant_override("margin_top", 6)
	add_theme_constant_override("margin_bottom", 10)
	cut = Vector2(14, 14)
	seed = 7
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_title = _line(box, HudStyle.caption(18, HudStyle.DIM))
	_watched = _line(box, HudStyle.caption(30))
	_bar = HudWidgets.ThinBar.new(HudStyle.HP, 9)
	_bar.custom_minimum_size.x = 360
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_bar)
	_health = _line(box, HudStyle.caption(20))
	_hint = _line(box, HudStyle.caption(14, HudStyle.DIM))
	visible = false


func update(world: World) -> void:
	var me := world.local_player
	visible = me != null and not me.alive and not world.run_over
	if not visible:
		return
	if me.revive_progress > 0.0:
		_title.text = (tr("HUD_BEING_REVIVED") % roundi(me.revive_progress * 100.0)).to_upper()
	else:
		_title.text = tr("HUD_WAITING" if me.waiting else "HUD_YOU_DIED").to_upper()
	var p: Player = world.spectator.target() if world.spectator else null
	for c: Control in [_watched, _bar, _health, _hint]:
		c.visible = p != null
	if p == null:
		return
	var share: float = p.hp / maxf(p.stats.get("max_health", 100.0), 1.0)
	_watched.text = (tr("HUD_WATCHING") % p.player_name).to_upper()
	_bar.set_ratio(share)
	_bar.set_color(Ink.BLOOD if share < HudStyle.LOW_HP else HudStyle.HP)
	_health.text = TeammateInfo.status(p)
	_hint.text = tr("HUD_SPECTATE_HINT").to_upper()


func _line(box: VBoxContainer, label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	return label
