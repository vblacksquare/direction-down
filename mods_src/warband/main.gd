extends ModBase
## The run modifier "warband": as many enemies as ever, and all of them think. They fight in squads with a plan
## (squad.gd), each by what its body is good for (kind.gd, mobs.gd), know the heroes they are up against (heroes.gd,
## foe.gd) and learn from how they fall (lessons.gd), get out of the way of what is fired at them (threats.gd) and aim where the hero will be (shots.gd). Bosses
## choose their attacks themselves (bosses.gd) and have a few of their own (attacks.gd).
##
## Nobody gets any more health or damage: only their heads are better.
##
## An enemy with a behaviour of its own is no part of the game's swarms and moods. So the behaviours are in the
## definitions only during a run with the modifier, and the old ones are put back as the next run without it begins.

const Attacks := preload("attacks.gd")
const Bosses := preload("bosses.gd")
const Kind := preload("kind.gd")
const Mind := preload("mind.gd")
const Mobs := preload("mobs.gd")
const Shots := preload("shots.gd")

const ID := "warband"
## The limit the Warband had of its own before 1.2.0: runs saved with it still hold it.
const OLD_LIMIT := 100
## After every other handler of a hook.
const LAST := 900

var mind: Mind
var shots: Shots
var bosses: Bosses
## Held here: a behaviour in a definition does not keep its object alive.
var mobs: Mobs
## Enemy id -> Kind, for every definition whose behaviour is ours now.
var _taught: Dictionary = {}
## The weights the director buys by on this level, its own dictionary, and what they were before the warband had a say.
var _fauna: Dictionary = {}
var _fauna_before: Dictionary = {}


func _mod_init() -> void:
	api.declare("warband.hero", "`world, player` (body reference), `character` and mutable `profile`: what the warband knows of "
		+ "a hero (heroes.gd names every key); asked once a hero")
	api.declare("warband.boss", "`world, enemy` (slot), `player` (body reference: its prey), `last` (attack id) and mutable `scores` "
		+ "(attack id -> how good it is now): a boss is about to choose its next attack, the highest wins")
	Attacks.new(api).register()
	# The game's own flocks would take the light ones away from their squads: who is of a flock was settled as the world was
	# made, before the run and its modifiers.
	api.modifier({"id": ID, "rules": {"enemy_flock_from": 0.0}, "hooks": {
		"run.tick": _tick,
		"director.rate": _rate,
		"projectile.launch": _launched,
		"projectile.end": _ended,
		"enemy.killed": _killed,
		"ability.used": _cast,
		"damage.after": _hurt,
		"run.load": _load,
	}})
	# These come after the game's own and other mods': they get the last word on where a blow goes.
	api.on("boss.phase", _phase, LAST)
	api.on("enemy.telegraph", _telegraph, LAST)
	# A run without the modifier has to undo the last one, so these always run.
	api.on("run.started", _begin, -LAST)
	api.on("level.changed", _arrive)
	api.on("level.fauna", _live, LAST)


func _on() -> bool:
	return mind != null and RunOptions.has(ID)


func _begin(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if not world.is_server:
		return
	_forget_all(world)
	if RunOptions.has(ID):
		_teach(world)


## A new level: another Level, other enemies, the same heroes.
func _arrive(_ctx: Dictionary) -> void:
	if _on():
		mind.forget()


func _teach(world: World) -> void:
	var kinds: Array[Kind] = []
	for def: EnemyDef in world.enemies.defs:
		kinds.append(Kind.new(def))
	mind = Mind.new(world, kinds)
	shots = Shots.new(mind)
	bosses = Bosses.new(mind, shots)
	mobs = Mobs.new(mind)
	for kind in kinds:
		if kind.role == Kind.Role.STILL:
			continue
		_taught[kind.def.id] = kind
		kind.def.behavior = bosses.act if kind.role == Kind.Role.BOSS else mobs.act
		# They share one mind and throw dice: on the main thread only.
		kind.def.behavior_apart = false


func _forget_all(world: World) -> void:
	for id: String in _taught:
		var kind: Kind = _taught[id]
		kind.def.behavior = kind.own
		kind.def.behavior_apart = kind.own_apart
	if not _taught.is_empty():
		# The enemies' step reads the definitions into tables only every other tick, and would ask for a behaviour that is
		# not there any more: with an empty table it reads them again at once.
		world.enemies.kinds.rise.clear()
	_taught.clear()
	_fauna.merge(_fauna_before, true)
	mind = null
	shots = null
	bosses = null
	mobs = null


func _tick(ctx: Dictionary) -> void:
	if mind != null and mind.world == ctx.world:
		mind.step(ctx.delta)


func _rate(_ctx: Dictionary) -> void:
	if mind != null:
		_choose_sorts()


## Who lives on a new level. The dictionary is kept: the heroes may change while it is played.
func _live(ctx: Dictionary) -> void:
	_fauna = ctx.weights
	_fauna_before = _fauna.duplicate()


## More of those who are good against the heroes there are (Heroes "sends"), as many in all as ever.
func _choose_sorts() -> void:
	for id: String in _fauna_before:
		var def: EnemyDef = Content.enemies.get(id)
		if def == null or not _taught.has(id):
			continue
		var share := 0.0
		for foe: Mind.Foe in mind.foes.values():
			share += float((foe.profile.sends as Dictionary).get((_taught[id] as Kind).role, 1.0)) / mind.foes.size()
		_fauna[id] = float(_fauna_before[id]) * (share if share > 0.0 else 1.0)


func _ended(ctx: Dictionary) -> void:
	if shots != null:
		shots.ended(ctx)


func _killed(ctx: Dictionary) -> void:
	if mind != null and ctx.attacker.kind == "player":
		mind.fell(ctx.attacker.id, ctx.enemy, ctx.position)


func _launched(ctx: Dictionary) -> void:
	if mind == null:
		return
	if ctx.by_player:
		mind.threats.launched(ctx)
	elif ctx.owner.get("kind", "") == "enemy":
		shots.launched(ctx)


## A hero spoils the ground (heroes.gd "fields").
func _cast(ctx: Dictionary) -> void:
	if mind == null or ctx.caster.kind != "player":
		return
	var foe: Variant = mind.foes.get(ctx.caster.id)
	if foe == null:
		return
	var field: Array = foe.field_of(ctx.ability)
	if not field.is_empty():
		mind.threats.spoil(foe.at, field[0], field[1])


func _hurt(ctx: Dictionary) -> void:
	if bosses != null:
		bosses.hurt(ctx)


func _phase(ctx: Dictionary) -> void:
	if _on():
		bosses.phase(ctx)


func _telegraph(ctx: Dictionary) -> void:
	var slot := int(ctx.enemy)
	if not _on() or ctx.cancel or slot < 0 or (ctx.telegraph as Dictionary).get("friendly", false):
		return
	var e: EnemyWorld = ctx.world.enemies
	if e.defs[e.etype[slot]].boss.is_empty():
		shots.telegraphed(ctx)
	else:
		bosses.telegraphed(ctx)


## A run saved before 1.2.0 holds the limit the Warband had then, and beside it the server's own ("most").
func _load(ctx: Dictionary) -> void:
	var kept: Variant = ctx.data.get(ID)
	if kept is not Dictionary:
		return
	var director: Director = ctx.world.director
	var most := int(kept.get("most", director.max_enemies))
	# Only where the limit found is the one this run was saved with: a server's own may have been set anew since.
	if director.max_enemies == mini(most, OLD_LIMIT):
		director.max_enemies = most
