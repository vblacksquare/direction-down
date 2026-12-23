class_name Looks
extends Node
## The looks worn by bodies (World.set_look, LookDef). The server keeps them and sends a reliable word of each body
## whose looks changed, and everything to one who joins; a client draws them (LookView). A look goes with its body: an
## enemy's is tied to the generation of its slot. A child of the World, the same on both sides.

## Peer id -> [0, PackedStringArray of LookDef ids].
var players: Dictionary = {}
## Enemy slot -> [generation, PackedStringArray of LookDef ids].
var enemies: Dictionary = {}

var _world: World
## Server: [enemy (bool), id] of the bodies to tell of at the end of the frame.
var _changed: Dictionary = {}


static func attach(world: World) -> Looks:
	var out := Looks.new()
	out.name = "Looks"
	out._world = world
	out.set_process(false)
	world.add_child(out)
	return out


## Server: puts a look on a body, or takes it off. False when there is no such body or look.
func set_look(ref: Dictionary, look_id: String, on: bool = true) -> bool:
	if not _world.is_server:
		return false
	if not Content.looks.has(look_id):
		push_warning("[looks] no look \"%s\"" % look_id)
		return false
	var enemy: bool = ref.get("kind", "") == "enemy"
	var id: int = ref.get("id", -1)
	var gen := 0
	if enemy:
		if id < 0 or id >= _world.enemies.size or not _world.enemies.alive[id]:
			return false
		gen = _world.enemies.gen[id]
	elif ref.get("kind", "") != "player" or not _world.players.has(id):
		return false
	var table := enemies if enemy else players
	var entry: Array = table.get(id, [gen, PackedStringArray()])
	if entry[0] != gen:
		entry = [gen, PackedStringArray()]
	var ids: PackedStringArray = entry[1]
	if on == ids.has(look_id):
		return true
	if on:
		ids.append(look_id)
	else:
		ids.remove_at(ids.find(look_id))
	table[id] = [gen, ids]
	_changed[[enemy, id]] = true
	set_process(true)
	return true


## The ids of the looks a body wears.
func of(ref: Dictionary) -> PackedStringArray:
	var enemy: bool = ref.get("kind", "") == "enemy"
	var entry: Variant = (enemies if enemy else players).get(ref.get("id", -1))
	if entry == null or (enemy and _world.is_server and not _lives(ref.id, entry[0])):
		return PackedStringArray()
	return (entry[1] as PackedStringArray).duplicate()


func clear() -> void:
	players.clear()
	enemies.clear()
	_changed.clear()


## Server: everything worn, for a peer that joins or has built a level.
func send_to(peer: int) -> void:
	var out: Array = []
	for enemy: bool in [false, true]:
		var table := enemies if enemy else players
		for id: int in table.keys():
			var entry := _entry_of(enemy, id)
			if not entry.is_empty():
				out.append([enemy, id, entry[0], entry[1]])
	if not out.is_empty():
		_s_looks.rpc_id(peer, out)


## A frame's changes go out together.
func _process(_delta: float) -> void:
	set_process(false)
	var out: Array = []
	for key: Array in _changed:
		var entry := _entry_of(key[0], key[1])
		if not entry.is_empty():
			out.append([key[0], key[1], entry[0], entry[1]])
	_changed.clear()
	if out.is_empty():
		return
	for peer: int in _world.ready_peers:
		if _world._reachable(peer):
			_s_looks.rpc_id(peer, out)


## Server: [generation, ids] of a body that is still there, [] otherwise (and it is forgotten).
func _entry_of(enemy: bool, id: int) -> Array:
	var table := enemies if enemy else players
	var entry: Variant = table.get(id)
	if entry != null and (_lives(id, entry[0]) if enemy else _world.players.has(id)):
		return entry
	table.erase(id)
	return []


func _lives(slot: int, gen: int) -> bool:
	return slot < _world.enemies.size and _world.enemies.alive[slot] and _world.enemies.gen[slot] == gen


@rpc("authority", "reliable")
func _s_looks(changes: Array) -> void:
	for change: Array in changes:
		var table := enemies if change[0] else players
		var id: int = change[1]
		if (change[3] as PackedStringArray).is_empty():
			table.erase(id)
		else:
			table[id] = [change[2], change[3]]
		if not change[0] and _world.players.has(id):
			LookView.dress_player(_world.players[id])
