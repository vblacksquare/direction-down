extends Node
## Sounds: every sound of the base game loads, every id the game plays by itself is registered, a mod's
## missing file and unknown sound id are reported, and Sfx keeps to a sound's voice and interval limits.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/sounds.gd

## Ids the engine plays by itself (src/), not named by any definition.
const GAME_SOUNDS := ["hit", "hit_crit", "hurt", "player_died", "ally_died", "player_revived", "hud_message",
	"chain_arc", "chest_open", "run_won", "run_lost", "pause", "step", "land", "amb_planet", "amb_pillar",
	"ui_hover", "ui_click", "ui_slider"]

var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check("the base game has no problems", Mods.problems, [])
	_check_files()
	_check_mod_errors()
	_check_player()
	print("[test] sounds: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_files() -> void:
	var broken: Array = []
	for def: SoundDef in Content.sounds.values():
		if def.files.is_empty():
			broken.append(def.id)
		for path in def.files:
			if not load(path) is AudioStream:
				broken.append(path)
	_check("every base game sound has files that load", broken, [])
	var missing := GAME_SOUNDS.filter(func(id: String) -> bool: return not Content.sounds.has(id))
	_check("every sound the game plays is registered", missing, [])


func _check_mod_errors() -> void:
	var info := ModInfo.new()
	info.id = "test_mod"
	info.dir = "res://mods/test_mod"
	var api := ModApi.new(info)
	api.sound({"id": "test_boom", "files": ["sounds/nothing.wav"]})
	_check("a missing file is reported", Mods.problems.has("test_mod: sound test_boom: no file res://mods/test_mod/sounds/nothing.wav"), true)
	api.enemy({"id": "test_enemy", "death_sound": "crawler_deth"})
	_check("an unknown sound id is reported with the closest one",
		Mods.check().has('test_mod: enemy test_enemy: unknown sound "crawler_deth" (did you mean "crawler_death"?)'), true)
	Content.enemies.erase("test_enemy")
	Content.sounds.erase("test_boom")


## Headless, Sfx plays nothing; switched on, the dummy audio driver plays for real.
func _check_player() -> void:
	_check("headless, nothing plays", Sfx.play("hit"), null)
	Sfx.enabled = true
	_check("a sound plays", Sfx.play("hit") != null, true)
	_check("... but not again within its interval", Sfx.play("hit"), null)
	var def: SoundDef = Content.sounds["ui_click"]
	def.min_interval = 0.0
	for i in def.max_voices + 3:
		Sfx.play("ui_click")
	_check("never more voices than the sound allows", Sfx._voices["ui_click"].size(), def.max_voices)
	var hum := Sfx.loop("amb_pillar", Node3D.new())
	_check("a loop under a Node3D is positional", hum is AudioStreamPlayer3D, true)
	var stream: AudioStreamRandomizer = (hum as AudioStreamPlayer3D).stream
	_check("... and its file loops", (stream.get_stream(0) as AudioStreamWAV).loop_mode, AudioStreamWAV.LOOP_FORWARD)
	hum.get_parent().free()
	for p in Sfx.get_children():
		p.free()
	Sfx._voices.clear()
	Sfx._count = 0
	Sfx.reset()
	Sfx.enabled = false


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
