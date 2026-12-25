extends "res://tools/showcase/boss_film.gd"
## What a boss has for those who fly, seen by one who does (FILM=volley_film boss_film.sh out.mp4 --film-boss=guardian
## --film-attacks=guardian_hurl,guardian_coals): the player hangs in the air and every attack named is shown at them once,
## then once more while they stand on the ground. A boss of a mod needs --mod-dev=... besides.
## --film-out=DIR: where stills are saved, eight of each attack.

## How far off and how high the player is, metres.
const OFF := 26.0
const UP := 15.0
const STILLS := [0.3, 0.6, 0.85, 1.0, 1.1, 1.25, 1.45, 1.7]

var _boss := ""
var _shot := 0


func _ready() -> void:
	super()
	if _role == "":
		return
	_boss = Net.arg("film-boss", "rotten_treant")
	_steps = [[0.0, "near", OFF], [0.5, "call", 0], [7.5, "up", OFF]]
	var at := 8.5
	for id: String in Net.arg("film-attacks", "treant_spit").split(","):
		for up: bool in [true, false]:
			_steps.append([at, "up" if up else "near", OFF])
			at += 0.8
			_steps.append([at, "cast", id])
			var windup := (Content.enemy_attacks[id] as EnemyAttackDef).windup if Content.enemy_attacks.has(id) else 1.5
			for share: float in STILLS:
				_steps.append([at + windup * share, "shot", "%s_%s_%03d" % [id, "air" if up else "ground", roundi(share * 100.0)]])
			at += 5.0
	_steps.append([at, "end", 0])


func _direct() -> void:
	var w := world()
	if w and tick >= PREROLL:
		while _next < _steps.size() and seconds() >= float(_steps[_next][0]) and str(_steps[_next][1]) in ["call", "up"]:
			if _steps[_next][1] == "call":
				w.boss_fight.activate({"kind": "none", "id": 0}, _boss)
			else:
				_hang(w)
			_next += 1
	super()


func _near(w: World, player: Player, metres: float) -> void:
	w.set_modifier({"kind": "player", "id": player.peer_id}, "film", {})
	super(w, player, metres)


func _hang(w: World) -> void:
	for player: Player in w.players.values():
		super._near(w, player, OFF)
		w.set_modifier({"kind": "player", "id": player.peer_id}, "film", {"flight": 1.0})
		player.teleport(player.position + Vector3(0.0, UP, 0.0))


func _process(delta: float) -> void:
	super(delta)
	var w := world()
	if _role != "client" or tick < 0 or w == null or w.local_player == null or w.boss_view.boss_position() == null:
		return
	# At its chest, from wherever the player is.
	var to: Vector3 = w.boss_view.boss_position() + Vector3(0.0, 5.0, 0.0) - w.local_player.position
	w.local_player.pitch = clampf(atan2(to.y - 1.5, Vector2(to.x, to.z).length()), -0.9, 0.4)


func _follow() -> void:
	super()
	if tick < PREROLL:
		return
	var shots: Array = _steps.filter(func(s: Array) -> bool: return s[1] == "shot")
	while _shot < shots.size() and seconds() >= float(shots[_shot][0]):
		_still(str(shots[_shot][2]))
		_shot += 1


func _still(name: String) -> void:
	var folder := Net.arg("film-out", "")
	if folder == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, name])
	print("[film] still %s" % name)
