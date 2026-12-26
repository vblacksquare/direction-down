extends RefCounted
## A small HTTP server for this computer only: enough for MCP over HTTP (mcp.gd), nothing more. It is asked for its
## work once a frame (poll) and never waits. An answer may come later: `handler` then returns null and calls answer()
## when it has one.
##
## It listens on 127.0.0.1 and refuses whatever a web page could send: a foreign Host or Origin, or a body that is not
## called JSON.

const HOST := "127.0.0.1"
const LOCAL: Array[String] = ["127.0.0.1", "localhost"]
const MAX_CONNECTIONS := 16
const MAX_HEAD := 16 * 1024
const MAX_BODY := 256 * 1024
## Seconds after which a connection nobody uses is closed.
const IDLE := 120.0
const REASONS := {200: "OK", 202: "Accepted", 400: "Bad Request", 403: "Forbidden", 404: "Not Found",
	405: "Method Not Allowed", 411: "Length Required", 413: "Content Too Large", 415: "Unsupported Media Type"}


class Connection:
	extends RefCounted
	var peer: StreamPeerTCP
	var got := PackedByteArray()
	var used := 0
	## An answer is owed: nothing more is read until it is given.
	var waiting := false
	var closing := false
	var out := PackedByteArray()


## func(body: String, connection: Connection) -> Variant: [status, text], or null for later.
var handler := Callable()
var path := "/mcp"

var _server := TCPServer.new()
var _connections: Array[Connection] = []


func listen(port: int) -> Error:
	stop()
	return _server.listen(port, HOST)


func listening() -> bool:
	return _server.is_listening()


func stop() -> void:
	for c in _connections:
		c.peer.disconnect_from_host()
	_connections.clear()
	_server.stop()


## Whether somebody still waits at the other end.
func is_open(c: Connection) -> bool:
	return c in _connections


func poll() -> void:
	while _server.is_connection_available():
		var peer := _server.take_connection()
		if _connections.size() >= MAX_CONNECTIONS:
			peer.disconnect_from_host()
			continue
		var c := Connection.new()
		c.peer = peer
		c.used = Time.get_ticks_msec()
		peer.set_no_delay(true)
		_connections.append(c)
	for c: Connection in _connections.duplicate():
		if not _serve(c):
			c.peer.disconnect_from_host()
			_connections.erase(c)


## Gives the answer a connection waits for.
func answer(c: Connection, status: int, text: String = "") -> void:
	var body := text.to_utf8_buffer()
	var head := "HTTP/1.1 %d %s\r\n" % [status, REASONS.get(status, "")]
	if not body.is_empty():
		head += "Content-Type: application/json\r\n"
	if status == 405:
		head += "Allow: POST\r\n"
	head += "Content-Length: %d\r\nConnection: %s\r\n\r\n" % [body.size(), "close" if c.closing else "keep-alive"]
	c.out.append_array(head.to_utf8_buffer())
	c.out.append_array(body)
	c.waiting = false
	c.used = Time.get_ticks_msec()


## False: the connection is over.
func _serve(c: Connection) -> bool:
	c.peer.poll()
	if c.peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return false
	var there := c.peer.get_available_bytes()
	if there > 0 and c.got.size() <= MAX_HEAD + MAX_BODY:
		var read := c.peer.get_partial_data(there)
		if read[0] != OK:
			return false
		c.got.append_array(read[1])
		c.used = Time.get_ticks_msec()
	if not c.waiting and not c.closing and not c.got.is_empty():
		_read(c)
	if not c.out.is_empty():
		var sent := c.peer.put_partial_data(c.out)
		if sent[0] != OK:
			return false
		c.out = c.out.slice(sent[1])
	if c.closing and c.out.is_empty() and not c.waiting:
		return false
	return c.waiting or Time.get_ticks_msec() - c.used < IDLE * 1000.0


## Takes one whole request off what has come, if there is one.
func _read(c: Connection) -> void:
	var end := _head_end(c.got)
	if end < 0:
		if c.got.size() > MAX_HEAD:
			_refuse(c, 413)
		return
	var lines := c.got.slice(0, end).get_string_from_utf8().split("\r\n")
	var first := lines[0].split(" ")
	var headers := {}
	for k in range(1, lines.size()):
		var colon := lines[k].find(":")
		if colon > 0:
			headers[lines[k].left(colon).strip_edges().to_lower()] = lines[k].substr(colon + 1).strip_edges()
	var fault := _fault(first, headers)
	if fault != 0:
		_refuse(c, fault)
		return
	var length := int(headers["content-length"])
	var from := end + 4
	if c.got.size() < from + length:
		return
	var body := c.got.slice(from, from + length).get_string_from_utf8()
	c.got = c.got.slice(from + length)
	if str(headers.get("connection", "")).to_lower() == "close":
		c.closing = true
	c.waiting = true
	var said: Variant = handler.call(body, c)
	if said != null:
		answer(c, said[0], said[1])


## The status to refuse a request with, 0 if it will do.
func _fault(first: PackedStringArray, headers: Dictionary) -> int:
	if first.size() < 3:
		return 400
	if not _is_local(str(headers.get("host", ""))) \
			or (headers.has("origin") and not _is_local(str(headers.origin).get_slice("://", 1))):
		return 403
	if first[1].get_slice("?", 0) != path:
		return 404
	if first[0] != "POST":
		return 405
	if not str(headers.get("content-type", "")).to_lower().begins_with("application/json"):
		return 415
	var length := str(headers.get("content-length", ""))
	if not length.is_valid_int():
		return 411
	return 0 if int(length) >= 0 and int(length) <= MAX_BODY else 413


## What is left of the request is not read, so the connection cannot go on.
func _refuse(c: Connection, status: int) -> void:
	c.closing = true
	c.got.clear()
	answer(c, status)


static func _is_local(host: String) -> bool:
	return host.get_slice("/", 0).get_slice(":", 0) in LOCAL


static func _head_end(bytes: PackedByteArray) -> int:
	var at := bytes.find(13)
	while at >= 0 and at + 3 < bytes.size():
		if bytes[at + 1] == 10 and bytes[at + 2] == 13 and bytes[at + 3] == 10:
			return at
		at = bytes.find(13, at + 1)
	return -1
