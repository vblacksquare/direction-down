extends RefCounted
## Client: what the Rotten Tree (boss.gd) looks like when it comes, strikes and is worn down: cold light from inside it,
## torn earth, stones and splinters, soft dust. Its attacks call here (EnemyAttackDef.warn_view, strike_view and
## wave_view); every effect is a VfxDef of its own, so a mod can redraw or recolour one (docs/modding.md). Looks only,
## and nothing here is the danger colour but the thin line that runs before its wave.

## This script, so the inner classes reach its constants and static functions.
const Me := preload("treant_fx.gd")

## The light inside it, what it breaks out of the ground and what falls off it.
const LIGHT := Color(0.3, 1.0, 0.76)
## Pale enough to show against dark grass and an overcast sky.
const DUST := Color(0.42, 0.36, 0.28, 0.6)
const PALE_DUST := Color(0.56, 0.51, 0.43, 0.46)
## What flies out of the ground and falls off it (Clods), and the roots that break out (their vertex colours).
const EARTH := Color(0.13, 0.088, 0.054)
const STONE := Color(0.24, 0.22, 0.195)
const BARK := Color(0.13, 0.08, 0.045)
const WOOD := Color(0.45, 0.33, 0.18)

## How far away its coming is still felt by the camera, metres.
const FELT := 110.0

const SHADERS := {
	"cracks": """shader_type spatial;
// Cold light in cracks that run out over the ground. UV.x: how far from the middle, 0..1; UV.y: -1..1 across.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 light : source_color;
uniform float grown = 0.0;
uniform float fade = 1.0;
void fragment() {
	if (UV.x > grown) {
		discard;
	}
	float across = 1.0 - abs(UV.y);
	float front = smoothstep(grown - 0.14, grown, UV.x);
	float beat = 0.75 + 0.25 * sin(TIME * 9.0 - UV.x * 14.0);
	// dark torn earth, a little of the light on its walls, and the light itself deep down the middle
	vec3 torn = vec3(0.012, 0.01, 0.008) + light.rgb * 0.07 * smoothstep(0.3, 0.8, across);
	float core = smoothstep(0.72, 0.95, across);
	ALBEDO = mix(torn, light.rgb * (0.38 * beat + 0.7 * front), core);
	ALPHA = smoothstep(0.0, 0.35, across) * fade;
}
""",
	"clods": """shader_type spatial;
// Stones and clods thrown up: each tumbles, falls, hops once and lies. The flight is that of FxMotes' bits
// (mote_bit.gdshader): basis x its speed, y (gravity, 0, spin), z its size, custom (born, life, floor, seed).
render_mode skip_vertex_transform, diffuse_toon, specular_disabled;
uniform float now = 0.0;
mat3 about(vec3 axis, float angle) {
	float s = sin(angle);
	float c = cos(angle);
	vec3 t = axis * (1.0 - c);
	return mat3(vec3(c + t.x * axis.x, t.x * axis.y + s * axis.z, t.x * axis.z - s * axis.y),
		vec3(t.y * axis.x - s * axis.z, c + t.y * axis.y, t.y * axis.z + s * axis.x),
		vec3(t.z * axis.x + s * axis.y, t.z * axis.y - s * axis.x, c + t.z * axis.z));
}
void vertex() {
	float t = now - INSTANCE_CUSTOM.x;
	float age = t / max(INSTANCE_CUSTOM.y, 0.001);
	if (t < 0.0 || age >= 1.0) {
		VERTEX = vec3(0.0);
		NORMAL = vec3(0.0, 0.0, 1.0);
	} else {
		vec3 from = MODEL_MATRIX[3].xyz;
		vec3 speed = MODEL_MATRIX[0].xyz;
		float gravity = max(MODEL_MATRIX[1].x, 0.1);
		vec3 size = max(MODEL_MATRIX[2].xyz, vec3(0.001));
		float seed = INSTANCE_CUSTOM.w;
		float height = max(from.y - INSTANCE_CUSTOM.z, 0.0);
		float lands = (speed.y + sqrt(max(speed.y * speed.y + 2.0 * gravity * height, 0.0))) / gravity;
		float flying = min(t, lands);
		vec3 at = from + vec3(speed.x, 0.0, speed.z) * flying;
		at.y += speed.y * flying - 0.5 * gravity * flying * flying;
		float tumble = flying;
		if (t > lands) {
			float after = t - lands;
			float up = max(gravity * lands - speed.y, 0.0) * 0.22;
			float ends = 2.0 * up / gravity;
			at += vec3(speed.x, 0.0, speed.z) * 0.3 * min(after, ends);
			at.y = INSTANCE_CUSTOM.z + size.y * 0.3 + max(up * after - 0.5 * gravity * after * after, 0.0);
			tumble += min(after, ends) * 0.6;
		}
		vec3 axis = normalize(vec3(sin(seed * 3.1), sin(seed * 5.7) * 0.4, cos(seed * 3.1) + 0.01));
		mat3 turn = about(axis, MODEL_MATRIX[1].z * tumble + seed);
		VERTEX = (VIEW_MATRIX * vec4(at + turn * (VERTEX * size * (1.0 - smoothstep(0.8, 1.0, age))), 1.0)).xyz;
		NORMAL = normalize((VIEW_MATRIX * vec4(turn * (NORMAL / size), 0.0)).xyz);
	}
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
""",
	"shafts": """shader_type spatial;
// Cold light standing up out of the broken ground: a soft upright strip turned to the camera. Instance: basis lengths
// (how wide, how tall), custom (born, life). UV.y: 1 at the foot, 0 at the top.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
uniform vec4 light : source_color;
uniform float now = 0.0;
varying float alive;
void vertex() {
	float t = now - INSTANCE_CUSTOM.x;
	float age = t / max(INSTANCE_CUSTOM.y, 0.001);
	alive = (t < 0.0 || age >= 1.0) ? 0.0 : smoothstep(0.0, 0.15, age) * (1.0 - smoothstep(0.6, 1.0, age));
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 to_eye = INV_VIEW_MATRIX[3].xyz - foot;
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), vec3(to_eye.x, 0.0, to_eye.z)));
	float tall = length(MODEL_MATRIX[1].xyz) * (0.3 + 0.7 * clamp(t * 2.0, 0.0, 1.0));
	vec3 at = foot + right * VERTEX.x * length(MODEL_MATRIX[0].xyz) + vec3(0.0, (VERTEX.y + 0.5) * tall, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	float across = smoothstep(0.0, 1.0, 1.0 - abs(UV.x * 2.0 - 1.0));
	float flicker = 0.82 + 0.18 * sin(TIME * 13.0 + UV.y * 9.0);
	ALBEDO = light.rgb * flicker;
	ALPHA = across * across * pow(clamp(UV.y, 0.0, 1.0), 1.6) * alive * 0.3;
}
""",
}

static var _shaders: Dictionary = {}
static var _spike_mesh: ArrayMesh
static var _bird_mesh: ArrayMesh
static var _clod_mesh: ArrayMesh


## Registers the looks. Called by boss.gd.
static func register(api: ModApi) -> void:
	for look: Array in [["treant_tremor", _tremor], ["treant_cracks", _cracks], ["treant_blow", _blow],
			["treant_eruption", _eruption], ["treant_roar", _roar], ["treant_flock", _flock], ["treant_fall", _fall],
			["treant_shafts", _shafts]]:
		api.vfx({"id": look[0], "color": LIGHT, "play": look[1]})
	api.on("boss.changed", _boss_changed)


## While it fights, something of it is always falling, its steps shake the ground, and worn down it leaks its light.
static func _boss_changed(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if world == null or world.fx_root() == null:
		return
	# One for each boss fight ("fight" 0 is the boss point's): another boss's news leaves it alone.
	var fight := int(ctx.get("fight", 0))
	var aura := world.fx_root().get_node_or_null("TreantAura%d" % fight)
	if ctx.stage != "fight" or ctx.def_id != "rotten_treant":
		if aura:
			aura.queue_free()
		return
	if aura == null or aura.is_queued_for_deletion():
		var made := Aura.new()
		made.name = "TreantAura%d" % fight
		made.fight = fight
		made.world = world
		world.fx_root().add_child(made)


## Its death (EnemyDef.death_view): what breaks off it as its clip has it, and the dust of its fall. The body itself is
## drawn as usual (false).
static func dies(world: World, death: Dictionary) -> bool:
	var at: Vector3 = death.position
	var yaw: float = death.yaw
	var size := float(death.get("scale", Dials.of("enemy_size")))
	var later := Later.new()
	world.fx_root().add_child(later)
	var at_side := func(side: float, ahead: float) -> Vector3:
		return at + (_way(yaw) * ahead + _way(yaw - PI / 2.0) * side) * size
	_play(world, "treant_roar", {"position": at, "radius": 26.0})
	Sfx.play_at("treant_roar_wounded", at + Vector3(0.0, 6.0, 0.0), 2.0)
	# [seconds, to the right, ahead, how high it breaks off, pieces]: the breaks of its death clip
	for part: Array in [[1.15, -3.0, 0.5, 9.0, 30], [1.9, 3.0, 0.5, 9.0, 34], [2.45, -3.4, 2.0, 4.0, 22], [3.05, 0.0, -1.5, 8.0, 24],
			[3.5, 0.0, 2.0, 7.0, 20]]:
		later.after(part[0], func() -> void:
			var p: Vector3 = at_side.call(part[1], part[2])
			_play(world, "treant_fall", {"position": p, "height": part[3] * size, "radius": 1.0, "count": part[4]})
			Sfx.play_at("treant_creak", p + Vector3(0.0, 4.0, 0.0), 3.0)
			_shake(world, p, 0.5, 40.0))
	later.after(4.15, func() -> void:
		var p: Vector3 = at_side.call(0.0, 2.0)
		_play(world, "treant_eruption", {"position": p, "radius": 5.5 * size, "force": 1.1})
		Sfx.play_at("treant_erupt", p, 1.0)
		GroundMarks.press(p, 7.0 * size)
		_play(world, "treant_shafts", {"position": p, "radius": 4.0 * size, "count": 9, "height": 8.0 * size, "seconds": 2.4})
		world.leave_mark("crater", _floor(world, p), Vector2.ONE * 10.0 * size, yaw)
		_shake(world, p, 1.0, 70.0))
	# the light leaves it
	later.after(4.4, func() -> void:
		var motes := FxMotes.of(world.fx_root())
		var p: Vector3 = at_side.call(0.0, 1.5)
		for i in FxMotes.some(60.0, p):
			var from := p + Vector3(randf_range(-2.5, 2.5), randf_range(0.5, 3.0), randf_range(-2.5, 2.5)) * size
			motes.spark(from, Vector3(randf_range(-0.4, 0.4), randf_range(2.0, 6.0), randf_range(-0.4, 0.4)), LIGHT,
				randf_range(1.0, 2.4), 0.09, 0.06, -0.5, 0.6, randf() * 0.7))
	return false


# ---------------------------------------------------------------- what the attacks call


## The build-up of a blow: the ground shivers, light gathers in its maw and chest.
static func gather(world: World, data: Dictionary, node: Node3D) -> void:
	var build := Buildup.new()
	build.setup(world, data)
	node.add_child(build)


## It is on its way up out of the ground.
static func emerge(world: World, data: Dictionary, node: Node3D) -> void:
	var coming := Emergence.new()
	coming.setup(world, data)
	node.add_child(coming)


## A wide blow of an arm: earth and splinters thrown along the arc it raked, and the gouges of its claws.
static func swipe(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var yaw: float = data.yaw
	var half := deg_to_rad(float(data.angle))
	var reach: float = data.reach
	_play(world, "treant_blow", {"position": at, "yaw": yaw, "half": half, "radius": reach, "inner": reach * 0.35})
	for i in 7:
		var a := yaw + lerpf(-half, half, i / 6.0) * 0.85
		var p := at + _way(a) * reach * randf_range(0.62, 0.82)
		world.leave_mark("crater", _floor(world, p), Vector2(1.4, 3.4), a + 0.9)
		GroundMarks.press(p, 1.6)
	_shake(world, at + _way(yaw) * reach * 0.6, 0.9, 22.0)


## Both arms into the ground: the earth breaks where they land.
static func slam(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var radius: float = data.radius
	_play(world, "treant_eruption", {"position": at, "radius": radius, "force": 1.0})
	_play(world, "treant_cracks", {"position": at, "radius": radius + 2.5, "grow": 0.18, "hold": 1.6})
	_play(world, "treant_shafts", {"position": at, "radius": radius, "count": 12, "height": 5.0 * float(data.get("size", 1.0)),
		"seconds": 1.1})
	for i in 6:
		var a := TAU * i / 6.0 + randf() * 0.6
		world.leave_mark("crater", _floor(world, at + _way(a) * radius * 0.6), Vector2.ONE * radius * 0.9, a)
	GroundMarks.press(at, radius + 2.0)
	Sfx.play_at("treant_erupt", at)
	_shake(world, at, 1.0, 40.0)


## Its arms go into the ground for the vines: the earth breaks on both sides.
static func rooting(world: World, data: Dictionary) -> void:
	var caster := _caster(world, data)
	var at: Vector3 = caster[0]
	var yaw: float = caster[1]
	var size: float = caster[2]
	for side: float in [1.0, -1.0]:
		var p := _floor(world, at + (_way(yaw) * 2.6 + _way(yaw - PI / 2.0) * 4.9 * side) * size)
		_play(world, "treant_eruption", {"position": p, "radius": 2.0 * size, "force": 0.5})
		_play(world, "treant_cracks", {"position": p, "radius": 4.0 * size, "grow": 0.3, "hold": 2.2})
		GroundMarks.press(p, 2.5 * size)
	Sfx.play_at("treant_erupt", at, -3.0)
	_shake(world, at, 0.7, 30.0)


## The strike of its arrival: the ground bursts, and then it bellows and the air goes out from it.
static func arrival(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var radius: float = data.radius
	_play(world, "treant_eruption", {"position": at, "radius": radius, "force": 1.3})
	_play(world, "treant_shafts", {"position": at, "radius": radius + 2.0, "count": 16,
		"height": 11.0 * float(data.get("size", 1.0)), "seconds": 1.6})
	Sfx.play_at("treant_erupt", at)
	_shake(world, at, 1.0, FELT)
	var later := Later.new()
	world.fx_root().add_child(later)
	later.after(0.46, func() -> void:
		var caster := _caster(world, data)
		_play(world, "treant_roar", {"position": caster[0], "radius": 34.0})
		Sfx.play_at("treant_roar", caster[0] + Vector3(0.0, 7.0, 0.0), 2.0)
		Sfx.play("treant_roar", -9.0)  # heard wherever one stands
		Rumble.play("roar")
		_shake(world, caster[0], 1.0, FELT))


## The wave of its slam: a ridge of earth and roots that breaks out of the ground and runs.
static func ridge(world: World, data: Dictionary) -> GroundWave:
	var out := Ridge.new()
	out.world = world
	return out


## The ring of roots comes up: the earth breaks all round, but for the gap ahead of the telegraph's yaw.
static func thicket(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var radius: float = data.radius
	var half := deg_to_rad(float((data.values as Dictionary).get("gap", 75.0))) * 0.5
	var spikes := Spikes.new()
	world.fx_root().add_child(spikes)
	var motes := FxMotes.of(world.fx_root())
	var clods := Clods.of(world.fx_root()) as Clods
	for i in 56:
		var a := float(data.yaw) + lerpf(half, TAU - half, (i + randf()) / 56.0)
		var out := _way(a)
		var p := _floor(world, at + out * (radius + randf_range(-0.5, 0.5)))
		spikes.add(p, out, randf_range(0.1, 0.4), randf_range(1.0, 1.8), randf_range(0.8, 1.3), randf() * 0.1, 0.09,
			randf_range(0.15, 0.3), 0.2)
		if i % 2 == 0:
			clods.fling(p + Vector3(0.0, 0.2, 0.0), Vector3(randf_range(-2.0, 2.0), randf_range(4.0, 9.0), randf_range(-2.0, 2.0)),
				EARTH if i % 4 else STONE, _chunk(randf_range(0.1, 0.32)), randf_range(1.2, 2.2), p.y)
		if i % 3 == 0:
			motes.puff(p + Vector3(0.0, 0.5, 0.0), out * 1.5 + Vector3(0.0, randf_range(0.6, 2.0), 0.0), DUST,
				randf_range(1.0, 2.0), 0.6, 2.6, 2.0, 0.3)
	_shake(world, at, 0.6, radius + 14.0)


## The ring on its way in: a wall of roots that closes as the server has it.
static func closing(world: World, data: Dictionary, node: Node3D) -> void:
	var wall := RingWall.new()
	wall.setup(world, data)
	node.add_child(wall)


## Its arms are about to go into the earth: it bellows, the sky darkens, and cracks run in at it from all round.
static func grove(world: World, data: Dictionary, node: Node3D) -> void:
	gather(world, data, node)
	var caster := _caster(world, data)
	var at: Vector3 = caster[0]
	var dim := Dim.new()
	dim.seconds = float(data.windup) + 3.0
	node.add_child(dim)
	_play(world, "treant_roar", {"position": at, "radius": 30.0})
	_play(world, "treant_shafts", {"position": at, "radius": 22.0, "count": 22, "height": 9.0, "seconds": float(data.windup) + 1.5})
	_play(world, "treant_cracks", {"position": at, "radius": 14.0, "grow": float(data.windup), "hold": 2.0})
	Rumble.play("roar")
	_shake(world, at, 0.8, FELT)


## A lane of roots is about to run through: the ground stirs along it.
static func lane_coming(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var length := float((data.values as Dictionary).get("length", 20.0))
	var later := Later.new()
	node.add_child(later)
	var way := _way(float(data.yaw))
	for i in 6:
		var p := _floor(world, at + way * length * (i + 0.5) / 6.0)
		later.after(float(data.windup) * i / 8.0, func() -> void:
			_play(world, "treant_tremor", {"position": p, "radius": 1.4, "count": 5.0}))
	Sfx.play_at("treant_ridge", at + way * length * 0.5)


## The roots run along the lane, from its far end in at the tree.
static func lane(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var length := float((data.values as Dictionary).get("length", 20.0))
	var way := _way(float(data.yaw))
	var side := way.cross(Vector3.UP)
	var spikes := Spikes.new()
	world.fx_root().add_child(spikes)
	var motes := FxMotes.of(world.fx_root())
	var rows := int(length / 0.8)
	for row in rows:
		var along := (row + 0.5) * length / rows
		for i in 3:
			var across := (i - 1) * 0.85 + randf_range(-0.25, 0.25)
			var p := _floor(world, at + way * along + side * across)
			spikes.add(p, way, randf_range(0.3, 0.8), randf_range(1.2, 2.4), randf_range(0.8, 1.4), along * 0.004, 0.07,
				randf_range(0.2, 0.4), 0.25)
		if row % 3 == 0:
			motes.puff(_floor(world, at + way * along) + Vector3(0.0, 0.5, 0.0), Vector3(0.0, randf_range(0.6, 2.0), 0.0),
				DUST, 1.2, 0.5, 2.2, 2.0, 0.25)
	_shake(world, at + way * length * 0.5, 0.5, 20.0)


## A marked root swells before it bursts.
static func swelling(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var glow := Swell.new()
	glow.seconds = float(data.windup)
	node.add_child(glow)
	glow.position = at + Vector3(0.0, 1.2, 0.0)
	_play(world, "treant_cracks", {"position": at, "radius": float(data.radius), "grow": float(data.windup), "hold": 0.2})


static func burst(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	_play(world, "treant_eruption", {"position": at, "radius": float(data.radius), "force": 0.7})
	Sfx.play_at("treant_erupt", at, -2.0)
	_shake(world, at, 0.8, 18.0)


## A marked root (EnemyDef.view). `world` is null where only its likeness is drawn (the journal).
static func root(world: World, _info: Dictionary) -> Node3D:
	var out := Root.new()
	out.world = world
	return out


## It is cut down, or has burst: it falls to pieces (EnemyDef.death_view).
static func root_cut(world: World, death: Dictionary) -> bool:
	var at: Vector3 = death.position
	var clods := Clods.of(world.fx_root()) as Clods
	var motes := FxMotes.of(world.fx_root())
	for i in FxMotes.some(26.0, at):
		var a := randf() * TAU
		var p := at + Vector3(sin(a) * 0.4, randf_range(0.3, 2.0), cos(a) * 0.4)
		var splinter := i % 3 != 0
		clods.fling(p, Vector3(sin(a) * randf_range(1.0, 4.0), randf_range(2.0, 7.0), cos(a) * randf_range(1.0, 4.0)),
			(WOOD.darkened(0.3) if i % 2 else BARK) if splinter else EARTH,
			Vector3(0.16, 0.14, randf_range(0.5, 1.0)) if splinter else _chunk(randf_range(0.12, 0.3)), randf_range(1.4, 2.6),
			at.y)
		if i % 4 == 0:
			motes.spark(p, Vector3(randf_range(-2.0, 2.0), randf_range(2.0, 6.0), randf_range(-2.0, 2.0)), LIGHT, 0.8, 0.09,
				0.07, -0.5, 0.6)
	motes.lamp(at + Vector3(0.0, 1.2, 0.0), LIGHT, 4.0, 8.0, 0.35)
	Sfx.play_at("treant_vines", at)
	return true


# ---------------------------------------------------------------- helpers


static func _play(world: World, id: String, args: Dictionary) -> void:
	args["world"] = world
	args["important"] = true
	Fx.play(id, world.fx_root(), args)


## A lump of earth or a stone: never the same measure two ways.
static func _chunk(size: float) -> Vector3:
	return Vector3(randf_range(0.9, 1.5), randf_range(0.65, 1.1), randf_range(1.0, 1.9)) * size


## A rough stone a metre across: twenty uneven faces, each its own shade. Stretched, it is a splinter or a slab.
static func _clod() -> ArrayMesh:
	if _clod_mesh:
		return _clod_mesh
	var g := (1.0 + sqrt(5.0)) * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var points: Array[Vector3] = []
	for v: Vector3 in [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0), Vector3(0, -1, g),
			Vector3(0, 1, g), Vector3(0, -1, -g), Vector3(0, 1, -g), Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1),
			Vector3(-g, 0, 1)]:
		points.append(v.normalized() * 0.5 * rng.randf_range(0.6, 1.35))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: Array in [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2],
			[10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10],
			[8, 6, 7], [9, 8, 1]]:
		var a := points[face[0]]
		var b := points[face[1]]
		var c := points[face[2]]
		var normal := (b - a).cross(c - a).normalized()
		if normal.dot(a + b + c) > 0.0:
			# (the engine's front faces wind clockwise)
			var swap := b
			b = c
			c = swap
		else:
			normal = -normal
		var shade := rng.randf_range(0.62, 1.0)
		for v: Vector3 in [a, b, c]:
			st.set_normal(normal)
			st.set_color(Color(shade, shade, shade))
			st.add_vertex(v)
	_clod_mesh = st.commit()
	return _clod_mesh


static func _way(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


static func _floor(world: Variant, p: Vector3) -> Vector3:
	if world is World and (world as World).level:
		p.y = (world as World).level.height_at(p.x, p.z)
	return p


## [where it stands, which way it faces, how large it is] for a telegraph of the boss's.
static func _caster(world: World, data: Dictionary) -> Array:
	var slot := int(data.get("enemy", -1))
	var c := world.drawn_enemy(slot)
	if c.is_empty():
		return [data.points[0], float(data.get("yaw", 0.0)), float(data.get("size", Dials.of("enemy_size")))]
	return [c.position, float(c.yaw), float(c.size)]


## Shakes the local player's view: `strength` at the place, nothing `reach` metres away.
static func _shake(world: Variant, at: Vector3, strength: float, reach: float) -> void:
	if not world is World or (world as World).local_player == null:
		return
	var p: Player = (world as World).local_player
	var near := clampf(1.0 - p.position.distance_to(at) / reach, 0.0, 1.0)
	p.shake = maxf(p.shake, strength * sqrt(near))


static func _material(name: String) -> ShaderMaterial:
	if not _shaders.has(name):
		var shader := Shader.new()
		shader.code = SHADERS[name]
		_shaders[name] = shader
	var m := ShaderMaterial.new()
	m.shader = _shaders[name]
	return m


## A root as it breaks out of the ground: a crooked spike a metre tall, dark, pale where it is torn at the tip.
static func _spike() -> ArrayMesh:
	if _spike_mesh:
		return _spike_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = [[Vector3(0.0, -0.15, 0.0), 0.24, BARK.darkened(0.4)], [Vector3(0.06, 0.34, 0.02), 0.17, BARK],
		[Vector3(-0.04, 0.68, -0.03), 0.1, BARK.lightened(0.05)], [Vector3(0.07, 1.0, 0.04), 0.004, WOOD]]
	var sides := 5
	for i in rings.size() - 1:
		for s in sides:
			var corners: Array[Vector3] = []
			var tones: Array[Color] = []
			for k: Array in [[i, s], [i, s + 1], [i + 1, s + 1], [i + 1, s]]:
				var ring: Array = rings[k[0]]
				var a: float = TAU * float(k[1]) / sides + 0.35 * float(k[0])
				var r: float = float(ring[1]) * (1.0 if int(k[1]) % 2 == 0 else 0.7)
				corners.append((ring[0] as Vector3) + Vector3(cos(a) * r, 0.0, sin(a) * r))
				tones.append(Color(ring[2], 1.0))
			var normal := (corners[1] - corners[0]).cross(corners[3] - corners[0]).normalized()
			for v: int in [0, 2, 1, 0, 3, 2]:
				st.set_normal(-normal if normal.dot(corners[0] - (rings[i][0] as Vector3)) < 0.0 else normal)
				st.set_color(tones[v])
				st.add_vertex(corners[v])
	_spike_mesh = st.commit()
	_spike_mesh.surface_set_material(0, Palette.toon(Color.WHITE, true))
	return _spike_mesh


static func _bird() -> ArrayMesh:
	if _bird_mesh:
		return _bird_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [1.0, -1.0]:
		for v: Vector3 in [Vector3(0.0, 0.0, -0.18), Vector3(side * 0.62, 0.16, 0.08), Vector3(0.0, 0.0, 0.14)]:
			st.add_vertex(v)
	_bird_mesh = st.commit()
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.albedo_color = Color(0.02, 0.022, 0.028)
	_bird_mesh.surface_set_material(0, look)
	return _bird_mesh


# ---------------------------------------------------------------- the looks (VfxDef.play)


## The ground shivers round `position`: pebbles hop, dust lifts. args: radius, count.
static func _tremor(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var clods := Clods.of(parent) as Clods
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var radius := float(args.get("radius", 4.0))
	for i in FxMotes.some(float(args.get("count", 3.0)), at):
		var a := randf() * TAU
		var p := _floor(args.get("world"), at + Vector3(sin(a), 0.0, cos(a)) * radius * sqrt(randf()))
		var up := randf_range(1.5, 4.5)
		clods.fling(p, Vector3(randf_range(-0.6, 0.6), up, randf_range(-0.6, 0.6)), STONE if randf() < 0.5 else EARTH,
			_chunk(randf_range(0.08, 0.17)), 1.6, p.y)
		if i % 2 == 0:
			motes.puff(p + Vector3(0.0, 0.15, 0.0), Vector3(0.0, randf_range(0.4, 1.2), 0.0), DUST, 1.1, 0.3, 1.3)
	return motes


## Cracks of cold light running out over the ground. args: radius, grow (seconds), hold, color.
static func _cracks(parent: Node3D, args: Dictionary) -> Node:
	var cracks := Cracks.new()
	parent.add_child(cracks)
	cracks.setup(args)
	return cracks


## A blow that rakes an arc: args position, yaw, half (radians), inner, radius.
static func _blow(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var clods := Clods.of(parent) as Clods
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var yaw := float(args.get("yaw", 0.0))
	var half := float(args.get("half", 1.0))
	var reach := float(args.get("radius", 8.0))
	var inner := float(args.get("inner", 3.0))
	for i in FxMotes.some(64.0, at):
		var a := yaw + randf_range(-half, half)
		var out := _way(a)
		var p := _floor(args.get("world"), at + out * lerpf(inner, reach, sqrt(randf())))
		var throw := out * randf_range(2.0, 7.0) + _way(a + PI / 2.0) * randf_range(-1.0, 4.0)
		if i % 3 == 0:
			motes.puff(p + Vector3(0.0, 0.4, 0.0), throw * 0.5 + Vector3(0.0, randf_range(0.5, 2.5), 0.0), DUST,
				randf_range(1.6, 2.6), 1.2, randf_range(3.2, 5.0), 2.2, 0.35)
		var splinter := i % 5 == 0
		var size := Vector3(0.2, 0.17, randf_range(0.5, 1.0)) if splinter else _chunk(randf_range(0.14, 0.38))
		clods.fling(p + Vector3(0.0, 0.2, 0.0), throw + Vector3(0.0, randf_range(4.0, 11.0), 0.0),
			WOOD.darkened(0.4) if splinter else (STONE if i % 5 == 1 else EARTH), size, randf_range(1.4, 2.6), p.y)
	motes.lamp(at + _way(yaw) * reach * 0.6 + Vector3(0.0, 1.5, 0.0), args.get("color", LIGHT), 3.0, 9.0, 0.25)
	return motes


## The ground bursting: dust, clods, stones, splinters and roots. args: position, radius, force.
static func _eruption(parent: Node3D, args: Dictionary) -> Node:
	var motes := FxMotes.of(parent)
	var clods := Clods.of(parent) as Clods
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var radius := float(args.get("radius", 4.5))
	var force := float(args.get("force", 1.0))
	var world: Variant = args.get("world")
	for i in FxMotes.some(40.0 * force, at):
		var a := randf() * TAU
		var out := Vector3(sin(a), 0.0, cos(a))
		var p := _floor(world, at + out * radius * randf_range(0.15, 0.95))
		motes.puff(p + Vector3(0.0, 0.5, 0.0), out * randf_range(2.0, 7.0) * force + Vector3(0.0, randf_range(0.5, 4.0), 0.0),
			DUST if i % 3 else PALE_DUST, randf_range(1.8, 3.8), 1.6, randf_range(4.0, 6.8) * force, 1.9, 0.55)
	for i in FxMotes.some(64.0 * force, at):
		var a := randf() * TAU
		var out := Vector3(sin(a), 0.0, cos(a))
		var p := _floor(world, at + out * radius * sqrt(randf()) * 0.9)
		var splinter := i % 4 == 0
		var size := Vector3(0.24, 0.2, randf_range(0.55, 1.15)) if splinter else _chunk(randf_range(0.14, 0.46) * sqrt(force))
		clods.fling(p + Vector3(0.0, 0.2, 0.0), out * randf_range(1.0, 8.0) + Vector3(0.0, randf_range(5.0, 15.0) * force, 0.0),
			WOOD.darkened(0.4) if splinter else (STONE if i % 5 == 1 else EARTH), size, randf_range(1.8, 3.2), p.y)
	var spikes := Spikes.new()
	parent.add_child(spikes)
	for i in 14:
		var a := TAU * i / 14.0 + randf() * 0.35
		var out := Vector3(sin(a), 0.0, cos(a))
		var p := _floor(world, at + out * radius * randf_range(0.55, 0.95))
		spikes.add(p, out, randf_range(0.35, 0.75), randf_range(1.0, 2.6) * force, randf_range(0.8, 1.5),
			randf() * 0.08, 0.1, randf_range(0.5, 1.0), 0.6)
	motes.lamp(at + Vector3(0.0, 1.8, 0.0), args.get("color", LIGHT), 9.0 * force, radius * 3.0, 0.5)
	return spikes


## Its bellow as a ring of pressure: dust driven out along the ground and the grass laid flat. args: position, radius.
static func _roar(parent: Node3D, args: Dictionary) -> Node:
	var wave := Pressure.new()
	wave.world = args.get("world")
	wave.at = args.get("position", Vector3.ZERO)
	wave.radius = float(args.get("radius", 30.0))
	parent.add_child(wave)
	var motes := FxMotes.of(parent)
	motes.lamp(wave.at + Vector3(0.0, 6.0, 0.0), args.get("color", LIGHT), 6.0, 24.0, 0.9)
	return wave


## Shafts of cold light out of the ground round `position`. args: radius, count, height, seconds, color.
static func _shafts(parent: Node3D, args: Dictionary) -> Node:
	var shafts := Shafts.new()
	parent.add_child(shafts)
	shafts.setup(args)
	return shafts


## Birds put up out of the grass, seen from far off. args: position, count.
static func _flock(parent: Node3D, args: Dictionary) -> Node:
	var flock := Flock.new()
	parent.add_child(flock)
	flock.setup(args)
	return flock


## Bark and dead wood falling off it. args: position, height, radius, count.
static func _fall(parent: Node3D, args: Dictionary) -> Node:
	var clods := Clods.of(parent) as Clods
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var high := float(args.get("height", 7.0))
	var radius := float(args.get("radius", 2.5))
	var floor_y := _floor(args.get("world"), at).y
	for i in FxMotes.some(float(args.get("count", 3.0)), at):
		var a := randf() * TAU
		var p := at + Vector3(sin(a) * radius * randf(), high * randf_range(0.4, 1.0), cos(a) * radius * randf())
		var splinter := randf() < 0.5
		var size := Vector3(0.18, 0.14, randf_range(0.5, 1.2)) if splinter else Vector3(0.45, 0.2, 0.65) * randf_range(0.5, 1.2)
		clods.fling(p, Vector3(sin(a), randf_range(-0.5, 1.5), cos(a)) * randf_range(0.5, 2.0),
			WOOD.darkened(0.4) if splinter and i % 2 == 0 else BARK, size, randf_range(2.0, 3.5), floor_y, 12.0, 6.0)
	return clods


# ---------------------------------------------------------------- the things that go on for a while


## Goes with the boss: footfalls that shake the ground, dead wood falling off it, its light leaking more and more, and a
## worse bellow each time it is worn down a step (EnemyDef.bearings).
class Aura extends Node3D:
	## Metres it goes from one footfall to the next, and how far to the side the foot comes down.
	const STRIDE := 2.7
	const WIDE := 1.9

	var world: World
	## Which boss fight it goes with.
	var fight := 0
	var _light := OmniLight3D.new()
	var _last := Vector3.INF
	var _gone := 0.0
	var _side := 1.0
	var _bearing := 1
	var _fall := 0.0
	var _leak := 0.0
	var _creak := 4.0
	var _time := 0.0

	func _ready() -> void:
		_light.light_color = Me.LIGHT
		_light.light_energy = 0.0
		_light.omni_range = 13.0
		add_child(_light)

	func _process(delta: float) -> void:
		if world.paused:
			return
		var c := world.drawn_enemy(int(world.boss_state(fight).get("slot", -1)))
		if c.is_empty():
			_light.light_energy = 0.0
			return
		_time += delta
		var def: EnemyDef = Content.enemies[c.def_id]
		var size: float = c.size
		var at: Vector3 = c.position
		var yaw: float = c.yaw
		_light.omni_range = 13.0 * size
		if _last != Vector3.INF:
			_gone += Vector2(at.x - _last.x, at.z - _last.z).length()
		_last = at
		if _gone >= STRIDE * size:
			_gone = 0.0
			_side = -_side
			_footfall(at + (Me._way(yaw) * 1.2 + Me._way(yaw - PI / 2.0) * WIDE * _side) * size)
		var bearing := 1
		for below: float in def.bearings:
			if float(c.health) < below:
				bearing += 1
		if bearing > _bearing:
			_worse(at, size)
		_bearing = bearing
		var chest := at + (Me._way(yaw) * 1.8 + Vector3(0.0, 5.0, 0.0)) * size
		_light.global_position = chest
		_light.light_energy = (bearing - 1) * 1.8 * (1.0 + 0.35 * sin(_time * (3.0 + bearing))) * Access.flash()
		_fall -= delta
		if _fall <= 0.0:
			_fall = [2.6, 0.5, 0.22][mini(bearing, 3) - 1]
			Me._play(world, "treant_fall", {"position": at, "height": 8.0 * size, "radius": 3.0 * size, "count": 1.0 + bearing * 0.5})
		_leak += delta * [0.0, 16.0, 44.0][mini(bearing, 3) - 1]
		var motes := FxMotes.of(world.fx_root())
		while _leak >= 1.0:
			_leak -= 1.0
			var from := chest + Vector3(randf_range(-2.6, 2.6), randf_range(-2.2, 2.4), randf_range(-2.0, 2.0)) * size
			motes.spark(from, Vector3(randf_range(-0.8, 0.8), randf_range(1.5, 4.5), randf_range(-0.8, 0.8)), Me.LIGHT,
				randf_range(0.8, 1.8), 0.06, 0.2, -0.8, 0.8)
			# cold vapour out of the cracks
			if randf() < 0.12:
				motes.puff(from, Vector3(0.0, randf_range(0.8, 2.0), 0.0), Color(Me.LIGHT.darkened(0.45), 0.35),
					randf_range(1.0, 1.8), 0.4, 1.8, 1.4, 0.4, 0.7)
		_creak -= delta
		if _creak <= 0.0:
			_creak = randf_range(5.0, 9.0) / bearing
			Sfx.play_at("treant_creak", chest, -4.0)

	func _footfall(at: Vector3) -> void:
		var p: Vector3 = Me._floor(world, at)
		var motes := FxMotes.of(world.fx_root())
		for i in FxMotes.some(9.0, p):
			var a := TAU * i / 9.0 + randf()
			var out := Vector3(sin(a), 0.0, cos(a))
			motes.puff(p + out * 0.6 + Vector3(0.0, 0.2, 0.0), out * randf_range(1.5, 3.5) + Vector3(0.0, 0.3, 0.0), Me.DUST,
				randf_range(0.6, 1.1), 0.5, randf_range(1.4, 2.2), 3.0, 0.15)
		var clods: Variant = Me.Clods.of(world.fx_root())
		for i in FxMotes.some(7.0, p):
			clods.fling(p + Vector3(0.0, 0.15, 0.0), Vector3(randf_range(-3.0, 3.0), randf_range(2.0, 5.0), randf_range(-3.0, 3.0)),
				Me.EARTH, Me._chunk(randf_range(0.08, 0.2)), 1.4, p.y)
		GroundMarks.press(p, 1.8)
		Sfx.play_at("treant_step", p)
		Me._shake(world, p, 0.55, 30.0)

	## Worn down a step: it bellows, pieces come off it, the air goes out from it.
	func _worse(at: Vector3, size: float) -> void:
		Sfx.play_at("treant_roar_wounded", at + Vector3(0.0, 7.0, 0.0), 1.0)
		Sfx.play("treant_roar_wounded", -10.0)
		Me._play(world, "treant_fall", {"position": at, "height": 9.0 * size, "radius": 3.5 * size, "count": 70.0})
		var later := Me.Later.new()
		world.fx_root().add_child(later)
		# as its roar clip throws it open. It may be dead by then and this node gone, so `world` is not asked for there.
		var here := world
		later.after(0.7, func() -> void:
			Me._play(here, "treant_roar", {"position": at, "radius": 26.0})
			Me._play(here, "treant_shafts", {"position": at, "radius": 5.5 * size, "count": 14, "height": 7.0 * size,
				"seconds": 1.8})
			Me._shake(here, at, 1.0, 70.0))


## Calls what it was given after a while, unless the world is paused; goes when nothing is left. A lambda that uses a
## member of a node reads freed memory once that node is gone (is_valid does not tell), so give it local variables only.
class Later extends Node3D:
	var _left: Array = []  # [seconds, Callable]

	func after(seconds: float, what: Callable) -> void:
		_left.append([seconds, what])

	func _process(delta: float) -> void:
		for entry: Array in _left.duplicate():
			entry[0] -= delta
			if entry[0] <= 0.0:
				_left.erase(entry)
				if (entry[1] as Callable).is_valid():  # what it was asked by may have gone meanwhile
					(entry[1] as Callable).call()
		if _left.is_empty():
			queue_free()


## Roots and stones that rise out of the ground, stand a while and sink back.
class Spikes extends MultiMeshInstance3D:
	const ROOM := 1024
	var _spikes: Array = []  # [index, position, basis, born, rise, hold, sink]
	var _count := 0
	var _time := 0.0

	func _init() -> void:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Me._spike()
		mm.instance_count = 64
		mm.visible_instance_count = 0
		multimesh = mm

	## `lean`: the way it leans, `tilt` radians from upright.
	func add(at: Vector3, lean: Vector3, tilt: float, tall: float, thick: float, wait: float, rise: float, hold: float,
			sink: float) -> void:
		var axis := Vector3.UP.cross(lean)
		var basis := Basis(Vector3.UP, randf() * TAU).scaled(Vector3(thick, tall, thick))
		if axis.length_squared() > 0.0001:
			basis = Basis(axis.normalized(), tilt) * basis
		if _count >= multimesh.instance_count:
			if _count >= ROOM:
				return
			# (growing a MultiMesh clears it: the next _process writes them all again)
			multimesh.instance_count = multimesh.instance_count * 2
		_spikes.append([_count, at, basis, _time + wait, rise, hold, sink])
		multimesh.set_instance_transform(_count, Transform3D(Basis.from_scale(Vector3.ZERO), at))
		_count += 1
		multimesh.visible_instance_count = _count
		var box := AABB(at - Vector3.ONE * 6.0, Vector3.ONE * 12.0)
		custom_aabb = box if _count == 1 else custom_aabb.merge(box)

	func _process(delta: float) -> void:
		_time += delta
		var live := false
		for s: Array in _spikes:
			var age: float = _time - s[3]
			var up := 0.0
			if age >= 0.0:
				if age < s[4]:
					up = age / s[4]
					up = 1.0 - (1.0 - up) * (1.0 - up)
				elif age < s[4] + s[5]:
					up = 1.0
				else:
					up = 1.0 - (age - s[4] - s[5]) / s[6]
			if age < s[4] + s[5] + s[6]:
				live = true
			var basis: Basis = s[2]
			var along := basis.y  # as tall as it is, and leaning
			if up <= 0.0:
				multimesh.set_instance_transform(s[0], Transform3D(Basis.from_scale(Vector3.ZERO), s[1]))
			else:
				multimesh.set_instance_transform(s[0], Transform3D(basis, (s[1] as Vector3) - along * (1.0 - up)))
		if not live and _count > 0:
			queue_free()


## Stones, clods and splinters in the air: a ring of one MultiMesh, one for each parent; the oldest give way.
class Clods extends MultiMeshInstance3D:
	const NAME := "TreantClods"
	const ROOM := 640
	var now := 0.0
	var _next := 0
	var _until := 0.0

	static func of(parent: Node3D) -> Node:
		var found := parent.get_node_or_null(NAME)
		if found and not found.is_queued_for_deletion():
			return found
		var out := Me.Clods.new()
		out.name = NAME
		parent.add_child(out)
		return out

	func _init() -> void:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = Me._clod()
		mm.instance_count = ROOM
		mm.visible_instance_count = 0
		multimesh = mm
		material_override = Me._material("clods")
		custom_aabb = FxMotes.ANYWHERE
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visible = false

	## Thrown from `at` at `velocity`; it lies where it comes to the height `floor_y`.
	func fling(at: Vector3, velocity: Vector3, color: Color, size: Vector3, life: float, floor_y: float, gravity := 16.0,
			spin := 9.0) -> void:
		var i := _next
		_next = (i + 1) % ROOM
		multimesh.visible_instance_count = maxi(multimesh.visible_instance_count, i + 1)
		multimesh.set_instance_transform(i, Transform3D(Basis(velocity, Vector3(gravity, 0.0, spin), size), at))
		multimesh.set_instance_color(i, color)
		multimesh.set_instance_custom_data(i, Color(now, life, floor_y, randf() * 100.0))
		_until = maxf(_until, now + life)
		visible = true
		(material_override as ShaderMaterial).set_shader_parameter("now", now)

	func _process(delta: float) -> void:
		now += delta
		if not visible:
			return
		if now > _until + 1.0:
			visible = false
			multimesh.visible_instance_count = 0
			_next = 0
		else:
			(material_override as ShaderMaterial).set_shader_parameter("now", now)


## Upright strips of light that rise from points scattered round a place, stand and fade.
class Shafts extends MultiMeshInstance3D:
	var _look: ShaderMaterial
	var _time := 0.0
	var _ends := 0.0

	func setup(args: Dictionary) -> void:
		var at: Vector3 = args.get("position", Vector3.ZERO)
		var radius := float(args.get("radius", 6.0))
		var height := float(args.get("height", 6.0))
		var seconds := float(args.get("seconds", 1.5))
		var count := maxi(int(args.get("count", 10)), 1)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		mm.mesh = quad
		mm.instance_count = count
		for i in count:
			# (spread round the circle, so that they do not clump)
			var a := TAU * (i + randf() * 0.7) / count
			var p: Vector3 = Me._floor(args.get("world"),
				at + Vector3(sin(a), 0.0, cos(a)) * radius * sqrt(randf_range(0.12, 1.0)))
			var size := Vector3(randf_range(0.9, 2.6), height * randf_range(0.5, 1.0), 1.0)
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(size), p))
			var wait := randf() * 0.25 * seconds
			mm.set_instance_custom_data(i, Color(wait, seconds - wait * 0.5, 0.0, 0.0))
			_ends = maxf(_ends, wait * 0.5 + seconds)
		multimesh = mm
		custom_aabb = AABB(at - Vector3(radius + 2.0, 4.0, radius + 2.0), Vector3(radius * 2.0 + 4.0, height + 8.0, radius * 2.0 + 4.0))
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_look = Me._material("shafts")
		# (greyer than the light itself: in the open air it is mostly the damp it shines on)
		var glow: Color = args.get("color", Me.LIGHT)
		_look.set_shader_parameter("light", glow.lerp(Color(0.55, 0.72, 0.8), 0.45))
		material_override = _look

	func _process(delta: float) -> void:
		_time += delta
		_look.set_shader_parameter("now", _time)
		if _time > _ends:
			queue_free()


## Jagged lines of light running out from a point over the ground.
class Cracks extends MeshInstance3D:
	var _look: ShaderMaterial
	var _time := 0.0
	var _grow := 1.0
	var _hold := 2.0

	func setup(args: Dictionary) -> void:
		var at: Vector3 = args.get("position", Vector3.ZERO)
		var radius := float(args.get("radius", 8.0))
		var world: Variant = args.get("world")
		_grow = float(args.get("grow", 1.0))
		_hold = float(args.get("hold", 2.0))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(at.x * 131.0) ^ int(at.z * 317.0)
		var arms := 9
		for i in arms:
			var a := TAU * i / arms + rng.randf_range(-0.25, 0.25)
			_arm(st, world, rng, at, a, 0.6, radius * rng.randf_range(0.65, 1.0), radius, 0.44)
		mesh = st.commit()
		# (the grass lies down round them, or it would hide them; not in the loading's warm-up, which has no world)
		if world is World:
			GroundMarks.press(at, radius * 0.9)
		_look = Me._material("cracks")
		# drawn before the other see-through things on the ground: a red warning lies over them, never under
		_look.render_priority = -1
		_look.set_shader_parameter("light", args.get("color", Me.LIGHT))
		material_override = _look
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	func _arm(st: SurfaceTool, world: Variant, rng: RandomNumberGenerator, at: Vector3, a: float, from: float, to: float,
			radius: float, width: float) -> void:
		var steps := maxi(int((to - from) / 0.5), 2)
		var p := at + Vector3(sin(a), 0.0, cos(a)) * from
		var before: Array = []
		var turn := 0.0
		for i in steps + 1:
			var d := from + (to - from) * i / steps
			var side := Vector3(cos(a + turn), 0.0, -sin(a + turn))
			var w := width * (1.0 - 0.85 * i / steps)
			var row: Array = []
			for edge: float in [-1.0, 1.0]:
				var v: Vector3 = Me._floor(world, p + side * w * edge)
				row.append([v + Vector3(0.0, 0.22, 0.0), Vector2(d / radius, edge)])
			if not before.is_empty():
				for corner: Array in [before[0], before[1], row[1], before[0], row[1], row[0]]:
					st.set_uv(corner[1])
					st.add_vertex(corner[0])
			before = row
			if i == steps / 2 and width > 0.2:
				_arm(st, world, rng, at, a + (0.6 if rng.randf() < 0.5 else -0.6), d, lerpf(d, to, 0.75), radius, width * 0.5)
			turn = rng.randf_range(-0.75, 0.75)
			p += Vector3(sin(a + turn), 0.0, cos(a + turn)) * (to - from) / steps

	func _process(delta: float) -> void:
		_time += delta
		_look.set_shader_parameter("grown", clampf(_time / maxf(_grow, 0.01), 0.0, 1.0) * 1.05)
		var over := _time - _grow - _hold
		_look.set_shader_parameter("fade", clampf(1.0 - over / 1.2, 0.0, 1.0))
		if over > 1.2:
			queue_free()


## A ring of dust driven out along the ground, the grass bowing as it passes.
class Pressure extends Node3D:
	const SPEED := 30.0
	var world: Variant
	var at := Vector3.ZERO
	var radius := 30.0
	var _r := 3.0

	func _process(delta: float) -> void:
		var motes := FxMotes.of(get_parent())
		var before := _r
		_r += SPEED * delta
		var far := 1.0 - _r / radius
		if far <= 0.0:
			queue_free()
			return
		var ring := int(_r * 1.1)
		for i in FxMotes.some(ring * delta * 14.0, at):
			var a := randf() * TAU
			var out := Vector3(sin(a), 0.0, cos(a))
			var p: Vector3 = Me._floor(world, at + out * lerpf(before, _r, randf()))
			motes.puff(p + Vector3(0.0, 0.4, 0.0), out * SPEED * 0.45 * far + Vector3(0.0, randf_range(0.2, 1.0), 0.0),
				Color(Me.PALE_DUST, 0.34 * far + 0.08), randf_range(0.5, 1.0), 0.6, 2.2, 3.0, 0.1)
		if int(before / 2.5) != int(_r / 2.5) and world is World:
			for i in int(TAU * _r / 3.0):
				var a := TAU * i / int(TAU * _r / 3.0)
				GroundMarks.press(at + Vector3(sin(a), 0.0, cos(a)) * _r, 1.7)


## Birds flying up and away.
class Flock extends MultiMeshInstance3D:
	const TIME := 5.5
	var _birds: Array = []  # [position, velocity, phase]
	var _time := 0.0

	func setup(args: Dictionary) -> void:
		var at: Vector3 = args.get("position", Vector3.ZERO)
		var count := int(args.get("count", 36))
		var world: Variant = args.get("world")
		for i in count:
			var a := randf() * TAU
			var out := Vector3(sin(a), 0.0, cos(a))
			var p: Vector3 = Me._floor(world, at + out * randf_range(3.0, 16.0))
			_birds.append([p + Vector3(0.0, 0.4, 0.0), out * randf_range(4.0, 10.0) + Vector3(0.0, randf_range(4.0, 9.0), 0.0),
				randf() * TAU])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Me._bird()
		mm.instance_count = count
		multimesh = mm
		custom_aabb = AABB(at - Vector3(90.0, 10.0, 90.0), Vector3(180.0, 90.0, 180.0))
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_process(0.0)

	func _process(delta: float) -> void:
		_time += delta
		if _time > TIME:
			queue_free()
			return
		for i in _birds.size():
			var bird: Array = _birds[i]
			bird[1] = (bird[1] as Vector3) + Vector3(0.0, (2.0 - (bird[1] as Vector3).y) * 0.5, 0.0) * delta
			bird[0] = (bird[0] as Vector3) + (bird[1] as Vector3) * delta
			var way: Vector3 = bird[1]
			var basis := Basis(Vector3.UP, atan2(-way.x, -way.z))
			var flap := sin(_time * 17.0 + float(bird[2]))
			var grown := minf(_time * 4.0, 1.0) * clampf((TIME - _time) / 1.0, 0.0, 1.0)
			multimesh.set_instance_transform(i, Transform3D(basis.scaled(Vector3(grown, grown * flap * 2.6, grown)), bird[0]))


## Dims the view for a moment: the sky seems to go dark as it rises.
class Dim extends Node:
	const DARKEST := 0.48
	var seconds := 4.0
	var _time := 0.0
	var _camera: Camera3D
	var _own: CameraAttributesPractical

	func _process(delta: float) -> void:
		_time += delta
		var camera := get_viewport().get_camera_3d()
		if camera != _camera:
			_give_back()
			if camera and camera.attributes == null:
				_camera = camera
				_own = CameraAttributesPractical.new()
				_camera.attributes = _own
		if _own:
			var deep := smoothstep(0.0, 0.9, _time) * smoothstep(0.0, 1.0, seconds - _time)
			_own.exposure_multiplier = lerpf(1.0, DARKEST, deep * (1.0 if Settings.values.camera_shake else 0.5))
		if _time >= seconds:
			queue_free()

	func _give_back() -> void:
		if _camera and is_instance_valid(_camera) and _camera.attributes == _own:
			_camera.attributes = null
		_camera = null
		_own = null

	func _exit_tree() -> void:
		_give_back()


## Before a blow: the earth shivers round it, cold light gathers in it and is drawn in.
class Buildup extends Node3D:
	var world: World
	var data: Dictionary
	var _light := OmniLight3D.new()
	var _time := 0.0
	var _owed := 0.0
	var _sparks := 0.0

	func setup(p_world: World, p_data: Dictionary) -> void:
		world = p_world
		data = p_data
		_light.light_color = Me.LIGHT
		_light.light_energy = 0.0
		_light.omni_range = 15.0
		_light.omni_attenuation = 1.2
		add_child(_light)
		var caster: Array = Me._caster(world, data)
		_light.omni_range = 15.0 * float(caster[2])
		Sfx.play_at("treant_creak", (caster[0] as Vector3) + Vector3(0.0, 6.0, 0.0))

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		var k := clampf(_time / maxf(float(data.windup), 0.01), 0.0, 1.0)
		var caster: Array = Me._caster(world, data)
		var at: Vector3 = caster[0]
		var size: float = caster[2]
		var heart := at + (Me._way(caster[1]) * 2.4 + Vector3(0.0, 5.6, 0.0)) * size
		var struck := _time >= float(data.windup)
		_light.global_position = heart
		_light.light_energy = (0.0 if struck else 3.6 * k * k) * Access.flash()
		if struck:
			return
		_owed += delta * (3.0 + 22.0 * k * k)
		while _owed >= 1.0:
			_owed -= 1.0
			Fx.play("treant_tremor", world.fx_root(), {"position": at, "radius": 5.0 * size, "count": 1.0, "world": world,
				"important": true})
		# motes of light drawn into it
		_sparks += delta * 34.0 * k
		var motes := FxMotes.of(world.fx_root())
		while _sparks >= 1.0:
			_sparks -= 1.0
			var from := heart + Vector3(randf_range(-1.0, 1.0), randf_range(-0.8, 0.8), randf_range(-1.0, 1.0)).normalized() \
				* randf_range(2.5, 4.5) * size
			motes.spark(from, (heart - from) * 2.6, Me.LIGHT, 0.34, 0.07, 0.07, 0.0, 0.0)
		Me._shake(world, at, 0.2 + 0.35 * k, 24.0)


## The arrival, over the windup of the attack it comes with: the ground trembles and cracks with light, birds go up,
## the sky dims, roots burst out in a ring, its hands come out and drag the rest after them.
class Emergence extends Node3D:
	var world: World
	var data: Dictionary
	var _time := 0.0
	var _owed := 0.0
	var _wisps := 0.0
	var _pressed := 0.0
	var _steps: Array = []  # [at what second, Callable], in order
	var _light := OmniLight3D.new()
	var _size := 1.0

	func setup(p_world: World, p_data: Dictionary) -> void:
		world = p_world
		data = p_data
		_size = Me._caster(world, data)[2]
		var at: Vector3 = data.points[0]
		var yaw: float = data.yaw
		var windup: float = data.windup
		_light.light_color = Me.LIGHT
		_light.light_energy = 0.0
		_light.omni_range = 18.0 * _size
		add_child(_light)
		_light.position = at + Vector3(0.0, 2.0, 0.0) * _size
		Sfx.play_at("treant_rumble", at, 2.0)
		Sfx.play("treant_rumble", -10.0)  # felt wherever one stands
		Me._play(world, "treant_cracks", {"position": at, "radius": 13.0 * _size, "grow": windup * 0.75, "hold": 5.0})
		# roughly where its hands break out (the arrival clip, tools/blender/treant_anim.py): right, ahead, seconds
		var hands: Array = [[3.6, 2.4, 1.3], [4.6, 3.7, 2.0], [-3.8, 2.6, 2.2], [-4.2, 3.4, 2.46]]
		_steps = [[0.35, func() -> void: Me._play(world, "treant_flock", {"position": at, "count": 40})],
			[0.5, _dim]]
		# [seconds of a 3.6 s coming, how many, how far out, how tall]: the light stands up out of the ground before it does
		for rise: Array in [[0.15, 7, 4.0, 3.5], [1.0, 14, 11.0, 6.0], [2.1, 14, 7.5, 9.0]]:
			var from := float(rise[0]) * windup / 3.6
			_steps.append([from, func() -> void:
				Me._play(world, "treant_shafts", {"position": at, "radius": rise[2] * _size, "count": rise[1],
					"height": rise[3] * _size, "seconds": windup - from + 0.3})])
		for hand: Array in hands:
			var p: Vector3 = Me._floor(world, at + (Me._way(yaw) * float(hand[1])
				+ Me._way(yaw - PI / 2.0) * float(hand[0])) * _size)
			_steps.append([float(hand[2]) * windup / 3.6, func() -> void:
				Me._play(world, "treant_eruption", {"position": p, "radius": 2.2 * _size, "force": 0.55})
				GroundMarks.press(p, 3.0 * _size)
				world.leave_mark("crater", p, Vector2.ONE * 4.0 * _size, randf() * TAU)
				Sfx.play_at("treant_erupt", p, -4.0)
				Me._shake(world, p, 0.75, Me.FELT)])
		_steps.append([1.15 * windup / 3.6, _roots])
		_steps.append([2.7 * windup / 3.6, func() -> void:
			Me._play(world, "treant_eruption", {"position": at, "radius": 4.0 * _size, "force": 0.9})
			Sfx.play_at("treant_erupt", at, -2.0)
			Me._shake(world, at, 0.85, Me.FELT)])
		_steps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])

	func _dim() -> void:
		var dim := Me.Dim.new()
		dim.seconds = float(data.windup) + 1.2
		world.fx_root().add_child(dim)

	## A ring of roots bursting out, leaning away from where it will stand.
	func _roots() -> void:
		var at: Vector3 = data.points[0]
		var spikes := Me.Spikes.new()
		world.fx_root().add_child(spikes)
		for i in 26:
			var a := TAU * i / 26.0 + randf() * 0.2
			var out := Vector3(sin(a), 0.0, cos(a))
			var p: Vector3 = Me._floor(world, at + out * randf_range(6.2, 8.2) * _size)
			spikes.add(p, out, randf_range(0.25, 0.6), randf_range(1.6, 4.6) * _size, randf_range(1.4, 2.6) * _size,
				randf() * 0.5, 0.22, randf_range(4.5, 6.0), 1.4)
			if i % 3 == 0:
				Me._play(world, "treant_eruption", {"position": p, "radius": _size, "force": 0.3})

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		var at: Vector3 = data.points[0]
		var k := clampf(_time / maxf(float(data.windup), 0.01), 0.0, 1.0)
		while not _steps.is_empty() and _time >= _steps[0][0]:
			(_steps.pop_front()[1] as Callable).call()
		if _time >= float(data.windup):
			_light.light_energy = 0.0
			return
		_light.light_energy = 7.0 * k * (0.8 + 0.2 * sin(_time * 23.0)) * Access.flash()
		_pressed -= delta
		if _pressed <= 0.0:
			_pressed = 0.7
			GroundMarks.press(at, 11.0 * _size)
		var motes := FxMotes.of(world.fx_root())
		_wisps += delta * 90.0 * k * FxMotes.share(at)
		while _wisps >= 1.0:
			_wisps -= 1.0
			var a := randf() * TAU
			var from: Vector3 = Me._floor(world, at + Vector3(sin(a), 0.0, cos(a)) * randf_range(0.5, 11.0 * k) * _size)
			motes.spark(from, Vector3(randf_range(-0.3, 0.3), randf_range(3.0, 11.0), randf_range(-0.3, 0.3)), Me.LIGHT,
				randf_range(0.5, 1.2), 0.12, 0.09, -1.0, 0.8)
		_owed += delta * (10.0 + 30.0 * k)
		while _owed >= 1.0:
			_owed -= 1.0
			Me._play(world, "treant_tremor", {"position": at, "radius": 10.0 * _size, "count": 1.0})
			if randf() < 0.3 * k:
				Me._play(world, "treant_fall", {"position": at, "height": 8.0 * k * _size, "radius": 4.0 * _size,
					"count": 3.0})
		Me._shake(world, at, 0.35 + 0.35 * k, Me.FELT)


## The wave of its slam as a running ridge: roots break out of the ground where the ring is and sink behind it, stones
## and dust go up with them. A thin line in the danger colour runs at its front, so that the jump can be timed.
class Ridge extends GroundWave:
	## Metres between two rows of roots, and between two roots of a row.
	const ROW := 0.85
	const APART := 1.15

	var world: World
	var _spikes: Node3D
	var _next := -1.0
	var _sounded := false

	func run(seconds: float) -> void:
		var r := EnemyAttacks.wave_radius(_data, seconds)
		var half := float(_data.width) * 0.5
		var tall: float = _data.height if float(_data.height) > 0.0 else 1.0
		_mesh.clear_surfaces()
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _look)
		_band(r - half, r + half * 0.7, 0.06, 0.06, 0.0, 0.1)
		_band(r + half * 0.7, r + half, 0.09, 0.09, 0.85, 0.6)
		_end()
		if _spikes == null:
			_spikes = Me.Spikes.new()
			world.fx_root().add_child(_spikes)
			_next = maxf(float(_data.from) - half, 1.0)
		if not _sounded:
			_sounded = true
			Sfx.play_at("treant_ridge", _data.points[0])
		var reach: float = maxf(_data.length, _data.from)
		var motes := FxMotes.of(world.fx_root())
		var clods: Variant = Me.Clods.of(world.fx_root())
		while _next <= minf(r + half * 0.5, reach):
			var ring := int(TAU * _next / APART)
			var shift := randf() * TAU
			for i in ring:
				var a := shift + TAU * i / ring + randf_range(-0.3, 0.3) / _next
				var out := Vector3(sin(a), 0.0, cos(a))
				var p := _at(out * (_next + randf_range(-0.35, 0.35)), -LIFT)
				if p == Vector3.INF:
					continue
				_spikes.call("add", p, out, randf_range(0.2, 0.75), tall * randf_range(0.9, 1.75), randf_range(1.1, 2.0),
					0.0, 0.07, randf_range(0.14, 0.3), 0.28)
				if i % 3 == 0 and randf() < FxMotes.share(p):
					motes.puff(p + Vector3(0.0, 0.5, 0.0), out * 2.0 + Vector3(0.0, randf_range(0.6, 2.4), 0.0), Me.DUST,
						randf_range(0.7, 1.3), 0.5, 2.0, 2.5, 0.2)
				if i % 2 == 0 and randf() < FxMotes.share(p):
					clods.fling(p + Vector3(0.0, 0.3, 0.0), out * randf_range(1.0, 4.0) + Vector3(0.0, randf_range(3.0, 7.0), 0.0),
						Me.EARTH if i % 4 else Me.STONE, Me._chunk(randf_range(0.08, 0.24)), randf_range(1.0, 1.8), p.y)
			_next += ROW
		Me._shake(world, (_data.points[0] as Vector3), 0.3, r + 12.0)


## The ring of roots as it closes: two rows of them round the middle but for the gap, and a thin line in the danger colour
## at their inner foot, so that how close it has come is seen at a glance. Radius and times come with the telegraph, so
## it closes as the server's does, for one who joins in the middle of it too.
class RingWall extends Node3D:
	const APART := 0.62
	const ROWS := 2

	var world: World
	var data: Dictionary
	var _age := 0.0
	var _roots := MultiMeshInstance3D.new()
	var _line := MeshInstance3D.new()
	var _mesh := ImmediateMesh.new()
	var _angles := PackedFloat32Array()
	var _shapes: Array[Basis] = []
	var _dust := 0.0

	func setup(p_world: World, p_data: Dictionary) -> void:
		world = p_world
		data = p_data
		var values: Dictionary = data.values
		_age = float(values.get("age", 0.0))
		var half := deg_to_rad(float(values.get("gap", 75.0))) * 0.5
		var count := int((TAU - half * 2.0) * float(values.get("from", 10.0)) / APART)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Me._spike()
		mm.instance_count = count * ROWS
		for i in mm.instance_count:
			var row := i % ROWS
			# (the ends of the gap stand exactly where the gap begins)
			var share := float(i / ROWS) / maxf(count - 1, 1.0)
			_angles.append(float(data.yaw) + lerpf(half + 0.02, TAU - half - 0.02, share))
			var tall := randf_range(1.5, 2.6) if row == 0 else randf_range(1.0, 2.0)
			_shapes.append(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(randf_range(1.1, 1.7), tall, randf_range(1.1, 1.7))))
		_roots.multimesh = mm
		var middle: Vector3 = data.points[0]
		var wide := float(values.get("from", 10.0)) + 3.0
		_roots.custom_aabb = AABB(middle - Vector3(wide, 8.0, wide), Vector3(wide * 2.0, 20.0, wide * 2.0))
		add_child(_roots)
		_line.mesh = _mesh
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.cull_mode = BaseMaterial3D.CULL_DISABLED
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.albedo_color = Color(Palette.DANGER, 0.85)
		_line.material_override = look
		add_child(_line)

	func _ready() -> void:
		_stand(0.0)

	func _process(delta: float) -> void:
		if world.paused or world.run_over:
			return
		var step := delta * Dials.of("enemy_time")
		_age += step
		_stand(step)

	func _stand(step: float) -> void:
		var values: Dictionary = data.values
		var time := maxf(float(values.get("time", 5.0)), 0.01)
		var radius := lerpf(float(values.get("from", 10.0)), float(values.get("to", 3.0)), clampf(_age / time, 0.0, 1.0))
		var half := float(values.get("half", 0.7))
		var middle: Vector3 = data.points[0]
		var up := clampf(_age / 0.2, 0.15, 1.0)
		# As it draws tight the roots crowd each other: every so many stand, and they stay below the eye.
		var each := maxi(int(float(values.get("from", 10.0)) * 0.45 / radius), 1)
		var low := clampf(radius / 4.5, 0.5, 1.0)
		var camera := get_viewport().get_camera_3d()
		for i in _angles.size():
			if (i / ROWS) % each != 0:
				_roots.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), middle))
				continue
			var out := Me._way(_angles[i])
			var p: Vector3 = Me._floor(world, middle + out * (radius + (-0.3 if i % ROWS == 0 else 0.35)))
			var lean := Basis(Vector3.UP.cross(-out).normalized(), 0.3 + 0.1 * sin(_age * 6.0 + i * 1.7))
			var basis := lean * _shapes[i]
			# those by the camera crouch, so that they never fill the view
			var near := 1.0
			if camera:
				near = clampf((Vector2(p.x - camera.global_position.x, p.z - camera.global_position.z).length() - 1.5) / 4.0,
					0.18, 1.0)
			basis = Basis.from_scale(Vector3(lerpf(0.6, 1.0, near), low * near, lerpf(0.6, 1.0, near))) * basis
			_roots.multimesh.set_instance_transform(i, Transform3D(basis, p - basis.y * (1.0 - up)))
		_mesh.clear_surfaces()
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var from := _angles[0]
		var to := _angles[_angles.size() - 1]
		for k in 65:
			var out := Me._way(lerpf(from, to, k / 64.0))
			for r: float in [radius - half, radius - half + 0.22]:
				_mesh.surface_add_vertex(Me._floor(world, middle + out * r) + Vector3(0.0, 0.12, 0.0))
		_mesh.surface_end()
		# the earth it ploughs up
		_dust += step * 30.0
		var motes := FxMotes.of(world.fx_root())
		while _dust >= 1.0:
			_dust -= 1.0
			var out := Me._way(_angles[randi() % _angles.size()])
			var p: Vector3 = Me._floor(world, middle + out * radius)
			motes.puff(p + Vector3(0.0, 0.3, 0.0), -out * 1.2 + Vector3(0.0, randf_range(0.4, 1.4), 0.0), Me.DUST,
				randf_range(0.7, 1.4), 0.5, 1.8, 2.0, 0.2)


## The light that swells in a marked root before it bursts.
class Swell extends OmniLight3D:
	var seconds := 1.0
	var _time := 0.0

	func _ready() -> void:
		light_color = Me.LIGHT
		omni_range = 7.0
		light_energy = 0.0

	func _process(delta: float) -> void:
		_time += delta * Dials.of("enemy_time")
		var k := clampf(_time / maxf(seconds, 0.01), 0.0, 1.0)
		light_energy = 7.0 * k * k * Access.flash() * (1.0 if _time < seconds else 0.0)


## A marked root: a knot of roots that writhes as it crawls, a heart of cold light in it, and a thin shaft of that light
## standing up from it, so that it is found from far off.
class Root extends Node3D:
	const LIMBS := 9

	var world: World
	var _limbs: Array[MeshInstance3D] = []
	var _rest: Array[Basis] = []
	var _heart := MeshInstance3D.new()
	var _time := 0.0
	var _was := Vector3.INF
	var _dust := 0.0

	func _init() -> void:
		for i in LIMBS:
			var limb := MeshInstance3D.new()
			limb.mesh = Me._spike()
			var a := TAU * i / LIMBS + randf() * 0.4
			var out := Vector3(sin(a), 0.0, cos(a))
			# three stand tall in the middle, the rest claw at the ground round them
			var tall := i % 3 == 0
			var size := Vector3(2.2, randf_range(2.0, 2.6), 2.2) if tall else Vector3(1.5, randf_range(1.0, 1.5), 1.5)
			var basis := Basis(Vector3.UP.cross(out).normalized(), 0.25 if tall else 1.05) * Basis.from_scale(size)
			limb.position = out * (0.2 if tall else 0.45)
			limb.basis = basis
			add_child(limb)
			_limbs.append(limb)
			_rest.append(basis)
		var ball := SphereMesh.new()
		ball.radius = 0.34
		ball.height = 0.68
		_heart.mesh = ball
		_heart.position = Vector3(0.0, 0.9, 0.0)
		var lit := StandardMaterial3D.new()
		lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lit.albedo_color = Me.LIGHT
		_heart.material_override = lit
		add_child(_heart)
		var shaft := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.45, 7.0)
		shaft.mesh = quad
		shaft.position = Vector3(0.0, 4.5, 0.0)
		var fade := Gradient.new()
		fade.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
		fade.set_color(1, Color(1.0, 1.0, 1.0, 0.7))
		var texture := GradientTexture2D.new()
		texture.gradient = fade
		texture.fill_from = Vector2(0.0, 0.0)
		texture.fill_to = Vector2(0.0, 1.0)
		var beam := StandardMaterial3D.new()
		beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		beam.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		beam.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		beam.albedo_color = Color(Me.LIGHT, 0.5)
		beam.albedo_texture = texture
		shaft.material_override = beam
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shaft)

	func _process(delta: float) -> void:
		_time += delta
		for i in _limbs.size():
			var wave := sin(_time * (7.0 if i % 3 else 3.5) + i * 2.1)
			_limbs[i].basis = Basis(Vector3.RIGHT.rotated(Vector3.UP, i * 1.3), wave * 0.22) * _rest[i]
		_heart.scale = Vector3.ONE * (1.0 + 0.18 * sin(_time * 8.0))
		if world == null or not is_inside_tree():
			return
		var moved := _was.distance_to(global_position) if _was != Vector3.INF else 0.0
		_was = global_position
		_dust += moved
		if _dust > 0.7:
			_dust = 0.0
			FxMotes.of(world.fx_root()).puff(global_position + Vector3(0.0, 0.2, 0.0), Vector3(0.0, randf_range(0.3, 1.0), 0.0),
				Me.DUST, 0.9, 0.4, 1.6, 1.8, 0.1)
			(Me.Clods.of(world.fx_root()) as Me.Clods).fling(global_position + Vector3(0.0, 0.2, 0.0),
				Vector3(randf_range(-1.5, 1.5), randf_range(2.0, 4.0), randf_range(-1.5, 1.5)), Me.EARTH,
				Me._chunk(randf_range(0.08, 0.18)), 1.0, global_position.y)
