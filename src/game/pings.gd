class_name Pings
extends Node
## Pointing at things. A player marks what is under the crosshair for the whole group: a place, an enemy, a chest,
## an item... What can be marked is decided by definitions (PingDef), so mods' things can be marked too.
##
## It sits at /root/Main/World/Pings on the server and on clients and carries their RPCs. The server decides what
## was marked, limits how often, and takes a mark away when its time is over or the thing is gone. Clients only
## get these events; a mark on something that moves follows it in the client's own view of the world.
##
## A second press on a marked thing by its owner takes the mark back; by anybody else it says "mine" (or takes
## that back).

const ACTION := "ping"
## Marks one player keeps at once; the oldest goes.
const MAX_PER_PLAYER := 3
const MAX_ALL := 24
const REACH := 150.0
## A press this many degrees off a mark still points at it.
const ANSWER_ANGLE := 2.5
## Kinds of this order or higher are taken only when no other kind finds anything.
const FALLBACK_ORDER := 1000
## How often the server looks whether marked things are still there.
const CHECK_EVERY := 0.2
## The camera a press comes from is no further than this from the player (or, for one who watches, from a teammate).
const ORIGIN_SLACK := 15.0
## The colours players mark with, in the order they mark first (Access.PLAYERS has them for colour blindness).
const COLORS: Array[Color] = [Color8(126, 196, 255), Color8(240, 184, 96), Color8(150, 214, 160), Color8(232, 140, 160),
	Color8(182, 158, 240), Color8(226, 214, 170), Color8(104, 208, 200), Color8(240, 132, 104)]

## A mark was added, answered or taken away (client and server).
signal changed

var world: World
## id -> {"id", "owner" (peer, 0 for the game), "name", "color" (index, -1), "kind", "ref", "position", "data",
## "claims" (names of those who said "mine"), "until" (run time)}
var list: Dictionary = {}
var _next_id := 1
var _limit := RateLimit.new(5.0, 0.7, 0.25)
## Server: peers told of the marks there are.
var _known: Dictionary = {}
## Player name -> colour index, so it stays through a rejoin.
var _colors: Dictionary = {}
var _check := 0.0
var _level_id := 0
var _last_time := 0.0


func _init() -> void:
	name = "Pings"


func _ready() -> void:
	world = get_parent() as World
	process_mode = Node.PROCESS_MODE_ALWAYS


## The colour a mark is drawn with.
static func color_of(mark: Dictionary) -> Color:
	var def: PingDef = Content.ping_kinds.get(mark.kind)
	if def and def.color.a > 0.0:
		return def.color
	var i := int(mark.get("color", -1))
	return UiStyle.bone if i < 0 else Access.player_color(i)


## How far along the ray `center` lies, if the ray passes within `radius` of it (a little wider far away); else -1.
## For the `find` of a kind.
static func along(origin: Vector3, dir: Vector3, center: Vector3, radius: float) -> float:
	var t := (center - origin).dot(dir)
	if t <= 0.0:
		return -1.0
	var off := center.distance_to(origin + dir * t)
	return t if off <= maxf(radius, t * tan(deg_to_rad(1.5))) else -1.0


## Where the feet of an enemy are now, on the server or in a client's view of it; null once it is gone. `gen` tells
## the enemy from a later one in the same slot.
func enemy_spot(slot: int, gen: int) -> Variant:
	if world.is_server:
		var enemies := world.enemies
		if slot >= enemies.size or enemies.alive[slot] == 0 or enemies.gen[slot] != gen:
			return null
		return enemies.pos[slot]
	var view := world.enemy_view
	if view == null or not view.lives(slot, gen):
		return null
	return view.cur[slot][2]


## Whether this mode has a boss that has not been called yet.
func boss_waits() -> bool:
	if not GameModeDef.now().boss:
		return false
	if world.is_server:
		return world.boss_fight.stage == "idle"
	return world.boss_view != null and world.boss_view.state.stage == "idle"


## Where a mark is now: the thing's place, or where it was put.
func position_of(mark: Dictionary) -> Vector3:
	var at: Variant = _where(mark)
	return mark.position if at == null else at


## The words of a mark, in the player's language.
func label_of(mark: Dictionary) -> String:
	var def: PingDef = Content.ping_kinds.get(mark.kind)
	if def == null:
		return ""
	if def.label.is_valid():
		return str(def.label.call(world, mark))
	return String(TranslationServer.translate(def.name_key))


func _where(mark: Dictionary) -> Variant:
	var def: PingDef = Content.ping_kinds.get(mark.kind)
	if def == null:
		return null
	return def.where.call(world, mark) if def.where.is_valid() else mark.position


# === Server ==================================================================

## A player presses the key, looking from `origin` along `dir`. Returns the id of the mark added or answered,
## 0 for nothing.
func press(peer: int, origin: Vector3, dir: Vector3) -> int:
	var p: Player = world.players.get(peer)
	if p == null or world.run_over or not world.stages.loading.is_empty():
		return 0
	if not origin.is_finite() or not dir.is_finite() or dir.length_squared() < 0.25 \
			or dir.length_squared() > 4.0 or not _plausible(p, origin):
		return 0
	if not _limit.allow(peer):
		return 0
	dir = dir.normalized()
	var found := resolve(p, origin, dir)
	if not found.is_empty() and Content.ping_kinds[found.kind].order < FALLBACK_ORDER:
		for m: Dictionary in list.values():
			if m.kind == found.kind and m.ref == found.ref and _shown_to(m.owner, peer):
				return _answer(m, p)
	else:
		var pointed := _pointed(peer, origin, dir)
		if not pointed.is_empty():
			return _answer(pointed, p)
	if found.is_empty():
		return 0
	var ctx := {"world": world, "player": {"kind": "player", "id": peer}, "kind": found.kind, "ref": found.ref,
		"position": found.position, "data": found.get("data", {}), "cancel": false}
	Hooks.emit("ping.place", ctx)
	if ctx.cancel or not Content.ping_kinds.has(ctx.kind):
		return 0
	_trim(peer)
	return _add(peer, p.player_name, _color_for(p.player_name), ctx.kind, str(ctx.ref), ctx.position, ctx.data)


## A mark of the game's or a mod's own, not of a player. Returns its id, 0 if there is no such kind.
func mark(kind: String, position: Vector3, ref: String = "", data: Dictionary = {}, by: String = "",
		seconds: float = -1.0) -> int:
	if not world.is_server or not Content.ping_kinds.has(kind):
		return 0
	_trim(0)
	return _add(0, by, -1, kind, ref, position, data, seconds)


## Takes a mark away, on every client too.
func remove(id: int) -> void:
	if not list.erase(id) or not world.is_server:
		return
	for rp: int in _known:
		if world._reachable(rp):
			_s_remove.rpc_id(rp, id)
	changed.emit()


func clear() -> void:
	if list.is_empty():
		return
	list.clear()
	if world.is_server:
		for rp: int in _known:
			if world._reachable(rp):
				_s_clear.rpc_id(rp)
	changed.emit()


## What is under the ray: {"kind", "ref", "position", "distance", "data"}, {} for nothing (the sky).
func resolve(p: Player, origin: Vector3, dir: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * REACH, 1)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(query)
	var wall := REACH if hit.is_empty() else origin.distance_to(hit.position)
	var kinds: Array = Content.ping_kinds.values()
	kinds.sort_custom(func(a: PingDef, b: PingDef) -> bool: return a.order < b.order)
	var best: Dictionary = {}
	for def: PingDef in kinds:
		# A fallback only speaks if nothing before it did.
		if not def.find.is_valid() or (def.order >= FALLBACK_ORDER and not best.is_empty()):
			continue
		var found: Variant = def.find.call(world, p, origin, dir, REACH)
		if not found is Dictionary or (found as Dictionary).is_empty():
			continue
		# Behind a wall; a thing's own body may stop the ray before its middle.
		if float(found.distance) > wall + float(found.get("radius", 0.5)) + 0.5:
			continue
		if best.is_empty() or float(found.distance) < float(best.distance):
			best = found
			best["kind"] = found.get("kind", def.id)
	if not best.is_empty() and not Content.ping_kinds.has(best.kind):
		best["kind"] = "object"
	return best


## Whether `peer` sees a mark of `owner`: with teams and the rule "team_pings", only their own team's.
func _shown_to(owner: int, peer: int) -> bool:
	return owner == 0 or Dials.of("team_pings") < 0.5 or world.teams.sees(owner, peer)


## The mark the ray points at, seen through anything, or {}.
func _pointed(peer: int, origin: Vector3, dir: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_angle := deg_to_rad(ANSWER_ANGLE)
	for m: Dictionary in list.values():
		if not _shown_to(m.owner, peer):
			continue
		var to := position_of(m) - origin
		if to.length_squared() < 0.01:
			continue
		var angle := dir.angle_to(to)
		if angle < best_angle:
			best_angle = angle
			best = m
	return best


func _plausible(p: Player, origin: Vector3) -> bool:
	if p.position.distance_to(origin) <= ORIGIN_SLACK:
		return true
	if p.alive and not p.waiting:
		return false
	return world.players.values().any(func(q: Player) -> bool:
		return q.alive and q.position.distance_to(origin) <= ORIGIN_SLACK * 2.0)


func _answer(m: Dictionary, p: Player) -> int:
	var id: int = m.id
	if m.name == p.player_name and m.owner != 0:
		remove(id)
		return id
	var claims: Array = m.claims
	var added := p.player_name not in claims
	if added:
		claims.append(p.player_name)
	else:
		claims.erase(p.player_name)
	for rp: int in _known:
		if world._reachable(rp) and _shown_to(m.owner, rp):
			_s_claim.rpc_id(rp, id, claims, p.player_name, added)
	changed.emit()
	return id


## Room for one more of `owner`.
func _trim(owner: int) -> void:
	var own: Array = list.values().filter(func(m: Dictionary) -> bool: return m.owner == owner)
	while own.size() >= MAX_PER_PLAYER:
		remove(own.pop_front().id)
	while list.size() >= MAX_ALL:
		remove(list.keys()[0])


func _add(owner: int, by: String, color: int, kind: String, ref: String, position: Vector3, data: Dictionary,
		seconds: float = -1.0) -> int:
	var def: PingDef = Content.ping_kinds[kind]
	var m := {"id": _next_id, "owner": owner, "name": by, "color": color, "kind": kind, "ref": ref,
		"position": position, "data": data, "claims": [],
		"until": world.run_time + (seconds if seconds > 0.0 else def.seconds)}
	_next_id += 1
	list[m.id] = m
	for rp: int in _known:
		_send(rp, m, true)
	changed.emit()
	return m.id


func _send(peer: int, m: Dictionary, fresh: bool) -> void:
	if world._reachable(peer) and _shown_to(m.owner, peer):
		_s_add.rpc_id(peer, m.id, m.owner, m.name, m.color, m.kind, m.ref, m.position, m.data,
			float(m.until) - world.run_time, m.claims, fresh)


func _color_for(player_name: String) -> int:
	if not _colors.has(player_name):
		_colors[player_name] = _colors.size() % COLORS.size()
	return _colors[player_name]


func _server_step(delta: float) -> void:
	# Another level or another run: what was marked is not there.
	var level_id := world.level.get_instance_id() if world.level else 0
	if (_level_id != 0 and level_id != _level_id) or world.run_time < _last_time - 0.5 or world.run_over:
		clear()
	_level_id = level_id
	_last_time = world.run_time
	for peer: int in world.ready_peers:
		if not _known.has(peer):
			_known[peer] = true
			for m: Dictionary in list.values():
				_send(peer, m, false)
	for peer: int in _known.keys():
		if not world.ready_peers.has(peer):
			_known.erase(peer)
			_limit.forget(peer)
	_check -= delta
	if _check > 0.0:
		return
	_check = CHECK_EVERY
	for m: Dictionary in list.values():
		if world.run_time >= float(m.until) or _where(m) == null:
			remove(m.id)


func _physics_process(delta: float) -> void:
	if world and world.is_server:
		_server_step(delta)


@rpc("any_peer", "reliable")
func _c_press(origin: Vector3, dir: Vector3) -> void:
	if world and world.is_server:
		press(multiplayer.get_remote_sender_id(), origin, dir)


# === Client ==================================================================

## Marks what the player of this computer looks at.
func request() -> void:
	var p := world.local_player
	if p == null or world.run_over:
		return
	var aim: Dictionary
	if p.alive and not (world.spectator and world.spectator.active()):
		aim = world.ref_aim({"kind": "player", "id": p.peer_id})
	else:
		var camera := get_viewport().get_camera_3d()
		if camera == null:
			return
		aim = {"origin": camera.global_position, "dir": -camera.global_basis.z}
	_c_press.rpc_id(1, aim.origin, aim.dir)


## Whether the keys are the game's now: no menu, sheet or line being typed has them.
func _listening() -> bool:
	var p := world.local_player
	return p != null and not world.run_over and not world.loading_level and not p.sheet_open \
		and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or Gamepad.controls_hero())


func _process(_delta: float) -> void:
	if world == null or world.is_server or world.is_bot:
		return
	if InputMap.has_action(ACTION) and _listening() and Gamepad.just_pressed(ACTION):
		request()


@rpc("authority", "reliable")
func _s_add(id: int, owner: int, by: String, color: int, kind: String, ref: String, position: Vector3,
		data: Dictionary, seconds: float, claims: Array, fresh: bool) -> void:
	var def: PingDef = Content.ping_kinds.get(kind)
	if def == null:
		return
	var m := {"id": id, "owner": owner, "name": by, "color": color, "kind": kind, "ref": ref, "position": position,
		"data": data, "claims": claims, "until": world.run_time + seconds}
	if Hooks.has_handlers("ping.shown") and Hooks.emit("ping.shown", {"world": world, "mark": m, "cancel": false}).cancel:
		return
	list[id] = m
	# Somebody muted in the chat marks in silence.
	if fresh and def.sound != "" and not (world.chat and by != "" and world.chat.is_muted(by)):
		Sfx.play(def.sound)
	changed.emit()


@rpc("authority", "reliable")
func _s_claim(id: int, claims: Array, _who: String, added: bool) -> void:
	if not list.has(id):
		return
	list[id].claims = claims
	if added:
		Sfx.play("ping_claim")
	changed.emit()


@rpc("authority", "reliable")
func _s_remove(id: int) -> void:
	if list.erase(id):
		changed.emit()


@rpc("authority", "reliable")
func _s_clear() -> void:
	list.clear()
	changed.emit()
