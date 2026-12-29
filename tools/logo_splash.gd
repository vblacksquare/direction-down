extends Node
## Draws assets/logo/splash.png, what the engine shows while the program loads: the first moment of LogoIntro, so that
## the one goes over into the other. Run after a change to LogoMark or to the intro's layout; it needs a renderer.
##
## Usage: tools/logo_splash.sh [frames dir]
## With --frames=DIR it also saves the whole intro there, picture by picture, 30 a second, with its shortest wait.

const SIZE := Vector2i(1920, 1080)
const PATH := "res://assets/logo/splash.png"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var view := SubViewport.new()
	view.size = SIZE
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# Smooth edges: the picture is drawn once and scaled by the engine.
	view.msaa_2d = Viewport.MSAA_8X
	add_child(view)
	var intro := LogoIntro.new()
	view.add_child(intro)
	intro.set_process(false)
	await _save(view, PATH)
	if Net.has_arg("frames"):
		DirAccess.make_dir_recursive_absolute(Net.arg("frames"))
		var i := 0
		while intro.time < LogoIntro.LENGTH:
			await _save(view, "%s/%03d.png" % [Net.arg("frames"), i])
			intro._process(1.0 / 30.0)
			i += 1
	get_tree().quit()


func _save(view: SubViewport, path: String) -> void:
	for i in 2:
		await RenderingServer.frame_post_draw
	var error := view.get_texture().get_image().save_png(path)
	print("[logo] %s: %s" % [path, error_string(error)])
