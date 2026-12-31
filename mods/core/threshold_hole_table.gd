extends RefCounted
## What threshold_hole.gdshader reads instead of working it out every frame: the paths of light round a black hole that
## does not turn, and the grain of what falls into it. A ray keeps to one plane, so its whole path is told by how close
## it was aimed (x: in radii of the shadow) and how far round the hole it has come (phi). Integrated once a client, in
## milliseconds; the picture then needs no steps at all.

## The closest aim that is not swallowed, in radii of the horizon: 3 * sqrt(3) / 2.
const CRITICAL := 2.598076
## The widest aim in the table, in radii of the shadow; past it no light has met the disk. Also in the shader.
const REACH := 8.0
## How far round a path is followed: three times past the plane of the disk at most. Also in the shader.
const TURNS := 3.0 * PI
const AIMS := 320
const STEPS := 192
const SUBSTEPS := 4
## The grain of the disk: round it, and across from its inner edge to its outer one.
const ROUND := 768
const ACROSS := 192

static var _lens: ImageTexture
static var _streaks: ImageTexture
static var _cloud: ImageTexture3D
## The pictures of the three before they are textures: "lens", "streaks" and "cloud" (its slices).
static var _made: Dictionary = {}
## The task of the worker thread that is making them, -1 for none.
static var _task := -1


## Works the tables out on a worker thread: a tenth of a second that the first sight of the hole would else stand still
## for. Whoever asks for a table before it is done waits for the rest of it.
static func prepare() -> void:
	if _task < 0 and _made.is_empty():
		_task = WorkerThreadPool.add_task(_make, false, "threshold hole tables")


static func _images() -> Dictionary:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if _made.is_empty():
		_make()
	return _made


static func _make() -> void:
	_made = {"lens": _lens_image(), "streaks": _streaks_image(), "cloud": _cloud_slices()}


## See _lens_image.
static func lens() -> ImageTexture:
	if _lens == null:
		_lens = ImageTexture.create_from_image(_images().lens)
	return _lens


## See _streaks_image.
static func streaks() -> ImageTexture:
	if _streaks == null:
		_streaks = ImageTexture.create_from_image(_images().streaks)
	return _streaks


## A block of soft noise that wraps on all three sides: the faint cloud behind the hole, and what drifts under the deck.
static func cloud() -> ImageTexture3D:
	if _cloud == null:
		var slices: Array[Image] = _images().cloud
		_cloud = ImageTexture3D.new()
		_cloud.create(slices[0].get_format(), 48, 48, 48, false, slices)
	return _cloud


## Red: 1 / (radius, in horizon radii) of the ray aimed at column x after it has come row phi round; 1 once swallowed,
## at or below 0 once it has left. Green: by how much such a ray was bent in all, radians.
## Columns crowd towards the edge of the shadow, where the paths differ most: x = 1 - t^2 inside, 1 + t^2 (REACH - 1)
## outside, t from -1 to 1.
static func _lens_image() -> Image:
	var image := Image.create_empty(AIMS, STEPS, false, Image.FORMAT_RGF)
	var h := TURNS / float(STEPS - 1) / SUBSTEPS
	for i in AIMS:
		var t := float(i) / (AIMS - 1) * 2.0 - 1.0
		var x := 1.0 - t * t if t < 0.0 else 1.0 + t * t * (REACH - 1.0)
		var u := 0.0
		# u'' = -u + 1.5 u^2, u = 1 / r; far off the ray comes straight, aimed `b` off the middle.
		var du := 1.0 / maxf(x * CRITICAL, 0.04)
		var path := PackedFloat32Array()
		path.resize(STEPS)
		var turned := 0.0
		var left := -1.0
		var swallowed := false
		for j in range(1, STEPS):
			if swallowed:
				path[j] = 1.0
				continue
			if left >= 0.0:
				path[j] = u
				continue
			for s in SUBSTEPS:
				du += 0.5 * h * (1.5 * u * u - u)
				var next := u + h * du
				turned += h
				du += 0.5 * h * (1.5 * next * next - next)
				if next >= 1.0:
					swallowed = true
					next = 1.0
					u = next
					break
				if next <= 0.0 and du < 0.0:
					left = turned - h * next / (next - u)
					# A little under zero, so that the last step before it stays straight.
					u = maxf(next, -0.1)
					break
				u = next
			path[j] = u
		var bent := 0.0
		if x > 1.0:
			bent = clampf((left if left >= 0.0 else TURNS) - PI, 0.0, TURNS - PI)
		for j in STEPS:
			image.set_pixel(i, j, Color(path[j], bent, 0.0))
	image.convert(Image.FORMAT_RGH)
	return image


## Red: long thin streaks, drawn out round the disk. Green: broad rings across it. Blue: clots. It wraps round.
static func _streaks_image() -> Image:
	var fine := _noise(11, 1.0, 2)
	var wide := _noise(23, 1.0, 2)
	var clots := _noise(31, 1.0, 3)
	var image := Image.create_empty(ROUND, ACROSS, false, Image.FORMAT_RGB8)
	for j in ACROSS:
		var across := float(j) / ACROSS
		var ring := clampf(0.5 + wide.get_noise_2d(across * 14.0, 3.1) * 0.95
				+ wide.get_noise_2d(across * 33.0, 9.7) * 0.38, 0.0, 1.0)
		for i in ROUND:
			var a := float(i) / ROUND * TAU
			# Round a cylinder, so that it has no seam; far fewer features round it than across it.
			var streak := fine.get_noise_3d(cos(a) * 1.25, sin(a) * 1.25, across * 26.0)
			var clot := clots.get_noise_3d(cos(a) * 2.6, sin(a) * 2.6, across * 9.0)
			image.set_pixel(i, j, Color(clampf(0.5 + streak * 1.15, 0.0, 1.0), ring,
					clampf(0.5 + clot * 1.1, 0.0, 1.0)))
	image.generate_mipmaps()
	return image


static func _cloud_slices() -> Array[Image]:
	return _noise(5, 0.085, 4).get_seamless_image_3d(48, 48, 48)


static func _noise(number: int, frequency: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = number
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	return noise
