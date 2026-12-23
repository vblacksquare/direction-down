class_name EnemyCrowds
extends RefCounted
## Tells which enemies stand together as a crowd, whatever their types, so that EnemyBars gives them one bar. Crowds
## last: whoever is in one stays until it is well away from the middle, so the bars don't flicker while a horde runs.

## Fewer than this are no crowd.
const MIN_SIZE := 3
## Metres from the middle: this near one joins a crowd, this far one leaves it.
const JOIN := 7.0
const LEAVE := 10.5
## Two crowds with their middles nearer than this become one.
const MERGE := 5.6
## A crowd of BIG_FROM gathers from BIG_REACH times as far, until fewer than BIG_UNTIL are left of it: with one number
## for both, those at its edge would come and go with every death.
const BIG_FROM := 50
const BIG_UNTIL := 35
const BIG_REACH := 2.0


class Crowd:
	var id := 0
	## slot -> [generation, full health]
	var members: Dictionary = {}
	var centre := Vector3.ZERO
	## Times JOIN, LEAVE and MERGE.
	var reach := 1.0
	## Full health of the dead nobody has taken the place of: the bar runs down as the crowd dies.
	var fallen := 0.0


var crowds: Array[Crowd] = []
## slot -> its Crowd.
var of_slot: Dictionary = {}
var _next_id := 1


## Every frame. `bodies` as from EnemyView.living(); `lives`: func(slot, gen) -> bool, tells the dead from those
## who only went out of reach. A crowd too small now is gone at once.
func refresh(bodies: Dictionary, lives: Callable) -> void:
	for crowd: Crowd in crowds.duplicate():
		for slot: int in crowd.members.keys():
			var m: Array = crowd.members[slot]
			var b: Variant = bodies.get(slot)
			if b != null and b[0] == m[0]:
				m[1] = b[4]
				continue
			if not lives.call(slot, m[0]):
				crowd.fallen += m[1]
			_drop(crowd, slot)
		_settle(crowd, bodies)


## A few times a second, after refresh(): who joins, leaves, and which crowds form or merge. Those in `alone`
## (slot -> true) are never part of one.
func regroup(bodies: Dictionary, alone: Dictionary) -> void:
	for crowd: Crowd in crowds.duplicate():
		for slot: int in crowd.members.keys():
			if alone.has(slot) or (bodies[slot][2] as Vector3).distance_to(crowd.centre) > LEAVE * crowd.reach:
				_drop(crowd, slot)
		_settle(crowd, bodies)
	_merge(bodies)
	var cells := {}  # Vector3i -> slots of no crowd
	var loose: Array[int] = []
	for slot: int in bodies:
		if of_slot.has(slot) or alone.has(slot):
			continue
		var at: Vector3 = bodies[slot][2]
		var best: Crowd = null
		var near := INF
		for crowd in crowds:
			var d := at.distance_to(crowd.centre)
			if d <= JOIN * crowd.reach and d < near:
				near = d
				best = crowd
		if best:
			_add(best, slot, bodies[slot])
			best.fallen = maxf(best.fallen - float(bodies[slot][4]), 0.0)
			continue
		loose.append(slot)
		(cells.get_or_add(_cell(at), []) as Array).append(slot)
	for slot in loose:
		if of_slot.has(slot):
			continue
		var group := _around(slot, bodies, cells)
		if group.size() < MIN_SIZE:
			continue
		var crowd := Crowd.new()
		crowd.id = _next_id
		_next_id += 1
		crowds.append(crowd)
		for s in group:
			_add(crowd, s, bodies[s])
	for crowd: Crowd in crowds.duplicate():
		_settle(crowd, bodies)


func clear() -> void:
	crowds.clear()
	of_slot.clear()


## Enemies of no crowd within JOIN of the one in `slot`, itself too.
func _around(slot: int, bodies: Dictionary, cells: Dictionary) -> Array[int]:
	var out: Array[int] = []
	var at: Vector3 = bodies[slot][2]
	var c := _cell(at)
	for x in range(c.x - 1, c.x + 2):
		for y in range(c.y - 1, c.y + 2):
			for z in range(c.z - 1, c.z + 2):
				for s: int in cells.get(Vector3i(x, y, z), []):
					if not of_slot.has(s) and at.distance_to(bodies[s][2]) <= JOIN:
						out.append(s)
	return out


func _merge(bodies: Dictionary) -> void:
	var i := 0
	while i < crowds.size():
		var k := i + 1
		while k < crowds.size():
			var a := crowds[i]
			var b := crowds[k]
			if a.centre.distance_to(b.centre) >= MERGE * maxf(a.reach, b.reach):
				k += 1
				continue
			# The bigger one stays, so that its bar does.
			if b.members.size() > a.members.size():
				crowds[i] = b
				crowds[k] = a
				a = crowds[i]
				b = crowds[k]
			for slot: int in b.members:
				_add(a, slot, bodies[slot])
			a.fallen += b.fallen
			crowds.remove_at(k)
			_settle(a, bodies)
		i += 1


func _add(crowd: Crowd, slot: int, body: Array) -> void:
	crowd.members[slot] = [body[0], body[4]]
	of_slot[slot] = crowd


func _drop(crowd: Crowd, slot: int) -> void:
	crowd.members.erase(slot)
	of_slot.erase(slot)


## Finds the middle and the reach of a crowd, or ends it when it is none any more.
func _settle(crowd: Crowd, bodies: Dictionary) -> void:
	if crowd.members.size() < MIN_SIZE:
		for slot: int in crowd.members:
			of_slot.erase(slot)
		crowds.erase(crowd)
		return
	var sum := Vector3.ZERO
	for slot: int in crowd.members:
		sum += bodies[slot][2]
	crowd.centre = sum / crowd.members.size()
	if crowd.members.size() >= BIG_FROM:
		crowd.reach = BIG_REACH
	elif crowd.members.size() < BIG_UNTIL:
		crowd.reach = 1.0


func _cell(at: Vector3) -> Vector3i:
	return Vector3i((at / JOIN).floor())
