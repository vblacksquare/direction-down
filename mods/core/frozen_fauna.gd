extends RefCounted
## The creatures of the Frozen Reach (planet `frozen_reach`): frozen_hammer, frozen_blades, frozen_knight. Not made yet: the names are reserved.

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	pass
