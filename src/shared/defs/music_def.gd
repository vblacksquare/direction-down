class_name MusicDef
extends RefCounted
## One looping layer of a music track (Music, the client's player). Pure data: a server or a headless
## client never loads the file.
##
## Definitions with the same `track` play together, in step, so they need one tempo and length; how much
## is going on decides which of them are heard (`intensity`). The game plays the tracks "menu", "run" and
## "boss". Registering an id again replaces that layer, a new id adds one; an empty `file` removes it.

var id := ""
var track := "run"
## Path of the loop, OGG or WAV (res://...; ModApi.music resolves paths relative to the mod's folder).
var file := ""
## The layer comes in when the run's intensity (0..1, Music.intensity) reaches this; 0 always plays.
var intensity := 0.0
var volume_db := 0.0
var bpm := 120.0
## Length of the loop in beats; 0 takes it from the file.
var beats := 0
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	track = str(d.get("track", track))
	file = str(d.get("file", ""))
	intensity = clampf(float(d.get("intensity", intensity)), 0.0, 1.0)
	volume_db = float(d.get("volume_db", volume_db))
	bpm = maxf(float(d.get("bpm", bpm)), 0.0)
	beats = maxi(int(d.get("beats", beats)), 0)
	mod_id = p_mod_id
