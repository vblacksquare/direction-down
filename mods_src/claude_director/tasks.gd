extends RefCounted
## Tasks Claude sets the players: hold a place, kill somebody, open something, reach a place, stay on their feet. The mod
## keeps the count, shows it on every screen (Objectives, which need no mod there) and pays the reward.

const Orders := preload("orders.gd")
const Report := preload("report.gd")
const Treasury := preload("treasury.gd")

const KINDS: Array[String] = ["hold", "kill", "open", "reach", "survive"]
const MOST := 2
## Seconds of the run between the end of one and the start of the next.
const REST := 20.0
const LIMIT := [20.0, 300.0, 120.0]
const LASTS := [5.0, 120.0, 45.0]
const RADIUS := [3.0, 25.0, 10.0]
const MOST_KILLS := 100
const TEXT_LENGTH := 100
const EVERY := 0.25
## Seconds a finished one stays on the screens.
const SHOWN := 5.0
const COLOR := Color(0.95, 0.72, 0.4)


class Task:
	extends RefCounted
	var number := 0
	var kind := ""
	var text := ""
	var reward := {}
	var until := 0.0
	var place: Variant = null
	var radius := 0.0
	var lasts := 0.0
	var object := -1
	## Slot -> gen of those to be killed, and how many of a kind ("" for any) when it is no matter whom.
	var marked := {}
	var who := ""
	var count := 0
	var done := 0.0


var world: World
var report: Report
var treasury: Treasury
## func(text: String): a line in the chat.
var announce := Callable()
## func(name: String, facts: Dictionary): for reactions.
var happened := Callable()
var list: Array[Task] = []

var _numbers := 0
var _next_at := 0.0
var _wait := 0.0
## Objective id -> run seconds at which it goes.
var _leaving := {}


func _init(p_world: World, p_report: Report, p_treasury: Treasury) -> void:
	world = p_world
	report = p_report
	treasury = p_treasury


## `task` is filled in by the tool, with all but its number and its time.
func start(task: Task, limit: float) -> Dictionary:
	if list.size() >= MOST:
		return {"error": "%d tasks are on already" % MOST}
	if world.run_time < _next_at:
		return {"error": "let them breathe: the next task in %d s at the earliest" % ceili(_next_at - world.run_time)}
	_numbers += 1
	task.number = _numbers
	task.until = world.run_time + maxf(limit, task.lasts + 5.0 if task.kind == "survive" else limit)
	list.append(task)
	announce.call(task.text)
	_show(task)
	return {"task": task.number, "seconds": int(task.until - world.run_time)}


func call_off(number: int) -> bool:
	for task in list:
		if task.number == number:
			_end(task, "called off")
			return true
	return false


func forget() -> void:
	for task in list:
		world.objectives.remove(_id(task))
	for id: String in _leaving:
		world.objectives.remove(id)
	list.clear()
	_leaving.clear()
	_next_at = 0.0


func step(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or (list.is_empty() and _leaving.is_empty()):
		return
	_wait += EVERY
	for id: String in _leaving.keys():
		if world.run_time >= _leaving[id]:
			_leaving.erase(id)
			world.objectives.remove(id)
	for task: Task in list.duplicate():
		_look_at(task)
		if task in list:
			_show(task)


func _look_at(task: Task) -> void:
	match task.kind:
		"hold", "reach":
			if not _inside(task).is_empty():
				task.done += EVERY
				if task.kind == "reach" or task.done >= task.lasts:
					_won(task)
					return
		"survive":
			task.done += EVERY
			if task.done >= task.lasts:
				_won(task)
				return
		"kill":
			for slot: int in task.marked.keys():
				if world.enemies.alive[slot] == 0 or world.enemies.gen[slot] != task.marked[slot]:
					# Gone without having been killed.
					task.marked.erase(slot)
					task.count -= 1
			if task.who == "" and task.marked.is_empty():
				if task.done > 0.0:
					_won(task)
				else:
					_end(task, "called off: the target is gone")
				return
	if world.run_time >= task.until:
		_end(task, "failed: the time is up")


func _inside(task: Task) -> Array:
	return world.players.values().filter(func(p: Player) -> bool:
		return p.alive and Vector2(p.position.x - task.place.x, p.position.z - task.place.z).length() <= task.radius)


## The hook "enemy.killed".
func killed(slot: int, def_id: String) -> void:
	for task: Task in list.duplicate():
		if task.kind != "kill":
			continue
		if task.who == "":
			if not task.marked.has(slot) or world.enemies.gen[slot] != task.marked[slot]:
				continue
			task.marked.erase(slot)
		elif task.who != Orders.ALL and task.who != def_id:
			continue
		task.done += 1.0
		if (task.who == "" and task.marked.is_empty()) or (task.who != "" and task.done >= task.count):
			_won(task)


## The hook "object.used".
func used(object: int) -> void:
	for task: Task in list.duplicate():
		if task.kind == "open" and task.object == object:
			_won(task)


## The hook "player.died".
func fell() -> void:
	for task: Task in list.duplicate():
		if task.kind == "survive":
			_end(task, "failed: somebody has fallen")


func _won(task: Task) -> void:
	treasury.reward(task.reward, world.players.values())
	world.objectives.set_objective(_id(task), {"text": "{0}", "values": [task.text], "done": true})
	_close(task, "done, and the reward is paid", true)


func _end(task: Task, how: String) -> void:
	_close(task, how, false)
	world.objectives.remove(_id(task))


func _close(task: Task, how: String, won: bool) -> void:
	list.erase(task)
	_next_at = world.run_time + REST
	if won:
		_leaving[_id(task)] = world.run_time + SHOWN
	report.tell("task %d (%s) %s" % [task.number, task.kind, how], true)
	happened.call("task_done" if won else "task_failed", {"task": task.number})


func _show(task: Task) -> void:
	var left := maxi(ceili(task.until - world.run_time), 0)
	if task.kind == "survive":
		left = maxi(ceili(task.lasts - task.done), 0)
	var fields := {"text": "{0}", "values": ["%s · %d:%02d" % [task.text, left / 60, left % 60]], "color": COLOR, "order": 10.0}
	if task.kind == "kill" and task.count > 1:
		fields.progress = task.done / task.count
	elif task.kind in ["hold", "survive"]:
		fields.progress = task.done / task.lasts
	if task.marked.size() == 1:
		fields.position = world.enemies.pos[task.marked.keys()[0]].round()
	elif task.place != null:
		fields.position = task.place
	world.objectives.set_objective(_id(task), fields)


static func _id(task: Task) -> String:
	return "claude_task_%d" % task.number


func told() -> Array:
	return list.map(func(task: Task) -> Dictionary:
		var out := {"task": task.number, "kind": task.kind, "seconds_left": int(task.until - world.run_time)}
		if task.kind == "kill":
			out["killed"] = int(task.done)
			out["of"] = task.count
		elif task.kind in ["hold", "survive"]:
			out["seconds_done"] = int(task.done)
			out["of"] = int(task.lasts)
		return out)
