extends Node
## Prints a full hand of cards for --test-items, the same on every machine: the first --cards=N (60) deals of the
## spikes profile's deck. For wire.sh, whose bots join with it.


func _ready() -> void:
	Mods.load_all("server")
	var pool: Array = Content.items.values().filter(func(d: ItemDef) -> bool:
		return d.pack != "" and not d.hidden and not d.archived and not d.innate and d.chest_allowed)
	pool.sort_custom(func(a: ItemDef, b: ItemDef) -> bool: return a.id < b.id)
	var deal := RandomNumberGenerator.new()
	deal.seed = 7
	var hand := {}
	for n in Net.arg("cards", "60").to_int():
		var id := (pool[deal.randi() % pool.size()] as ItemDef).id
		hand[id] = int(hand.get(id, 0)) + 1
	print("[hand] %s" % ",".join(hand.keys().map(func(id: String) -> String: return "%s:%d" % [id, hand[id]])))
	get_tree().quit(0)
