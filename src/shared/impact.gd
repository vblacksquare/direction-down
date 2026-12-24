class_name Impact
## What a blow does to the body it lands on besides damage. It is data: the server reads it to push and to
## interrupt (EnemyShoves), clients to make the blow felt (CombatFeel).
##
## A profile is a Dictionary, every key optional:
##   "push"      m/s along the ground, before the body's mass (EnemyDef.mass) and control resistance
##   "lift"      m/s upwards: with enough of it a light body leaves the ground
##   "force"     "light", "normal" or "heavy": how hard the body flinches, and whether the blow interrupts
##   "interrupt" bool, default: force is "heavy"
##   "stop"      seconds of hit stop on the attacker's screen; 0: never. Default by force and crit.
##   "kick"      Vector3(pitch, yaw, roll), degrees/s: the camera's recoil when the weapon lets go
## It comes from the ability (AbilityDef.impact; of a weapon also WeaponDef.knock and lift), or from the
## blow itself: Combat.deal's tags "impact" (a profile, over the ability's).
##
## Other tags it goes by: "source" or "ability" (which ability), "dir" (the way the blow goes), "push_share"
## (the part of the weapon that met this body: pellets, a half-drawn bow), "charge" (of a charged throw).

const LIGHT := 0
const NORMAL := 1
const HEAVY := 2
const FORCES := {"light": LIGHT, "normal": NORMAL, "heavy": HEAVY}
## A fully charged throw pushes this much more, as a share.
const CHARGE_PUSH := 0.4
## Below this share of a weapon's push a heavy blow is only a normal one.
const HEAVY_SHARE := 0.55

## The code of a blow, the last element of the "dmg" event: the force in the lowest two bits, the flags, and
## above them the ability's index in Abilities.table() + 1 (0: none).
const INTERRUPTED := 4
const LAUNCHED := 8
const MELEE := 16
const ABILITY_SHIFT := 5


## The profile of the blow Combat.deal's `tags` tell of: {"push", "lift", "force", "interrupt", "ability"
## (index or -1)}.
static func of(tags: Dictionary) -> Dictionary:
	var id := str(tags.get("ability", tags.get("source", "")))
	var def: AbilityDef = Content.abilities.get(id)
	var data: Dictionary = {}
	if def:
		data = def.impact
		if def.weapon:
			data = {"push": def.weapon.knock, "lift": def.weapon.lift}
			data.merge(def.impact, true)
	var own: Dictionary = tags.get("impact", {})
	if not own.is_empty():
		data = data.merged(own, true)
	var force: int = FORCES.get(str(data.get("force", "light")), LIGHT)
	var share := clampf(float(tags.get("push_share", 1.0)), 0.0, 1.0)
	var scale := share * (1.0 + CHARGE_PUSH * clampf(float(tags.get("charge", 0.0)), 0.0, 1.0))
	if force == HEAVY and share < HEAVY_SHARE:
		force = NORMAL
	return {"push": float(data.get("push", 0.0)) * scale, "lift": float(data.get("lift", 0.0)) * scale,
		"force": force, "interrupt": bool(data.get("interrupt", force == HEAVY)),
		"ability": Abilities.index_of(id) if def else -1}


static func code(profile: Dictionary, flags: int = 0) -> int:
	return int(profile.force) | flags | (int(profile.ability) + 1) << ABILITY_SHIFT


static func force_of(packed: int) -> int:
	return packed & 3


## The ability of a code, null for none.
static func ability_of(packed: int) -> AbilityDef:
	var index := (packed >> ABILITY_SHIFT) - 1
	var table := Abilities.table()
	return table[index] if index >= 0 and index < table.size() else null
