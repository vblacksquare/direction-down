class_name LocalServerRecord
extends RefCounted
## What a game remembers on disk about the local server it started, so that the same game, restarted after
## a crash, finds the server still running and is its host again.
##
## One file per server port, readable by its owner only: the secret never goes on a command line. While the
## game that owns a record is running it holds a listening socket on `lock_port`, which the system frees
## when the process dies; a record whose lock is free and whose server still listens is an orphan.

const DIR := "user://local_server"

## Where the records are. Tests use a folder of their own.
static var dir := DIR


## `record`: {"port", "server_pid", "secret", "lock_port"}.
static func save(record: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var path := _path(record.port)
	# Close it to others before the secret goes in.
	FileAccess.open(path, FileAccess.WRITE)
	FileAccess.set_unix_permissions(path, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)
	var cfg := ConfigFile.new()
	for key: String in record:
		cfg.set_value("server", key, record[key])
	cfg.save(path)


static func remove(port: int) -> void:
	if FileAccess.file_exists(_path(port)):
		DirAccess.remove_absolute(_path(port))


## The orphan on `port`, or {}. A record whose server is gone is deleted on the way.
static func orphan(port: int) -> Dictionary:
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(_path(port)) or cfg.load(_path(port)) != OK:
		return {}
	var record := {"port": port, "server_pid": int(cfg.get_value("server", "server_pid", -1)),
		"secret": String(cfg.get_value("server", "secret", "")),
		"lock_port": int(cfg.get_value("server", "lock_port", 0))}
	# Its game still runs: not ours to take.
	if record.lock_port > 0 and TCPServer.new().listen(record.lock_port, "127.0.0.1") != OK:
		return {}
	# Nothing listens there any more: the server has exited.
	if _port_free(port):
		remove(port)
		return {}
	return record


## The port of some orphaned server still running, or -1.
static func find_orphan() -> int:
	if not DirAccess.dir_exists_absolute(dir):
		return -1
	for file in DirAccess.get_files_at(dir):
		var port := int(file.get_basename())
		if file.get_extension() == "cfg" and not orphan(port).is_empty():
			return port
	return -1


static func _port_free(port: int) -> bool:
	# A taken port is the answer looked for, not an error to log.
	Engine.print_error_messages = false
	var free := ENetMultiplayerPeer.new().create_server(port, 1) == OK
	Engine.print_error_messages = true
	return free


static func _path(port: int) -> String:
	return "%s/%d.cfg" % [dir, port]
