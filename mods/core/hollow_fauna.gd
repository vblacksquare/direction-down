extends RefCounted
## The creatures of the Hollow (planet `hollow`): hollow_hanger, hollow_listener, hollow_pillar. Not made yet: the names are reserved.

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	pass
