extends "res://tools/tests/lib/enemy_ground.gd"
## The heads of the enemies (mods/core/warband) on a real server-side World: that everybody has one unless the modifier
## "mindless" is on or the definition says no, that squads close a ring before they strike and strike at once at a hero with nothing to answer
## with, that shots are led and dodged, that every hero is fought differently, and that bosses choose, chain and place
## their attacks by the hero. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/warband.gd

const MINDLESS := "mindless"
const Warband := preload("res://mods/core/warband/warband.gd")
const Kind := preload("res://mods/core/warband/kind.gd")
const Squad := preload("res://mods/core/warband/squad.gd")
const Bosses := preload("res://mods/core/warband/bosses.gd")
const Heroes := preload("res://mods/core/warband/heroes.gd")
const Lessons := preload("res://mods/core/warband/lessons.gd")
const AT := Vector3(0.0, 0.0, 0.0)
## Half of the ground laid flat round AT, metres.
const FLAT := 48.0

## The dice of a fresh fight.
var _seed := 7
var _mod: Warband
var _p: Player
## What the player has been dealt, and by which attacks: [run time, attack id or "", amount]; and how many shots have hit, which
## the fire they leave does not count as.
var _hits: Array = []
var _shot_hits := 0
## Shots of enemies: [run time, slot]; attacks of bosses: [id, telegraph].
var _shots: Array = []
var _casts: Array = []
var _raised := 0
var _director := false
var _own := {}


func _register() -> void:
	var api := ModApi.new(ModInfo.from_file("res://mods/core/mod.json"))
	api.enemy({"id": "t_apart", "weight": 0.0, "health": 40.0, "flock": true})
	api.enemy({"id": "t_apart_boss", "health": 900.0, "speed": 3.0, "warband": false, "items": {},
		"boss": {"phases": [{"below": 1.0, "attacks": ["guardian_lash", "guardian_hurl"]}]}})
	# The boss of a mod fights with a head as well.
	Mods._activate(ModInfo.from_file("res://mods_src/pawnbroker/mod.json"))
	for def: EnemyDef in Content.enemies.values():
		_own[def.id] = [def.behavior, def.behavior_apart]
	_mod = Mods._instances.filter(func(m: ModBase) -> bool: return m.api.mod.id == "core")[0]._warband
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = not _director)
	Hooks.on("damage.before", func(ctx: Dictionary) -> void:
		if ctx.target.kind == "player":
			_hits.append([_world.run_time, str(ctx.tags.get("enemy_attack", "")), ctx.amount])
			_shot_hits += 1 if ctx.tags.has("projectile") else 0
			ctx.amount = 0.001)
	Hooks.on("projectile.launch", func(ctx: Dictionary) -> void:
		if not ctx.by_player and ctx.owner.get("kind", "") == "enemy":
			_shots.append([_world.run_time, ctx.owner.id, ctx.projectile, ctx.velocity.length()]), 1000)
	Hooks.on("enemy.telegraph", func(ctx: Dictionary) -> void: _casts.append([str(ctx.attack), ctx.telegraph]), 1000)


func _run() -> void:
	_lay_flat()
	var kinds := {}
	for def: EnemyDef in _world.enemies.defs:
		var role: String = Kind.Role.keys()[Kind.new(def).role]
		kinds[role] = kinds.get(role, []) + [def.id]
	print("      ", kinds)
	_world.director.enabled = false
	_check_data()
	_check_off_and_on()
	_check_crowd()
	_check_left_out()
	_check_old_mod()
	_check_limit()
	_check_heroes()
	_check_foresight()
	_check_ring()
	_check_open()
	_check_waves()
	_check_each_hero()
	_check_sorts()
	_check_lessons()
	_check_dodge()
	_check_lead()
	_check_volley()
	_check_aloft()
	_check_soaring()
	_check_dancer()
	_check_airburst()
	_check_under_a_soaring_hero()
	_check_raised_numbers()
	_check_elites()
	_check_variations()
	_check_boss_choice()
	_check_boss_places()
	_check_boss_chain()
	_check_every_boss()
	_check_boss_of_a_mod()
	_check_everybody()
	_finish("warband")


# --- The modifier -----------------------------------------------------------------

func _check_data() -> void:
	_check("the modifier is there", Content.modifiers.has(MINDLESS), true)
	for locale: String in ["ru", "en"]:
		TranslationServer.set_locale(locale)
		_check("... named and told in %s" % locale, [tr("MODIFIER_MINDLESS") != "MODIFIER_MINDLESS",
			tr("MODIFIER_MINDLESS_DESC") != "MODIFIER_MINDLESS_DESC"], [true, true])
	TranslationServer.set_locale("ru")
	for id: String in _natures():
		_check("%s is a boss of the game" % id, Content.enemies.has(id) and not Content.enemies[id].boss.is_empty(), true)
		var nature := Bosses._nature(id)
		var named: Array = (nature.get("extra", []) as Array).duplicate()
		for from: String in nature.get("chains", {}):
			named.append(from)
			named.append_array(nature.chains[from])
		for hero: String in nature.get("against", {}):
			_check("... knows %s" % hero, Content.characters.has(hero), true)
			named.append_array((nature.against[hero] as Dictionary).keys())
		_check("... every attack it is told of exists", named.filter(func(a: String) -> bool:
			return not Content.enemy_attacks.has(a)), [])
	for hero: String in Heroes.KNOWN:
		var known: Dictionary = Heroes.KNOWN[hero]
		var ids: Array = known.answers + known.novas.keys() + known.fields.keys() + ([known.trigger] if known.trigger != "" else [])
		_check("%s's abilities exist" % hero, ids.filter(func(a: String) -> bool: return not Content.abilities.has(a)), [])


## The bosses that say how they fight with a head.
func _natures() -> Array:
	return Content.enemies.keys().filter(func(id: String) -> bool: return not Bosses._nature(id).is_empty())


func _taught() -> Array:
	return _world.enemies.defs.filter(func(d: EnemyDef) -> bool:
		return d.behavior.is_valid() and (d.behavior != _own[d.id][0] or d.behavior_apart != _own[d.id][1]))


func _begin(on: bool) -> void:
	RunOptions.select({"difficulty": "hard", "modifiers": [] if on else [MINDLESS]})
	Hooks.emit("run.started", {"world": _world, "seed": 1, "resumed": false})


func _check_off_and_on() -> void:
	_world.director.max_enemies = 300
	_begin(false)
	_check("with the modifier nobody is taught anything", [_taught().size(), _world.director.max_enemies], [0, 300])
	_begin(true)
	var still := _world.enemies.defs.filter(func(d: EnemyDef) -> bool: return Kind.new(d).role == Kind.Role.STILL)
	_check("without it everybody is, and as many are allowed", [_taught().size(), _world.director.max_enemies],
		[_world.enemies.defs.size() - still.size(), 300])
	_check("... on the main thread", _taught().filter(func(d: EnemyDef) -> bool: return d.behavior_apart), [])
	_begin(true)
	_check("a second run like it changes nothing", _taught().size(), _world.enemies.defs.size() - still.size())
	Hooks.emit("mods.reloaded", {"id": "core", "world": _world})
	_check("... nor does a mod that is read again", _taught().size(), _world.enemies.defs.size() - still.size())
	_begin(false)
	_check("the next run with the modifier has all as it was", _taught().size(), 0)


## With the modifier four times as many come, and they flock as the game has it.
func _check_crowd() -> void:
	_begin(true)
	var usual := Dials.of("spawn_rate")
	_begin(false)
	_check("the modifier brings four times as many", is_equal_approx(Dials.of("spawn_rate"), usual * 4.0), true)
	for on: bool in [true, false]:
		_fresh("navij", on)
		_line("spider", 12, 20.0)
		_ticks(70)
		_check("twelve spiders are %s" % ("a squad, no flock" if on else "a flock, no squad"),
			[_world.enemies.mind.swarms.is_empty(), _squad() != null], [on, on])


## A definition may say no, or name a flock or tactics: it keeps to its own ways in every run.
func _check_left_out() -> void:
	_fresh("navij")
	_check("one that names a flock of its own is taught nothing", Content.enemies.t_apart.behavior.is_valid(), false)
	_check("... every enemy of the game is", Content.enemies.values().filter(func(d: EnemyDef) -> bool:
		return d.mod_id == "core" and not d.warband and not d.id.begins_with("t_")), [])
	_line("t_apart", 12, 20.0)
	_line("spider", 4, 24.0)
	_ticks(70)
	var e := _world.enemies
	var members: Array = []
	for squad: Squad in _mod.mind.squads:
		members.append_array(squad.members.keys().map(func(i: int) -> String: return e.def_of(i).id))
	_check("... it flocks, and no squad counts on it", [e.mind.swarms.is_empty(), members.has("t_apart"), members.has("spider")],
		[false, false, true])
	var used := _fight("t_apart_boss", "navij", 12.0, 30.0)
	_check("a boss that says no still uses the attacks of its phase (%s)" % used, used.is_empty(), false)


## The mod this once was would teach everybody a second time.
func _check_old_mod() -> void:
	var core := ModInfo.from_file("res://mods/core/mod.json")
	var old := ModInfo.new()
	old.id = "warband"
	old.version = "1.3.1"
	old.side = "both"
	_check("the old mod Warband is refused", ModRequirements.problems([core, old], {"core": core, "warband": old}),
		{"warband": ["MODS_CONFLICT", "core", core.version]})


## The match's own limit is the only one, whatever it is.
func _check_limit() -> void:
	for limit: int in [150, 40]:
		_fresh("navij")
		_world.invulnerable = true
		_director = true
		_world.director.enabled = true
		_world.director.max_enemies = limit
		var most := 0
		for n in 1500:
			_world.director.credits = maxf(_world.director.credits, 40.0)
			_world._server_tick(DT)
			most = maxi(most, _world.enemies.hostile_count())
		_check("the director fills the map to the match's limit of %d" % limit, most, limit)
	_world.director.max_enemies = 300
	_director = false
	_world.director.enabled = false


# --- Heroes ---------------------------------------------------------------------------

func _check_heroes() -> void:
	var seen := {}
	Hooks.on("warband.hero", func(ctx: Dictionary) -> void:
		seen[ctx.character] = true
		if ctx.character == "navij" and _raised > 0:
			ctx.profile.ring = 30.0)
	for hero: String in ["navij", "hex", "ruda"]:
		_fresh(hero)
		_ticks(2)
		_check("%s is known by name" % hero, [_foe().profile.answers, seen.has(hero)], [Heroes.KNOWN[hero].answers, true])
		_check("... and not open while fresh", _foe().open, false)
	_raised = 1
	_fresh("navij")
	_ticks(2)
	_check("a mod may say otherwise", _foe().profile.ring, 30.0)
	_raised = 0
	for hero: String in ["navij", "hex", "ruda"]:
		_fresh(hero)
		var judged := Heroes.judged(_p)
		_check("%s judged by the abilities alone still makes sense (%s)" % [hero, judged],
			judged.ring >= 8.0 and judged.keep > judged.ring and judged.room <= Heroes.WIDEST_ROOM, true)


## What a shard of a dead star makes of an ability is known by what it was.
func _check_variations() -> void:
	for hero: String in ["navij", "hex", "ruda"]:
		for id: String in Heroes.KNOWN[hero].answers:
			_fresh(hero)
			_ticks(2)
			var item := ""
			for owned: String in _p.items:
				if (Content.items[owned] as ItemDef).ability == id:
					item = owned
			for other: String in Content.variations(item):
				_fresh(hero)
				_world.variations.vary(_p, item, other)
				_ticks(3)
				var now: String = (Content.items[other] as ItemDef).ability
				_check("%s with %s has it, and is not open while it is ready" % [hero, other],
					[_foe().carried(id), _foe().ready_in(id) <= 0.35, _foe().open], [now, true, false])
				for answer: String in _foe().profile.answers:
					_p.ability_state[_foe().carried(answer)][0] = 0
					_p.ability_state[_foe().carried(answer)][1] = 9.0
				_ticks(1)
				_check("... and is open while it is away", _foe().open, true)
	_fresh("ruda")
	_ticks(2)
	var small: float = _foe().nova
	_p.items.ruda_fire = 5
	_p.recompute_stats()
	_ticks(2)
	_check("her fire of a higher level is kept farther from (%.1f, %.1f m)" % [small, _foe().nova], _foe().nova > small, true)


func _check_foresight() -> void:
	_fresh("navij")
	_ticks(40, func(n: int) -> void: _p.position.x = -20.0 + n * 7.0 * DT)
	_check("a runner is seen a second ahead", _foe().ahead(1.0).x - _p.position.x, 7.0, 1.0)
	_ticks(60, func(n: int) -> void: _p.position.x = 2.0 * absf(fposmod(n * 7.0 * DT, 2.0) - 1.0))
	_check("one who dances on the spot is not chased about (%.2f)" % _foe().steady, _foe().ahead(1.0).distance_to(_p.position) < 3.0, true)
	_ticks(20)
	_check("one who stands is where they stand", _foe().ahead(1.0).distance_to(_p.position) < 0.3, true)


# --- Squads ---------------------------------------------------------------------------

func _check_ring() -> void:
	_fresh("navij")
	_line("spider", 10, 24.0)
	var least := INF
	var struck := -1.0
	var spread := 0.0
	for n in 360:
		_ticks(1)
		if struck < 0.0 and _squad() and _squad().strikes():
			struck = n * DT
			spread = _widest_gap()
			break
		least = minf(least, _nearest())
	var ring := float(_foe().profile.ring)
	_check("ten who come from one side gather first (nearest %.1f m, ring %.0f)" % [least, ring], least > ring - 3.5, true)
	_check("... strike after %.1f s" % struck, struck > 1.0 and struck < 12.0, true)
	_check("... from all round: the widest gap is %d degrees" % roundi(rad_to_deg(spread)), spread < deg_to_rad(170.0), true)
	_hits.clear()
	_ticks(150)
	_check("... and bite (%d times in 5 s)" % _hits.size(), _hits.size() >= 10, true)
	_check("all in one squad", _squad().size(), 10)


func _check_open() -> void:
	_fresh("navij")
	_line("spider", 8, 14.0)
	_p.ability_state.spear_throw[0] = 0
	_p.ability_state.spear_throw[1] = 9.0
	_ticks(12)
	_check("a hero without his spear still has his lightning", _foe().open, false)
	_p.mana = 0.0
	_ticks(12)
	_check("... and is open once there is no mana for it", _foe().open, true)
	_check("... and rushed at once", _squad().strikes(), true)


func _check_waves() -> void:
	_fresh("navij")
	for row in 4:
		for k in 12:
			_world.enemies.spawn("spider", Vector3((k - 5.5) * 1.8, 0.0, 22.0 + row * 2.0), {}, 1.0)
	var most := [0]  # a lambda has a number of its own
	var waited := INF
	_ticks(400, func(_n: int) -> void:
		var striking: Array = _mod.mind.squads.filter(func(s: Squad) -> bool: return s.strikes())
		most[0] = maxi(most[0], striking.size())
		_p.ability_state.spear_throw[0] = 1)
	var fronts: Array = _mod.mind.squads.map(func(s: Squad) -> float: return s.front)
	_check("the game's own flocks leave them alone", _world.enemies.mind.swarms.size(), 0)
	_check("48 make four squads of 12", _mod.mind.squads.map(func(s: Squad) -> int: return s.size()), [12, 12, 12, 12])
	_check("... no more than two of them strike at once (%d)" % most[0], most[0] >= 1 and most[0] <= 2, true)
	fronts.sort()
	for k in range(1, 4):
		waited = minf(waited, fronts[k] - fronts[k - 1])
	_check("... and each has its own side: at least %d degrees apart" % roundi(rad_to_deg(waited)), waited > deg_to_rad(60.0), true)


## The same enemies against the three heroes.
func _check_each_hero() -> void:
	var brute := ""
	for def: EnemyDef in _world.enemies.defs:
		var role := Kind.new(def).role
		if role == Kind.Role.BRUTE and def.min_difficulty < 100.0:
			brute = def.id
	var spread := {}
	for hero: String in ["navij", "hex", "ruda"]:
		_fresh(hero)
		_line("wisp", 6, 17.0)
		_ticks(240)
		spread[hero] = TAU - _widest_gap()
	_check("shooters stand close against the spearman, wide against Hex, all round Ruda (%d, %d, %d degrees)"
		% [roundi(rad_to_deg(spread.navij)), roundi(rad_to_deg(spread.hex)), roundi(rad_to_deg(spread.ruda))],
		spread.navij < spread.hex and spread.hex < spread.ruda, true)
	var strike := {}
	for hero: String in ["navij", "hex", "ruda"]:
		_fresh(hero)
		# One is held back, so that the ring never closes and only patience ends the wait.
		_line("spider", 3, 13.0)
		for k in 6:
			var i := _world.enemies.spawn("spider", Vector3(30.0 + k, 0.0, 30.0), {}, 1.0)
			_world.enemies.rooted[i] = 100.0
		for n in 400:
			_ticks(1)
			if _squad() and _squad().strikes():
				break
			strike[hero] = n * DT
	_check("a squad waits before the guns the least, below Ruda the longest (%.1f, %.1f, %.1f s)"
		% [strike.navij, strike.hex, strike.ruda], strike.hex < strike.navij and strike.navij < strike.ruda, true)
	if brute == "":
		return
	var shadowed := {}
	for hero: String in ["navij", "hex"]:
		_fresh(hero)
		var big := _world.enemies.spawn(brute, Vector3(0.0, 0.0, 13.0), {}, 1.0)
		_world.enemies.rooted[big] = 100.0
		_line("spider", 4, 17.0)
		_ticks(45)
		shadowed[hero] = 0
		for i in _world.enemies.size:
			var p := _world.enemies.pos[i]
			if i != big and _world.enemies.alive[i] == 1 and p.z > 13.0 and absf(p.x) < 2.5:
				shadowed[hero] += 1
	_check("behind a %s from the spear: %d of 4 spiders, from the guns: %d" % [brute, shadowed.navij, shadowed.hex],
		shadowed.navij >= 3 and shadowed.hex <= 1, true)


func _check_sorts() -> void:
	var share := {}
	for hero: String in ["navij", "ruda", "hex"]:
		_fresh(hero)
		_ticks(2)
		_mod._live({"weights": Fauna.of("")})
		_mod._choose_sorts()
		var all := 0.0
		share[hero] = {}
		for id: String in _mod._fauna:
			all += _mod._fauna[id]
		for id: String in _mod._fauna:
			if _mod._taught.has(id):
				var role: int = _mod._taught[id].role
				share[hero][role] = float(share[hero].get(role, 0.0)) + _mod._fauna[id] / all
	var bite := Kind.Role.BITE
	var front := Kind.Role.FRONT
	_check("the director sends Ruda the fewest that only bite (%.2f; Navij %.2f, Hex %.2f)" % [share.ruda[bite], share.navij[bite],
		share.hex[bite]], share.ruda[bite] < share.navij[bite] and share.ruda[bite] < share.hex[bite], true)
	_check("... and the most shields where they stop something (%.2f; %.2f, %.2f)" % [share.ruda[front], share.navij[front],
		share.hex[front]], share.navij[front] > share.ruda[front] * 1.5 and share.hex[front] > share.ruda[front] * 1.5, true)
	_begin(false)
	_check("... and the usual ones with the modifier", _mod._fauna, Fauna.of(""))


func _check_lessons() -> void:
	_fresh("navij")
	_ticks(2)
	var foe := _foe()
	var before: Dictionary = foe.profile.duplicate(true)
	for k in 12:
		foe.lessons.fell(Vector3(0.0, 0.0, 11.0 + (k % 2)), 10.0 + (k / 2) * 3.0, true, true)
	_check("those shot down in heaps at the ring stand wider (%.1f, %.1f m)" % [before.room, foe.profile.room], foe.profile.room > before.room, true)
	_check("... gather farther off and wait less", [foe.profile.ring > before.ring, foe.profile.patience < before.patience], [true, true])
	_check("... and come from behind", foe.profile.behind > before.behind, true)
	for k in 30:
		foe.lessons.shot(0, false)
		foe.lessons.shot(1, false)
		foe.lessons.shot(2, k % 2 == 0)
	var ways: Array = range(10).map(func(k: int) -> int: return foe.lessons.lead(k))
	_check("against one who dodges the lead most shoot at where they stand", ways.count(2), 6)
	_check("... and some still lead", ways.count(0) + ways.count(1), 4)
	# Whoever falls is remembered through the game's own hooks.
	_line("spider", 8, 10.0)
	_ticks(3)
	var known: int = foe.lessons._deaths.size()
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": _world.enemies.alive.find(1)}, 100000.0,
		"physical", 1.0, {})
	_check("a death is noted", foe.lessons._deaths.size(), known + 1)
	_world.set_character(_p, "hex")
	_ticks(2)
	_check("another hero is learnt anew", [_foe().lessons._deaths.size(), _foe().profile.answers], [0, ["mortar_shot"]])


func _check_dodge() -> void:
	var hit := [0, 0]
	for with: int in [0, 1]:
		for k in 60:
			_fresh("navij", with == 1)
			_world.rng.seed = 100 + k
			var i := _world.enemies.spawn("spider", Vector3(0.0, 0.0, 24.0), {}, 1.0)
			# It runs straight at a hero who is open.
			_ticks(20, func(_n: int) -> void:
				_p.ability_state.spear_throw[0] = 0
				_p.ability_state.spear_throw[1] = 9.0
				_p.mana = 0.0)
			var e := _world.enemies
			var from := _p.position + Vector3(0.0, 1.4, 0.0)
			var at := e.center_of(i)
			_ticks(3)
			# As a good player does: where it will be if it goes on as it goes.
			var speed := 38.0
			var going := (e.center_of(i) - at) / (3.0 * DT)
			at = e.center_of(i) + going * from.distance_to(e.center_of(i)) / speed
			_world.projectiles.spawn(_player_shot(), {"kind": "player", "id": 1}, from, from.direction_to(at) * speed, 5.0)
			var was := e.hp[i]
			_ticks(24)
			hit[with] += 1 if e.alive[i] == 0 or e.hp[i] < was else 0
	_check("led shots from 20 m that hit a spider: %d of 60, %d with the modifier" % [hit[1], hit[0]],
		hit[1] <= hit[0] * 0.75 and hit[1] >= 10, true)


func _check_lead() -> void:
	var hits := [0, 0]
	for with: int in [0, 1]:
		_fresh("navij", with == 1)
		_line("wisp", 6, 18.0)
		_ticks(60)
		_shot_hits = 0
		_shots.clear()
		# Round in a wide circle at a run.
		_ticks(900, func(n: int) -> void:
			var a := n * DT * 6.5 / 9.0
			_p.position = Vector3(sin(a), 0.0, cos(a) - 1.0) * 9.0)
		hits[with] = 100.0 * _shot_hits / maxi(_shots.size(), 1)
	_check("... whose shots fly as fast as the game's own", _too_fast(), 0)
	_check("wisps hit a runner with %d%% of their shots, %d%% with the modifier" % [hits[1], hits[0]],
		hits[1] >= hits[0] * 1.5 and hits[1] >= 15, true)


## Of the shots fired since the list was emptied, those faster than their projectile is.
func _too_fast() -> int:
	return _shots.filter(func(s: Array) -> bool: return s[3] > (Content.projectiles[s[2]] as ProjectileDef).speed * 1.01).size()


func _check_volley() -> void:
	_fresh("navij")
	_line("wisp", 8, 18.0)
	_ticks(120)
	_shots.clear()
	_ticks(600)
	var bins := {}
	for s: Array in _shots:
		var bin := floori(float(s[0]) / 0.5)
		bins[bin] = int(bins.get(bin, 0)) + 1
	var together := bins.values().filter(func(k: int) -> bool: return k >= 3).size()
	_check("eight wisps fire together (%d shots in 20 s, %d volleys)" % [_shots.size(), together],
		_shots.size() >= 25 and together >= 6, true)


func _check_aloft() -> void:
	_fresh("ruda")
	_line("golem", 6, 16.0)
	var least := INF
	_ticks(200, func(_n: int) -> void: _p.position = Vector3(0.0, 9.0, 0.0))
	for i in _world.enemies.size:
		if _world.enemies.alive[i] == 1:
			var off := _world.enemies.pos[i] - _p.position
			least = minf(least, Vector2(off.x, off.z).length())
	_check("a hero overhead with her fire ready is not stood under (%.1f m)" % least, least > 8.0, true)


## High up she is out of everybody's reach: nobody stays in hers, nobody loses her, and those who shoot go on.
func _check_soaring() -> void:
	_fresh("ruda")
	var reach: float = Content.abilities.artery.reach
	for id: String in ["spider", "golem", "army_bulwark", "wisp"]:
		_line(id, 3, 12.0)
	var s := {"in": 0, "all": 0, "far": 0.0}
	var there := Vector3(0.0, 20.0, 0.0)
	_ticks(400, func(_n: int) -> void: _p.position = there)
	_shots.clear()
	_ticks(300, func(_n: int) -> void:
		_p.position = there
		_count_near(s, reach))
	_check("a hero 20 m up reaches nobody of the warband (%d of %d)" % [s.in, s.all], s.all > 0 and s.in == 0, true)
	_check("... is shot at all the same (%d shots in 10 s)" % _shots.size(), _shots.size() >= 8, true)
	_check("... no faster than anybody else", _too_fast(), 0)
	# She flies off: they come after her.
	_ticks(600, func(n: int) -> void: _p.position = there + Vector3(0.0, 0.0, -minf(n * DT * 4.0, 30.0)))
	_count_near(s, reach)
	_check("... and is followed as she flies on (the farthest %.0f m off)" % s.far, s.far < reach + 8.0, true)
	_ticks(300, func(_n: int) -> void:
		_p.position = there + Vector3(0.0, 0.0, -30.0)
		_p.mana = 0.0)
	_check("... and without mana everybody comes nearer (%.0f m)" % _nearest_flat(), _nearest_flat() < 16.0, true)


func _count_near(s: Dictionary, reach: float) -> void:
	var e := _world.enemies
	s.far = 0.0
	for i in e.size:
		if e.alive[i] == 1:
			s.all += 1
			s.in += 1 if e.center_of(i).distance_to(_p.eye()) < reach else 0
			s.far = maxf(s.far, Vector2(e.pos[i].x - _p.position.x, e.pos[i].z - _p.position.z).length())


func _nearest_flat() -> float:
	var out := INF
	for i in _world.enemies.size:
		if _world.enemies.alive[i] == 1:
			var off := _world.enemies.pos[i] - _p.position
			out = minf(out, Vector2(off.x, off.z).length())
	return out


## One who changes direction all the time, as a player does, high up in the air. The game's own wisps rise to her and fire from
## close by; those of the warband stay out of her reach, and hit her less often for that, but do.
func _check_dancer() -> void:
	var hits := [0, 0]
	var reached := [0, 0]
	var looked := [0, 0]
	for with: int in [0, 1]:
		for seed_of: int in [5, 6, 7, 8]:
			_fresh("ruda", with == 1)
			_line("wisp", 7, 18.0)
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_of
			var s := {"left": 0.0, "want": Vector3.ZERO, "v": Vector3.ZERO, "p": Vector3(0.0, 18.0, 0.0)}
			_ticks(1200, func(n: int) -> void:
				if n == 300:
					_shot_hits = 0
				s.left -= DT
				if s.left <= 0.0:
					s.left = rng.randf_range(0.35, 1.1)
					var home := Vector3(-s.p.x, 0.0, -s.p.z) * 0.06
					s.want = (Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) + home).normalized() * 6.3
					s.want.y = rng.randf_range(-4.0, 4.0)
				s.v = (s.v as Vector3).move_toward(s.want, 30.0 * DT)
				s.p += s.v * DT
				s.p.y = clampf(s.p.y, 16.0, 21.0)
				_p.position = s.p
				if n >= 300 and n % 15 == 0:
					for i in _world.enemies.size:
						if _world.enemies.alive[i] == 1:
							looked[with] += 1
							reached[with] += 1 if _world.enemies.center_of(i).distance_to(_p.eye()) < 30.0 else 0)
			hits[with] += _shot_hits
	_check("seven wisps hit one who dances 18 m up %d times in 2 minutes, %d with the modifier" % [hits[1], hits[0]],
		hits[1] >= 8, true)
	var share := func(with: int) -> int: return 100 * reached[with] / looked[with]
	_check("... with %d%% of them in her reach, %d%% with the modifier" % [share.call(1), share.call(0)],
		share.call(1) <= 15 and share.call(0) >= 80, true)


## A boulder that misses a hero in the air bursts beside them, though there is nothing there to burst on.
func _check_airburst() -> void:
	_fresh("ruda")
	_ticks(10, func(_n: int) -> void: _p.position = Vector3(0.0, 6.0, 0.0))
	_line("golem", 4, 14.0)
	var high := [0, 0]
	var ended := func(ctx: Dictionary) -> void:
		if ctx.target.kind == "none":
			high[0 if ctx.position.y > 3.0 else 1] += 1
	Hooks.on("projectile.end", ended)
	_ticks(900, func(n: int) -> void:
		var a := n * DT * 6.0 / 5.0
		_p.position = Vector3(sin(a) * 5.0, 6.0, cos(a) * 5.0))
	Hooks.off("projectile.end", ended)
	_check("boulders that miss a hero 6 m up burst in the air (%d, %d on the ground)" % high, high[0] >= 3 and high[0] > high[1], true)


## What strikes the ground far below a hero who soars is not even begun.
func _check_under_a_soaring_hero() -> void:
	var begun := {}
	for high: float in [0.0, 20.0]:
		_fresh("ruda")
		_line("spider", 1, 12.0)
		_ticks(10, func(_n: int) -> void: _p.position = Vector3(0.0, high, 0.0))
		var def: EnemyAttackDef = Content.enemy_attacks["elite_blink"]
		begun[high] = _world.enemy_attacks.cast(def, 0, Vector3(1.0, 0.0, 0.0))
	_check("an elite blinks under a hero on the ground, not under one 20 m up", begun, {0.0: true, 20.0: false})


## Levels raise the numbers of an ability one by one: the warband goes by the one it asks for.
func _check_raised_numbers() -> void:
	var far := {}
	for stat: String in ["", "damage", "radius"]:
		_fresh("ruda")
		if stat != "":
			_p.items.ruda_fire = 4
			_p.raised.ruda_fire = {stat: 3}
		_ticks(2)
		far[stat] = _foe().nova
	_check("a fire raised in damage is deadly no farther, one raised in radius is (%s)" % far,
		far.damage == far[""] and far.radius > far[""] + 5.0, true)


## Elites are big: they do not skip aside, the others hide behind them, and the hurt go to the one who mends.
func _check_elites() -> void:
	_check("the item of the mending elite exists", Content.items.has(Squad.MENDS), true)
	_fresh("navij")
	var big := _world.enemies.spawn("spider", Vector3(0.0, 0.0, 14.0), {}, 1.0, "mending")
	var hurt := _world.enemies.spawn("spider", Vector3(6.0, 0.0, 22.0), {}, 1.0)
	_line("spider", 4, 15.0)
	_ticks(12)
	_check("an elite spider is broad enough to hide behind (%.2f m)" % _world.enemies.radius_of(big), _squad().covers, [big])
	_check("... and known to mend", _squad().mender, big)
	var kind := Kind.new(_world.enemies.def_of(big))
	var seen := 0
	for k in 40:
		seen += 1 if _mod.mind.threats._sees(big, kind, {}) else 0
	_check("... and does not skip aside", seen, 0)
	# It stands where it is; one that is hurt runs to it, with nobody in its way.
	_world.enemies.rooted[big] = 100.0
	_world.enemies.pos[hurt] = Vector3(6.0, 0.0, 22.0)
	_world.enemies.hp[hurt] = _world.enemies.max_hp[hurt] * 0.2
	var from := _world.enemies.pos[hurt].distance_to(_world.enemies.pos[big])
	_ticks(90, func(_n: int) -> void: _world.enemies.hp[hurt] = _world.enemies.max_hp[hurt] * 0.2)
	var to := _world.enemies.pos[hurt].distance_to(_world.enemies.pos[big])
	_check("... and who is hurt goes to it (%.1f m, then %.1f m)" % [from, to], to < 4.5 and to < from, true)


# --- Bosses ----------------------------------------------------------------------------

func _check_boss_choice() -> void:
	for id: String in _natures():
		var nature := Bosses._nature(id)
		var near := _fight(id, "navij", 9.0, 30.0)
		_check("%s uses several attacks up close (%s)" % [id, near], near.size() >= 3, true)
		var high := _fight(id, "ruda", 10.0, 15.0, 12.0)
		var ground := high.keys().filter(func(a: String) -> bool:
			var def: EnemyAttackDef = Content.enemy_attacks[a]
			# Not the Sower's choice: what its seed sows as it falls, and the cut that ends a reaping.
			return a not in ["fields_sprout", "fields_take_root", "fields_harvest"] \
				and def.shape != Bosses.HURL and not def.air and def.shape not in ["summon", "beams"])
		_check("... wastes no blow on the ground on one overhead (%s)" % high, ground, [])
		if (nature.get("extra", []) as Array).size() > 1:
			_check("... but gets at her", high.has(nature.extra[1]), true)
		if id == "rotten_treant":
			continue  # it has no volley: it falls on whoever flies (treant.gd)
		var over := _fight(id, "ruda", 2.0, 20.0, 14.0)
		_check("... with the volley the game gave it as well, also right overhead (%s)" % over, over.keys().any(func(a: String) -> bool:
			return (Content.enemy_attacks[a] as EnemyAttackDef).shape == "volley"), true)


func _check_boss_places() -> void:
	# Straight runs across: how many of the blows would have the hero in them.
	for id: String in _natures():
		var hits := [0, 0]
		# One fight is a handful of blows: where it says no, it is asked of a few more fights together.
		for k in 5:
			_seed = 7 + 31 * k
			for with: int in [0, 1]:
				hits[with] += _hits_in_fight(id, with == 1)
			if hits[1] >= hits[0] * 0.8:
				break
		_seed = 7
		_check("%s hits a hero who runs in circles %d times, %d with the modifier" % [id, hits[1], hits[0]],
			# Without their heads bosses lead their blows too (BossMind): these need not hit more, only as well.
			hits[1] >= hits[0] * 0.8, true)


func _check_boss_chain() -> void:
	_fight("guardian", "navij", 14.0, 60.0)
	var linked := 0
	var chains: Dictionary = (Content.enemies.guardian as EnemyDef).boss.chains
	# What lies on after a blow (the ring of its leap, its chains) is not an attack it chose.
	var chosen := _casts.filter(func(c: Array) -> bool: return c[0] not in ["guardian_ripple", "guardian_strung"])
	for k in range(1, chosen.size()):
		linked += 1 if chosen[k][0] in chains.get(chosen[k - 1][0], []) else 0
	_check("the Guardian chains its attacks: %d of %d follow from the last" % [linked, chosen.size()], linked * 4 >= chosen.size(), true)
	var asked := [0]
	var on_boss := func(ctx: Dictionary) -> void:
		asked[0] += 1
		for a: String in ctx.scores:
			ctx.scores[a] = 1.0 if a == "guardian_lash" else 0.0
	Hooks.on("boss.choose", on_boss)
	var only := _fight("guardian", "navij", 5.0, 12.0)
	_check("a mod may choose for it (%s)" % only, asked[0] > 0 and only.has("guardian_lash"), true)
	Hooks.off("boss.choose", on_boss)


## Every boss of the game, in every phase, against every hero, without a script error or a boss that does nothing.
func _check_every_boss() -> void:
	var bosses := _world.enemies.defs.filter(func(d: EnemyDef) -> bool: return not d.boss.is_empty() and d.warband and d.id != "pawnbroker")
	for id: String in bosses.map(func(d: EnemyDef) -> String: return d.id):
		var def: EnemyDef = Content.enemies[id]
		var has := {}
		for phase: Dictionary in def.boss.get("phases", []):
			for attack: String in phase.get("attacks", []):
				has[attack] = true
		# A mini-boss has few, and one of them may be for whoever comes close.
		var least := mini(2 if def.is_mini() else 3, has.size())
		for hero: String in ["navij", "hex", "ruda"]:
			var all := {}
			for health: float in [1.0, 0.6, 0.25]:
				all.merge(_fight(id, hero, 9.0, 10.0, 0.0, health))
			_check("%s against %s (%s)" % [id, hero, ", ".join(all.keys())], all.size() >= least, true)


## The boss of a mod chooses among its own attacks: kept 20 m off, the Pawnbroker draws her curves and throws her coins as well.
func _check_boss_of_a_mod() -> void:
	_fresh("navij")
	var slot := _boss("pawnbroker", 20.0, 1.0)
	_casts.clear()
	_ticks(roundi(60.0 / DT), func(_n: int) -> void:
		_world.enemies.pos[slot] = Vector3(0.0, 0.0, 20.0)
		_world.enemies.hp[slot] = _world.enemies.max_hp[slot])
	var used := {}
	for c: Array in _casts:
		used[c[0]] = int(used.get(c[0], 0)) + 1
	_check("the Pawnbroker chooses among all she has (%s)" % used, used.has_all(["pawn_lunge", "pawn_sine", "pawn_cosine", "pawn_coins",
		"pawn_audit"]), true)


## Every enemy there is at once, a boss among them, against two heroes, one of whom falls and is brought back.
func _check_everybody() -> void:
	for pair: Array in [["navij", "ruda"], ["hex", "navij"]]:
		_fresh(pair[0])
		var q := _player(AT + Vector3(6.0, 0.0, 0.0), 2)
		_world.set_character(q, pair[1])
		var n := 0
		for def: EnemyDef in _world.enemies.defs:
			for k in (0 if not def.boss.is_empty() else 5):
				_world.enemies.spawn(def.id, Vector3(sin(n * 0.7), 0.0, cos(n * 0.7)) * (14.0 + n % 9), {}, 1.0)
				n += 1
		_boss("guardian", 20.0, 0.6)
		_ticks(300, func(t: int) -> void:
			q.position = AT + Vector3(6.0 + sin(t * 0.05) * 4.0, 2.0 if pair[1] == "ruda" else 0.0, cos(t * 0.05) * 4.0)
			q.hp = q.stats.max_health)
		var after := {}
		for squad: Squad in _mod.mind.squads:
			after[squad.foe.peer] = true
		_check("%d of every kind go for both of them" % n, after.keys().size(), 2)
		q.alive = false
		_ticks(60)
		_check("... all for the one left when the other falls", _mod.mind.squads.all(func(s: Squad) -> bool: return s.foe.peer == 1), true)
		q.alive = true
		_ticks(60)


## So many seconds of a fight with a hero who stands there: attack -> how often.
func _fight(id: String, hero: String, far: float, seconds: float, high: float = 0.0, health: float = 1.0) -> Dictionary:
	_fresh(hero)
	var slot := _boss(id, far, health)
	_casts.clear()
	_ticks(roundi(seconds / DT), func(_n: int) -> void:
		_p.position = Vector3(0.0, high, 0.0)
		_world.enemies.hp[slot] = _world.enemies.max_hp[slot] * health)
	var out := {}
	for c: Array in _casts:
		out[c[0]] = int(out.get(c[0], 0)) + 1
	return out


func _hits_in_fight(id: String, with: bool) -> int:
	_fresh("navij", with)
	var slot := _boss(id, 14.0, 0.6)
	_hits.clear()
	_ticks(roundi(60.0 / DT), func(n: int) -> void:
		var a := n * DT * 6.5 / 12.0
		_p.position = Vector3(sin(a), 0.0, cos(a)) * 12.0
		_world.enemies.hp[slot] = _world.enemies.max_hp[slot] * 0.6)
	# A blow that goes on hurts many times; it counts once.
	var blows := 0
	var last := {}
	for h: Array in _hits:
		if float(h[0]) - float(last.get(h[1], -10.0)) > 1.0:
			blows += 1
		last[h[1]] = h[0]
	return blows


func _boss(id: String, far: float, health: float) -> int:
	var fight := _world.boss_fight
	var number := fight.call_boss(id, Vector3(0.0, 0.0, far))
	for n in 300:
		_ticks(1)
		if fight.fight(number).get("stage", "") == "fight":
			break
	var slot: int = fight.fight(number).slot
	_world.enemies.hp[slot] = _world.enemies.max_hp[slot] * health
	for n in 200:
		_ticks(1)
		if not fight._find(number).immune():
			break
	return slot


# --- The stage -----------------------------------------------------------------------------

## Nobody but one hero, in a run where enemies think or in one where they do not.
func _fresh(hero: String, on: bool = true) -> void:
	_world.boss_fight.reset()
	_world.enemy_attacks.clear()
	_clear()
	for k in 60:
		_world.projectiles.step(DT)
	_world.rng.seed = _seed
	_p = _player(AT)
	_world.set_character(_p, hero)
	_p.position = AT
	_p.hp = _p.stats.max_health
	_begin(on)
	_hits.clear()
	_shots.clear()
	_casts.clear()


func _ticks(count: int, move: Callable = Callable()) -> void:
	for n in count:
		if move.is_valid():
			move.call(n)
		var at := _p.position
		_world._server_tick(DT)
		_p.position = at
		_p.hp = _p.stats.max_health


func _foe() -> RefCounted:
	return _mod.mind.foes[1]


func _squad() -> RefCounted:
	return _mod.mind.squads[0] if _mod.mind != null and not _mod.mind.squads.is_empty() else null


func _line(id: String, count: int, far: float) -> void:
	for k in count:
		_world.enemies.spawn(id, Vector3((k - (count - 1) * 0.5) * 1.8, 0.0, far), {}, 1.0)


func _nearest() -> float:
	var out := INF
	for i in _world.enemies.size:
		if _world.enemies.alive[i] == 1:
			out = minf(out, _world.enemies.pos[i].distance_to(_p.position))
	return out


func _widest_gap() -> float:
	var angles: Array = []
	for i in _world.enemies.size:
		if _world.enemies.alive[i] == 1:
			angles.append(atan2(_world.enemies.pos[i].x - _p.position.x, _world.enemies.pos[i].z - _p.position.z))
	angles.sort()
	var widest: float = TAU - (angles[-1] - angles[0])
	for k in range(1, angles.size()):
		widest = maxf(widest, angles[k] - angles[k - 1])
	return widest


## A straight shot of a hero that has to touch: any the game has.
func _player_shot() -> String:
	for def: ProjectileDef in Content.projectiles.values():
		if def.splash_radius <= 0.0 and def.gravity <= 0.0 and def.id not in ["fireball", "boulder"]:
			return def.id
	return "fireball"


func _lay_flat() -> void:
	var level := _world.level
	var z := AT.z - FLAT + Level.HCELL * 0.5
	while z < AT.z + FLAT:
		var x := AT.x - FLAT + Level.HCELL * 0.5
		while x < AT.x + FLAT:
			var cx := floori((x + level.outer_half) / Level.HCELL)
			var cz := floori((z + level.outer_half) / Level.HCELL)
			level.heights[cz * level._hsize + cx] = 0.0
			level._in_boxes.erase(cz * level._hsize + cx)
			x += Level.HCELL
		z += Level.HCELL
