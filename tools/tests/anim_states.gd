extends Node
## Animation states: a missing clip is played by its nearest stand-in and by idle at worst, reactions with
## nothing like them change nothing, variants count for their state, and the base game's models resolve
## every state to a clip they have. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/anim_states.gd

var _failed := 0


func _ready() -> void:
	_check_fallbacks()
	_check_variants()
	_check_enemy_models()
	print("[test] anim_states: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_fallbacks() -> void:
	var enemy := ["idle", "move", "attack"]
	_check("an enemy walks with its move", AnimStates.resolve("walk", enemy), "move")
	_check("an enemy runs with its move", AnimStates.resolve("run", enemy), "move")
	_check("crouch without a clip is idle", AnimStates.resolve("crouch", enemy), "idle")
	_check("slide without a clip is idle", AnimStates.resolve("slide", enemy), "idle")
	_check("hover without a clip is idle", AnimStates.resolve("hover", enemy), "idle")
	_check("death without a clip is idle", AnimStates.resolve("death", enemy), "idle")
	_check("hurt without a clip changes nothing", AnimStates.resolve("hurt", enemy), "")
	_check("... nor does a heavy blow", AnimStates.resolve("stagger", enemy), "")
	var hero := ["idle", "walk", "run", "jump", "fall", "land", "slide", "dash"]
	_check("the hero has its own run", AnimStates.resolve("run", hero), "run")
	_check("a slide without its clip crouches", AnimStates.resolve("slide", ["idle", "crouch"]), "crouch")
	_check("a takeoff without its clip jumps", AnimStates.resolve("takeoff", hero), "jump")
	_check("sinking without its clip falls", AnimStates.resolve("fly_down", hero), "fall")
	_check("climbing in the air without its clip jumps", AnimStates.resolve("fly_up", hero), "jump")
	_check("a state no one knows is idle", AnimStates.resolve("swim", hero), "idle")


func _check_variants() -> void:
	var clips := ["idle", "death_2", "death_3", "hurt", "swing_a"]
	_check("a numbered variant stands for its state", AnimStates.resolve("death", clips), "death_2")
	_check("variants of death", AnimStates.variants("death", clips), PackedStringArray(["death_2", "death_3"]))
	_check("a lettered suffix is not a variant", AnimStates.variants("swing", clips), PackedStringArray())
	_check("pick goes through the variants", [AnimStates.pick("death", clips, 0), AnimStates.pick("death", clips, 1)],
		["death_2", "death_3"])
	_check("has its own death", AnimStates.has_own("death", clips), true)
	_check("a stand-in is not its own", AnimStates.has_own("walk", ["idle", "move"]), false)


func _check_enemy_models() -> void:
	for path: String in ["res://mods/core/models/golem.glb", "res://mods/core/models/spider.glb",
			"res://mods/core/models/wisp.glb", "res://mods/core/models/treant.glb"]:
		var anim := EnemyAnim.of(path)
		if anim == null:
			continue  # not built in this checkout
		for state: String in AnimStates.FALLBACKS:
			var clip := anim.clip(state)
			if state in AnimStates.KEEP_IF_MISSING:
				continue
			_check("%s plays %s" % [path.get_file(), state], clip != null, true)
		if path.ends_with("treant.glb"):
			continue  # it stands where it grew
		_check("%s walks with its own walk" % path.get_file(),
			anim.move == anim.clips.get("walk", anim.clips.get("move")), true)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
