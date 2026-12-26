extends RefCounted
## The creatures of the Salt Waste (planet `salt_waste`): salt_pincer, salt_watcher, salt_colossus. Not made yet: the names are reserved.

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	pass
