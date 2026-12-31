extends Node3D
## Client: what hangs far off the Threshold in every direction (tools/blender/threshold_vista.py): broken pieces of the
## station, a world half swallowed, and the chains that run down from under the decks. The finale takes them one by one.

const Site := preload("threshold_site.gd")
const SHADER := "res://mods/core/threshold_hole_thing.gdshader"
const MODELS := "res://mods/core/models/threshold_vista_%s.glb"
## [model, where (metres, x east, -z to the hole), turn (degrees), size, metres from its middle to its end,
## the share of the station swallowed at which it starts to go and at which it is gone, a drift it breathes with].
const PIECES := [
	# Against the disk's left wing, rising from far below the decks.
	["spire", Vector3(-400.0, -40.0, -400.0), Vector3(3.0, 24.0, -13.0), 1.25, 200.0, 0.5, 0.86, 3.0],
	# The great ring, east.
	["ring", Vector3(640.0, 10.0, -190.0), Vector3(17.0, -12.0, 9.0), 1.0, 260.0, 0.4, 0.78, 4.0],
	# A broken deck behind the party, south-west: the way south is not empty.
	["hull", Vector3(-330.0, -20.0, 650.0), Vector3(-9.0, 38.0, 13.0), 1.0, 130.0, 0.28, 0.6, 2.5],
	["ring", Vector3(520.0, 250.0, 760.0), Vector3(-28.0, 140.0, 24.0), 0.55, 260.0, 0.32, 0.7, 4.0],
	["spire", Vector3(-820.0, 170.0, 260.0), Vector3(34.0, 70.0, 52.0), 0.6, 200.0, 0.22, 0.55, 5.0],
	# Under the way, for whoever looks over the edge.
	["hull", Vector3(190.0, -360.0, -190.0), Vector3(14.0, -54.0, -21.0), 0.85, 130.0, 0.6, 0.9, 3.0],
	["spire", Vector3(-250.0, -520.0, 40.0), Vector3(-62.0, 12.0, 24.0), 0.7, 200.0, 0.55, 0.88, 3.0],
	# The chains: from under the decks, dragged north.
	["chain", Vector3(-34.0, -9.0, -148.0), Vector3(31.0, 8.0, -4.0), 0.62, 150.0, 0.62, 0.86, 0.0],
	["chain", Vector3(38.0, -9.0, -128.0), Vector3(39.0, -13.0, 6.0), 0.55, 150.0, 0.58, 0.84, 0.0],
	["chain", Vector3(20.0, -8.0, 4.0), Vector3(17.0, -4.0, 12.0), 0.4, 150.0, 0.5, 0.8, 0.0],
	["chain", Vector3(-19.0, -8.0, 144.0), Vector3(9.0, 3.0, -9.0), 0.5, 150.0, 0.68, 0.9, 0.0],
]
## The world: where it hangs, its radius, and how far the finale draws it in.
const WORLD_AT := Vector3(1560.0, 1010.0, -1500.0)
const WORLD_RADIUS := 410.0
const WORLD_DRAWN := 0.45

var _pieces: Array[Dictionary] = []
var _materials: Array[ShaderMaterial] = []
var _world: Node3D


func _ready() -> void:
	name = "Vista3D"
	var shader: Shader = load(SHADER)
	for piece: Array in PIECES:
		var node := _stand(str(piece[0]), shader, float(piece[4]) * float(piece[3]))
		if node == null:
			continue
		var turn: Vector3 = piece[2]
		node.position = piece[1]
		node.basis = Basis.from_euler(turn * (PI / 180.0)).scaled(Vector3.ONE * float(piece[3]))
		_pieces.append({"node": node, "at": piece[1], "from": float(piece[5]), "to": float(piece[6]),
				"drift": float(piece[7]), "material": _materials.back()})
	_world = _stand("world", shader, WORLD_RADIUS * 3.0)
	if _world:
		# Its torn side (+x) to the hole.
		var to_hole := (Site.HOLE_DIR.normalized() * 6000.0 - WORLD_AT).normalized()
		# Turned a little to the decks, so that the glow of its heart is seen from them.
		var torn := (to_hole * 0.75 - WORLD_AT.normalized() * 0.65).normalized()
		var basis := Basis(torn, Vector3.UP.slide(torn).normalized(), Vector3.ZERO)
		basis.z = basis.x.cross(basis.y)
		_world.basis = basis.scaled(Vector3.ONE * WORLD_RADIUS)
		_world.position = WORLD_AT


## clock: the hole's own seconds; share: how far the station is swallowed.
func show_state(clock: float, share: float, boost: float, calm: float) -> void:
	for material: ShaderMaterial in _materials:
		material.set_shader_parameter("dusk", share)
		material.set_shader_parameter("boost", boost)
		material.set_shader_parameter("calm", calm)
	for i in _pieces.size():
		var piece := _pieces[i]
		var taken := smoothstep(piece.from, piece.to, share)
		(piece.material as ShaderMaterial).set_shader_parameter("taken", taken)
		var node: Node3D = piece.node
		node.visible = taken < 0.995
		var drift: float = piece.drift
		node.position = (piece.at as Vector3) + Vector3(0.0, sin(clock * 0.07 + i * 2.1) * drift, 0.0)
	if _world:
		_world.position = WORLD_AT.lerp(Site.HOLE_DIR.normalized() * 4200.0, smoothstep(0.1, 1.0, share) * WORLD_DRAWN)
		var left := 1.0 - smoothstep(0.75, 0.92, share)
		_world.scale = Vector3.ONE * WORLD_RADIUS * maxf(left, 0.01)
		_world.visible = left > 0.0


## One model of the vista under its own material, or null when the file is missing.
func _stand(kind: String, shader: Shader, extent: float) -> Node3D:
	var scene := ModFiles.scene(MODELS % kind)
	if scene == null:
		push_warning("[threshold] no model %s" % (MODELS % kind))
		return null
	var node := scene.instantiate() as Node3D
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("hole_dir", Site.HOLE_DIR.normalized())
	material.set_shader_parameter("extent", extent)
	_materials.append(material)
	for mesh: Node in node.find_children("*", "MeshInstance3D", true, false):
		var drawn := mesh as MeshInstance3D
		drawn.material_override = material
		drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Drawn out in the finale, it leaves the box it was made in.
		drawn.custom_aabb = AABB(Vector3.ONE * -9000.0, Vector3.ONE * 18000.0) if kind != "world" else AABB()
	add_child(node)
	return node
