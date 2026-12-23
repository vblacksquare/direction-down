# Several runs of horde.gd (they do the same work tick for tick): the best time of each tick, then per size the mean tick
# and the worst one, the step and the packets, and what the crowd does.
BEGIN { FS = ","; OFS = "," }
$1 == "TICK" {
	key = $2 FS $3 FS $4
	if (!(key in tick) || $5 + 0 < tick[key]) tick[key] = $5 + 0
	if (!(key in step) || $6 + 0 < step[key]) step[key] = $6 + 0
	if (!(key in net) || $7 + 0 < net[key]) net[key] = $7 + 0
}
$1 == "SIZE" {
	s = $2 FS $3
	if (!(s in seen)) { order[++sizes] = s; seen[s] = 1 }
	info[s] = $4 OFS $5 OFS $6 OFS $7 OFS $8 OFS $9
}
END {
	for (key in tick) {
		split(key, k, FS)
		s = k[1] FS k[2]
		n[s]++
		sum[s] += tick[key]; stepped[s] += step[key]; sent[s] += net[key]
		if (tick[key] > worst[s]) worst[s] = tick[key]
		if (tick[key] > 33.3) over[s]++
	}
	print "players,spiders,tick_ms,worst_ms,over_33,step_ms,packets_ms,alive,kb_client,bites_per_s,contact,heap,sunk"
	for (j = 1; j <= sizes; j++) {
		s = order[j]
		split(s, k, FS)
		printf "%d,%d,%.2f,%.2f,%d,%.2f,%.2f,%s\n", k[1], k[2], sum[s] / n[s], worst[s], over[s], stepped[s] / n[s], sent[s] / n[s], info[s]
	}
}
