extends RefCounted
## The two wires of a span between poles of the Barren Fields, as points: what the client draws
## (barren_fields_ground.gd) and what the plan looks at (barren_fields_plan.gd). A span is [from, to, broken]; a broken
## one hangs steeply from its pole and lies the last of the way on the ground.

const SEGMENTS := 20
## The two wires run this far to either side of the middle of the cross bar, metres.
const APART := 0.75


## The points of each of the two wires, none under the land.
static func strands(layout: LevelGenerator.Layout, wire: Array) -> Array[PackedVector3Array]:
	var from: Vector3 = wire[0]
	var to: Vector3 = wire[1]
	var broken: bool = wire[2]
	var side := Vector3(to.z - from.z, 0.0, from.x - to.x).normalized()
	var sag := 0.3 if broken else 0.75
	var out: Array[PackedVector3Array] = []
	for off: float in [-APART, APART]:
		var a := from + side * off
		var b := to + side * (off * (0.2 if broken else 1.0))
		var points := PackedVector3Array([a])
		for k in range(1, SEGMENTS + 1):
			var t := float(k) / SEGMENTS
			var p := a.lerp(b, t)
			p.y -= sin(t * PI) * sag
			if broken:
				p.y = lerpf(a.y, b.y, minf(sqrt(t) * 1.15, 1.0))
			p.y = maxf(p.y, layout.terrain_at(p.x, p.z) + 0.04)
			points.append(p)
		out.append(points)
	return out


## Does the span run into something standing: any box met further than 3 m from both of its ends.
static func blocked(layout: LevelGenerator.Layout, wire: Array) -> bool:
	var from: Vector3 = wire[0]
	var to: Vector3 = wire[1]
	var near: Array = layout.boxes.filter(func(b: Array) -> bool:
		return Geometry2D.get_closest_point_to_segment(Vector2(b[0], b[2]), Vector2(from.x, from.z), Vector2(to.x, to.z)) \
			.distance_to(Vector2(b[0], b[2])) < maxf(b[3], b[5]) + 1.0)
	for points in strands(layout, wire):
		for k in points.size() - 1:
			for u in 8:
				var p := points[k].lerp(points[k + 1], u / 8.0)
				if Vector2(p.x - from.x, p.z - from.z).length() < 3.0 or Vector2(p.x - to.x, p.z - to.z).length() < 3.0:
					continue
				for b: Array in near:
					if absf(p.x - b[0]) < b[3] * 0.5 + 0.1 and absf(p.y - b[1]) < b[4] * 0.5 + 0.1 \
							and absf(p.z - b[2]) < b[5] * 0.5 + 0.1:
						return true
	return false
