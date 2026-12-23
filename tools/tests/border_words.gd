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
	print("[test] border_words: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _new() -> BorderWords:
	var out := BorderWords.new()
	add_child(out)
	return out


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
