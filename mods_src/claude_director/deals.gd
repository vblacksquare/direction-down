extends RefCounted
## A deal Claude offers in the chat: so much gold for a truce, health or a card. Nobody pays who has not agreed: whoever is
## asked says yes in the chat, and the gold is taken only once those who agreed can pay the whole of it together.

const Report := preload("report.gd")
const Treasury := preload("treasury.gd")
const Truce := preload("truce.gd")

const OPEN := [10.0, 90.0, 40.0]
const TRUCE := [10.0, 120.0]
const REST := 20.0
const SHOWN := 5.0
const TEXT_LENGTH := 100
const EVERY := 0.25
const YES: Array[String] = ["+", "да", "ага", "ок", "окей", "давай", "согласен", "согласна", "yes", "y", "ok", "okay", "deal", "sure"]
const ID := "claude_deal"
const COLOR := Color(0.85, 0.78, 0.45)

var world: World
var report: Report
var treasury: Treasury
var truce: Truce
var announce := Callable()
var happened := Callable()

## The one that is open: {"text", "price", "gives", "player" (0: anybody), "until", "agreed": {peer: true}}, {} for none.
var open := {}

var _next_at := 0.0
var _gone_at := 0.0
var _wait := 0.0


func _init(p_world: World, p_report: Report, p_treasury: Treasury, p_truce: Truce) -> void:
	world = p_world
	report = p_report
	treasury = p_treasury
	truce = p_truce


## `gives`: {"truce_seconds"} and what Treasury.reward takes.
func offer(text: String, price: int, gives: Dictionary, player: int, seconds: float) -> Dictionary:
	if not open.is_empty():
		return {"error": "one offer is open already"}
	if world.run_time < _next_at:
		return {"error": "the next offer in %d s at the earliest" % ceili(_next_at - world.run_time)}
	if text == "" or text.length() > TEXT_LENGTH:
		return {"error": "text: the offer in the players' language, up to %d characters" % TEXT_LENGTH}
	var fault := treasury.fault(gives)
	if fault != "":
		return {"error": fault}
	if _wealth(player, {}) < price or price < 1:
		return {"error": "price: 1 to %d, which is all the gold of those you ask" % _wealth(player, {})}
	open = {"text": text, "price": price, "gives": gives, "player": player, "until": world.run_time + seconds, "agreed": {}}
	announce.call(text)
	_show()
	return {"offered": true, "seconds": int(seconds)}


## The hook "chat.message": a yes, and nothing else, from somebody who was asked.
func hear(ctx: Dictionary) -> void:
	if open.is_empty() or ctx.cancel or not is_yes(str(ctx.text)):
		return
	var peer := int(ctx.peer)
	if not world.players.has(peer) or (open.player != 0 and open.player != peer):
		return
	open.agreed[peer] = true
	if _wealth(open.player, open.agreed) >= open.price:
		_close(true)
	else:
		_show()


static func is_yes(text: String) -> bool:
	return Chat.clean(text).to_lower().rstrip("!. ").strip_edges() in YES


func withdraw() -> bool:
	if open.is_empty():
		return false
	_close(false)
	return true


func forget() -> void:
	open = {}
	_next_at = 0.0
	_gone_at = 0.0
	world.objectives.remove(ID)


func step(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or (open.is_empty() and _gone_at == 0.0):
		return
	_wait += EVERY
	if _gone_at > 0.0 and world.run_time >= _gone_at:
		_gone_at = 0.0
		if open.is_empty():
			world.objectives.remove(ID)
	if open.is_empty():
		return
	if world.run_time >= open.until:
		_close(false)
	else:
		_show()


## The whole gold of those asked, or of those of them who agreed.
func _wealth(player: int, agreed: Dictionary) -> int:
	var sum := 0
	for p: Player in world.players.values():
		if (player == 0 or player == p.peer_id) and (agreed.is_empty() or agreed.has(p.peer_id)):
			sum += int(p.gold)
	return sum


func _close(taken: bool) -> void:
	var deal := open
	open = {}
	_next_at = world.run_time + REST
	if not taken:
		world.objectives.remove(ID)
		report.tell("nobody took your deal" if deal.agreed.is_empty() else "your deal fell through: those who agreed had not enough gold", true)
		happened.call("deal_refused", {})
		return
	var payers: Array = deal.agreed.keys().filter(func(peer: int) -> bool: return world.players.has(peer))
	_collect(payers, deal.price)
	treasury.pot += deal.price
	if deal.gives.has("truce_seconds"):
		truce.swear(deal.gives.truce_seconds)
	treasury.reward(deal.gives, payers.map(func(peer: int) -> Player: return world.players[peer]))
	world.objectives.set_objective(ID, {"values": [deal.text], "done": true})
	_gone_at = world.run_time + SHOWN
	report.tell("the deal is made: %s paid %d gold, and what you promised is given" % [
		", ".join(payers.map(report.name_of)), deal.price], true)
	happened.call("deal_taken", {"player": payers[0]})


## In equal parts, and what one has not the others pay.
func _collect(payers: Array, price: int) -> void:
	var poorest := payers.duplicate()
	poorest.sort_custom(func(a: int, b: int) -> bool: return world.players[a].gold < world.players[b].gold)
	var left := price
	for n in poorest.size():
		var p: Player = world.players[poorest[n]]
		var part := mini(ceili(float(left) / (poorest.size() - n)), int(p.gold))
		p.gold -= part
		left -= part


func _show() -> void:
	var left := maxi(ceili(open.until - world.run_time), 0)
	var has := 0 if open.agreed.is_empty() else _wealth(open.player, open.agreed)
	world.objectives.set_objective(ID, {"text": "{0}", "values": ["%s · «+» / «да» / «yes» · %d:%02d" % [open.text, left / 60, left % 60]],
		"progress": float(has) / open.price, "done": false, "color": COLOR, "order": 5.0})


func told() -> Dictionary:
	return {"price": open.price, "seconds_left": int(open.until - world.run_time), "agreed": open.agreed.keys()}
