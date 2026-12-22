extends Node
## The hero's right arm trembles by as much as his ghostly parts are see-through: not at all when they are solid.
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/tremor.gd

var _failed := 0


func _ready() -> void:
	var hero := Models.player(Palette.solid(Color.RED), Palette.solid(Color.CYAN))
	add_child(hero)
	var tremors := hero.find_children("*", "Tremor", true, false)
	_check("the hero has one tremor", tremors.size(), 1)
	if tremors.size() == 1:
		var solid := _shake(hero, tremors[0], 1.0)
		var half := _shake(hero, tremors[0], 0.5)
		var faint := _shake(hero, tremors[0], 0.0)
		print("[test] tremor: the elbow turns by %.3f / %.3f / %.3f degrees at presence 1 / 0.5 / 0" % [solid, half, faint])
		_check("solid: the arm is still", solid, 0.0)
		_check("half see-through: it trembles", half > 0.1, true)
		_check("see-through: it trembles twice as hard as at a half", absf(faint / half - 2.0) < 0.1, true)
	print("[test] tremor: %d failed" % _failed)
	get_tree().quit(1 if _failed else 0)


## The furthest the upper arm turns from its rest pose over a second, degrees.
func _shake(hero: Node, tremor: Tremor, presence: float) -> float:
	Models.set_ghost_presence(hero, presence)
	tremor._time = 0.0
	var sk := tremor.get_skeleton()
	var bone := sk.find_bone("upper_arm.R")
	var most := 0.0
	for i in 60:
		sk.reset_bone_poses()
		var rest := sk.get_bone_pose_rotation(bone)
		tremor._process_modification_with_delta(1.0 / 60.0)
		var now := sk.get_bone_pose_rotation(bone)
		if now != rest:  # angle_to is not exactly 0 for equal rotations
			most = maxf(most, rad_to_deg(rest.angle_to(now)))
	return most


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
