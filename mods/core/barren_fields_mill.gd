extends Node3D
## Client: the sails of the stone mill of the Barren Fields. The mill is a piece of the level
## (tools/blender/barren_fields_ruins.py); its sails are a model of their own, hung here on its shaft, and the wind
## turns them slowly. They hang too high to touch anybody, so the game knows nothing of them.

const Look := preload("barren_fields_look.gd")
const MODEL := "res://mods/core/models/barren_fields/mill_sails.glb"
const PIECE := "bf_mill_3x3"
## Where the shaft ends, in the piece (HUB of the generator), and how far it points up.
const HUB := Vector3(0.0, 18.0, 5.4)
const TILT := 0.085
## Seconds of one turn.
const TURN := 42.0

var _sails: Node3D


static func register(api: ModApi, planet: String) -> void:
	api.on("level.dressed", func(ctx: Dictionary) -> void:
		if PlanetDef.current == null or PlanetDef.current.id != planet:
			return
		var level: Level = ctx.level
		if level.layout == null:
			return
		for pl: Dictionary in level.layout.placements:
			if pl.id != PIECE:
				continue
			var mill: Node3D = load("res://mods/core/barren_fields_mill.gd").new()
			mill.name = "MillSails"
			var stands := Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER)
			mill.transform = Transform3D(stands * Basis(Vector3.RIGHT, -TILT), pl.center + Vector3(0.0, pl.lift, 0.0) + stands * HUB)
			level.add_child(mill))


func _ready() -> void:
	_sails = (load(MODEL) as PackedScene).instantiate()
	_sails.rotation.z = 0.45
	for node: Node in _sails.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_override = Look.material()
	add_child(_sails)


func _process(delta: float) -> void:
	_sails.rotation.z = fmod(_sails.rotation.z + delta * TAU / TURN, TAU)
