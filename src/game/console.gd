class_name Console
extends Node
## The console: takes command lines (Commands) and runs them. It sits at /root/Main/Console on the server and on clients,
## so it carries its own RPCs. A command of the client runs here, one of the server is sent there; the server runs it only
## for whoever may command it (allowed) and answers with a line for the console's window (ConsoleWindow).

const MAX_LINE := 1000

## Client: a line to show; `failed` marks a refusal.
signal answered(text: String, failed: bool)
## Client, for main.gd.
signal leave_requested
signal connect_requested(address: String)
signal quit_requested

## Commands for everyone (CommandDef.everyone) from those who may not command the server.
var _limit := RateLimit.new(3.0, 0.5, 0.5)
## Server: what the commands changed for everybody, and whether there is anything to tell the players who come.
var cheats: Cheats
var _changed := false


func _init() -> void:
	name = "Console"


func _ready() -> void:
	Net.peer_left.connect(func(peer: int, _name: String) -> void:
		if cheats:
			cheats.forget(peer))


# --- Client ------------------------------------------------------------------

## The player entered `line`.
func submit(line: String) -> void:
	for part in Commands.split(line.left(MAX_LINE)):
		var def := Commands.find(Commands.words(part)[0][0])
		if def and def.side == "client":
			_answer(run(def, part, 0))
		elif ModMessages.world != null and not multiplayer.is_server():
			_c_command.rpc_id(1, part)
		elif def == null:
			_answer(Commands.error("CONSOLE_UNKNOWN", [Commands.words(part)[0][0]]))
		else:
			_answer(Commands.error("CONSOLE_NOT_IN_MATCH"))


func _answer(reply: Variant) -> void:
	var failed: bool = reply is Dictionary
	var text := Commands.text_of(reply.error if failed else reply)
	if text != "":
		answered.emit(text, failed)


@rpc("authority", "reliable")
func _s_answer(reply: Variant) -> void:
	_answer(reply)


@rpc("authority", "reliable")
func _s_cheats(state: Dictionary) -> void:
	cheats = Cheats.new()
	cheats.from_dict(state)
	cheats.apply(ModMessages.world)
	var world := ModMessages.world
	if world and world.hud:
		world.hud.refresh_items()


## The client has left the match: the next server knows nothing of this one's changes.
func left_match() -> void:
	if cheats:
		cheats = null
		Cheats.restore()


# --- Server ------------------------------------------------------------------

@rpc("any_peer", "reliable")
func _c_command(line: String) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or not Net.accepted_peers.has(peer) or line.length() > MAX_LINE:
		return
	_s_answer.rpc_id(peer, command(line, peer))


## Runs one command of the server for `peer` and returns the answer.
func command(line: String, peer: int) -> Variant:
	var given := Commands.words(line)
	if given.is_empty():
		return null
	var def := Commands.find(given[0][0])
	if not allowed(peer, def):
		print("[server] refused the console to peer %d" % peer)
		return Commands.error("CONSOLE_DENIED")
	if def and def.everyone and not allowed(peer, null) and not _limit.allow(peer):
		return Commands.error("CHAT_SLOW")
	if def == null or def.side != "server":
		return Commands.error("CONSOLE_UNKNOWN", [given[0][0]])
	var world := ModMessages.world
	if world == null or (world.lobby and world.lobby.holds_run()) or not world.stages.loading.is_empty():
		return Commands.error("CONSOLE_NOT_IN_MATCH")
	print("[server] console, %s: %s" % [Net.accepted_peers.get(peer, "?"), line])
	return run(def, line, peer)


## The host of a local server; on a server started with --cheats everybody, but for commands that are the host's alone.
## A command for everyone is anybody's.
func allowed(peer: int, def: CommandDef) -> bool:
	var world := ModMessages.world
	if world and world.lobby and world.lobby.members.get(peer, {}).get("host", false):
		return true
	if def and def.everyone and not def.host_only:
		return true
	return Net.has_arg("cheats") and not (def and def.host_only)


func run(def: CommandDef, line: String, peer: int) -> Variant:
	var world := ModMessages.world
	var me: Player = null
	if world:
		me = world.players.get(peer) if world.is_server else world.local_player
	var parsed := Commands.parse(def, line, world, me)
	if parsed.has("error"):
		return parsed
	if not def.run.is_valid():
		return null
	return def.run.call({"world": world, "player": me, "peer": peer, "args": parsed.args, "console": self})


## Server: the state every client has to share, to be changed and then given to share_cheats().
func shared_cheats() -> Cheats:
	if cheats == null:
		cheats = Cheats.new()
	return cheats


func share_cheats() -> void:
	_changed = true
	shared_cheats().apply(ModMessages.world)
	for peer: int in ModMessages.world.ready_peers:
		if ModMessages.world._reachable(peer):
			_s_cheats.rpc_id(peer, cheats.to_dict())


func reset_cheats() -> void:
	cheats = Cheats.new()
	share_cheats()


## Server: somebody has entered the match, and everybody has been told of it.
func player_entered() -> void:
	if _changed:
		share_cheats()
