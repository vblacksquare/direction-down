class_name Cheats
extends RefCounted
## What console commands changed that clients predict with or work out by themselves: the server and every client have to agree on it, so the server
## sends all of it whenever it changes and to every player who enters (Console).

var no_cooldowns := false
var infinite_mana := false
## How fast the match runs.
var speed := 1.0
## WeatherDef id that stands all the time, or "" (WeatherClock.fixed).
var weather := ""
## PlayerMotor.TUNING key -> value, over what the mods set (Content.movement).
var movement: Dictionary = {}
## Peer id -> speed of its flight, m/s.
var flying: Dictionary = {}
## Peer id -> {stat id: value}, in place of what its items add up to.
var stats: Dictionary = {}
## Peer id -> CharacterDef id it has become during the match.
var characters: Dictionary = {}

const FIELDS: Array[String] = ["no_cooldowns", "infinite_mana", "speed", "weather", "movement", "flying", "stats", "characters"]
## Sprinting in flight.
const FAST := 3.0

## How everything was before the first change: the test switches of the command line and the mods' movement.
static var _before: Dictionary = {}


func _init() -> void:
	if _before.is_empty():
		no_cooldowns = Abilities.no_cooldowns
		infinite_mana = Abilities.infinite_mana
	else:
		no_cooldowns = _before.no_cooldowns
		infinite_mana = _before.infinite_mana


func to_dict() -> Dictionary:
	var out := {}
	for f in FIELDS:
		out[f] = get(f)
	return out


func from_dict(d: Dictionary) -> void:
	for f in FIELDS:
		set(f, d[f])


func forget(peer: int) -> void:
	for by_peer: Dictionary in [flying, stats, characters]:
		by_peer.erase(peer)


## Puts it into effect here. `world` may be null.
func apply(world: World) -> void:
	if _before.is_empty():
		_before = {"no_cooldowns": Abilities.no_cooldowns, "infinite_mana": Abilities.infinite_mana,
			"movement": Content.movement.duplicate()}
	Abilities.no_cooldowns = no_cooldowns
	Abilities.infinite_mana = infinite_mana
	Content.movement = (_before.movement as Dictionary).merged(movement, true)
	MatchClock.set_speed(speed)
	WeatherClock.fixed = weather
	Hooks.off("move.before", _fly)
	if not flying.is_empty():
		Hooks.on("move.before", _fly, -1000)
	if world == null:
		return
	for p: Player in world.players.values():
		p.fly_speed = float(flying.get(p.peer_id, 0.0))
		p.stance = "fly" if p.fly_speed > 0.0 else ("" if p.stance == "fly" else p.stance)
		var own: Dictionary = stats.get(p.peer_id, {})
		if own != p.stat_overrides:
			p.stat_overrides = own.duplicate()
			p.recompute_stats()
		if characters.has(p.peer_id):
			p.change_character(characters[p.peer_id])


## Everything back to how it was before the first change (the client leaves the match).
static func restore() -> void:
	if not _before.is_empty():
		Cheats.new().apply(null)
		_before = {}


## "move.before", on the server and in the client's prediction: a flying player goes where it looks, through walls too.
static func _fly(ctx: Dictionary) -> void:
	var p := ctx.body as Player
	if p == null or p.fly_speed <= 0.0:
		return
	ctx.cancel = true
	var frame: Array = ctx.frame
	var buttons := int(frame[5])
	# The server gets the keys cut to this length.
	var move := Vector2(float(frame[1]), float(frame[2])).limit_length(1.0)
	var way := Basis.from_euler(Vector3(float(frame[4]), float(frame[3]), 0.0)) * Vector3(move.x, 0.0, move.y)
	if buttons & NetConst.BTN_CROUCH:
		way.y -= 1.0
	p.velocity = way * p.fly_speed * (FAST if buttons & NetConst.BTN_SPRINT else 1.0)
	p.position += p.velocity * float(ctx.delta)
	ctx.motor["grounded"] = false
	ctx.motor["carry"] = false
	ctx.motor["burst_time"] = 0.0
	ctx.motor["slide_vel"] = Vector3.ZERO
