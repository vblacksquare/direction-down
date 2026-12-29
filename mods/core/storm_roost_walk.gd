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


## The ground with every slot a metre or two wide filled that lies more than `step` under both its sides: a walker
## would wedge there.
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
				if rim - here > step:
					row[i] = rim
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


## A way from the lost sample to the nearest open one, its ground brought within a step from sample to sample.
static func _reach(ground: PackedFloat32Array, n: int, start: int, open: PackedByteArray, step: float) -> void:
	var from := {start: start}
	var queue := PackedInt32Array([start])
	var at := 0
	while at < queue.size():
		var u := queue[at]
		at += 1
		if open[u] != 0:
			var k := u
			while k != start:
				var next: int = from[k]
				var h := ground[k]
				ground[next] = clampf(ground[next], h - step * 0.8, h + step * 0.8)
				open[next] = 1
				k = next
			return
		for v: int in [u + 1, u - 1, u + n, u - n]:
			if v >= 0 and v < n * n and not from.has(v):
				from[v] = u
				queue.append(v)
