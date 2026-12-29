extends Node
## Achievements and what they open: the base game's definitions and their texts, the profile (an old one migrated,
## a run's facts counted once, what is earned), what the server takes from a player's claim, which cards, modifiers,
## kits and skins that opens, the facts it counts, and the pages. Works on its own files in user://, deleted at the
## end. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/unlocks.gd

## Stats of which less is more.
const BETTER_LOWER: Array[String] = ["cooldown_pct", "mana_cost_pct"]

## Per process, so that parallel runs do not share it.
var _dir := "user://test_unlocks_%d" % OS.get_process_id()
var _path := _dir + "/profile.json"

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	UiTheme.install()
	Mods.load_all("client")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	var real := _real_state()
	DirAccess.make_dir_recursive_absolute(_dir)
	_check("the mods load without complaints", [Mods.problems, Mods.check()], [[], []])
	_check_unpickable()
	_check_content()
	_close_cards()
	_check_claim()
	_check_migration()
	_check_earning()
	_check_server()
	_check_facts()
	_check_heroes()
	await _check_screens()
	_check_console()
	_check("the real profile was not touched", _real_state(), real)
	Achievements.override = ""
	for file in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir + "/" + file)
	DirAccess.remove_absolute(_dir)
	print("[test] unlocks: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## What belongs to a character nobody can pick is not offered. The checks after this one use their kits and skins, so
## they can be picked from here on.
func _check_unpickable() -> void:
	var hidden: Array = Content.characters.values().filter(func(d: CharacterDef) -> bool: return not d.selectable)
	_check("the cyborg and the archer cannot be picked", hidden.map(func(d: CharacterDef) -> String: return d.id),
		["cyborg", "archer"])
	_check("... nor can what only they do be earned", ["win_cyborg", "win_archer", "win_navij"].map(
		func(id: String) -> bool: return Content.achievements[id] in Achievements.all()), [false, false, true])
	_check("... nor is their skin promised", Achievements.rewards_text(Content.achievements.win_together), "")
	for def: CharacterDef in hidden:
		def.selectable = true
	_check("they come back whole", [Content.achievements.win_cyborg in Achievements.all(),
		Achievements.rewards_text(Content.achievements.win_together) != ""], [true, true])


func _real_state() -> Array:
	var p := Profile.DEFAULT_PATH
	return [FileAccess.file_exists(p), FileAccess.get_modified_time(p) if FileAccess.file_exists(p) else 0]


func _check_content() -> void:
	_check("about twenty achievements", Achievements.all().size() >= 20, true)
	var rewarded := {}
	for def: AchievementDef in Content.achievements.values():
		var wrong: Array = []
		for key: String in [def.name_key, def.desc_key]:
			if Describe.t(key) == key:
				wrong.append(key)
		for reward: Array in def.rewards:
			var content: Dictionary = Content.get(Unlocks.REGISTRIES[reward[0]])
			if not content.has(reward[1]):
				wrong.append("no %s %s" % reward)
			if rewarded.has(reward):
				wrong.append("%s %s is given twice" % reward)
			rewarded[reward] = true
		if def.rewards and Achievements.rewards_text(def) == "":
			wrong.append("no reward text")
		if not wrong.is_empty():
			_check("achievement %s" % def.id, wrong, [])
	# Nothing of the game as it was is closed.
	for character: CharacterDef in Content.characters.values():
		_check("%s is open with its kit" % character.id,
			character.items.keys().filter(func(id: String) -> bool: return Unlocks.is_locked("item", id)), [])
	_check("every card is open", Content.items.values().filter(func(d: ItemDef) -> bool:
		return Unlocks.is_locked("item", d.id)).map(func(d: ItemDef) -> String: return d.id), [])
	_check("the old modifiers are open", ["no_jump", "volatile", "last_life"].filter(
		func(id: String) -> bool: return Unlocks.is_locked("modifier", id)), [])
	for def: ItemDef in Content.items.values():
		if def.pack != "vows":
			continue
		var gives := def.stats.keys().filter(func(id: String) -> bool:
			return float(def.stats[id]) < 0.0 if id in BETTER_LOWER else float(def.stats[id]) > 0.0).size()
		# It may give by what it does and ask a price of its own: a "price", or the "foes" it calls.
		var price := ["price", "foes"].filter(func(n: String) -> bool: return def.values.has(n))
		var said := price.any(func(n: String) -> bool: return "{%s}" % n in Describe.t(def.short_key))
		_check("%s gives and takes, and says both" % def.id, [gives > 0 or not def.triggers.is_empty(),
			gives < def.stats.size() or not price.is_empty(), "-" in Describe.short(def, 1) or said, Describe.t(def.name_key) != def.name_key,
			Describe.t(def.lore_key) != def.lore_key], [true, true, true, true, true])
	for def: KitDef in Content.kits.values():
		_check("kit %s" % def.id, [Content.characters.has(def.character),
			def.items.keys().filter(func(id: String) -> bool: return not Content.items.has(id)),
			Describe.t(def.name_key) != def.name_key, Describe.t(def.desc_key) != def.desc_key], [true, [], true, true])
	var surfaces := {}
	for id: String in ["navij", "hex", "ruda"]:
		surfaces[id] = _surfaces_of(id)
	for def: SkinDef in Content.skins.values():
		var named: Array = def.colors.keys() + def.surfaces.keys()
		var on: Array = surfaces.keys() if def.character == "" else [def.character]
		if def.character in ["cyborg", "archer"]:
			on = ["navij"]  # the hero's model, as theirs was
		var has := {}
		for id: String in on:
			has.merge(surfaces[id])
		_check("skin %s paints surfaces the hero has" % def.id,
			named.filter(func(s: String) -> bool: return not has.has(s)), [])
		_check("... on every hero it is for", on.filter(func(id: String) -> bool:
			return not named.any(func(s: String) -> bool: return surfaces[id].has(s))), [])
		_check("... and has a name", Describe.t(def.name_key) != def.name_key, true)
	var hero := Models.player(Palette.solid(Palette.PLAYER_BODY), Skins.neon(null))
	Skins.paint(hero, Content.skins.ash)
	_check("a skin recolours the model", _colour_of(hero, "tank"), Content.skins.ash.colors.tank)
	var other := Models.player(Palette.solid(Palette.PLAYER_BODY), Skins.neon(null))
	_check("... that one only", _colour_of(other, "tank") != Content.skins.ash.colors.tank, true)
	hero.free()
	other.free()
	# Content that is not there: silent, and it closes nothing.
	var api := ModApi.new(ModInfo.new())
	api.mod.id = "test"
	var gone := api.achievement({"id": "gone", "fact": "kills", "rewards": [["item", "armor_plate"]],
		"needs": {"planets": ["nowhere"]}})
	_check("an achievement about missing content is silent", [Unlocks.active(gone), gone in Achievements.all(),
		Unlocks.is_locked("item", "armor_plate"), Achievements.earn(_profile_with({"kills": 5})).has("gone")],
		[false, false, false, false])
	Content.achievements.erase("gone")


## The game closes no card, a mod may: the trade-off cards stand in for its cards in the checks below.
func _close_cards() -> void:
	var api := ModApi.new(ModInfo.new())
	api.mod.id = "test"
	api.achievement({"id": "test_hard", "fact": "win_difficulty:hard", "rewards": [["item", "vow_glass"]]})
	api.achievement({"id": "test_stage", "fact": "stage", "goal": 4, "per_run": true, "rewards": [["item", "vow_blood"]]})
	var others: Array = []
	for def: ItemDef in Content.items.values():
		if def.pack == "vows" and def.id not in ["vow_glass", "vow_blood"]:
			others.append(["item", def.id])
	api.achievement({"id": "test_far", "fact": "planets", "goal": 1000,
		"rewards": others})


## The surfaces a skin of `character` can paint: its model's and those of the turrets on its back.
func _surfaces_of(character: String) -> Dictionary:
	var nodes: Array = [_model(character, null)]
	for path: String in (Content.characters[character] as CharacterDef).rig.get("turrets", {}).values():
		var turret := ModFiles.scene(path).instantiate()
		Models.dress(turret)
		nodes.append(turret)
	var out := {}
	for node: Node in nodes:
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				out[mi.mesh.surface_get_material(i).resource_name] = true
		node.free()
	return out


func _model(character: String, skin: SkinDef) -> Node3D:
	var model := Models.player(Palette.solid(Palette.PLAYER_BODY), Skins.neon(skin), Models.path_of(character))
	Skins.paint(model, skin)
	return model


## What every surface of this name under `model` has for a shader parameter, each value once.
func _worn(model: Node, surface: String, param: String) -> Array:
	var out: Array = []
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(i).resource_name != surface:
				continue
			var value: Variant = (mi.get_active_material(i) as ShaderMaterial).get_shader_parameter(param)
			if value not in out:
				out.append(value)
	return out


## The six-legged machine and the mage: a second kit, two skins and deeds for each, opened by what only they do.
func _check_heroes() -> void:
	for hero: Array in [["hex", "hex_trapper", ["hex_bleached", "hex_lichen"], ["hex_heights", "hex_line"]],
			["ruda", "ruda_thirst", ["ruda_shroud", "ruda_coldfire"], ["ruda_pyre", "ruda_harvest"]]]:
		var id: String = hero[0]
		var win: AchievementDef = Content.achievements["win_" + str(hero[1]).get_slice("_", 0)]
		_check("a win as %s opens its kit and a skin" % id, [win.fact, win.rewards],
			["win:" + id, [["kit", hero[1]], ["skin", hero[2][0]]]])
		_check("... the other skin is a deed's", Unlocks.givers("skin", hero[2][1]).map(
			func(d: AchievementDef) -> bool: return d.id in hero[3]), [true])
		_check("... and its deeds are its own", hero[3].map(
			func(a: String) -> Array: return Content.achievements[a].needs.characters), [[id], [id]])
		for deed: String in hero[3]:
			var def: AchievementDef = Content.achievements[deed]
			var counted := {def.fact: int(def.goal)}
			var profile := Profile.empty()
			profile["facts_best" if def.per_run else "facts"] = counted
			_check("%s is earned by %s %d" % [deed, def.fact, int(def.goal)], Achievements.earn(profile).has(deed), true)
	# What a mod from before API 1.26 calls them is still understood.
	_check("the heroes' former ids", [KitDef.new({"character": "walker"}).character, SkinDef.new({"character": "mage"}).character,
		ItemDef.new({"id": "t", "characters": ["spearman", "cyborg"]}).characters, CharacterDef.new({"id": "mage"}).id,
		Content.character("walker").id, Unlocks.met({"characters": ["walker", "mage"]}), Content.characters.has("walker")],
		["hex", "ruda", ["navij", "cyborg"], "ruda", "hex", true, false])
	var all: AchievementDef = Content.achievements.win_all
	var won := Profile.empty()
	won.characters = {"navij": {"wins": 1}, "hex": {"wins": 1}, "cyborg": {"wins": 1}}
	_check("three heroes to have won with", [all.goal, Achievements.progress(all, won) < 3.0], [3.0, false])
	for def: CharacterDef in [Content.characters.cyborg, Content.characters.archer]:
		def.selectable = false
	_check("... one nobody can pick does not count", Achievements.progress(all, won), 2.0)
	for def: CharacterDef in [Content.characters.cyborg, Content.characters.archer]:
		def.selectable = true

	var p: Player = _world.players[1]
	for hero: Array in [["hex", "hex_trapper", "hex_lichen"], ["ruda", "ruda_thirst", "ruda_coldfire"]]:
		_world.unlocks.set_claim(1, {})
		_world.set_character(p, hero[0])
		var usual := p.ability_state.keys()
		var health: float = p.stats.max_health
		_world.unlocks.set_claim(1, {"open": {"kit": [hero[1]], "skin": [hero[2]]},
			"loadout": {hero[0]: {"kit": hero[1], "skin": hero[2]}}})
		_world.set_character(p, hero[0])
		_check("%s starts with its second kit and skin" % hero[0], [p.items.has("tripwire") or p.items.has("vow_blood"),
			_world.unlocks.skin_of(p)], [true, hero[2]])
		if hero[0] == "hex":
			_check("... no mortar, a second leap", [p.ability_state.keys() == usual.filter(
				func(a: String) -> bool: return a != "mortar_shot"), int(p.ability_state.wall_leap[2])], [true, 2])
		else:
			_check("... the same spells, no hoard, less health", [p.ability_state.keys(), p.items.has("ruda_hoard"),
				health - float(p.stats.max_health)], [usual, false,
				-float((Content.items.vow_blood as ItemDef).stats.max_health)])
	_world.unlocks.set_claim(1, {})
	_world.set_character(p, "navij")

	var cold: SkinDef = Content.skins.ruda_coldfire
	var her := _model("ruda", cold)
	var plain := _model("ruda", null)
	_check("a skin sets what a textured surface is painted by", [_worn(her, "ruda_cloth", "glow_mid"),
		_worn(her, "ruda_steel", "shine")], [[cold.surfaces.ruda_cloth.glow_mid], [cold.surfaces.ruda_steel.shine]])
	_check("... on that model only", _worn(plain, "ruda_steel", "shine") != [cold.surfaces.ruda_steel.shine], true)
	her.free()
	plain.free()
	var lichen: SkinDef = Content.skins.hex_lichen
	var machine := _model("hex", lichen)
	add_child(machine)
	var bare := _worn(machine, "robot_plate", "albedo").size()
	var meshes := machine.find_children("*", "MeshInstance3D", true, false).size()
	WalkerRig.make(machine, (Content.characters.hex as CharacterDef).rig)
	_check("the turrets on its back wear it too", [machine.find_children("*", "MeshInstance3D", true, false).size() > meshes,
		bare, _worn(machine, "robot_plate", "albedo"), _worn(machine, "robot_glow", "emission")],
		[true, 1, [lichen.colors.robot_plate], [lichen.surfaces.robot_glow.emission]])
	machine.free()


func _colour_of(model: Node, surface: String) -> Color:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(i).resource_name == surface:
				var mat := mi.get_surface_override_material(i)
				return (mat if mat else mi.mesh.surface_get_material(i)).get_shader_parameter("albedo")
	return Color.MAGENTA


func _profile_with(totals: Dictionary) -> Dictionary:
	var d := Profile.empty()
	d.totals.merge(totals, true)
	return d


func _check_claim() -> void:
	var empty := Unlocks.clean_claim("junk")
	_check("junk is an empty claim", [empty.open.item, empty.loadout], [{}, {}])
	var claim := Unlocks.clean_claim({"open": {"item": ["vow_glass", "armor_plate", "no_such", 7, null],
		"modifier": "giants", "kit": ["cyborg_salvaged"], "skin": ["ash"]},
		"loadout": {"cyborg": {"kit": "cyborg_salvaged", "skin": "ash"}, "navij": {"kit": "cyborg_salvaged",
		"skin": "ash"}, "archer": {"kit": "archer_cold"}, "nobody": {"skin": "ash"}, 5: {}, "x": 3}, "extra": true})
	_check("only locked ids that exist", claim.open.item.keys(), ["vow_glass"])
	_check("a list that is not one is nothing", claim.open.modifier, {})
	_check("a kit of another character, a skin that does not fit and a kit that is not open are dropped",
		claim.loadout, {"cyborg": {"kit": "cyborg_salvaged"}, "navij": {"skin": "ash"}})
	var many: Array = []
	many.resize(10000)
	many.fill("vow_glass")
	many.append("vow_luck")
	_check("a claim is read only so far", Unlocks.clean_claim({"open": {"item": many}}).open.item.keys(), ["vow_glass"])


func _check_migration() -> void:
	_write(_path, JSON.stringify({"version": 1, "name": "Old", "totals": {"runs": 9, "wins": 2, "kills": 300,
		"planets": 6, "deaths": 4}, "characters": {"navij": {"runs": 9, "wins": 2}},
		"items_found": ["spear"], "difficulty_wins": {"merciless": 1}, "unlocks": {"mod:thing": true}, "extra": 1,
		"facts": {"revives": "lots", "elites": 3}, "facts_best": [1],
		"loadout": {"navij": {"skin": "ash", "kit": 5}, "cyborg": "x"}}))
	Profile.load_file(_path)
	_check("an old profile keeps what it has", [Profile.data.version, Profile.data.totals.runs,
		Profile.data.items_found, Profile.data.extra, Profile.data.unlocks], [2, 9, ["spear"], 1.0, {"mod:thing": true}])
	_check("a wrong value costs only itself", [Profile.data.facts, Profile.data.facts_best, Profile.data.loadout],
		[{"revives": 0, "elites": 3}, {}, {"navij": {"skin": "ash"}}])
	_check("closed until the past is counted", Achievements.is_open("item", "vow_glass"), false)
	Profile.earn_past()
	var earned: Array = ["first_blood", "first_planet", "five_planets", "win_navij", "win_hard", "win_merciless"]
	_check("the past earns what it has", earned.filter(func(id: String) -> bool: return not Achievements.earned(id)), [])
	_check("... and no more", [Achievements.earned("win_cyborg"), Achievements.earned("win_all")], [false, false])
	_check("... and it is open", [Achievements.is_open("item", "vow_glass"), Achievements.is_open("skin", "deep"),
		Achievements.is_open("kit", "cyborg_salvaged"), Achievements.fresh], [true, true, false, []])
	_check("... and saved", _json(_path).unlocks.has("win_navij"), true)
	_write(_path, "{broken")
	Profile.load_file(_path)
	_check("a broken file falls back to the backup", [Profile.data.totals.runs, Profile.data.items_found], [9, ["spear"]])


func _record(run: String, facts: Dictionary, over: bool = false) -> Dictionary:
	return {"run_id": run, "over": over, "won": false, "played": true, "time": 60.0, "character": "cyborg",
		"facts": facts}


func _check_earning() -> void:
	DirAccess.remove_absolute(_path)
	DirAccess.remove_absolute(_path + ".bak")
	Profile.load_file(_path)
	Achievements.fresh.clear()
	Achievements.start_run()
	_check("nothing to earn yet", Profile.would_earn(_record("a", {"revives": 0, "stage": 1})), false)
	_check("a revival would be earned at once", Profile.would_earn(_record("a", {"revives": 1})), true)
	_check("... asking changes nothing", [Profile.data.facts, Profile.data.unlocks, Profile.data.totals.runs], [{}, {}, 0])
	Profile.record_run(_record("a", {"revives": 1, "stage": 2, "elites": 10}))
	_check("... and is", [Achievements.earned("revive"), Achievements.fresh, Achievements.run_earned],
		[true, ["revive"], ["revive"]])
	Profile.record_run(_record("a", {"revives": 3, "stage": 4, "elites": 15}, true))
	_check("a run's facts count once", [Profile.data.facts.revives, Profile.data.facts.elites,
		Profile.data.facts_best.stage], [3, 15, 4])
	Profile.record_run(_record("b", {"revives": 1, "stage": 2, "elites": 10}))
	_check("... and add up over runs, the best staying", [Profile.data.facts.revives, Profile.data.facts.elites,
		Profile.data.facts_best.stage, Achievements.earned("elite_hunter"), Achievements.earned("stage_four")],
		[4, 25, 4, true, true])
	_check("progress in a run is its best", Achievements.progress(Content.achievements.greedy, Profile.data), 0.0)
	Profile.set_loadout("cyborg", "cyborg_salvaged", "bone")
	_check("the choice is kept", _json(_path).loadout.cyborg, {"kit": "cyborg_salvaged", "skin": "bone"})
	var claim := Achievements.claim()
	_check("closed choices are not claimed", claim.loadout, {})
	_check("open ids are", [claim.open.modifier, claim.open.item.has("vow_blood")], [["thin_air"], true])
	Achievements.override = "open"
	_check("the console opens everything", [Achievements.claim().loadout.cyborg, Achievements.claim().open.kit.size()],
		[{"kit": "cyborg_salvaged", "skin": "bone"}, 5])
	Achievements.override = "closed"
	_check("... or closes it, the profile untouched", [Achievements.is_open("modifier", "thin_air"),
		Achievements.is_open("modifier", "no_jump"), Profile.data.unlocks.has("revive")], [false, true, true])
	Achievements.override = ""


func _check_server() -> void:
	var p := _world._create_player(1, "T1", false, Vector3.ZERO)
	var vows := func() -> int:
		var found := 0
		for i in 4000:
			var id: String = _world.objects.roll_item("large", {"white": 50.0, "green": 40.0, "red": 10.0})
			found += int((Content.items[id] as ItemDef).pack == "vows")
		return found
	_check("chests keep the closed cards in", vows.call(), 0)
	_check("enemies never carry them", Content.items.values().filter(func(d: ItemDef) -> bool:
		return d.pack == "vows" and d.enemy_allowed).size(), 0)
	_check("a closed modifier cannot be turned on", _world.unlocks.filter_settings(
		{"modifiers": ["giants", "volatile", 3]}, []).modifiers, ["volatile"])
	_check("... one already on stays", _world.unlocks.filter_settings({"modifiers": ["giants"]}, ["giants"]).modifiers,
		["giants"])
	_world.unlocks.set_claim(2, {"open": {"item": ["vow_glass"], "modifier": ["giants"]}})
	_check("one player's open card is in the match", [_world.unlocks.allows_item("vow_glass"),
		_world.unlocks.allows_item("vow_luck"), vows.call() > 0], [true, false, true])
	_check("... and their modifier", _world.unlocks.filter_settings({"modifiers": ["giants"]}, []).modifiers, ["giants"])
	_check("asked for all at once, the answers are the same", Content.items.keys().filter(func(id: String) -> bool:
		return _world.unlocks.shut("item").has(id) == _world.unlocks.allows_item(id)), [])
	_world.unlocks.set_claim(2, {})

	_world.set_character(p, "cyborg")
	_check("the usual kit", [p.items.has("shotgun"), p.items.has("pistol")], [true, false])
	_world.unlocks.set_claim(1, {"open": {"kit": ["cyborg_salvaged"], "skin": ["rust"]},
		"loadout": {"cyborg": {"kit": "cyborg_salvaged", "skin": "rust"}}})
	_world.set_character(p, "cyborg")
	_check("the chosen kit replaces it, the inborn moves stay", [p.items.has("shotgun"), p.items.has("pistol"),
		p.items.has("arm_knives"), p.items.has("skill_sprint"), p.ability_state.size() > 1], [false, true, true, true, true])
	_check("the skin goes with the character", _world.unlocks.skin_of(p), "rust")
	_check("a kit's weapons stay with their owner", [Pickups.can_drop("cyborg", "pistol"),
		Pickups.can_drop("cyborg", "shotgun"), Pickups.can_drop("cyborg", "armor_plate")], [false, false, true])
	_world.set_character(p, "navij")
	_check("... and is the character's own", [_world.unlocks.skin_of(p), p.items.has("spear")], ["", true])


func _check_facts() -> void:
	var p: Player = _world.players[1]
	var q := _world._create_player(2, "T2", false, Vector3(2.0, 0.0, 0.0))
	_world.set_character(q, "archer")
	_world.stats.tick(1.0)
	_world.stats.clear()
	_world.stats.tick(1.0)
	q.alive = false
	_world.revive_player({"kind": "player", "id": 2}, {"kind": "player", "id": 1})
	Hooks.emit("object.used", {"world": _world, "player": {"kind": "player", "id": 1}, "def_id": "chest_small",
		"won": true})
	Hooks.emit("object.used", {"world": _world, "player": {"kind": "player", "id": 1}, "def_id": "altar_blood",
		"won": true})
	Hooks.emit("object.used", {"world": _world, "player": {"kind": "player", "id": 1}, "def_id": "chest_small",
		"won": false})
	Hooks.emit("camp.cleared", {"world": _world, "id": 1, "camp": "nest", "position": Vector3.ZERO})
	ModApi.new(ModInfo.new()).count(1, "test:thing", 3)
	var record := _world.stats.record_for(1, true, true)
	var facts: Dictionary = record.facts
	_check("the server counts what a player did", [facts.get("revives"), facts.get("chests"), facts.get("altars"),
		facts.get("camps"), facts.get("camp:nest"), facts.get("test:thing"), facts.get("stage")],
		[1, 1, 1, 1, 1, 3, 1])
	_check("... and what holds at the win", [facts.get("team_win"), facts.get("deathless_win"),
		facts.get("win_modifiers")], [1, 1, 0])
	_check("... the other's own", _world.stats.record_for(2, false, false).facts.get("revives"), null)
	_world.give_item(p, "armor_plate", 3)
	_check("... and the items carried", _world.stats.record_for(1, false, false).facts.items_carried, 3)
	_world.stats.clear()
	_world.stats.tick(1.0)
	_check("a new run counts anew", _world.stats.record_for(1, false, false).facts.get("revives"), null)
	_world.journey.reset()
	var planets := []
	var hear := func(ctx: Dictionary) -> void: planets.append(ctx.stage)
	Hooks.on("planet.cleared", hear)
	_world.journey.clear_planet()
	_world.journey.clear_planet()
	_check("a planet is cleared once", planets, [0])
	Hooks.off("planet.cleared", hear)


func _check_screens() -> void:
	Profile.load_file(_path)
	var page := AchievementsScreen.new()
	add_child(page)
	await get_tree().process_frame
	var rows := page.body.get_children().filter(func(c: Node) -> bool: return c is Button)
	var secret := Achievements.all().filter(func(d: AchievementDef) -> bool:
		return d.secret and not Achievements.earned(d.id)).size()
	_check("the page lists all but the secret ones", rows.size(), Achievements.all().size() - secret)
	_check("... one that can be walked with a pad", (rows[0] as Button).focus_mode, Control.FOCUS_ALL)
	_check("... with the progress and what it opens", AchievementsScreen.text_of(
		Content.achievements.two_planets, Profile.data, false).split("\n").size(), 3)
	page.queue_free()

	var box := VBoxContainer.new()
	add_child(box)
	LoadoutPicker.add_to(box, "cyborg", null)
	var choices := box.find_children("*", "OptionButton", false, false)
	_check("a kit and a skin to choose", choices.size(), 2)
	var kits: OptionButton = choices[0]
	_check("the closed one is listed and cannot be taken", [kits.item_count, kits.is_item_disabled(1),
		kits.selected], [2, true, 0])
	box.queue_free()
	var cyborg: CharacterDef = Content.characters.cyborg
	var loadout: Variant = Profile.data.loadout.duplicate(true)
	var override := Achievements.override
	Profile.data.loadout = {"cyborg": {"kit": "cyborg_salvaged"}}
	Achievements.override = "closed"
	_check("the panel lists the usual items while the chosen kit is closed", LoadoutPicker.start_items(cyborg),
		cyborg.items)
	Achievements.override = "open"
	_check("... and the kit's once it is open", LoadoutPicker.start_items(cyborg).has("pistol"), true)
	Achievements.override = override
	Profile.data.loadout = loadout

	var list := UnlockList.new()
	add_child(list)
	Achievements.start_run()
	Achievements.run_earned.append("revive")
	await get_tree().process_frame
	await get_tree().process_frame
	_check("the end screen names what was earned", [list.get_child_count(),
		"Вставай" in (list.get_child(0) as Label).text], [1, true])
	list.queue_free()


func _check_console() -> void:
	var console := Console.new()
	add_child(console)
	var said: Array = []
	console.answered.connect(func(text: String, _error: bool) -> void: said.append(text))
	console.submit("unlocks open")
	_check("unlocks open", Achievements.override, "open")
	console.submit("unlocks close")
	_check("unlocks close", Achievements.override, "closed")
	console.submit("unlocks reset")
	_check("unlocks reset", Achievements.override, "")
	console.submit("unlocks")
	_check("unlocks lists them", said.size() == 4 and "first_blood" in said[3], true)
	console.queue_free()


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = typeof(got) == typeof(want) and got == want
	if not ok and got is float and want is float:
		ok = is_equal_approx(got, want)
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
