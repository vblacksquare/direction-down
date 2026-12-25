class_name SoundDef
extends RefCounted
## A sound the game can play (Sfx): one or more files, one of them picked at random each time.
## Pure data. Clients play it; a server or a headless client never loads the files.
##
## The game plays some ids itself (hits, pickups, menus, see docs/modding.md); content names its own
## sounds in its definitions (EnemyDef.attack_sound, AbilityDef.sound...). Registering an id again
## replaces the sound, which is how a mod changes a base game sound.

var id := ""
## Paths of the files (res://...; ModApi.sound resolves paths relative to the mod's folder).
var files: PackedStringArray = []
var volume_db := 0.0
## Each play changes the pitch by up to this fraction either way (0.06 = ±6%), so repeats don't sound
## machine-gunned.
var pitch_random := 0.06
## Each play changes the volume by up to this many dB.
var volume_random_db := 1.0
## At most this many copies sound at once; a new one stops the oldest.
var max_voices := 4
## A second play within this many seconds of the last one is dropped (one hit sound for a sweep that
## hits five enemies at once).
var min_interval := 0.03
## "SFX", "Ambience" (the sound of the place) or "Music" (Settings.BUSES), so the volume sliders reach it.
var bus := "SFX"
## Plays until stopped (ambience, hums); only Sfx.loop() plays it.
var loop := false
## A positional sound is not heard beyond this distance, metres.
var max_distance := 40.0
## Above 0 it plays even when the game is short of voices (warnings of danger).
var priority := 0
## Translation key of what the sound tells ("A war horn"), shown as a subtitle with where it comes from
## (Captions). "" for a sound that tells nothing the eyes don't.
var subtitle := ""
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = FormerIds.today(str(d.get("id", "")))
	var f: Variant = d.get("files", [])
	files = PackedStringArray([f] if f is String else f)
	volume_db = float(d.get("volume_db", volume_db))
	pitch_random = clampf(float(d.get("pitch_random", pitch_random)), 0.0, 0.9)
	volume_random_db = maxf(float(d.get("volume_random_db", volume_random_db)), 0.0)
	max_voices = maxi(int(d.get("max_voices", max_voices)), 1)
	min_interval = maxf(float(d.get("min_interval", min_interval)), 0.0)
	bus = str(d.get("bus", bus))
	loop = bool(d.get("loop", loop))
	max_distance = float(d.get("max_distance", max_distance))
	priority = int(d.get("priority", priority))
	subtitle = str(d.get("subtitle", subtitle))
	mod_id = p_mod_id
