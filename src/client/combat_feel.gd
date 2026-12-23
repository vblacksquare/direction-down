class_name CombatFeel
extends RefCounted
## Client: makes the blows felt, from what the server tells of them (the "dmg" and "kill" events, Impact): the
## struck body flinches away from the blow and, on the watched player's heavy blows, crits and melee kills, it
## and the attacker hold for a few hundredths of a second (hit stop: only animation, never input, camera,
## movement or any clock of the match); a light enemy's broken-off attack is seen to break off; what dies is
## thrown by its last blow (BodyThrow); what lands hard shakes the view by its distance.

## Seconds of hit stop, unless the ability's impact says "stop".
const STOP_HEAVY := 0.045
const STOP_CRIT := 0.04
const STOP_MELEE_KILL := 0.06
## A weapon that attacks more often than this (seconds between attacks) is a stream: it never stops anything.
const STREAM := 0.3
## The attacker holds no more often than this, seconds.
const STOP_GAP := 0.15
## How hard the body flinches by the force of the blow (EnemyView.flinch); a crit this much more.
const FLINCH: Array[float] = [0.12, 0.42, 0.8]
const CRIT_FLINCH := 0.2
## A blow the client has shown by itself is not shown again when the server tells of it, for this long.
const SHOWN := 0.45
## The blow that kills is told with the kill; an older one is not it.
const LAST := 0.4

var world: World
var _last: Dictionary = {}  # slot -> {"time", "dir", "force", "melee", "crit", "ability", "mine"}
var _shown: Dictionary = {}  # slot -> time
var _stopped_at := -1.0
## Hit stops the attacker has made (tests read it).
var stops := 0


func _init(p_world: World) -> void:
	world = p_world


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## The next run, or another level.
func clear() -> void:
	_last.clear()
	_shown.clear()


## The client has made this enemy flinch by itself, before the server's word (the player's own blow).
func shown(slot: int) -> void:
	_shown[slot] = _now()


## The player's own hitscan shot, drawn at once: the body it meets flinches now.
func shot(from: Vector3, to: Vector3, force: int) -> void:
	var view := world.enemy_view
	if view == null:
		return
	var slot: int = view.ray_hit(from, to)[1]
	var dir := to - from
	dir.y = 0.0
	if slot >= 0 and _now() - float(_shown.get(slot, -1.0)) > SHOWN:
		view.flinch(slot, dir.normalized(), FLINCH[force])
		shown(slot)


## A "dmg" event on an enemy (not of damage over time).
func hurt(e: Array) -> void:
	var slot: int = e[5]
	var peer: int = e[4]
	var code: int = e[8] if e.size() > 8 else 0
	var view := world.enemy_view
	if view == null or not view.cur.has(slot):
		return
	var from: Player = world.players.get(peer)
	var dir := Vector3.ZERO
	if from:
		dir = (e[1] as Vector3) - from.position
		dir.y = 0.0
		dir = dir.normalized()
	var watched := world.view_player()
	var mine := watched != null and peer == watched.peer_id
	var force := Impact.force_of(code)
	var crit := int(e[3]) > 0
	var about := {"world": world, "slot": slot, "ability": Impact.ability_of(code), "force": force, "dir": dir,
		"crit": crit, "killed": false, "melee": code & Impact.MELEE != 0, "mine": mine,
		"flinch": FLINCH[force] + (CRIT_FLINCH if crit else 0.0), "hit_stop": 0.0, "throw": 0.0}
	if mine and (force == Impact.HEAVY or crit):
		about.hit_stop = _stop_of(about.ability, STOP_HEAVY if force == Impact.HEAVY else STOP_CRIT)
	_felt(about)
	if code & Impact.INTERRUPTED:
		view.interrupt(slot)
	if force == Impact.HEAVY:
		view.stagger(slot)
	if about.flinch > 0.0 and dir != Vector3.ZERO and _now() - float(_shown.get(slot, -1.0)) > SHOWN:
		view.flinch(slot, dir, about.flinch)
	_hold(about, from)
	_last[slot] = {"time": _now(), "dir": dir, "force": force, "melee": about.melee, "crit": crit,
		"ability": about.ability, "mine": mine}


## The enemy in `slot` has been killed: how its body goes, for EnemyView.die ({} for one that just drops).
func killed(slot: int, peer: int) -> Dictionary:
	var last: Dictionary = _last.get(slot, {})
	_last.erase(slot)
	_shown.erase(slot)
	if last.is_empty() or _now() - float(last.time) > LAST or last.dir == Vector3.ZERO:
		return {}
	var watched := world.view_player()
	var mine: bool = last.mine and watched != null and watched.peer_id == peer
	var about := {"world": world, "slot": slot, "ability": last.ability, "force": last.force, "dir": last.dir,
		"crit": last.crit, "killed": true, "melee": last.melee, "mine": mine, "flinch": 0.0, "hit_stop": 0.0,
		"throw": 1.0}
	if mine and last.melee:
		about.hit_stop = _stop_of(last.ability, STOP_MELEE_KILL)
	_felt(about)
	_hold(about, world.players.get(peer))
	return {"dir": about.dir, "force": about.force, "power": float(about.throw),
		"stop": float(about.hit_stop) * float(Settings.values.hit_stop)}


func _felt(about: Dictionary) -> void:
	if Hooks.has_handlers("blow.felt"):
		Hooks.emit("blow.felt", about)


## The ability's own hit stop or `usual`; none for a stream.
static func _stop_of(ability: AbilityDef, usual: float) -> float:
	if ability == null:
		return usual
	if ability.impact.has("stop"):
		return float(ability.impact.stop)
	var period := ability.weapon.interval if ability.weapon else ability.cooldown
	return 0.0 if ability.hold and period < STREAM else usual


## The struck body holds, and the attacker (not too often).
func _hold(about: Dictionary, from: Player) -> void:
	var seconds := float(about.hit_stop) * float(Settings.values.hit_stop)
	if seconds <= 0.0:
		return
	if not about.killed:
		world.enemy_view.hold(about.slot, seconds)
	if from and from.animator and _now() - _stopped_at >= STOP_GAP:
		_stopped_at = _now()
		stops += 1
		from.animator.stop(seconds)


## Something landed at `at`: the watched player's view shakes, the less the further, not at all past `reach`.
static func quake(p_world: World, at: Vector3, strength: float, reach: float) -> void:
	var p := p_world.view_player() if p_world else null
	if p:
		p.shake = maxf(p.shake, strength * clampf(1.0 - p.position.distance_to(at) / reach, 0.0, 1.0))
