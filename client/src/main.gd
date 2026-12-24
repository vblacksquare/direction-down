extends Node
## Starts the client: reads its settings, hands over to a newer client if one is installed, builds the screen.

var app: App
var shell: Shell


func _ready() -> void:
	ClientConfig.load_all(Net.args)
	Prefs.load_file()
	if SelfUpdate.redirect():
		get_tree().quit()
		return
	Engine.max_fps = 60
	get_window().min_size = Vector2i(960, 540)
	app = App.new()
	add_child(app)
	shell = Shell.new()
	shell.app = app
	add_child(shell)
	app.refresh()
	# Come this far, this client may be started again.
	await get_tree().process_frame
	SelfUpdate.mark_healthy()
