extends RefCounted
## The second planet of the base game, the Ashen Coast: the shore of a dead sea with the natives' drowned harbours.
## Its pieces, textures, scatter and far scenery are in level/ashen_coast (tools/blender/coast_blocks.py and
## tools/textures/ashen_coast.py). The land is the generator's, then worn down by `shape`: tidal flats and channels between the
## harbour works, and on one side of the world the open sea. The sea comes back now and then (the tide).

const ID := "ashen_coast"
const DIR := "level/ashen_coast"
const Trees := preload("tree_dress.gd")

## The floor of the flats and of the channels the tide fills, and of the open sea past the map, metres. A hero wades
## at most LevelPieceDef.MAX_WADE under the tide's height.
const FLAT_BED := -0.85
const CHANNEL_BED := -1.45
const SEA_BED := -1.6
## The land is left as it was this far round anything that stands on it (metres), and comes down over FADE more.
const KEEP := 5.0
const FADE := 9.0
## A scene keeps only a small islet of the land under itself, so that the flats stay flats.
const SCENE_KEEP := 1.0
const SCENE_FADE := 6.0
## Spacing of the grid the shaping is worked out on, metres.
const COARSE := 4

const TIDE := {
	"low": -1.22,
	"high": -0.15,
	"slow": 0.6,
	"full_depth": 0.5,
	"first": Vector2(50.0, 70.0),
	"calm": Vector2(60.0, 90.0),
	"warning": 12.0,
	"rise": 14.0,
	"hold": Vector2(30.0, 45.0),
	"fall": 14.0,
}

## Narrower ways and more to climb than on the first planet: many harbour works, few craters, no river.
const RULES := {
	"structure_min": 11,
	"structure_max": 14,
	"structure_spacing": 48.0,
	"mega_min": 1,
	"mega_max": 2,
	"mega_spacing": 120.0,
	"water_min": 3,
	"water_max": 5,
	"water_spacing": 70.0,
	"giant_prefixes": ["ac_seastack_", "ac_wreck_", "ac_anchor_"],
	"giant_min": 2,
	"giant_max": 3,
	"giant_spacing": 90.0,
	"scene_count": 90,
	"scene_spacing": 34.0,
	"macro_amplitude": 0.3,
	"river": false,
	"crater_min": 5,
	"crater_max": 9,
	"crater_radius_max": 7.0,
}

## A low, far sun, warm against the blue-grey of wet stone; pale mist lies on the ground.
const AIR := {
	"fog_color": Color(0.36, 0.4, 0.48),
	"fog_end": 1700.0,
	"fog_max": 0.88,
	"fog_color_lost": Color(0.13, 0.14, 0.2),
	"mist_color": Color(0.7, 0.73, 0.8),
	"mist_density": 0.02,
	"mist_height": 11.0,
	"mist_falloff": 0.35,
	"border_color": Color(0.48, 0.5, 0.58),
	"sun_pitch": -13.0,
	"sun_yaw": 62.0,
	"sun_color": Color(0.96, 0.82, 0.74),
	"sun_energy": 2.5,
	"ambient_energy": 2.3,
	"exposure": 1.06,
	"saturation": 0.88,
	"contrast": 1.06,
	"tint": Color(0.97, 0.98, 1.03),
	"sky_zenith": Color(0.09, 0.16, 0.27),
	"sky_horizon": Color(0.58, 0.57, 0.62),
	"sky_ground": Color(0.2, 0.22, 0.26),
	"sky_cloud": Color(0.33, 0.36, 0.47),
	"sky_sun": Color(1.0, 0.72, 0.5),
	"cloud_cover": 0.62,
	"planet_radius": 0.15,
	"planet_dark": Color(0.05, 0.06, 0.1),
	"planet_light": Color(0.42, 0.42, 0.55),
	"planet_land": Color(0.24, 0.25, 0.34),
	"planet_air": Color(0.45, 0.48, 0.66),
	"water_color": Color(0.08, 0.17, 0.21),
	"rock_color": Color(0.28, 0.3, 0.34),
	"structure_color": Color(0.2, 0.22, 0.26),
	"meadow_green": Color(0.29, 0.31, 0.33),
	"meadow_moss": Color(0.17, 0.24, 0.23),
	"meadow_dry": Color(0.41, 0.42, 0.45),
	"soil_color": Color(0.17, 0.17, 0.19),
	"grass_amount": 0.42,
	# Ash and salt, or wet streets: no cloud shadows to read as frost, and the stone as dusty as the ground.
	"cloud_depth": 0.0,
	"clump_depth": 0.0,
	"paving_stone": Color(1.08, 1.08, 1.08),
	"paving_dust": 0.5,
	"paving_joints": 0.38,
	"paving_grey": 0.0,
	"paving_reach": 0.0,
}


## Who lives here (coast_fauna.gd): the swarm, the one on the harbour works and the one under the sand.
const FAUNA := {"coast_hopper": 1.0, "coast_spitter": 0.2, "coast_grabber": 0.45}

## What is heard and what moves on the coast (PlanetDef.ambience, ambient_life): the sea, the wind and the harbours'
## creaking, and none of the first planet's meadow.
const AMBIENCE := ["planet", "coast_surf", "coast_wind", "ruins", "height", "underwater", "border", "coast_harbour",
	"surfacing", "bird", "stone", "collapse", "howl"]
const LIFE := ["shellback", "farwing", "coast_spray", "ash"]


## The drowned trees: salt-bleached wood, no moss on it.
const TREES := {"dead": {"tint": Vector3(2.0, 2.15, 2.35), "colour_kept": 0.08, "moss_amount": 0.0}}


static func register(api: ModApi) -> void:
	# The horn that says the sea is coming back.
	api.sound({"id": "tide_horn", "subtitle": "CAPTION_TIDE_HORN", "files": ["sounds/world/tide_horn_01.wav"], "volume_db": -6.5, "priority": 1,
		"pitch_random": 0.0, "volume_random_db": 0.0})
	Trees.register(api, ID, TREES)
	api.planet({"id": ID, "atmosphere": AIR, "rules": RULES, "common_pieces": false, "blocks": DIR,
		"picture": "pictures/ashen_coast.webp",
		"textures": DIR + "/textures", "scatter": DIR + "/scatter", "vista": DIR + "/vista", "tide": TIDE,
		"ambience": AMBIENCE, "ambient_life": LIFE, "fauna": FAUNA,
		"boss": "drowned_keeper",
		"weather": {"clear": 2.0, "rain": 4.0, "storm": 2.5}, "shape": shape})
	api.level_blocks(DIR + "/scenes", ID)
	_surroundings(api)


## The coast's own layers and life, made of the sounds and models the game has.
static func _surroundings(api: ModApi) -> void:
	api.ambience({"id": "coast_surf", "sound": "amb_water", "places": ["sea", "water"], "volume_db": 2.0,
		"planets": [ID]})
	api.ambience({"id": "coast_wind", "sound": "amb_height", "places": ["open", "border"], "volume_db": -6.0,
		"fades": -0.3, "planets": [ID]})
	api.ambience({"id": "coast_harbour", "kind": AmbienceDef.CALL, "sound": "call_metal", "places": ["ruins", "sea"],
		"weight": 1.6, "cooldown": 28.0, "distance": Vector2(25.0, 70.0), "height": Vector2(0.0, 8.0), "planets": [ID]})
	api.ambient_life({"id": "coast_spray", "kind": LifeDef.DRIFT, "model": "res://mods/core/models/life/mote.glb",
		"count": 70, "places": ["sea"], "speed": 1.4, "color": Color(0.74, 0.78, 0.84), "height": Vector2(0.2, 2.6),
		"size": Vector2(0.5, 1.0), "fades": -0.2, "planets": [ID]})


## PlanetDef.shape: wears the flat ground down to tidal flats and channels and drops one side of the world into the
## sea. Leaves alone the ground under and around whatever stands on it, and lets nothing lie deeper than SEA_BED. Pure: the server and
## every client run it with the same result.
static func shape(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], _rules: Dictionary, run_seed: int) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	var cn := (n - 1) / COARSE + 2
	var keep := _kept(layout, pieces, cn)
	var sides: Array[Vector2] = [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]
	layout.sea = sides[posmod(hash([run_seed, "sea"]), 4)]
	var map_half := layout.map_half()

	# Where the ground goes down to and how much of the way, on the coarse grid.
	var bed := PackedFloat32Array()
	var weight := PackedFloat32Array()
	bed.resize(cn * cn)
	weight.resize(cn * cn)
	for j in cn:
		var z := -half + j * COARSE
		for i in cn:
			var x := -half + i * COARSE
			var k := j * cn + i
			var flat := LevelNoise.smooth(0.44, 0.54, LevelNoise.fbm(x, z, 110.0, 2, run_seed + 11))
			var winding := absf(LevelNoise.fbm(x, z, 95.0, 2, run_seed + 29) - 0.5)
			var channel := 1.0 - LevelNoise.smooth(0.025, 0.065, winding)
			var w := maxf(flat, channel)
			var to := lerpf(FLAT_BED, CHANNEL_BED, channel)
			var open := LevelNoise.smooth(map_half - 25.0, map_half + 35.0, Vector2(x, z).dot(layout.sea))
			to = lerpf(to, SEA_BED, open)
			w = maxf(w, open)
			bed[k] = to
			weight[k] = w * (1.0 - keep[k])

	for j in n:
		var cj := j / COARSE
		var fj := float(j % COARSE) / COARSE
		for i in n:
			var ci := i / COARSE
			var fi := float(i % COARSE) / COARSE
			var a := cj * cn + ci
			var w := lerpf(lerpf(weight[a], weight[a + 1], fi), lerpf(weight[a + cn], weight[a + cn + 1], fi), fj)
			var k := j * n + i
			# A crater in the flats would be too deep to wade when the sea is in.
			layout.terrain[k] = maxf(layout.terrain[k], SEA_BED)
			if w <= 0.0:
				continue
			var to := lerpf(lerpf(bed[a], bed[a + 1], fi), lerpf(bed[a + cn], bed[a + cn + 1], fi), fj)
			var h := layout.terrain[k]
			if to < h:
				layout.terrain[k] = lerpf(h, to, w)


## Per point of the coarse grid, 0 to 1: how much the ground there must stay as it is.
static func _kept(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], cn: int) -> PackedFloat32Array:
	var by_id := {}
	for piece in pieces:
		by_id[piece.id] = piece
	var rects: Array[Rect2] = [layout.spawn_rect, layout.target_rect]
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece":
			continue
		var piece: LevelPieceDef = by_id[pl.id]
		if piece.is_structure() or piece.has_water() or piece.is_mega():
			var size := Vector2(pl.size) * LevelPieceDef.BLOCK
			rects.append(Rect2(Vector2(pl.center.x, pl.center.z) - size * 0.5, size))
	var scenes: Array[Rect2] = []
	for pl: Dictionary in layout.placements:
		if pl.kind == "piece" and pl.props and (by_id[pl.id] as LevelPieceDef).has_tag(LevelPieceDef.TAG_SCENE):
			scenes.append(Rect2(pl.center.x - 4.0, pl.center.z - 4.0, 8.0, 8.0))
	for b: Array in layout.boxes:
		var at := Vector2(b[0], b[2])
		if not scenes.any(func(r: Rect2) -> bool: return r.grow(1.0).has_point(at)):
			rects.append(Rect2(b[0] - b[3] * 0.5, b[2] - b[5] * 0.5, b[3], b[5]))
	var out := PackedFloat32Array()
	out.resize(cn * cn)
	var half := layout.outer_half()
	var all: Array = rects.map(func(r: Rect2) -> Array: return [r, KEEP, FADE])
	all.append_array(scenes.map(func(r: Rect2) -> Array: return [r, SCENE_KEEP, SCENE_FADE]))
	for entry: Array in all:
		var r: Rect2 = entry[0]
		var near: float = entry[1]
		var reach: float = near + float(entry[2])
		if r.size == Vector2.ZERO:
			continue
		var i0 := maxi(floori((r.position.x - reach + half) / COARSE), 0)
		var i1 := mini(ceili((r.end.x + reach + half) / COARSE), cn - 1)
		var j0 := maxi(floori((r.position.y - reach + half) / COARSE), 0)
		var j1 := mini(ceili((r.end.y + reach + half) / COARSE), cn - 1)
		for j in range(j0, j1 + 1):
			var z := -half + j * COARSE
			var dz := maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
			for i in range(i0, i1 + 1):
				var x := -half + i * COARSE
				var dx := maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
				var k := j * cn + i
				out[k] = maxf(out[k], 1.0 - LevelNoise.smooth(near, reach, sqrt(dx * dx + dz * dz)))
	return out
