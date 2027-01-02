# gdlint: disable=max-file-lines, max-public-methods
class_name World
extends Node3D
## One running match. It sits at the same path on the server and on clients (/root/Main/World),
## so it also carries the match RPCs.
##
## Server: owns all state (players, enemies, map objects, pickups, run timer, difficulty) and sends a snapshot
## to every client 30 times a second. Clients send input, predict their own player and draw the rest.

## How far below the aim zone_point() looks for the ground, metres.
const ZONE_DROP := 200.0
## How big the burst of a fully charged spear is (GhostSplash.burst).
const SPEAR_BOLT_SPLASH := 2.0
## Impacts drawn for one blow at most.
const MAX_IMPACTS := 6
## How hard ghost lightning throws an enemy's body back (EnemyView.jolt), and how far past the end the server gave
## one still counts, metres.
const BOLT_JOLT := 1.1
## What set_body takes: times the ordinary.
const BODY_MIN := 0.1
const BODY_MAX := 10.0
const BOLT_PAST := 0.6
## How strong a chained bolt looks next to one from the hand, and of how many near enemies chain_targets looks for one
## in sight.
const CHAIN_LOOK := 0.55
const CHAIN_TRIES := 6
## Seconds between "unpause" and the match running again.
const RESUME_COUNTDOWN := 3.0
## What the rule "difficulty_per_minute" is measured against.
const DIFFICULTY_PER_MINUTE: float = Dials.RULES.difficulty_per_minute[0]
## How far to the side of the reviver a revived player appears.
const REVIVE_DISTANCE := 1.2
## Over a void (LevelGenerator.Layout.abyss): the share of its full health a swallowed hero pays, and the seconds
## nothing hurts them once they stand again.
const SWALLOW_SHARE := 0.2
const SWALLOW_GRACE := 1.5
## ENet drops a silent peer after 3-8 s (default is up to 30): a crashed client should pause the
## match soon, and free its name before the player reconnects.
const PEER_TIMEOUT_MIN_MS := 3000
const PEER_TIMEOUT_MAX_MS := 8000
## The same for one that builds its level: it answers nothing until that is done, on a slow computer for a while.
const LOADING_TIMEOUT_MS := 90000
## How long a client waits for a silent server: ENet's own defaults.
const SERVER_TIMEOUT_MIN_MS := 5000
const SERVER_TIMEOUT_MAX_MS := 30000
const PLAYERS_PER_PACKET := 8
const EVENTS_PER_PACKET := 16
## Local server: exit when nobody is connected for this long, or for LOCAL_LOST_WAIT if the last player of
## a run was lost (a crash, a dead line) and may come back.
const LOCAL_IDLE_EXIT := 30.0
const LOCAL_LOST_WAIT := 600.0
## How often each player gets its own record of the run for its profile, seconds.
const RECORD_EVERY := 5.0

var is_server := false
var is_bot := false
## Test switch (--autoplay): a client with visuals that plays by itself, for recordings.
var autoplay := false
var run_seed := 0
## Server: every new run of the match draws a seed of its own; off when the server was started with --seed.
var new_seeds := false
var rng := RandomNumberGenerator.new()
var level: Level
var players: Dictionary = {}  # peer id -> Player
var local_player: Player
var enemies: EnemyWorld
## Server: rewinds enemies for players' hit checks.
var lag_comp: LagCompensation
var projectiles: ProjectileWorld
## Server: the weapons players have thrown.
var thrown: ThrownWeapons
var director: Director
## Server: the boss point and the fight (BossFight); enemies' telegraphed attacks.
var boss_fight: BossFight
var evacuation: Evacuation
var enemy_attacks: EnemyAttacks
var enemy_roles: EnemyRoles
var camps: Camps
var barrier_pulse: BarrierPulse
var item_triggers: ItemTriggers
## Client: the boss point, the telegraphs and what the HUD shows of the fight.
var boss_view: BossView
var alarm_view: AlarmView
var camp_view: CampView
var evacuation_view: EvacuationView
## Client: the ship's compartment between two planets.
var flight_view: FlightView
var enemy_view: EnemyView
## The looks bodies wear (set_look), on both sides.
var looks: Looks
## Client: how blows are felt (flinch, hit stop, thrown bodies).
var feel: CombatFeel
var projectile_view: ProjectileView
var thrown_view: ThrownView
var beam_view: BeamView
## Client: the marks on the ground (null on the server and for bots).
var tracks: GroundTracks
var hud: Hud
## Chests, barrels and other map objects, and dropped items.
var objects: MapObjects
var pickups: Pickups
## Characters of the players and what mods change of them.
var builds: Builds
var experience: Experience
var variations: Variations
## Walls, doors, roofs and bridges put into the level during the run.
var solids: Solids
## Moving platforms and vehicles, on server and clients.
var platforms: Platforms
var entities: Entities
var pings: Pings
## Cutscenes and dialogues of mods (play_scene).
var scenes: Scenes
## The mods' holds of the pause (set_pause).
var pause_holds: PauseHolds
## The chat of this server or connection; null in a world of a test.
var chat: Chat
var run_time := 0.0
## Server: what each body has left of this second's lifesteal (Combat): encode_ref -> [health, run time].
var lifesteal_room: Dictionary = {}
var difficulty := 1.0
## Server: the highest difficulty of this run before the mods' say: it never falls, whoever leaves.
var difficulty_floor := 1.0
## Server: the difficulty stays at this, above 0 (the console's "difficulty").
var fixed_difficulty := 0.0
## Server: enemies only stand there (the console's "freeze").
var enemies_frozen := false
var run_over := false
## Client: the sound of the place (null on the server and for bots).
var soundscape: Soundscape
## Client: the harmless life round the player (null on the server and for bots).
var ambient_life: AmbientLife
## Server: what players did this run, and who wants the next one.
var stats: RunStats
var restart_vote := RestartVote.new()
## Server: the enemies walking off after a lost run.
var _enemies_leaving: EnemyLeaving
## Client: the ending shown before the results (RunEnding), null between runs.
var ending: RunEnding
var ending_ahead: Node3D  # the way home, built before the run ends (RunEnding.foresee)
## Server: players who watch instead of playing.
var spectators: Spectators
## Client: what the fog past the border of the map says.
var border_words: BorderWords
## Server: players reviving their fallen teammates.
var revival: Revival
## Server: what the players of the match have open (RunUnlocks).
var unlocks: RunUnlocks
## Client: whom the local player watches while not alive.
var spectator: Spectator
## The end of the run as sent to clients (RunStats.summary), while run_over.
var run_summary: Dictionary = {}
## Server: seconds until the next records for the players' profiles.
var _record_wait := RECORD_EVERY
## Client: the latest of them, credited at the run's end or on leaving.
var run_record: Dictionary = {}
## Server: a player has entered the match and every client knows it.
signal entered
## Client: the player chose to leave on the end screen.
signal leave_requested
## The whole match is frozen: run timer, players, enemies, director. Stays true during the countdown.
var paused := false
## Dials.revision the bodies here and the clients were last told of.
var _dials_sent := -1
## Seconds the difficulty has grown for beyond the run's time (the dial "difficulty_growth").
var growth_ahead := 0.0
## Name of who paused (or is unpausing), and whether it was a disconnect.
var pause_by := ""
var pause_disconnect := false
## Countdown to resume, seconds left; 0 = not counting.
var resume_in := 0.0
var tick := 0
## Server: events collected during the tick, sent with the next snapshot.
var events: Array = []
## Server: where what is paid now comes from (a container or a camp is paying), Vector3.INF for anywhere else; a
## mod's currency paid meanwhile is shown flying from there.
var gain_from := Vector3.INF
## The last payment announced with a place, [currency, from, amount each, peers]: for tests and mods.
var last_gain: Array = []
var replicator: EnemyReplicator
## Server: eases off while ticks run over budget.
var load_control: LoadControl
## Server: the cores the tick shares its work among.
var cores := ServerCores.new()
## Server: --long-ticks=MS, 0 for none, and when the last tick began (_report_long_tick).
var _long_tick_ms := 0.0
var _last_tick_at := 0
## Client: test latency and loss (--sim-lag, --sim-loss).
var net_sim: NetSim
var ready_peers: Dictionary = {}
## Server: the "run.started" hook of this run has been emitted.
var _run_begun := false
## Server: state of players who left (Player.save_state), by name, restored when they come back.
var saved_players: Dictionary = {}
var counters := {"kills": 0, "chests": 0, "objects_used": 0, "drops": 0, "takes": 0, "shots": 0, "player_damage_taken": 0.0, "enemy_items_procs": 0,
	"effects": {}, "abilities": {}, "projectiles": 0, "projectile_hits": 0,
	"crouch_time": 0.0, "crouch_attack_presses": 0}
## Test switch (--invulnerable): players never die.
var invulnerable := false
## Server setting: players' attacks hurt other players too (see FriendlyFire).
var friendly_fire := false
## Server: the lobby, if main made one; while it is open the match stands still.
var lobby: Lobby
## Server: a run has started from the lobby and nobody has entered it yet.
var awaiting_players := false
## Client: the server has a lobby to go back to.
var lobby_available := false
## --restart-timeout=SEC
var _restart_timeout := RestartVote.DEFAULT_TIMEOUT
## --test-end-run=SEC[:won]: ends the run at that run time.
var _test_end_run := 0.0
var _dot_numbers := 0
var _test_effects := false
var _test_effect_timer := 0.0
## Test switch (--revive-after=SEC): dead players come back on their own. Peer id -> seconds dead.
var _revive_after := 0.0
var _dead_time: Dictionary = {}
var _idle_timer := 0.0
var _idle_limit := LOCAL_IDLE_EXIT
## Test bot (--bot-pause-at=SEC): when it joined, and how long the current pause lasts.
var _bot_clock := 0.0
var _bot_paused_for := 0.0
## Test bot (--bot-drop=SEC): drops an item this often.
var _bot_drop_in := 0.0
## Server: the level being played and the way to the next one.
var stages: Stages
## Server: the way from planet to planet.
var journey: Journey
## Server: the time aboard the ship between two planets.
var flight: ShipFlight
## Server: the run on disk, to go on with later.
var keeper: RunKeeper
## Server: `rng` as it stood when the objects of this level were placed, so that a saved run places them again.
var objects_rng := 0
## Client: Stages.info of the level it has built.
var _level_info: Dictionary = {}
## Client: the match stands still because somebody is still building the new level.
var loading_level := false
## Client: the level to build, and in how many ticks: the message about it has to be drawn first.
var _next_level: Dictionary = {}
var _next_level_in := 0
var _level_n := 0
## Client: the level is being built, over many frames; what the server says meanwhile waits for its end.
var _building := false
var _ready_after_build := false
## Client: covers the picture while a level loads; null otherwise.
var loading_screen: LoadingScreen
## Client: what the first level is looked at with while it loads (RunEntrance.Eye).
var _eye: RunEntrance.Eye
## Client: makes ready, while a level loads, what the views need (MatchPrep); null for bots.
var _prep_views: MatchPrep
## Teams of players and who is hostile to whom, both sides.
var teams: Teams
## Where players appear, and the respawns of the fallen.
var respawns: Respawns
## The mods' currencies and what the group is to do, both sides.
var currencies: Currencies
var objectives: Objectives
var _players_root: Node3D
## Server: [seconds left, Callable] run by after().
var _delayed: Array = []
var _fx_root: Node3D
## Client: the effects have been drawn once (EffectWarmup).
var _warmed_up := false
## Client: the way into the match, until the hero is there; null for bots.
var _entrance: RunEntrance
## Client: what the entrance has shown of the map's objects and pickups; the same list again changes nothing.
var _shown_objects: Array = []
var _shown_pickups: Array = []
## Client: until when (Time.get_ticks_msec) the server's word on the player's own hits makes no sound: the
## blade already made it when it landed (fx_melee).
var _hits_heard_until := 0


func _ready() -> void:
	objects = MapObjects.new(self)
	pickups = Pickups.new(self)
	_players_root = Node3D.new()
	_players_root.name = "Players"
	add_child(_players_root)
	_fx_root = Node3D.new()
	_fx_root.name = "Fx"
	add_child(_fx_root)
	level = Level.new()
	level.name = "Level"
	add_child(level)
	solids = Solids.new(self)
	add_child(solids)
	platforms = Platforms.new(self)
	add_child(platforms)
	entities = Entities.new(self)
	add_child(entities)
	teams = Teams.new()
	teams.world = self
	add_child(teams)
	respawns = Respawns.new()
	respawns.world = self
	add_child(respawns)
	currencies = Currencies.new(self)
	add_child(currencies)
	objectives = Objectives.new(self)
	add_child(objectives)
	pings = Pings.new()
	add_child(pings)
	builds = Builds.new(self)
	add_child(builds)
	experience = Experience.new(self)
	add_child(experience)
	variations = Variations.new(self)
	add_child(variations)
	scenes = Scenes.new()
	add_child(scenes)
	pause_holds = PauseHolds.new()
	add_child(pause_holds)


## Enemies' backs as a floor for players (BackField): the server's enemies, or on a client the ones it draws.
func enemy_backs() -> BackField:
	if enemies:
		return enemies.backs()
	return enemy_view.backs() if enemy_view else null


## `save`: a saved run to go on with (RunSave, fit as RunKeeper.unfit says), with its mode and options selected.
func setup_server(p_seed: int, save: Dictionary = {}) -> void:
	is_server = true
	ModMessages.world = self
	looks = Looks.attach(self)
	invulnerable = Net.has_arg("invulnerable")
	_long_tick_ms = float(Net.arg("long-ticks", "0"))
	if Net.has_arg("test-barrier"):
		Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void:
			_give_test_barrier({"kind": "enemy", "id": ctx.enemy}))
	run_seed = p_seed
	rng.seed = p_seed
	journey = Journey.new(self)
	flight = ShipFlight.new(self)
	stages = Stages.new(self)
	stages.info = stages.choose("run") if save.is_empty() else RunKeeper.level_info(save)
	level.build(stages.info.seed, false, stages.info)
	_test_effects = Net.has_arg("test-effects")
	_revive_after = float(Net.arg("revive-after", "0"))
	_restart_timeout = float(Net.arg("restart-timeout", str(RestartVote.DEFAULT_TIMEOUT)))
	_test_end_run = float(Net.arg("test-end-run", "0").get_slice(":", 0))
	stats = RunStats.new(self)
	item_triggers = ItemTriggers.new(self)
	Effects.build_table()
	enemy_attacks = EnemyAttacks.new(self)
	enemy_roles = EnemyRoles.new(self)
	enemies = EnemyWorld.new(self)
	lag_comp = LagCompensation.new(self)
	projectiles = ProjectileWorld.new(self)
	thrown = ThrownWeapons.new(self)
	director = Director.new(self)
	replicator = EnemyReplicator.new(self)
	evacuation = Evacuation.new(self)
	boss_fight = BossFight.new(self)
	barrier_pulse = BarrierPulse.new(self)
	load_control = LoadControl.new(self)
	if not save.is_empty():
		rng.state = str(save.objects_rng).to_int()
	objects.spawn()
	camps = Camps.new(self)
	camps.plan()
	# A restored group finds the chests it had.
	objects.fill(int(save.get("party", 1)))
	spectators = Spectators.new(self)
	revival = Revival.new(self)
	unlocks = RunUnlocks.new(self)
	keeper = RunKeeper.new(self)
	if not save.is_empty():
		keeper.restore(save)
	Net.peer_left.connect(_on_peer_left)
	_dials_sent = Dials.revision


## Await it: a client with a picture builds the level over many frames, behind the loading screen. A bot is done on return.
func setup_client(info: Dictionary, p_bot: bool) -> void:
	Perf.step("client: match setup")
	is_bot = p_bot
	Achievements.start_run()
	ModMessages.world = self
	looks = Looks.attach(self)
	autoplay = Net.has_arg("autoplay")
	run_seed = int(info.get("seed", 0))
	lobby_available = bool(info.get("lobby", false))
	var first: Dictionary = info.get("level", {})
	GameModeDef.select(str(first.get("mode", GameModeDef.STORY)))
	RunOptions.select(first.get("options", {}))
	_level_info = first
	_level_n = int(first.get("n", 0))
	if not is_bot:
		# Nothing here can run before what follows is made.
		set_process(false)
		set_physics_process(false)
		_show_loading(first)
		_eye = RunEntrance.Eye.new()
		add_child(_eye)
	await level.build(int(first.get("seed", run_seed)), not is_bot, first, not is_bot)
	_say_loading("LOADING_ENEMIES")
	await _views_ready()
	if not is_bot:
		# The enemies' shaders are made as their view is: not in the frame the level's last parts are first drawn in.
		Perf.step()
		await _next_frame()
	# The views are made over a few frames (_between_views): from here on the world's children are those.
	var first_view := get_child_count()
	Perf.step("client: effect table")
	Effects.build_table()
	EffectLoad.reset()
	Perf.step("client: enemy view")
	enemy_view = EnemyView.new()
	enemy_view.name = "Enemies"
	enemy_view.looks = looks
	add_child(enemy_view)
	if is_bot:
		enemy_view.setup(false, level)
	else:
		await enemy_view.setup(true, level, _between_views.bind(first_view))
		await _between_views(first_view)
	Perf.step("client: combat feel")
	feel = null if is_bot else CombatFeel.new(self)
	if not is_bot:
		Perf.step("client: projectile, thrown and beam views")
		projectile_view = ProjectileView.new()
		projectile_view.name = "Projectiles"
		projectile_view.world = self
		add_child(projectile_view)
		projectile_view.setup(level)
		thrown_view = ThrownView.new()
		thrown_view.name = "Thrown"
		thrown_view.world = self
		add_child(thrown_view)
		beam_view = BeamView.new()
		beam_view.name = "Beams"
		beam_view.world = self
		add_child(beam_view)
		await _between_views(first_view)
		Perf.step("client: ground tracks and flames")
		tracks = GroundTracks.new()
		tracks.name = "Tracks"
		add_child(tracks)
		tracks.setup(self)
		# After the enemy view: it takes the bodies as this frame draws them.
		var flames := Flames.new()
		flames.name = "Flames"
		flames.world = self
		add_child(flames)
		var coils := Coils.new()
		coils.name = "Coils"
		coils.world = self
		add_child(coils)
	Perf.step("client: boss view")
	net_sim = NetSim.new()
	spectator = Spectator.new(self)
	spectator.target_changed.connect(func(id: int) -> void: _c_watch.rpc_id(1, id))
	boss_view = BossView.new()
	boss_view.name = "Boss"
	add_child(boss_view)
	boss_view.setup(self)
	if not is_bot:
		Perf.step("client: alarm and camp views")
		alarm_view = AlarmView.new()
		alarm_view.name = "Alarm"
		add_child(alarm_view)
		alarm_view.setup(self)
		camp_view = CampView.new()
		camp_view.name = "Camps"
		add_child(camp_view)
		camp_view.setup(self)
		await _between_views(first_view)
	Perf.step("client: evacuation view")
	evacuation_view = EvacuationView.new()
	evacuation_view.name = "Evacuation"
	add_child(evacuation_view)
	if is_bot:
		evacuation_view.setup(self)
	else:
		await evacuation_view.setup(self, _between_views.bind(first_view))
		await _between_views(first_view)
	flight_view = FlightView.new()
	flight_view.name = "Flight"
	add_child(flight_view)
	flight_view.setup(self)
	if not is_bot:
		Perf.step("client: soundscape, life and music")
		soundscape = Soundscape.new(self)
		add_child(soundscape)
		ambient_life = AmbientLife.new(self)
		add_child(ambient_life)
		Music.follow(self)
		await _between_views(first_view)
		Perf.step("client: hud")
		hud = Hud.new()
		add_child(hud)
		hud.world = self
		Hooks.emit("hud.ready", {"world": self, "hud": hud})
	for view: Node in get_children().slice(first_view):
		if view.process_mode == Node.PROCESS_MODE_DISABLED:
			view.process_mode = Node.PROCESS_MODE_INHERIT
	set_process(true)
	set_physics_process(true)
	Perf.step("client: run started hooks")
	Hooks.emit("client.run_started", {"world": self, "joined": true})
	if is_bot:
		_c_ready.rpc_id(1, Net.arg("character"), _level_n)
	else:
		# All of the match is there. The views get a first frame to themselves, then comes the hero.
		Perf.step()
		await _next_frame()
		_enter()


## Client: everything is loaded and the world left to itself for a moment before the server is asked for the hero.
func _enter() -> void:
	hud.visible = false
	_say_loading("LOADING_LAST")
	Perf.step("client: hero model")
	var path := Models.path_of(Net.arg("character"))
	var model := Models.player(Palette.solid(Palette.PLAYER_BODY), Palette.glow(Palette.PLAYER_NEON, 2.5), path)
	Perf.step("client: warm-up setup")
	_entrance = RunEntrance.new()
	_entrance.setup(self, _warm_up(model))
	add_child(_entrance)
	_eye.queue_free()
	_eye = null
	_entrance.loaded.connect(_uncover)
	_entrance.finished.connect(func() -> void: _c_ready.rpc_id(1, Net.arg("character"), _level_n))
	# What the server answers with is put into the world in a later frame.
	_c_look.rpc_id(1, _level_n)
	Perf.step()


func _physics_process(delta: float) -> void:
	if is_server:
		var started := Time.get_ticks_usec()
		_server_tick(delta)
		var usec := Time.get_ticks_usec() - started
		cores.record(usec)
		load_control.record(usec)
		if _long_tick_ms > 0.0:
			_report_long_tick(started)
	else:
		net_sim.pump()
		if not paused:
			objects.tick(delta)
		if is_bot:
			_bot_pause(delta)
			_bot_drop(delta)
		if _next_level_in > 0 and not _building:
			_next_level_in -= 1
			if _next_level_in == 0:
				_build_next_level()
		if local_player:
			local_player.client_tick(delta)
			spectator.update()
		platforms.client_tick()


# === Server ================================================================

## A profile (tools/tests/perf/first_times.gd, --long-ticks=MS) asks which ticks ran long: in their own work, or
## because something else held the server up since the one before.
func _report_long_tick(started: int) -> void:
	var now := Time.get_ticks_usec()
	var work := (now - started) / 1000.0
	var gap := (started - _last_tick_at) / 1000.0 if _last_tick_at > 0 else 0.0
	var due := 1000.0 / Engine.physics_ticks_per_second
	_last_tick_at = started
	if work > _long_tick_ms or gap > due + _long_tick_ms:
		print("[server] long tick %d: %.1f ms of work, %.1f ms after the one before, %d enemies, boss %s %d" % [tick,
			work, gap, enemies.alive_count, boss_fight.stage, boss_fight.phase])

func _server_tick(delta: float) -> void:
	_send_dials()
	if Net.has_arg("local"):
		if _left_alone(delta):
			print("[server] nobody connected for %ds, exiting" % _idle_limit)
			get_tree().quit()
	if lobby and lobby.holds_run():
		return
	if stages.busy():
		for p: Player in players.values():
			p.discard_input()
		stages.step(delta)
		return
	tick += 1
	_dot_numbers = 0
	if paused:
		_tick_paused(delta)
	elif run_over:
		# The clients go on predicting, so their input has to go on being run.
		for p: Player in players.values():
			p.end_screen_tick(delta)
		platforms.server_tick(delta)
		if _enemies_leaving:
			_enemies_leaving.step(delta)
		if restart_vote.step(delta, ready_peers.keys()):
			# Somebody wants the lobby, or nobody is left: then the next players find it.
			if lobby and lobby.enabled and (restart_vote.wants_lobby() or ready_peers.is_empty()):
				lobby.reopen()
			else:
				_reset_run()
	elif not players.is_empty() and not stages.take_request():
		# An empty server stands still: no clock, no growing difficulty, until a player is there.
		if not _run_begun:
			_run_begun = true
			Hooks.emit("run.started", {"world": self, "seed": run_seed, "resumed": keeper.resuming})
		run_time += delta
		objects.tick(delta)
		# What differs from the usual pace of growth counts from now on, not for the time already played.
		var growth := Dials.of("difficulty_growth") * Dials.of("difficulty_per_minute") / DIFFICULTY_PER_MINUTE
		# Aboard the ship nothing gets harder.
		growth_ahead += delta * (-1.0 if flight.on() else growth - 1.0)
		difficulty = _compute_difficulty()
		if Hooks.has_handlers("run.tick"):
			Hooks.emit("run.tick", {"world": self, "delta": delta, "time": run_time})
		if level.tide:
			level.tide.advance(run_time)
		if _test_effects:
			_apply_test_effects(delta)
		if _revive_after > 0.0:
			_revive_dead(delta)
		var t := Perf.begin()
		for p: Player in players.values():
			p.server_tick(delta)
		platforms.server_tick(delta)
		revival.step(delta)
		respawns.step(delta)
		_run_delayed(delta)
		Perf.end("players", t)
		var share := tick % NetConst.ENEMY_TICK_EVERY
		if share != 0:
			t = Perf.begin()
			enemies.step(delta * NetConst.ENEMY_TICK_EVERY, share)
			Perf.end("enemies", t)
		else:
			var dt := delta * NetConst.ENEMY_TICK_EVERY
			t = Perf.begin()
			enemies.step(dt, 0)
			if flight.on():
				flight.step()
			else:
				boss_fight.step(dt)
				evacuation.step(dt)
			if not enemies_frozen:
				enemy_attacks.step(dt)
				enemy_roles.step(dt)
			barrier_pulse.step(dt)
			Perf.end("enemies", t)
			t = Perf.begin()
			lag_comp.record(tick)
			Perf.end("lag_history", t)
			t = Perf.begin()
			projectiles.step(dt)
			thrown.step(dt)
			Perf.end("projectiles", t)
		# The director and the camps have a tick without a snapshot and attacks: a burst of spawns on top of those is what
		# a long tick was made of.
		if tick % NetConst.ENEMY_TICK_EVERY == NetConst.ENEMY_TICK_EVERY - 1 and not flight.on():
			var t_spawn := Perf.begin()
			director.step(delta * NetConst.ENEMY_TICK_EVERY)
			camps.step(delta * NetConst.ENEMY_TICK_EVERY)
			Perf.end("director", t_spawn)
		entities.step(delta)
		stats.tick(delta)
		_record_wait -= delta
		if _record_wait <= 0.0:
			_record_wait = RECORD_EVERY
			_send_run_records(false, false)
		if _test_end_run > 0.0 and run_time >= _test_end_run and not players.is_empty():
			_end_run(Net.arg("test-end-run").ends_with(":won"))
	if tick % NetConst.SNAPSHOT_EVERY == 0:
		var t := Perf.begin()
		_broadcast_snapshot()
		Perf.end("snapshot", t)
	Perf.maybe_report("server", "enemies=%d physics_tick=%.2fms | " % [
		enemies.alive_count, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])


## Server: turns a dial of the match (Dials) for one source: a mod's id, say. 1 takes it back. What is turned during a
## run ends with it.
func set_dial(id: String, value: float, source: String = "mod") -> bool:
	return Dials.set_value(id, value, source)


## Server: sets a rule of the match (Dials.RULES) for one source, until the run ends or reset_rule.
func set_rule(id: String, value: float, source: String = "mod") -> bool:
	return Dials.set_rule(id, value, source)


func reset_rule(id: String, source: String = "mod") -> bool:
	return Dials.reset_rule(id, source)


## Server: makes one body so many times as big, or its time run so many times as fast, for the rest of its life (a
## player: of the run). `body` is {"size", "time"}; what is left out stays. False if there is no such body.
func set_body(r: Dictionary, body: Dictionary) -> bool:
	if r.get("kind") == "entity" or not ref_alive(r):
		return false
	var p: Player = players.get(r.id) if r.kind == "player" else null
	var was := Vector2(p.own_size, p.own_time) if p else Vector2(enemies.own_size[r.id], enemies.own_time[r.id])
	var size := clampf(float(body.get("size", was.x)), BODY_MIN, BODY_MAX)
	# An enemy's time can stand still; a player is always let move a little.
	var time := clampf(float(body.get("time", was.y)), BODY_MIN if p else 0.0, BODY_MAX)
	if p:
		p.own_size = size
		p.own_time = time
	else:
		enemies.set_body(r.id, size, time)
	return true


## Server: puts a look (api.look) on one body, an enemy or a player, or with `on` false takes it off; every client
## draws it, those who join later too. A body can wear several. False when there is no such body or look.
func set_look(ref: Dictionary, look_id: String, on: bool = true) -> bool:
	return looks != null and looks.set_look(ref, look_id, on)


## The ids of the looks a body wears, as this side knows them.
func looks_of(ref: Dictionary) -> PackedStringArray:
	return looks.of(ref) if looks else PackedStringArray()


## How many times as big as an ordinary one a player is, 1 for one who is gone.
func size_of_player(peer: int) -> float:
	var p: Player = players.get(peer)
	return p.size_scale() if p else 1.0


## Server: the dials have been turned since the last tick: the bodies here take it over, and every client is told.
func _send_dials() -> void:
	if _dials_sent == Dials.revision:
		return
	_dials_changed()
	for rp: int in ready_peers:
		if _reachable(rp):
			_s_dials.rpc_id(rp, Dials.state())


func _dials_changed() -> void:
	_dials_sent = Dials.revision
	for p: Player in players.values():
		var full := float(p.stats["max_health"])
		var hp := p.hp
		p.recompute_stats()
		if is_server and p.alive and p.stats["max_health"] != full:
			p.hp = hp / maxf(full, 0.001) * float(p.stats["max_health"])  # everybody keeps their share
	if enemies:
		enemies.dials_changed()
	Hooks.emit("dials.changed", {"world": self})


func _tick_paused(delta: float) -> void:
	for p: Player in players.values():
		p.discard_input()
	if resume_in <= 0.0:
		return
	resume_in -= delta
	if resume_in > 0.0:
		return
	resume_in = 0.0
	pause_holds.player_paused = false
	# A mod still holds the match (PauseHolds).
	paused = pause_holds.holding()
	_send_pause(ready_peers.keys())
	if paused:
		return
	print("[server] resumed")
	_end_run_if_nobody_alive()


func _pause(by: String, disconnect: bool) -> void:
	paused = true
	pause_holds.player_paused = true
	if not disconnect:
		pause_holds.awaited.clear()  # asked for: it stays, whoever comes back
	pause_by = by
	pause_disconnect = disconnect
	resume_in = 0.0
	_send_pause(ready_peers.keys())
	print("[server] paused (%s%s)" % [by, " disconnected" if disconnect else ""])


## The pause ends in RESUME_COUNTDOWN seconds; `by`: whose doing that is.
func _count_down(by: String) -> void:
	pause_holds.awaited.clear()
	resume_in = RESUME_COUNTDOWN
	pause_by = by
	_send_pause(ready_peers.keys())


func _send_pause(peers: Array) -> void:
	for rp: int in peers:
		if _reachable(rp):
			_s_pause.rpc_id(rp, paused, pause_by, pause_disconnect, resume_in)
	pause_holds.send(peers)


## False for a peer ENet has already dropped but Godot has not reported yet.
func _reachable(peer: int) -> bool:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	return peer in multiplayer.get_peers() and enet.get_peer(peer).get_state() == ENetPacketPeer.STATE_CONNECTED


## A player who left or came back dead can leave a run with no one to carry it on. Not while somebody holds the boss
## point (Evacuation.holding, connected or not): the countdown runs out and the run is won.
func _end_run_if_nobody_alive() -> void:
	if not run_over and not players.is_empty() and alive_player_count() == 0 and GameModeDef.now().lose_when_all_dead \
			and not respawns.waiting() and evacuation.holding.is_empty():
		_end_run(false)


## Grows with time; more players in the run make it grow faster, dead ones too, so that a death does not make
## the run easier. Mods may change it ("difficulty.compute"), the only way for it to fall during a run.
func _compute_difficulty() -> float:
	if fixed_difficulty > 0.0:
		return fixed_difficulty
	var n := maxi(run_player_count(), 1)
	difficulty_floor = maxf(difficulty_floor, 1.0 + (run_time + growth_ahead) / 60.0 * DIFFICULTY_PER_MINUTE
		* (1.0 + Dials.of("difficulty_per_player") * (n - 1)))
	var value := difficulty_floor
	if Journey.on():
		value *= 1.0 + Dials.of("difficulty_per_stage") * int(stages.info.stage)
	var ctx := {"world": self, "time": run_time, "players": n, "value": value}
	Hooks.emit("difficulty.compute", ctx)
	return float(ctx.value)


func _broadcast_snapshot() -> void:
	if ready_peers.is_empty():
		events.clear()
		return
	var pl: Array = []
	for p: Player in players.values():
		pl.append(p.snapshot())
	# Packed once each, whole for its own client and as the others are told it, then put together per client.
	var slim := PlayerFeed.of_others(pl, tick)
	var ids := pl.map(func(s: Array) -> int: return s[0])
	var both: Array = []
	both.resize(pl.size())
	var pack := func(from: int, to: int, _hand: int) -> void:
		for k in range(from, to):
			both[k] = PlayerFeed.pack_both(pl[k], slim[k])
	if cores.on():
		cores.split(pl.size(), pack)
	else:
		pack.call(0, pl.size(), 0)
	var whole := both.map(func(b: Array) -> PackedByteArray: return b[0])
	var seen := both.map(func(b: Array) -> PackedByteArray: return b[1])
	replicator.prepare()
	var bytes := 0
	# The effects and the full health of enemies travel as events, 10 times a second.
	if tick % (NetConst.SNAPSHOT_EVERY * 3) == 0:
		events.append_array(enemies.effect_changes())
		events.append_array(enemies.health_events())
	# Split so that no packet exceeds the MTU: a fragmented one is lost whole. Packed once, the same for every client.
	var event_parts := PacketSplit.by_size(events, EVENTS_PER_PACKET).map(EventPack.pack)
	var peers := ready_peers.keys().filter(_reachable)
	var viewers := peers.map(func(peer: int) -> Player: return spectators.viewpoint(players[peer]))
	var packets := replicator.packets_for_all(peers, viewers, tick)
	for n in peers.size():
		var peer: int = peers[n]
		for part in PacketSplit.by_size(PlayerFeed.for_peer(ids, whole, seen, peer), PLAYERS_PER_PACKET):
			_s_snapshot.rpc_id(peer, tick, run_time, difficulty, PlayerFeed.join(part))
		for packet: PackedByteArray in packets[n]:
			_s_enemies.rpc_id(peer, tick, packet)
			bytes += packet.size()
		for part in event_parts:
			_s_events.rpc_id(peer, part)
	Perf.value("enemy_bytes_per_client", float(bytes) / ready_peers.size())
	events.clear()
	_measure_wire()


## Bytes ENet really sent (protocol overhead included, UDP/IP headers not), per client.
func _measure_wire() -> void:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if not Perf.enabled or peer == null:  # a profile may have no network (tools/tests/perf/spikes.gd)
		return
	var sent := peer.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
	Perf.value("wire_kB_per_s_per_client", sent / 1000.0 / ready_peers.size() * 60.0 / NetConst.SNAPSHOT_EVERY)


func push_event(e: Array) -> void:
	if not ready_peers.is_empty():
		events.append(e)


## A local server: whether it has been left alone long enough to exit, `delta` later.
func _left_alone(delta: float) -> bool:
	_idle_timer = 0.0 if not Net.accepted_peers.is_empty() else _idle_timer + delta
	return _idle_timer > _idle_limit


func _on_peer_left(peer_id: int, pname: String) -> void:
	ready_peers.erase(peer_id)
	stages.forget(peer_id)
	replicator.forget(peer_id)
	scenes.peer_left(peer_id)
	objects.forget_peer(peer_id)
	enemies.sides.forget_peer(peer_id)
	var p: Player = players.get(peer_id)
	if p:
		Hooks.emit("player.left", {"world": self, "player": {"kind": "player", "id": peer_id}, "name": pname,
			"on_purpose": Net.left_on_purpose})
	# How long a local server then waits alone: whoever goes last decides.
	if Net.left_on_purpose:
		_idle_limit = LOCAL_IDLE_EXIT
	else:
		print("[server] lost the connection to %s" % pname)
		if p and not run_over:
			_idle_limit = LOCAL_LOST_WAIT
	if p:
		saved_players[pname] = p.save_state()
		players.erase(peer_id)
		p.queue_free()
		for rp in ready_peers:
			if _reachable(rp):
				_s_despawn_player.rpc_id(rp, peer_id, pname)
		# A finished run has nothing to hold: the others still choose what's next.
		if run_over:
			restart_vote.forget(peer_id)
			_send_restart_votes()
		elif not p.waiting:
			# Someone who only watched is missed by nobody: the others go on.
			pause_holds.cut(pname)
			_pause(pname, true)
	if players.is_empty():
		pause_holds.release_all()
	print("[server] %s left (%d players)" % [pname, players.size()])


## character: on a client, whose model to show (the server sets it with set_character).
func _create_player(peer_id: int, pname: String, local: bool, pos: Vector3, character: String = "") -> Player:
	var p := Player.new()
	p.character = character
	p.setup(self, peer_id, pname, local, not is_server and not is_bot)
	_players_root.add_child(p)
	p.teleport(pos)
	players[peer_id] = p
	return p


func alive_player_targets() -> Array:
	var out: Array = []
	for p: Player in players.values():
		if p.alive:
			out.append([p.peer_id, p.position])
	return out


## The packs of cards that every player of the run leaves out for themself. What they all share is drawn without them,
## enemies' cards and a trader's stock, so a pack is in it if at least one player has it on. Before anybody is in the
## world (guards placed as a level is built), those who are about to be.
func shared_packs_off() -> Array:
	var lists: Array = players.values().filter(func(p: Player) -> bool: return not p.waiting).map(
		func(p: Player) -> Array: return p.packs_off)
	if lists.is_empty() and lobby:
		lists = lobby.members.keys().map(func(peer: int) -> Array: return lobby.packs_of(peer))
	if lists.is_empty():
		return []
	return lists[0].filter(func(id: String) -> bool: return lists.all(func(off: Array) -> bool: return id in off))


## Players taking part in the run, living or dead, but not late joiners who only watch: what the run's
## difficulty and the boss fight scale with.
func run_player_count() -> int:
	var n := 0
	for p: Player in players.values():
		if not p.waiting:
			n += 1
	return n


func alive_player_count() -> int:
	var n := 0
	for p: Player in players.values():
		if p.alive:
			n += 1
	return n


## enemy_spawn_near..enemy_spawn_far metres (rules) off a random living player, inside the level and if possible where
## no living player sees it (SpawnSight). After enemy_spawn_tries spots that would all be seen, the first dry one of them.
func pick_enemy_spawn_point() -> Variant:
	var targets := alive_player_targets()
	if targets.is_empty():
		return null
	var center: Vector3 = targets[rng.randi() % targets.size()][1]
	var p := center
	var fallback: Variant = null
	var near := Dials.of("enemy_spawn_near")
	var far := maxf(Dials.of("enemy_spawn_far"), near)
	var tries := int(Dials.of("enemy_spawn_tries"))
	# Under a vault most spots are rock and over a void most are nothing: more tries, and only open ones count.
	var vaulted := not level.vault.is_empty()
	var holed := level.layout.has_abyss()
	if vaulted or holed:
		tries *= 4
	for attempt in tries:
		var angle := rng.randf() * TAU
		var dist := rng.randf_range(near, far)
		p = level.clamp_inside(center + Vector3(cos(angle), 0.0, sin(angle)) * dist)
		if vaulted and (level.room(p.x, p.z) < Level.HEADROOM or not level.is_open(p.x, p.z)):
			continue
		if holed and not (level.layout.is_firm(p.x, p.z, Level.EDGE_CLEAR) and level.is_open(p.x, p.z)):
			continue
		p.y = level.height_at(p.x, p.z) + 2.0
		p = level.under_roof(p, 2.0)
		# Ground enemies must not appear in the water: another spot.
		if level.is_water(p.x, p.z, 0.6):
			continue
		# A spot the level's edge pulled closer than that is never preferred.
		if SpawnSight.hidden(self, p, near):
			return p
		if fallback == null:
			fallback = p
	# With nothing open found round them under a vault or over a void, none this time.
	if vaulted or holed:
		return fallback
	return p if fallback == null else fallback


## Server: `p` has dropped under the void's line (LevelGenerator.Layout.abyss). They stand again where they last had
## firm ground under their feet, else where players come in, and pay a share of their full health, which never kills
## (hook player.swallowed: the place and the share). Nothing hurts who holds the boss point (Evacuation): one who took
## the place in the air over the void is set down at the point and pays nothing.
func swallow(p: Player) -> void:
	var holds: bool = evacuation.holding.has(p.peer_id)
	var to := p.firm_at if p.firm_level == level.get_instance_id() else level.player_spawn_point(rng)
	if holds:
		to = evacuation.hold_at
	var ctx := {"world": self, "player": {"kind": "player", "id": p.peer_id}, "position": p.position,
		"to": level.firm_near(to), "share": 0.0 if holds else SWALLOW_SHARE}
	Hooks.emit("player.swallowed", ctx)
	if p.alive and not holds:
		var price := float(p.stats["max_health"]) * clampf(float(ctx.share), 0.0, 1.0)
		p.hp = maxf(p.hp - price, minf(p.hp, 1.0))
		p.motor["invuln_time"] = maxf(float(p.motor["invuln_time"]), SWALLOW_GRACE)
	# Whatever carried it over the edge is over.
	p.motor["burst_time"] = 0.0
	p.motor["burst_wait"] = 0.0
	p.motor["burst_vel"] = Vector3.ZERO
	p.motor["slide_vel"] = Vector3.ZERO
	p.motor["slide_push"] = 0.0
	p.motor["carry"] = false
	p.motor["cap_time"] = 0.0
	p.teleport(ctx.to)


## Test switch (--test-effects): every effect in turn, on players and on enemies near them.
func _apply_test_effects(delta: float) -> void:
	_test_effect_timer -= delta
	var defs := Effects.defs()
	if _test_effect_timer > 0.0 or defs.is_empty():
		return
	_test_effect_timer = 1.0
	var turn := int(run_time)
	# --test-effects=all: the worst case for performance, every enemy burning and slowed.
	if Net.arg("test-effects") == "all":
		for i in enemies.size:
			for id in ["burn", "slow"]:
				Effects.apply(self, {"kind": "none", "id": 0}, {"kind": "enemy", "id": i}, id)
	for p: Player in players.values():
		var me := {"kind": "player", "id": p.peer_id}
		Effects.apply(self, {"kind": "none", "id": 0}, me, defs[turn % defs.size()].id)
		var near := enemies.nearest(p.position, 40.0, defs.size())
		for k in near.size():
			Effects.apply(self, me, {"kind": "enemy", "id": near[k]}, defs[(turn + k) % defs.size()].id)


## Test switch (--revive-after): the first living player counts as the reviver.
func _revive_dead(delta: float) -> void:
	for p: Player in players.values():
		if p.alive:
			_dead_time.erase(p.peer_id)
			continue
		_dead_time[p.peer_id] = float(_dead_time.get(p.peer_id, 0.0)) + delta
		if _dead_time[p.peer_id] < _revive_after:
			continue
		var targets := alive_player_targets()
		var by := {"kind": "none"} if targets.is_empty() else {"kind": "player", "id": targets[0][0]}
		revive_player({"kind": "player", "id": p.peer_id}, by)


## Test switch (--test-barrier=amount[:type]): players get this barrier when they join, enemies
## when they spawn; it lasts a minute.
func _give_test_barrier(body: Dictionary) -> void:
	if not Net.has_arg("test-barrier"):
		return
	var spec := Net.arg("test-barrier")
	Barriers.add(self, body, float(spec.get_slice(":", 0)), spec.get_slice(":", 1) if ":" in spec else "any", 60.0)


# --- Sides (EnemySides) ------------------------------------------------------

## Server: a new enemy that fights for the players, of `owner` (a player or enemy reference, {} for none), which it
## follows and whose kills its are. Its slot, or -1: no room left (rule "ally_max"), no such enemy, or a boss.
## options: "items" {id: count}, "health_mult" (default: as the difficulty has it), "elite" (EliteDef id).
func spawn_ally(def_id: String, position: Vector3, owner: Dictionary = {}, options: Dictionary = {}) -> int:
	return enemies.sides.spawn_ally(def_id, position, owner, options)


## Server: how enemies see a body (a player, or an enemy as a decoy). data: {"hidden": bool: nobody goes for it,
## "weight": float: how much more it draws than others (2: from twice as far)}; {} takes back what `source` said.
## Sources add up: hidden if any says so, weights multiply. Cleared with the level and a new run.
func set_targeting(target: Dictionary, data: Dictionary, source: String) -> bool:
	return enemies.sides.set_targeting(target, data, source)


## Which enemies took a side ([slot, generation, side, owner]): on every change, and to a player who joins.
@rpc("authority", "reliable")
func _s_sides(records: Array) -> void:
	enemy_view.set_sides(records)


# --- References to bodies (see Combat) ---------------------------------------

## A body reference as one int, to remember who caused an effect.
func encode_ref(r: Dictionary) -> int:
	match r.get("kind", "none"):
		"player":
			return r.id
		"enemy":
			return -(int(r.id) + enemies.gen[r.id] * 65536 + 1)
		"entity":
			return Entities.code_of(r.id)
	return 0


func decode_ref(code: int) -> Dictionary:
	if code > 0:
		return {"kind": "player", "id": code}
	if code <= -Entities.REF_BASE:
		if entities.list.has(Entities.id_of(code)):
			return Entities.ref(Entities.id_of(code))
	elif code < 0:
		var v := -code - 1
		var slot := v % 65536
		# The slot may hold another enemy by now.
		if slot < enemies.size and enemies.gen[slot] == v / 65536:
			return {"kind": "enemy", "id": slot}
	return {"kind": "none", "id": 0}


## Nothing can hurt it now: a dash, a scene, the way off the planet; an entity without health.
func ref_invulnerable(r: Dictionary) -> bool:
	if r.kind == "entity":
		return float(entities.info(r.id).get("max_health", 0.0)) <= 0.0
	if r.kind != "player":
		return false
	var p: Player = players.get(r.id)
	return p != null and (p.god or float(p.motor["invuln_time"]) > 0.0
		or (evacuation != null and (evacuation.saved.has(r.id) or evacuation.holding.has(r.id)))
		or (scenes != null and scenes.shields(r.id)))


## Armor added (or removed) by status effects.
func ref_effect_armor(r: Dictionary) -> float:
	if r.kind == "player":
		return (players[r.id] as Player).armor_from_effects()
	return 0.0 if r.kind == "entity" else enemies.fx_armor[r.id]


## Physical resistance added (or removed) by status effects, percentage points.
func ref_effect_resist(r: Dictionary) -> float:
	if r.kind == "player":
		return (players[r.id] as Player).resist_from_effects()
	return 0.0 if r.kind == "entity" else enemies.fx_resist[r.id]


## The same against magic.
func ref_effect_magic_resist(r: Dictionary) -> float:
	if r.kind == "player":
		return (players[r.id] as Player).magic_resist_from_effects()
	return 0.0 if r.kind == "entity" else enemies.fx_magic_resist[r.id]


func take_dot_number() -> bool:
	_dot_numbers += 1
	return _dot_numbers <= Effects.MAX_DOT_NUMBERS


func ref_alive(r: Dictionary) -> bool:
	if r.is_empty() or r.kind == "none":
		return false
	if r.kind == "player":
		var p: Player = players.get(r.id)
		return p != null and p.alive
	if r.kind == "entity":
		return entities.alive(r.id)
	return r.id < enemies.size and enemies.alive[r.id] == 1


func ref_stats(r: Dictionary) -> Dictionary:
	if r.is_empty() or r.kind == "none" or r.kind == "entity":
		return {}
	if r.kind == "player":
		var p: Player = players.get(r.id)
		return p.stats if p else {}
	return enemies.stats[r.id] if r.id < enemies.size else {}


func ref_pos(r: Dictionary) -> Vector3:
	if r.kind == "player":
		var p: Player = players.get(r.id)
		return p.middle() if p else Vector3.ZERO
	if r.kind == "entity":
		return entities.center_of(r.id)
	return enemies.center_of(r.id)


## Where a body aims from and which way: {"origin": Vector3, "dir": Vector3 (unit length)}.
## A player aims with the crosshair (during AbilityDef.use: as in the input frame that used it);
## an enemy looks the way it faces (during AbilityDef.use: at its target).
func ref_aim(r: Dictionary) -> Dictionary:
	if r.kind == "player":
		var p: Player = players.get(r.id)
		if p:
			return {"origin": p.eye(), "dir": PlayerMotor.aim_dir(p.yaw, p.pitch)}
	elif r.kind == "enemy" and r.id < enemies.size:
		return {"origin": enemies.center_of(r.id), "dir": enemy_attacks.aim_of(r.id)}
	elif r.kind == "entity" and entities.list.has(r.id):
		return {"origin": entities.center_of(r.id), "dir": Vector3.FORWARD.rotated(Vector3.UP, entities.list[r.id].yaw)}
	return {"origin": Vector3.ZERO, "dir": Vector3.FORWARD}


## The ground an ability with a zone goes off on (AbilityDef.zone): under what the body aims at, past the enemies, no
## farther than `reach` metres. The same on the server and on the client that shows the circle.
func zone_point(r: Dictionary, reach: float) -> Vector3:
	var aim := ref_aim(r)
	var end: Vector3 = aim.origin + (aim.dir as Vector3) * reach
	# Against the level alone, not with aim_ray: a client has neither EnemyWorld nor LagCompensation.
	var seen := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(aim.origin, end, 1))
	# A little back, to come down in front of a wall and not in it.
	var over: Vector3 = (end if seen.is_empty() else seen.position) - (aim.dir as Vector3) * 0.3
	var down := PhysicsRayQueryParameters3D.create(over, over + Vector3.DOWN * ZONE_DROP, 1)
	var ground := get_world_3d().direct_space_state.intersect_ray(down)
	return ground.position if not ground.is_empty() else Vector3(over.x, level.height_at(over.x, over.z), over.z)


## First thing along a ray, level or enemy, within `max_range`:
## {"position": Vector3, "distance": float, "enemy": slot or -1, "hit": bool (false: nothing in range)}.
## Enemies count where the shooting player sees them (LagCompensation): `shooter`, a player reference, or by
## default whoever's ability is running. wide: metres beside an enemy that still count as a hit, if the ray meets
## none (EnemyWorld.raycast).
func aim_ray(origin: Vector3, dir: Vector3, max_range: float, shooter: Dictionary = {}, wide := 0.0) -> Dictionary:
	dir = dir.normalized()
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * max_range, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var dist := max_range if hit.is_empty() else origin.distance_to(hit.position)
	var peer: int = shooter.id if shooter.get("kind") == "player" else lag_comp.shooter
	# An enemy shoots past the others, and out of its own body.
	var e := [] if shooter.get("kind") in ["enemy", "entity"] else enemies.raycast(origin, dir, dist, lag_comp.seen_by(peer), wide)
	if not e.is_empty():
		dist = float(e[1])
	return {"position": origin + dir * dist, "distance": dist, "enemy": int(e[0]) if not e.is_empty() else -1,
		"hit": not hit.is_empty() or not e.is_empty()}


## Item copies held by a body: what item effects use to scale themselves.
## stat: of an inborn item, the level one number of it stands at (StatLevels) in place of its copies.
func ref_stacks(r: Dictionary, item_id: String, stat: String = "") -> int:
	if r.is_empty() or r.kind == "none" or r.kind == "entity":
		return 0
	if r.kind == "player":
		var p: Player = players.get(r.id)
		if p == null or not p.items.has(item_id):
			return 0
		return p.item_level(item_id, stat)
	return int(enemies.items[r.id].get(item_id, 0)) if r.id < enemies.size else 0


## Server: an item in the hands of a body as its own triggers get it (ItemTriggers.Trigger), made for an ability that
## wants to deal, heal, show, look round and keep notes the way they do. level: 0 for as many copies as the body has.
func ref_trigger(r: Dictionary, item_id: String, level: int = 0) -> ItemTriggers.Trigger:
	var t := ItemTriggers.Trigger.new()
	t.world = self
	t.triggers = item_triggers
	t.owner = r
	t.item = Content.items[item_id]
	t.stacks = maxi(level if level > 0 else ref_stacks(r, item_id), 1)
	t.position = ref_pos(r)
	return t


## Which of an inborn item and its variations (ItemDef.variant_of) a body has: its id, "" for none of them. For code that
## asks for the ability whatever a shard of a dead star has made of it.
func ref_variation(r: Dictionary, root: String) -> String:
	if r.is_empty() or r.kind == "none" or r.kind == "entity":
		return ""
	if r.kind == "player":
		var p: Player = players.get(r.id)
		return p.variation_of(root) if p else ""
	return root if r.id < enemies.size and enemies.items[r.id].has(root) else ""


## The level of an ability in the hands of this body: the copies of the items that grant it, at least 1. What an
## ability's `use` is told as its stacks, for code that has only the body.
func ref_level(r: Dictionary, ability: String, stat: String = "") -> int:
	if r.kind == "player":
		var p: Player = players.get(r.id)
		return p.level_of(ability, stat) if p else 1
	return maxi(int(Abilities.owned(enemies.items[r.id]).get(ability, 1)), 1) if r.kind == "enemy" and r.id < enemies.size else 1


## The level of one stat of an ability for a `use` that was told `level`: the same unless levels of the caster raised
## one number alone.
func stat_level(caster: Dictionary, ability: String, stat: String, level: int) -> int:
	var p: Player = players.get(caster.get("id")) if caster.get("kind") == "player" else null
	return level if p == null or p.raised.is_empty() else p.level_of(ability, stat)


## Returns true if this damage killed the target.
func ref_apply_damage(r: Dictionary, amount: float) -> bool:
	if r.kind == "player":
		var p: Player = players[r.id]
		p.hp -= amount
		counters.player_damage_taken += amount
		if invulnerable:
			p.hp = maxf(p.hp, 1.0)
		return p.hp <= 0.0
	if r.kind == "entity":
		return entities.apply_damage(r.id, amount)
	enemies.hp[r.id] -= amount
	return enemies.hp[r.id] <= 0.0


func ref_max_health(r: Dictionary) -> float:
	if r.kind == "player":
		return float((players[r.id] as Player).stats["max_health"])
	if r.kind == "entity":
		return float(entities.info(r.id).get("max_health", 0.0))
	return enemies.max_hp[r.id]


## source and reason ("heal", "regen", "lifesteal", a mod's own) are what "heal.before" is told; it may change the amount.
func ref_heal(r: Dictionary, amount: float, source: Dictionary = {}, reason := "heal") -> void:
	# Heals are for one's own.
	if teams.withholds(source, r):
		return
	if Hooks.has_handlers("heal.before"):
		amount = builds.gain("heal.before", r, source, reason, amount)
	# Not what comes back by itself every tick: the items have nothing to say to it.
	if reason != "regen" and item_triggers:
		amount = item_triggers.healed(r, source, reason, amount)
	if r.kind == "player":
		var p: Player = players[r.id]
		p.hp = minf(p.hp + amount, p.stats["max_health"])
	elif r.kind == "entity":
		if entities.list.has(r.id):
			entities.heal(r.id, amount)
	else:
		enemies.hp[r.id] = minf(enemies.hp[r.id] + amount, enemies.max_hp[r.id])


## source and reason ("restore", "regen", a mod's own) are what "mana.before" is told.
func restore_mana(r: Dictionary, amount: float, source: Dictionary = {}, reason := "restore") -> void:
	var p: Player = players.get(r.id) if r.get("kind") == "player" else null
	if p:
		if Hooks.has_handlers("mana.before"):
			amount = builds.gain("mana.before", r, source, reason, amount)
		p.mana = minf(p.mana + amount, p.stats["max_mana"])


func on_killed(attacker: Dictionary, target: Dictionary, ctx: Dictionary) -> void:
	if target.kind == "entity":
		entities.died(target.id, attacker)
	elif target.kind == "enemy":
		var sides := enemies.sides
		if sides.is_ally(target.id):
			sides.ally_died(attacker, target.id)
			return
		var def: EnemyDef = enemies.defs[enemies.etype[target.id]]
		var at := enemies.center_of(target.id)
		# Enemies fighting among themselves pay nobody; an ally's kill counts for its owner.
		var plain: bool = sides.sided == 0 and attacker.kind != "entity"
		var pays := plain or not sides.infight(attacker, target.id)
		var killer := attacker if plain else sides.credit(attacker)
		var tags: Dictionary = ctx.get("tags", {})
		if killer != attacker or attacker.kind == "entity":
			tags = tags.merged({"entity" if attacker.kind == "entity" else "ally": attacker.id})
		var was_boss := boss_fight.is_boss(target.id)
		var elite := enemies.elite_of(target.id)
		if pays:
			counters.kills += 1
			# One the waves or an alarm sent brings less experience the bigger the crowd; its gold is not cut by it.
			var paced: bool = enemies.paced.has(target.id)
			var share := director.wave_pay() if paced else 1.0
			var worth := def.gold * (elite.gold_mult if elite else 1.0) * pow(difficulty, Dials.of("kill_gold_exponent")) \
				* (director.wave_gold_pay() if paced else 1.0)
			_share_gold(worth, Vector3.INF, teams.of_body(killer))
			experience.killed(def, elite, teams.of_body(killer), share)
		Hooks.emit("enemy.killed", {"world": self, "attacker": killer, "enemy": target.id,
			"def_id": def.id, "tags": tags, "position": at, "elite": elite.id if elite else ""})
		enemies.kill(target.id)
		# No hit marker for what an ally did: the player struck no blow.
		push_event(["kill", at, def.id, attacker.id if attacker.kind == "player" else 0, target.id,
			enemies.gen[target.id]])
		if was_boss:
			boss_fight.defeated(target.id)
	else:
		var p: Player = players[target.id]
		var dying := {"world": self, "player": target, "attacker": attacker, "hp": 1.0, "cancel": false}
		if Hooks.emit("player.dying", dying).cancel:
			p.hp = clampf(dying.hp, 1.0, maxf(p.stats["max_health"], 1.0))
			return
		# The other player who brought them down, if one did; a minion's kill counts for its owner.
		var by: Dictionary = enemies.sides.credit(attacker)
		var killer: Player = players.get(by.id) if by.kind == "player" and by.id != target.id else null
		var suffered := {}
		if killer:
			for e: int in p.effects:
				suffered[Effects.defs()[e].id] = int(p.effects[e][1])
		p.alive = false
		p.hp = 0.0
		p.effects.clear()
		p.clear_barriers()
		evacuation.let_go(p)  # before the hook: a handler may revive the player at once
		# Announced before the hook: a handler may revive the player at once.
		push_event(["died", p.player_name, killer.player_name, teams.team_of(p.peer_id), teams.team_of(killer.peer_id)]
			if killer else ["died", p.player_name])
		print("[server] %s died" % p.player_name)
		Hooks.emit("player.died", {"world": self, "player": target, "attacker": attacker})
		if killer:
			var how: Dictionary = ctx.get("tags", {})
			if by != attacker:
				how = how.merged({"entity" if attacker.kind == "entity" else "ally": attacker.id})
			Hooks.emit("player.killed", {"world": self, "player": target, "attacker": by, "tags": how,
				"effects": suffered})
		_end_run_if_nobody_alive()
		if not p.alive and not run_over:
			spectators.started(p, "died")


## Brings a dead player back into the running match: next to `by` if that is a player, otherwise at a
## spawn point; `in_place`: where its body lies. `target` and `by` are body references. Without `health_fraction` the
## rule "revive_health" gives it. Returns false if there is nobody to revive or the run is over.
func revive_player(target: Dictionary, by: Dictionary = {"kind": "none"}, health_fraction := -1.0,
		in_place := false) -> bool:
	if run_over or target.get("kind") != "player":
		return false
	var p: Player = players.get(target.id)
	if p == null or p.alive:
		return false
	p.alive = true
	p.waiting = false
	p.revive_progress = 0.0
	p.reset_status()
	# reset_status() forgot the abilities: this gives back the ones the items grant.
	p.recompute_stats()
	if health_fraction < 0.0:
		health_fraction = Dials.of("revive_health")
	p.hp = clampf(p.stats["max_health"] * health_fraction, 1.0, p.stats["max_health"])
	var reviver: Player = players.get(by.id) if by.get("kind") == "player" else null
	if in_place:
		p.teleport(p.position)
	elif reviver:
		p.teleport(reviver.position)
		# A step to the side that stops at walls.
		p.move_and_collide(Basis(Vector3.UP, reviver.yaw) * Vector3.RIGHT * REVIVE_DISTANCE)
	else:
		_place_new(p, "respawn", level.player_spawn_point(rng))
	respawns.revived(p)
	Hooks.emit("player.revived", {"world": self, "player": target, "by": by})
	push_event(["revived", p.player_name])
	print("[server] %s revived" % p.player_name)
	return true


## What `amount` of plain gold paid by a kill, a container, a camp or an altar brings the party: times the rule
## "gold_pay_start", the pay step of the planet (MapObjects.pay_step) and the dial "gold".
func gold_paid(amount: float) -> float:
	return amount * Dials.of("gold_pay_start") * objects.pay_step() * Dials.of("gold")


## Currency is personal but every kill pays all living players equally. from: where it was paid, if that is to be
## seen (a container, a camp): those paid are told their share. team: the team that earned it, which alone is paid
## (rule "team_gold"); "": everybody.
func _share_gold(amount: float, from: Vector3 = Vector3.INF, team: String = "") -> void:
	if team != "" and Dials.of("team_gold") < 0.5:
		team = ""
	if Hooks.has_handlers("gold.share"):
		var ctx := {"world": self, "amount": amount, "team": team}
		Hooks.emit("gold.share", ctx)
		amount = maxf(float(ctx.amount), 0.0)
	var alive_players: Array = players.values().filter(func(p: Player) -> bool:
		return p.alive and (team == "" or teams.team_of(p.peer_id) == team))
	var share := gold_paid(amount) / maxi(alive_players.size(), 1)
	for p: Player in alive_players:
		p.gold += share
	if from.is_finite() and share > 0.0 and not alive_players.is_empty():
		announce_gain("", from, share, alive_players.map(func(p: Player) -> int: return p.peer_id))


## Server: every client is told what `p` has bought, for the prices shown to them and to whoever watches them.
func send_bought(p: Player) -> void:
	for rp in ready_peers:
		if _reachable(rp):
			_s_bought.rpc_id(rp, p.peer_id, p.bought)


## Server: tells a player what their leftover gold became (GoldExchange).
func tell_gold_exchange(p: Player, gold: int, xp: int) -> void:
	if gold > 0 and ready_peers.has(p.peer_id) and _reachable(p.peer_id):
		_s_gold_exchange.rpc_id(p.peer_id, gold, xp)


## Server: the players `peers` were each paid `amount` of `currency` ("" gold) by what stands at `from`; their
## clients show it flying to them (Fx "gain").
func announce_gain(currency: String, from: Vector3, amount: float, peers: Array) -> void:
	last_gain = [currency, from, amount, peers]
	push_event(["gain", currency, from, amount, peers])


## Server: the player becomes `character_id` (an unknown id: the default character) with its starting
## items and nothing else, besides the ones every character gets from the game (ItemDef.innate). keep_items: what it
## has collected stays, only what the old character came with is swapped for the new one's, and it keeps its share
## of health. Every client is told.
func set_character(p: Player, character_id: String, keep_items := false) -> void:
	builds.set_character(p, character_id, keep_items)


## Server: what a mod's `source` adds to the stats of a player or an enemy on top of its items ({stat id: value}),
## until the next run or until it is set anew; an empty dictionary takes it away. The body keeps its share of health.
## False if there is no such body.
func set_modifier(ref: Dictionary, source: String, stats: Dictionary) -> bool:
	return builds.set_modifier(ref, source, stats)


## Server: gives a player copies of an item and returns how many it took: none, or fewer, if the item's max_copies or
## characters or the hook "item.before_take" say so.
func give_item(p: Player, item_id: String, count: int = 1) -> int:
	if not Content.items.has(item_id):
		push_warning("[items] no item '%s' to give: a mod may have removed it" % item_id)
		return 0
	var n: int = builds.terms(p, item_id, count, "give").count
	if n > 0:
		builds.add(p, item_id, n)
	return n


## Server: why a player could not be given this item now, a translation key; "" if it could.
func take_refusal(p: Player, item_id: String, count: int = 1) -> String:
	return builds.terms(p, item_id, count, "check").why


## Server: hands copies of an item from one player to another; false, and nothing changed, if it cannot be. It is
## not a find: "item.picked" is not emitted, "item.passed" is.
func pass_item(from: Player, to: Player, item_id: String, count: int = 1) -> bool:
	if from == null or to == null or from == to or not Content.items.has(item_id) or count < 1 \
			or int(from.items.get(item_id, 0)) < count:
		return false
	if Teams.apart(teams.team_of(from.peer_id), teams.team_of(to.peer_id)) and Dials.of("team_items") > 0.5:
		return false
	var allowed := builds.terms(to, item_id, count, "pass")
	count = mini(count, allowed.count)
	if count < 1 or not take_item(from, item_id, count):
		builds.tell(to, allowed.why)
		return false
	var before := to.items.duplicate()
	to.items[item_id] = int(to.items.get(item_id, 0)) + count
	to.recompute_stats()
	for rp in ready_peers:
		_s_player_items.rpc_id(rp, to.peer_id, to.items, to.raised)
	builds.changed(to, before)
	Hooks.emit("item.passed", {"world": self, "from": {"kind": "player", "id": from.peer_id},
		"to": {"kind": "player", "id": to.peer_id}, "item": item_id, "count": count})
	return true


## Server: takes copies of an item away from a player; false if they do not have so many.
func take_item(p: Player, item_id: String, count: int = 1) -> bool:
	var have := int(p.items.get(item_id, 0))
	if count < 1 or have < count:
		return false
	var health := p.hp
	var before := p.items.duplicate()
	if have == count:
		p.items.erase(item_id)
	else:
		p.items[item_id] = have - count
	p.recompute_stats()
	p.hp = minf(health, float(p.stats["max_health"]))
	for rp in ready_peers:
		_s_player_items.rpc_id(rp, p.peer_id, p.items, p.raised)
	builds.changed(p, before)
	return true


## Server: enemies in front of the player (where it looks, level) within `reach` metres and
## `half_angle` degrees to either side, where that player sees them (LagCompensation).
func melee_targets(p: Player, reach: float, half_angle: float) -> Array:
	var origin := p.position + Vector3(0.0, 0.9 * p.size_scale(), 0.0)
	reach *= p.growth()
	# A blow that sweeps the front also breaks what can be broken there.
	objects.strike_cone(p, reach, half_angle)
	return enemies.in_cone(origin, PlayerMotor.aim_dir(p.yaw, 0.0), reach, cos(deg_to_rad(half_angle)),
		lag_comp.seen_by(p.peer_id))


## Server: what a player's melee blow reaches, as body references: enemies (melee_targets), and with friendly
## fire the other players.
func melee_bodies(p: Player, reach: float, half_angle: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in melee_targets(p, reach, half_angle):
		out.append({"kind": "enemy", "id": i})
	out.append_array(FriendlyFire.in_cone(self, p, reach * p.growth(), half_angle))
	if entities.targetable > 0:
		out.append_array(entities.in_cone(p.position + Vector3(0.0, 0.9 * p.size_scale(), 0.0),
			PlayerMotor.aim_dir(p.yaw, 0.0), reach * p.growth(), half_angle, EnemySides.PLAYERS, not friendly_fire,
			teams.team_of(p.peer_id)))
	return out


## Server: aim_ray for the shot of `shooter`, with "body": what it hits (an enemy, an entity of another side, with
## friendly fire another player, or {"kind": "none"}).
func shot_ray(shooter: Dictionary, origin: Vector3, dir: Vector3, max_range: float, wide := 0.0) -> Dictionary:
	dir = dir.normalized()
	var best := _body_ray(shooter, origin, dir, max_range, wide)
	if entities.targetable == 0:
		return best
	var kind: String = shooter.get("kind", "")
	# A solid one has stopped the ray already, at its own side.
	var limit: float = best.distance + (0.1 if best.body.kind == "none" else 0.0)
	var found := entities.on_ray(origin, dir, limit, enemies.sides.team_of(shooter),
		not (kind == "player" and friendly_fire), int(shooter.id) if kind == "entity" else 0, teams.of_body(shooter))
	if found.is_empty():
		return best
	return {"position": origin + dir * float(found.distance), "distance": found.distance, "enemy": -1, "hit": true,
		"body": Entities.ref(found.id)}


func _body_ray(shooter: Dictionary, origin: Vector3, dir: Vector3, max_range: float, wide: float) -> Dictionary:
	var other: bool = shooter.get("kind") in ["enemy", "entity"]
	var hit := aim_ray(origin, dir, max_range, shooter if other else {}, wide)
	# An ally's shot passes the players of its own by; an enemy's also stops in an enemy of another side.
	var player := FriendlyFire.on_ray(self, shooter, origin, dir, hit.distance)
	if shooter.get("kind") == "entity" or (shooter.get("kind") == "enemy" and enemies.sides.sided > 0):
		var foe := enemies.sides.on_ray(enemies.sides.team_of(shooter),
			int(shooter.id) if shooter.kind == "enemy" else -1, origin, dir, float(player.get("distance", hit.distance)),
			teams.of_body(shooter))
		if not foe.is_empty():
			return {"position": origin + dir * float(foe.distance), "distance": foe.distance, "enemy": foe.slot,
				"hit": true, "body": {"kind": "enemy", "id": foe.slot}}
	if not player.is_empty():
		return {"position": origin + dir * float(player.distance), "distance": player.distance, "enemy": -1,
			"hit": true, "body": player.body}
	hit["body"] = {"kind": "enemy", "id": hit.enemy} if hit.enemy >= 0 else {"kind": "none", "id": 0}
	return hit


## Server: the slots lightning runs on through from `from`, up to `jumps` of them: each time the nearest enemy within
## `reach` metres that no wall hides. Nobody twice, and nobody in `skip`.
func chain_targets(from: Vector3, reach: float, jumps: int, skip: Array = []) -> Array[int]:
	var out: Array[int] = []
	for k in jumps:
		var next := -1
		for i in enemies.nearest(from, reach, CHAIN_TRIES, skip + out):
			var to := enemies.center_of(i)
			if _level_ray_end(from, from.direction_to(to), from.distance_to(to)).distance_to(to) < 0.1:
				next = i
				break
		if next < 0:
			break
		out.append(next)
		from = enemies.center_of(next)
	return out


## Server: chain_targets for a chain that also runs through hostile players (teams): body references. `skip` holds
## body references too; `shooter` is whose chain it is.
func chain_bodies(shooter: Dictionary, from: Vector3, reach: float, jumps: int, skip: Array = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not teams.active:
		var slots: Array = []
		for body: Dictionary in skip:
			if body.kind == "enemy":
				slots.append(body.id)
		for i in chain_targets(from, reach, jumps, slots):
			out.append({"kind": "enemy", "id": i})
		return out
	for k in jumps:
		var near: Array = []
		for i in enemies.nearest(from, reach, enemies.size, [], true):
			near.append([enemies.center_of(i), {"kind": "enemy", "id": i}])
		for p: Player in players.values():
			if p.alive and p.middle().distance_to(from) <= reach:
				near.append([p.middle(), {"kind": "player", "id": p.peer_id}])
		near.sort_custom(func(a: Array, b: Array) -> bool:
			return from.distance_squared_to(a[0]) < from.distance_squared_to(b[0]))
		var next: Array = []
		for found: Array in near:
			var body: Dictionary = found[1]
			if body not in skip and body not in out and teams.hostile(shooter, body) \
					and _level_ray_end(from, from.direction_to(found[0]), from.distance_to(found[0])).distance_to(found[0]) < 0.1:
				next = found
				break
		if next.is_empty():
			break
		out.append(next[1])
		from = next[0]
	return out


## Whether the attacks of body `a` go for body `b` and reach it: players of different teams and their minions, enemies
## and players, allies and enemies; players of no team only with friendly fire. On a client: between players, and a
## player and the enemies it sees.
func hostile(a: Dictionary, b: Dictionary) -> bool:
	return teams.hostile(a, b)


## The team (ModApi.team) of a player, "" for none.
func team_of(peer: int) -> String:
	return teams.team_of(peer)


## The peers of a team who are in the match.
func team_members(id: String) -> Array[int]:
	return teams.members(id)


## Server: puts a player into a team, "" into none. False without such a player or team.
func set_team(peer: int, team_id: String) -> bool:
	return teams.set_team(peer, team_id)


## Server: brings a dead player back after `options.delay` seconds of match time (0: at once) with `options.health`
## (share, 1), at `options.position` or a spawn point; the player sees the countdown. False if there is nobody to bring
## back.
func respawn(target: Dictionary, options: Dictionary = {}) -> bool:
	return respawns.respawn(target, options)


## Client: takes the input from the game under `id` until release_input, a new level, the end of the run or a mod
## reload. what: {"move", "look", "actions", "cursor"} (InputCapture).
func capture_input(id: String, what: Dictionary) -> void:
	if not is_server:
		InputCapture.take(id, what)


func release_input(id: String) -> void:
	InputCapture.release(id)


## Server: `source` holds the match still, or lets it go; `reason_key` is shown to the players (PauseHolds).
func set_pause(source: String, on: bool, reason_key: String = "") -> bool:
	return pause_holds.set_hold(source, on, reason_key)


## Plays a cutscene or a dialogue (Scenes) and returns its id, 0 if nobody sees it. who: everybody by default.
func play_scene(steps: Array, who: Variant = null, options: Dictionary = {}) -> int:
	return scenes.play(steps, who, options)


## Ends a scene, or every one with 0.
func stop_scene(id: int = 0) -> void:
	scenes.stop(id)


## The host's peer id, 0 on a server that has none.
func host_peer() -> int:
	if lobby:
		return lobby.host_peer()
	var there := get_node_or_null("../Lobby") as Lobby
	return there.host_peer() if there else 0


## Server: runs `fn` after `seconds` of match time. Waits while paused; a new run drops it.
func after(seconds: float, fn: Callable) -> void:
	_delayed.append([seconds, fn, lag_comp.shooter if lag_comp else 0])


func _run_delayed(delta: float) -> void:
	if _delayed.is_empty():
		return
	var due: Array[Array] = []
	for i in range(_delayed.size() - 1, -1, -1):
		_delayed[i][0] -= delta
		if _delayed[i][0] <= 0.0:
			due.push_front(_delayed[i])
			_delayed.remove_at(i)
	for entry in due:
		var fn: Callable = entry[1]
		if not fn.is_valid():
			continue  # whose it was is gone: an ability about to go off again, its player left
		# A blow that lands later is still checked against what its player sees by then.
		lag_comp.shooter = entry[2]
		fn.call()
	lag_comp.shooter = 0


## The interact key: a fallen teammate in reach (held, see Revival), the boss point, the nearer of a pickup and a map
## object, or the way off the planet.
func player_interact(p: Player) -> void:
	if Revival.nearest(self, p) or boss_fight.try_activate(p):
		return
	var pickup := pickups.nearest(p.position)
	var object := objects.nearest(p.position)
	var own := Interact.pick(self, p, pickup, object)
	if not own.is_empty():
		Interact.use(self, p, own)
	elif not pickup.is_empty() and (object.is_empty()
			or p.position.distance_squared_to(pickup.pos) <= p.position.distance_squared_to(object.pos)):
		pickups.take(p, pickup)
	elif not object.is_empty():
		objects.use(p, object)
	elif not flight.on():
		evacuation.try_leave(p)


## For mods: ends the run (a finale of their own, after cancelling "finale.start"). `winners`: a team id, or peer ids,
## when only some have won: the run counts as won for them and as lost for everybody else.
func finish_run(won: bool, winners: Variant = null) -> void:
	if is_server and not run_over:
		_end_run(won, teams.winners(winners))


## For mods: goes on to another level at the next tick, in the same run: players keep their items, gold and health, the
## clock and the difficulty go on, enemies, objects, pickups and World.after calls are gone. `wanted` may hold "seed",
## "stage", "planet" (PlanetDef id) and "data" (plain values, for "level.rules" and "level.changed"); by default it is the next stage.
func change_level(wanted: Dictionary = {}) -> void:
	if is_server and not run_over:
		stages.request(wanted)


## Which level is played (Stages.info), on the server and on clients.
func level_info() -> Dictionary:
	return stages.info if is_server else _level_info


## The run is won or lost: players get the summary and vote for the next one. Once per run.
func _end_run(won: bool, won_by: Dictionary = {}) -> void:
	if run_over or Hooks.emit("run.ending", {"world": self, "won": won, "cancel": false,
			"winners": won_by.get("peers"), "team": won_by.get("team", "")}).cancel:
		return
	run_over = true
	keeper.remove()
	if won:
		journey.clear_planet()
	scenes.clear()
	pause_holds.forget()
	# A boss may die while the match is paused: the end screen is no place for a pause.
	if paused:
		paused = false
		resume_in = 0.0
		_send_pause(ready_peers.keys())
	run_summary = teams.sum_up(stats.summary(won), won_by)
	restart_vote.begin(_restart_timeout)
	print("[server] run over (won=%s) at %.0fs" % [won, run_time])
	# Lost to nobody: the enemies turn away (with winners among the players the fight was theirs, not the enemies').
	if not won and not won_by.has("peers"):
		_enemies_leaving = EnemyLeaving.new(self)
	_send_run_records(true, won)
	for rp in ready_peers:
		if _reachable(rp):
			_s_run_over.rpc_id(rp, _summary_for(rp))
	_send_restart_votes()
	Hooks.emit("run.ended", {"world": self, "won": won, "time": run_time, "winners": won_by.get("peers"),
		"team": won_by.get("team", "")})


## The end of the run as `peer` is told it: with winners, "won" says whether it is one of them.
func _summary_for(peer: int) -> Dictionary:
	if not run_summary.has("winners"):
		return run_summary
	var out := run_summary.duplicate()
	out.won = peer in run_summary.winners
	return out


## Each player's own part of the run, for its profile.
func _send_run_records(over: bool, won: bool) -> void:
	for rp: int in ready_peers:
		var winners: Variant = run_summary.get("winners")
		var record := stats.record_for(rp, over, won if winners == null else rp in winners)
		if not record.is_empty() and _reachable(rp):
			_s_run_record.rpc_id(rp, record)


func _send_restart_votes() -> void:
	var peers := ready_peers.keys()
	for rp: int in peers:
		if _reachable(rp):
			_s_restart_votes.rpc_id(rp, restart_vote.count(peers), peers.size(), restart_vote.time_left)


## A player wants the next run, or (`to_lobby`) the lobby before it.
func restart_requested(peer: int, to_lobby: bool = false) -> void:
	if not run_over or not ready_peers.has(peer):
		return
	restart_vote.add(peer, to_lobby)
	_send_restart_votes()


## Server settings from the lobby or the server's configuration.
func apply_settings(settings: MatchSettings) -> void:
	var had_camps := GameModeDef.now().director
	GameModeDef.select(settings.mode)
	# A mode that says whether players hurt each other has the last word over the lobby's switch.
	var mode_fire: Variant = GameModeDef.now().friendly_fire
	friendly_fire = settings.friendly_fire if mode_fire == null else bool(mode_fire)
	RunOptions.select(settings.run_options())
	if is_server and had_camps != GameModeDef.now().director:
		objects.spawn()
		camps.plan()
		objects.fill()
	director.max_enemies = maxi(settings.max_enemies, director.bench_enemies)


## Server: the match is left for the lobby. Players go (they enter anew) and everything starts over.
func remove_players() -> void:
	for p: Player in players.values():
		replicator.forget(p.peer_id)
		p.queue_free()
	players.clear()
	ready_peers.clear()
	events.clear()
	_dead_time.clear()
	pause_holds.forget()
	respawns.clear()
	paused = false
	resume_in = 0.0
	awaiting_players = false
	_reset_run(false)


## Everything of this level that does not belong in the next one, or in the next run.
func _clear_level() -> void:
	scenes.clear()
	flight.reset()
	enemies.clear()
	projectiles.clear()
	thrown.clear()
	barrier_pulse.clear()
	enemy_attacks.clear()
	enemy_roles.clear()
	enemies.sides.clear_targeting()
	if camps:
		camps.clear()
	boss_fight.reset()
	objectives.clear()
	currencies.clear(false)
	pickups.clear()
	solids.clear()
	platforms.clear()
	entities.clear()
	_delayed.clear()
	revival.clear()
	director.level_cleared()


## Server: replaces the level (Stages.begin) and puts everybody into it. `prep`: its ground, made beforehand. `spread`:
## over many frames, so that the server does not stop for it: await it. Otherwise it is all done on return.
func enter_level(info: Dictionary, prep: LevelPrep = null, spread: bool = false) -> void:
	_clear_level()
	await _replace_level(info, prep, spread)
	enemies.level_changed()
	boss_fight.level_changed()
	objects.spawn()
	camps.plan()
	objects.fill()
	for p: Player in players.values():
		# Also gives back what lies about in the old level: a thrown spear.
		p.reset_status()
		p.recompute_stats()
		respawns.place(p, "level", level.player_spawn_point(rng))
	entities.carry()
	for state: Dictionary in saved_players.values():
		state.position = level.player_spawn_point(rng)
		state.velocity = Vector3.ZERO


func _replace_level(info: Dictionary, prep: LevelPrep = null, spread: bool = false) -> void:
	# At once: two levels must not share the physics space, nor the viewport. `level` stays the old one until the new
	# one is complete: it is asked for heights and the like in every frame.
	var old := level
	remove_child(old)
	var next := Level.new()
	next.name = "Level"
	add_child(next)
	var drawn := not is_server and not is_bot
	if drawn:
		loading_screen.follow(next)
	await next.build(info.seed, drawn, info, drawn or spread, prep)
	level = next
	Perf.step("client: old level freed")
	old.queue_free()


## Server: what a peer that has built the level needs to know of it.
func send_level_state(peer: int) -> void:
	limit_timeout(peer)
	solids.send_to(peer)
	platforms.send_to(peer)
	entities.send_to(peer)
	_s_objects.rpc_id(peer, objects.pack())
	_s_pickups.rpc_id(peer, pickups.pack())
	boss_fight.send_to(peer)
	evacuation.send_to(peer)
	flight.send_to(peer)
	objectives.send_to(peer)
	send_weather(peer)
	currencies.send_to(peer)
	enemies.sides.send_to(peer)
	_s_alarms.rpc_id(peer, director.alarms.raised)
	_s_camps.rpc_id(peer, camps.pack())
	looks.send_to(peer)


## Server: everybody has built the level.
func level_ready() -> void:
	for rp: int in ready_peers:
		if _reachable(rp):
			_s_level_ready.rpc_id(rp)
			looks.send_to(rp)  # what was put on this level while it was being built
	if paused:
		_send_pause(ready_peers.keys())


## `choose`: the next run begins at once, on the level picked for it; otherwise the lobby picks it.
func _reset_run(choose: bool = true) -> void:
	run_over = false
	_run_begun = false
	pause_holds.release_all()
	pause_holds.player_paused = false
	pause_holds.awaited.clear()
	run_time = 0.0
	lifesteal_room.clear()
	difficulty = 1.0
	difficulty_floor = 1.0
	growth_ahead = 0.0
	Dials.new_run()
	if new_seeds:
		run_seed = randi()
	if level and level.weather:
		level.weather.called = {}
	_clear_level()
	if looks:
		looks.clear()
	entities.clear(false)
	stages.forget_request()
	journey.reset()
	keeper.forget_run()
	# State saved from the previous run must not come back into this one.
	saved_players.clear()
	currencies.clear(true)
	stats.clear()
	run_summary = {}
	_enemies_leaving = null
	_record_wait = RECORD_EVERY
	director.alarms.reset()
	objects.spawn()
	if is_server:
		camps.plan()
		objects.fill()
	builds.new_run()
	respawns.clear()
	teams.new_run()
	for p: Player in players.values():
		p.reset_status()
		p.own_size = 1.0
		p.own_time = 1.0
		set_character(p, builds.next_run_character(p))
		p.alive = true
		p.waiting = false
		p.gold = 0.0
		p.bought = {}
		send_bought(p)
		p.hp = p.stats["max_health"]
		p.mana = p.stats["max_mana"]
		# A new run: a saved one's packs ended with it (saved_players is empty by now).
		if lobby and lobby.members.has(p.peer_id):
			p.packs_off = lobby.packs_of(p.peer_id).duplicate()
		respawns.place(p, "start", level.player_spawn_point(rng))
	objects.fill()
	experience.new_run()
	variations.new_run()
	spectators.reset()
	for rp in ready_peers:
		if not _reachable(rp):
			continue
		_s_new_run.rpc_id(rp)
		if players.has(rp):
			_send_packs(players[rp])
		solids.send_to(rp)
		platforms.send_to(rp)
		entities.send_to(rp)
		_s_objects.rpc_id(rp, objects.pack())
		_s_pickups.rpc_id(rp, pickups.pack())
		_s_camps.rpc_id(rp, camps.pack())
		for p: Player in players.values():
			_s_player_items.rpc_id(rp, p.peer_id, p.items, p.raised)
	print("[server] new run")
	if choose:
		var next := stages.choose("run")
		if not stages.is_current(next):
			stages.begin(next)


# === RPC: client -> server ===================================================

## A client has built level `n` and looks at it before it enters: what stands there.
@rpc("any_peer", "reliable")
func _c_look(n: int) -> void:
	if not is_server:
		return
	var peer := multiplayer.get_remote_sender_id()
	# While the server's own level is not there yet, there is nothing of it to show.
	if Net.accepted_peers.has(peer) and not players.has(peer) and n == int(stages.info.n) and not stages.preparing():
		_s_dials.rpc_id(peer, Dials.state())
		solids.send_to(peer)
		platforms.send_to(peer)
		entities.send_to(peer)
		_s_objects.rpc_id(peer, objects.pack())
		_s_pickups.rpc_id(peer, pickups.pack())


## character: the CharacterDef id the player picked. n: the level it has built (Stages.info).
@rpc("any_peer", "reliable")
func _c_ready(character: String, n: int) -> void:
	if is_server:
		_ready_from(multiplayer.get_remote_sender_id(), character, n)


func _ready_from(peer: int, character: String, n: int) -> void:
	if players.has(peer):
		stages.built(peer, n)
		return
	if not Net.accepted_peers.has(peer) or players.has(peer) or (lobby and lobby.open):
		return
	# It was quicker than the server: it enters once there is somewhere to enter.
	if stages.preparing() and n == int(stages.info.n):
		stages.hold(_ready_from.bind(peer, character, n))
		return
	if n != int(stages.info.n):
		# The match went on to another level while this one was being built.
		allow_loading(peer)
		_s_level.rpc_id(peer, stages.info)
		return
	var pname: String = Net.accepted_peers[peer]
	limit_timeout(peer)
	if lobby:
		lobby.set_character(peer, character)
	awaiting_players = false
	_s_dials.rpc_id(peer, Dials.state())
	for p: Player in players.values():
		_s_spawn_player.rpc_id(peer, p.peer_id, p.player_name, p.items, p.position, p.yaw, p.pitch, p.character, p.raised)
	solids.send_to(peer)
	platforms.send_to(peer)
	entities.send_to(peer)
	_s_objects.rpc_id(peer, objects.pack())
	_s_pickups.rpc_id(peer, pickups.pack())
	boss_fight.send_to(peer)
	evacuation.send_to(peer)
	flight.send_to(peer)
	enemies.sides.send_to(peer)
	_s_alarms.rpc_id(peer, director.alarms.raised)
	_s_camps.rpc_id(peer, camps.pack())
	ready_peers[peer] = true
	var returning := saved_players.has(pname)
	var np := _join_player(peer, pname, character)
	teams.send_to(peer)
	for rp in ready_peers:
		if _reachable(rp):
			_s_spawn_player.rpc_id(rp, np.peer_id, np.player_name, np.items, np.position, np.yaw, np.pitch,
				np.character, np.raised)
	_send_packs(np)
	for q: Player in players.values():
		if q != np and not q.bought.is_empty():
			_s_bought.rpc_id(peer, q.peer_id, q.bought)
	if not np.bought.is_empty():
		send_bought(np)
	builds.entered(peer, np)
	experience.entered(np)
	variations.entered(np)
	objectives.send_to(peer)
	currencies.send_to(peer)
	looks.send_to(peer)
	respawns.send_to(peer)
	send_weather(peer)
	entered.emit()
	print("[server] %s entered the world (%d players)" % [pname, players.size()])
	# Test switch (--test-items=id:count,id): starting items.
	for entry in Net.arg("test-items", "").split(",", false):
		var item_id := entry.get_slice(":", 0)
		if Content.items.has(item_id):
			give_item(np, item_id, maxi(int(entry.get_slice(":", 1)), 1))
	_give_test_barrier({"kind": "player", "id": np.peer_id})
	boss_fight.player_entered()
	Hooks.emit("player.joined", {"world": self, "player": {"kind": "player", "id": np.peer_id}, "name": pname,
		"returning": returning})
	if run_over:
		# Who was not here as it ended gets the results at once.
		_s_run_over.rpc_id(peer, _summary_for(peer).merged({"late": true}))
		_send_restart_votes()
	elif paused:
		_send_pause([peer])
	else:
		_end_run_if_nobody_alive()


func limit_timeout(peer: int) -> void:
	_set_timeout(peer, PEER_TIMEOUT_MIN_MS, PEER_TIMEOUT_MAX_MS)


## The peer is about to build its level; limit_timeout() holds again once it enters the world.
func allow_loading(peer: int) -> void:
	_set_timeout(peer, LOADING_TIMEOUT_MS, LOADING_TIMEOUT_MS)


func _set_timeout(peer: int, least: int, most: int) -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet and peer in multiplayer.get_peers():
		enet.get_peer(peer).set_timeout(32, least, most)


## The player of a peer that enters: new, or with what it left behind in this run. A new one who comes
## late watches (Spectators).
func _join_player(peer: int, pname: String, character: String) -> Player:
	var np := _create_player(peer, pname, false, level.player_spawn_point(rng))
	set_character(np, builds.joining(character, saved_players.get(pname, {})))
	# Chosen in the lobby or on joining; one who left this run gets back what they had (restore_state).
	if lobby:
		np.packs_off = lobby.packs_of(peer).duplicate()
	np.hp = np.stats["max_health"]
	np.mana = np.stats["max_mana"]
	var returning := saved_players.has(pname)
	if returning:
		var before := np.items.duplicate()
		np.restore_state(saved_players[pname])
		builds.changed(np, before)
		_came_back(np)
		saved_players.erase(pname)
		# The character they left as may not be the one picked now.
		unlocks.send_skins()
		print("[server] restored %s: hp=%.0f mana=%.0f gold=%.0f items=%s at %s" % [
			pname, np.hp, np.mana, np.gold, np.items, np.position])
	teams.entered(peer, pname)
	# A larger group finds more chests.
	objects.fill()
	spectators.entered(np, returning)
	if np.alive:
		_place_new(np, "joined" if _run_begun else "start", np.position)
	if pause_holds.came_back(pname) and paused and resume_in <= 0.0 and not run_over:
		print("[server] everyone cut off is back, resuming in %ds" % RESUME_COUNTDOWN)
		_count_down(pname)
	return np


## Server: a player appears at `position`, or, between two planets, aboard the ship.
func _place_new(p: Player, reason: String, position: Vector3) -> void:
	if flight.on():
		flight.board(p, reason)
	else:
		respawns.place(p, reason, position)


## Whether the players are aboard the ship between two planets, on both sides.
func in_flight() -> bool:
	return flight.on() if is_server else flight_view != null and flight_view.on()


## Client: the planet is not to be heard: the party is aboard the ship, between planets or on the way home, or the
## next planet does not stand yet. A mod that plays a sound of the planet of its own can ask this.
func planet_left() -> bool:
	return in_flight() or loading_level or (ending != null and ending.aboard())


## Server: what was on the body a player left with, or belonged to it, is theirs again under the new peer id.
func _came_back(np: Player) -> void:
	var left: Dictionary = saved_players[np.player_name]
	for look_id: String in left.get("looks", []):
		set_look({"kind": "player", "id": np.peer_id}, look_id)
	if left.has("peer"):
		enemies.sides.owner_returned(int(left.peer), np.peer_id)
		evacuation.came_back(int(left.peer), np.peer_id)
	# Whoever left holding a place holds it still, if it is still there to hold.
	np.motor["holding"] = evacuation.holding.has(np.peer_id)


@rpc("any_peer", "reliable")
func _c_watch(target: int) -> void:
	if not is_server:
		return
	var p: Player = players.get(multiplayer.get_remote_sender_id())
	if p:
		spectators.watch(p, target)


@rpc("any_peer", "reliable")
func _c_pause(want_paused: bool) -> void:
	if not is_server:
		return
	var p: Player = players.get(multiplayer.get_remote_sender_id())
	if p == null or run_over:
		return
	# The wanted state rather than a toggle: two players pressing at once do not cancel out.
	if want_paused:
		if not paused or resume_in > 0.0 or not pause_holds.player_paused and pause_holds.holding():
			_pause(p.player_name, false)
	elif paused and resume_in <= 0.0:
		var held := pause_holds.holding() and not pause_holds.player_paused
		pause_holds.lift(p.peer_id)
		if held or not paused:
			return
		_count_down(p.player_name)
		print("[server] %s unpaused, resuming in %ds" % [p.player_name, RESUME_COUNTDOWN])


@rpc("any_peer", "reliable")
func _c_restart(to_lobby: bool) -> void:
	if is_server:
		restart_requested(multiplayer.get_remote_sender_id(), to_lobby)


## A row of an object's panel of choices has been picked (TradePanel).
func request_choice(id: int, key: Variant) -> void:
	_c_object_choose.rpc_id(1, id, key)


@rpc("any_peer", "reliable")
func _c_object_choose(id: int, key: Variant) -> void:
	if is_server:
		objects.choose(players.get(multiplayer.get_remote_sender_id()), id, key)


## The panel of an object has been closed (TradePanel).
func tell_panel_closed(id: int) -> void:
	if multiplayer.has_multiplayer_peer() and not is_server:
		_c_object_leave.rpc_id(1, id)


@rpc("any_peer", "reliable")
func _c_object_leave(id: int) -> void:
	if is_server:
		objects.leave(players.get(multiplayer.get_remote_sender_id()), id)


@rpc("any_peer", "reliable")
func _c_drop(item_id: String) -> void:
	if is_server:
		pickups.drop(players.get(multiplayer.get_remote_sender_id()), item_id)


@rpc("any_peer", "unreliable_ordered")
func _c_input(frames: Array) -> void:
	if not is_server:
		return
	var p: Player = players.get(multiplayer.get_remote_sender_id())
	if p:
		p.receive_input(frames)


func send_input(frames: Array) -> void:
	net_sim.send(func() -> void:
		if multiplayer.multiplayer_peer:
			_c_input.rpc_id(1, frames))


# === RPC: server -> client ===================================================

@rpc("authority", "reliable")
func _s_spawn_player(peer_id: int, pname: String, p_items: Dictionary, pos: Vector3,
		p_yaw: float, p_pitch: float, character: String, p_raised: Dictionary = {}) -> void:
	if players.has(peer_id):
		return
	var local := peer_id == multiplayer.get_unique_id()
	var p := _create_player(peer_id, pname, local, pos, character)
	p.items = p_items
	p.raised = p_raised
	p.recompute_stats()
	# The owner sends its own view direction, so it has to start from the restored one.
	p.yaw = p_yaw
	p.pitch = p_pitch
	if local or local_player:  # those who were here before are just here
		p.arrive()
	if local:
		local_player = p
		if _entrance:
			p.camera_rig.come_from(_entrance.camera)
			_entrance.queue_free()  # his own camera is the current one now
			_entrance = null
		if hud:
			hud.visible = true
			hud.refresh_items()
			_warm_up(p.visual)
	elif hud:
		hud.toast(tr("HUD_PLAYER_JOINED") % pname)
		Sfx.play("toast")


## Once a match, before the hero is there: what would freeze the game at its first use. Null if it has been done.
func _warm_up(hero: Node3D) -> EffectWarmup:
	if _warmed_up:
		return null
	_warmed_up = true
	var warmup := EffectWarmup.new()
	warmup.setup(self, hero)
	add_child(warmup)
	return warmup


## Server: tells a player which packs of cards they play with: their own panels go by it, and in a saved run it may not
## be what their game has chosen.
func _send_packs(p: Player) -> void:
	if _reachable(p.peer_id):
		_s_packs.rpc_id(p.peer_id, p.packs_off)


@rpc("authority", "reliable")
func _s_packs(packs_off: Array) -> void:
	if local_player:
		local_player.packs_off = packs_off


@rpc("authority", "reliable")
func _s_despawn_player(peer_id: int, pname: String) -> void:
	var p: Player = players.get(peer_id)
	if p:
		players.erase(peer_id)
		p.queue_free()
	if hud:
		hud.toast(tr("HUD_PLAYER_LEFT") % pname)
		Sfx.play("toast")


@rpc("authority", "reliable")
func _s_bought(peer_id: int, p_bought: Dictionary) -> void:
	var p: Player = players.get(peer_id)
	if p:
		p.bought = p_bought


@rpc("authority", "reliable")
func _s_gold_exchange(gold: int, xp: int) -> void:
	if hud:
		hud.show_gold_exchange(gold, xp)


@rpc("authority", "reliable")
func _s_player_items(peer_id: int, p_items: Dictionary, p_raised: Dictionary = {}) -> void:
	var p: Player = players.get(peer_id)
	if p == null:
		return
	for id: String in p_raised:
		for stat: String in p_raised[id]:
			if int(p_raised[id][stat]) > int(p.raised.get(id, {}).get(stat, 0)):
				p.last_raised[id] = [int(p_items.get(id, 0)), stat, int(p_raised[id][stat]) - int(p.raised.get(id, {}).get(stat, 0))]
	p.raised = p_raised
	p.items = p_items
	p.recompute_stats()
	if p == local_player and hud:
		hud.refresh_items()


@rpc("authority", "reliable")
func _s_objects(list: Array) -> void:
	if not list.is_empty() and list == _shown_objects:
		_shown_objects = []
		return
	_shown_objects = list if _entrance else []
	Perf.step("client: map objects")
	objects.apply(list, not is_bot)


## The camps of the level (Camps.pack).
@rpc("authority", "reliable")
func _s_camps(entries: Array) -> void:
	if camp_view:
		camp_view.set_all(entries)


## Server: everybody is told which alarms are up.
func tell_alarms() -> void:
	for rp: int in ready_peers:
		if _reachable(rp):
			_s_alarms.rpc_id(rp, director.alarms.raised)


## The alarms up already, for one who joins or comes to a new level.
@rpc("authority", "reliable")
func _s_alarms(ids: Array) -> void:
	if alarm_view:
		for id: String in ids:
			alarm_view.raise(id, true)


@rpc("authority", "reliable")
func _s_object_panel(id: int) -> void:
	# Nothing to show it on (a bot): whoever is not behind a panel is not safe there either.
	if TradePanel.open(self, id) == null:
		tell_panel_closed(id)


@rpc("authority", "reliable")
func _s_object_used(id: int) -> void:
	objects.mark_used(id)


@rpc("authority", "reliable")
func _s_object_state(id: int, tries: int, wins: int, state: Dictionary) -> void:
	objects.apply_state(id, tries, wins, state)


@rpc("authority", "reliable")
func _s_object_added(entry: Array) -> void:
	objects.apply_added(entry, not is_bot)


@rpc("authority", "reliable")
func _s_object_removed(id: int) -> void:
	objects.apply_removed(id)


@rpc("authority", "reliable")
func _s_object_moved(id: int, from: Vector3, to: Vector3, seconds: float) -> void:
	objects.apply_move(id, from, to, seconds)


@rpc("authority", "reliable")
func _s_object_note(id: int, key: String, values: Array) -> void:
	objects.show_note(id, key, values)


@rpc("authority", "reliable")
func _s_pickups(list: Array) -> void:
	if not list.is_empty() and list == _shown_pickups:
		_shown_pickups = []
		return
	_shown_pickups = list if _entrance else []
	Perf.step("client: map pickups")
	pickups.apply(list, not is_bot)


@rpc("authority", "reliable")
func _s_pickup_added(id: int, item_id: String, pos: Vector3) -> void:
	pickups.add(id, item_id, pos, not is_bot)
	Sfx.play_at("item_drop", pos)


## An opened container throws out an item: it flies from the container to pos, where it lands.
@rpc("authority", "reliable")
func _s_pickup_launched(id: int, item_id: String, from: Vector3, pos: Vector3) -> void:
	pickups.add(id, item_id, pos, not is_bot, from)


@rpc("authority", "reliable")
func _s_pickup_removed(id: int) -> void:
	pickups.remove(id)


@rpc("authority", "reliable")
func _s_run_over(summary: Dictionary) -> void:
	scenes.clear()
	InputCapture.clear()
	run_over = true
	run_summary = summary
	print("[client] run over, won=%s players=%d" % [summary.won, summary.players.size()])
	for entry: Dictionary in summary.players:
		print("[client] summary %s: kills=%d damage=%d taken=%d deaths=%d items=%s best=%s killer=%s" % [entry.name,
			entry.kills, entry.damage, entry.taken, entry.deaths, entry["items"], entry.best, entry.killer])
	if hud:
		RunEnding.present(self, summary)
	if is_bot:
		if Net.has_arg("bot-to-lobby"):
			request_lobby()
		else:
			request_restart()
	# With an ending the sound of the result comes with the results (RunEnding).
	if ending == null:
		Music.play_ending(summary.won)


## This player's own record of the run (RunStats.record_for).
@rpc("authority", "reliable")
func _s_run_record(record: Dictionary) -> void:
	run_record = record
	if record.get("over", false) or Profile.would_earn(record):
		Profile.record_run(record)
	# A toast now would be spent under the ending that is about to start: RunEnding tells of it with the results.
	if hud and not record.get("over", false):
		Achievements.toast_fresh(hud)


## Left before the end, or the server is gone: what is known of the run still counts.
func _exit_tree() -> void:
	cores.stop()
	if ending:
		ending.dismiss()
	InputCapture.clear()
	LevelPrep.drop_all()
	LevelTextures.finish_ahead()
	if ModMessages.world == self:
		ModMessages.world = null
		Dials.restore()
		RunOptions.forget()
	# Left while the next level was being built: the last one is out of the tree.
	if level and level.get_parent() == null:
		level.queue_free()
	if not is_server:
		MatchClock.set_stopped(false)
	if not is_server and not run_record.is_empty():
		Profile.record_run(run_record)


@rpc("authority", "reliable")
func _s_restart_votes(ready: int, total: int, time_left: float) -> void:
	if hud:
		hud.set_restart_votes(ready, total, time_left)


@rpc("authority", "reliable")
func _s_dials(state: Dictionary) -> void:
	Dials.take_state(state)
	_dials_changed()


@rpc("authority", "reliable")
func _s_new_run() -> void:
	if not run_record.is_empty():
		Profile.record_run(run_record)
		run_record = {}
	InputCapture.clear()
	scenes.clear()
	Achievements.start_run()
	run_over = false
	run_summary = {}
	run_time = 0.0
	if looks:
		looks.clear()
	if level and level.weather:
		level.weather.called = {}
	print("[client] new run")
	if ending:
		ending.dismiss()
	for p: Player in players.values():
		p.arrive()
	if hud:
		hud.hide_run_summary()
	if alarm_view:
		alarm_view.reset()
	if camp_view:
		camp_view.reset()
	Hooks.emit("client.run_started", {"world": self, "joined": false})


## Build this level (Stages.info) and say so.
@rpc("authority", "reliable")
func _s_level(info: Dictionary) -> void:
	print("[client] next level: stage %d, seed %d" % [info.stage, info.seed])
	_set_timeout(1, LOADING_TIMEOUT_MS, LOADING_TIMEOUT_MS)
	_next_level = info
	_next_level_in = 3
	loading_level = true
	_ready_after_build = false
	_set_stopped(true)
	if not is_bot:
		_show_loading(info)


## Client: covers the picture until the level is built and the match goes on, or the entrance has loaded all (_uncover).
func _show_loading(info: Dictionary) -> void:
	Perf.step("client: loading screen")
	if loading_screen:
		loading_screen.queue_free()
	loading_screen = LoadingScreen.new()
	add_child(loading_screen)
	if not loading_level:
		loading_screen.follow(level)
	var loading := Hooks.emit("client.loading", {"world": self, "screen": loading_screen, "stage": info.get("stage", 0),
		"planet": info.get("planet", ""), "data": info.get("data", {}), "work_ms": LoadBudget.DEFAULT_MS})
	LoadBudget.work_ms = clampf(float(loading.work_ms), 1.0, 100.0)
	if is_bot:
		return
	if _prep_views == null:
		_prep_views = MatchPrep.new()
		add_child(_prep_views)
		_prep_views.for_match(info, Net.arg("character"))
	else:
		_prep_views.for_level(info, enemy_view)


## Client: what the loading screen, if there is one, says is being done.
func _say_loading(key: String) -> void:
	if loading_screen:
		loading_screen.say(key)


## Client, behind the loading screen: lets a frame be drawn if this one has worked long enough.
func _breathe() -> void:
	if LoadBudget.spent():
		Perf.step()
		await _next_frame()


## Client, while the views are made: as _breathe, and those made so far (the children from `first` on) hold still
## until all of them are there.
func _between_views(first: int) -> void:
	if LoadBudget.spent():
		for view: Node in get_children().slice(first):
			view.process_mode = Node.PROCESS_MODE_DISABLED
		Perf.step()
		await _next_frame()


## Client: until what the views are made of is there.
func _views_ready() -> void:
	while _prep_views and not _prep_views.done:
		Perf.step()
		await _next_frame()


## Client: a frame goes by. A match left while it loads is about to be freed, and nothing of it may go on (Level).
func _next_frame() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	while not is_inside_tree():
		await tree.process_frame


## Client: the level is there to be seen: the loading screen goes, and the planet is named.
func _uncover() -> void:
	if loading_screen and not loading_level:
		Perf.step("client: uncover")
		loading_screen.finish()
		loading_screen = null
		PlanetTitle.announce(self)


func _build_next_level() -> void:
	scenes.clear()
	platforms.clear()
	InputCapture.clear()
	_building = true
	_set_stopped(true)
	# The terminal it was open on is left behind with its level.
	var trade := hud.get_node_or_null("TradePanel") as TradePanel if hud else null
	if trade:
		trade.close()
	# Another one may be named while this one is built.
	Perf.step("client: clear the old level")
	var next := _next_level
	GameModeDef.select(next.mode)
	RunOptions.select(next.get("options", {}))
	_level_n = next.n
	await _replace_level(next)
	_say_loading("LOADING_ENEMIES")
	await _views_ready()
	_building = false
	_level_info = next
	Perf.step("client: enemy view on the new level")
	enemy_view.level_changed(level)
	if looks:
		looks.enemies.clear()
	Perf.step("client: other views on the new level")
	if feel:
		feel.clear()
	evacuation_view.level_changed()
	flight_view.level_changed()
	if projectile_view:
		projectile_view.level_changed(level)
		thrown_view.level_changed()
		beam_view.level_changed()
	if tracks:
		tracks.clear()
	Perf.step("client: level changed hooks")
	Hooks.emit("client.level_changed", {"world": self, "stage": next.stage, "planet": next.planet,
		"data": next.data})
	_c_ready.rpc_id(1, Net.arg("character"), _level_n)
	if _ready_after_build:
		_s_level_ready()
	else:
		_say_loading("LOADING_WAIT")


@rpc("authority", "reliable")
func _s_level_ready() -> void:
	if not loading_level:
		return
	if _building or _next_level_in > 0:  # the others did not wait for this client
		_ready_after_build = true
		return
	print("[client] the match goes on")
	_set_timeout(1, SERVER_TIMEOUT_MIN_MS, SERVER_TIMEOUT_MAX_MS)
	loading_level = false
	_set_stopped(false)


## The way off the planet (Evacuation.state()); on join and on every change.
@rpc("authority", "reliable")
func _s_evacuation(state: Dictionary) -> void:
	if state.get("stage", "") == "leaving" and Journey.goes_on(_level_info):
		LevelPrep.expect(Stages.after(_level_info))
	evacuation_view.apply(state)
	RunEnding.foresee(self, evacuation_view.state)


## The flight to the next planet (ShipFlight.state()); on join and on every change.
@rpc("authority", "reliable")
func _s_flight(state: Dictionary) -> void:
	flight_view.apply(state)


## The currents at `feet`, m/s: whatever the attacks under way carry a body with.
func current_at(feet: Vector3) -> Vector3:
	if is_server:
		return enemy_attacks.current_at(feet)
	return boss_view.current_at(feet) if boss_view else Vector3.ZERO


## Server: whether chests and the like may give this card: not locked, or somebody in the match has earned it. A
## client does not know and takes every card for open.
func item_open(id: String) -> bool:
	return unlocks == null or unlocks.allows_item(id)


## The evacuation as this side knows it (Evacuation.state), stage "none" while there is none.
func evacuation_state() -> Dictionary:
	return evacuation.state() if is_server else evacuation_view.state


## Server: brings the weather `id` (WeatherDef) over the level, turning into it over WeatherClock.CHANGE seconds, and
## keeps it until another call, the next level or the next run. "" gives the level back its own weather. False: there is
## no such weather, or nothing to let go.
func set_weather(id: String) -> bool:
	if not is_server or level == null or level.weather == null:
		return false
	if id != "" and not Content.weathers.has(id):
		return false
	if id == "" and str(level.weather.called.get("weather", "")) == "":
		return false
	if id != "" and str(level.weather.called.get("weather", "")) == id:
		return true
	var call := {"weather": id, "before": level.weather.at(run_time).weather, "since": run_time}
	level.weather.called = call
	for rp: int in ready_peers:
		if _reachable(rp):
			_s_weather.rpc_id(rp, call)
	return true


## A player who joins (or comes back) gets the weather as it was called.
func send_weather(peer: int) -> void:
	if level.weather and not level.weather.called.is_empty():
		_s_weather.rpc_id(peer, level.weather.called)


@rpc("authority", "reliable")
func _s_weather(call: Dictionary) -> void:
	if level.weather:
		level.weather.called = call


## Server: the sea of a level with a tide goes to `height` (metres, the flat ground is 0) over `seconds` and stays
## there until it is called elsewhere or let go. False: this level has no tide.
func call_tide(height: float, seconds: float = 6.0) -> bool:
	return _call_sea({"height": height, "seconds": seconds, "release": false})


## Server: the called sea goes back to its own clock over `seconds`. False: nobody had called it.
func release_tide(seconds: float = 8.0) -> bool:
	if level.tide == null or level.tide.called.is_empty() or level.tide.called.release:
		return false
	return _call_sea({"height": 0.0, "seconds": seconds, "release": true})


func _call_sea(call: Dictionary) -> bool:
	if level.tide == null:
		return false
	level.tide.advance(run_time)
	call.from = level.tide.height
	call.since = run_time
	level.tide.answer(call)
	for rp: int in ready_peers:
		if _reachable(rp):
			_s_tide.rpc_id(rp, call)
	return true


## A player who joins (or comes back) gets the sea as it was called.
func send_tide(peer: int) -> void:
	if level.tide and not level.tide.called.is_empty():
		_s_tide.rpc_id(peer, level.tide.called)


@rpc("authority", "reliable")
func _s_tide(call: Dictionary) -> void:
	if level.tide:
		level.tide.answer(call)


## The boss point and the fight (BossFight.state()); on join and on every change.
@rpc("authority", "reliable")
func _s_boss(state: Dictionary) -> void:
	boss_view.apply(state)


@rpc("authority", "reliable")
func _s_telegraph(telegraph: Dictionary) -> void:
	boss_view.add_telegraph(telegraph)


@rpc("authority", "reliable")
func _s_telegraph_end(ids: Array, struck: Array) -> void:
	boss_view.end_telegraphs(ids, struck)


@rpc("authority", "reliable")
func _s_pause(p_paused: bool, by: String, disconnect: bool, countdown: float) -> void:
	if p_paused != paused:
		Sfx.play("pause")
	elif countdown > 0.0:
		Sfx.play("countdown_tick")
	# Nothing moves in a half-built level, whoever ends the pause.
	_set_stopped(p_paused or _building)
	pause_by = by
	pause_disconnect = disconnect
	resume_in = countdown
	print("[client] %s" % ("resumed" if not paused else "resuming in %ds (%s)" % [countdown, by] if countdown > 0.0
		else "paused (%s%s)" % [by, " disconnected" if disconnect else ""]))


func _set_stopped(stopped: bool) -> void:
	paused = stopped
	if not is_bot:
		MatchClock.set_stopped(paused)
	enemy_view.set_paused(paused)
	if projectile_view:
		projectile_view.paused = paused
		thrown_view.paused = paused
	if paused and local_player:
		local_player.stop_prediction()


@rpc("authority", "unreliable_ordered")
func _s_snapshot(_tick: int, p_run_time: float, p_difficulty: float, pl: PackedByteArray) -> void:
	net_sim.send(_apply_snapshot.bind(p_run_time, p_difficulty, PlayerFeed.unpack(pl)))


## Unordered: EnemyView sorts out late packets itself, slot by slot.
@rpc("authority", "unreliable")
func _s_enemies(snapshot_tick: int, packet: PackedByteArray) -> void:
	net_sim.send(func() -> void: enemy_view.push(packet, snapshot_tick, Time.get_ticks_msec() / 1000.0))


@rpc("authority", "unreliable")
func _s_events(packed: PackedByteArray) -> void:
	net_sim.send(func() -> void:
		for e: Array in EventPack.unpack(packed):
			_client_event(e))


func _apply_snapshot(p_run_time: float, p_difficulty: float, pl: Array) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	run_time = p_run_time
	difficulty = p_difficulty
	for s: Array in pl:
		var p: Player = players.get(s[0])
		if p:
			var was_alive := p.alive
			p.on_snapshot(s, now)
			if not was_alive and p.alive:
				p.teleport(s[1])


func _client_event(e: Array) -> void:
	# Mods see every event, their own kinds too; checked first, as there can be hundreds a second.
	if Hooks.has_handlers("client.event"):
		if Hooks.emit("client.event", {"world": self, "kind": e[0], "args": e.slice(1), "cancel": false}).cancel:
			return
	var me := multiplayer.get_unique_id()
	match e[0]:
		"camp":
			if camp_view:
				camp_view.cleared(e[1])
		"alarm":
			if alarm_view:
				alarm_view.raise(e[1], e[2])
		"bosshp":
			boss_view.set_health(e[1], e[2], e[3] if e.size() > 3 else 0)
		"bosssfx":
			Sfx.play_at(e[1], e[2])
		"dmg":
			# Damage over time keeps the effect tint instead of flashing.
			if e[5] >= 0 and e[6] != "dot":
				if Settings.values.hit_flash:
					var type: DamageTypeDef = Content.damage_types.get(e[6])
					enemy_view.flash(e[5], type.flash if type else DamageTypeDef.FLASH)
				enemy_view.hurt(e[5])
				if feel:
					feel.hurt(e)
			if not is_bot and (e[4] == me or e[5] == -1) and Settings.values.damage_numbers:
				Fx.damage_number(_fx_root, e[1], e[2], e[3], e[5] == -1, e[6])
			if e[6] != "dot":
				# The local player's own hit, on an enemy or (friendly fire) on a teammate.
				if hud and e[4] == me and not (e.size() > 7 and e[7] == me):
					hud.hit_marker.show_mark(HitMarker.Kind.CRIT if e[3] > 0 else HitMarker.Kind.HIT)
				if e[4] == me and e[5] != -1:
					if e[3] > 0:
						Sfx.play("hit_crit")
					elif Time.get_ticks_msec() >= _hits_heard_until:
						Sfx.play("hit")
				elif e.size() > 7 and e[7] == me and e[2] > 0.0:
					Sfx.play("hurt")
				if e.size() > 7 and e[2] > 0.0 and players.has(e[7]):
					(players[e[7]] as Player).play_hurt(e[2])
		"kill":
			var killed: EnemyDef = Content.enemies.get(e[2]) if e.size() > 2 else null
			if killed and killed.death_sound != "":
				Sfx.play_at(killed.death_sound, e[1])
			if enemy_view and e.size() > 5:
				enemy_view.die(e[4], e[5], feel.killed(e[4], e[3]) if feel else {})
			if soundscape:
				soundscape.heard_kill()
			# Also a kill by the player's fire or other damage over time.
			if hud and e.size() > 3 and e[3] == me:
				hud.hit_marker.show_mark(HitMarker.Kind.KILL)
				Sfx.play("kill")
		"shot":
			if e[1] != me and not is_bot and _fx_roll([e[3]]):
				# From the gun he is drawn with, if it has a muzzle; the last one may name an effect of its own.
				var shooter: Player = players.get(e[1])
				Fx.tracer(_fx_root, shooter.muzzle(e[2]) if shooter else e[2], e[3], EffectLoad.shine([e[3]]),
					e[4] if e.size() > 4 else _vfx_id(e[1], "tracer"))
		"bolt":
			# The owner drew its own when its hand let go (see the hand bolt in mods/core).
			if e[1] != me and not is_bot and players.has(e[1]) and _fx_roll([e[3]]):
				# A little further: the server's bolt ends in the middle of the enemy, who is drawn a bit behind.
				_ghost_lightning(players[e[1]], e[2], e[3] + (e[2] as Vector3).direction_to(e[3]) * BOLT_PAST)
		"spear_bolt":
			# A fully charged spear bursts in the body it hit; the lightning to the next ones is the "chain".
			if not is_bot and _fx_roll([e[1]]):
				var way: Vector3 = e[2] if e[2] != Vector3.ZERO else Vector3.FORWARD
				Fx.show("ghost_splash", _fx_root, {"position": e[1], "dir": way, "power": SPEAR_BOLT_SPLASH})
			Sfx.play_at("chain_arc", e[1])
			CombatFeel.quake(self, e[1], 0.5, 18.0)
		"chain":
			var points: Array = e[1]
			for i in range(1, points.size()):
				if not is_bot and _fx_roll([points[i]]):
					Fx.show("ghost_lightning", _fx_root, {"position": points[i], "from": points[i - 1], "to": points[i],
						"power": CHAIN_LOOK})
			Sfx.play_at("chain_arc", points[1])
		"grasp":
			if not is_bot:
				Fx.show("ghost_grasp", _fx_root, {"position": e[1], "radius": e[2], "seconds": e[3],
					"viewer": view_player(), "middle": e[4]})
				if tracks:
					tracks.leave("crater", e[1], Vector2.ONE * GhostGrasp.CRATER, randf() * TAU, "grasp", GhostGrasp.FALL)
			Sfx.play_at("ghost_grasp", e[1])
		"laid":
			if enemy_view:
				enemy_view.lay(e)
		"seized":
			if not is_bot:
				for from: Vector3 in e[2]:
					if _fx_roll([from]):
						GhostGrasp.drag(_fx_root, from, e[1])
		"pickup":
			if e[1] == me and hud:
				var def: ItemDef = Content.items.get(e[2])
				if def and (not def.hidden or def.levels):
					hud.pickup(def)
					var rarity: RarityDef = Content.rarities.get(def.rarity)
					if def.levels:
						var card: RarityDef = Content.rarities.get(StatLevels.last_taken(local_player, def)) if local_player else null
						Sfx.play(card.pickup_sound if card and card.announce and card.pickup_sound != "" else "level_chosen")
					elif rarity and rarity.pickup_sound != "":
						Sfx.play(rarity.pickup_sound)
			if e[1] == me:
				print("[client] picked up %s" % e[2])
		"gain":
			if not is_bot and local_player and me in e[4]:
				Fx.show("gain", _fx_root, {"currency": e[1], "position": e[2], "amount": e[3], "player": local_player})
		"msg":
			if e[1] == me and hud:
				hud.toast(tr(e[2]))
				Sfx.play("hud_message")
		"died":
			if hud:
				hud.toast(tr("HUD_PLAYER_DIED") % e[1] if e.size() < 3
					else tr("HUD_PLAYER_KILLED") % [e[2], e[1]], Palette.DANGER)
			Sfx.play("player_died" if local_player and e[1] == local_player.player_name else "ally_died")
		"varied":
			if not is_bot and players.has(e[1]):
				Fx.show("dead_star", _fx_root, {"position": (players[e[1]] as Player).middle(), "player": players[e[1]]})
				Sfx.play_at("dead_star", (players[e[1]] as Player).position)
			if e[1] == me and hud and Content.items.has(e[2]):
				hud.varied(Content.items[e[2]])
		"level_up":
			if e[1] == me and hud:
				hud.level_up(e[2])
				Sfx.play("level_up")
		"revived":
			if hud:
				hud.toast(tr("HUD_PLAYER_REVIVED") % e[1], Palette.PLAYER_NEON)
			Sfx.play("player_revived")
		"efx":
			enemy_view.set_effects(e[1], e[2], e[3])
		"ehp":
			enemy_view.set_full_health(e[1])
		"arcs":
			if not is_bot and _fx_roll(e[2]):
				Fx.arcs(_fx_root, e[1], e[2], EffectLoad.shine(e[2]))
			Sfx.play_at("chain_arc", e[1])
		"ability":
			if not is_bot:
				var def: AbilityDef = Abilities.table()[e[2]]
				var other: Player = players.get(e[1]) if e[1] != me else null
				if not def.play.is_valid():
					var at: Vector3 = e[3] + Vector3(0.0, 0.9, 0.0)
					if _fx_roll([at]):
						Fx.show(def.vfx.get("use", "ability"), _fx_root,
							{"position": at, "color": def.color, "shine": EffectLoad.shine([at])})
				elif other:
					other.motor["combo"] = e[4]  # the snapshot with it may come later than this
				# The owning client showed it already, when it predicted it.
				if other:
					other.show_ability(def)
				if def.sound != "" and e[1] != me:
					Sfx.play_at(def.sound, e[3] + Vector3(0.0, 0.9, 0.0))
		"elite":
			if not is_bot and enemy_view:
				enemy_view.elite_told(e[1], e[2], e[3], e[4])
		"vfx":
			# A mod's: world.push_event(["vfx", id, position, args]) on the server.
			if not is_bot:
				var args: Dictionary = e[3] if e.size() > 3 else {}
				Fx.play(e[1], _fx_root, args.merged({"position": e[2]}, true))
		"fx":
			if not is_bot and _fx_roll([e[2]]):
				Fx.burst(_fx_root, e[2], e[1], EffectLoad.shine([e[2]]))
		"proj":
			if projectile_view:
				projectile_view.launch(e[1], e[2], e[3], e[4], e[5], e[6], e[7], e[8])
		"pend":
			if projectile_view:
				projectile_view.stop(e[1], e[2], e[3])
		"phit":
			if projectile_view:
				projectile_view.hit(e[1], e[2], e[3], e[4])
		"pback":
			if projectile_view:
				projectile_view.turn_back(e[1], e[2])
		"ppace":
			if projectile_view:
				projectile_view.slow(e[1], e[2], e[3], e[4])
		"pgone":
			if projectile_view:
				projectile_view.vanish(e[1])
		"burst":
			if projectile_view:
				projectile_view.burst(e[1], e[2], e[3], e[4] if e.size() > 4 else "")
		"throw":
			# The owner drew its own when the hand let go (fx_throw).
			if e[1] != me and thrown_view and players.has(e[1]):
				thrown_view.launch(players[e[1]], ProjectileMotion.type_table()[e[2]], e[3], e[4], e[5], e[6])
		"stick":
			if thrown_view:
				thrown_view.stick(e[1], e[2], e[3], e[4], e[5])
		"pierce":
			if thrown_view:
				thrown_view.pierce(e[2], e[3])
		"unthrow":
			if thrown_view:
				thrown_view.unthrow(e[1], e[2])
		"pellets":
			if e[1] != me and not is_bot and _fx_roll([e[2]]):
				for end: Vector3 in e[3]:
					Fx.tracer(_fx_root, e[2], end, EffectLoad.shine([e[2]]), _vfx_id(e[1], "tracer"))
		"beam":
			if e[1] != me and beam_view and players.has(e[1]):
				beam_view.pulse(players[e[1]], Abilities.table()[e[2]], e[3])


## The effect a player's character draws in place of the game's `slot`.
func _vfx_id(peer: int, slot: String) -> String:
	var p: Player = players.get(peer)
	return p.vfx_id(slot) if p else slot


## Whether to show one more decorative effect touching `points`: the "effects intensity" setting and a busy
## fight (EffectLoad) thin them out (the player's own shots always show).
func _fx_roll(points: Array = []) -> bool:
	return EffectLoad.roll(points, float(Settings.values.effects_intensity))


## Client: the decorative effects alive now.
func decorative_count() -> int:
	return _fx_root.get_child_count() + (projectile_view.impact_count() if projectile_view else 0)


# === Client helpers ==========================================================

## The player is ready for the next run.
func request_restart() -> void:
	if run_over:
		_c_restart.rpc_id(1, false)


## The player asks for the lobby before the next run.
func request_lobby() -> void:
	if run_over:
		_c_restart.rpc_id(1, true)


## Asks the server to pause, or to start the countdown if the match is paused.
func request_pause_toggle() -> void:
	_c_pause.rpc_id(1, not paused or resume_in > 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if not is_server and not is_bot and local_player and not run_over and event.is_action_pressed("pause"):
		request_pause_toggle()


func _process(delta: float) -> void:
	if not is_server and InputCapture.wants_mouse():
		InputCapture.apply_mouse(self)
	# The server only announces the countdown; clients count it down for the HUD.
	if not is_server and resume_in > 0.0:
		var shown := ceili(resume_in)
		resume_in = maxf(resume_in - MatchClock.real_delta(delta), 0.01)
		if ceili(resume_in) < shown:
			Sfx.play("countdown_tick")
	# The fog thickens as the local player gets further past the border of the map.
	if not is_server and local_player and not _building:
		_uncover()
		level.update_local(view_player().position, delta, run_time, planet_left())
		if not is_bot:
			if border_words == null:
				border_words = BorderWords.new(self)
				add_child(border_words)
			border_words.follow(level.distance_outside(view_player().position), delta, view_player().position)
	elif _entrance and not _building:
		level.update_local(_entrance.place(), delta, run_time, planet_left())
	if not is_server and not is_bot:
		EffectLoad.follow(self, delta)
	if not is_server and Hooks.has_handlers("client.tick"):
		Hooks.emit("client.tick", {"world": self, "delta": delta})


## Client: the player the camera is with: the watched one while spectating, else the local one.
func view_player() -> Player:
	var watched := spectator.target() if spectator else null
	return watched if watched else local_player


## Test bot: pauses at --bot-pause-at seconds and unpauses anything that lasts 3 s.
func _bot_pause(delta: float) -> void:
	var before := _bot_clock
	_bot_clock += delta
	var at := float(Net.arg("bot-pause-at", "0"))
	if at > 0.0 and before < at and _bot_clock >= at:
		_c_pause.rpc_id(1, true)
	_bot_paused_for = _bot_paused_for + delta if paused and resume_in <= 0.0 else 0.0
	if _bot_paused_for >= 3.0:
		_bot_paused_for = 0.0
		_c_pause.rpc_id(1, false)



## Client: where the local player's aim ends within `reach` metres, walls only (enemies are the
## server's). For effects drawn before the server confirms.
func fx_aim_end(p: Player, reach: float) -> Vector3:
	var origin := p.eye()
	return _level_ray_end(origin, PlayerMotor.aim_dir(p.yaw, p.pitch), reach)


func _level_ray_end(origin: Vector3, dir: Vector3, reach: float) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * reach, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return origin + dir * reach if hit.is_empty() else hit.position


## Client: the local player's shot, drawn at once, before the server confirms.
## look: the effect drawn (Content.vfx) in place of the tracer.
func fx_shot(p: Player, reach: float, look: String = "") -> void:
	if not is_bot:
		Fx.tracer(_fx_root, p.muzzle(p.eye()), fx_aim_end(p, reach), EffectLoad.shine(),
			look if look != "" else p.vfx_id("tracer"))


## Client: the local player's pellets, drawn at once. The server scatters its own: these only look alike.
func fx_pellets(p: Player, w: WeaponDef, def: AbilityDef = null) -> void:
	if is_bot:
		return
	var origin := p.eye()
	for dir in Weapons.cone(PlayerMotor.aim_dir(p.yaw, p.pitch), w.spread, w.pellets, randf() * TAU):
		var end := _level_ray_end(origin, dir, def.weapon_reach(p.level_of(def.id, "reach")) if def else w.reach)
		if feel:
			feel.shot(origin, end, Impact.NORMAL)
		Fx.tracer(_fx_root, origin, enemy_view.ray_end(origin, end) if enemy_view else end, EffectLoad.shine(),
			p.vfx_id("tracer", def))


## Client: where the local player's beam ends now.
func fx_beam_end(p: Player, reach: float) -> Vector3:
	var end := fx_aim_end(p, reach)
	return enemy_view.ray_end(p.eye(), end) if enemy_view else end


## Client: the local player's blade lands, before the server confirms: every enemy drawn within `reach` metres
## and `half_angle` degrees flashes, is jolted along `dir` (the way the blade moves) and throws sparks.
## Returns how many there were. Looks and sound only: the damage is the server's.
func fx_melee(p: Player, reach: float, half_angle: float, dir: Vector3, power: float, sound: String) -> int:
	if is_bot or enemy_view == null:
		return 0
	var origin := p.position + Vector3(0.0, 0.9 * p.size_scale(), 0.0)
	reach *= p.growth()
	var hits := enemy_view.in_cone(origin, PlayerMotor.aim_dir(p.yaw, 0.0), reach, cos(deg_to_rad(half_angle)))
	var shown := 0
	for slot: int in hits:
		var at: Vector3 = hits[slot]
		var away := Vector3(at.x - origin.x, 0.0, at.z - origin.z).normalized()
		enemy_view.jolt(slot, (away + dir).normalized(), power)
		if feel:
			feel.shown(slot)
		if Settings.values.hit_flash:
			enemy_view.flash(slot)
		if shown < MAX_IMPACTS:  # a crowd: a few show it for all
			Fx.impact(_fx_root, at - away * 0.2, dir, power, _fx_roll(), EffectLoad.shine(), p.vfx_id("impact"))
			shown += 1
	if not hits.is_empty() and sound != "":
		Sfx.play(sound)
		_hits_heard_until = Time.get_ticks_msec() + 250
	return hits.size()


## Client: the ground shakes under a player's stamp.
func fx_stamp(p: Player, radius: float) -> void:
	if not is_bot and _fx_roll():
		Fx.shockwave(_fx_root, p.visual.global_position - p.visual.global_basis.z * 0.5, radius, EffectLoad.shine(),
			p.vfx_id("shockwave"))


## Client: ghost lightning from the player's hand to the first wall or drawn enemy his aim meets, drawn at once.
## wide: as in aim_ray.
func fx_bolt(p: Player, reach: float, wide := 0.0) -> void:
	if is_bot:
		return
	var origin := p.eye()
	var hit := _ghost_lightning(p, origin, fx_aim_end(p, reach), wide)
	# It kicks back, and jars the view when it meets a body.
	p.kick_camera(Vector3(24.0, -8.0, -10.0))
	if hit:
		p.shake = maxf(p.shake, 0.4)


## Client: the local player's weapon leaves the hand, drawn at once, aimed as the server will aim it
## (ThrownWeapons.launch). Where it sticks is the server's word. speed_mult, charge: of a charged throw (WeaponDef).
func fx_throw(p: Player, projectile_id: String, speed_mult: float = 1.0, charge: float = 0.0) -> void:
	if thrown_view == null:
		return
	var def: ProjectileDef = Content.projectiles[projectile_id]
	var origin := p.eye()
	var end := enemy_view.ray_end(origin, fx_aim_end(p, ThrownWeapons.AIM_RANGE))
	thrown_view.launch(p, def, origin, ThrownWeapons.launch_velocity(origin, end, def, def.speed * speed_mult), charge,
		Dials.of("projectile_size"))


## Client: what effects that live by themselves hang on.
func fx_root() -> Node3D:
	return _fx_root


## Client: the enemy in a slot as it is drawn now: {"def_id", "position" (its feet), "yaw", "size" (beside an ordinary one
## of its type), "health" (0 to 1)}; {} if none is drawn there.
func drawn_enemy(slot: int) -> Dictionary:
	return enemy_view.drawn(slot) if enemy_view and not is_bot else {}


## Client: a body of an enemy type that is no enemy: `clip` once (from `since` seconds into it), then its end, for as
## long as the level and the fight's state are. Its `at` and `yaw` may be moved. `size`: times its model (0: the size of
## its definition). Null while the type's model is not loaded.
func lay_body(def_id: String, clip: String, at: Vector3, yaw: float, since: float = 0.0, size: float = 0.0) -> EnemyCasts.Figure:
	return enemy_view.lay_body(def_id, clip, at, yaw, since, size) if enemy_view and not is_bot else null


## Client: whether a body of lay_body is still there.
func body_lies(body: EnemyCasts.Figure) -> bool:
	return enemy_view != null and body != null and body in enemy_view.casts.figures


## Client: the clip an enemy plays for the attack it is at now goes on as `<clip><suffix>`, another take of the same length
## (its body worn, say). Nothing if it plays none, or that one already.
func vary_enemy_clip(slot: int, suffix: String) -> void:
	var cast: EnemyCasts.Cast = enemy_view.casts.casts.get(slot) if enemy_view else null
	if cast != null and suffix != "" and not cast.name.ends_with(suffix):
		cast.name += suffix


## Client: whether an attack is still shown, by the `id` its views are given: false once it is over or called off.
func attack_shown(id: int) -> bool:
	return boss_view == null or boss_view.telegraphs.has(id)


## Server: whether a player watches a scene that keeps its watchers safe.
func in_safe_scene(peer: int) -> bool:
	return scenes.shields(peer)


## Client: what it knows of a boss fight (0: the boss point's): `stage`, `def_id`, `slot`, `phase`, `hp`, `max_hp`; {} if
## there is none.
func boss_state(fight: int = 0) -> Dictionary:
	if boss_view == null:
		return {}
	return (boss_view.state if fight == 0 else boss_view.fights.get(fight, {})).duplicate()


## Client: leaves a mark (api.ground_mark) on the ground. size: metres across and along, zero for the mark's own; yaw: the
## way it points. False if nothing was left.
func leave_mark(mark_id: String, at: Vector3, size := Vector2.ZERO, yaw := 0.0) -> bool:
	return tracks != null and tracks.leave(mark_id, at, size, yaw, "attack")


## Client: ghostly liquid splashes off a body hit at `at` by something going along `dir`. Null if it is not shown.
func fx_splash(at: Vector3, dir: Vector3) -> GhostSplash:
	return null if is_bot or not _fx_roll([at]) else \
		Fx.show("ghost_splash", _fx_root, {"position": at, "dir": dir}) as GhostSplash


## From `origin`, the player's aim, to `to` or the first enemy drawn before it, which is thrown back. True if there is
## one. It is drawn from the hand, or from the aim if the player's model has none.
func _ghost_lightning(p: Player, origin: Vector3, to: Vector3, wide := 0.0) -> bool:
	var slot := -1
	if enemy_view:
		var hit := enemy_view.ray_hit(origin, to, wide)
		slot = hit[1]
		if slot >= 0:
			to = hit[0]
			var dir := origin.direction_to(to)
			enemy_view.jolt(slot, Vector3(dir.x, 0.0, dir.z).normalized(), BOLT_JOLT)
			if feel and p.is_local:
				feel.shown(slot)
			if Settings.values.hit_flash:
				enemy_view.flash(slot)
	Fx.show(p.vfx_id("ghost_lightning"), _fx_root, {"position": to, "from": p.hand_position(origin), "to": to,
		"hand": p.hand_position.bind(origin), "skin": enemy_view.radius_of(slot) if slot >= 0 else 0.0})
	return slot >= 0


## The player drops one copy of an item (from the character sheet).
func request_drop(item_id: String) -> void:
	_c_drop.rpc_id(1, item_id)


## Test bot: the nearest thing to walk to and use: an affordable chest, or a barrel or pickup close by.
func bot_find_loot(p: Player) -> Variant:
	var best: Variant = null
	var best_d2 := INF
	for o: Dictionary in objects.list.values():
		var d2 := p.position.distance_squared_to(o.pos)
		var free := MapObjects.def_of(o).cost <= 0.0
		if o.used or not MapObjects.def_of(o).bot or d2 >= best_d2 or objects.cost_of(o, p) > p.gold or (free and d2 > 20.0 * 20.0) \
				or o.pos.y - p.position.y > 1.0:
			continue
		best_d2 = d2
		best = o.pos
	for entry: Dictionary in pickups.list.values():
		var d2 := p.position.distance_squared_to(entry.pos)
		if d2 < minf(best_d2, 20.0 * 20.0):
			best_d2 = d2
			best = entry.pos
	return best


## The nearest fallen teammate a test bot goes to revive, or null.
func bot_find_fallen(p: Player) -> Player:
	var best: Player = null
	var best_d2 := 20.0 * 20.0
	for other: Player in players.values():
		var d2 := p.position.distance_squared_to(other.position)
		if not other.alive and not other.waiting and d2 < best_d2:
			best_d2 = d2
			best = other
	return best


func _bot_drop(delta: float) -> void:
	var every := float(Net.arg("bot-drop", "0"))
	if every <= 0.0 or local_player == null:
		return
	_bot_drop_in -= delta
	if _bot_drop_in > 0.0:
		return
	_bot_drop_in = every
	for item_id: String in local_player.items:
		if Pickups.can_drop(local_player.character, item_id):
			request_drop(item_id)
			return


func bot_find_enemy(pos: Vector3) -> Variant:
	var best: Variant = null
	var best_d2 := 60.0 * 60.0
	for id in enemy_view.cur:
		var ep: Vector3 = enemy_view.cur[id][2]
		var d2 := pos.distance_squared_to(ep)
		if d2 < best_d2:
			best_d2 = d2
			best = boss_view.aim_at(id, ep)
	return best
