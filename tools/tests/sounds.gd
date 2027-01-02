extends Node
## Sounds: every sound of the base game loads, every id the game plays by itself is registered, a mod's
## missing file and unknown sound id are reported, no definition names a sound that is not there, no loop clicks
## at its seam, Sfx keeps to a sound's voice and interval limits, and the
## local player's body is heard (PlayerSounds).
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/sounds.gd

## Ids the engine plays by itself (src/), not named by any definition.
const GAME_SOUNDS := ["hit", "hit_crit", "hurt", "player_died", "ally_died", "player_revived", "hud_message",
	"chain_arc", "ghost_grasp", "chest_open", "run_won", "run_lost", "pause", "step", "land", "water_splash", "amb_planet",
	"amb_pillar", "ui_hover", "ui_click", "ui_slider", "ui_back", "ui_error", "ui_start", "ui_tick", "ui_open", "kill", "ability_denied", "countdown_tick", "gold",
	"jump", "jump_double", "slide", "low_health", "barrier_gain", "barrier_hit", "barrier_break",
	"sight_part", "orbital_charge", "orbital_strike", "evacuation_alarm", "void_fog", "ship_hum", "hatch_open", "tide_horn", "toast",
	"ping_claim", "chat_line", "enemy_rise", "enemy_condense", "ability_ready", "blood_debt", "ship_strike",
	"ship_liftoff", "ui_card", "lobby_join", "lobby_leave", "lobby_ready", "watch_hold",
	"level_up", "level_chosen", "dead_star"]
## A loop's jump from its last sample to its first, at most this many times its usual step (tools/sounds/measure.py).
const SEAM := 3.0
## Registered, but only for mods (every sound of the base game is played by it).
const SPARE_SOUNDS := []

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
	_check_loops()
	_check_mod_errors()
	_check_player()
	_check_body()
	_check_mix()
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
	_check("every registered sound is played by something", Content.sounds.keys().filter(func(id: String) -> bool:
		return id not in GAME_SOUNDS and id not in SPARE_SOUNDS and id not in _named()), [])
	# Mod.check does not look at every field: a telegraph or an alarm with a mistyped id would just be silent.
	_check("every sound a definition names is registered", _named().filter(func(id: Variant) -> bool:
		return str(id) != "" and not Content.sounds.has(str(id))), [])


## The jump at the seam of every loop's file, as tools/sounds/measure.py counts it. A WAV is read from the file
## itself; an Ogg is decoded as the game plays it, looped, a little past its end.
func _check_loops() -> void:
	var clicking: Array = []
	for def: SoundDef in Content.sounds.values():
		if not def.loop:
			continue
		for path in def.files:
			var x := _wav(path) if path.ends_with(".wav") else _decoded(path)
			if x.size() < 1000:
				clicking.append("%s unread" % path.get_file())
				continue
			var sum := 0.0
			for i in range(1, x.size()):
				sum += (x[i] - x[i - 1]).length_squared()
			var step := sqrt(sum / (x.size() - 1))
			var jump := (x[0] - x[x.size() - 1]).length()
			if jump > SEAM * step:
				clicking.append("%s %.1f" % [path.get_file(), jump / maxf(step, 1e-9)])
	_check("no loop clicks at its seam", clicking, [])


## The frames of a 16-bit WAV (the second channel of a mono one stays 0).
func _wav(path: String) -> PackedVector2Array:
	var bytes := FileAccess.get_file_as_bytes(path)
	var out := PackedVector2Array()
	var channels := 1
	var at := 12
	while at + 8 <= bytes.size():
		var chunk := bytes.slice(at, at + 4).get_string_from_ascii()
		var size := bytes.decode_u32(at + 4)
		if chunk == "fmt ":
			channels = bytes.decode_u16(at + 10)
		elif chunk == "data":
			for i in range(at + 8, at + 8 + size, 2 * channels):
				out.append(Vector2(bytes.decode_s16(i), bytes.decode_s16(i + 2) if channels > 1 else 0) / 32768.0)
		at += 8 + size + size % 2
	return out


func _decoded(path: String) -> PackedVector2Array:
	var stream := load(path) as AudioStream
	if stream == null:
		return PackedVector2Array()
	var count := roundi(stream.get_length() * AudioServer.get_mix_rate())
	var playback := Sfx._looping(stream).instantiate_playback()
	playback.start()
	# The decoder gives every sample 2 frames late.
	return playback.mix_audio(1.0, count + 64).slice(2, count + 2)


## Every sound id the base game's definitions name.
func _named() -> Array:
	var out: Array = ["boss_roar", "item_drop", "ruda_spread", "storm_cry_far"]
	# What the core mod's own effects play, and what its bosses have the server call out.
	for file in DirAccess.get_files_at("res://mods/core"):
		if file.get_extension() == "gd":
			for found in RegEx.create_from_string("(?:Sfx\\.(?:play(?:_at)?|loop)\\(|\"bosssfx\", |\\bsound\\(p, )\"([a-z_]+)\"").search_all(
					FileAccess.get_file_as_string("res://mods/core/" + file)):
				out.append(found.get_string(1))
	for group: Array in [[Content.abilities, ["sound"]], [Content.enemies, ["attack_sound", "death_sound"]],
			[Content.projectiles, ["hit_sound"]], [Content.rarities, ["pickup_sound"]], [Content.map_objects, ["sound", "voice"]],
			[Content.effects, ["sound"]], [Content.ping_kinds, ["sound"]], [Content.phrases, ["sound"]],
			[Content.weathers, ["sound", "thunder_sound"]], [Content.ambiences, ["sound"]],
			[Content.enemy_attacks, ["warn_sound", "hit_sound"]], [Content.alarms, ["sound"]]]:
		for def: Variant in (group[0] as Dictionary).values():
			for field: String in group[1]:
				out.append(def.get(field))
	for def: EnemyDef in Content.enemies.values():
		out.append(def.guard.get("sound", ""))
		out.append(def.aura.get("sound", ""))
		out.append(def.boss.get("roar", ""))
	for def: AbilityDef in Content.abilities.values():
		if def.weapon:
			out.append(def.weapon.loop_sound)
			out.append(def.weapon.charged_sound)
	for def: CharacterDef in Content.characters.values():
		out.append(def.rig.get("step_sound", ""))
	return out


func _check_mod_errors() -> void:
	var info := ModInfo.new()
	info.id = "test_mod"
	info.dir = "res://mods/test_mod"
	var api := ModApi.new(info)
	api.sound({"id": "test_boom", "files": ["sounds/nothing.wav"]})
	_check("a missing file is reported", Mods.problems.has("test_mod: sound test_boom: no file res://mods/test_mod/sounds/nothing.wav"), true)
	api.enemy({"id": "test_enemy", "death_sound": "spider_deth"})
	_check("an unknown sound id is reported with the closest one",
		Mods.check().has('test_mod: enemy test_enemy: unknown sound "spider_deth" (did you mean "spider_death"?)'), true)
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
	_check_turn()
	for p in Sfx.get_children():
		p.free()
	Sfx._voices.clear()
	Sfx._count = 0
	Sfx.reset()
	Sfx.enabled = false


## Where a looping WAV comes round, the game plays the file's beginning, not what lies past its end. The decoder gives
## every sample 2 frames late; a turn may pass over the first one.
func _check_turn() -> void:
	var stream := Sfx._looping(load("res://mods/core/sounds/evacuation/ship_hum_loop.wav"))
	var count := roundi(stream.get_length() * AudioServer.get_mix_rate())
	var playback := stream.instantiate_playback()
	playback.start()
	var frames := playback.mix_audio(1.0, count + 16)
	var after := frames[count + 2]
	_check("a loop comes round without a click", minf(after.distance_to(frames[2]), after.distance_to(frames[3])) < 0.02,
		true)


## A player whose state changes by hand, frame by frame.
func _check_body() -> void:
	Sfx.enabled = true
	Effects.build_table()
	var world := World.new()
	var p := Player.new()
	p.world = world
	p.stats = StatBlock.compute({}, {})
	p.stats["jump_height"] = PlayerMotor.DEFAULT_JUMP_HEIGHT
	p.hp = p.stats["max_health"]
	p.alive = true
	p.motor["grounded"] = true
	var body := PlayerSounds.new(p)
	add_child(body)
	_check("standing still is silent", _heard(body), [])
	p.motor["grounded"] = false
	p.velocity.y = PlayerMotor.jump_velocity(p.stats)
	_check("a jump", _heard(body), ["jump"])
	p.velocity.y -= 1.0
	_check("... is heard once", _heard(body), [])
	p.velocity.y = -2.0
	_heard(body)
	p.velocity.y = PlayerMotor.jump_velocity(p.stats)
	p.motor["air_jumps"] = 1
	_check("a jump in the air", _heard(body), ["jump_double"])
	p.velocity.y = -3.0
	_heard(body, 0.5)
	p.velocity.y = 0.0
	p.motor["grounded"] = true
	_check("a landing", _heard(body), ["land"])
	p.motor["grounded"] = false
	_heard(body, 0.5)
	p.motor["grounded"] = true
	p.water_entry.since = 0.1
	_check("under a splash it is not heard", _heard(body), [])
	p.water_entry.since = INF
	p.gold += 5.0
	p.barrier[0] = 20.0
	_check("gold and a barrier", _heard(body), ["barrier_gain", "gold"])
	p.barrier[0] = 5.0
	_check("the barrier takes a hit", _heard(body), ["barrier_hit"])
	p.barrier[0] = 0.0
	p.effects[Effects.defs().find(Content.effects["burn"])] = [1.0, 1, 0.0, 0]
	_check("the barrier breaks, a fire takes hold", _heard(body), ["barrier_break", "burn"])
	_check("... once", _heard(body), [])
	_check_cues(p, body)
	_check_searchlight(p)
	_check_lobby()
	p.motor["slide_vel"] = Vector3(8.0, 0.0, 0.0)
	p.hp = 1.0
	_heard(body)
	_check("sliding, nearly dead: both loops", body._loops.keys(), ["slide", "low_health"])
	world.paused = true
	_heard(body)
	_check("a pause stops them", body._loops.keys(), [])
	body.free()
	p.free()
	world.free()
	for left in Sfx.get_children():
		left.free()
	Sfx._voices.clear()
	Sfx._count = 0
	Sfx.reset()
	Sfx.enabled = false


## An ability back from a long cooldown, and Blood Debt giving health back.
func _check_cues(p: Player, body: PlayerSounds) -> void:
	var long := ""
	for def: AbilityDef in Content.abilities.values():
		if not def.attack and def.weapon == null and Abilities.cooldown_of(def, p.stats) >= PlayerSounds.READY_COOLDOWN:
			long = def.id
			break
	p.ability_state = {long: [0, 8.0, 1]}
	_check("a spent ability is silent", _heard(body, 0.1), [])
	p.ability_state[long] = [1, 0.0, 1]
	_check("... and back at once it was only the server correcting", _heard(body), [])
	p.ability_state[long] = [0, 8.0, 1]
	_heard(body, 2.0)
	p.ability_state[long] = [1, 0.0, 1]
	_check("back after its cooldown it says so", _heard(body), ["ability_ready"])
	_check("... once", _heard(body), [])
	p.ability_state.clear()
	p.hp = 10.0
	_heard(body)
	p.hp = 40.0
	_check("healing without Blood Debt is silent", _heard(body), [])
	p.items["vow_blood"] = 1
	p.hp = 43.0
	_check("... a few drops too", _heard(body), [])
	p.hp = 46.0
	_check("Blood Debt giving life back", _heard(body), ["blood_debt"])
	p.hp = 46.5
	_heard(body, 0.5)
	p.items.clear()
	p.hp = p.stats["max_health"]
	_heard(body)


## A watchtower says once that it lost the player it had held, and nothing about one it only brushed.
func _check_searchlight(p: Player) -> void:
	var warning: RefCounted = load("res://mods/core/city_watch_view.gd").Warning.new()
	var hud := Control.new()
	add_child(hud)
	warning.attach(hud)
	for held: bool in [false, true]:
		warning._seen = 1.0 if held else 0.1
		_check("in the light nothing is lost", _told(warning, p, true, 0.1), [])
		_check("... nor for a step over its rim", _told(warning, p, false, 0.2), [])
		_check("gone from it (held: %s)" % held, _told(warning, p, false, 0.3), ["watch_lose"] if held else [])
		_check("... said once", _told(warning, p, false, 1.0), [])
	hud.free()


func _told(warning: RefCounted, p: Player, lit: bool, delta: float) -> Array:
	Sfx._last.clear()
	warning._hear(p, lit, delta)
	return Sfx._last.keys()


## The lobby tells of who comes, who says they are ready and who goes; not of those already there.
func _check_lobby() -> void:
	var screen := LobbyScreen.new()
	var host := [1, "a", "", false]
	for step: Array in [["the list as it was found", [host, [2, "b", "", true]], []],
			["somebody comes", [host, [2, "b", "", true], [3, "c", "", false]], ["lobby_join"]],
			["... and is ready", [host, [2, "b", "", true], [3, "c", "", true]], ["lobby_ready"]],
			["one's own readiness is the button's click", [[1, "a", "", true], [2, "b", "", true], [3, "c", "", true]], []],
			["somebody goes", [[1, "a", "", true], [3, "c", "", true]], ["lobby_leave"]]]:
		Sfx._last.clear()
		screen._tell_of(step[1], 1)
		screen._listed = (step[1] as Array).map(func(row: Array) -> int: return row[0])
		_check(step[0], Sfx._last.keys(), step[2])
	screen.free()


## The sounds the next frame starts, sorted.
func _heard(body: PlayerSounds, delta := 0.016) -> Array:
	Sfx._last.clear()
	body.advance(Vector3.ZERO, delta)
	var out := Sfx._last.keys()
	out.sort()
	return out


## The compressors and the limiter are there once, however often the settings are applied, and the music hears
## the effects: Godot mixes the buses from the last to the first.
func _check_mix() -> void:
	Settings._apply_values()
	Settings._apply_values()
	var music := AudioServer.get_bus_index("Music")
	var sfx := AudioServer.get_bus_index("SFX")
	_check("one effect on each bus", [0, music, sfx].map(AudioServer.get_bus_effect_count), [1, 1, 1])
	_check("the SFX bus is mixed before the music that ducks under it", sfx > music, true)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
