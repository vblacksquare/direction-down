extends "res://tools/showcase/boss_film.gd"
## The mod mods_src/pawnbroker on film (FILM=pawnbroker_film boss_film.sh out.mp4 --mod-dev=mods_src/pawnbroker): her whole
## fight, with one sum answered right and one wrong, with --film-mode=plots only her graphs, or with --film-mode=seized her
## audit as the others of a squad see it: the player stays in their own body.
## --film-out=DIR: where stills are saved (the "shot" steps).

const FIGHT := [
	[0.0, "near", 26.0],
	[1.0, "call", 0],
	[3.0, "shot", "a1_shadow"],
	[4.2, "shot", "a2_falling"],
	[4.5, "shot", "a3_lands"],
	[5.0, "shot", "a4_dust"],
	[6.4, "shot", "a5_smiles"],
	[8.0, "near", 20.0],
	[8.1, "cast", "pawn_lunge"],
	[8.8, "shot", "b1_draws"],
	[9.32, "shot", "b2_leaps"],
	[9.5, "shot", "b3_lands"],
	[9.8, "shot", "b4_after"],
	[11.0, "near", 26.0],
	[11.6, "cast", "pawn_sine"],
	[12.1, "shot", "h1_axes"],
	[12.5, "shot", "h2_sine"],
	[12.9, "shot", "h3_cosine"],
	[13.05, "shot", "h4_strikes"],
	[14.4, "near", 34.0],
	[14.6, "cast", "pawn_sine"],
	[15.45, "shot", "h5_far"],
	[17.0, "near", 24.0],
	[18.4, "shot", "c1_walks"],
	[18.6, "near", 10.0],
	[19.6, "shot", "c2_close"],
	[20.0, "near", 18.0],
	[20.1, "cast", "pawn_audit"],
	[21.0, "shot", "d1_calls"],
	[21.8, "shot", "d2_notes"],
	[22.3, "shot", "d3_seized"],
	[23.2, "shot", "d4_asks"],
	[25.6, "shot", "d5_asks"],
	[26.0, "answer", 1],
	[26.2, "shot", "d6_right"],
	[26.8, "shot", "d7_free"],
	[29.0, "near", 18.0],
	[29.1, "cast", "pawn_audit"],
	[33.5, "answer", 0],
	[33.8, "shot", "e1_wrong"],
	[34.6, "shot", "e2_debt"],
	[37.0, "near", 18.0],
	[37.2, "health", 0.45],
	[38.0, "shot", "f1_laughs"],
	[39.0, "shot", "f2_strikes"],
	[40.8, "shot", "f3_grim"],
	[42.0, "clear", 0],
	[42.4, "near", 17.0],
	[42.6, "kill", 0],
	[43.6, "shot", "g1_axe"],
	[44.4, "shot", "g2_falls"],
	[45.6, "shot", "g3_kneels"],
	[47.4, "shot", "g4_bows"],
	[49.0, "end", 0],
]
const PLOTS := [
	[0.0, "near", 26.0],
	[0.5, "call", 0],
	[7.4, "near", 26.0],
	[7.6, "cast", "pawn_sine"],
	[7.9, "shot", "g1"],
	[8.2, "shot", "g2"],
	[8.4, "shot", "g3"],
	[8.5, "shot", "g4"],
	[8.7, "shot", "g5"],
	[8.95, "shot", "g6"],
	[9.1, "shot", "g7"],
	[9.6, "shot", "g8"],
	[11.0, "near", 13.0],
	[11.2, "cast", "pawn_sine"],
	[11.8, "shot", "h1"],
	[12.1, "shot", "h2"],
	[12.55, "shot", "h3"],
	[14.0, "end", 0],
]
const SEIZED := [
	[0.0, "near", 18.0],
	[0.5, "spare", 0],
	[1.0, "call", 0],
	[8.0, "near", 18.0],
	[8.1, "cast", "pawn_audit"],
	[9.0, "shot", "s1"],
	[9.7, "shot", "s2"],
	[10.0, "shot", "s3"],
	[10.3, "shot", "s4"],
	[11.5, "shot", "s5"],
	[13.0, "end", 0],
]

var _shot := 0


func _ready() -> void:
	super()
	if _role != "":
		_steps = {"seized": SEIZED, "plots": PLOTS}.get(Net.arg("film-mode", ""), FIGHT)


func _direct() -> void:
	var w := world()
	if w and tick >= PREROLL:
		while _next < _steps.size() and seconds() >= float(_steps[_next][0]) \
				and str(_steps[_next][1]) in ["call", "answer", "spare"]:
			match str(_steps[_next][1]):
				"call":
					w.boss_fight.activate({"kind": "none", "id": 0}, "pawnbroker")
				"answer":
					_answer(w, int(_steps[_next][2]) == 1)
				"spare":
					# Nobody is asked, but she waits as if they were.
					Hooks.on("pawnbroker.ask", func(ctx: Dictionary) -> void:
						ctx.cancel = true
						_pawnbroker()._asked[-1] = {"peer": -1, "telegraph": w.enemy_attacks.casts[0].telegraph.id, "slot": ctx.enemy,
							"gen": 0, "answer": "", "said": "", "picked": ""})
			_next += 1
	super()


func _pawnbroker() -> Object:
	for instance: ModBase in Mods._instances:
		if instance.info.id == "pawnbroker":
			return instance.boss
	return null


## Everybody who is asked something gives an answer.
func _answer(w: World, right: bool) -> void:
	var asked: Dictionary = _pawnbroker()._asked
	for id: int in asked.keys():
		var answer := str(asked[id].answer)
		w.scenes.take_choice(asked[id].peer, id, 0, answer if right else ("answer_0" if answer != "answer_0" else "answer_1"))
		w.stop_scene(id)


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
