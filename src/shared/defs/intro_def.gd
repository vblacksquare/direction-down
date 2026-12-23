class_name IntroDef
extends RefCounted
## The short opening shown before the first run and from the menu (IntroScreen). There is one; the last registered
## counts, which is how a mod replaces the game's.

## There is only the one: what a mod that replaces it is told it replaces.
var id := "opening"
## [[translation key, seconds on screen], ...], one after another.
var lines: Array = []
## Optional Callable(screen: IntroScreen), called as it starts: a mod draws its own pictures on it.
var build := Callable()
## Seconds it lasts; 0: as long as the lines take. Never longer than IntroScreen.LONGEST.
var length := 0.0
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	lines = d.get("lines", [])
	build = d.get("build", Callable())
	length = float(d.get("length", 0.0))
	mod_id = p_mod_id
