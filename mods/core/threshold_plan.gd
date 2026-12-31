extends RefCounted
## The land of the Threshold (planet_threshold.gd): what is left of the station, decks of stone over a black hole. A
## pure plan: the seed in, the layout out, the same on the server and every client. Everything between the decks is the
## void (LevelGenerator.Layout.abyss).
##
## The way leads north from the dock to the anchor, by two ways that part at the fork and meet in the gate yard: the
## ring, a broad open arc round the outside, and the halls, through the inside, up stairs and between walls. A third one
## crosses between them over a bridge that has lost a length of itself: a leap. Side decks hang off them on narrow
## bridges, each with a cache. The seed mirrors it all, moves the heights and widths, and breaks it elsewhere.
##
## What stands on the decks is threshold_land_dress.gd.

const Site := preload("threshold_site.gd")
const Dress := preload("threshold_land_dress.gd")

const MAP_BLOCKS := 41
const RING_BLOCKS := 4
## Ground lower than this is no ground: the decks lie between -6 and +8.
const ABYSS := -30.0
## Samples of the void: far under the line, so that no triangle of the ground reaches it.
const VOID := ABYSS - LevelGenerator.VOID_DROP

## The land is the plan's own: no relief, craters or river of the generator.
const RULES := {"map_blocks": MAP_BLOCKS, "ring_blocks": RING_BLOCKS, "relief": false, "macro_amplitude": 0.0,
	"river": false, "crater_min": 0, "crater_max": 0}


## The station keeps its own size whatever the run's rules say (a mod's "level.rules" may shrink or grow every map):
## its dock and anchor stand where Site says, and a map of another size would leave them outside it or lost in it.
static func generate(run_seed: int, pieces: Array[LevelPieceDef], _rules: Dictionary) -> LevelGenerator.Layout:
	var plan := Plan.new()
	plan.layout = LevelGenerator.blank(MAP_BLOCKS, RING_BLOCKS)
	plan.layout.abyss = ABYSS
	plan.layout.terrain.fill(VOID)
	plan.rng.seed = hash([run_seed, "threshold"])
	plan.mirror = 1.0 if plan.rng.randf() < 0.5 else -1.0
	plan.draw()
	plan.places()
	# Nothing grows on a station, whatever the air of it says.
	var bare := PackedByteArray()
	bare.resize(plan.layout.terrain.size())
	bare.fill(1)
	plan.layout.set_meta(LevelGenerator.BARE, bare)
	Dress.dress(plan, pieces)
	return plan.layout


## The station being drawn. Every deck and way is noted as it is laid (Layout.notes "decks"), for what stands on them
## and for how they look; x is mirrored there already.
class Plan:
	extends RefCounted

	var layout: LevelGenerator.Layout
	var rng := RandomNumberGenerator.new()
	## 1 or -1: which side of the way the ring goes round.
	var mirror := 1.0
	## {"name", "shape": "oct" (at, half, cut), "disc" (at, radius) or "way" (points, half), "y"}.
	var decks: Array[Dictionary] = []
	## The same of what was cut out of them again.
	var holes: Array[Dictionary] = []
	## Where a cache waits: Vector3.
	var caches: Array[Vector3] = []
	var ring_centre := Vector2(22.0, 12.0)
	var ring_radius := 96.0
	var ring_top := 6.0

	func point(x: float, z: float) -> Vector2:
		return Vector2(x * mirror, z)

	func jitter(by: float) -> float:
		return rng.randf_range(-by, by)

	## The great decks, then the ways and what hangs off them, then the breaks.
	func draw() -> void:
		ring_radius += jitter(3.0)
		ring_centre.x += jitter(3.0)
		ring_top = rng.randf_range(5.0, 7.0)
		var high := 8.0
		var court := -rng.randf_range(2.5, 3.5)
		# The landing pier, the causeway, the fork, the gate yard, the gatehouse and the anchor.
		oct("dock", 0.0, 152.0, 26.0, 22.0, 9.0, 0.0)
		oct("jetty", 0.0, 176.0, 9.0, 8.0, 3.0, 0.0)
		oct("causeway", 0.0, 120.0, 9.0 + rng.randf_range(0.0, 2.0), 16.0, 2.0, 0.0)
		oct("fork", 0.0, 94.0, 23.0, 21.0, 10.0, 0.0)
		oct("yard", 0.0, -68.0, 32.0, 14.0, 6.0, 0.0)
		oct("gatehouse", 0.0, -84.0, 16.0, 8.0, 2.0, 0.0)
		disc("anchor", Site.ANCHOR.x, Site.ANCHOR.y, Site.ANCHOR_RADIUS, 0.0)
		# The ways are laid after the decks they lead between: a stair goes by how far it is from each.
		ring()
		halls(high, court)
		crossing(high)
		sides(high, court)
		breaks()

	## The open way: an arc from the fork round the outside to the yard, climbing to a high back and down again.
	func ring() -> void:
		var points: Array[Vector3] = []
		for step in 35:
			var angle := 112.0 + step * 135.0 / 34.0
			var at := on_ring(angle, 0.0)
			points.append(Vector3(at.x, ring_height(angle), at.y))
		way("ring", points, 9.0)
		# Where the pillars of it stood the deck is wider.
		var bay := 160.0 + jitter(3.0)
		var at := on_ring(bay, 1.0)
		disc("ring_bay_a", at.x * mirror, at.y, 14.0, ring_height(bay))
		bay = 184.0 + jitter(3.0)
		at = on_ring(bay, -1.0)
		disc("ring_bay_b", at.x * mirror, at.y, 13.0, ring_height(bay))

	## A point of the ring's middle line, `out` metres outside it; mirrored.
	func on_ring(angle: float, out: float) -> Vector2:
		var a := deg_to_rad(angle)
		var at := ring_centre + Vector2(cos(a), sin(a)) * (ring_radius + out)
		return point(at.x, at.y)

	func ring_height(angle: float) -> float:
		if angle < 200.0:
			return ring_top * smoothstep(127.0, 150.0, angle)
		var low := ring_top * 0.5
		# It is down before it runs into the yard.
		return lerpf(ring_top, low, smoothstep(198.0, 210.0, angle)) if angle < 212.0 \
			else low * (1.0 - smoothstep(212.0, 228.0, angle))

	## The inner way: three halls, the second and third high, stairs between, a court sunk beside the second.
	func halls(high: float, court: float) -> void:
		oct("hall_low", 48.0, 61.0, 17.0 + jitter(1.0), 14.0, 5.0, 4.0)
		oct("hall_mid", 52.0, 22.0, 16.0, 13.0 + jitter(1.0), 3.0, high)
		oct("hall_high", 42.0, -20.0, 17.0, 14.0, 4.0, high)
		oct("court", 90.0, 24.0, 14.0, 13.0, 5.0, court)
		way("stair_in", [v(12, 0, 92), v(20, 0, 86), v(34, 4, 71), v(42, 4, 66)], 6.0, "fork", "hall_low")
		way("stair_mid", [v(49, 4, 56), v(50, 4, 49), v(52, high, 35), v(52, high, 27)], 6.0, "hall_low", "hall_mid")
		way("gallery", [v(52, high, 14), v(52, high, 2), v(46, high, -6), v(44, high, -14)], 6.5)
		way("stair_out", [v(36, high, -26), v(34, high, -34), v(30, 0, -53), v(26, 0, -62)], 7.0, "hall_high", "yard")
		way("stair_court", [v(56, 4, 58), v(65, 4, 55), v(84, court, 37), v(88, court, 30)], 5.0, "hall_low", "court")

	## The way between the two, over a deck in the middle of the void: its eastern bridge has lost a length, a leap.
	func crossing(high: float) -> void:
		var z := 30.0 + jitter(3.0)
		disc("crossing", -8.0, z, 15.0, 6.0)
		var west := on_ring(180.0 - rad_to_deg(asin(clampf((z - ring_centre.y) / ring_radius, -1.0, 1.0))), 0.0)
		way("bridge_west", [Vector3(west.x, ring_top, west.y), v(-66, ring_top, z), v(-20, 6, z), v(-8, 6, z)], 4.5)
		way("bridge_east", [v(0, 6, z), v(14, 6, z - 2.0), v(32, high, 23), v(44, high, 22)], 4.5, "crossing", "hall_mid")
		var gap := 21.0 + jitter(2.0)
		holes.append({"name": "leap", "shape": "oct", "at": point(gap, z), "half": Vector2(2.2, 12.0), "cut": 0.0})

	## The side decks, each at the end of a narrow bridge, and one that only a leap reaches from the dock.
	func sides(high: float, court: float) -> void:
		var west := on_ring(165.0, 0.0)
		disc("bell", -122.0, 44.0, 17.0, 2.0)
		cache(-128.0, 2.0, 47.0)
		disc("watch", 118.0, -4.0, 14.0, 4.0)
		cache(123.0, 4.0, -6.0)
		disc("low", -44.0, 158.0, 13.0, -3.0)
		cache(-47.0, -3.0, 162.0)
		oct("store", 74.0, -93.0, 14.0, 12.0, 4.0, 0.0)
		cache(80.0, 0.0, -97.0)
		disc("shrine", -76.0, -100.0, 14.0, -2.0)
		cache(-81.0, -2.0, -104.0)
		cache(98.0, court, 18.0)
		way("bell_way", [Vector3(west.x, ring_top, west.y), v(-84, ring_top, 39), v(-106, 2, 43), v(-116, 2, 44)], 5.0)
		way("watch_way", [v(52, high, -20), v(61, high, -19), v(103, 4, -7), v(112, 4, -5)], 5.0, "hall_high", "watch")
		way("low_way", [v(-14, 0, 100), v(-22, 0, 105), v(-42, -3, 138), v(-44, -3, 150)], 4.5, "fork", "low")
		way("store_way", [v(26, 0, -72), v(37, 0, -74), v(59, 0, -90), v(68, 0, -92)], 5.0, "yard", "store")
		way("shrine_way", [v(-26, 0, -72), v(-37, 0, -74), v(-62, -2, -94), v(-72, -2, -98)], 5.0, "yard", "shrine")

	## Bites out of the wide decks: the edge is broken, the way past stays 8 m wide at the least.
	func breaks() -> void:
		var angle := 179.0 + jitter(3.0)
		var at := on_ring(angle, 12.0)
		holes.append({"name": "bite", "shape": "disc", "at": at, "radius": 8.0})
		angle = 138.0 + jitter(4.0)
		at = on_ring(angle, -12.0)
		holes.append({"name": "bite", "shape": "disc", "at": at, "radius": 7.0})
		angle = 212.0 + jitter(5.0)
		at = on_ring(angle, 11.0)
		holes.append({"name": "bite", "shape": "disc", "at": at, "radius": 6.0})
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		holes.append({"name": "bite", "shape": "disc", "at": point(side * 27.0, 172.0 + jitter(2.0)), "radius": 6.0})
		# On the side of the fork the stairs into the halls are not.
		holes.append({"name": "bite", "shape": "disc", "at": point(-24.0, 81.0 + jitter(2.0)), "radius": 5.0})
		for hole in holes:
			if hole.shape == "disc":
				fill_disc(hole.at, hole.radius, VOID)
			else:
				fill_oct(hole.at, hole.half, hole.cut, VOID)

	## A point of the plan, mirrored.
	func v(x: float, y: float, z: float) -> Vector3:
		return Vector3(x * mirror, y, z)

	func cache(x: float, y: float, z: float) -> void:
		caches.append(Vector3(x * mirror, y, z))

	func oct(p_name: String, x: float, z: float, hx: float, hz: float, cut: float, y: float) -> void:
		var at := point(x, z)
		var half := Vector2(round(hx), round(hz))
		decks.append({"name": p_name, "shape": "oct", "at": at, "half": half, "cut": cut, "y": y})
		fill_oct(at, half, cut, y)

	func disc(p_name: String, x: float, z: float, radius: float, y: float) -> void:
		var at := point(x, z)
		decks.append({"name": p_name, "shape": "disc", "at": at, "radius": radius, "y": y})
		fill_disc(at, radius, y)

	## A way along `points` (x, height, z; mirrored already, see v), `half` metres to either side. With `from` and `to`,
	## the names of two decks, its height goes evenly from the one's to the other's by how far a spot is outside each:
	## level with both at their edges, whatever angle it meets them at. Without, by the heights of the points.
	func way(p_name: String, points: Array[Vector3], half: float, from: String = "", to: String = "") -> void:
		var laid := PackedVector3Array(points)
		decks.append({"name": p_name, "shape": "way", "points": laid, "half": half, "y": laid[0].y})
		fill_way(laid, half, deck_named(from), deck_named(to))

	func deck_named(p_name: String) -> Dictionary:
		for deck in decks:
			if deck.name == p_name:
				return deck
		return {}

	func fill_oct(at: Vector2, half: Vector2, cut: float, y: float) -> void:
		var outer := layout.outer_half()
		var n := layout.samples()
		var most := half.x + half.y - cut
		for j in range(maxi(ceili(at.y - half.y + outer), 0), mini(floori(at.y + half.y + outer) + 1, n)):
			var dz := absf(j - outer - at.y)
			for i in range(maxi(ceili(at.x - half.x + outer), 0), mini(floori(at.x + half.x + outer) + 1, n)):
				if absf(i - outer - at.x) + dz <= most + 0.001:
					layout.terrain[j * n + i] = y

	func fill_disc(at: Vector2, radius: float, y: float) -> void:
		var outer := layout.outer_half()
		var n := layout.samples()
		var far := radius * radius
		for j in range(maxi(ceili(at.y - radius + outer), 0), mini(floori(at.y + radius + outer) + 1, n)):
			var dz := j - outer - at.y
			for i in range(maxi(ceili(at.x - radius + outer), 0), mini(floori(at.x + radius + outer) + 1, n)):
				var dx := i - outer - at.x
				if dx * dx + dz * dz <= far:
					layout.terrain[j * n + i] = y

	## Every sample within `half` of the line takes the height of the nearest point of it. The two ends are cut square,
	## the turns between are round.
	func fill_way(points: PackedVector3Array, half: float, from: Dictionary, to: Dictionary) -> void:
		var outer := layout.outer_half()
		var n := layout.samples()
		var nearest := {}
		for s in points.size() - 1:
			var a := Vector2(points[s].x, points[s].z)
			var b := Vector2(points[s + 1].x, points[s + 1].z)
			var along := b - a
			var length2 := along.length_squared()
			if length2 < 0.01:
				continue
			var low := a.min(b) - Vector2.ONE * half
			var high := a.max(b) + Vector2.ONE * half
			for j in range(maxi(ceili(low.y + outer), 0), mini(floori(high.y + outer) + 1, n)):
				for i in range(maxi(ceili(low.x + outer), 0), mini(floori(high.x + outer) + 1, n)):
					var at := Vector2(i - outer, j - outer)
					var t := (at - a).dot(along) / length2
					if (s == 0 and t < 0.0) or (s == points.size() - 2 and t > 1.0):
						continue
					t = clampf(t, 0.0, 1.0)
					var far := at.distance_to(a + along * t)
					var k := j * n + i
					if far <= half and far < float(nearest.get(k, INF)):
						nearest[k] = far
						if from.is_empty() or to.is_empty():
							layout.terrain[k] = lerpf(points[s].y, points[s + 1].y, t)
						else:
							var near := beyond(from, at)
							layout.terrain[k] = lerpf(from.y, to.y, near / maxf(near + beyond(to, at), 0.001))

	## How far `at` is outside a deck, metres; 0 on it.
	static func beyond(deck: Dictionary, at: Vector2) -> float:
		var d: Vector2 = (at - deck.at).abs()
		if deck.shape == "disc":
			return maxf((at - deck.at).length() - float(deck.radius), 0.0)
		var half: Vector2 = deck.half
		return maxf(maxf(maxf(d.x - half.x, d.y - half.y), (d.x + d.y - (half.x + half.y - float(deck.cut))) * 0.7071), 0.0)

	## The dock and the anchor in the layout, and the places of its plan for the loading chart.
	func places() -> void:
		var dock := point(Site.DOCK.x, Site.DOCK.y)
		layout.spawn_rect = Rect2(dock - Vector2(15.0, 15.0), Vector2(30.0, 30.0))
		var reach := Vector2.ONE * Site.ANCHOR_RADIUS
		layout.target_rect = Rect2(Site.ANCHOR - reach, reach * 2.0)
		layout.target_cell = cell_of(layout.target_rect.position)
		layout.highest = maxf(ring_top, 8.0)
		layout.lowest = -6.0
		for deck in decks:
			var box := bounds(deck)
			var corner := cell_of(box.position)
			var size := (cell_of(box.end) - corner + Vector2i.ONE).maxi(1)
			var kind := "spawn" if deck.name == "dock" else ("target" if deck.name == "anchor" else "piece")
			var middle := box.get_center()
			layout.placements.append({"id": "flat", "cell": corner, "rot": 0, "size": size,
				"center": Vector3(middle.x, 0.0, middle.y), "kind": kind, "lift": 0.0, "props": false})
		layout.notes = {"mirror": mirror, "decks": decks, "holes": holes, "caches": caches}

	func cell_of(at: Vector2) -> Vector2i:
		return Vector2i(((at + Vector2.ONE * layout.outer_half()) / LevelPieceDef.BLOCK).floor())

	static func bounds(deck: Dictionary) -> Rect2:
		match deck.shape:
			"oct":
				return Rect2(deck.at - deck.half, deck.half * 2.0)
			"disc":
				return Rect2(deck.at - Vector2.ONE * float(deck.radius), Vector2.ONE * float(deck.radius) * 2.0)
		var first: Vector3 = deck.points[0]
		var out := Rect2(Vector2(first.x, first.z), Vector2.ZERO)
		for p: Vector3 in deck.points:
			out = out.expand(Vector2(p.x, p.z))
		return out.grow(deck.half)
