class_name ModDownloader
extends Node
## Downloads <id>.pck from GitHub Releases into the mods folder.
## --mods-api=URL replaces the GitHub API address (tests, mirrors).

signal progress(text: String)

const GITHUB_API := "https://api.github.com"
const HEADERS := ["User-Agent: DirectionDown", "Accept: application/vnd.github+json"]


## entries: {"id", "repo": "owner/repo@tag", "version"}. Returns error lines, empty on success.
## Nothing is installed unless every mod downloaded and passed the check.
func download(entries: Array) -> PackedStringArray:
	var errors := PackedStringArray()
	var dir := Mods.external_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var ready_ids: Array = []
	for entry: Dictionary in entries:
		var id: String = entry.id
		progress.emit(tr("JOIN_MODS_PROGRESS") % id)
		var error: String = await _fetch(entry, dir.path_join(id + ".pck.part"))
		if error == "":
			ready_ids.append(id)
		else:
			errors.append(error)
	for id: String in ready_ids:
		var part := dir.path_join(id + ".pck.part")
		if errors.is_empty():
			var err := DirAccess.rename_absolute(part, dir.path_join(id + ".pck"))
			if err != OK:
				errors.append(tr("MODS_ERROR_HTTP") % [id, error_string(err)])
		else:
			DirAccess.remove_absolute(part)
	return errors


func _fetch(entry: Dictionary, target: String) -> String:
	var id: String = entry.id
	var repo: String = entry.repo.get_slice("@", 0)
	var tag: String = entry.repo.get_slice("@", 1)
	var url := "%s/repos/%s/releases/tags/%s" % [Net.arg("mods-api", GITHUB_API), repo, tag.uri_encode()]
	var release := await _request(url, "")
	if release.error != "":
		return tr("MODS_ERROR_HTTP") % [entry.repo, release.error]
	var asset_url := ""
	var data: Variant = JSON.parse_string(release.body.get_string_from_utf8())
	if typeof(data) == TYPE_DICTIONARY:
		for asset: Variant in data.get("assets", []):
			if typeof(asset) == TYPE_DICTIONARY and asset.get("name") == id + ".pck":
				asset_url = str(asset.get("browser_download_url", ""))
	if asset_url == "":
		return tr("MODS_ERROR_NO_ASSET") % [id, entry.repo, id + ".pck"]
	var file := await _request(asset_url, target)
	var error := ""
	if file.error != "":
		error = tr("MODS_ERROR_HTTP") % [entry.repo, file.error]
	else:
		var reader := PckReader.open(target)
		var info := reader.mod_info(id) if reader else null
		if info == null or info.version != entry.version or info.side != "both":
			error = tr("MODS_ERROR_BAD_PACK") % [id, entry.version]
		elif not ModRequirements.api_problem(info).is_empty():
			var reason := ModRequirements.api_problem(info)
			error = "%s: %s" % [id, tr(reason[0]) % reason.slice(1)]
	if error != "":
		DirAccess.remove_absolute(target)
	return error


## Returns {"body": PackedByteArray, "error": String}; with `file` the body is saved there instead.
func _request(url: String, file: String) -> Dictionary:
	var http := HTTPRequest.new()
	http.download_file = file
	http.timeout = 30.0 if file == "" else 300.0
	add_child(http)
	var err := http.request(url, HEADERS)
	if err != OK:
		http.queue_free()
		return {"body": PackedByteArray(), "error": error_string(err)}
	var response: Array = await http.request_completed
	http.queue_free()
	var error := ""
	if response[0] != HTTPRequest.RESULT_SUCCESS:
		error = "request %d" % response[0]
	elif response[1] != 200:
		error = "HTTP %d" % response[1]
	return {"body": response[3], "error": error}
