extends Node
## The words in the fog past the border of the map (BorderWords): they come out there, stay, go on the way back, and a
## planet or a mod may change or cancel them. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/border_words.gd

var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	PlanetDef.current = null
	var shown := _new()
	shown.follow(0.0, 10.0)
	_check("nothing inside the map", shown.visible, false)
	shown.follow(BorderWords.COME_AT - 1.0, 10.0)
	_check("nor right past the border", shown.visible, false)
	shown.follow(BorderWords.COME_AT, BorderWords.COME * 0.5)
	_check("they come slowly", [shown.visible, shown.words.modulate.a], [true, 0.5])
	shown.follow(BorderWords.COME_AT + 50.0, 60.0)
	_check("and stay", [shown.words.modulate.a, shown.words.text], [1.0, "ЭТО МЕСТО ТЕБЯ НЕ ПОМНИТ"])
	shown.follow(BorderWords.GO_AT + 1.0, 60.0)
	_check("also a little nearer", shown.words.modulate.a, 1.0)
	shown.follow(BorderWords.GO_AT - 1.0, BorderWords.GO)
	_check("on the way back they go", shown.visible, false)
	shown.free()

	var change := func(ctx: Dictionary) -> void: ctx.text = "other"
	Hooks.on("border.words", change)
	shown = _new()
	shown.follow(50.0, 10.0)
	_check("a mod changes them", shown.words.text, "OTHER")
	shown.free()
	Hooks.off("border.words", change)
	var cancel := func(ctx: Dictionary) -> void: ctx.cancel = true
	Hooks.on("border.words", cancel)
	shown = _new()
	shown.follow(50.0, 10.0)
	_check("... or shows none", shown.visible, false)
	shown.free()
	Hooks.off("border.words", cancel)
	_check_objects()
	print("[test] border_words: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## A map object with words of its own says them to those near it, in the fog and out of it.
func _check_objects() -> void:
	var said := {"text": "come nearer"}
	var def := MapObjectDef.new({"id": "test_speaker", "words_reach": 20.0,
		"words": func(_world: World, _object: Dictionary) -> String: return said.text}, "test")
	Content.map_objects[def.id] = def
	var world := World.new()
	world.objects = MapObjects.new(world)
	world.objects.list[7] = {"id": 7, "kind": def.id, "pos": Vector3(100.0, 0.0, 0.0), "used": false, "state": {}}
	var shown := _new(world)
	shown.follow(0.0, 10.0, Vector3(79.0, 0.0, 0.0))
	_check("too far from the object: nothing", shown.visible, false)
	shown.follow(0.0, 10.0, Vector3(81.0, 0.0, 0.0))
	_check("near it its words, inside the map as well", [shown.visible, shown.words.text], [true, "COME NEARER"])
	shown.follow(0.0, 10.0, Vector3(78.0, 0.0, 0.0))
	_check("they stay a little farther", shown.words.modulate.a, 1.0)
	shown.follow(50.0, BorderWords.GO * 0.5, Vector3(150.0, 0.0, 0.0))
	_check("away from it in the fog they go first", [shown.words.text, shown.words.modulate.a], ["COME NEARER", 0.5])
	shown.follow(50.0, 10.0, Vector3(150.0, 0.0, 0.0))
	shown.follow(50.0, 10.0, Vector3(150.0, 0.0, 0.0))
	_check("... and then come those of the fog", [shown.words.text, shown.words.modulate.a],
		["ЭТО МЕСТО ТЕБЯ НЕ ПОМНИТ", 1.0])
	shown.follow(50.0, 10.0, Vector3(100.0, 0.0, 0.0))
	shown.follow(50.0, 10.0, Vector3(100.0, 0.0, 0.0))
	_check("in the fog near it: its words", shown.words.text, "COME NEARER")
	said.text = ""
	shown.follow(0.0, 10.0, Vector3(100.0, 0.0, 0.0))
	_check("it may fall silent", shown.visible, false)
	shown.follow(50.0, 10.0, Vector3(100.0, 0.0, 0.0))
	_check("... and the fog round it is silent too", shown.visible, false)
	shown.free()
	world.free()
	Content.map_objects.erase(def.id)


func _new(world: World = null) -> BorderWords:
	var out := BorderWords.new(world)
	add_child(out)
	return out


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
