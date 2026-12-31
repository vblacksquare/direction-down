extends "res://tools/tests/enemy_spire_tops.gd"
## enemy_spire_tops over every kind of spire, tower, monolith, stack and gate the generator has: each on levels where
## it is the only piece, so that none is left to the luck of a seed.
##
## Usage: tools/tests/run_all.sh enemy_spire_kinds [-- --kinds=monolith --all]

const TALL := ["spire", "tower", "monolith", "obelisk", "pylon", "gate", "column", "seastack", "beacon", "cliff"]
const SEED := 15


func _run() -> void:
	_of_a_kind = 2  # as they come, turned differently
	var pieces: Dictionary = Content.level_pieces.duplicate()
	var wanted: Array = TALL if not Net.has_arg("kinds") else Array(Net.arg("kinds").split(","))
	var ids := pieces.keys().filter(func(id: String) -> bool:
		return wanted.any(func(k: String) -> bool: return id.contains(k)))
	ids.sort()
	var none := []
	for id: String in ids:
		var piece: LevelPieceDef = pieces[id]
		Content.level_pieces.clear()
		Content.level_pieces[id] = piece
		var planet: String = "" if piece.planets.is_empty() else piece.planets[0]
		var flat := LevelBuiltinPieces.flat()  # the ground round it, which a planet's shape looks up
		flat.planets = piece.planets.duplicate()
		Content.level_pieces[flat.id] = flat
		await _level(planet, SEED)
		var before := _spots
		_try(planet, SEED)
		if _spots == before:
			none.append(id)
	Content.level_pieces.clear()
	Content.level_pieces.merge(pieces)
	print("  nowhere to stand high up on: %s" % [none])
	_check("most kinds are tried (%d of %d)" % [ids.size() - none.size(), ids.size()], none.size() * 2 < ids.size(), true)
	_verdict("enemy_spire_kinds")


## The flat ground round the kind tried is there for the planet's shape, not to be tried: on a plan of the planet's own
## (the Threshold) pieces stand on it, and the top of their arches would be taken for a place on it.
func _find() -> Array:
	return super().filter(func(spot: Dictionary) -> bool: return spot.id != LevelBuiltinPieces.flat().id)
