class_name ItemBrowser
extends Modal
## The item browser: the packs on the left, the chosen pack's cards by rarity in the middle, the chosen card in
## full on the right. Built from the content definitions, so packs, rarities and items of mods show up by
## themselves; mods add to a card's page through "items.page". Every item is shown in full, found before or not:
## what the profile has found is on the statistics page.

const PAGE_WIDTH := 1060.0
const PACKS_WIDTH := 236.0
const DETAILS_WIDTH := 296.0
const GAP := 22
## Side of the picture on the card's own page.
const PICTURE := 136.0
## A canvas lower than this (a large interface on a small window) gets smaller cards, pictures and names, so that
## more than one of each is seen at once.
const LOW_CANVAS := 560.0

## The packs this player has no cards from, for the chances shown: a match's menu gives those the server holds for its
## player, anywhere else they are those the profile keeps.
var left_out: Variant = null
var _pack := ""
var _item := ""
var _small := false
var _pack_cards: Dictionary = {}  # pack id -> PackCard
var _item_cards: Dictionary = {}  # item id -> ItemCard, of the pack shown
var _cards: VBoxContainer
var _cards_scroll: ScrollContainer
var _details: VBoxContainer
var _details_scroll: ScrollContainer


func _ready() -> void:
	_fill()
	Relang.watch(self, _retext)


## The language changed: the page is built anew on the same pack and card.
func _retext() -> void:
	var pack := _pack
	var item := _item
	Modal.clear(self)
	_pack_cards.clear()
	_item_cards.clear()
	_fill()
	if _pack_cards.has(pack):
		show_pack(pack)
		if _item_cards.has(item):
			show_item(item)


func _fill() -> void:
	build("ITEMS_TITLE", PAGE_WIDTH, false)
	add_button("ITEMS_BACK", queue_free)
	var row := HBoxContainer.new()
	row.name = "Columns"
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", GAP)
	body.add_child(row)
	var canvas := get_viewport_rect().size.x
	_small = get_viewport_rect().size.y < LOW_CANVAS
	var packs := _column(row, "Packs", minf(PACKS_WIDTH, canvas * (0.18 if _small else 0.24)), 10)
	_cards = _column(row, "Cards", 0.0, 10)
	_cards_scroll = _cards.get_parent()
	_details = _column(row, "Details", minf(DETAILS_WIDTH, canvas * (0.27 if _small else 0.3)), 8)
	_details_scroll = _details.get_parent()
	for pack: PackDef in Content.packs.values():
		var items := items_of(pack.id)
		if items.is_empty():
			continue
		var card := PackCard.new(pack, items, _small, chance(pack.id, _left_out()))
		card.set_meta(Sfx.CLICK_META, "ui_card")
		card.pressed.connect(show_pack.bind(pack.id))
		_pack_cards[pack.id] = card
		packs.add_child(card)
	if not _pack_cards.is_empty():
		show_pack(_pack_cards.keys()[0])
		(_pack_cards[_pack] as Button).grab_focus.call_deferred()


func pad_focus() -> Control:
	return _pack_cards.get(_pack)


## Gamepad LB and RB: the pack before and after, on its first card.
func pad_tab(step: int) -> void:
	var ids: Array = _pack_cards.keys()
	if ids.is_empty():
		return
	show_pack(ids[posmod(ids.find(_pack) + step, ids.size())])
	var card: Control = _item_cards.get(_item)
	if card:
		card.grab_focus()
		_cards_scroll.ensure_control_visible.call_deferred(card)


func _left_out() -> Array:
	return left_out if left_out != null else Profile.data.packs_off


## The cards of a pack the player may see (not the archived ones), the rarities in the order they were registered in.
static func items_of(pack_id: String) -> Array:
	var out: Array = []
	for rarity: String in Content.rarities:
		out.append_array(Content.items_of_rarity(rarity).filter(func(d: ItemDef) -> bool: return d.pack == pack_id and not d.archived))
	return out


func show_pack(id: String) -> void:
	_pack = id
	for other: String in _pack_cards:
		(_pack_cards[other] as PackCard).set_chosen(other == id)
	Modal.clear(_cards)
	_item_cards.clear()
	_cards_scroll.scroll_vertical = 0
	var pack: PackDef = Content.packs[id]
	_cards.add_child(_wrapped(UiTheme.heading(Describe.label(pack.name_key, id), 24 if _small else 32)))
	var about := tr(pack.desc_key)
	if about != pack.desc_key:
		_cards.add_child(_text(about))
	var flow: HFlowContainer
	var rarity := ""
	var items := items_of(id)
	for def: ItemDef in items:
		if flow == null or def.rarity != rarity:
			rarity = def.rarity
			_cards.add_child(_rarity_heading(rarity, items))
			flow = HFlowContainer.new()
			flow.add_theme_constant_override("h_separation", 10)
			flow.add_theme_constant_override("v_separation", 10)
			_cards.add_child(flow)
		var card := ItemCard.new(def, _small)
		card.set_meta(Sfx.CLICK_META, "ui_card")
		card.pressed.connect(show_item.bind(def.id))
		card.focus_entered.connect(show_item.bind(def.id))
		_item_cards[def.id] = card
		flow.add_child(card)
	show_item((items[0] as ItemDef).id)


func show_item(id: String) -> void:
	_item = id
	for other: String in _item_cards:
		(_item_cards[other] as ItemCard).set_chosen(other == id)
	Modal.clear(_details)
	_details_scroll.scroll_vertical = 0
	var def: ItemDef = Content.items[id]
	var color := Content.rarity_color(def.rarity)
	var pack: PackDef = Content.packs.get(def.pack)
	var side := PICTURE * (0.6 if _small else 1.0)
	var picture := Plate.new(pack.color if pack else UiStyle.bone, side)
	picture.add_child(HudWidgets.ItemIcon.new(def, 1, side))
	_details.add_child(picture)
	_details.add_child(_wrapped(UiTheme.heading(Describe.label(def.name_key, id), 24 if _small else 34)))
	var kind := HudStyle.label(15, 600, color)
	kind.text = "%s · %s" % [Content.rarity_name(def.rarity), Content.pack_name(def)]
	_details.add_child(_wrapped(kind))
	var rule := UiTheme.rule()
	rule.color = Color(color, 0.7)
	_details.add_child(rule)
	var ability: AbilityDef = Content.abilities.get(def.ability)
	if ability:
		_details.add_child(_text(Describe.ability(ability, 1), UiStyle.text_dim))
	_details.add_child(_rich(Describe.item(def, 1)))
	if def.duplicates != "":
		var grows := Describe.ability_upgrades(ability, {def.id: 1}) if ability else Describe.skill_upgrades(def, 1)
		if not grows.is_empty():
			_details.add_child(_text(tr("ITEMS_GROWS"), UiStyle.spirit))
			_details.add_child(_rich("\n".join(grows)))
	for line in sources(def, _left_out()):
		_details.add_child(_text(line, UiStyle.text_dim))
	Hooks.emit("items.page", {"screen": self, "item": def, "known": true, "box": _details})


## Where the item comes from, a line for each way.
static func sources(def: ItemDef, without: Array = []) -> PackedStringArray:
	var out: PackedStringArray = []
	if def.innate:
		out.append(Describe.t("ITEMS_FROM_EVERYONE"))
	else:
		var names: PackedStringArray = []
		for c: CharacterDef in Content.characters.values():
			if c.selectable and c.items.has(def.id):
				names.append(Describe.label(c.name_key, c.id))
		if not names.is_empty():
			out.append(Describe.t("ITEMS_FROM_CHARACTERS").format([", ".join(names)]))
	if def.chest_allowed and Achievements.is_open("item", def.id) and chance(def.pack, without) > 0.0:
		out.append(Describe.t("ITEMS_FROM_CHESTS"))
	elif def.duplicates != "" and chance(def.pack, without) > 0.0:
		out.append(Describe.t("ITEMS_FROM_DUPLICATES").format([Content.rarity_name(def.duplicates)]))
	for giver: AchievementDef in Unlocks.givers("item", def.id):
		if not Achievements.earned(giver.id):
			out.append(Describe.t("ITEMS_FROM_ACHIEVEMENT") % Describe.label(giver.desc_key, giver.id))
	if def.enemy_allowed:
		out.append(Describe.t("ITEMS_FROM_ENEMIES"))
	return out


## How often a chest gives an item of this pack, percent, to a player who leaves out the packs `without`.
static func chance(pack_id: String, without: Array = []) -> float:
	var weights := Content.pack_weights(without)
	# A pack none of whose cards is open yet weighs nothing.
	for id: String in weights:
		var cards := items_of(id)
		if not cards.is_empty() and cards.all(func(d: ItemDef) -> bool: return not Achievements.is_open("item", d.id)):
			weights[id] = 0.0
	var total := 0.0
	for id: String in weights:
		total += weights[id]
	return 100.0 * float(weights.get(pack_id, 0.0)) / total if total > 0.0 else 0.0


## A scrolling column of the page; `width` 0 takes what the others leave.
func _column(parent: Control, id: String, width: float, separation: int) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = id
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.custom_minimum_size = Vector2(width, 0)
	if width == 0.0:
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", separation)
	scroll.add_child(box)
	return box


func _rarity_heading(rarity: String, items: Array) -> Label:
	var of_it := items.filter(func(d: ItemDef) -> bool: return d.rarity == rarity)
	var label := HudStyle.caption(22, Content.rarity_color(rarity))
	label.text = "%s  %d" % [Content.rarity_name(rarity).to_upper(), of_it.size()]
	return label


func _text(text: String, color: Color = UiStyle.text) -> Label:
	var label := HudStyle.label(16, 400, color)
	label.text = text
	return _wrapped(label)


func _wrapped(label: Label) -> Label:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _rich(bbcode: String) -> RichTextLabel:
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.scroll_active = false
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_font_size_override("normal_font_size", 17)
	text.add_theme_font_size_override("italics_font_size", 16)
	text.add_theme_constant_override("line_separation", 3)
	text.text = bbcode.replace("[i]", "\n[i][color=#ffffff80]").replace("[/i]", "[/color][/i]").strip_edges()
	return text


## Behind the card's large picture: a torn plate and a glow of its pack's colour.
class Plate:
	extends CenterContainer

	var color: Color

	func _init(p_color: Color, side: float) -> void:
		color = p_color
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.y = side + (36.0 if side >= ItemBrowser.PICTURE else 24.0)

	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, size)
		Ink.paint_slab(get_canvas_item(), box, Color(color, 0.16), Vector2(10, 10), 4.0, 6)
		var reach := minf(size.x, size.y) * 0.62
		for i in 6:
			draw_circle(size * 0.5, reach * (1.0 - i * 0.12), Color(color, 0.045), true, -1.0, true)
		Ink.paint_stroke(get_canvas_item(), Rect2(14.0, size.y - 8.0, size.x - 28.0, 5.0), color)


## A pack: its name, how many cards it has and its chance, under its picture (icons/pack_<id>.png of its mod). One
## without a picture shows three of its cards held like a hand.
class PackCard:
	extends Button

	const HEIGHT := 184.0
	const PICTURE := 84.0
	const SMALL_HEIGHT := 104.0
	const SMALL_PICTURE := 44.0
	const FAN := 58.0

	var pack: PackDef
	var _chosen := false

	## `share`: its chance in a chest, percent.
	func _init(p_pack: PackDef, items: Array, small: bool = false, share: float = 0.0) -> void:
		pack = p_pack
		UiTheme.card(self)
		custom_minimum_size = Vector2(0, SMALL_HEIGHT if small else HEIGHT)
		var tex := HudStyle.icon(pack.mod_id, "pack_" + pack.id)
		if tex:
			add_child(_picture(tex, SMALL_PICTURE if small else PICTURE))
		elif not small:
			_hold_hand(items)  # a low card has no room for it: the name says enough
		var box := VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", -1)
		box.alignment = BoxContainer.ALIGNMENT_END
		add_child(box)
		box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		box.offset_left = 18.0
		box.offset_right = -12.0
		box.offset_bottom = -12.0
		var title := HudStyle.caption(16 if small else 19, pack.color)
		title.text = Describe.label(pack.name_key, pack.id).to_upper()
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		# No closer lines and no ellipsis: either leaves a two word name with its second word cut off.
		title.add_theme_constant_override("line_spacing", 0)
		box.add_child(title)
		var count := HudStyle.label(14, 400, UiStyle.dim)
		count.text = Describe.t("ITEMS_COUNT").format([items.size()])
		box.add_child(count)
		var odds := HudStyle.label(14, 400, UiStyle.dim)
		odds.visible = not small
		odds.text = Describe.t("ITEMS_PACK_CHANCE").format([Describe.number(snappedf(share, 0.1))]) if share > 0.0 \
			else Describe.t("ITEMS_PACK_NEVER")
		box.add_child(odds)

	func _picture(tex: Texture2D, side: float) -> TextureRect:
		var picture := TextureRect.new()
		picture.name = "Picture"
		picture.texture = tex
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# A sign (.svg) is white and takes the pack's colour.
		if not HudStyle.is_picture(tex):
			picture.modulate = pack.color
		picture.set_anchors_preset(Control.PRESET_CENTER_TOP)
		picture.offset_left = -side * 0.5
		picture.offset_right = side * 0.5
		picture.offset_top = 7.0
		picture.offset_bottom = 7.0 + side
		return picture

	## The rarest cards: the last in the pack's order.
	func _hold_hand(items: Array) -> void:
		var hand: Array = items.slice(-3)
		for i in hand.size():
			var at := i - (hand.size() - 1) * 0.5
			var icon := HudWidgets.ItemIcon.new(hand[i], 1, FAN)
			icon.pivot_offset = Vector2(FAN * 0.5, FAN * 1.6)
			icon.rotation = at * 0.2
			icon.position = Vector2(PACKS_WIDTH * 0.5 - FAN * 0.5 + at * 40.0, 13.0)
			add_child(icon)

	func set_chosen(on: bool) -> void:
		_chosen = on
		queue_redraw()

	func _draw() -> void:
		if _chosen:
			Ink.paint_slab(get_canvas_item(), Rect2(0, 10, 6, size.y - 20), pack.color, Vector2.ZERO, 1.5, 2)


## A card of the grid: the picture over its name. Rises a little under the mouse.
class ItemCard:
	extends Button

	const SIZE := Vector2(104, 126)
	const SIDE := 72.0
	const SMALL_SIZE := Vector2(88, 108)
	const SMALL_SIDE := 56.0
	const RISE := 1.06

	var _color: Color
	var _chosen := false
	var _tween: Tween

	func _init(def: ItemDef, small: bool = false) -> void:
		var card := SMALL_SIZE if small else SIZE
		var side := SMALL_SIDE if small else SIDE
		UiTheme.card(self)
		custom_minimum_size = card
		pivot_offset = card * 0.5
		_color = Content.rarity_color(def.rarity)
		var icon := HudWidgets.ItemIcon.new(def, 1, side)
		icon.position = Vector2((card.x - side) * 0.5, 9.0)
		add_child(icon)
		var title := HudStyle.label(12 if small else 14, 600, UiStyle.bone)
		title.text = Describe.label(def.name_key, def.id)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.max_lines_visible = 2
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title.add_theme_constant_override("line_spacing", -2)
		var edge := 3.0 if small else 5.0
		title.position = Vector2(edge, side + 12.0)
		title.size = Vector2(card.x - 2.0 * edge, 38)
		add_child(title)
		mouse_entered.connect(_rise.bind(RISE))
		mouse_exited.connect(_rise.bind(1.0))

	func set_chosen(on: bool) -> void:
		_chosen = on
		queue_redraw()

	func _rise(to: float) -> void:
		z_index = 1 if to > 1.0 else 0
		if _tween:
			_tween.kill()
		if not Settings.values.menu_motion:
			scale = Vector2(to, to)
			return
		_tween = create_tween()
		_tween.tween_property(self, "scale", Vector2(to, to), 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

	func _draw() -> void:
		if _chosen:
			Ink.paint_stroke(get_canvas_item(), Rect2(4, size.y - 5, size.x - 10, 6), _color)
