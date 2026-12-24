class_name MenuColumn
extends VBoxContainer
## The main menu's column of buttons. Every button is a child of its own, by name, as mods expect; the column only
## lays them out: buttons dressed as tiles (MenuTile) that follow one another share rows, and whatever room is left
## over goes above the child with the meta "foot", so that it and all after it stand at the foot of the slab.

const GAP := 6.0
## A name on a quarter of the width is not set smaller than this.
const SMALLEST_NAME := 13

## The sizes of a tile: [picture, name, fact, margin] (MenuTile.shape).
var tile_sizes: Array = [28, 16, 13, 6]


func _notification(what: int) -> void:
	# The plain column has placed the children already: this places them again, its own way.
	if what == NOTIFICATION_SORT_CHILDREN:
		_lay(true)


## The height of the column at this width, kept as its smallest.
func measure(width: float) -> float:
	var height := _lay(false, width)
	custom_minimum_size.y = height
	return height


func _lay(place: bool, width: float = 0.0) -> float:
	if width <= 0.0:
		width = size.x
	var rows: Array = []  # [height, [children], are tiles, how many fit across]
	var run: Array[Control] = []
	var gap := float(get_theme_constant("separation"))
	for child in get_children():
		var c := child as Control
		if c == null or not c.visible or c.is_set_as_top_level():
			continue
		if c.has_meta("tile"):
			run.append(c)
			continue
		_flush(rows, run, width)
		# A wrapped text is as high as its present width makes it: one that has not been laid out yet has no width at
		# all, and would claim a line for every letter.
		if not is_equal_approx(c.size.x, width):
			c.size.x = width
			c.update_minimum_size()
		rows.append([c.get_combined_minimum_size().y, [c], false, 1])
	_flush(rows, run, width)
	# What follows each row: rows of tiles stand as close to one another as the tiles in them.
	var total := 0.0
	for i in rows.size():
		var after := 0.0
		if i < rows.size() - 1:
			after = GAP if rows[i][2] and rows[i + 1][2] else gap
		rows[i].append(after)
		total += float(rows[i][0]) + after
	if not place:
		return total
	var spare := maxf(size.y - total, 0.0)
	var y := 0.0
	for row: Array in rows:
		var children: Array = row[1]
		if (children[0] as Control).has_meta("foot"):
			y += spare
			spare = 0.0
		var across: int = row[3]
		var each := (width - GAP * (across - 1)) / across
		for i in children.size():
			fit_child_in_rect(children[i], Rect2(i * (each + GAP), y, each, row[0]))
		y += float(row[0]) + float(row[4])
	return total


## Puts the tiles gathered so far into rows: four to a row with the pictures over the names, the names set a
## little smaller if the longest needs it, or two with the pictures beside them when even that is not enough.
func _flush(rows: Array, run: Array[Control], width: float) -> void:
	if run.is_empty():
		return
	var across := 4
	var room := (width - GAP * 3.0) / 4.0 - 4.0
	var widest := 0.0
	for c in run:
		var face: MenuTile = c.get_meta("tile")
		face.shape(true, tile_sizes)
		widest = maxf(widest, face.name_width())
	if widest > room:
		var smaller := floori(float(tile_sizes[1]) * room / widest)
		if smaller < SMALLEST_NAME:
			across = 2
		for c in run:
			var face: MenuTile = c.get_meta("tile")
			if across == 4:
				TextScale.set_size(face.name_label, smaller)
			else:
				face.shape(false, tile_sizes)
	for from in range(0, run.size(), across):
		var part: Array = run.slice(from, from + across)
		var tall := 0.0
		for c: Control in part:
			tall = maxf(tall, (c.get_meta("tile") as MenuTile).get_combined_minimum_size().y)
		rows.append([tall, part, true, across])
	run.clear()
