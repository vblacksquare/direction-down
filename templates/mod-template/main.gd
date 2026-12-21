extends ModBase
## Entry script. Register content and subscribe to hooks here.

const ITEM := "my_mod_plating"


func _mod_init() -> void:
	api.item({"id": ITEM, "rarity": "white", "stats": {"armor": 5.0}})
	api.log("registered %s" % ITEM)
