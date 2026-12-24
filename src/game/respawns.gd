class_name Respawns
extends Node
## Where players appear (the hook "player.place") and the way back for the fallen of a mode that respawns them
## (World.respawn): the server counts match time down, the fallen player sees the countdown. A run does not end while
## somebody is coming back. It sits at /root/Main/World/Respawns on the server and on clients and carries their RPCs.

## Seconds World.respawn may be asked to wait at most.
const MAX_DELAY := 600.0

var world: World
## Server: player name -> {"left" (seconds), "position" (Vector3 or null), "health" (share)}. By name, so that it
## waits for one who reconnects.
var pending: Dictionary = {}
## Client: seconds until this player is back, 0 for no countdown.
var countdown := 0.0
## Server: where the respawn under way puts its player, instead of a spawn point.
var _at: Variant = null
var _screen: CanvasLayer
var _label: Label


func _init() -> void:
	name = "Respawns"


# === Server ==================================================================

## World.respawn.
func respawn(target: Dictionary, options: Dictionary) -> bool:
	var p: Player = world.players.get(target.get("id", 0)) if target.get("kind") == "player" else null
	if not world.is_server or world.run_over or p == null or p.alive:
		return false
	var at: Variant = options.get("position")
	var entry := {"left": clampf(float(options.get("delay", 0.0)), 0.0, MAX_DELAY),
		"position": at if at is Vector3 else null, "health": clampf(float(options.get("health", 1.0)), 0.0, 1.0)}
	if entry.left <= 0.0:
		return _back(p, entry)
	pending[p.player_name] = entry
	send_to(p.peer_id)
	return true


## Whether somebody in the match is on the way back: the run is not lost while so.
func waiting() -> bool:
	for p: Player in world.players.values():
		if not p.alive and pending.has(p.player_name):
			return true
	return false


## The player is alive again, by whatever means.
func revived(p: Player) -> void:
	if pending.erase(p.player_name):
		_tell(p.peer_id, 0.0)


## Every tick of the match.
func step(delta: float) -> void:
	if pending.is_empty():
		return
	for p: Player in world.players.values():
		var entry: Variant = pending.get(p.player_name)
		if entry == null or p.alive:
			continue
		entry.left -= delta
		if entry.left <= 0.0:
			_back(p, entry)


func _back(p: Player, entry: Dictionary) -> bool:
	_at = entry.position
	var done := world.revive_player({"kind": "player", "id": p.peer_id}, {"kind": "none", "id": 0}, entry.health)
	_at = null
	return done


func clear() -> void:
	for p: Player in world.players.values():
		if pending.has(p.player_name):
			_tell(p.peer_id, 0.0)
	pending.clear()


## A player enters: one who left while on the way back sees the countdown again.
func send_to(peer: int) -> void:
	var p: Player = world.players.get(peer)
	if p and pending.has(p.player_name):
		_tell(peer, maxf(pending[p.player_name].left, 0.01))


## Server: a player appears: "start" (a run begins), "respawn", "level" (a level of the run), "flight" (aboard the ship
## between two planets) or "joined" (into a run under way), turned to `facing` if one is given. "player.place" may move
## the spot and turn the player.
func place(p: Player, reason: String, position: Vector3, facing: float = NAN) -> void:
	if reason == "respawn" and _at != null:
		position = _at
	var yaw := p.yaw if is_nan(facing) else facing
	if Hooks.has_handlers("player.place"):
		var ctx := {"world": world, "player": {"kind": "player", "id": p.peer_id}, "reason": reason,
			"position": position, "yaw": yaw}
		Hooks.emit("player.place", ctx)
		if ctx.position is Vector3 and (ctx.position as Vector3).is_finite():
			position = ctx.position
		if is_finite(float(ctx.yaw)):
			yaw = wrapf(float(ctx.yaw), -PI, PI)
	p.teleport(position)
	if yaw != p.yaw:
		p.yaw = yaw
		# The owner sends its own view direction: it has to take this one over.
		if world.ready_peers.has(p.peer_id) and world._reachable(p.peer_id):
			_s_face.rpc_id(p.peer_id, yaw)


func _tell(peer: int, seconds: float) -> void:
	if world.ready_peers.has(peer) and world._reachable(peer):
		_s_respawn.rpc_id(peer, seconds)


# === Client ==================================================================

@rpc("authority", "reliable")
func _s_respawn(seconds: float) -> void:
	countdown = seconds
	_show()


@rpc("authority", "reliable")
func _s_face(yaw: float) -> void:
	if world.local_player:
		world.local_player.yaw = yaw
		world.local_player.orbit = Vector2.ZERO


func _process(delta: float) -> void:
	if world == null or world.is_server or countdown <= 0.0:
		return
	# Only the server takes it back: the countdown may come before the death it belongs to.
	if world.run_over:
		countdown = 0.0
	elif not world.paused:
		# The last moment is the server's to say.
		countdown = maxf(countdown - delta, 0.01)
	_show()


func _show() -> void:
	if world == null or world.is_bot:
		return
	if _screen == null:
		if countdown <= 0.0:
			return
		_screen = CanvasLayer.new()
		_screen.layer = 4
		add_child(_screen)
		_label = HudStyle.caption(34, UiStyle.bone)
		_label.name = "Countdown"
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.add_theme_color_override("font_outline_color", UiStyle.ink)
		_label.add_theme_constant_override("outline_size", 8)
		_screen.add_child(_label)
		_label.set_anchors_and_offsets_preset(Control.PRESET_HCENTER_WIDE)
		_label.offset_top = 60.0
		_label.offset_bottom = 110.0
	_screen.visible = countdown > 0.0 and world.local_player != null and not world.local_player.alive
	_label.text = (tr("HUD_RESPAWN") % ceili(countdown)).to_upper()
