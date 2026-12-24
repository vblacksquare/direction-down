class_name SelfUpdate
## A newer client is installed beside the data, in client/<version>/, and the one the player has starts it instead of
## going on: nothing of a running program is overwritten, on any system, and a new client that does not reach its
## first screen is given up after a few tries.

const CURRENT := "current.json"
const MOST_TRIES := 2


static func own_version() -> String:
	return str(Net.arg("client-version", str(ProjectSettings.get_setting("application/config/version", "1.0.0"))))


static func installed_folder(version: String) -> String:
	return ClientConfig.client_dir().path_join(version)


## The record of the newer client to start instead of this one, {} to go on.
static func pending(restart: bool = false) -> Dictionary:
	if Net.has_arg("no-redirect") or (Net.has_arg("from-client") and not restart):
		return {}
	var current := JsonFile.read(ClientConfig.client_dir().path_join(CURRENT))
	var version := str(current.get("version", ""))
	if not ReleaseIndex.is_version(version) or not VersionOrder.newer(version, own_version()):
		return {}
	var record := Library.read(installed_folder(version))
	if record.is_empty() or Library.missing_file(record) != "" or int(current.get("tries", 0)) >= MOST_TRIES:
		return {}
	return record


## Starts the pending client. True if this one should quit.
static func redirect(restart: bool = false) -> bool:
	var record := pending(restart)
	if record.is_empty():
		return false
	var path := ClientConfig.client_dir().path_join(CURRENT)
	var current := JsonFile.read(path)
	current["tries"] = int(current.get("tries", 0)) + 1
	JsonFile.write(path, current)
	var args := PackedStringArray()
	args.append_array(Net.arg("client-engine-args", "").split(" ", false))
	args.append_array(["--", "--from-client=" + own_version(), "--data-dir=" + ClientConfig.data_dir])
	for key: String in Net.args:
		if key not in ["data-dir", "client-version", "from-client"]:
			args.append("--%s=%s" % [key, Net.args[key]])
	# The new one takes the folder of data over.
	ClientLock.release()
	if OS.create_process(Library.executable(record), args) > 0:
		return true
	ClientLock.take()
	return false


## This client came up: it may be started again.
static func mark_healthy() -> void:
	var path := ClientConfig.client_dir().path_join(CURRENT)
	var current := JsonFile.read(path)
	if current.get("version") == own_version() and int(current.get("tries", 0)) != 0:
		current["tries"] = 0
		JsonFile.write(path, current)


## Whether the index names a newer client than this one and the one installed.
static func offered(entry: Dictionary) -> bool:
	var version := str(entry.get("version", ""))
	if version == "" or not VersionOrder.newer(version, own_version()):
		return false
	var current := JsonFile.read(ClientConfig.client_dir().path_join(CURRENT))
	return current.get("version") != version or Library.read(installed_folder(version)).is_empty()


static func job(entry: Dictionary, manifest: Dictionary) -> InstallJob:
	var out := InstallJob.new()
	out.manifest = manifest
	out.manifest_url = entry.manifest
	out.platform = ClientConfig.platform
	out.staging = ClientConfig.downloads_dir().path_join("client-" + str(entry.version))
	out.target = installed_folder(entry.version)
	var current := JsonFile.read(ClientConfig.client_dir().path_join(CURRENT))
	var record := Library.read(installed_folder(str(current.get("version", "none"))))
	if not record.is_empty():
		out.sources = [{"dir": record.dir, "record": record}]
	return out


static func use(version: String) -> void:
	JsonFile.write(ClientConfig.client_dir().path_join(CURRENT), {"version": version, "tries": 0})
	# Older downloads of the client are of no more use; the running one stays.
	var dir := DirAccess.open(ClientConfig.client_dir())
	if dir:
		for name in dir.get_directories():
			if name != version and name != own_version():
				Files.remove(ClientConfig.client_dir().path_join(name))
