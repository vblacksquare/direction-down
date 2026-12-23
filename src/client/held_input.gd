class_name HeldInput
extends RefCounted
## The hero's held buttons, held or switched by a press (Settings.toggle_*). One per player, asked once a physics
## tick. A mod with a held button of its own reads it the same way.

var _on := {}  # action -> switched on


## Whether `action` counts as held down now. `toggles`: a press switches it on, the next one off.
func down(action: String, toggles: bool) -> bool:
	if not toggles:
		_on.erase(action)
		return Gamepad.pressed(action)
	if Gamepad.just_pressed(action):
		_on[action] = not _on.get(action, false)
	return _on.get(action, false)


## Lets go of what was switched on: `action`, or everything.
func drop(action := "") -> void:
	if action == "":
		_on.clear()
	else:
		_on.erase(action)
