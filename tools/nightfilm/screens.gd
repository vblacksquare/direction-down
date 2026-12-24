extends Node
## Films the screens before a match, which are no match to play a shot in: the main menu, the hero selection, the
## party in the lobby with its countdown, the loading picture and the first seconds on the planet. An autoload of the
## film copy, idle without --screens=menu|lobby|server (screens.py gives it). "server" is the lobby's server: it starts
## the run when the filming client says so (--flag=FILE), so that the countdown on the film takes its three seconds
## however slowly the frames are drawn.

## The heroes in the order the selection shows them, and when.
const PICKS := [[5.6, "spearman"], [7.6, "walker"], [9.6, "mage"]]
const LOCK := 12.0
## Seconds the lobby is seen before this player is ready, and the length of the countdown as shown.
const WAIT := 3.0
const COUNT := 3.0

var mode := ""
var clock := 0.0
var _done := {}
var _count := -1.0
var _landed := -1.0


func _ready() -> void:
	mode = Net.arg("screens", "")
	set_process(mode != "")


func _process(delta: float) -> void:
	var main := get_tree().root.get_node_or_null("Main")
	if main == null:
		return
	# The film has its own music; the game's sounds stay.
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), true)
	match mode:
		"menu":
			_menu(main, delta)
		"lobby":
			_lobby(main, delta)
		"server":
			_server(main)


## True once, when `at` is reached.
func _once(key: String, at := 0.0) -> bool:
	if clock < at or _done.has(key):
		return false
	_done[key] = true
	return true


func _mark(name: String) -> void:
	print("[screens] %s starts at movie frame %d" % [name, Engine.get_process_frames()])


func _menu(main: Node, delta: float) -> void:
	if main.menu == null:
		return
	clock += delta
	var select: CharacterSelect = main.menu.select
	if _once("menu"):
		_mark("menu")
		# Choosing must not start a game.
		for link: Dictionary in select.locked.get_connections():
			select.locked.disconnect(link.callable)
	if _once("select", 4.6):
		main.menu.show_select()
		_mark("select")
	for pick: Array in PICKS:
		if _once(pick[1], pick[0]):
			select.pick(pick[1])
			_mark("pick_" + str(pick[1]))
	if _once("lock", LOCK):
		select.lock_in()
		_mark("lock")
	if _once("end", LOCK + 1.6):
		get_tree().quit()


func _lobby(main: Node, delta: float) -> void:
	var screen: LobbyScreen = main._lobby_screen
	var world: World = main.world
	if world == null:
		# The party is all there and on its stage.
		if screen == null or main._lobby.state.get("members", []).size() < 4:
			return
		clock += delta
		if _once("lobby", 0.0):
			_mark("lobby")
		if _once("ready", WAIT):
			main._lobby.send_ready(true)
			_count = COUNT
			_mark("countdown")
		if _count >= 0.0:
			# Ahead of the screen's own step, which takes this frame's time off again.
			screen._countdown = maxf(_count, 0.01) + delta
			screen.party.countdown = _count
			if _count == 0.0 and _once("go"):
				FileAccess.open(Net.arg("flag"), FileAccess.WRITE).store_line("go")
			_count = maxf(_count - delta, 0.0)
		return
	var curtain := _find(get_tree().root, func(n: Node) -> bool: return n is LoadingScreen) as LoadingScreen
	if curtain:
		if _once("loading"):
			_mark("loading")
		# The loading picture goes by the wall clock; on film it goes by the film's.
		curtain.set_process(false)
		curtain.advance(delta)
		return
	if world.view_player() == null:
		return
	if _landed < 0.0:
		_landed = 0.0
		_mark("landed")
	_landed += delta
	if _landed > 6.0:
		get_tree().quit()


func _server(main: Node) -> void:
	if not _done.has("go") and FileAccess.file_exists(Net.arg("flag")):
		_done["go"] = true
		main.get_node("Lobby").start()


func _find(node: Node, test: Callable) -> Node:
	if test.call(node):
		return node
	for child in node.get_children():
		var found := _find(child, test)
		if found:
			return found
	return null
