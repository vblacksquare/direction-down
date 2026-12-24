class_name EnemyVeil
## Client: enemies that stand between the camera and the hero, or with the camera inside of them, are drawn see-through,
## or a crowd round the hero would cover the whole picture. Those at his sides and before him stay whole: they are the
## ones to see. EnemyView draws a see-through body on its type's burning layer (EnemyBurn), whose shader can leave out
## pixels, so that the others cost no more than before. Grass and plants do the same by themselves, pixel by pixel
## (view_clearing.gdshaderinc).

## The least of a body that shows, 0..1. The pixels left are the same ones for every body, so many of them in a row
## hide no more than one does.
const LEAST := 0.05
## Metres from a body's side to the line from the camera to the hero: a body this near is as see-through as it gets,
## and one further than CLEAR whole.
const TOUCHES := 0.77
const CLEAR := 1.43
## How much nearer to the camera than the hero a body has to be, in parts of the way between two that touch: whole up to
## BESIDE (it stands at his side), as see-through as it gets from BEFORE on.
const BESIDE := 0.0
const BEFORE := 0.35
## Metres round a hero of the ordinary size (his own radius, and some air).
const HERO := 0.5
## Metres: an enemy further from the line than this and its own size is not asked about.
const REACH := 1.8


## How much shows (LEAST..1) of a body that stands at `feet`, `radius` wide and `height` tall, seen from `eye` by who
## looks at the hero whose middle is at `hero`, `hero_size` times as big as an ordinary one.
static func shown(eye: Vector3, hero: Vector3, hero_size: float, feet: Vector3, radius: float, height: float) -> float:
	var way := hero - eye
	var length := way.length()
	if length < 0.01:
		return 1.0
	var dir := way / length
	# The body as an upright line with its radius round it, nearest to the line of sight.
	var low := feet.y + minf(radius, height * 0.5)
	var high := feet.y + maxf(height - radius, height * 0.5)
	var middle := Vector3(feet.x, (low + high) * 0.5, feet.z)
	middle.y = clampf(eye.y + dir.y * clampf((middle - eye).dot(dir), 0.0, length), low, high)
	var along := (middle - eye).dot(dir)
	if along < -radius:
		return 1.0  # behind the camera
	var off := middle.distance_to(eye + dir * clampf(along, 0.0, length)) - radius
	var before := (length - along) / (radius + HERO * hero_size)
	var hides := (1.0 - smoothstep(TOUCHES, CLEAR, off)) * smoothstep(BESIDE, BEFORE, before)
	return 1.0 - hides * (1.0 - LEAST)


## The same for the plants: tells their shaders whom the camera looks at, the middle of a hero `hero_size` times as big as
## an ordinary one whose feet and head are `half` metres from it, or null for nobody.
static func look_at(hero: Variant, hero_size := 1.0, half := 0.9) -> void:
	var at: Vector3 = hero if hero is Vector3 else Vector3.ZERO
	RenderingServer.global_shader_parameter_set("view_hero",
		Vector4(at.x, at.y, at.z, maxf(half, 0.01) if hero is Vector3 else 0.0))
	RenderingServer.global_shader_parameter_set("view_hero_zone",
		Vector4(TOUCHES, CLEAR, LEAST, BEFORE * HERO * maxf(hero_size, 0.1)))


## The alpha of the instance colour on a burning layer (enemy_burn.gdshader): how much shows, and the share of the
## lights of its "charge*" materials (EnemyDef.charge).
static func alpha(shown_share: float, light := 0.0) -> float:
	return clampf(shown_share, 0.0, 1.0) + 2.0 * roundf(clampf(light, 0.0, 4.0) * 16.0)
