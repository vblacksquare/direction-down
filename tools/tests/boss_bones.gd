extends Node
## The animations by bones (vat.bake_bones, tools/blender/ANIMATION.md) of the bosses that have them: the texture is
## as big as its description says, the table of the vertices agrees with the .glb and names bones that exist, the
## clips fill the frames, the sockets are there, and the posed vertices stay within the bounds. The same reckoning as
## src/client/vat.gdshaderinc, on the CPU; how near the bones bring a vertex to where Blender has it the baker checks
## itself, on every frame. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/boss_bones.gd

const BOSSES := ["guardian", "drowned_keeper", "rotten_treant"]
## Every so many frames of a clip, and every so many vertex ids, are posed.
const FRAME_STEP := 16
const ID_STEP := 7

var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	for id: String in BOSSES:
		_check_boss(id, Content.enemies[id])
	print("[test] boss_bones: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_boss(id: String, def: EnemyDef) -> void:
	var anim := EnemyAnim.of(def.model)
	_check(id + " is animated by bones", anim != null and anim.bones > 0, true)
	if anim == null or anim.bones == 0:
		return
	var image := Models.vat_image(anim)
	_check(id + ": the texture unpacks", image != null, true)
	if image == null:
		return
	var table := -anim.rows_per_frame
	_check(id + ": its size", image.get_size(), Vector2i(anim.ids_per_row * 3, table + anim.frames))
	_check(id + ": its format", image.get_format(), Image.FORMAT_RGBAF)
	var data := image.get_data().to_float32_array()
	_check_clips(id, anim)
	var mesh := Models.mesh(def.model, true)
	var count := 0
	var apart := 0.0
	var stray := 0
	var seen: Dictionary = {}
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for v in verts.size():
			var vertex := int(uvs[v].x + 0.5)
			seen[vertex] = true
			count = maxi(count, vertex + 1)
			var at := _entry(anim, vertex)
			apart = maxf(apart, verts[v].distance_to(Vector3(data[at], data[at + 1], data[at + 2])))
	_check(id + ": every id of the mesh has its place in the table", count <= table * anim.ids_per_row, true)
	_check(id + ": the table holds the .glb's vertices where the .glb has them (%.4f m)" % apart, apart < 0.02, true)
	for vertex: int in seen:
		var at := _entry(anim, vertex)
		var first := int(data[at + 3] + 0.5)
		var second := int(data[at + 4] + 0.5)
		var share := data[at + 5]
		if first < 0 or first >= anim.bones or second < 0 or second >= anim.bones or share < 0.0 or share > 1.0:
			stray += 1
	_check(id + ": no vertex names a bone or a share that cannot be", stray, 0)
	_check_bounds(id, anim, data, count)


## Where the three texels of vertex `id` start in the floats of the texture.
func _entry(anim: EnemyAnim, id: int) -> int:
	return (id / anim.ids_per_row * anim.ids_per_row * 3 + (id % anim.ids_per_row) * 3) * 4


func _check_clips(id: String, anim: EnemyAnim) -> void:
	var covered := PackedByteArray()
	covered.resize(anim.frames)
	var past := 0
	for name: String in anim.clips:
		var clip: EnemyAnim.Clip = anim.clips[name]
		for f in range(clip.start, clip.start + clip.frames):
			if f < anim.frames:
				covered[f] = 1
			else:
				past += 1
		if clip.fps < 30.0 - 0.01:
			_check("%s: %s at 30 frames a second or more" % [id, name], clip.fps, 30.0)
	_check(id + ": no clip runs past the frames", past, 0)
	_check(id + ": every frame belongs to a clip", covered.count(1), anim.frames)
	_check(id + ": it has sockets", anim.sockets.is_empty(), false)
	for name: String in anim.sockets:
		var socket: Dictionary = anim.sockets[name]
		_check("%s: socket %s is on a clip of its own" % [id, name], anim.clips.has(socket.clip), true)
		if anim.clips.has(socket.clip):
			var clip: EnemyAnim.Clip = anim.clips[socket.clip]
			_check("%s: socket %s within its clip" % [id, name], socket.time >= 0.0 and socket.time <= clip.duration() + 0.001, true)


## Poses the vertices as the shader does and looks that they stay within the mesh's bounds.
func _check_bounds(id: String, anim: EnemyAnim, data: PackedFloat32Array, count: int) -> void:
	var box := anim.bounds.grow(0.02)
	var outside := 0
	var broken := 0
	var width := anim.ids_per_row * 3
	for name: String in anim.clips:
		var clip: EnemyAnim.Clip = anim.clips[name]
		for f in range(0, clip.frames, FRAME_STEP):
			var row := (clip.start + f - anim.rows_per_frame) * width
			for vertex in range(0, count, ID_STEP):
				var at := _entry(anim, vertex)
				var rest := Vector4(data[at], data[at + 1], data[at + 2], 1.0)
				var posed := _posed(data, (row + int(data[at + 3] + 0.5) * 3) * 4, rest)
				var share := data[at + 5]
				if share > 0.0:
					posed = posed.lerp(_posed(data, (row + int(data[at + 4] + 0.5) * 3) * 4, rest), share)
				# What hangs lies on the ground (the tree's moss).
				if data[at + 7] > 0.0:
					var own := _posed(data, (row + int(data[at + 3] + 0.5) * 3) * 4, rest)
					posed.y = maxf(posed.y, minf(own.y + data[at + 6], 0.03))
				if not posed.is_finite():
					broken += 1
				# A part that is hidden (scaled to nothing) stands at the origin of the model.
				elif not box.has_point(posed) and posed.length() > 0.001:
					outside += 1
	_check(id + ": every posed vertex is a number", broken, 0)
	_check(id + ": ... and within the bounds", outside, 0)


func _posed(data: PackedFloat32Array, m: int, rest: Vector4) -> Vector3:
	return Vector3(
		rest.dot(Vector4(data[m], data[m + 1], data[m + 2], data[m + 3])),
		rest.dot(Vector4(data[m + 4], data[m + 5], data[m + 6], data[m + 7])),
		rest.dot(Vector4(data[m + 8], data[m + 9], data[m + 10], data[m + 11])))


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		printerr("[test] %s: got %s, want %s" % [what, got, want])
