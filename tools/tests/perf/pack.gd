extends RefCounted
## Shared by the horde measurements (horde.gd, horde_client.gd): players on the run, spiders and nothing else after them.

const RUN_SPEED := 5.0  # a spider walks at 4 and cuts the corners
const CIRCLE := 18.0


static func begin(sim: Node) -> void:
	sim._world.director.bench_enemies = 0
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	sim._world.enemies.clear()


## Where player k's circle is: a spiral out from the middle of the map, about 25 m from one to the next.
static func centre(k: int) -> Vector3:
	var a := k * 2.39996
	return Vector3(cos(a), 0.0, sin(a)) * 22.0 * sqrt(float(k))


static func run(sim: Node) -> void:
	for k in sim.PEERS.size():
		var p: Player = sim._world.players[sim.PEERS[k]]
		var a: float = sim._tick * sim.DT * RUN_SPEED / CIRCLE + k * PI * 0.7
		var at := centre(k) + Vector3(cos(a), 0.0, sin(a)) * CIRCLE
		at.y = sim._world.level.height_at(at.x, at.z)
		p.position = at
		p.yaw = a
		p.alive = true


## Brings the pack up to `n`, the new ones 10 to 60 m from a player, the same share for each.
static func grow(sim: Node, n: int) -> void:
	var e: EnemyWorld = sim._world.enemies
	sim._world.director.max_enemies = n
	var k := 0
	while e.alive_count < n:
		var p: Player = sim._world.players[sim.PEERS[k % sim.PEERS.size()]]
		var a := randf() * TAU
		var r := sqrt(lerpf(100.0, 3600.0, randf()))
		var at: Vector3 = sim._world.level.clamp_inside(p.position + Vector3(cos(a) * r, 0.0, sin(a) * r))
		at.y = sim._world.level.height_at(at.x, at.z)
		var i := e.spawn("spider", at, {}, 1.0)
		if i < 0:
			break
		e.settle(i)
		k += 1


## A top-down picture of the living enemies (orange) and the players (white), `scale` pixels a metre, over the ground
## shaded by height. Drawn from positions, so it needs no window.
static func picture(sim: Node, path: String, scale := 6) -> void:
	var level: Level = sim._world.level
	var half := level.map_half
	var side := int(half * 2.0 * scale)
	var img := Image.create_empty(side, side, false, Image.FORMAT_RGB8)
	for y in range(0, side, scale):
		for x in range(0, side, scale):
			var h := level.height_at((x + scale * 0.5) / scale - half, (y + scale * 0.5) / scale - half)
			var g := clampf(0.10 + h * 0.035, 0.04, 0.45)
			img.fill_rect(Rect2i(x, y, scale, scale), Color(g, g, g * 1.1))
	var dot := func(p: Vector3, r: float, color: Color) -> void:
		var px := int((p.x + half) * scale - r)
		var py := int((p.z + half) * scale - r)
		img.fill_rect(Rect2i(px, py, int(r * 2.0), int(r * 2.0)), color)
	var e: EnemyWorld = sim._world.enemies
	for i in e.size:
		if e.alive[i] == 1:
			dot.call(e.pos[i], maxf(e.radius_of(i) * scale * 0.6, 1.0), Color(1.0, 0.45, 0.06))
	for peer: int in sim.PEERS:
		dot.call((sim._world.players[peer] as Player).position, scale * 0.8, Color.WHITE)
	img.save_png(path)
