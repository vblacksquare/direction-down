class_name LevelAtmosphere
## The air and light of a level: every number and colour a planet may change (PlanetDef.atmosphere, and on clients the hook
## "level.atmosphere"). The defaults are the first planet's.

const DEFAULTS := {
	# Haze: depth fog. Godot computes it as smoothstep(begin, end, distance)^curve times max; the smoothstep is nearly 0
	# close by, so the low curve is what makes the near haze show: under 10 % at 50 m, 20 % at 200 m, 40 % at 500 m, 60 %
	# at 1 km, so only the far vista is a silhouette.
	"fog_color": Color(0.5, 0.56, 0.62),
	"fog_begin": 0.0,
	"fog_end": 2500.0,
	"fog_curve": 0.35,
	"fog_max": 0.85,
	# Past the border the haze closes in: this colour when fully lost.
	"fog_color_lost": Color(0.2, 0.22, 0.28),
	# Ground mist (volumetric fog, a setting): a patchy layer over the whole world, densest at the ground and thinning out
	# by mist_height metres up; past the border the whole air fills with it. The sky takes no mist, so thick mist would cut
	# the land off from it in a hard line: keep it light. mist_edge_fade 1 fades the layer evenly to nothing at its top
	# (near 0 it ends in a flat sheet).
	"mist_color": Color(0.78, 0.82, 0.86),
	"mist_density": 0.01,
	"mist_height": 28.0,
	"mist_falloff": 0.2,
	"mist_edge_fade": 1.0,
	"mist_air": 0.0005,
	"mist_air_lost": 0.09,
	# The fog past the border of the playable map: its colour, and how thick it gets.
	"border_color": Color(0.62, 0.67, 0.72),
	"border_density": 0.16,
	# The low cold sun: pitch and yaw (degrees), colour and strength, and the light of the sky.
	"sun_pitch": -26.0,
	"sun_yaw": 35.0,
	"sun_color": Color(0.78, 0.86, 1.0),
	"sun_energy": 1.6,
	"ambient_energy": 1.8,
	# With any alpha this colour lights the shade instead of the sky: for a level under a vault (Layout.vault).
	"ambient_color": Color(0.0, 0.0, 0.0, 0.0),
	# Shade that is never black, for a night or a narrow street. shadow_opacity below 1 lets some of the sun into its own
	# shadows (the cel light of the world shows none of them under 0.3); fill_energy above 0 adds a second light from the
	# other side of the sky, without shadows.
	"shadow_opacity": 1.0,
	"fill_energy": 0.0,
	"fill_color": Color(0.5, 0.6, 0.9),
	"fill_pitch": -55.0,
	# The picture as a whole; tint is what white becomes.
	"exposure": 1.0,
	"saturation": 0.9,
	"contrast": 1.04,
	"tint": Color(0.93, 0.98, 1.04),
	# The sky (sky.gdshader) and the world hanging in it: planet_radius 0 takes that away.
	"sky_zenith": Color(0.26, 0.38, 0.55),
	"sky_horizon": Color(0.56, 0.63, 0.7),
	"sky_ground": Color(0.3, 0.34, 0.38),
	"sky_cloud": Color(0.62, 0.67, 0.72),
	"sky_sun": Color(0.85, 0.92, 1.0),
	"cloud_cover": 0.55,
	# Light low on the sky: a bright strip under the clouds, or fires beyond the horizon. Its alpha is its strength (0:
	# none). sky_glow_height: how high it reaches (0 to 1 of the way up). sky_glow_toward 1 keeps it to the side of the
	# sea (of the sun where there is none); sky_glow_broken 1 breaks it into separate fires with smoke above them.
	"sky_glow": Color(0.9, 0.6, 0.3, 0.0),
	"sky_glow_height": 0.06,
	"sky_glow_toward": 0.0,
	"sky_glow_broken": 0.0,
	# A dark wall of cloud coming in from that same side, 0 none to 1.
	"sky_front": 0.0,
	# A thin ring round the world in the sky (an eclipse); alpha its strength, 0 none.
	"planet_ring": Color(0.5, 0.1, 0.08, 0.0),
	# Mist lying low (0 none to 1): it hides the far ground below low_mist_top metres and the feet of what stands in it,
	# not what is near or walks on it.
	"low_mist": 0.0,
	"low_mist_top": 1.0,
	"low_mist_color": Color(0.66, 0.71, 0.77),
	"planet_radius": 0.34,
	"planet_dark": Color(0.07, 0.1, 0.14),
	"planet_light": Color(0.62, 0.7, 0.78),
	"planet_land": Color(0.5, 0.48, 0.4),
	"planet_air": Color(0.5, 0.65, 0.9),
	# The water seen from inside it: the colour of its murk, and how far one sees in it (2 is twice as far).
	"water_color": Color(0.16, 0.3, 0.34),
	"water_clarity": 1.0,
	# The surface of the water (water.gdshader): how much it moves, how much foam it throws and how fast a river is
	# seen to run; 1 is as made, 0 none of it. Looks only.
	"water_waves": 1.0,
	"water_foam": 1.0,
	"water_flow": 1.0,
	# Rocks and structures without a model.
	"rock_color": Color(0.36, 0.37, 0.4),
	"structure_color": Color(0.22, 0.23, 0.26),
	# The ground itself (GroundColors): the three tones of the meadow, the bare soil, and how much grass grows (0 to 1).
	"meadow_green": Color(0.27, 0.29, 0.185),
	"meadow_moss": Color(0.215, 0.26, 0.165),
	"meadow_dry": Color(0.385, 0.35, 0.245),
	"soil_color": Color(0.2, 0.19, 0.175),
	"grass_amount": 1.0,
	# How deep the shadows of passing clouds are on this land (0 none, 1 full).
	"cloud_depth": 1.0,
	# How much the near ground stands in clumps: tussocks, moss, bare earth, stones, flowers in drifts (0 to 1).
	"clump_depth": 1.0,
	# Where no grass grows, the planet's own flowers and bushes still stand in patches, as if the grass were this thick
	# (0 none): crystals on salt, dry stalks on stone.
	"bare_growth": 0.0,
	# The ancients' paving: what its own stone is multiplied by, how far it takes the colour of the land round it
	# (0 none, 1 wholly), and how much of its joints is drawn.
	"paving_stone": Color(0.71, 0.77, 0.87),
	"paving_dust": 0.0,
	"paving_joints": 0.75,
	# The stone pulled toward grey (0 to 1), and the metres from the eye by which the paving has sunk into the grass,
	# keeping to flat ground (0: it shows everywhere).
	"paving_grey": 0.8,
	"paving_reach": 60.0,
}

## Shader parameter of the sky -> its field above.
const SKY := {
	"zenith_color": "sky_zenith", "horizon_color": "sky_horizon", "ground_color": "sky_ground", "cloud_color": "sky_cloud",
	"sun_color": "sky_sun", "cloud_cover": "cloud_cover", "planet_dark": "planet_dark", "planet_light": "planet_light",
	"planet_land": "planet_land", "atmosphere_color": "planet_air", "haze_color": "fog_color",
	"glow_color": "sky_glow", "glow_height": "sky_glow_height", "glow_toward": "sky_glow_toward",
	"glow_broken": "sky_glow_broken", "front": "sky_front", "ring_color": "planet_ring",
}


## DEFAULTS with the fields of `changes` over them; one of the wrong type is left out.
static func complete(changes: Dictionary) -> Dictionary:
	var out := DEFAULTS.duplicate()
	for key: String in changes:
		if fits(key, changes[key]):
			out[key] = float(changes[key]) if DEFAULTS[key] is float else changes[key]
	return out


static func fits(key: String, value: Variant) -> bool:
	if not DEFAULTS.has(key):
		return false
	return value is Color if DEFAULTS[key] is Color else value is float or value is int
