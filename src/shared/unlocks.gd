class_name Unlocks
## What stays closed until somebody earns it: whatever an achievement names among its rewards. Both sides use this.
##
## Unlocks belong to the player's profile, on their computer. A client tells the server what it has open (a claim);
## the server does not try to prove it, it only takes what is well formed. A locked card or run modifier is there for
## everybody as long as one player in the match has it open; a starting kit and a skin are each player's own.

## The kinds a reward names: an ItemDef, a ModifierDef, a KitDef, a SkinDef.
const KINDS := ["item", "modifier", "kit", "skin"]
const REGISTRIES := {"item": "items", "modifier": "modifiers", "kit": "kits", "skin": "skins"}
## The mod id the messages between server and client go under (ModMessages); no mod can have it.
const MOD := "game:unlocks"
## The most ids of one kind, and characters with a loadout, a claim may hold.
const MAX_IDS := 256
const MAX_LOADOUTS := 64
const MAX_ID_LENGTH := 64

## Client: the modifiers somebody in the match has open, {id: true}, as the server last said.
static var team_modifiers: Dictionary = {}
## Client: peer id -> skin id of the players that wear one.
static var skins: Dictionary = {}


## False while content the achievement needs is missing.
static func active(def: AchievementDef) -> bool:
	return met(def.needs)


## Whether the content a definition needs is there: registry of Content -> ids. A character nobody can pick is not.
static func met(needs: Dictionary) -> bool:
	for registry: String in needs:
		var content: Variant = Content.get(registry)
		if not content is Dictionary:
			return false
		for id: Variant in needs[registry]:
			id = FormerIds.hero(str(id)) if registry == "characters" else FormerIds.today(str(id))
			if not content.has(id) or (content[id] is CharacterDef and not (content[id] as CharacterDef).selectable):
				return false
	return true


## The achievements that open `id`, [] if it is open from the start.
static func givers(kind: String, id: String) -> Array[AchievementDef]:
	var out: Array[AchievementDef] = []
	for def: AchievementDef in Content.achievements.values():
		if not active(def):
			continue
		for reward: Variant in def.rewards:
			if reward is Array and reward.size() == 2 and reward[0] == kind and reward[1] == id:
				out.append(def)
				break
	return out


static func is_locked(kind: String, id: String) -> bool:
	return not givers(kind, id).is_empty()


## Every locked id of a kind, {id: true}: is_locked for many at once, the achievements looked through only once.
static func locked(kind: String) -> Dictionary:
	var out := {}
	for def: AchievementDef in Content.achievements.values():
		if not active(def):
			continue
		for reward: Variant in def.rewards:
			if reward is Array and reward.size() == 2 and reward[0] == kind:
				out[reward[1]] = true
	return out


## A client's claim as the server takes it: {"open": {kind: {id: true}}, "loadout": {character: {"kit", "skin"}}}.
## Only ids that exist, and are locked, of a bounded number; a kit or skin must fit the character and be open.
static func clean_claim(raw: Variant) -> Dictionary:
	var out := {"open": {}, "loadout": {}}
	for kind: String in KINDS:
		out.open[kind] = {}
	if not raw is Dictionary:
		return out
	var open: Variant = raw.get("open")
	if open is Dictionary:
		for kind: String in KINDS:
			var ids: Variant = open.get(kind)
			if not ids is Array:
				continue
			for id: Variant in (ids as Array).slice(0, MAX_IDS):
				if _is_id(id) and Content.get(REGISTRIES[kind]).has(id) and is_locked(kind, id):
					out.open[kind][id] = true
	var loadout: Variant = raw.get("loadout")
	if not loadout is Dictionary:
		return out
	for character: Variant in (loadout as Dictionary).keys().slice(0, MAX_LOADOUTS):
		if not _is_id(character) or not Content.characters.has(character) or not loadout[character] is Dictionary:
			continue
		var chosen := {}
		var kit: Variant = loadout[character].get("kit")
		if _is_id(kit) and Content.kits.has(kit) and (Content.kits[kit] as KitDef).character == character \
				and (out.open.kit.has(kit) or not is_locked("kit", kit)):
			chosen["kit"] = kit
		var skin: Variant = loadout[character].get("skin")
		if _is_id(skin) and Content.skins.has(skin) and (Content.skins[skin] as SkinDef).fits(character) \
				and (out.open.skin.has(skin) or not is_locked("skin", skin)):
			chosen["skin"] = skin
		if not chosen.is_empty():
			out.loadout[character] = chosen
	return out


static func _is_id(v: Variant) -> bool:
	return v is String and v != "" and (v as String).length() <= MAX_ID_LENGTH


## Client: forgets what the server said, when the match is left.
static func forget() -> void:
	team_modifiers = {}
	skins = {}
