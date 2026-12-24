extends Node


func _ready() -> void:
	ClientConfig.load_all(Net.args)
	Prefs.load_file()
