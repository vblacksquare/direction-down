class_name EnemyAnim
extends RefCounted
## Metadata of a model animated by tools/blender/vat.py (format: tools/blender/ANIMATION.md): the clips and
## the layout of its animation texture (of vertices, or of bones), read by the client, and the sockets, for server
## and client.


class Clip:
	var start := 0
	var frames := 1
	var fps := 30.0
	var loop := true
	## Ground speed of a walk cycle, m/s in model units; 0 when the clip has none.
	var speed := 0.0

	func duration() -> float:
		return (frames if loop else frames - 1) / fps

	## The texture frames around time t and the weight of the second one.
	func frames_at(t: float) -> Vector3:
		var x := fposmod(t * fps, frames) if loop else clampf(t * fps, 0.0, frames - 1)
		var a := int(x)
		var b := (a + 1) % frames if loop else mini(a + 1, frames - 1)
		return Vector3(start + a, start + b, x - a)


var ids_per_row := 1
var rows_per_frame := 1  # of a texture of bones: minus the rows of the table above the frames, as the shader takes it
## Bones of a texture of bones, 0 for one of vertices.
var bones := 0
## The bone of a texture of bones that does not turn with its enemy (roots in the earth), -1 for none.
var grounded := -1
var frames := 0
var data_path := ""
## Holds every vertex at every frame.
var bounds := AABB()
## Top of the rest pose, mesh units: the game scales the model so this meets the enemy's height.
## 0 when the metadata predates it (the client then measures the mesh).
var height := 0.0
## The clips of the basic states, stand-ins resolved (AnimStates): move is the walk.
var idle: Clip
var move: Clip
var attack: Clip
var clips: Dictionary = {}  # name -> Clip
var _resolved: Dictionary = {}  # state -> clip name, "" when it keeps the current clip
## name -> {"clip": String, "time": float, "position": Vector3 in mesh space, before the enemy's scale}
var sockets: Dictionary = {}

static var _cache: Dictionary = {}


## The animation of the model at model_path (a .glb), or null for a static model.
static func of(model_path: String) -> EnemyAnim:
	if _cache.has(model_path):
		return _cache[model_path]
	var anim: EnemyAnim = null
	var path := model_path.get_basename() + ".anim.json"
	if not model_path.is_empty() and FileAccess.file_exists(path):
		anim = _parse(path)
		if anim == null:
			push_warning("[anim] bad metadata in %s" % path)
	_cache[model_path] = anim
	return anim


static func _parse(path: String) -> EnemyAnim:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(d) != TYPE_DICTIONARY or int(d.get("version", 0)) not in [1, 2]:
		return null
	var anim := EnemyAnim.new()
	anim.ids_per_row = int(d.ids_per_row)
	if int(d.version) == 1:
		anim.rows_per_frame = int(d.rows_per_frame)
	else:
		anim.bones = int(d.bones)
		anim.rows_per_frame = -int(d.table_rows)
		if anim.bones < 1 or anim.bones > anim.ids_per_row or anim.rows_per_frame >= 0:
			return null
	anim.grounded = int(d.get("grounded", -1))
	anim.frames = int(d.frames)
	anim.data_path = path.get_base_dir().path_join(str(d.data))
	anim.bounds = AABB(_vector(d.bounds.position), _vector(d.bounds.size))
	anim.height = float(d.get("height", 0.0))
	for name: String in d.clips:
		var c: Dictionary = d.clips[name]
		var clip := Clip.new()
		clip.start = int(c.start)
		clip.frames = maxi(int(c.frames), 1)
		clip.fps = float(c.fps)
		clip.loop = bool(c.loop)
		clip.speed = float(c.get("speed", 0.0))
		anim.clips[name] = clip
	for name: String in d.get("sockets", {}):
		var s: Dictionary = d.sockets[name]
		anim.sockets[name] = {"clip": str(s.clip), "time": float(s.time), "position": _vector(s.position)}
	anim.idle = anim.clips.get("idle")
	if anim.idle == null:
		return null
	anim.move = anim.clip("walk")
	anim.attack = anim.clip("attack")
	return anim


## The clip for an animation state (AnimStates.FALLBACKS), or its nearest stand-in; idle at worst.
## Null only for a KEEP_IF_MISSING state the model has nothing like.
func clip(state: String) -> Clip:
	if not _resolved.has(state):
		_resolved[state] = AnimStates.resolve(state, clips)
	var name: String = _resolved[state]
	return clips.get(name) if name != "" else null


## As clip() for a body worn down to bearing `bearing` (EnemyDef.bearings, 1 whole): "<state>@<bearing>", or that of a
## lower bearing, or the state's own.
func bearing_clip(state: String, bearing: int) -> Clip:
	for n in range(bearing, 1, -1):
		var worn: Clip = clips.get("%s@%d" % [state, n])
		if worn:
			return worn
	return clip(state)


## As clip(), picking one of the state's variants (death, death_2...) by seed.
func pick(state: String, seed: int) -> Clip:
	var name := AnimStates.pick(state, clips, seed)
	return clips.get(name) if name != "" else null


## True when the model has a clip of its own for the state, not a stand-in.
func has_own(state: String) -> bool:
	return AnimStates.has_own(state, clips)


## The first socket on the clip `clip_name`: the moment and place it strikes, or {} if there is none.
func socket_of(clip_name: String) -> Dictionary:
	for name: String in sockets:
		if sockets[name].clip == clip_name:
			return sockets[name]
	return {}


## The socket the attack clip strikes or shoots from: the first one on "attack", or {} if there is none.
func attack_socket() -> Dictionary:
	return socket_of("attack")


static func _vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
