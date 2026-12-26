extends RefCounted
## What the warband learns of one player as the run goes on, on top of what it knows of the hero (heroes.gd): where its
## own fall, and which way of leading a shot finds them. It changes the hero's profile, and stays for the whole run.

const Heroes := preload("heroes.gd")

## The shares of the hero's way ahead a shot may be aimed at: where they are going, half-way, and where they stand.
const LEADS: Array[float] = [1.0, 0.5, 0.0]
## So many deaths are remembered, and from so many on something is made of them.
const REMEMBERS := 24
const LEARNS_FROM := 6
## Two that fall this close to each other in time and place fell to one blow, seconds and metres.
const AT_ONCE := 0.25
const TOGETHER := 7.0
## The most that is learnt: how much wider they stand and farther off they gather, as shares, and how much sooner they go.
const WIDER := 0.6
const FARTHER := 0.35
const SOONER := 0.7
## Of every ten shots, how many go by the way that has worked best; the others keep trying.
const SURE := 6
## Shots older than this many are half forgotten: the player learns as well.
const FORGETS := 40.0

var character := ""
## The hero's profile with what was learnt.
var profile: Dictionary = {}

var _base: Dictionary = {}
## [fell to one blow with another, fell while the squad was gathering, on the hero's front side] for every death.
var _deaths: Array[Array] = []
var _last_at := Vector3.INF
var _last_time := -INF
## By LEADS: [shots, hits].
var _shots: Array[Array] = [[0.0, 0.0], [0.0, 0.0], [0.0, 0.0]]


func _init(p: Player) -> void:
	character = p.character
	_base = Heroes.of(p)
	profile = _base.duplicate(true)


## One of the warband fell to the player.
func fell(at: Vector3, time: float, waiting: bool, in_front: bool) -> void:
	var bunched := time - _last_time < AT_ONCE and at.distance_to(_last_at) < TOGETHER
	if bunched and not _deaths.is_empty():
		_deaths[-1][0] = true
	_last_at = at
	_last_time = time
	_deaths.append([bunched, waiting, in_front])
	if _deaths.size() > REMEMBERS:
		_deaths.pop_front()
	if _deaths.size() >= LEARNS_FROM:
		_learn()


## A shot aimed at LEADS[which] is over.
func shot(which: int, hit: bool) -> void:
	var tally := _shots[which]
	tally[0] += 1.0
	tally[1] += 1.0 if hit else 0.0
	if tally[0] > FORGETS:
		tally[0] *= 0.5
		tally[1] *= 0.5


## How the `k`th shooter of a squad leads its shots: most of them the way that has worked best so far, the others the
## other ways, so that neither running on nor stopping is safe.
func lead(k: int) -> int:
	var order: Array = [0, 1, 2]
	order.sort_custom(func(a: int, b: int) -> bool: return _rate(a) > _rate(b))
	var n := (k * 3) % 10  # 0, 3, 6, 9, 2, 5, 8, 1, 4, 7
	return order[0] if n < SURE else (order[2] if n < 8 else order[1])


## Hits a shot; a way nobody has tried yet is thought as good as a little better than none, full lead best of them.
func _rate(which: int) -> float:
	return (float(_shots[which][1]) + [0.9, 0.5, 0.6][which]) / (float(_shots[which][0]) + 3.0)


func _learn() -> void:
	var share := func(k: int) -> float:
		return float(_deaths.filter(func(d: Array) -> bool: return d[k]).size()) / _deaths.size()
	var bunched: float = share.call(0)
	var waiting: float = share.call(1)
	var in_front: float = share.call(2)
	profile.room = minf(float(_base.room) * (1.0 + WIDER * bunched), maxf(Heroes.WIDEST_ROOM, float(_base.room)))
	# Whoever is shot down at the ring gathers farther off and waits less.
	profile.ring = float(_base.ring) * (1.0 + FARTHER * waiting)
	profile.patience = float(_base.patience) * (1.0 - SOONER * waiting)
	# Those who die before the hero's eyes leave the next to come from behind.
	profile.behind = clampf(float(_base.behind) + 0.5 * maxf(in_front - 0.5, 0.0), 0.0, 1.0)
