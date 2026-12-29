## No chest stands in a wall on the Barren Fields: the ground by every thin box of a piece is barred to them. The game
## asks only whether the middle of a chest is under something, and a wall is thinner than a chest.

## A box this thin and this high is a wall, and the middle of a chest keeps this far from it, metres.
const WALL_THIN := 0.8
const WALL_HIGH := 0.9
const CHEST_ROOM := 0.7


## Marks Layout.barred round the walls of the pieces placed; `pieces` is id -> LevelPieceDef.
static func keep_off_walls(layout: LevelGenerator.Layout, pieces: Dictionary) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	layout.barred.resize(n * n)
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece" or not pl.props or not pieces.has(pl.id):
			continue
		for b: Array in (pieces[pl.id] as LevelPieceDef).rotated_boxes(pl.rot):
			if minf(b[3], b[5]) > WALL_THIN or b[1] + b[4] * 0.5 < WALL_HIGH:
				continue
			var reach := Vector2(b[3], b[5]) * 0.5 + Vector2.ONE * (CHEST_ROOM + 0.5)  # a sample speaks for 1 x 1 m
			var at := Vector2(pl.center.x + b[0] + half, pl.center.z + b[2] + half)
			for j in range(maxi(ceili(at.y - reach.y), 0), mini(floori(at.y + reach.y), n - 1) + 1):
				for i in range(maxi(ceili(at.x - reach.x), 0), mini(floori(at.x + reach.x), n - 1) + 1):
					layout.barred[j * n + i] = 1
