extends Node
## A mod packed by tools/pack_mod.gd holds its pictures, fonts, models and sounds as they are: load() and preload()
## read them, and so do the scenes and resources made in the editor that name them, in a server and a client process.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_assets.gd

const Kit := preload("res://tools/tests/lib/mod_kit.gd")
const Fixture := preload("res://tools/tests/lib/packed_mod_fixture.gd")
const FONT := "res://assets/fonts/FiraSansCondensed-Regular.ttf"
## A scene as the editor saves it in a project whose root is the mod folder, one path written as in the game.
const SCENE := '''[gd_scene load_steps=5 format=3 uid="uid://bcrate000001"]

[ext_resource type="Texture2D" uid="uid://bcrate000002" path="res://art/icon.png" id="1"]
[ext_resource type="FontFile" path="res://art/font.ttf" id="2"]
[ext_resource type="PackedScene" path="res://art/box.glb" id="3"]
[ext_resource type="AudioStream" path="res://mods/crate/art/beep.wav" id="4"]

[node name="Crate" type="Node3D"]

[node name="Sprite" type="Sprite3D" parent="."]
texture = ExtResource("1")

[node name="Label" type="Label3D" parent="."]
font = ExtResource("2")

[node name="Box" parent="." instance=ExtResource("3")]

[node name="Sound" type="AudioStreamPlayer" parent="."]
stream = ExtResource("4")
'''
const RESOURCE := '''[gd_resource type="StyleBoxTexture" load_steps=2 format=3]

[ext_resource type="Texture2D" path="res://art/icon.png" id="1"]

[resource]
texture = ExtResource("1")
'''
const MAIN := '''extends ModBase

const ICON := preload("art/icon.png")
const SCENE := preload("crate.tscn")


func _mod_init() -> void:
	print("[crate] preload %s %s" % [ICON.get_class(), ICON.get_size()])
	var here := "res://mods/crate/art/"
	for file in ["icon.png", "icon.svg", "font.ttf", "box.glb", "beep.wav", "hum.ogg"]:
		var made := load(here + file)
		print("[crate] load %s %s %s" % [file, made.get_class() if made else "null", ResourceLoader.exists(here + file)])
	var crate := SCENE.instantiate()
	var texture: Texture2D = crate.get_node("Sprite").texture
	var font: Font = crate.get_node("Label").font
	var stream: AudioStream = crate.get_node("Sound").stream
	print("[crate] scene %s %s %s %s" % [texture.get_size() if texture else null, font.get_string_size("Ab").x > 0.0 if font else null,
		crate.get_node("Box").find_children("*", "MeshInstance3D", true, false).size(), stream.get_length() > 0.1 if stream else null])
	crate.free()
	var style := load("res://mods/crate/style.tres") as StyleBoxTexture
	print("[crate] tres %s" % [style.texture.get_size() if style and style.texture else null])
	var core := load("res://mods/core/sounds/music/menu.ogg")
	print("[crate] the game's own %s" % core.get_class())
'''
const WANT := [
	"[crate] preload ImageTexture (16.0, 8.0)",
	"[crate] load icon.png ImageTexture true",
	"[crate] load icon.svg ImageTexture true",
	"[crate] load font.ttf FontFile true",
	"[crate] load box.glb PackedScene true",
	"[crate] load beep.wav AudioStreamWAV true",
	"[crate] load hum.ogg AudioStreamOggVorbis true",
	"[crate] scene (16.0, 8.0) true 3 true",
	"[crate] tres (16.0, 8.0)",
	"[crate] the game's own AudioStreamOggVorbis",
]

var _failed := 0
var _kit := Kit.new()


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := _source()
	var mods := _kit.pack("mods", [folder])
	for side: Array in [["server", ["--server", "--port=0"]], ["client", []]]:
		var out: String = _kit.game(mods, side[1] + ["--quit-after-sec=0.5"])[1]
		for line: String in WANT:
			_check("%s: %s" % [side[0], line], line in out, true)
		_check("%s: no errors of loading" % side[0], "ERROR:" in out, false)
	# Run from the source folder, as an author does: scenes name the paths of the game there.
	var output: Array = []
	OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--", "--server",
		"--port=0", "--quit-after-sec=0.5", "--mods-dir=" + _kit.path("none"), "--mods-cfg=" + _kit.path("dev.cfg"),
		"--mod-dev=" + folder], output, true)
	var out := "\n".join(output)
	for line: String in WANT:
		_check("--mod-dev: %s" % line, line in out, true)
	_failed += _kit.failed
	_kit.clean()
	print("[test] mod_assets: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _source() -> String:
	var folder := _kit.source("crate", {}, {"main.gd": MAIN, "crate.tscn": SCENE, "style.tres": RESOURCE,
		"art/font.ttf": FileAccess.get_file_as_bytes(FONT), "art/hum.ogg": FileAccess.get_file_as_bytes(Fixture.OGG),
		"art/icon.svg": '<svg xmlns="http://www.w3.org/2000/svg" width="4" height="4"><rect width="4" height="4"/></svg>',
		# Left by the editor in the author's project: it names an import that is not packed.
		"art/icon.png.import": '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\npath="res://.godot/imported/none.ctex"\n',
		"addons/dd_api/mod_api.gd": "class_name ModApi\n"})
	var image := Image.create_empty(16, 8, false, Image.FORMAT_RGB8)
	image.fill(Color.RED)
	image.save_png(folder.path_join("art/icon.png"))
	Fixture._wav(folder.path_join("art/beep.wav"))
	Fixture._model(folder.path_join("art/box.glb"), 1.0)
	return folder


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
