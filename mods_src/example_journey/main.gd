extends ModBase
## Example mod: a game mode of several levels in a row. A boss's death leads to the next, rougher level instead of
## ending the run, and brings the fallen back; the last boss wins it.

const STAGES := 3


func _mod_init() -> void:
	api.mode({"id": "journey", "hooks": {
		"level.rules": _rules, "finale.start": _go_on, "level.changed": _arrive,
	}})


## Runs on the server and on every client: the level may depend on nothing but what the hook says.
func _rules(ctx: Dictionary) -> void:
	ctx.rules.macro_amplitude = float(ctx.rules.macro_amplitude) * (1.0 + 0.4 * ctx.stage)


func _go_on(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if world.stages.info.stage + 1 < STAGES:
		ctx.cancel = true
		world.change_level()


func _arrive(ctx: Dictionary) -> void:
	for id: int in ctx.world.players:
		ctx.world.revive_player({"kind": "player", "id": id})
