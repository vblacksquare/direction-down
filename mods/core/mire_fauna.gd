extends RefCounted
## The creatures of the Warm Mire (planet `warm_mire`): mire_turtle, mire_fisher, mire_hermit. Not made yet: the names are reserved.

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	pass
