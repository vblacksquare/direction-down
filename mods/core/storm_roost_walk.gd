extends RefCounted
## The Storm Roost plan's searches over its ground: what a walker can reach and come back from, and the filling of what
## nobody could get out of. All of it is run for every sample of the world, so the four neighbours are written out: a
## list made for every sample costs more than the sums done with it. Server and clients get the same ground bit for bit.


## For each point of a grid of `side` points, `grid` samples apart: one bit for each of its four neighbours (+x, -x,
## +z, -z) that can be walked to from it, climbing no more than `step` from sample to sample.
static func steps(h: PackedFloat32Array, n: int, side: int, grid: int, step: float) -> PackedByteArray:
	var rows: Array = []
	rows.resize(side)
	LevelTerrain.each(side, func(j: int) -> void:
		var row := PackedByteArray()
		row.resize(side)
		if j > 0 and j < side - 1:
			for i in range(1, side - 1):
				var k := j * grid * n + i * grid
				var here := h[k]
				var bits := 0
				var mid := h[k + 1]
				if mid - here <= step and h[k + 2] - mid <= step:
					bits = 1
				mid = h[k - 1]
				if mid - here <= step and h[k - 2] - mid <= step:
					bits |= 2
				mid = h[k + n]
				if mid - here <= step and h[k + 2 * n] - mid <= step:
					bits |= 4
				mid = h[k - n]
				if mid - here <= step and h[k - 2 * n] - mid <= step:
					bits |= 8
				row[i] = bits
		rows[j] = row
	, true)
	var out := PackedByteArray()
	for row: PackedByteArray in rows:
		out.append_array(row)
	return out


## The two searches from the middle of the grid, [there, back]: 1 where a walker on the landing gets to, and 1 where it
## can walk to the landing from. No point nearer than `first` to the edge is walked to.
static func both_ways(open: PackedByteArray, side: int, first: int) -> Array:
	var out: Array = [null, null]
	LevelTerrain.each(2, func(way: int) -> void:
		out[way] = _walk(open, side, first, way == 0)
	, true)
	return out


static func _walk(open: PackedByteArray, side: int, first: int, climb: bool) -> PackedByteArray:
	# What lies past the band is marked 2, so that the search never has to ask where it is.
	var past := PackedByteArray()
	past.resize(side)
	past.fill(2)
	var within := past.duplicate()
	for x in range(first, side - first):
		within[x] = 0
	var seen := PackedByteArray()
	for z in side:
		seen.append_array(within if z >= first and z < side - first else past)
	var middle := (side / 2) * side + side / 2
	var queue := PackedInt32Array()
	queue.resize(side * side)
	queue[0] = middle
	seen[middle] = 1
	var at := 0
	var end := 1
	while at < end:
		var u := queue[at]
		at += 1
		# Going out, the step is from u to v; coming home, from v back to u.
		var here := open[u]
		var v := u + 1
		if seen[v] == 0 and (here & 1 if climb else open[v] & 2) != 0:
			seen[v] = 1
			queue[end] = v
			end += 1
		v = u - 1
		if seen[v] == 0 and (here & 2 if climb else open[v] & 1) != 0:
			seen[v] = 1
			queue[end] = v
			end += 1
		v = u + side
		if seen[v] == 0 and (here & 4 if climb else open[v] & 8) != 0:
			seen[v] = 1
			queue[end] = v
			end += 1
		v = u - side
		if seen[v] == 0 and (here & 8 if climb else open[v] & 4) != 0:
			seen[v] = 1
			queue[end] = v
			end += 1
	return seen


## The ground with every slot a metre or two wide filled that lies more than `step` under both its sides (along the
## grid; across it, more than a hero's own floor angle): a walker would wedge there.
static func fill_slots(h: PackedFloat32Array, n: int, step: float) -> PackedFloat32Array:
	var rows: Array = []
	rows.resize(n)
	LevelTerrain.each(n, func(j: int) -> void:
		var row := h.slice(j * n, (j + 1) * n)
		if j > 2 and j < n - 3:
			for i in range(3, n - 3):
				var k := j * n + i
				var here := h[k]
				var west := h[k - 1]
				var east := h[k + 1]
				var north := h[k - n]
				var south := h[k + n]
				var rim := maxf(maxf(here, minf(west, east)),
					maxf(minf(west, h[k + 2]), minf(h[k - 2], east)))
				rim = maxf(maxf(rim, minf(north, south)),
					maxf(minf(north, h[k + 2 * n]), minf(h[k - 2 * n], south)))
				var across := maxf(minf(h[k - n - 1], h[k + n + 1]), minf(h[k - n + 1], h[k + n - 1]))
				if rim - here > step:
					row[i] = rim
				if across - here > step * 2.0:
					row[i] = maxf(row[i], across)
		rows[j] = row
	, true)
	var out := PackedFloat32Array()
	for row: PackedFloat32Array in rows:
		out.append_array(row)
	return out


## What is left are clefts too small for the grid to see well: nobody may be caught in one. Each is filled until a walker
## gets in and out of it, as far as a hero may get to (`first` samples short of the edge). Returns [the ground, how many
## samples were caught].
static func fill_clefts(h: PackedFloat32Array, n: int, first: int, step: float) -> Array:
	var rows: Array = []
	rows.resize(n)
	LevelTerrain.each(n, func(j: int) -> void:
		var row := PackedByteArray()
		row.resize(n)
		if j > 0 and j < n - 1:
			for i in range(1, n - 1):
				var k := j * n + i
				var here := h[k] + step
				row[i] = int(h[k + 1] <= here) | int(h[k - 1] <= here) << 1 | int(h[k + n] <= here) << 2 \
					| int(h[k - n] <= here) << 3
		rows[j] = row
	, true)
	var open_to := PackedByteArray()
	for row: PackedByteArray in rows:
		open_to.append_array(row)
	var walks := both_ways(open_to, n, first)
	var there: PackedByteArray = walks[0]
	var back: PackedByteArray = walks[1]
	var open := PackedByteArray()
	open.resize(n * n)
	var lost := PackedInt32Array()
	for z in range(first, n - first):
		for x in range(first, n - first):
			var k := z * n + x
			if there[k] == 1 and back[k] == 1:
				open[k] = 1
			# Walked into and not out of: a trap however steep. Never walked to: only where one could stand.
			elif there[k] == 1 or (absf(h[k + 1] - h[k - 1]) < 1.0 and absf(h[k + n] - h[k - n]) < 1.0):
				lost.append(k)
	var ground := h.duplicate()
	for k in lost:
		if open[k] == 0:
			_reach(ground, n, k, open, step)
	return [ground, lost.size()]


## A way from the lost sample to the nearest open one, its ground brought within a step from sample to sample. It is
## three samples wide: a groove of one would wedge a hero.
static func _reach(ground: PackedFloat32Array, n: int, start: int, open: PackedByteArray, step: float) -> void:
	var from := {start: start}
	var queue := PackedInt32Array([start])
	var at := 0
	while at < queue.size():
		var u := queue[at]
		at += 1
		if open[u] != 0:
			var way := PackedInt32Array([u])
			var k := u
			while k != start:
				var next: int = from[k]
				var h := ground[k]
				ground[next] = clampf(ground[next], h - step * 0.8, h + step * 0.8)
				open[next] = 1
				k = next
				way.append(k)
			_widen(ground, n, way, step * 0.5)
			return
		for v: int in [u + 1, u - 1, u + n, u - n]:
			if v >= 0 and v < n * n and not from.has(v):
				from[v] = u
				queue.append(v)


## Brings what lies round a way to within `step` of it.
static func _widen(ground: PackedFloat32Array, n: int, way: PackedInt32Array, step: float) -> void:
	var on := {}
	for k in way:
		on[k] = true
	for k in way:
		var h := ground[k]
		for v: int in [k + 1, k - 1, k + n, k - n, k + n + 1, k + n - 1, k - n + 1, k - n - 1]:
			if v >= 0 and v < n * n and not on.has(v):
				ground[v] = clampf(ground[v], h - step, h + step)


## Where a walker can get to and not leave. A square of the ground, named by its sample of least x and z, is floor if
## neither of its triangles is steeper than `steep` (rise over run): a hero stands on it and walks to the next one that
## is, either way. The squares joined to the middle of the world are home. From any other patch of floor a walker gets
## away by going over its edge and sliding down, always to the lowest square beside it, to the next floor. A patch from
## which no such chain leads home holds whoever gets into it. Nothing nearer than `first` to the edge is looked at.
## Returns [home per sample (1), the patches that hold, each a list of squares].
static func held(h: PackedFloat32Array, n: int, first: int, steep: float) -> Array:
	var rows: Array = []
	rows.resize(n)
	var runs: Array = []
	runs.resize(n)
	var most := steep * steep
	LevelTerrain.each(n, func(j: int) -> void:
		var row := PackedByteArray()
		row.resize(n)
		# The runs of floor along this row, as [from, past the last].
		var run := PackedInt32Array()
		if j >= first and j < n - 1 - first:
			var from := -1
			for i in range(first, n - first):
				var flat := false
				if i < n - 1 - first:
					var k := j * n + i
					var a := h[k]
					var b := h[k + 1]
					var c := h[k + n]
					var d := h[k + n + 1]
					flat = (b - a) * (b - a) + (d - b) * (d - b) <= most and (d - c) * (d - c) + (c - a) * (c - a) <= most
				if flat:
					row[i] = 1
					if from < 0:
						from = i
				elif from >= 0:
					run.append(from)
					run.append(i)
					from = -1
		rows[j] = row
		runs[j] = run
	, true)
	var floor_at := PackedByteArray()
	for row: PackedByteArray in rows:
		floor_at.append_array(row)
	# Runs that touch from row to row are one patch.
	var row_of := PackedInt32Array()
	var from_of := PackedInt32Array()
	var to_of := PackedInt32Array()
	var parent := PackedInt32Array()
	var before := 0
	var before_end := 0
	for j in n:
		var run: PackedInt32Array = runs[j]
		var start := parent.size()
		var above := before
		for r in run.size() / 2:
			var from := run[r * 2]
			var to := run[r * 2 + 1]
			var id := parent.size()
			parent.append(id)
			row_of.append(j)
			from_of.append(from)
			to_of.append(to)
			while above < before_end and to_of[above] <= from:
				above += 1
			var other := above
			while other < before_end and from_of[other] < to:
				var a := _root(parent, other)
				var b := _root(parent, id)
				if a != b:
					parent[maxi(a, b)] = mini(a, b)
				other += 1
		before = start
		before_end = parent.size()
	var patch := PackedInt32Array()
	patch.resize(n * n)
	patch.fill(-1)
	var members: Dictionary = {}
	for id in parent.size():
		var top := _root(parent, id)
		parent[id] = top
		var at := row_of[id] * n
		for i in range(from_of[id], to_of[id]):
			patch[at + i] = top
		if not members.has(top):
			members[top] = PackedInt32Array()
		members[top].append(id)
	var middle := (n / 2) * n + n / 2
	var home := patch[middle]
	var home_at := PackedByteArray()
	home_at.resize(n * n)
	if home >= 0:
		for id: int in members[home]:
			for i in range(from_of[id], to_of[id]):
				home_at[row_of[id] * n + i] = 1
	# Which patches slide into which.
	var into: Dictionary = {}
	var slid: Dictionary = {}
	for top: int in members:
		if top == home:
			continue
		for id: int in members[top]:
			var at := row_of[id] * n
			for i in range(from_of[id], to_of[id]):
				var k := at + i
				var level := h[k] + h[k + n + 1]
				for v: int in [k - 1, k + 1, k - n, k + n]:
					if floor_at[v] != 0 or h[v] + h[v + n + 1] >= level:
						continue
					var down := _slide(h, n, first, v, patch, slid)
					if down >= 0 and down != top:
						if not into.has(down):
							into[down] = {}
						into[down][top] = true
	var out_of := {home: true}
	var queue: Array = [home]
	var at := 0
	while at < queue.size():
		for top: int in into.get(queue[at], {}):
			if not out_of.has(top):
				out_of[top] = true
				queue.append(top)
		at += 1
	var holding: Array = []
	for top: int in members:
		if out_of.has(top):
			continue
		var cells := PackedInt32Array()
		for id: int in members[top]:
			for i in range(from_of[id], to_of[id]):
				cells.append(row_of[id] * n + i)
		holding.append(cells)
	return [home_at, holding]


static func _root(parent: PackedInt32Array, id: int) -> int:
	while parent[id] != id:
		parent[id] = parent[parent[id]]
		id = parent[id]
	return id


## The patch of floor a walker comes down to from a steep square, or -1 if it ends in a pit of steep ground.
static func _slide(h: PackedFloat32Array, n: int, first: int, start: int, patch: PackedInt32Array,
		slid: Dictionary) -> int:
	var path := PackedInt32Array()
	var u := start
	var found := -1
	while true:
		if patch[u] >= 0:
			found = patch[u]
			break
		if slid.has(u):
			found = slid[u]
			break
		path.append(u)
		var best := u
		var low := h[u] + h[u + n + 1]
		for v: int in [u - 1, u + 1, u - n, u + n, u - n - 1, u - n + 1, u + n - 1, u + n + 1]:
			var x := v % n
			var z := v / n
			if x < first or z < first or x >= n - 1 - first or z >= n - 1 - first:
				continue
			var here := h[v] + h[v + n + 1]
			if here < low:
				low = here
				best = v
		if best == u:
			break
		u = best
	for v in path:
		slid[v] = found
	return found
