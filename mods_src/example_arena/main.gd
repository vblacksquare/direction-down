extends ModBase
## Example mod: two teams against each other. Each appears at its own end of the map, the fallen come back after five
## seconds, the first team to bring down enough players wins. No director and no boss; the score to win is picked in
## the lobby, the score stands in the HUD.

const MODE := "example_arena"
const RED := "example_arena_red"
const BLUE := "example_arena_blue"
const RESPAWN := 5.0
## How far from the middle the two ends lie, as a share of half the map.
const END := 0.55
## Metres between teammates appearing side by side.
const APART := 2.5

## Server: team -> players of the others it has brought down.
var _score: Dictionary = {}


func _mod_init() -> void:
	# Two shapes beside two colours: the teams are told apart without seeing either.
	api.team({"id": RED, "color": Color("#e8503a"), "mark": "triangle"})
	api.team({"id": BLUE, "color": Color("#3a8fe8"), "mark": "square"})
	api.setting({"id": "score_to_win", "type": "number", "default": 20.0, "min": 1.0, "max": 100.0, "step": 1.0,
		"server": true})
	api.mode({"id": MODE, "teams": [RED, BLUE], "team_choice": "pick", "director": false, "boss": false,
		"lose_when_all_dead": false, "records": false, "run_modifiers": false, "options": ["score_to_win"],
		"hooks": {"run.started": _begin, "player.died": _fallen, "player.killed": _scored, "player.place": _place}})


func _goal() -> int:
	return int(api.setting_value("score_to_win"))


func _begin(ctx: Dictionary) -> void:
	_score = {RED: 0, BLUE: 0}
	_show(ctx.world)


func _show(world: World) -> void:
	world.objectives.set_objective("example_arena_score",
		{"text": "EXAMPLE_ARENA_SCORE", "values": [_score.get(RED, 0), _score.get(BLUE, 0), _goal()]})


func _fallen(ctx: Dictionary) -> void:
	ctx.world.respawn(ctx.player, {"delay": RESPAWN})


func _scored(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var team := world.team_of(ctx.attacker.id)
	if not _score.has(team) or team == world.team_of(ctx.player.id) or world.run_over:
		return
	_score[team] += 1
	_show(world)
	if _score[team] >= _goal():
		world.finish_run(true, team)


## The red at one end, the blue at the other, both looking at the middle.
func _place(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var team := world.team_of(ctx.player.id)
	if not team in [RED, BLUE]:
		return
	var side := -1.0 if team == RED else 1.0
	var row := world.team_members(team).find(ctx.player.id)
	var spot := Vector3(side * world.level.map_half * END, 0.0, (row - 1) * APART)
	# Out of the water, towards the middle if need be.
	for step in 8:
		if not world.level.is_water(spot.x, spot.z):
			break
		spot.x *= 0.85
	spot = world.level.clamp_inside(spot)
	spot.y = world.level.height_at(spot.x, spot.z) + 0.3
	ctx.position = spot
	ctx.yaw = atan2(spot.x, spot.z)
