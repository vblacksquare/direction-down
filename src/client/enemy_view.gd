class_name EnemyView
extends Node3D
## Client side of EnemyWorld: decodes snapshots and draws every enemy of a type
## with one MultiMesh (one draw call per type), moving smoothly between two snapshots.

const FLASH_TIME := 0.08

## Extrapolate this far past the last update when the next one is late.
const MAX_OVERSHOOT := 1.25
## Longest time one step is spread over.
const MAX_STEP_TIME := 0.25
## Ground speed (m/s) that starts the walk cycle and the one below which it stops.
const WALK_SPEED := 0.6
const STOP_SPEED := 0.3
## A model with its own run clip runs above this many times the speed its walk was made for.
const RUN_FROM := 1.6
## A flyer climbing or sinking faster than this (m/s) plays fly_up or fly_down.
const FLY_CLIMB_FROM := 0.4
## Positions are quantized, so the measured speed is smoothed over about this long.
const SPEED_SMOOTHING := 0.2
## Cross-fade between two clips of an animated enemy.
const FADE_TIME := 0.15
## Climbers: how high above the ground under them counts as being on a wall, and how fast they turn onto
## it and back (1 / seconds).
const ON_WALL := 0.1
const TILT_RATE := 12.0


## A heavy blow (jolt()): the body freezes and shudders for JOLT_HOLD seconds, then is thrown over away from
## the blow and swings back upright. JOLT_PUSH metres and JOLT_TILT radians at power 1.
const JOLT_HOLD := 0.07
const JOLT_TIME := 0.42
const JOLT_PUSH := 0.3
const JOLT_TILT := 0.5


## Playback state of one animated enemy.
class Pose:
	var gen := -1
	var clip: EnemyAnim.Clip
	var time := 0.0
	var attack := 0  # the server's attack counter last seen
	var from := 0.0  # texture frame the cross-fade starts from
	var fade := 1.0
	var hurt := false  # hit since the last frame: the hurt clip starts
	var reaction: EnemyAnim.Clip  # the hurt clip being played, plays to its end


## slot -> [gen, type, position, yaw, health, from position, from yaw, start time, duration, tick,
## attack counter, speed]
## Enemies are updated at different rates, so each one moves from where it is drawn now to its
## newest position over the time between its last two updates.
var cur: Dictionary = {}
## The newest server tick an enemy packet came from, and when it came.
var _newest_tick := 0
var _newest_at := 0.0
var _poses: Dictionary = {}  # slot -> Pose
## Per type: the baked animation, null for a static model.
var _anims: Array[EnemyAnim] = []
var _level: Level
var _mask_tick := -1
var _paused := false
var _visuals := true
var _defs: Array[EnemyDef] = []
var _layers: Array[MultiMeshInstance3D] = []
## Per type: uniform scale fitting the mesh to the definition's height, and how far its origin sits
## above the enemy's feet (models stand on their origin, the fallback prism is centred).
var _scales: PackedFloat32Array = []
var _lifts: PackedFloat32Array = []
## Per type: the colour its instances take when nothing tints them. The type's own colour for models
## drawn in the game's body and neon materials; white for creatures painted in their own colours (stone,
## chitin, fire), which the instance colour would otherwise dye.
var _base_colors: PackedColorArray = []
var _flash: Dictionary = {}  # slot -> seconds left
## Per type: walks up walls (EnemyDef.climbs). Per climbing enemy: its pitch now, radians (+ nose up).
var _climbs: Array[bool] = []
var _tilts: Dictionary = {}  # slot -> float
## Enemies that are ground for climbers (all but flyers) by 1 m cell, Vector2i -> slots; built once a frame,
## when a climber is first found up off the level.
var _bodies: Dictionary = {}
var _bodies_frame := -1
## Backs as a floor for the predicted player, from where the enemies are drawn; built once a frame when
## first asked for (backs()).
var _backs := BackField.new()
var _backs_frame := -1
var _effects: Dictionary = {}  # slot -> [gen, effect index]
var _jolts: Dictionary = {}  # slot -> [gen, seconds since the blow, direction, power]

static var _shader: Shader


func setup(with_visuals: bool, level: Level) -> void:
	_level = level
	_visuals = with_visuals
	_defs = EnemyWorld.type_table()
	for def in _defs:
		_climbs.append(def.climbs)
	if not _visuals:
		return
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type spatial;
#include "res://src/client/toon_light.gdshaderinc"
#include "res://src/client/vat.gdshaderinc"
// Cel lit like the rest of the game, with a rim in the light's colour so the dark bodies keep an edge.
// Kept low on purpose: hundreds of enemies on screen must not wash the picture out with bloom.
// Hit flash passes a colour above 1.0, so it still stands out.
uniform float albedo = 0.25;
uniform float glow = 0.35;
uniform bool use_vat = false;
void vertex() {
	if (use_vat) {
		vec3 position;
		vec3 normal;
		vec3 outline_normal;
		vat_sample(UV.x, INSTANCE_CUSTOM, position, normal, outline_normal);
		VERTEX = position;
		NORMAL = normal;
	}
}
void fragment() {
	ALBEDO = COLOR.rgb * albedo;
	EMISSION = COLOR.rgb * glow;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
"""
	# Models: dark body that only hints at the type colour, and bright "neon" parts.
	var body := _material(0.06, 0.03)
	var neon := _material(0.3, 1.0)
	var plain := _material(0.25, 0.35)
	for def in _defs:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var mmi := MultiMeshInstance3D.new()
		var model := Models.mesh(def.model) if not def.model.is_empty() else null
		var anim := EnemyAnim.of(def.model) if model else null
		var texture := Models.vat_texture(anim) if anim else null
		if texture == null:
			anim = null
		_anims.append(anim)
		if model:
			if anim:
				mm.use_custom_data = true
				var outline := Palette.animated_outline()
				Models.set_vat(outline, anim, texture)
				mmi.material_overlay = outline
				var own_body := _material(0.06, 0.03)
				var own_neon := _material(0.3, 1.0)
				own_body.set_shader_parameter("use_vat", true)
				own_neon.set_shader_parameter("use_vat", true)
				mm.mesh = Models.animated(model, anim, texture, own_body, own_neon)
			else:
				mm.mesh = Models.with_materials(Models.with_outline_normals(model), body, neon)
				mmi.material_overlay = Palette.outline(true)
			_scales.append(def.height / maxf(model.get_aabb().end.y, 0.01))
			_lifts.append(0.0)
			_base_colors.append(Color.WHITE if Models.has_own_colors(model) else def.color)
		else:
			mm.mesh = _mesh_for(def)
			mmi.material_override = plain
			mmi.material_overlay = Palette.outline(false)
			_scales.append(1.0)
			_lifts.append(def.height * 0.5)
			_base_colors.append(def.color)
		mm.instance_count = 64
		mm.visible_instance_count = 0
		mmi.multimesh = mm
		add_child(mmi)
		_layers.append(mmi)


func _material(albedo: float, glow: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("albedo", albedo)
	mat.set_shader_parameter("glow", glow)
	mat.set_shader_parameter("rim_light", 0.35)
	return mat


## One enemy packet (see EnemyCodec). Packets may arrive late, out of order or not at all.
func push(b: PackedByteArray, tick: int, now: float) -> void:
	var t := Perf.begin()
	var packet := EnemyCodec.decode(_level, b)
	if tick > _newest_tick:
		_newest_tick = tick
		_newest_at = now
	if packet.has_mask and tick > _mask_tick:
		_mask_tick = tick
		var mask: PackedByteArray = packet.mask
		for slot: int in cur.keys():
			if cur[slot][9] < tick and ((slot >> 3) >= mask.size() or not mask[slot >> 3] & (1 << (slot & 7))):
				cur.erase(slot)
				_tilts.erase(slot)
	for r: Array in packet.records:
		var slot: int = r[0]
		var old: Variant = cur.get(slot)
		if old == null:
			if tick >= _mask_tick:
				cur[slot] = [r[1], r[2], r[3], r[4], r[5], r[3], r[4], now, 1.0 / 30.0, tick, r[6], 0.0]
		elif tick > old[9]:
			if old[0] != r[1]:
				cur[slot] = [r[1], r[2], r[3], r[4], r[5], r[3], r[4], now, 1.0 / 30.0, tick, r[6], 0.0]
				continue
			var a := _progress(old, now)
			var from: Vector3 = (old[5] as Vector3).lerp(old[2], a)
			var from_yaw := lerp_angle(old[6], old[3], a)
			var elapsed := (tick - int(old[9])) * NetConst.PHYS_DT
			var duration := clampf(elapsed, 1.0 / 30.0, MAX_STEP_TIME)
			if r[6] != old[10] and _visuals:
				_attack_sound(r[2], r[3])
			var moved: Vector3 = r[3] - old[2]
			# A climber on a wall walks up and down it.
			var climbs: bool = r[2] < _climbs.size() and _climbs[r[2]]
			var step := moved.length() if climbs else Vector2(moved.x, moved.z).length()
			var speed := lerpf(old[11], step / elapsed, 1.0 - exp(-elapsed / SPEED_SMOOTHING))
			cur[slot] = [r[1], r[2], r[3], r[4], r[5], from, from_yaw, now, duration, tick, r[6], speed]
	Perf.end("enemy_decode", t)


## The view tick: the newest server tick heard of, moved on by the time since (0: nothing yet). Sent with
## input; what it means for each enemy is told in LagCompensation.
func view_tick(now: float) -> int:
	if _newest_tick == 0:
		return 0
	return _newest_tick + clampi(roundi((now - _newest_at) / NetConst.PHYS_DT), 0, LagCompensation.MAX_REWIND_TICKS)


## A new attack the server counted: its sound where the enemy is.
func _attack_sound(type: int, at: Vector3) -> void:
	if type < _defs.size() and _defs[type].attack_sound != "":
		Sfx.play_at(_defs[type].attack_sound, at)


func set_paused(value: bool) -> void:
	_paused = value


func _progress(c: Array, now: float) -> float:
	return clampf((now - float(c[7])) / float(c[8]), 0.0, 1.0 if _paused else MAX_OVERSHOOT)


## Replaces the tinted enemies of slots [from, to) (EnemyWorld.effect_events).
func set_effects(b: PackedByteArray, from: int, to: int) -> void:
	for slot: int in _effects.keys():
		if slot >= from and slot < to:
			_effects.erase(slot)
	for o in range(0, b.size() - 3, 4):
		_effects[b.decode_u16(o)] = [b[o + 2], b[o + 3]]


func flash(slot: int) -> void:
	_flash[slot] = FLASH_TIME


## A heavy blow landed on an enemy, coming along `dir` (level, length 1): it shows on the whole body.
func jolt(slot: int, dir: Vector3, power: float) -> void:
	if cur.has(slot):
		_jolts[slot] = [cur[slot][0], 0.0, dir, power]


## The enemies drawn in front of a point, like EnemyWorld.in_cone: slot -> the middle of its body.
func in_cone(origin: Vector3, forward: Vector3, reach: float, cos_half_angle: float) -> Dictionary:
	var out := {}
	var flat := Vector3(forward.x, 0.0, forward.z).normalized()
	var now := Time.get_ticks_msec() / 1000.0
	for slot: int in cur:
		var c: Array = cur[slot]
		if c[1] >= _defs.size():
			continue
		var def := _defs[c[1]]
		var at := (c[5] as Vector3).lerp(c[2], _progress(c, now)) + Vector3(0.0, def.height * 0.5, 0.0)
		var d := at - origin
		if d.length() > reach + def.radius:
			continue
		if d.length() < 0.8 or Vector3(d.x, 0.0, d.z).normalized().dot(flat) >= cos_half_angle:
			out[slot] = at
	return out


## Where a ray meets the first enemy drawn on it, like EnemyWorld.raycast; `to` if there is none.
func ray_end(from: Vector3, to: Vector3) -> Vector3:
	var best := from.distance_to(to)
	var dir := from.direction_to(to)
	var now := Time.get_ticks_msec() / 1000.0
	for slot: int in cur:
		var c: Array = cur[slot]
		if c[1] >= _defs.size():
			continue
		var def := _defs[c[1]]
		var d := (c[5] as Vector3).lerp(c[2], _progress(c, now)) + Vector3(0.0, def.height * 0.5, 0.0) - from
		var t := d.dot(dir)
		var r := def.radius * 1.2
		if t >= 0.0 and t < best and d.length_squared() - t * t <= r * r:
			best = t
	return from + dir * best


## An enemy took a hit: its hurt clip plays, if its model has one (AnimStates.KEEP_IF_MISSING).
func hurt(slot: int) -> void:
	var p: Pose = _poses.get(slot)
	if p:
		p.hurt = true


func _process(delta: float) -> void:
	if not _visuals:
		return
	var t0 := Perf.begin()
	var counts: Array[int] = []
	counts.resize(_layers.size())
	for slot in _flash.keys():
		_flash[slot] -= delta
		if _flash[slot] <= 0.0:
			_flash.erase(slot)
	var now := Time.get_ticks_msec() / 1000.0
	for slot in cur:
		var c: Array = cur[slot]
		var t: int = c[1]
		if t >= _layers.size():
			continue
		var a := _progress(c, now)
		var p: Vector3 = (c[5] as Vector3).lerp(c[2], a)
		var y := lerp_angle(c[6], c[3], a)
		var mm := _layers[t].multimesh
		var n := counts[t]
		if n >= mm.instance_count:
			mm.instance_count = mm.instance_count * 2
		var basis := Basis(Vector3.UP, y)
		if _climbs[t]:
			basis = basis * Basis(Vector3.RIGHT, _tilt(slot, t, p, y, delta))
		var frozen := false
		if _jolts.has(slot):
			var jolt := _jolted(slot, c[0], delta)
			frozen = jolt[2]
			p += jolt[0]
			basis = (jolt[1] as Basis) * basis
		basis = basis.scaled(Vector3.ONE * _scales[t])
		mm.set_instance_transform(n, Transform3D(basis, p + Vector3(0.0, _lifts[t], 0.0)))
		var color := _base_colors[t]
		var fx: Variant = _effects.get(slot)
		if fx != null and fx[0] == c[0]:
			# Brighter than the body so the tint reads through the glow, with a slow pulse.
			color = Effects.defs()[fx[1]].color * (1.8 + 0.6 * sin(now * 12.0 + slot))
		mm.set_instance_color(n, Color(4.0, 4.0, 4.0) if _flash.has(slot) else color)
		if _anims[t]:
			mm.set_instance_custom_data(n, _animate(slot, c, _anims[t], _scales[t], _defs[t].fly_height > 0.0,
					0.0 if _paused or frozen else delta))
		counts[t] = n + 1
	for t in _layers.size():
		_layers[t].multimesh.visible_instance_count = counts[t]
	Perf.end("enemy_render", t0)


## What a blow does to an enemy's body now: [offset, turn, whether its animation stands still].
func _jolted(slot: int, gen: int, delta: float) -> Array:
	var j: Array = _jolts[slot]
	j[1] += 0.0 if _paused else delta
	if j[0] != gen or j[1] >= JOLT_TIME:
		_jolts.erase(slot)
		return [Vector3.ZERO, Basis.IDENTITY, false]
	var dir: Vector3 = j[2]
	var power: float = j[3] * minf(1.0, EnemyWorld.KNOCK_RADIUS / _defs[cur[slot][1]].radius)
	if j[1] < JOLT_HOLD:
		return [dir * (0.06 * power * sin(j[1] * 190.0)), Basis.IDENTITY, true]
	var t: float = (j[1] - JOLT_HOLD) / (JOLT_TIME - JOLT_HOLD)
	# Out at once, back slowly, a little past upright.
	var swing := smoothstep(0.0, 0.12, t) * (1.0 - t) * cos(t * 4.5)
	var axis := Vector3.UP.cross(dir).normalized()
	return [dir * (JOLT_PUSH * power * swing), Basis(axis, JOLT_TILT * power * swing), false]


## Enemies' backs as one floor (BackField) for the predicted player, where they are drawn now: the player
## lands on what he sees. Built once a frame when first asked for, also for the replays after a correction.
func backs() -> BackField:
	var frame := Engine.get_process_frames()
	if _backs_frame != frame:
		_backs_frame = frame
		_backs.clear()
		var now := Time.get_ticks_msec() / 1000.0
		for slot: int in cur:
			var c: Array = cur[slot]
			var t: int = c[1]
			if t < _defs.size() and _defs[t].fly_height <= 0.0:
				_backs.add((c[5] as Vector3).lerp(c[2], _progress(c, now)), _defs[t].radius, _defs[t].height)
	return _backs


## A climber's pitch, eased towards the wall it is on. The server faces a climber to the wall going up and
## away from it going down (EnemyWorld._climb), so heights alone tell which. Up off the level, it may be on
## another enemy: nose up, belly to it, while climbing its side; level on its back. Otherwise a level wall
## ahead higher than the enemy turns it nose up, one behind nose down; with neither it is dropping, level.
func _tilt(slot: int, type: int, p: Vector3, yaw: float, delta: float) -> float:
	var target := 0.0
	if p.y > _level.height_at(p.x, p.z) + ON_WALL:
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var body := _on_body(slot, p, fwd, _defs[type].radius)
		if body > 0:
			target = PI * 0.5
		elif body < 0:
			var ahead := p + fwd * Level.HCELL
			var behind := p - fwd * Level.HCELL
			if _level.height_at(ahead.x, ahead.z) > p.y:
				target = PI * 0.5
			elif _level.height_at(behind.x, behind.z) > p.y - ON_WALL:
				target = -PI * 0.5
	var tilt: float = _tilts.get(slot, target)
	tilt = lerpf(tilt, target, 1.0 - exp(-delta * TILT_RATE))
	_tilts[slot] = tilt
	return tilt


## Whether a climber at `p` looking along `fwd` is on another enemy (positions as last received):
## 1 climbing the side of one it touches ahead, whose back is above it; 0 standing on a back; -1 neither.
func _on_body(slot: int, p: Vector3, fwd: Vector3, radius: float) -> int:
	var frame := Engine.get_process_frames()
	if _bodies_frame != frame:
		_bodies_frame = frame
		_bodies.clear()
		for s: int in cur:
			var t: int = cur[s][1]
			if t < _defs.size() and _defs[t].fly_height <= 0.0:
				var q: Vector3 = cur[s][2]
				var key := Vector2i(floori(q.x), floori(q.z))
				if _bodies.has(key):
					_bodies[key].append(s)
				else:
					_bodies[key] = [s]
	var found := -1
	var cx := floori(p.x)
	var cz := floori(p.z)
	for z in range(cz - 2, cz + 3):
		for x in range(cx - 2, cx + 3):
			for s: int in _bodies.get(Vector2i(x, z), []):
				if s == slot:
					continue
				var c: Array = cur[s]
				var def := _defs[c[1]]
				var q: Vector3 = c[2]
				var d := Vector3(q.x - p.x, 0.0, q.z - p.z)
				var touch := def.radius + radius
				if d.length_squared() > touch * touch:
					continue
				var top := q.y + def.height
				if top > p.y + 0.15 and q.y < p.y + 0.5 and d.normalized().dot(fwd) > 0.3:
					return 1
				if absf(top - p.y) <= 0.15:
					found = 0
	return found


## Advances an enemy's animation and returns its instance data: (frame a, frame b, blend). The state goes
## to a clip through EnemyAnim.clip(), so a model without a clip plays its nearest stand-in (AnimStates).
## "attack" plays once per new attack and "hurt" once per hit; otherwise the movement picks the state:
## "idle", "walk" or "run" by the enemy's speed on the ground, and for a flyer "fly_up" or "fly_down" when it
## climbs or sinks, "walk" when it flies along, "hover" when it holds still.
func _animate(slot: int, c: Array, anim: EnemyAnim, size: float, flies: bool, delta: float) -> Color:
	var p: Pose = _poses.get(slot)
	if p == null or p.gen != c[0]:
		p = Pose.new()
		p.gen = c[0]
		p.attack = c[10]
		p.clip = anim.idle
		p.time = _phase(slot, anim.idle)
		_poses[slot] = p
	var speed: float = c[11]
	# A one-shot clip (the attack, a hurt) plays to its end before the movement takes over again.
	var one_shot := (p.clip == anim.attack or p.clip == p.reaction) and not p.clip.loop \
			and p.time < p.clip.duration()
	var attacking := one_shot and p.clip == anim.attack
	if attacking:
		p.hurt = false  # the blow goes on through a hit
	if p.attack != c[10]:
		p.attack = c[10]
		p.hurt = false
		_play(p, anim.attack, 0.0)
	elif p.hurt and not attacking:
		p.hurt = false
		var hurt := anim.pick("hurt", slot + p.gen)
		if hurt:
			p.reaction = hurt
			_play(p, hurt, 0.0)
	elif not one_shot:
		var next := anim.clip(_moving_state(p, c, anim, size, flies))
		if next != p.clip:
			_play(p, next, _phase(slot, next) if next.loop else 0.0)
	# Feet keep pace with the ground: a slowed enemy walks slowly, a big one takes longer strides.
	var rate := 1.0
	if p.clip.loop and p.clip.speed > 0.0:
		rate = clampf(speed / (p.clip.speed * size), 0.5, 2.0)
	p.time += delta * rate
	p.fade = minf(p.fade + delta / FADE_TIME, 1.0)
	var f := p.clip.frames_at(p.time)
	if p.fade < 1.0:
		return Color(p.from, f.y if f.z > 0.5 else f.x, p.fade, 0.0)
	return Color(f.x, f.y, f.z, 0.0)


## The movement state of an enemy now (see _animate).
func _moving_state(p: Pose, c: Array, anim: EnemyAnim, size: float, flies: bool) -> String:
	var speed: float = c[11]
	var walking := p.clip == anim.move or p.clip == anim.clip("run")
	var moving := speed > (STOP_SPEED if walking else WALK_SPEED)
	if flies:
		var climb: float = ((c[2] as Vector3).y - (c[5] as Vector3).y) / maxf(float(c[8]), 0.001)
		# A model with nothing for climbing or sinking but idle keeps flying along with its walk.
		if climb > FLY_CLIMB_FROM and not (moving and anim.clip("fly_up") == anim.idle):
			return "fly_up"
		if climb < -FLY_CLIMB_FROM and not (moving and anim.clip("fly_down") == anim.idle):
			return "fly_down"
		return "walk" if moving else "hover"
	if not moving:
		return "idle"
	# A model with a run of its own runs when it goes much faster than its walk was made for.
	if anim.move.speed > 0.0 and anim.has_own("run") and speed > anim.move.speed * size * RUN_FROM:
		return "run"
	return "walk"


func _play(p: Pose, clip: EnemyAnim.Clip, time: float) -> void:
	if p.fade > 0.5:  # otherwise the drawn pose is still mostly the one faded from
		var f := p.clip.frames_at(p.time)
		p.from = f.y if f.z > 0.5 else f.x
	p.fade = 0.0
	p.clip = clip
	p.time = time


## Spreads a looping clip over a crowd, so it doesn't step and breathe as one.
func _phase(slot: int, clip: EnemyAnim.Clip) -> float:
	return fposmod(slot * 0.618, 1.0) * clip.duration()


func _mesh_for(def: EnemyDef) -> Mesh:
	var m := PrismMesh.new()
	m.size = Vector3(def.radius * 1.8, def.height, def.radius * 2.6)
	return m
