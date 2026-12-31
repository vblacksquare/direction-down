class_name RunEnding
extends Node
## Client: what happens between the end of a run and its table of results. It picks the EndingDef that fits, shows its
## picture and lines (EndingScreen, EndingShip, EndingWorld), then brings the results up over that picture; dismissed by
## the next run or on leaving. Nothing is written or decided here: the server has done that before it starts.

## How much the results dim the picture behind them.
const OVER_SHIP := 0.6
const OVER_WORLD := 0.55
## The fight's sound under a lost run: how far it sinks, dB, and in how many seconds.
const SUNK_DB := -26.0
const SINKS := 4.0
const SINK_BUS := "SFX"
## Seconds the camera still rises after the last look at the fallen (Farewell).
const AFTER_FAREWELL := 3.0
const WORD_COMES := 0.8
## The wind that is left, and the hum aboard.
const WIND := "amb_height"
const HUM := "ship_hum"
const COMES := 2.5
## The ground is looked for this far under who fell last, metres.
const FALLS := 200.0

var world: World
var summary: Dictionary
var screen: EndingScreen
var picture: Node3D
var time := 0.0
var _def: EndingDef
var _opened := false
var _parting := false
var _shown := false
var _loop: AudioStreamPlayer
var _loud := 1.0
var _sink: AudioEffectAmplify


## The run is over: the ending that fits, then the results; the results at once where there is none, and for who was not
## there as it ended.
static func present(p_world: World, p_summary: Dictionary) -> void:
	if p_world.ending:
		p_world.ending.dismiss()
	var facts := facts_of(p_world, p_summary)
	var def: EndingDef = null
	if not p_summary.get("late", false) and not p_world.is_bot and not Net.has_arg("no-ending"):
		def = EndingDef.choose(Content.endings.values(), facts)
	if def == null:
		_forget_ready(p_world)
		p_world.hud.show_run_summary(p_summary)
		Achievements.toast_fresh(p_world.hud)
		return
	var ending := RunEnding.new()
	p_world.ending = ending
	p_world.add_child(ending)
	ending._begin(p_world, p_summary, def, facts)


## The facts of the run that endings are chosen by (EndingDef), out of the summary.
static func facts_of(p_world: World, p_summary: Dictionary) -> Dictionary:
	var told: Dictionary = p_summary.get("ending", {})
	return {"won": bool(p_summary.get("won", false)), "journey": Journey.on(),
		"teams": str(p_summary.get("winner_team", "")) != "" or p_summary.has("winners"),
		"mode": str(p_summary.get("mode", "")), "planet": str(told.get("planet", "")),
		"burned": told.get("burned", []), "planets": int(p_summary.get("planets", 0)), "lost": told.get("lost", []),
		"held": told.get("held", []),
		"players": int(told.get("players", (p_summary.get("players", []) as Array).size())),
		"last": str(told.get("last", "")), "time": float(p_summary.get("time", 0.0))}


## Client: the ship has fired and is bound for home, or has left the end of the journey with nobody staying behind: the
## compartment is built ahead of the end, a part a frame.
static func foresee(p_world: World, state: Dictionary) -> void:
	if p_world.is_bot or p_world.ending or p_world.ending_ahead or state.get("stage") != "burning" \
			or not Journey.on() or p_world.level == null or not (state.get("holding", []) as Array).is_empty() \
			or (state.get("saved", []) as Array).is_empty() \
			or (Journey.goes_on(p_world.level_info()) and not Evacuation.goes_home(state.get("home", []), state.saved)):
		return
	var party := party_of(p_world, state.get("saved", []))
	var ship := EndingShip.new(p_world.level, party, str(p_world.level_info().get("planet", "")))
	ship.visible = false
	p_world.add_child(ship)
	p_world.ending_ahead = ship
	_build(ship)


## The compartment's model is read in a thread of its own, then the ship is put up a part a frame.
static func _build(ship: EndingShip) -> void:
	var path := str(ShipBayView.LOOK.model)
	FileLoads.ask(path)
	while FileLoads.busy(path):
		await Engine.get_main_loop().process_frame
	var model := FileLoads.take(path)  # held until the ship has it
	while model and is_instance_valid(ship) and ship.is_inside_tree() and not ship.build_step():
		await Engine.get_main_loop().process_frame


## Who sits in the ship: the living of the party, this computer's player first. `saved`: peer ids of those who got off
## the planet; empty: all the living.
static func party_of(p_world: World, saved: Array) -> Array:
	var out: Array = []
	var ids := p_world.players.keys()
	ids.sort()
	var own := p_world.local_player
	if own and ids.has(own.peer_id):
		ids.erase(own.peer_id)
		ids.push_front(own.peer_id)
	for id: int in ids:
		var p: Player = p_world.players[id]
		if p.waiting or not p.alive or (not saved.is_empty() and id not in saved):
			continue
		out.append({"peer": id, "character": p.character, "skin": Content.skins.get(str(Unlocks.skins.get(id, ""))),
			"items": p.items})
	return out


static func _forget_ready(p_world: World) -> void:
	if is_instance_valid(p_world.ending_ahead):
		p_world.ending_ahead.queue_free()
	p_world.ending_ahead = null


func _begin(p_world: World, p_summary: Dictionary, def: EndingDef, facts: Dictionary) -> void:
	world = p_world
	summary = p_summary
	_def = def
	name = "RunEnding"
	# After the players, who set the camera and what is seen through every frame.
	process_priority = 1000
	# The planet's name, if it still stands on the screen, is not part of this.
	var title := world.get_node_or_null("PlanetTitle") as CanvasLayer
	if title:
		title.queue_free()
	# Nor are the fight's last lines, or the marks of blows that will not fall.
	var chat := world.get_tree().root.find_child("ChatView", true, false) as ChatView
	if chat:
		chat.let_fade()
	if world.boss_view:
		world.boss_view.end_telegraphs(world.boss_view.telegraphs.keys())
	screen = EndingScreen.new(def, facts)
	world.hud.add_ending(screen)
	match def.picture:
		"ship":
			# The compartment of a flight is up already if a mod ends the run aboard.
			if not world.in_flight() and world.level:
				picture = _ship(facts)
		"hold":
			if world.level:
				picture = EndingHold.new(world.level, _party(facts, true))
				add_child(picture)
		"world":
			var view := get_viewport().get_camera_3d()
			if view and world.level:
				picture = EndingWorld.new(world.level, view, _fallen(facts))
				add_child(picture)
	_forget_ready(world)
	if picture:
		picture.set("calm", not Settings.values.menu_motion)
		# The old picture stays while the screen goes dark.
		if def.picture not in ["ship", "hold"]:
			_open()
	screen.picture = picture
	Music.thin = true
	_start_sound()
	screen.finished.connect(_results)
	if def.build.is_valid():
		def.build.call(screen)


## Whether the ending is told aboard the ship: the planet is not heard there, from the moment the screen starts to
## darken over it.
func aboard() -> bool:
	return picture is EndingShip


## The living of the party, those who stayed to hold (`held`) or those who did not.
func _party(facts: Dictionary, held: bool) -> Array:
	return party_of(world, []).filter(func(h: Dictionary) -> bool:
		var p: Player = world.players[h.peer]
		return (facts.get("held", []) as Array).has(p.player_name) == held)


func _ship(facts: Dictionary) -> EndingShip:
	var party := _party(facts, false)
	var ready := world.ending_ahead as EndingShip
	if ready and ready.peers() == party.map(func(h: Dictionary) -> int: return h.peer):
		world.ending_ahead = null
		ready.reparent(self)
	else:
		# Not foreseen: it is put up while the screen goes dark.
		ready = EndingShip.new(world.level, party, str(facts.planet))
		ready.visible = false
		add_child(ready)
		_build(ready)
	return ready


## Where the one who fell last lies; this player's own body if that cannot be told.
func _fallen(facts: Dictionary) -> Vector3:
	var last := _last(facts)
	return _ground_under(last.visual.global_position) if last else Vector3.ZERO


func _last(facts: Dictionary) -> Player:
	for p: Player in world.players.values():
		if p.player_name == facts.last and not p.waiting and p.visual:
			return p
	var own := world.view_player()
	return own if own and own.visual else null


## Whoever fell last may leave something to look at: the camera's rise and the results wait for it. Asked for a while, since
## word of the end comes before that of the death.
func _part(last: Player) -> void:
	if picture is EndingWorld and last and last.farewell and not last.farewell.over():
		_parting = true
		(picture as EndingWorld).farewell = last.farewell


## What there is to see of the last death, null once it is over.
func _farewell() -> Farewell:
	var look := (picture as EndingWorld).farewell if picture is EndingWorld else null
	return look if look and not look.over() else null


## Whoever was killed in the air is still falling: the picture is of where the body will lie.
func _ground_under(at: Vector3) -> Vector3:
	var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * FALLS, 1)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(down)
	return at if hit.is_empty() else hit.position


func _open() -> void:
	_opened = true
	if picture is EndingShip:
		(picture as EndingShip).open()
		# The planet is left behind, with the fire that still runs over it.
		world.level.visible = false
		if world.evacuation_view:
			world.evacuation_view.visible = false
	elif picture is EndingHold:
		(picture as EndingHold).open()
		# The place as it was left, without whoever ran about it.
		_clear_stage(true)
	else:
		(picture as EndingWorld).open()


## The players, the enemies and the way off are out of the picture of those who hold, or back.
func _clear_stage(clear: bool) -> void:
	if world.evacuation_view:
		world.evacuation_view.visible = not clear
		world.evacuation_view.hides_all = clear
	if world.enemy_view:
		world.enemy_view.visible = not clear


func _process(delta: float) -> void:
	# A long frame is not part of the show.
	if world:
		advance(minf(MatchClock.real_delta(delta), 0.1))


## Moves everything on by `delta` seconds.
func advance(delta: float) -> void:
	time += delta
	if screen and is_instance_valid(screen) and not _shown:
		if not _parting and time < WORD_COMES:
			_part(_last(screen.facts))
		# Asked anew: how long it takes is known only once a body killed in the air is down.
		var look := _farewell()
		if look:
			screen.length = minf(maxf(screen.length, screen.time + look.length - look.time + AFTER_FAREWELL),
				EndingScreen.LONGEST)
		screen.advance(delta)
	if picture:
		if not _opened and time >= EndingScreen.DARKENS:
			_open()
		if _opened:
			picture.call("advance", delta, time)
	# Neither the grass nor an enemy hides what there is to see.
	var seen := _farewell()
	var watched: Variant = seen.at if seen else null
	EnemyVeil.look_at(watched)
	if world.enemy_view:
		world.enemy_view.watch(watched)
	if _sink:
		_sink.volume_db = SUNK_DB * smoothstep(0.0, SINKS, time)
	if _loop:
		_loop.volume_linear = _loud * smoothstep(0.0, COMES, time)


## The table of results comes up over the picture.
func _results() -> void:
	if _shown:
		return
	_shown = true
	# Skipped before the old picture had gone: the new one is there at once.
	if picture and not _opened:
		_open()
	_unsink()
	var over := 0.0
	if picture:
		over = OVER_SHIP if picture is EndingShip else OVER_WORLD
	world.hud.show_run_summary(summary, over)
	Achievements.toast_fresh(world.hud)
	Music.play_ending(summary.won)


## Everything back as it was: the next run starts, or the match is left.
func dismiss() -> void:
	if world == null:
		return
	var w := world
	world = null
	w.ending = null
	_unsink()
	Music.thin = false
	if screen and is_instance_valid(screen):
		screen.queue_free()
	if picture is EndingShip and is_instance_valid(w.level):
		w.level.visible = true
		if w.evacuation_view:
			w.evacuation_view.visible = true
	elif picture is EndingHold and _opened:
		if w.evacuation_view:
			w.evacuation_view.visible = true
			w.evacuation_view.hides_all = false
		if w.enemy_view:
			w.enemy_view.visible = true
	if _opened and is_instance_valid(w.local_player) and w.local_player.camera:
		w.local_player.camera.make_current()
	if w.hud:
		w.hud.end_ending()
	queue_free()


func _start_sound() -> void:
	var aboard_ship := picture is EndingShip
	if picture == null:
		return
	_loop = Sfx.loop(HUM if aboard_ship else WIND, self, -6.0 if aboard_ship else -4.0) as AudioStreamPlayer
	if _loop:
		_loud = _loop.volume_linear
		_loop.volume_linear = 0.0
	var bus := AudioServer.get_bus_index(SINK_BUS)
	# Aboard the hum is all there is; over the fallen the fight goes under.
	if not aboard_ship and bus >= 0:
		_sink = AudioEffectAmplify.new()
		AudioServer.add_bus_effect(bus, _sink)


func _unsink() -> void:
	var bus := AudioServer.get_bus_index(SINK_BUS)
	if _sink and bus >= 0:
		for i in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
			if AudioServer.get_bus_effect(bus, i) == _sink:
				AudioServer.remove_bus_effect(bus, i)
	_sink = null


func _exit_tree() -> void:
	_unsink()
