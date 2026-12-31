extends RefCounted
## The light and air of the Threshold (PlanetDef.atmosphere): a low warm light out of the hole's disk, so that shadows
## run long to the south, a cold blue from above that fills the shade, no far land, no haze of meadows and no mist, only
## the least of a haze for depth. threshold_hole_view.gd draws the sky itself over the one named here, which only lights
## the land.

const AIR := {
	# Out of the hole (Site.HOLE_DIR is north), low.
	"sun_yaw": 180.0,
	"sun_pitch": -20.0,
	"sun_color": Color(1.0, 0.8, 0.56),
	"sun_energy": 2.1,
	"shadow_opacity": 0.86,
	# The cold from above, which keeps the shade readable.
	"fill_color": Color(0.45, 0.68, 0.92),
	"fill_energy": 1.05,
	"fill_pitch": -58.0,
	"ambient_energy": 2.2,
	"sky_zenith": Color(0.19, 0.31, 0.47),
	"sky_horizon": Color(0.21, 0.29, 0.38),
	"sky_ground": Color(0.2, 0.18, 0.15),
	"sky_sun": Color(1.0, 0.68, 0.4),
	# A hint of haze for depth and no more, there is no air out here: the cold of what lies behind (towards the hole
	# threshold_hole_view.gd warms it). About a quarter at 250 m, so that lit and shaded sides stay apart.
	"fog_color": Color(0.085, 0.13, 0.22),
	"fog_color_lost": Color(0.05, 0.05, 0.08),
	"fog_begin": 40.0,
	"fog_end": 600.0,
	"fog_curve": 1.0,
	"fog_max": 0.72,
	# No wall of mist past the border: there is nothing there but the drop.
	"border_density": 0.0,
	# No mist: lit, it painted all that is far one flat beige. The dust is threshold_debris.gd's.
	"mist_density": 0.0,
	"mist_air": 0.0,
	"mist_air_lost": 0.0,
	"mist_color": Color(0.7, 0.62, 0.6),
	"cloud_cover": 0.0,
	"cloud_depth": 0.0,
	"clump_depth": 0.0,
	"grass_amount": 0.0,
	"planet_radius": 0.0,
	"saturation": 0.92,
	"contrast": 1.05,
	"tint": Color(0.96, 0.99, 1.02),
}
