extends SceneTree
## Cuts a sheet of painted items (transparent background) into item icons: 256x256 PNGs, one per id.
## Ids go row by row, left to right. Faint specks the image generator leaves around the items are dropped.
##
## Usage: godot --headless --path . --script tools/icons/cut_sheet.gd -- SHEET COLUMNS ROWS OUT_DIR ID...

const SIDE := 256
const MARGIN := 8
## The sheet is searched for separate shapes in blocks of this many pixels.
const BLOCK := 4
const FAINT := 0.12
const SOLID := 0.5
const MIN_BLOCKS := 12


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 5:
		printerr("usage: cut_sheet.gd -- SHEET COLUMNS ROWS OUT_DIR ID...")
		quit(1)
		return
	var sheet := Image.load_from_file(args[0])
	if sheet == null:
		quit(1)
		return
	sheet.convert(Image.FORMAT_RGBA8)
	var grid := Vector2i(int(args[1]), int(args[2]))
	var ids := args.slice(4)
	var shapes := _shapes(sheet)
	for i in ids.size():
		var cell := Vector2i(i % grid.x, i / grid.x)
		var mine := shapes.filter(func(shape: Dictionary) -> bool: return _cell_of(shape, sheet, grid) == cell)
		if mine.is_empty():
			printerr("%s: nothing in cell %s" % [ids[i], cell])
			quit(1)
			return
		var icon := _cut(sheet, mine)
		var error := icon.save_png(args[3].path_join(ids[i] + ".png"))
		if error != OK:
			printerr("%s: not saved, error %d" % [ids[i], error])
			quit(1)
			return
		print("%s: %d shapes" % [ids[i], mine.size()])
	quit()


func _cell_of(shape: Dictionary, sheet: Image, grid: Vector2i) -> Vector2i:
	var center := Vector2((shape.rect as Rect2i).get_center() * BLOCK) / Vector2(sheet.get_size())
	return Vector2i(center * Vector2(grid))


## Connected shapes as {rect, blocks}, both in blocks; specks without a solid part are left out.
func _shapes(sheet: Image) -> Array[Dictionary]:
	var size := Vector2i(ceili(sheet.get_width() / float(BLOCK)), ceili(sheet.get_height() / float(BLOCK)))
	var alpha := PackedFloat32Array()
	alpha.resize(size.x * size.y)
	for y in sheet.get_height():
		for x in sheet.get_width():
			var at := (y / BLOCK) * size.x + x / BLOCK
			alpha[at] = maxf(alpha[at], sheet.get_pixel(x, y).a)
	var found: Array[Dictionary] = []
	for start in alpha.size():
		if alpha[start] <= FAINT:
			continue
		var peak := 0.0
		var blocks: Array[Vector2i] = []
		var rect := Rect2i(start % size.x, start / size.x, 1, 1)
		var queue: Array[Vector2i] = [rect.position]
		peak = alpha[start]
		alpha[start] = 0.0
		while not queue.is_empty():
			var block: Vector2i = queue.pop_back()
			blocks.append(block)
			rect = rect.merge(Rect2i(block, Vector2i.ONE))
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var next := block + Vector2i(dx, dy)
					if next.x < 0 or next.y < 0 or next.x >= size.x or next.y >= size.y:
						continue
					var at := next.y * size.x + next.x
					if alpha[at] > FAINT:
						peak = maxf(peak, alpha[at])
						alpha[at] = 0.0
						queue.append(next)
		if peak >= SOLID and blocks.size() >= MIN_BLOCKS:
			found.append({"rect": rect, "blocks": blocks})
	return found


func _cut(sheet: Image, shapes: Array) -> Image:
	var clean := Image.create_empty(sheet.get_width(), sheet.get_height(), false, Image.FORMAT_RGBA8)
	for shape: Dictionary in shapes:
		for block: Vector2i in shape.blocks:
			clean.blit_rect(sheet, Rect2i(block * BLOCK, Vector2i(BLOCK, BLOCK)), block * BLOCK)
	var used := clean.get_used_rect()
	var side := maxi(used.size.x, used.size.y)
	var square := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	square.blit_rect(clean, used, (Vector2i(side, side) - used.size) / 2)
	# Transparent pixels must not bleed their colour into the edge when the picture is scaled down.
	square.premultiply_alpha()
	square.resize(SIDE - 2 * MARGIN, SIDE - 2 * MARGIN, Image.INTERPOLATE_LANCZOS)
	var icon := Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	for y in square.get_height():
		for x in square.get_width():
			var c := square.get_pixel(x, y)
			if c.a > 0.004:
				icon.set_pixel(x + MARGIN, y + MARGIN, Color(minf(c.r / c.a, 1), minf(c.g / c.a, 1), minf(c.b / c.a, 1), c.a))
	return icon
