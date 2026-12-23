class_name Currencies
extends Node
## Who has how much of the mods' currencies (CurrencyDef), the node World/Currencies. The server decides and tells
## everybody; a player keeps theirs when they come back to the run. Gold is not one of these: it stays Player.gold.
##
## Hooks: server "currency.gain" {world, player, id, amount, reason, cancel}; client "currency.changed"
## {world, player, id, amount, before}.

var world: World
## Server: player name -> {id: float}. Client: peer id -> {id: float}.
var _purses: Dictionary = {}


func _init(p_world: World) -> void:
	name = "Currencies"
	world = p_world


## What `p` has of `id`.
func of(p: Player, id: String) -> float:
	var def: CurrencyDef = Content.currencies.get(id)
	if def == null or p == null:
		return 0.0
	return float(_purses.get(_key(p), {}).get(id, def.start))


## Server: pays `p`; returns what was paid. `reason`: a word of the caller's for the hook. `from`: where it was paid,
## shown flying to the player from there; left out: the container or camp that is paying now, if one is.
func add(p: Player, id: String, amount: float, reason: String = "", from: Vector3 = Vector3.INF) -> float:
	if not world.is_server or p == null or not Content.currencies.has(id) or amount <= 0.0 or not is_finite(amount):
		return 0.0
	var ctx := {"world": world, "player": {"kind": "player", "id": p.peer_id}, "id": id, "amount": amount,
		"reason": reason, "cancel": false}
	Hooks.emit("currency.gain", ctx)
	if ctx.cancel or float(ctx.amount) <= 0.0 or not is_finite(float(ctx.amount)):
		return 0.0
	_store(p, id, of(p, id) + float(ctx.amount))
	var at := from if from.is_finite() else world.gain_from
	if at.is_finite():
		world.announce_gain(id, at, float(ctx.amount), [p.peer_id])
	return float(ctx.amount)


## Server: takes `amount` from `p`; false, and nothing taken, if they have less.
func spend(p: Player, id: String, amount: float) -> bool:
	if not world.is_server or p == null or not Content.currencies.has(id) or amount < 0.0 or of(p, id) < amount:
		return false
	_store(p, id, of(p, id) - amount)
	return true


## id -> whole number of everything `p` has any of, for the end screen.
func all_of(p: Player) -> Dictionary:
	var out := {}
	for id: String in Content.currencies:
		if of(p, id) >= 1.0:
			out[id] = int(of(p, id))
	return out


## Server: a new run (`run`), or a new level, which takes what is not kept.
func clear(run: bool) -> void:
	for key: Variant in _purses:
		for id: String in (_purses[key] as Dictionary).keys():
			var def: CurrencyDef = Content.currencies.get(id)
			if run or def == null or not def.keep:
				_purses[key].erase(id)
	for p: Player in world.players.values():
		send_player(p)


## Server: the purses of these players, by name, for a saved run (RunKeeper).
func state(names: Array) -> Dictionary:
	var out := {}
	for pname: String in names:
		if _purses.has(pname) and not (_purses[pname] as Dictionary).is_empty():
			out[pname] = (_purses[pname] as Dictionary).duplicate()
	return out


## Server: what a saved run had; each player learns theirs on entering (send_to).
func restore(saved: Dictionary) -> void:
	_purses = saved.duplicate(true)


## Server: everybody learns what `p` has.
func send_player(p: Player) -> void:
	if Content.currencies.is_empty():
		return
	for peer: int in world.ready_peers:
		if world._reachable(peer):
			_s_purse.rpc_id(peer, p.peer_id, _purses.get(p.player_name, {}))


## Server: a peer that has just built the level learns what all have.
func send_to(peer: int) -> void:
	if Content.currencies.is_empty():
		return
	for p: Player in world.players.values():
		_s_purse.rpc_id(peer, p.peer_id, _purses.get(p.player_name, {}))


func _key(p: Player) -> Variant:
	return p.player_name if world.is_server else p.peer_id


func _store(p: Player, id: String, amount: float) -> void:
	var key: Variant = _key(p)
	if not _purses.has(key):
		_purses[key] = {}
	_purses[key][id] = amount
	send_player(p)


@rpc("authority", "reliable")
func _s_purse(peer: int, purse: Dictionary) -> void:
	var before: Dictionary = _purses.get(peer, {})
	_purses[peer] = purse
	var p: Player = world.players.get(peer)
	if p == null:
		return
	for id: String in Content.currencies:
		var def: CurrencyDef = Content.currencies[id]
		var was := float(before.get(id, def.start))
		var now := float(purse.get(id, def.start))
		if was != now:
			Hooks.emit("currency.changed", {"world": world, "player": p, "id": id, "amount": now, "before": was})
