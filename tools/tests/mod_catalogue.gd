extends Node
## The mods menu as a catalogue: install by "author/repository" and updates against a mock of GitHub on this computer,
## descriptions, pictures, dependencies, what is replaced, profiles as text, and the page itself. Never the real
## GitHub. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_catalogue.gd

var _failed := 0
var _dir := OS.get_temp_dir().path_join("dd_catalogue_%d" % OS.get_process_id())
var _mods := _dir.path_join("mods")
var _server := TCPServer.new()
## Path -> bytes the mock answers with.
var _files: Dictionary = {}
var _asked: Array = []
var _peers: Array = []  # [StreamPeerTCP, request so far]
var _api := ""


func _ready() -> void:
	TranslationServer.set_locale("ru")
	DirAccess.make_dir_recursive_absolute(_mods)
	var port := int(OS.get_environment("PORT")) if OS.get_environment("PORT") != "" else 27180
	while _server.listen(port, "127.0.0.1") != OK and port < 65000:
		port += 1
	_api = "http://127.0.0.1:%d" % port
	Net.args["mods-dir"] = _mods
	Net.args["mods-cfg"] = _dir.path_join("mods.cfg")
	Net.args["mods-api"] = _api
	# Two mods installed by hand that replace one file of the game, and one that needs a mod that is not there.
	_pack(_mods, "alpha", "1.0.0", {"description": {"ru": "Первый", "en": "First"}, "picture": "icon.png",
		"author": "Алёна", "tags": ["grapple", "freeze", "my-own"]},
		{"res://src/shared/nothing.gd": "# alpha"})
	_pack(_mods, "beta", "1.0.0", {"requires": {"gamma": "2.0"}}, {"res://src/shared/nothing.gd": "# beta"})
	Mods.load_all("client")
	_run()


## Writes <id>.pck with a mod.json and a script.
func _pack(folder: String, id: String, version: String, json: Dictionary = {}, extra: Dictionary = {},
		script: String = "extends ModBase\n") -> String:
	var info := {"id": id, "version": version, "api": "1.0", "name": id.capitalize()}
	info.merge(json, true)
	var path := folder.path_join(id + ".pck")
	var packer := PCKPacker.new()
	packer.pck_start(path)
	packer.add_file_from_buffer("res://mods/%s/mod.json" % id, JSON.stringify(info).to_utf8_buffer())
	packer.add_file_from_buffer("res://mods/%s/main.gd" % id, script.to_utf8_buffer())
	if info.has("picture"):
		var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		image.fill(Color.RED)
		packer.add_file_from_buffer("res://mods/%s/%s" % [id, info.picture], image.save_png_to_buffer())
	for target: String in extra:
		packer.add_file_from_buffer(target, str(extra[target]).to_utf8_buffer())
	packer.flush()
	return path


## A release of the mock: the packs of `assets` (file name -> path on disk) under /releases/<which>.
func _release(repo: String, which: String, tag: String, assets: Dictionary) -> void:
	var listed: Array = []
	for name: String in assets:
		var url := "/assets/%s/%s/%s" % [repo, tag, name]
		_files[url] = FileAccess.get_file_as_bytes(assets[name])
		listed.append({"name": name, "browser_download_url": _api + url})
	_files["/repos/%s/releases/%s" % [repo, which]] = JSON.stringify({"tag_name": tag, "assets": listed}).to_utf8_buffer()


func _process(_delta: float) -> void:
	while _server.is_connection_available():
		_peers.append([_server.take_connection(), ""])
	for row: Array in _peers.duplicate():
		var peer: StreamPeerTCP = row[0]
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_peers.erase(row)
			continue
		if peer.get_available_bytes() > 0:
			row[1] += peer.get_utf8_string(peer.get_available_bytes())
		if "\r\n\r\n" not in row[1]:
			continue
		var path: String = row[1].get_slice(" ", 1)
		_asked.append(path)
		var body: PackedByteArray = _files.get(path, PackedByteArray())
		peer.put_data(("HTTP/1.1 %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n"
			% ["200 OK" if _files.has(path) else "404 Not Found", body.size()]).to_utf8_buffer())
		if not body.is_empty():
			peer.put_data(body)
		_peers.erase(row)


func _run() -> void:
	await get_tree().process_frame
	_check_repo()
	_check_details()
	await _check_install()
	await _check_updates()
	_check_profiles()
	await _check_page()
	_server.stop()
	print("[test] mod_catalogue: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_repo() -> void:
	_check("a repository is read however it is written", ["a/b", " https://github.com/a/b.git ", "github.com/a/b@v1",
		"a", "a/b/c", "a/../b@x y", ""].map(ModDownloader.repo_of), ["a/b", "a/b", "a/b@v1", "", "", "", ""])


func _check_details() -> void:
	var alpha := Mods.find("alpha")
	_check("a description by language", ModLibrary.description(alpha), "Первый")
	var picture := ModLibrary.picture(alpha)
	_check("a picture out of the pack", picture.get_size() if picture else Vector2.ZERO, Vector2(8, 8))
	_check("what a mod needs and lacks", ModLibrary.dependencies(Mods.find("beta")),
		[{"id": "gamma", "least": "2.0", "have": "", "state": "missing"}] as Array[Dictionary])
	_check("what it replaces", ModLibrary.replaced_files(alpha), ["res://src/shared/nothing.gd"])
	var conflicts := Mods.file_conflicts()
	_check("two mods that replace one file", conflicts.values(), [["alpha", "beta"]])
	var menu := ModsMenu.new()
	_check("... are named with what the file is", menu.catalogue.conflict(conflicts.keys()[0], conflicts.values()[0]),
		"Моды Alpha, Beta заменяют одно и то же: скрипт игры src/shared/nothing.gd. Сработает «Beta».")
	menu.free()


func _download(work: Callable) -> Dictionary:
	var downloader := ModDownloader.new()
	add_child(downloader)
	var out: Dictionary = await work.call(downloader)
	downloader.queue_free()
	return out


func _check_install() -> void:
	var made := _dir.path_join("made")
	DirAccess.make_dir_recursive_absolute(made)
	_release("me/delta", "latest", "v1.0.0", {"delta.pck": _pack(made, "delta", "1.0.0")})
	var result := await _download(func(d: ModDownloader) -> Dictionary: return await d.install("me/delta"))
	_check("installed by author and repository", [result.errors, FileAccess.file_exists(_mods.path_join("delta.pck")),
		Mods.find("delta") != null, ModLibrary.source_of(Mods.find("delta"))], [[], true, true, "me/delta@v1.0.0"])
	_check("... asked of the mock only", _asked.has("/repos/me/delta/releases/latest"), true)

	result = await _download(func(d: ModDownloader) -> Dictionary: return await d.install("me/nothing"))
	_check("a repository that is not there is said", [result.installed, result.errors.size()], [[], 1])
	_release("me/empty", "latest", "v1", {})
	result = await _download(func(d: ModDownloader) -> Dictionary: return await d.install("me/empty"))
	_check("... a release without packs", result.errors, [tr("MODS_ERROR_NO_PACK") % "me/empty"])
	_release("me/new", "latest", "v1", {"epsilon.pck": _pack(made, "epsilon", "1.0.0", {"api": "9.0"})})
	result = await _download(func(d: ModDownloader) -> Dictionary: return await d.install("me/new"))
	_check("... a mod for another game installs nothing", [result.errors.size(), FileAccess.file_exists(_mods.path_join("epsilon.pck")),
		FileAccess.file_exists(_mods.path_join("epsilon.pck.part"))], [1, false, false])
	_release("me/core", "latest", "v2", {"core.pck": _pack(made, "core", "9.0.0")})
	result = await _download(func(d: ModDownloader) -> Dictionary: return await d.install("me/core"))
	_check("... nothing stands for the game's own", [result.errors, FileAccess.file_exists(_mods.path_join("core.pck"))],
		[[tr("MODS_ERROR_BUILTIN") % "core"], false])


func _check_updates() -> void:
	var made := _dir.path_join("made")
	var delta := Mods.find("delta")
	var newer := await _download(func(d: ModDownloader) -> Dictionary: return await d.newer(delta))
	_check("no newer release, no update", newer, {"version": "", "error": ""})
	_release("me/delta", "latest", "v1.1.0", {"delta.pck": _pack(made, "delta", "1.1.0")})
	newer = await _download(func(d: ModDownloader) -> Dictionary: return await d.newer(delta))
	_check("a newer release is found", newer.version, "1.1.0")
	var result := await _download(func(d: ModDownloader) -> Dictionary: return await d.install("me/delta"))
	_check("... and installed over the old", [result.errors, Mods.find("delta").version,
		PckReader.open(_mods.path_join("delta.pck")).mod_info("delta").version], [[], "1.1.0", "1.1.0"])

	# A mod that is running keeps its pack until the next start.
	Mods.loaded.append(Mods.find("delta"))
	_release("me/delta", "latest", "v1.2.0", {"delta.pck": _pack(made, "delta", "1.2.0")})
	result = await _download(func(d: ModDownloader) -> Dictionary: return await d.install("me/delta"))
	_check("the update of a running mod waits beside it", [result.installed.size(),
		PckReader.open(_mods.path_join("delta.pck")).mod_info("delta").version,
		FileAccess.file_exists(_mods.path_join("delta.pck.new"))], [1, "1.1.0", true])
	Mods.loaded.erase(Mods.find("delta"))
	var found := ModSet.find(Net.args, "client")
	_check("... and takes its place at the next start", [found.discovered.filter(func(m: ModInfo) -> bool:
		return m.id == "delta")[0].version, FileAccess.file_exists(_mods.path_join("delta.pck.new"))], ["1.2.0", false])


func _order() -> Array:
	return Mods.discovered.map(func(m: ModInfo) -> String: return ("+" if m.enabled else "-") + m.id)


func _check_profiles() -> void:
	Mods.find("beta").enabled = false
	ModLibrary.save_profile("Тихий")
	var saved := _order()
	Mods.find("beta").enabled = true
	Mods.find("alpha").enabled = false
	var last: ModInfo = Mods.discovered.pop_back()
	Mods.discovered.insert(1, last)
	ModLibrary.save_profile("Другой")
	_check("profiles are kept by name", ModLibrary.profiles().keys(), ["Тихий", "Другой"])
	_check("applying one restores what is on and the order", [ModLibrary.apply_profile("Тихий"), _order()], [[], saved])
	var cfg := ConfigFile.new()
	cfg.load(Mods.config_path())
	_check("... and saves it for the next start", cfg.get_value("mods", "disabled"), ["beta"])

	var text := ModLibrary.export_profile("Тихий")
	_check("exported as text", [text.begins_with(ModLibrary.PROFILE_HEADER + "\nname: Тихий\n+ core "),
		"- beta 1.0.0" in text, "+ delta 1.1.0 me/delta@v1.2.0" in text], [true, true, true])
	ModLibrary.delete_profile("Тихий")
	var back := ModLibrary.import_profile(text.replace("name: Тихий", "name: Чужой") + "\n+ omega 1.0 me/omega@v1\n+ ../x 1")
	_check("imported, with what is missing named", back, {"name": "Чужой", "missing": [["omega", "me/omega@v1"]]})
	_check("... applied as far as it goes", [ModLibrary.apply_profile("Чужой"), _order()], [["omega"], saved])
	_check("text that is no profile is refused", [ModLibrary.import_profile("hello"), ModLibrary.import_profile("")], [{}, {}])


func _check_page() -> void:
	var menu := ModsMenu.new()
	add_child(menu)
	await get_tree().process_frame
	var named := func(node: String) -> Node: return menu.body.find_child(node, true, false)
	_check("the page offers to install, check and keep profiles",
		["Repo", "Install", "Check", "Profiles"].all(func(n: String) -> bool: return named.call(n) != null), true)
	_check("a mod's tags are shown by name", [(named.call("Tags_alpha") as Label).text, named.call("Tags_beta") == null],
		["крюк · заморозка · my-own", true])
	var search: LineEdit = named.call("Search")
	var found := func(query: String) -> Array:
		search.text = query
		search.text_changed.emit(query)
		return ["alpha", "beta"].filter(func(id: String) -> bool:
			return (named.call("More_" + id) as Control).is_visible_in_tree())
	_check("search by name, author and tag", ["Alph", "алена", "my-own", "beta"].map(found),
		[["alpha"], ["alpha"], ["alpha"], ["beta"]])
	_check("... by a tag's words in both languages, an ending more", ["крюк", "Hook", "заморозку", "лёд"].map(found),
		[["alpha"], ["alpha"], ["alpha"], ["alpha"]])
	_check("... by every word of it at once", ["alpha крюк", "beta крюк"].map(found), [["alpha"], []])
	_check("... and it says when there is none", [(named.call("NoneFound") as Control).visible, found.call(""),
		(named.call("NoneFound") as Control).visible], [true, ["alpha", "beta"], false])
	found.call("alpha")
	menu.refresh_later()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("what was searched stays when the page is built again", [(named.call("Search") as LineEdit).text,
		(named.call("More_beta") as Control).is_visible_in_tree()], ["alpha", false])
	(named.call("Search") as LineEdit).text_changed.emit("")
	var seen: Array = []
	Hooks.on("mods.details", func(data: Dictionary) -> void: seen.append(data.info.id))
	named.call("More_alpha").pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var details: Node = named.call("Details_alpha")
	_check("details open with a picture", [details != null, details != null and details.find_child("Picture", true, false) != null],
		[true, true])
	_check("... and a mod may add to them", seen.has("alpha"), true)
	named.call("Profiles").pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var reached := PadNav.focusables(menu).map(func(c: Control) -> String: return String(c.name))
	_check("a gamepad reaches the profiles", ["ProfileList", "Apply", "Save", "Import"].all(func(n: String) -> bool:
		return n in reached), true)

	_release("me/zeta", "latest", "v1.0.0", {"zeta.pck": _pack(_dir.path_join("made"), "zeta", "1.0.0")})
	var field: LineEdit = named.call("Repo")
	field.text = "me/zeta"
	field.text_changed.emit("me/zeta")
	named.call("Install").pressed.emit()
	for i in 100:
		await get_tree().create_timer(0.1).timeout
		if Mods.find("zeta") and not menu.catalogue.busy:
			break
	await get_tree().process_frame
	await get_tree().process_frame
	var message: Label = named.call("Message")
	_check("installed from the page, and said", [Mods.find("zeta") != null, message != null and "Zeta" in message.text,
		named.call("Details_zeta") != null], [true, true, true])
	menu.free()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
