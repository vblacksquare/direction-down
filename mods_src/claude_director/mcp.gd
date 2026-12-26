extends RefCounted
## The Model Context Protocol as a server speaks it, over http.gd: JSON-RPC messages in, one JSON answer each. No
## sessions and no streams: every request stands for itself, so a restart of the match disturbs nobody.
## What the tools are is said in tools.json, which the stdio connector (connector/) reads too.

const Http := preload("http.gd")

## The first is what a client is offered that asks for one we do not know.
const VERSIONS: Array[String] = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
const PARSE_ERROR := -32700
const INVALID_REQUEST := -32600
const NO_METHOD := -32601
const INVALID_PARAMS := -32602

## func(name: String, arguments: Dictionary, reply: Callable) -> void. It calls reply(result: Dictionary) at once or later;
## a result with "error" is a tool that failed.
var call_tool := Callable()
var version := ""

var _http: Http
var _about: Dictionary = {}


func _init(http: Http, about: Dictionary) -> void:
	_http = http
	_about = about
	_http.handler = _take


func _take(body: String, c: Http.Connection) -> Variant:
	var json := JSON.new()
	if json.parse(body) != OK:
		return [400, _error(null, PARSE_ERROR, "not JSON")]
	var message: Variant = whole(json.data)
	if not message is Dictionary or not message.get("method") is String:
		# An answer to something we never asked, or a batch, which the protocol has given up.
		var is_answer: bool = message is Dictionary and (message.has("result") or message.has("error"))
		return [202, ""] if is_answer else [400, _error(null, INVALID_REQUEST, "one JSON-RPC request at a time")]
	if not message.has("id"):
		return [202, ""]
	var id: Variant = message.id
	var params: Dictionary = message.params if message.get("params") is Dictionary else {}
	if message.method == "tools/call":
		return _call(id, params, c)
	var result := _plain(message.method, params)
	return [200, _error(id, NO_METHOD, "nothing for %s" % message.method) if result.has("missing") else _result(id, result)]


## The result of a request that needs no match, {"missing"} for one we do not know.
func _plain(method: String, params: Dictionary) -> Dictionary:
	var prompt: Dictionary = _about.prompt
	match method:
		"initialize":
			var wanted := str(params.get("protocolVersion", ""))
			return {
				"protocolVersion": wanted if wanted in VERSIONS else VERSIONS[0],
				"capabilities": {"tools": {}, "prompts": {}},
				"serverInfo": {"name": "direction-down-director", "title": "Direction Down: director", "version": version},
				"instructions": _about.instructions,
			}
		"ping":
			return {}
		"tools/list":
			return {"tools": _about.tools}
		"prompts/list":
			return {"prompts": [{"name": prompt.name, "title": prompt.title, "description": prompt.description}]}
		"prompts/get":
			if str(params.get("name", "")) == prompt.name:
				return {"description": prompt.description,
					"messages": [{"role": "user", "content": {"type": "text", "text": prompt.text}}]}
	return {"missing": true}


func _call(id: Variant, params: Dictionary, c: Http.Connection) -> Variant:
	var name := str(params.get("name", ""))
	if not (_about.tools as Array).any(func(t: Dictionary) -> bool: return t.name == name):
		return [200, _error(id, INVALID_PARAMS, "no tool %s" % name)]
	var given: Dictionary = params.arguments if params.get("arguments") is Dictionary else {}
	call_tool.call(name, given, func(result: Dictionary) -> void:
		if _http.is_open(c):
			_http.answer(c, 200, _result(id, {"content": [{"type": "text", "text": JSON.stringify(result)}],
				"isError": result.has("error")})))
	return null


static func _result(id: Variant, result: Dictionary) -> String:
	return JSON.stringify({"jsonrpc": "2.0", "id": id, "result": result})


static func _error(id: Variant, code: int, text: String) -> String:
	return JSON.stringify({"jsonrpc": "2.0", "id": id, "error": {"code": code, "message": text}})


## Godot reads every number as a float; an id has to go back as it came.
static func whole(v: Variant) -> Variant:
	if v is float and is_finite(v) and v == floorf(v) and absf(v) < 9.0e15:
		return int(v)
	if v is Dictionary:
		var d := {}
		for key: Variant in v:
			d[key] = whole(v[key])
		return d
	if v is Array:
		return v.map(whole)
	return v
