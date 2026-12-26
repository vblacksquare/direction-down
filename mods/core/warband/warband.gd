extends RefCounted
## The heads of the enemies. They fight in squads with a plan (squad.gd), each by what its body is good for (kind.gd,
## mobs.gd), know the heroes they are up against (heroes.gd, foe.gd) and learn from how they fall (lessons.gd), get out of
## the way of what is fired at them (threats.gd) and aim where the hero will be (shots.gd). Bosses choose their attacks
## themselves (bosses.gd) and have a few of their own (attacks.gd).
##
## The run modifier "mindless" (run_options.gd) leaves all of it out: then there are the game's moods, flocks and hordes
## (EnemyTactics, SwarmMind), and many times as many enemies. An enemy whose definition says `"warband": false` is left out
## in every run.
##
## An enemy with a behaviour of its own is no part of flocks and moods. So the behaviours are put into the definitions as a
## run begins, and the old ones back as the next one does.

const Attacks := preload("attacks.gd")
const Bosses := preload("bosses.gd")
const Kind := preload("kind.gd")
const Mind := preload("mind.gd")
const Mobs := preload("mobs.gd")
const Shots := preload("shots.gd")

## The run modifier without it.
const MINDLESS := "mindless"
## After every other handler of a hook.
const LAST := 900

var api: ModApi
var mind: Mind
var shots: Shots
var bosses: Bosses
## Held here: a behaviour in a definition does not keep its object alive.
var mobs: Mobs
## Enemy id -> Kind, for every definition whose behaviour is ours now.
var _taught: Dictionary = {}
## The weights the director buys by on this level, its own dictionary, and what they were before that.
var _fauna: Dictionary = {}
var _fauna_before: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	Attacks.new(api).register()
	api.on("run.tick", _tick)
	api.on("director.rate", _rate)
	api.on("projectile.launch", _launched)
	api.on("projectile.end", _ended)
	api.on("enemy.killed", _killed)
	api.on("ability.used", _cast)
	api.on("damage.after", _hurt)
	# These come after the game's own and other mods': they get the last word on where a blow goes.
	api.on("boss.phase", _phase, LAST)
	api.on("enemy.telegraph", _telegraph, LAST)
	api.on("run.started", _begin, -LAST)
	api.on("level.changed", _arrive)
	api.on("level.fauna", _live, LAST)
	# A mod read again brings definitions of its own, which nobody has taught yet.
	api.on("mods.reloaded", func(ctx: Dictionary) -> void:
		if mind != null and mind.world == ctx.world:
			_begin(ctx))


func _begin(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if not world.is_server:
		return
	_forget_all(world)
	if not RunOptions.has(MINDLESS):
		_teach(world)
	# Who flocks was settled as the world was made: nobody with a head of its own does.
	world.enemies.mind.read_kinds()


## A new level: another Level, other enemies, the same heroes.
func _arrive(ctx: Dictionary) -> void:
	if _thinks(ctx):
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


## Whether the enemies of this world have their heads.
func _thinks(ctx: Dictionary) -> bool:
	return mind != null and mind.world == ctx.world


## Whether the enemy in `slot` has: one of a kind that is left out has not.
func _is_ours(ctx: Dictionary, slot: int) -> bool:
	return _thinks(ctx) and slot >= 0 and (ctx.world as World).enemies.def_of(slot).warband


func _tick(ctx: Dictionary) -> void:
	if _thinks(ctx):
		mind.step(ctx.delta)


func _rate(ctx: Dictionary) -> void:
	if _thinks(ctx):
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
	if _thinks(ctx):
		shots.ended(ctx)


func _killed(ctx: Dictionary) -> void:
	if _thinks(ctx) and ctx.attacker.kind == "player":
		mind.fell(ctx.attacker.id, ctx.enemy, ctx.position)


func _launched(ctx: Dictionary) -> void:
	if not _thinks(ctx):
		return
	if ctx.by_player:
		mind.threats.launched(ctx)
	elif ctx.owner.get("kind", "") == "enemy" and _is_ours(ctx, ctx.owner.id):
		shots.launched(ctx)


## A hero spoils the ground (heroes.gd "fields").
func _cast(ctx: Dictionary) -> void:
	if not _thinks(ctx) or ctx.caster.kind != "player":
		return
	var foe: Variant = mind.foes.get(ctx.caster.id)
	if foe == null:
		return
	var field: Array = foe.field_of(ctx.ability)
	if not field.is_empty():
		mind.threats.spoil(foe.at, field[0], field[1])


func _hurt(ctx: Dictionary) -> void:
	if _thinks(ctx):
		bosses.hurt(ctx)


func _phase(ctx: Dictionary) -> void:
	if _is_ours(ctx, ctx.enemy):
		bosses.phase(ctx)


func _telegraph(ctx: Dictionary) -> void:
	var slot := int(ctx.enemy)
	if not _is_ours(ctx, slot) or ctx.cancel or (ctx.telegraph as Dictionary).get("friendly", false):
		return
	var e: EnemyWorld = ctx.world.enemies
	if e.defs[e.etype[slot]].boss.is_empty():
		shots.telegraphed(ctx)
	else:
		bosses.telegraphed(ctx)
