extends RefCounted
## The shapes of the Hollow's land (hollow_plan.gd): what the floor does in each hall and along the galleries, and the
## forms of the vault over it. Each hall has land of its own, so that one frame tells which it is: rubble come down
## with the roof at the mouth, a square working pit in the quarry, rimmed pools round the lake, humps of buried root in
## the stone forest, brood pits in the nest, a high ledge round the deepest hall.
##
## Pure: the server and every client draw the same from the same plan, and every sample reads only its own place.

enum Kind { MOUND, BOWL, RIDGE, RING, FAN, PIT, BANK, TRENCH, DOME, LOBE, RIBS }

## The ledge of the deepest hall starts this far from its middle: past the room the boss needs.
const LEDGE := 31.0


## One shape: where it is and how far it reaches.
class Shape:
	extends RefCounted
	var kind := 0
	var at := Vector2.ZERO
	var b := Vector2.ZERO
	var way := Vector2.RIGHT
	var r := 4.0
	var r2 := 0.0
	var h := 1.0
	## Ring: the ways through it, [angle, half width], radians: there it is a long ramp. Fan: [angle, half width].
	var gaps: Array = []
	## What it can touch.
	var box := Rect2()

	func near(c: Vector2, reach: float) -> Shape:
		at = c
		box = Rect2(c - Vector2.ONE * reach, Vector2.ONE * reach * 2.0)
		return self

	func along(from: Vector2, to: Vector2, reach: float) -> Shape:
		at = from
		b = to
		way = (to - from).normalized()
		box = Rect2(from, Vector2.ZERO).expand(to).grow(reach)
		return self

	## How much it lifts the floor at (x, z), metres.
	func ground(x: float, z: float) -> float:
		var dx := x - at.x
		var dz := z - at.y
		var out := 0.0
		# Not a match: this runs on several threads (godotengine/godot#124010).
		if kind == Kind.MOUND:
			var q := maxf(1.0 - (dx * dx + dz * dz) / (r * r), 0.0)
			out = h * q * q
		elif kind == Kind.BOWL:
			var d := sqrt(dx * dx + dz * dz)
			var lip := 1.0 - (d - r - 0.6) * (d - r - 0.6) / 1.96
			var dip := 1.0 - d * d / (r * r)
			out = r2 * maxf(lip, 0.0) - h * maxf(dip, 0.0)
		elif kind == Kind.RIDGE:
			out = _ridge(dx, dz)
		elif kind == Kind.RING:
			out = _ring(dx, dz)
		elif kind == Kind.FAN:
			var d := sqrt(dx * dx + dz * dz)
			if d > r:
				var away := absf(angle_difference(atan2(dz, dx), float(gaps[0][0])))
				var half := float(gaps[0][1])
				out = h * LevelNoise.smooth(r, r2, d) * (1.0 - LevelNoise.smooth(half * 0.55, half, away))
		elif kind == Kind.PIT:
			var u := absf(dx * way.x + dz * way.y) - r
			var v := absf(dz * way.x - dx * way.y) - r2
			var inside := -maxf(u, v)
			if inside > 0.0:
				out = -h * (LevelNoise.smooth(0.0, 1.0, inside) + LevelNoise.smooth(2.6, 3.6, inside))
		elif kind == Kind.BANK or kind == Kind.TRENCH:
			out = _side(dx, dz)
		return out

	func _ridge(dx: float, dz: float) -> float:
		var t := _along(dx, dz)
		var off := Vector2(dx, dz).distance_to((b - at) * t)
		var q := maxf(1.0 - off * off / (r * r), 0.0)
		return h * q * q * LevelNoise.smooth(0.0, 0.22, t) * (1.0 - LevelNoise.smooth(0.7, 1.0, t))

	func _ring(dx: float, dz: float) -> float:
		var d := sqrt(dx * dx + dz * dz)
		var through := 0.0
		var angle := atan2(dz, dx)
		for gap: Array in gaps:
			var away := absf(angle_difference(angle, float(gap[0])))
			through = maxf(through, 1.0 - LevelNoise.smooth(float(gap[1]) * 0.7, float(gap[1]) * 1.3, away))
		var wall := LevelNoise.smooth(r, r + 2.0, d)
		var ramp := clampf((d - r + 4.5) / 9.0, 0.0, 1.0)
		return h * lerpf(wall, ramp, through) * (1.0 - LevelNoise.smooth(r2, r2 + 2.0, d))

	## A bank or a cleft along one side of a line: the side is the sign of `r`, its distance from the line the size.
	func _side(dx: float, dz: float) -> float:
		var span := at.distance_to(b)
		var s := dx * way.x + dz * way.y
		var off := dz * way.x - dx * way.y
		if r < 0.0:
			off = -off
		var from := absf(r)
		if s <= 0.0 or s >= span or off <= from:
			return 0.0
		var ends := LevelNoise.smooth(0.0, 6.0, s) * (1.0 - LevelNoise.smooth(span - 6.0, span, s))
		var rise := LevelNoise.smooth(from, from + 1.6, off)
		if kind == Kind.BANK:
			return h * rise * ends
		return -h * rise * (1.0 - LevelNoise.smooth(r2, r2 + 1.6, off)) * ends

	## How much it lifts the vault at (x, z), metres (below 0: a hanging form).
	func roof(x: float, z: float) -> float:
		var dx := x - at.x
		var dz := z - at.y
		# Not a match: this runs on several threads (godotengine/godot#124010).
		if kind == Kind.DOME:
			var q := 1.0 - (dx * dx + dz * dz) / (r * r)
			return h * q if q > 0.0 else 0.0
		elif kind == Kind.LOBE:
			var q := 1.0 - (dx * dx + dz * dz) / (r * r)
			return -h * q * q if q > 0.0 else 0.0
		elif kind == Kind.RIBS:
			var s := dx * way.x + dz * way.y
			var off := absf(dz * way.x - dx * way.y)
			if s < 0.0 or s > at.distance_to(b) or off > r:
				return 0.0
			var rib := maxf(cos(TAU * s / r2), 0.0)
			rib *= rib * rib
			return -h * rib * rib
		return 0.0

	func _along(dx: float, dz: float) -> float:
		var span := b - at
		return clampf((dx * span.x + dz * span.y) / maxf(span.length_squared(), 0.01), 0.0, 1.0)


static func _shape(kind: int, h: float, r: float, r2: float = 0.0) -> Shape:
	var s := Shape.new()
	s.kind = kind
	s.h = h
	s.r = r
	s.r2 = r2
	return s


## Every shape of the run's land, in a fixed order. `plan` is the HollowPlan.Plan, its halls and galleries already set.
static func of(plan: RefCounted) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = plan.seed + 3
	var out: Array = []
	var along: Vector2 = plan.along
	var across: Vector2 = plan.across
	for id: String in plan.halls:
		var hall: RefCounted = plan.halls[id]
		var c: Vector2 = hall.at
		var size: float = hall.r
		match hall.kind:
			"mouth":
				# What fell with the roof lies round the landing, none of it on it.
				out.append(_shape(Kind.MOUND, 2.1, 6.5).near(c + across * 21.5, 6.5))
				out.append(_shape(Kind.MOUND, 1.2, 5.5).near(c - across * 20.0, 5.5))
				out.append(_shape(Kind.MOUND, 0.9, 5.0).near(c + (across * 0.7 - along).normalized() * 21.0, 5.0))
				# Humps of it between the four ways one first looks, so that the floor has a middle distance.
				for corner: Vector2 in [across + along, along - across, -across - along]:
					var dir := corner.normalized()
					if _between_doors(plan, id, dir):
						out.append(_shape(Kind.MOUND, rng.randf_range(2.2, 2.7), 6.5).near(c + dir * 21.5, 6.5))
			"fork":
				var away: Vector2 = plan.free_way(id, c - (plan.halls.mouth.at as Vector2), 0.7)
				if id == "left":
					# A boss of flowstone.
					out.append(_shape(Kind.MOUND, 2.3, 6.5).near(c + away * (size - 5.0), 6.5))
					out.append(_shape(Kind.MOUND, 1.1, 4.0).near(c + away.rotated(0.55) * (size - 4.0), 4.0))
				else:
					# A shelf the ancients camped on.
					var shelf := _shape(Kind.FAN, 1.25, size - 6.0, size - 4.4).near(c, size + 8.0)
					shelf.gaps = [[away.angle(), 0.95]]
					out.append(shelf)
			"lake":
				_fan(out, plan, id, rng, 2.2)
				# Rimmed pools one beside another along the far shore.
				var shore: Vector2 = plan.free_way(id, c - (plan.halls.mouth.at as Vector2), 0.5)
				for k in 4:
					var turn := (k - 1.5) * 0.42
					var at := c + shore.rotated(turn) * (size * (0.7 + 0.05 * (k % 2)))
					var wide := rng.randf_range(2.4, 3.4)
					out.append(_shape(Kind.BOWL, 0.34, wide, 0.34).near(at, wide + 2.0))
			"quarry":
				_fan(out, plan, id, rng, 2.4)
				var work: Vector2 = plan.free_way(id, across, 0.45)
				var pit := _shape(Kind.PIT, 0.55, 9.0, 6.5).near(c + work * (size * 0.34), 12.0)
				pit.way = work.orthogonal()
				out.append(pit)
			"forest":
				var heart: Vector2 = plan.heart(id)
				var turn := rng.randf() * TAU
				for k in 6:
					var dir := Vector2.from_angle(turn + TAU * k / 6.0 + rng.randf_range(-0.2, 0.2))
					var from := heart + dir * 3.0
					var to := heart + dir * rng.randf_range(13.0, 20.0)
					out.append(_shape(Kind.RIDGE, rng.randf_range(0.8, 1.25), 3.0).along(from, to, 3.0))
				_fan(out, plan, id, rng, 1.8)
			"nest":
				var turn := rng.randf() * TAU
				var dug := 0
				for k in 9:
					var at := c + Vector2.from_angle(turn + TAU * k / 9.0) * (size * rng.randf_range(0.35, 0.68))
					if dug >= 5 or (id == "low" and at.distance_to(plan.well) < 16.0):
						continue
					dug += 1
					var wide := rng.randf_range(3.2, 4.6)
					out.append(_shape(Kind.BOWL, 0.9, wide, 0.5).near(at, wide + 2.0))
			"deep":
				var ledge := _shape(Kind.RING, 1.7, LEDGE, 90.0).near(c, size + 12.0)
				ledge.gaps = [[(-along).angle(), 0.24], [across.angle(), 0.2]]
				for angle: float in plan.doors(id):
					ledge.gaps.append([angle, 0.3])
				out.append(ledge)
				_fan(out, plan, id, rng, 2.6)
			"nook":
				if id == "nook_a":
					out.append(_shape(Kind.MOUND, 0.7, 4.5).near(c + plan.free_way(id, along, 0.6) * 5.0, 4.5))
				else:
					out.append(_shape(Kind.BOWL, 0.55, 3.6, 0.3).near(c + plan.free_way(id, along, 0.6) * 4.0, 5.6))
		if id == "low":
			# The Well has a lip, broken in two places.
			var lip := _shape(Kind.RING, 0.45, 7.8, 8.6).near(plan.well, 12.0)
			var turn := rng.randf() * TAU
			lip.gaps = [[turn, 0.55], [wrapf(turn + PI, -PI, PI), 0.55]]
			out.append(lip)
		if size >= 20.0:
			# The vault of a great hall is a dome, with lobes of rock hanging in it.
			out.append(_shape(Kind.DOME, 9.0 if id == "deep" else 6.0, size).near(c, size))
			var turn := rng.randf() * TAU
			for k in 3:
				var at := c + Vector2.from_angle(turn + TAU * k / 3.0) * (size * 0.6)
				if id in ["mouth", "deep"] and at.distance_to(c) < 22.0:
					continue
				var wide := rng.randf_range(5.0, 7.5)
				out.append(_shape(Kind.LOBE, rng.randf_range(3.0, 4.5), wide).near(at, wide))
	_galleries(out, plan)
	return out


## Whether no way comes into the hall towards `dir`.
static func _between_doors(plan: RefCounted, id: String, dir: Vector2) -> bool:
	for door: float in plan.doors(id):
		if absf(angle_difference(dir.angle(), door)) < 0.45:
			return false
	return true


## A slope of broken stone running up to a wall, where no way comes in.
static func _fan(out: Array, plan: RefCounted, id: String, rng: RandomNumberGenerator, high: float) -> void:
	var hall: RefCounted = plan.halls[id]
	var size: float = hall.r
	var dir: Vector2 = plan.free_way(id, Vector2.from_angle(rng.randf() * TAU), 0.75)
	var fan := _shape(Kind.FAN, high, size - 9.0, size + 1.0).near(hall.at, size + 10.0)
	fan.gaps = [[dir.angle(), 0.5]]
	out.append(fan)


## The ribbed ways to the two upper halls, the banks beside the ways down from them, the cleft beside the last one.
static func _galleries(out: Array, plan: RefCounted) -> void:
	for pair: String in ["left>west", "right>east"]:
		var leg: PackedVector2Array = plan.gallery_run(pair)
		for i in 2:
			out.append(_shape(Kind.RIBS, 2.2, 9.5, plan.RIB_EVERY).along(leg[i], leg[i + 1], 9.5))
	for bank: Array in [["west>low", 4.6, 0.95], ["east>side", -4.4, 0.85], ["mouth>left", -5.0, 0.8]]:
		var leg: PackedVector2Array = plan.gallery_run(bank[0])
		for i in 2:
			out.append(_shape(Kind.BANK, float(bank[2]), float(bank[1])).along(leg[i], leg[i + 1], 14.0))
	var last: PackedVector2Array = plan.gallery_run("low>deep")
	for i in 2:
		out.append(_shape(Kind.TRENCH, 1.15, 4.8, 7.6).along(last[i], last[i + 1], 12.0))
