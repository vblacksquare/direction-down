extends "res://tests/lib/case.gd"
## What a player does in the try-out, with the real exports tools/try_client.sh serves, and no window: install the
## oldest version, update to the newest, switch, add a mod of the catalogue, press Play. Run by
## tools/try_client.sh --check; otherwise it passes without checking anything.

var app: App
var notices: Array = []


func run() -> void:
	var net := root.get_node("Net")
	if not net.args.has("try-check"):
		print("skipped: tools/try_client.sh --check runs this")
		return
	ClientConfig.platform = {"Windows": "windows", "macOS": "macos"}.get(OS.get_name(), "linux")
	app = App.new()
	app.notice.connect(func(key: String, args: Array, kind: String) -> void: notices.append([key, args, kind]))
	root.add_child(app)
	await app.refresh()
	await until(func() -> bool: return not app.fetching_mods, 60.0, "the lists")
	var all := app.versions()
	if not check(not all.is_empty(), "versions are listed (%s)" % app.index.error):
		return
	var newest: String = all[0].version
	var oldest: String = all[-1].version
	await _install(oldest)
	if newest != oldest:
		await _install(newest)
		eq(app.records.size(), 2, "both versions side by side")
		app.select(oldest)
		eq(app.selected(), oldest, "switched back")
		app.select(newest)

	await app.install_mod("example_hook")
	check(root.get_node("Mods").find("example_hook") != null, "a mod of the catalogue is installed (%s)" % [notices])

	net.args["game-engine-args"] = "--headless"
	net.args["game-args"] = "--quit-after-sec=8"
	for version: String in [oldest, newest] if oldest != newest else [newest]:
		app.select(version)
		eq(app.play(version), "", "%s starts" % version)
		await until(func() -> bool: return not app.launcher.is_running(), 180.0, "the game ends by itself")
		app.launcher.stop()
		var log_text := FileAccess.get_file_as_string(app.launcher.log_path)
		eq(app.launcher.exit_code(), 0, "%s: exit code" % version)
		check("example_hook" in log_text.get_slice("[mods] side=client loaded:", 1).get_slice("\n", 0),
			"%s runs with the mod" % version)
		check(not "SCRIPT ERROR" in log_text, "%s: no script errors" % version)
		print("try: %s started and closed" % version)


func _install(version: String) -> void:
	var got := {"received": 0, "total": 0}
	await app.install(version)
	await until(func() -> bool:
		if app.job:
			var state: Dictionary = app.job.state()
			got.received = state.received
			got.total = state.total
		return not app.busy(), 600.0, "installing " + version)
	check(not app.failures.has(version), "%s installs (%s)" % [version, app.failures.get(version, "")])
	print("try: %s installed, %.1f MB of %.1f MB downloaded" % [version, got.received / 1048576.0,
		got.total / 1048576.0])
