class_name PickupView
extends Node3D
## An item lying in the world: a turning shard in its rarity's colour, with its name once the local
## player comes near.

const NAME_DISTANCE := 7.0
const HEIGHT := 0.7
const BOB := 0.12
const BOB_SPEED := 2.4

var _world: World
var _shard: MeshInstance3D
var _label: Label3D
var _time := 0.0


func setup(world: World, def: ItemDef) -> void:
	_world = world
	var color := Content.rarity_color(def.rarity)
	_shard = MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.24
	mesh.height = 0.62
	mesh.radial_segments = 4
	mesh.rings = 1
	_shard.mesh = mesh
	_shard.material_override = Palette.glow(color, 2.0)
	_shard.position.y = HEIGHT
	add_child(_shard)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.text = Describe.label(def.name_key, def.id)
	_label.pixel_size = 0.005
	_label.font = HudStyle.display()
	_label.font_size = 44
	_label.outline_size = 7
	_label.outline_modulate = Color(Ink.INK, 0.9)
	_label.modulate = color
	_label.position.y = HEIGHT + 0.65
	_label.visible = false
	add_child(_label)


func _process(delta: float) -> void:
	_time += delta
	_shard.rotation.y = _time * 1.6
	_shard.position.y = HEIGHT + sin(_time * BOB_SPEED) * BOB
	var p := _world.local_player
	_label.visible = p != null and p.position.distance_to(position) < NAME_DISTANCE
