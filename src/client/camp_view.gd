class_name CampView
extends Node
## Client: the camps of the level as the player knows them. One is marked on the minimap once anybody of the party
## has come within sight of it, and the mark stays, dimmed, after it is cleared.

## A player this near a camp (metres) has seen it.
const SEE := 45.0
const LOOK_EVERY := 0.25

var world: World
## id -> {kind, pos, cleared, seen}
var camps: Dictionary = {}
var _wait := 0.0


func setup(p_world: World) -> void:
	world = p_world


## A new run: nothing has been seen yet.
func reset() -> void:
	camps.clear()


## The camps of the level, as Camps.pack. What was seen of the same camps is remembered.
func set_all(entries: Array) -> void:
	var old := camps
	camps = {}
	for e: Array in entries:
		if not Content.camps.has(e[1]):
			continue
		var was: Dictionary = old.get(e[0], {})
		camps[e[0]] = {"kind": e[1], "pos": e[2], "cleared": e[3],
			"seen": not was.is_empty() and was.pos == e[2] and was.seen}


## Camp `id` has been cleared.
func cleared(id: int) -> void:
	var camp: Dictionary = camps.get(id, {})
	if camp.is_empty():
		return
	camp.cleared = true
	camp.seen = true
	var def: CampDef = Content.camps[camp.kind]
	if world.hud:
		world.hud.toast(String(TranslationServer.translate(def.cleared_key)))
		Sfx.play("hud_message")


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or camps.is_empty():
		return
	_wait = LOOK_EVERY
	look()


## Marks what is in sight now.
func look() -> void:
	for camp: Dictionary in camps.values():
		if camp.seen:
			continue
		for p: Player in world.players.values():
			if p.alive and not p.waiting and Camps._flat(p.position, camp.pos) < SEE:
				camp.seen = true
				break


## The camps to draw on the minimap: [{pos, color, mark, cleared}].
func marks() -> Array:
	var out: Array = []
	for camp: Dictionary in camps.values():
		if camp.seen:
			var def: CampDef = Content.camps[camp.kind]
			out.append({"pos": camp.pos, "color": def.color, "mark": def.mark, "cleared": camp.cleared})
	return out
