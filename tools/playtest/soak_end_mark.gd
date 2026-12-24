extends Node
## The end of a physics tick, for SoakDirector: processed after everything else.

var director: Node


func _physics_process(_delta: float) -> void:
	director.tick_done()
