extends ModBase
## The Pawnbroker (Процентщица), another boss of the first planet: she and the Rotten Tree come there by turns. Everything
## of hers is in boss.gd; graph.gd is her attack from afar, sums.gd what she asks, fx.gd what it all looks like.

const Boss := preload("boss.gd")

var boss: Boss


func _mod_init() -> void:
	boss = Boss.new(api)
	boss.register()
