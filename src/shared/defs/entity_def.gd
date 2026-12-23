class_name EntityDef
extends RefCounted
## A networked thing of a mod's own that is neither an enemy nor a map object: a turret, a payload to escort, a totem, a
## trap, somebody to talk to. Registered on both sides (ModApi.entity); the server spawns and moves them (Entities),
## clients draw them.

var id := ""
var name_key := ""
## The body shots, blows and enemies meet: an upright cylinder standing on the entity's position, metres.
var radius := 0.5
var height := 1.6
## 0: it cannot be hurt, nothing targets it and it has no health bar.
var health := 0.0
## Whom it stands with, as EnemyDef.side: "players" with them, "" hostile to them, any other string a faction of its own.
var side := "players"
## Players and enemies run into it.
var solid := false
## Metres a second of Entities.move without a time; 0: it jumps there.
var speed := 0.0
## Seconds until it is removed; 0: none.
var lifetime := 0.0
## It goes on to the next level, near its owner.
var keep := false
## Server: func(world: World, entity: Dictionary, delta: float), every enemy step.
var tick: Callable
## Server: func(world: World, entity: Dictionary, hit: Dictionary): it was hurt. hit: attacker, amount, type, tags, killed.
var on_hit: Callable
## Server: func(world: World, entity: Dictionary, attacker: Dictionary): its health ran out. It is removed after, unless a
## handler has given it health again.
var on_death: Callable
## Numbers of your own for your callables.
var values: Dictionary = {}
# --- The interact key --------------------------------------------------------
## Server: func(world: World, player: Player, entity: Dictionary): the player used it. Without it nothing to use.
var use: Callable
## The line by the interact key: a text key, or on the client func(world, player, entity) -> String ("" offers nothing).
var hint: Variant = ""
## Metres from its side within which it can be used.
var use_reach := 2.5
# --- Looks (clients) ---------------------------------------------------------
## func(def: EntityDef, entity: Dictionary) -> Node3D: a look of the mod's own, standing on its origin, facing -Z.
var view: Callable
## Or a .glb (relative to the mod's folder), its origin on the ground; without either, a plain cylinder.
var model := ""
var scale := 1.0
## Of the plain cylinder and of its mark on the minimap.
var color := Color(0.35, 0.75, 0.9)
## func(node: Node3D, entity: Dictionary), when it appears (also for one who joins) and when its state or health changes.
var update: Callable
## Its mark on the minimap: "dot" or "" (none).
var mark := "dot"
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "ENTITY_%s_NAME" % id.to_upper()))
	radius = clampf(float(d.get("radius", radius)), 0.05, 20.0)
	height = clampf(float(d.get("height", height)), 0.05, 50.0)
	health = maxf(float(d.get("health", 0.0)), 0.0)
	side = str(d.get("side", side))
	solid = bool(d.get("solid", false))
	speed = maxf(float(d.get("speed", 0.0)), 0.0)
	lifetime = maxf(float(d.get("lifetime", 0.0)), 0.0)
	keep = bool(d.get("keep", false))
	tick = d.get("tick", Callable())
	on_hit = d.get("on_hit", Callable())
	on_death = d.get("on_death", Callable())
	values = d.get("values", {})
	use = d.get("use", Callable())
	hint = d.get("hint", "")
	use_reach = maxf(float(d.get("use_reach", use_reach)), 0.0)
	view = d.get("view", Callable())
	model = str(d.get("model", ""))
	scale = float(d.get("scale", 1.0))
	color = d.get("color", color)
	update = d.get("update", Callable())
	mark = str(d.get("mark", mark))
	mod_id = p_mod_id
