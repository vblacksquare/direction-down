extends RefCounted
## Client: what the blows of the Windborne look like (storm_windborne.gd): its ribbons on the ground and its wind.
## Looks only; where a blow falls is shown by the game's own telegraph.

## This script, so the inner classes reach its constants and static functions.
const Me := preload("storm_windborne_fx.gd")
const StormFx := preload("storm_fx.gd")

## The pale of its ribbons, and of the air they ride.
const RIBBON := Color(0.86, 0.78, 0.6)
const MARK := Color(0.33, 0.24, 0.17)
const AIR := Color(0.8, 0.86, 0.94)
## Where the point of its raised sword is, metres in the model (x right, y up, z behind), and its height in the game
## beside the model's.
const SWORD_UP := Vector3(1.55, 17.55, 3.06)
const SCALE := 0.95
## And its hand under that point, as the blade stands raised.
const SWORD_HILT := Vector3(1.96, 10.68, 1.14)


## warn_view of every attack of its: the clip is played by the body it has been worn to, with the ribbons it has left.
## Looks only: its clips "<anim>_torn" and "<anim>_bare" take as long as "<anim>".
static func worn(world: World, telegraph: Dictionary, _node: Node3D) -> void:
	var slot := int(telegraph.enemy)
	if slot < 0 or world.enemy_view == null:
		return
	var boss := world.drawn_enemy(slot)
	var cast: EnemyCasts.Cast = world.enemy_view.casts.casts.get(slot)
	if boss.is_empty() or cast == null:
		return
	var suffix := worn_suffix(float(boss.health))
	if suffix != "" and not cast.name.ends_with(suffix):
		cast.name += suffix


## The ending of its clips with this share of its health left.
static func worn_suffix(health: float) -> String:
	return "_bare" if health <= 0.33 else ("_torn" if health <= 0.66 else "")


## warn_view of the lanes: a ribbon runs out along each, waving, and lies still just before it is pulled.
static func laid(world: World, telegraph: Dictionary, node: Node3D) -> void:
	worn(world, telegraph, node)
	var ribbons := Lanes.new()
	ribbons.world = world
	ribbons.data = telegraph
	node.add_child(ribbons)


## strike_view of the lanes: they jump up taut and are drawn back into it.
static func snapped(world: World, telegraph: Dictionary) -> void:
	var ribbons := Lanes.new()
	ribbons.world = world
	ribbons.data = telegraph
	ribbons.pulled = true
	world.fx_root().add_child(ribbons)


## warn_view of the ribbons left lying: they stir where they are.
static func lying(world: World, telegraph: Dictionary, node: Node3D) -> void:
	var ribbons := Lanes.new()
	ribbons.world = world
	ribbons.data = telegraph
	ribbons.idle = true
	node.add_child(ribbons)


## warn_view of the squall: streaks of air drawn in towards it from all round.
static func drawing(world: World, telegraph: Dictionary, node: Node3D) -> void:
	worn(world, telegraph, node)
	var streaks := Streaks.new()
	streaks.world = world
	streaks.data = _all_round(telegraph)
	streaks.inward = true
	node.add_child(streaks)


## strike_view of the squall: they rush out.
static func gusted(world: World, telegraph: Dictionary) -> void:
	var streaks := Streaks.new()
	streaks.world = world
	streaks.data = _all_round(telegraph)
	world.fx_root().add_child(streaks)


## strike_view of the sword: the air its blade cut, a pale arc that fades.
static func swept(world: World, telegraph: Dictionary) -> void:
	var arc := Arc.new()
	arc.world = world
	arc.data = telegraph
	world.fx_root().add_child(arc)


## warn_view of the lightning: it comes down to the raised sword and holds there until the blade is driven in.
static func charging(world: World, telegraph: Dictionary, node: Node3D) -> void:
	worn(world, telegraph, node)
	var line := Charge.new()
	line.world = world
	line.data = telegraph
	node.add_child(line)


## warn_view of the stoop: the air winds up over the marked spot, tighter as the sword comes down.
static func stooping(world: World, telegraph: Dictionary, node: Node3D) -> void:
	worn(world, telegraph, node)
	var whirl := Whirl.new()
	whirl.world = world
	whirl.data = telegraph
	node.add_child(whirl)


## warn_view of the wind that goes on: streaks of it past whoever looks.
static func blowing(world: World, telegraph: Dictionary, node: Node3D) -> void:
	if not (telegraph.values as Dictionary).has("way"):
		return
	var wind := Wind.new()
	wind.world = world
	wind.data = telegraph
	node.add_child(wind)


## warn_view of the lightning's paths: sparks crawl along them before it comes.
static func crackling(world: World, telegraph: Dictionary, node: Node3D) -> void:
	var paths := Paths.new()
	paths.world = world
	paths.data = telegraph
	node.add_child(paths)


## strike_view of the paths: the lightning runs them.
static func arced(world: World, telegraph: Dictionary) -> void:
	var paths := Paths.new()
	paths.world = world
	paths.data = telegraph
	paths.struck = true
	world.fx_root().add_child(paths)


## EntityDef.view of a stake: an iron spike driven into the ground, its ribbons streaming from it.
static func stake(_def: EntityDef, _entity: Dictionary) -> Node3D:
	return Stake.new()


static func _all_round(telegraph: Dictionary) -> Dictionary:
	var out := telegraph.duplicate()
	out.angle = PI
	out.reach = float(telegraph.reach) * 1.25
	return out


## ProjectileDef.view of a scrap: a torn end of ribbon, turning over as it flies.
static func scrap(_world: World, info: Dictionary) -> Node3D:
	return Scrap.new(float(info.radius))


## strike_view of its arrival: the air it stops on.
static func landing(world: World, telegraph: Dictionary) -> void:
	var at: Vector3 = telegraph.points[0]
	var radius := float(telegraph.radius)
	Fx.shockwave(world.fx_root(), at + Vector3(0.0, 0.05, 0.0), radius, EffectLoad.shine([at]))
	var streaks := Streaks.new()
	streaks.world = world
	streaks.data = {"points": [at], "yaw": 0.0, "angle": PI, "reach": radius * 1.6, "windup": 0.0, "id": 1}
	world.fx_root().add_child(streaks)


## VfxDef of its own, drawn only by the warm-up of a match.
static func warm(parent: Node3D, args: Dictionary) -> Node:
	var root := Node3D.new()
	root.position = args.position
	parent.add_child(root)
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	strip(mesh, [Vector3.ZERO, Vector3.UP], 0.2, Vector3.RIGHT, Color.WHITE)
	mesh.surface_end()
	for add: bool in [false, true]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = paint(add)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	root.add_child(Scrap.new(0.4))
	root.add_child(Stake.new())
	return root


## Unlit, coloured by its vertices, seen from both sides; `add`: light that brightens what is behind.
static func paint(add: bool) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.vertex_color_use_as_albedo = true
	look.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if add:
		look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return look


## A band along `points`, `width` across and turned by `side`, into an ImmediateMesh surface already begun. `thin`:
## it comes to a point at both ends.
static func strip(mesh: ImmediateMesh, points: Array, width: float, side: Vector3, color: Color, thin := false) -> void:
	var last := points.size() - 1
	for i in range(1, points.size()):
		var a: Vector3 = points[i - 1]
		var b: Vector3 = points[i]
		var wa := side * width * 0.5 * (sin(PI * (i - 1) / last) if thin else 1.0)
		var wb := side * width * 0.5 * (sin(PI * i / last) if thin else 1.0)
		for v: Vector3 in [a - wa, a + wa, b + wb, a - wa, b + wb, b - wb]:
			mesh.surface_set_color(color)
			mesh.surface_add_vertex(v)


## A mesh of its own under `parent`, to be drawn anew as it moves.
static func drawn(parent: Node3D, add: bool) -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = paint(add)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	parent.add_child(mi)
	return mesh


## The ribbons of the lanes: lying and waving while the blow is on its way, and pulled back when it lands.
class Lanes extends Node3D:
	const STEPS := 26
	const PULL := 0.55

	var world: World
	var data: Dictionary
	var pulled := false
	var idle := false
	var _age := 0.0
	var _mesh: ImmediateMesh

	func _ready() -> void:
		_mesh = Me.drawn(self, false)
		_draw()

	func _process(delta: float) -> void:
		if world.paused:
			return
		_age += delta
		if pulled and _age >= PULL:
			queue_free()
			return
		_draw()

	func _draw() -> void:
		_mesh.clear_surfaces()
		var from: Vector3 = data.points[0]
		var size := float(data.get("size", 1.0))
		var long := float(data.values.length)
		var wide := float(data.values.width) * 0.42
		var windup := maxf(float(data.windup), 0.1)
		var near := 2.0 * size
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		var index := 0
		for angle: float in data.values.get("angles", [0.0]):
			var ahead := Basis(Vector3.UP, float(data.yaw)) * Vector3(sin(angle), 0.0, -cos(angle))
			var side := ahead.cross(Vector3.UP).normalized()
			# Running out along the ground, then lying still; pulled, its far end comes home and it rises.
			var out := 1.0 if pulled or idle else smoothstep(0.0, 0.6, _age / windup)
			var home := smoothstep(0.1, 1.0, _age / PULL) if pulled else 0.0
			var wave := 0.0 if pulled else (0.12 if idle else 0.55 * (1.0 - smoothstep(0.55, 0.92, _age / windup)))
			var end := lerpf(near + (long - near) * out, near, home)
			var points: Array = []
			for i in STEPS + 1:
				var k := float(i) / STEPS
				var d := lerpf(near, end, k)
				var p := from + ahead * d + side * sin(d * 1.3 - _age * 9.0 + index * 2.1) * wave * sin(k * PI)
				p.y = world.level.height_at(p.x, p.z) + 0.14
				if pulled:
					p.y += sin(minf(_age / 0.2, 1.0) * PI * 0.5) * (1.0 - home) * (1.6 * size) * (1.0 - k * 0.7)
				points.append(p)
			var alpha := 0.94 * (1.0 - home * home)
			Me.strip(_mesh, points, wide, side, Color(Me.RIBBON, alpha))
			# What was written on it, rubbed to short strokes.
			for i in range(2, STEPS - 1, 2):
				var a: Vector3 = points[i]
				var b: Vector3 = points[i + 1]
				var lean := side * wide * 0.28 * sin(i * 2.7 + index)
				Me.strip(_mesh, [a + lean + Vector3.UP * 0.02, b - lean * 0.4 + Vector3.UP * 0.02], wide * 0.09, side,
					Color(Me.MARK, alpha * 0.8))
			index += 1
		_mesh.surface_end()


## Streaks of air over the cone of a gust: drawn in while it gathers, rushing out when it is let go.
class Streaks extends Node3D:
	const LIFE := 0.55

	var world: World
	var data: Dictionary
	var inward := false
	var _age := 0.0
	var _mesh: ImmediateMesh
	var _lines: Array = []

	func _ready() -> void:
		_mesh = Me.drawn(self, true)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(data.get("id", 1))
		var half := float(data.angle)
		for i in 22:
			_lines.append([rng.randf_range(-half, half), rng.randf(), rng.randf_range(0.3, 2.6),
				rng.randf_range(0.14, 0.3)])
		_draw()

	func _process(delta: float) -> void:
		if world.paused:
			return
		_age += delta
		if not inward and _age >= LIFE:
			queue_free()
			return
		_draw()

	func _draw() -> void:
		_mesh.clear_surfaces()
		var from: Vector3 = data.points[0]
		var reach := float(data.reach)
		var yaw := float(data.yaw)
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for line: Array in _lines:
			var way := Basis(Vector3.UP, yaw + float(line[0])) * Vector3.FORWARD
			# Each runs its length again and again while the wind is drawn in; once, fast, when it goes.
			var k := fposmod(float(line[1]) - _age * 0.9, 1.0) if inward else float(line[1]) * 0.35 + _age / LIFE
			if k > 1.0:
				continue
			var at := from + way * (1.0 + (reach - 1.0) * k)
			at.y = world.level.height_at(at.x, at.z) + float(line[2])
			var faint := sin(k * PI) * (0.22 if inward else 0.34 * (1.0 - _age / LIFE))
			# A wisp that bends as it goes, thin at both ends.
			var wisp: Array = []
			for i in 9:
				var u := i / 8.0 - 0.5
				wisp.append(at + way * u * (1.6 + 6.0 * float(line[3])) + Vector3.UP * sin(u * 5.0 + k * 9.0) * 0.16)
			Me.strip(_mesh, wisp, float(line[3]) * 0.8, Vector3.UP, Color(Me.AIR, clampf(faint, 0.0, 1.0)), true)
		_mesh.surface_end()


## The path of the blade through the air, low over the ground, gone in a moment.
class Arc extends Node3D:
	const LIFE := 0.3

	var world: World
	var data: Dictionary
	var _age := 0.0
	var _mesh: ImmediateMesh

	func _ready() -> void:
		_mesh = Me.drawn(self, true)
		_draw()

	func _process(delta: float) -> void:
		if world.paused:
			return
		_age += delta
		if _age >= LIFE:
			queue_free()
			return
		_draw()

	func _draw() -> void:
		_mesh.clear_surfaces()
		var from: Vector3 = data.points[0]
		var reach := float(data.reach)
		var half := float(data.angle)
		var yaw := float(data.yaw)
		var fade := 1.0 - _age / LIFE
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for band: Array in [[0.93, 0.5], [0.8, 0.22]]:
			var points: Array = []
			for i in 25:
				var a := yaw - half + 2.0 * half * i / 24.0
				var p := from + Basis(Vector3.UP, a) * Vector3.FORWARD * reach * float(band[0])
				p.y = world.level.height_at(p.x, p.z) + 1.3
				points.append(p)
			Me.strip(_mesh, points, 0.8, Vector3.UP, Color(Me.AIR, float(band[1]) * fade))
		_mesh.surface_end()


## The lightning standing on the raised sword.
class Charge extends Node3D:
	var world: World
	var data: Dictionary
	var _age := 0.0
	var _mesh := ImmediateMesh.new()
	var _rng := RandomNumberGenerator.new()

	func _ready() -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh
		mi.material_override = StormFx.material(0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.top_level = true
		add_child(mi)
		_draw()

	func _process(delta: float) -> void:
		if world.paused:
			return
		_age += delta
		_draw()

	func _draw() -> void:
		_mesh.clear_surfaces()
		var boss := world.drawn_enemy(int(data.enemy))
		var windup := maxf(float(data.windup), 0.1)
		var t := clampf(_age / windup, 0.0, 1.0)
		# The blade is up from half way to just before it comes down.
		if boss.is_empty() or t < 0.4 or t > 0.9:
			return
		var turn := Basis(Vector3.UP, float(boss.yaw)).scaled(Vector3.ONE * Me.SCALE * float(boss.size))
		var tip: Vector3 = boss.position + turn * Me.SWORD_UP
		var hilt: Vector3 = boss.position + turn * Me.SWORD_HILT
		_rng.seed = int(data.id) * 31 + int(_age * 13.0)
		var side := StormFx.across(self, tip)
		var bright := Access.flash() * smoothstep(0.4, 0.8, t)
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		StormFx.ribbon(_mesh, StormFx.jagged(_rng, tip + Vector3(2.0, StormFx.SKY, -1.5), tip, 11, 0.6),
			0.25 + 0.35 * t, bright, side)
		# It runs on down the blade to the hand: up close the sky end is above the top of the screen.
		for arc in 2:
			StormFx.ribbon(_mesh, StormFx.jagged(_rng, tip, hilt, 9, 0.5 + 0.4 * arc), 0.22 + 0.2 * t, bright,
				StormFx.across(self, hilt))
		_mesh.surface_end()


## A torn end of ribbon in flight, with a rubbed stroke or two on it.
class Scrap extends Node3D:
	## Radians a second it turns over.
	const TURNS := 8.0
	static var _meshes: Dictionary = {}
	static var _look: StandardMaterial3D
	var _piece := MeshInstance3D.new()

	func _init(radius: float) -> void:
		if not _meshes.has(radius):
			_meshes[radius] = _torn(radius * ProjectileView.DRAW_SCALE)
		if _look == null:
			_look = Me.paint(false)
			_look.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			_look.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
		_piece.mesh = _meshes[radius]
		_piece.material_override = _look
		_piece.rotation = Vector3(randf(), randf(), randf()) * TAU
		add_child(_piece)

	func _process(delta: float) -> void:
		_piece.rotate_x(TURNS * delta)
		_piece.rotate_y(TURNS * 0.4 * delta)

	static func _torn(r: float) -> ImmediateMesh:
		var mesh := ImmediateMesh.new()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		var points: Array = []
		for i in 8:
			var k := i / 7.0
			points.append(Vector3((k - 0.5) * r * 3.2, sin(k * 6.5) * r * 0.45, 0.0))
		# Dark under, pale over: it reads against sky and ground alike.
		Me.strip(mesh, points, r * 1.1, Vector3.BACK, Me.MARK)
		for up: float in [0.03, -0.03]:
			var face := points.map(func(p: Vector3) -> Vector3: return p + Vector3.UP * up)
			Me.strip(mesh, face, r * 0.85, Vector3.BACK, Me.RIBBON.darkened(0.2))
			for i: int in [1, 4]:
				var lean := Vector3(0.0, up, r * 0.26)
				Me.strip(mesh, [face[i] + lean, face[i + 1] - lean], r * 0.17, Vector3.RIGHT, Me.MARK)
		mesh.surface_end()
		return mesh


## Wisps of air wound round the marked spot of a stoop, drawing in and down as the sword falls.
class Whirl extends Node3D:
	var world: World
	var data: Dictionary
	var _age := 0.0
	var _mesh: ImmediateMesh

	func _ready() -> void:
		_mesh = Me.drawn(self, true)
		_draw()

	func _process(delta: float) -> void:
		if world.paused:
			return
		_age += delta
		_draw()

	func _draw() -> void:
		_mesh.clear_surfaces()
		var k := _age / maxf(float(data.windup), 0.1)
		if k > 1.0:
			return
		var at: Vector3 = data.points[0]
		var radius := float(data.radius)
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 7:
			var out := radius * lerpf(1.1, 0.25, k * k) * (0.7 + 0.3 * fposmod(i * 0.37, 1.0))
			# High over the spot at first, down on it at the end.
			var up := lerpf(7.0, 0.8, k * k) * (0.4 + 0.6 * fposmod(i * 0.61, 1.0))
			var start := TAU * i / 7.0 + _age * (3.0 + 5.0 * k)
			var points: Array = []
			for j in 12:
				var a := start + j * 0.13
				points.append(at + Vector3(cos(a) * out, up + j * 0.07, sin(a) * out))
			Me.strip(_mesh, points, 0.4, Vector3.UP, Color(Me.AIR, 0.45 * smoothstep(0.0, 0.25, k)), true)
		_mesh.surface_end()


## The wind that goes on: streaks of it past the one who looks, the way it blows.
class Wind extends Node3D:
	const BOX := 36.0
	const SPEED := 15.0

	var world: World
	var data: Dictionary
	var _age := 0.0
	var _mesh: ImmediateMesh
	var _lines: Array = []

	func _ready() -> void:
		_mesh = Me.drawn(self, true)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(data.get("id", 1))
		for i in 40:
			_lines.append([rng.randf(), rng.randf(), rng.randf_range(0.2, 4.5), rng.randf_range(0.8, 1.3)])

	func _process(delta: float) -> void:
		if world.paused:
			return
		_age += delta
		_draw()

	func _draw() -> void:
		_mesh.clear_surfaces()
		var p: Player = world.local_player
		if p == null:
			return
		var way: Vector3 = data.values.way
		var side := Vector3(-way.z, 0.0, way.x)
		# It rises and dies with the telegraph.
		var strength := smoothstep(0.0, 0.6, _age) * (1.0 - smoothstep(float(data.active) - 0.8, float(data.active), _age))
		if strength <= 0.01:
			return
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for line: Array in _lines:
			# A box of air round the player, which the streaks cross and enter again.
			var along := fposmod(float(line[0]) * BOX + _age * SPEED * float(line[3]) - p.position.dot(way), BOX)
			var across := fposmod(float(line[1]) * BOX - p.position.dot(side), BOX)
			var at := p.position + way * (along - BOX * 0.5) + side * (across - BOX * 0.5) + Vector3.UP * float(line[2])
			var wisp: Array = []
			for i in 9:
				var u := i / 8.0 - 0.5
				wisp.append(at + way * u * 4.0 + Vector3.UP * sin(u * 5.0 + along) * 0.14)
			Me.strip(_mesh, wisp, 0.1, Vector3.UP, Color(Me.AIR, 0.3 * strength * sin(along / BOX * PI)), true)
		_mesh.surface_end()


## The paths of the lightning: sparks crawling along them while it gathers, and the stroke itself.
class Paths extends Node3D:
	const LIFE := 0.45

	var world: World
	var data: Dictionary
	var struck := false
	var _age := 0.0
	var _mesh := ImmediateMesh.new()
	var _rng := RandomNumberGenerator.new()

	func _ready() -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh
		mi.material_override = StormFx.material(0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.top_level = true
		add_child(mi)

	func _process(delta: float) -> void:
		if world.paused:
			return
		_age += delta
		if struck and _age >= LIFE:
			queue_free()
			return
		_draw()

	func _draw() -> void:
		_mesh.clear_surfaces()
		var k := _age / maxf(float(data.windup), 0.1)
		var fade := 1.0 - _age / LIFE
		# Nothing crawls on them until it is near.
		if not struck and (k < 0.45 or k > 1.0):
			return
		var at: Vector3 = data.points[0]
		var bright := Access.flash() * (fade if struck else smoothstep(0.45, 1.0, k) * 0.8)
		var wide := 0.5 if struck else 0.08 + 0.1 * k
		_rng.seed = int(data.id) * 31 + int(_age * 14.0)
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for segment: Array in data.values.get("segments", []):
			var ends: Array = segment.map(func(p: Vector2) -> Vector3:
				var w := at + Vector3(p.x, 0.0, -p.y)
				w.y = world.level.height_at(w.x, w.z) + (1.2 if struck else 0.35)
				return w)
			var steps := maxi(int((ends[0] as Vector3).distance_to(ends[1]) / 1.4), 3)
			var line := StormFx.jagged(_rng, ends[0], ends[1], steps, 0.8 if struck else 0.45)
			StormFx.ribbon(_mesh, line, wide, bright, StormFx.across(self, ends[1]))
			if struck:
				for end: Vector3 in ends:
					StormFx.ribbon(_mesh, StormFx.jagged(_rng, end + Vector3(0.0, 9.0, 0.0), end, 7, 0.6), wide * 0.8, bright,
						StormFx.across(self, end))
		_mesh.surface_end()


## A spike of black iron in a heap of stones, a knot of the boss's ribbons on it, streaming.
class Stake extends Node3D:
	const TALL := 3.8
	static var _iron: StandardMaterial3D
	static var _stone: StandardMaterial3D
	var _age := randf() * 9.0
	var _mesh := ImmediateMesh.new()

	func _init() -> void:
		if _iron == null:
			_iron = StandardMaterial3D.new()
			_iron.albedo_color = Color(0.09, 0.09, 0.11)
			_iron.roughness = 0.55
			_iron.metallic = 0.5
			_stone = StandardMaterial3D.new()
			_stone.albedo_color = Color(0.2, 0.19, 0.18)
			_stone.roughness = 0.95
		var spike := CylinderMesh.new()
		spike.top_radius = 0.04
		spike.bottom_radius = 0.2
		spike.height = TALL
		spike.radial_segments = 6
		_put(spike, _iron, Vector3(0.0, TALL * 0.5, 0.0), Vector3(0.06, 0.0, -0.05))
		var bar := BoxMesh.new()
		bar.size = Vector3(1.3, 0.16, 0.16)
		_put(bar, _iron, Vector3(0.0, TALL * 0.76, 0.0), Vector3(0.0, 0.4, 0.14))
		for i in 6:
			var rock := BoxMesh.new()
			rock.size = Vector3(0.55, 0.38, 0.45) * (0.8 + 0.4 * fposmod(i * 0.43, 1.0))
			var a := TAU * i / 6.0
			_put(rock, _stone, Vector3(cos(a) * 0.45, 0.1, sin(a) * 0.45), Vector3(0.2 * sin(i * 2.0), a, 0.25))
		var cloth := MeshInstance3D.new()
		cloth.mesh = _mesh
		cloth.material_override = Me.paint(false)
		cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cloth)
		_draw()

	func _put(mesh: Mesh, look: Material, at: Vector3, turn: Vector3) -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = look
		mi.position = at
		mi.rotation = turn
		add_child(mi)

	func _process(delta: float) -> void:
		_age += delta
		_draw()

	func _draw() -> void:
		_mesh.clear_surfaces()
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		# Long, from the bar and the head of it, all one way: what the lightning will run along.
		for i in 4:
			var top := Vector3((i - 1.5) * 0.36, TALL * (0.97 if i % 2 == 0 else 0.76), 0.0)
			var points: Array = []
			for j in 12:
				var u := j / 11.0
				points.append(top + Vector3(u * 2.2 + sin(u * 6.0 - _age * 6.0 + i) * 0.16 * u,
					-u * u * 1.5 + sin(u * 8.0 - _age * 8.0 + i * 2.0) * 0.2 * u, sin(u * 5.0 - _age * 5.0 + i) * 0.35 * u))
			var color := Me.RIBBON if i % 2 == 0 else Me.RIBBON.darkened(0.25)
			Me.strip(_mesh, points, 0.3, Vector3.UP, Color(color, 0.97))
			for j: int in [3, 6, 8]:
				var a: Vector3 = points[j]
				Me.strip(_mesh, [a + Vector3(0.0, 0.08, 0.01), (points[j + 1] as Vector3) + Vector3(0.0, -0.05, 0.01)],
					0.06, Vector3.UP, Me.MARK)
		_mesh.surface_end()
