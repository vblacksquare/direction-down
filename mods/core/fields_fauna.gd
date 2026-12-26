extends RefCounted
## The creatures of the Barren Fields (planet `barren_fields`): fields_locust, fields_cockerel, fields_sower. Not made yet: the names are reserved.

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	pass
