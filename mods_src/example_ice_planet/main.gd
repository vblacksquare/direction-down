extends ModBase
## Example mod: a planet of its own, frozen dunes with pillars of ice under a low red sun, laid out by the mod itself,
## and a game mode that is played there.

const ICE := Color(0.62, 0.74, 0.82)
const PILLARS := 60
## Dunes die down to level ground this near the spawn and the boss's site, metres.
const CALM := 20.0


func _mod_init() -> void:
	api.planet({"id": "ice", "generator": _lay_out, "atmosphere": {
		"sun_pitch": -9.0, "sun_color": Color(1.0, 0.55, 0.45), "sky_sun": Color(1.0, 0.6, 0.5),
		"sky_zenith": Color(0.12, 0.16, 0.3), "sky_horizon": Color(0.7, 0.5, 0.5), "cloud_cover": 0.2,
		"fog_color": Color(0.62, 0.55, 0.6), "fog_end": 1200.0, "saturation": 0.8, "planet_radius": 0.0,
		"rock_color": ICE,
	}, "weather": {"clear": 1.0}})
	api.mode({"id": "ice", "planet": "ice"})


## The server and every client call it: everything comes from the seed.
func _lay_out(run_seed: int, _pieces: Array[LevelPieceDef], rules: Dictionary) -> LevelGenerator.Layout:
	var out := LevelGenerator.blank(int(rules.map_blocks), int(rules.ring_blocks))
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed
	var turn := rng.randf() * TAU
	out.shape(func(x: float, z: float) -> float:
		var along := x * cos(turn) + z * sin(turn)
		return (sin(along * 0.09) + sin(along * 0.037 + z * 0.02)) * 1.6 * _open(out, x, z))
	for i in PILLARS:
		var x := rng.randf_range(-out.map_half(), out.map_half())
		var z := rng.randf_range(-out.map_half(), out.map_half())
		var size := Vector3(rng.randf_range(1.5, 4.0), rng.randf_range(2.0, 12.0), rng.randf_range(1.5, 4.0))
		if _open(out, x, z) == 1.0:
			out.add_box(Vector3(x, out.terrain_at(x, z) + size.y * 0.5 - 1.0, z), size, ICE)
	return out


## 0 on the spawn and the boss's site, 1 away from them.
func _open(layout: LevelGenerator.Layout, x: float, z: float) -> float:
	var nearest := INF
	for r: Rect2 in [layout.spawn_rect, layout.target_rect]:
		nearest = minf(nearest, Vector2(x, z).distance_to(Vector2(x, z).clamp(r.position, r.end)))
	return smoothstep(0.0, CALM, nearest)
