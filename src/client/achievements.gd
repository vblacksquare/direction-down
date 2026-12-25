class_name Achievements
## Client: what the player has earned (AchievementDef), how far the rest has come and what is open. Everything is read
## from the profile; `override` is the console's switch for testing and changes nothing in it.

const OVERRIDES := ["", "open", "closed"]
## The most difficulties, characters and so on a progress is summed over is whatever there is.
const TOTAL_FACTS := ["runs", "wins", "planets", "deaths", "kills", "damage", "play_time"]

## "" as the profile says, "open": everything, "closed": nothing that has to be earned.
static var override := ""
## Earned and not yet shown on the HUD.
static var fresh: Array[String] = []
## Earned in the run under way.
static var run_earned: Array[String] = []


## The achievements there are, in the order they are listed.
static func all() -> Array[AchievementDef]:
	var sorted: Array = []  # [order, place of registration, def]
	for def: AchievementDef in Content.achievements.values():
		if Unlocks.active(def):
			sorted.append([def.order, sorted.size(), def])
	sorted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Array[AchievementDef] = []
	for entry: Array in sorted:
		out.append(entry[2])
	return out


## How far `def` has come in a profile (Profile.data), in units of its goal. Its `fact` names a statistic of the
## profile ("wins", "kills", "items_found", "kinds_killed", "characters_won", "bosses", "win:<character>",
## "win_difficulty:<id>", "win_modifier:<id>", "kill:<enemy>", "boss:<boss>") or a fact of the runs (RunFacts).
static func progress(def: AchievementDef, d: Dictionary) -> float:
	if def.check.is_valid():
		return float(def.check.call(d))
	var fact := def.fact
	if def.per_run:
		return float(d.facts_best.get(fact, 0))
	if fact in TOTAL_FACTS:
		return float(d.totals.get(fact, 0))
	match fact:
		"items_found":
			return float(d.items_found.size())
		"kinds_killed":
			return float(d.enemies_killed.size())
		"characters_won":
			# Of those that can be picked today: a win with one since taken away does not stand in for another.
			return float(d.characters.keys().filter(func(id: String) -> bool:
				return int(d.characters[id].get("wins", 0)) > 0 and Unlocks.met({"characters": [id]})).size())
		"bosses":
			# A mini-boss counts by its own name ("boss:<id>") only.
			var total := 0
			for boss_id: String in d.bosses_beaten:
				var beaten: EnemyDef = Content.enemies.get(boss_id)
				if beaten == null or not beaten.is_mini():
					total += int(d.bosses_beaten[boss_id])
			return float(total)
	var what := fact.get_slice(":", 0)
	var id := fact.substr(what.length() + 1)
	match what:
		"win":
			return float(d.characters.get(FormerIds.hero(id), {}).get("wins", 0))
		"kill":
			return float(d.enemies_killed.get(id, 0))
		"boss":
			return float(d.bosses_beaten.get(id, 0))
		"win_modifier":
			return float(d.modifier_wins.get(id, 0))
		"win_difficulty":
			# A win on a harder one counts too.
			var least: DifficultyDef = Content.difficulties.get(id)
			var wins := 0
			for other: String in d.difficulty_wins:
				var played: DifficultyDef = Content.difficulties.get(other)
				if least and played and played.order >= least.order:
					wins += int(d.difficulty_wins[other])
			return float(wins)
	return float(d.facts.get(fact, 0))  # gdlint: ignore=max-returns


## Marks in `d` what it has earned and not marked yet; returns those ids.
static func earn(d: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for def: AchievementDef in all():
		if not d.unlocks.has(def.id) and progress(def, d) >= def.goal:
			d.unlocks[def.id] = int(Time.get_unix_time_from_system())
			out.append(def.id)
	return out


## Tells the game about what was just earned (Profile).
static func announce(ids: Array[String]) -> void:
	for id: String in ids:
		fresh.append(id)
		run_earned.append(id)
		Hooks.emit("achievement.earned", {"id": id, "def": Content.achievements[id]})
	if not ids.is_empty():
		send_claim()


static func start_run() -> void:
	run_earned.clear()


static func earned(id: String) -> bool:
	return Profile.data.unlocks.has(FormerIds.today(id))


## Whether the player may use `id` of a kind of Unlocks.KINDS.
static func is_open(kind: String, id: String) -> bool:
	var givers := Unlocks.givers(kind, id)
	if givers.is_empty() or override == "open":
		return true
	return override != "closed" and givers.any(func(def: AchievementDef) -> bool: return earned(def.id))


static func kit_open(character: String, id: String) -> bool:
	var kit: KitDef = Content.kits.get(id)
	return kit != null and kit.character == character and is_open("kit", id)


static func skin_open(character: String, id: String) -> bool:
	var skin: SkinDef = Content.skins.get(id)
	return skin != null and skin.fits(character) and is_open("skin", id)


## The skin chosen for `character`, null for the usual colours.
static func skin_of(character: String) -> SkinDef:
	var id := str(Profile.data.loadout.get(character, {}).get("skin", ""))
	return Content.skins[id] if skin_open(character, id) else null


## What the server is told (Unlocks.clean_claim).
static func claim() -> Dictionary:
	var open := {}
	for kind: String in Unlocks.KINDS:
		var ids: Array = Content.get(Unlocks.REGISTRIES[kind]).keys()
		open[kind] = ids.filter(func(id: String) -> bool: return Unlocks.is_locked(kind, id) and is_open(kind, id))
	var loadout := {}
	for character: String in Profile.data.loadout:
		var chosen: Dictionary = Profile.data.loadout[character]
		var mine := {}
		if kit_open(character, str(chosen.get("kit", ""))):
			mine["kit"] = chosen.kit
		if skin_open(character, str(chosen.get("skin", ""))):
			mine["skin"] = chosen.skin
		if not mine.is_empty():
			loadout[character] = mine
	return {"open": open, "loadout": loadout}


## Sends the claim to the server there is a connection to, and listens to its answers.
static func send_claim() -> void:
	ModMessages.receive("client", Unlocks.MOD, "team", _on_team)
	ModMessages.receive("client", Unlocks.MOD, "skins", _on_skins)
	var tree := Engine.get_main_loop() as SceneTree
	if tree.root.multiplayer.multiplayer_peer == null or tree.root.multiplayer.is_server():
		return
	Net.send_to_mod(1, Unlocks.MOD, "claim", claim())


static func _on_team(ctx: Dictionary) -> void:
	if not ctx.data is Array:
		return
	Unlocks.team_modifiers = {}
	for id: Variant in ctx.data:
		if id is String:
			Unlocks.team_modifiers[id] = true
	Hooks.emit("unlocks.changed", {})


static func _on_skins(ctx: Dictionary) -> void:
	if not ctx.data is Dictionary:
		return
	Unlocks.skins = ctx.data
	if ctx.world:
		for p: Player in ctx.world.players.values():
			p.refresh_skin()


## The HUD says, quietly, what was just earned.
static func toast_fresh(hud: Hud) -> void:
	for id: String in fresh:
		var def: AchievementDef = Content.achievements.get(id)
		if def:
			hud.toast("%s: %s" % [Describe.t("ACHIEVEMENT_EARNED"), Describe.label(def.name_key, id)], UiStyle.spirit)
	fresh.clear()


## "Открывает: ..." for what a definition gives, "" when it gives nothing (for a character that can be picked).
static func rewards_text(def: AchievementDef) -> String:
	var names: PackedStringArray = []
	for reward: Variant in def.rewards:
		if not (reward is Array and reward.size() == 2 and reward[0] in Unlocks.KINDS):
			continue
		var content: Object = Content.get(Unlocks.REGISTRIES[reward[0]]).get(reward[1])
		if content == null:
			continue
		var line := Describe.t("REWARD_" + str(reward[0]).to_upper()) % Describe.label(content.name_key, reward[1])
		var whose := str(content.get("character")) if reward[0] in ["kit", "skin"] else ""
		if Content.characters.has(whose):
			if not (Content.characters[whose] as CharacterDef).selectable:
				continue
			line += " (%s)" % Describe.label((Content.characters[whose] as CharacterDef).name_key, whose)
		names.append(line)
	return "" if names.is_empty() else Describe.t("ACHIEVEMENT_OPENS") % ", ".join(names)
