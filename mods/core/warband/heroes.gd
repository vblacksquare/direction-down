extends RefCounted
## What the warband knows of a hero before the fight: how far to stay, how wide to stand, and what has to be spent before
## it is safe to rush them. The game's own heroes are described here; any other is judged by its abilities, and its mod
## may say better with the hook "warband.hero".
##
## answers: the abilities that punish a rush. While every one of them is away (thrown, reloading, on its cooldown, or there is no
##   mana for it) the hero is open, and the warband goes in without waiting for its ring to close.
## mana: below this share of their mana the hero is open as well; 0 for one who fights without it.
## room: metres between two of the warband: how wide the hero's blows are.
## ring: metres at which the melee gathers before it strikes.
## keep: metres at which the shooters like to stand.
## behind: 0 to 1, how much the flankers prefer the hero's back.
## novas: ability id -> metres round the hero that are deadly while it is ready.
## fields: ability id -> [radius, seconds] of the ground it spoils.
## (Both are for an ability without numbers of its own that grow with its level; an ability stands here for its variations.)
## instant: the main weapon hits where it points at once, so a shot is not dodged, only the aim.
## trigger: the ability whose key held down means the hero is firing; "" if nothing tells.
##
## How the common ones fight this hero:
## screen: the light ones wait behind the broad and the shielded until the hero is open.
## fan: how far to either side of their squad the shooters spread round the hero, radians.
## front: how many of a squad press the hero at once.
## jink: 0 to 1, how sharply whoever is aimed at swerves.
## patience: the seconds a squad waits at the ring for its moment, at most.
## volley: seconds between two volleys of three at the hero.
## soars: this many metres over the ground a hero who flies is too high to be got at. Nobody stays where the weapon (trigger)
##   reaches then, unless the hero is open: they follow outside its reach, and the shooters fire from there. 0: never.
## sends: Kind.Role -> how many times as often the director buys that sort against this hero.

const Kind := preload("kind.gd")

const KNOWN := {
	# One spear, and it goes through everybody in a line. Without it he has the lightning of his dead hand, while his mana lasts.
	"navij": {"answers": ["spear_throw", "hand_bolt"], "mana": 0.0, "room": 4.0, "ring": 11.0, "keep": 17.0, "behind": 0.35, "novas": {},
		"fields": {}, "instant": false, "trigger": "spear_throw",
		# The spear flies on through whatever it kills and sticks in the first that lives: the tough go before the light,
		# and once it is thrown and his mana is gone everybody goes in.
		"screen": true, "fan": 1.2, "front": 6, "jink": 0.5, "patience": 5.5, "volley": 1.3,
		"sends": {Kind.Role.FRONT: 1.4, Kind.Role.BRUTE: 1.3, Kind.Role.SHOOT: 1.1}},
	# Guns that never miss what they point at, and a stomp that stuns whoever has come close. Slow to turn round.
	"hex": {"answers": ["stomp"], "mana": 0.1, "room": 5.5, "ring": 19.0, "keep": 16.0, "behind": 1.0, "novas": {"stomp": 7.0},
		"fields": {}, "instant": true, "trigger": "twin_guns",
		# Coming one by one before the guns is death: they gather far off, wide apart, and run in together, soon. And he
		# walks up walls, where only shots reach him.
		"screen": false, "fan": 2.4, "front": 5, "jink": 1.0, "patience": 2.8, "volley": 0.8,
		"sends": {Kind.Role.FRONT: 2.0, Kind.Role.SHOOT: 1.7, Kind.Role.BRUTE: 0.7}},
	# Up in the air, all fire close by, and nothing at all without mana.
	"ruda": {"answers": ["ignition"], "mana": 0.12, "room": 3.5, "ring": 13.0, "keep": 18.0, "behind": 0.5,
		"novas": {"ignition": 10.0}, "fields": {"blood_sea": [18.0, 15.0]}, "instant": true, "trigger": "artery",
		# Shooters on every side of her, so that one sweep of the beam never gets two, and one volley after another: up there she
		# has all the room to dodge. The rest let her spend her mana, and those who only bite are of little use.
		"screen": false, "fan": PI, "front": 5, "jink": 0.9, "patience": 7.0, "volley": 1.2, "soars": 12.0,
		"sends": {Kind.Role.BITE: 0.5, Kind.Role.BRUTE: 0.6, Kind.Role.FRONT: 0.5}},
	# A sword and nothing else: whoever keeps away from him is safe, so he has to be fought from close by or he would only
	# run after them. They ring him just outside his blows and go in soon, more of them from behind, where the sword is not.
	"toll": {"answers": [], "mana": 0.0, "room": 3.0, "ring": 8.0, "keep": 15.0, "behind": 0.7, "novas": {}, "fields": {},
		"instant": false, "trigger": "", "screen": false, "fan": 1.6, "front": 7, "jink": 0.3, "patience": 2.5, "volley": 1.3,
		"sends": {Kind.Role.FRONT: 1.2, Kind.Role.SHOOT: 0.8}},
}

## A wider blow than this cannot be stood clear of: the warband would have no formation left.
const WIDEST_ROOM := 6.0


## The profile of a player's hero, a copy.
static func of(p: Player) -> Dictionary:
	var out: Dictionary = (KNOWN[p.character] as Dictionary).duplicate(true) if KNOWN.has(p.character) else judged(p)
	var ctx := {"world": p.world, "player": {"kind": "player", "id": p.peer_id}, "character": p.character, "profile": out}
	Hooks.emit("warband.hero", ctx)
	return ctx.profile


## A hero nobody has described, by the abilities they carry.
static func judged(p: Player) -> Dictionary:
	var out := {"answers": [], "mana": 0.0, "room": 3.5, "ring": 11.0, "keep": 16.0, "behind": 0.5, "novas": {}, "fields": {},
		"instant": false, "trigger": "", "screen": false, "fan": 1.4, "front": 6, "jink": 0.7, "patience": 5.0, "volley": 0.9, "soars": 0.0, "sends": {}}
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities.get(id)
		if def == null or def.movement:
			continue
		if def.zone > 0.0:
			out.room = clampf(def.zone, out.room, WIDEST_ROOM)
		if def.weapon or def.attack:
			if out.trigger == "":
				out.trigger = id
				out.instant = def.weapon == null or def.weapon.projectile == ""
			if def.weapon and def.weapon.magazine > 0:
				out.answers.append(id)
			var reach := def.weapon.reach if def.weapon else def.reach
			# A sword is stayed away from, a gun is not outranged anyway.
			if reach > 0.0 and reach < 8.0:
				out.ring = maxf(reach + 5.0, 9.0)
				out.keep = 14.0
	if float(p.stats.get("flight", 0.0)) > 0.0:
		out.merge({"fan": PI, "patience": 6.0, "volley": 1.2, "soars": 12.0, "sends": {Kind.Role.BITE: 0.6, Kind.Role.BRUTE: 0.6}}, true)
	elif out.instant:
		out.merge({"fan": 2.0, "patience": 3.0, "sends": {Kind.Role.FRONT: 1.7}}, true)
	return out
