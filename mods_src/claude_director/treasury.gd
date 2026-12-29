extends RefCounted
## What Claude can give the players: gold, health, a card. Gold for nothing comes only out of its pot, which holds what the
## players have paid it (deals.gd); a task (tasks.gd) may pay more, up to a limit that grows with the prices of the chests.

## The most gold a task pays each player: so many small chests, at the middle price among the living players.
const CHESTS := 2.0
const HEAL_MOST := 50.0
const HEAL_REST := 60.0
const CARDS := {"white": 260.0 / 3.0, "green": 40.0 / 3.0}

var world: World
## Gold the players have paid.
var pot := 0

var _next_heal := 0.0


func _init(p_world: World) -> void:
	world = p_world


func most_gold() -> int:
	if not Content.map_objects.has("chest_small"):
		return 50
	var chest := {"kind": "chest_small"}
	var asked: Array[int] = []
	for p: Player in world.players.values():
		if p.alive:
			asked.append(world.objects.cost_of(chest, p))
	# The upper middle: with two players one newcomer, who has bought nothing, does not set it for both.
	asked.sort()
	return int((asked[asked.size() / 2] if not asked.is_empty() else world.objects.cost_of(chest)) * CHESTS)


## What is wrong with a reward {"gold", "heal_percent", "card"}, "" if nothing.
func fault(reward: Dictionary) -> String:
	var gold: Variant = reward.get("gold", 0)
	var heal: Variant = reward.get("heal_percent", 0)
	if not (gold is int or gold is float) or gold < 0 or gold > most_gold():
		return "gold: 0 to %d for each player at present" % most_gold()
	if not (heal is int or heal is float) or heal < 0 or heal > HEAL_MOST:
		return "heal_percent: 0 to %d" % int(HEAL_MOST)
	if int(gold) == 0 and int(heal) == 0 and not reward.get("card", false) is bool:
		return "card: true or false"
	return ""


## Hands a reward to every living player of `players`.
func reward(given: Dictionary, players: Array) -> void:
	for p: Player in players:
		if not p.alive:
			continue
		pay(p, int(given.get("gold", 0)))
		if float(given.get("heal_percent", 0)) > 0.0:
			_heal(p, float(given.heal_percent))
		if given.get("card", false) is bool and given.get("card", false):
			var card := world.objects.roll_item("small", CARDS, [], p)
			if card != "":
				world.pickups.launch(card, p.position + Vector3.UP, p)


func pay(p: Player, gold: int) -> void:
	if gold > 0:
		p.gold += gold
		world.push_event(["gain", "", p.position + Vector3.UP * 3.0, float(gold), [p.peer_id]])


## The tool `gift`.
func gift(p: Player, gold: int, heal: float) -> Dictionary:
	if p == null:
		return {"error": "no such living player; look says who there is"}
	if gold <= 0 and heal <= 0.0:
		return {"error": "gold or heal_percent: what to give"}
	if gold > pot:
		return {"error": "your pot holds %d gold: what the players paid you in deals" % pot}
	if heal > 0.0 and world.run_time < _next_heal:
		return {"error": "you can heal again in %d s" % ceili(_next_heal - world.run_time)}
	pot -= maxi(gold, 0)
	pay(p, gold)
	if heal > 0.0:
		_next_heal = world.run_time + HEAL_REST
		_heal(p, minf(heal, HEAL_MOST))
	return {"done": true, "pot_left": pot}


func _heal(p: Player, percent: float) -> void:
	world.ref_heal({"kind": "player", "id": p.peer_id}, float(p.stats.max_health) * percent / 100.0)
