class_name StatsOverlay
extends CanvasLayer
## What the game costs while it runs: F3 shows and hides it (--stats starts with it shown). With --fps-report=SECONDS it
## also measures a match for that long once the player is in it, prints the result, writes it to user://fps_report.txt
## and quits (tools/fps.sh).
##
## Hook "client.stats" (ctx.world, lines): a mod may add lines of its own.

const REFRESH := 0.5
## Seconds after the player is in before a report starts counting: the first ones pay for what is made once.
const SETTLE := 5.0
const REPORT_FILE := "user://fps_report.txt"

## World of the match, or null (main.gd's `world`).
var _world_of: Callable
var _label := Label.new()
var _wait := 0.0
var _last_usec := 0
## Frame times since the label was last written, ms.
var _recent := PackedFloat32Array()
var _down := 0.0
var _up := 0.0
var _report_for := 0.0
var _settled := 0.0
var _measured := 0.0
var _frames := PackedFloat32Array()
var _sums := {"draw_calls": 0.0, "primitives": 0.0, "enemies": 0.0}
## ModProfiler.mark() of the last time the label was written, while it is shown.
var _cost_mark: Dictionary = {}
var _looking := false


func _init(world_of: Callable) -> void:
	_world_of = world_of
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)
	_report_for = maxf(float(Net.arg("fps-report", "0")), 0.0)
	visible = Net.has_arg("stats") or _report_for > 0.0
	if _report_for > 0.0 and DisplayServer.get_name() != "headless":
		# What the machine can do, not what the screen or a limit allows.
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode == KEY_F3:
		visible = not visible


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last_usec) / 1000.0 if _last_usec > 0 else 0.0
	_last_usec = now
	# The mods' time is measured only while somebody looks, and not for a measure of the frame rate.
	var looking := visible and _report_for <= 0.0
	if looking != _looking:
		_looking = looking
		ModProfiler.want("overlay", looking)
		_cost_mark = ModProfiler.mark()
	if not visible or ms <= 0.0:
		return
	_recent.append(ms)
	var world: World = _world_of.call()
	if _report_for > 0.0 and world and world.local_player:
		_record(ms, world)
	_wait -= ms / 1000.0
	if _wait <= 0.0:
		_wait = REFRESH
		_label.text = "\n".join(lines(world))
		_recent.clear()


## The text shown, a line each.
func lines(world: World) -> Array:
	var frames := summary(_recent)
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var ping := 0.0
	var spent := REFRESH
	if peer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and not multiplayer.is_server():
		ping = peer.get_peer(1).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)
		_down = peer.host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA) / 1000.0 / spent
		_up = peer.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA) / 1000.0 / spent
	var enemies: int = world.enemy_view.cur.size() if world and world.enemy_view else 0
	var out: Array = [
		tr("STATS_FRAMES") % [Performance.get_monitor(Performance.TIME_FPS), frames.average_ms, frames.worst_ms],
		tr("STATS_NET") % [Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, ping, _down, _up],
		tr("STATS_SCENE") % [enemies, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1e6]]
	var scale := get_viewport().scaling_3d_scale
	if scale < 0.99:
		out.append(tr("STATS_SCALE") % roundi(scale * 100.0))
	if ModProfiler.on:
		var rows := ModProfiler.report(_cost_mark)
		_cost_mark = ModProfiler.mark()
		if not rows.is_empty():
			out.append(tr("STATS_MODS"))
			for row: Dictionary in rows.slice(0, 6):
				out.append(tr("STATS_MOD") % [row.mod, row.frame_ms, row.tick_ms, row.top, row.top_ms])
	if world and Hooks.has_handlers("client.stats"):
		Hooks.emit("client.stats", {"world": world, "lines": out})
	return out


## Of frame times in ms: how many, frames a second on average, at the median and in the slowest hundredth, the average
## and the longest frame.
static func summary(frames: PackedFloat32Array) -> Dictionary:
	if frames.is_empty():
		return {"frames": 0, "fps": 0.0, "median_fps": 0.0, "low_fps": 0.0, "average_ms": 0.0, "worst_ms": 0.0}
	var sorted := frames.duplicate()
	sorted.sort()
	var total := 0.0
	for ms in sorted:
		total += ms
	var slowest := maxi(sorted.size() / 100, 1)
	var slow := 0.0
	for k in slowest:
		slow += sorted[sorted.size() - 1 - k]
	return {"frames": sorted.size(), "fps": 1000.0 * sorted.size() / total,
		"median_fps": 1000.0 / maxf(sorted[sorted.size() / 2], 0.001), "low_fps": 1000.0 * slowest / maxf(slow, 0.001),
		"average_ms": total / sorted.size(), "worst_ms": sorted[sorted.size() - 1]}


func _record(ms: float, world: World) -> void:
	if _settled < SETTLE:
		_settled += ms / 1000.0
		return
	_measured += ms / 1000.0
	_frames.append(ms)
	_sums.draw_calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	_sums.primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_sums.enemies += world.enemy_view.cur.size()
	if _measured >= _report_for:
		_report()


func _report() -> void:
	var s := summary(_frames)
	var size := DisplayServer.window_get_size()
	var text := "%s  %s  %dx%d  %.0f s\nFPS %.1f average, %.1f median, %.1f in the slowest 1%%; worst frame %.1f ms\ndraw calls %.0f, triangles %.2f million, video memory %.0f MB, enemies %.0f" % [
		Time.get_datetime_string_from_system(), RenderingServer.get_video_adapter_name(), size.x, size.y, _measured,
		s.fps, s.median_fps, s.low_fps, s.worst_ms, _sums.draw_calls / s.frames, _sums.primitives / s.frames / 1e6,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1e6, _sums.enemies / s.frames]
	_report_for = 0.0
	print("[fps] %s" % text)
	var file := FileAccess.open(REPORT_FILE, FileAccess.WRITE)
	if file:
		file.store_string(text + "\n")
		print("[fps] written to %s" % ProjectSettings.globalize_path(REPORT_FILE))
	get_tree().quit()
