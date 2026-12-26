extends RefCounted
## Aim: whatever the warband fires or brings down goes where the hero will be, not where they are. How far ahead is
## what the hero has taught them (Foe.steady): whoever dances on the spot is shot at where they dance.
##
## The heroes see every blow on the ground coming as before: it is only shown elsewhere.

const Foe := preload("foe.gd")
const Lessons := preload("lessons.gd")
const Mind := preload("mind.gd")

## The share of a shot's scatter that is left. They know where the hero is going; their hands are no steadier than ever.
const SCATTER := 1.0
## A shot is thrown the harder the farther it has to go, so that it is there within this many seconds, but no faster than so
## many times its usual speed: whoever sees it coming still has the time to step aside. At one who soars everything is
## thrown harder yet: it has the longest way to go.
const THERE_IN := 0.7
const HARDEST := 1.4
const HARDEST_UP := 1.8
## No blow on the ground is brought down farther ahead of the hero than this, metres, and it is meant for this share of
## its windup: the hero turns when the warning appears.
const MOST_AHEAD := 7.0
const GROUND_SHARE := 0.8
## A shot with this key in its data is aimed already.
const AIMED := "warband_aimed"
## In the data of a led shot: [peer it is meant for, which of Lessons.LEADS].
const MEANT := "warband_meant"
## In the data of a shot that is to burst in the air: true.
const FUSED := "warband_fused"

var mind: Mind
## Seconds the shot aimed last will fly; 0 if it goes as it went.
var flight := 0.0


func _init(p_mind: Mind) -> void:
	mind = p_mind


## "projectile.launch" of an enemy's basic attack.
func launched(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var e := world.enemies
	var slot := int(ctx.owner.id)
	if ctx.cancel or (ctx.data as Dictionary).has(AIMED) or slot >= e.size or e.side_of(slot) != "":
		return
	if e.defs[e.etype[slot]].projectile != ctx.projectile:
		return
	var foe: Foe = mind.foes.get(e.strike_peer[slot])
	if foe == null:
		return
	var seat: Dictionary = e.memories[slot].get("warband", {})
	var which := int(seat.get("lead", 0))
	ctx.velocity = led(world, foe, ctx.position, ctx.velocity, float(ctx.gravity), Lessons.LEADS[which])
	_fuse(ctx, foe)
	ctx.data[MEANT] = [foe.peer, which]


## "projectile.end": whether the way it was led has found the hero.
func ended(ctx: Dictionary) -> void:
	var meant: Variant = (ctx.data as Dictionary).get(MEANT)
	if meant == null:
		return
	var foe: Foe = mind.foes.get(meant[0])
	var hit: bool = ctx.target.kind == "player"
	if ctx.reason == "expired" and (ctx.data as Dictionary).has(FUSED):
		var def: ProjectileDef = Content.projectiles[ctx.projectile]
		hit = not (ctx.world as World).projectiles.explode(ctx.owner, false, ctx.position, def.splash_radius, ctx.damage,
			def.damage_type, 0.0, def.color).is_empty()
	# Nothing is learnt from one who stands: every lead is the same there.
	if foe != null and foe.course() != Vector3.ZERO:
		foe.lessons.shot(meant[1], hit)


## `velocity`, of a shot from `from` at where the hero stands, turned to where they will be, and as hard as it takes to get
## there in time. How long it will fly is in `flight`.
func led(world: World, foe: Foe, from: Vector3, velocity: Vector3, gravity: float, lead: float) -> Vector3:
	var usual := velocity.length()
	# What comes down in an arc is meant for the feet, where it bursts; for one in the air there is nothing to burst on.
	var at_feet := gravity > 0.0 and foe.height <= Foe.OFF
	var chest := Vector3(0.0, 0.1 if at_feet else 1.1 * world.size_of_player(foe.peer), 0.0)
	var speed := clampf(from.distance_to(foe.player.position) / THERE_IN, usual,
		usual * (HARDEST_UP if foe.soaring else HARDEST))
	# As the game has aimed it: what is off from that is its scatter.
	var plain := foe.player.position + (Vector3(0.0, 0.1, 0.0) if gravity > 0.0 else chest)
	var straight := ProjectileMotion.aim(from, plain, usual, gravity)
	flight = 0.0
	if straight == Vector3.ZERO:
		return velocity
	var time := 0.0
	var goal := foe.player.position
	var aimed := ProjectileMotion.aim(from, goal + chest, speed, gravity)
	if aimed == Vector3.ZERO:
		return velocity
	for k in 3:
		# The flight's length along the ground is what takes the time.
		var pace := Vector2(aimed.x, aimed.z).length() if gravity > 0.0 else speed
		var way := goal + chest - from
		time = (Vector2(way.x, way.z).length() if gravity > 0.0 else way.length()) / maxf(pace, 1.0)
		goal = foe.player.position.lerp(foe.ahead(time), lead)
		var next := ProjectileMotion.aim(from, goal + chest, speed, gravity)
		if next == Vector3.ZERO:
			return velocity
		aimed = next
	if gravity <= 0.0 and not _clear(world, from, goal + chest):
		return velocity
	flight = time
	var scatter := Quaternion(straight.normalized(), velocity.normalized())
	return Quaternion.IDENTITY.slerp(scatter, SCATTER) * aimed


## A shot that bursts on the ground would do nothing to a hero in the air whom it just misses: it bursts where it should have
## met them.
func _fuse(ctx: Dictionary, foe: Foe) -> void:
	if foe.height <= Foe.OFF or flight <= 0.0 or (Content.projectiles[ctx.projectile] as ProjectileDef).splash_radius <= 0.0:
		return
	ctx.life = flight
	ctx.data[FUSED] = true


## "enemy.telegraph" of one that is no boss: its circle or cone goes where its prey is going.
func telegraphed(ctx: Dictionary) -> void:
	var t: Dictionary = ctx.telegraph
	if ctx.cancel or int(ctx.enemy) < 0 or t.get("friendly", false):
		return
	var foe := mind.nearest_foe(t.points[0])
	# Far below a hero who soars it would hit nobody, and take whoever steps out of it into their reach.
	if foe != null and foe.soaring and t.shape == "circle" and foe.height > (Content.enemy_attacks[t.attack] as EnemyAttackDef).reach_up:
		ctx.cancel = true
		return
	bring_down(ctx.world, t, foe)


## Moves a blow that was meant for where `foe` stands to where they will be as it lands.
func bring_down(world: World, t: Dictionary, foe: Foe) -> void:
	if foe == null:
		return
	var def: EnemyAttackDef = Content.enemy_attacks[t.attack]
	match str(t.shape):
		"circle":
			if def.at == "target":
				t.points = [spot(world, foe, float(t.windup))]
			elif def.at == "players":
				t.points = (t.points as Array).map(func(p: Vector3) -> Vector3:
					var under := mind.nearest_foe(p)
					return spot(world, under, float(t.windup)) if under else p)
		"leap", "dive":
			var to := spot(world, foe, float(t.windup))
			var meant: Vector3 = t.points[0]
			# One that goes for a hero up in the air is not brought down to the ground.
			if meant.y - ground(world, meant).y > Foe.ALOFT:
				to.y = maxf(foe.ahead(float(t.windup) * GROUND_SHARE).y, to.y)
			t.points = [to]


## The ground where a hero will be in `seconds`, no farther from where they are than a blow may lead.
func spot(world: World, foe: Foe, seconds: float) -> Vector3:
	var way := foe.ahead(seconds * GROUND_SHARE) - foe.player.position
	way.y = 0.0
	return ground(world, foe.player.position + way.limit_length(MOST_AHEAD))


static func ground(world: World, p: Vector3) -> Vector3:
	p = world.level.clamp_inside(p)
	return Vector3(p.x, world.level.height_at(p.x, p.z), p.z)


## Nothing of the level between two points, looked at every metre and a half.
static func _clear(world: World, a: Vector3, b: Vector3) -> bool:
	var n := ceili(a.distance_to(b) / 1.5)
	for k in range(1, n):
		var q := a.lerp(b, float(k) / n)
		if world.level.height_at(q.x, q.z) > q.y:
			return false
	return true
