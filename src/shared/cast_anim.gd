class_name CastAnim
## Which clip, and where in it, an animated enemy shows while it casts a telegraphed attack. The attack's
## definition names the animation (EnemyAttackDef.anim); a model takes part by having clips of that name:
##   <anim>       windup and recovery; its first socket marks the strike, lined up with the telegraph's
##   <anim>_loop  optional, repeated while the attack stays active (beams)
##   <anim>_end   optional, played once it stops
## Without the socket the clip plays at its own pace; without the loop an active attack holds the strike pose.


## [clip, time in it] for a cast `elapsed` seconds old that strikes after `windup` and stays active `active`
## seconds more, or [] when it is over (or the model has no clip of this name).
static func at(anim: EnemyAnim, name: String, windup: float, active: float, elapsed: float) -> Array:
	var clip: EnemyAnim.Clip = anim.clips.get(name)
	if clip == null:
		return []
	var strike := float(anim.socket_of(name).get("time", 0.0))
	if elapsed < windup:
		return [clip, elapsed * strike / windup if strike > 0.0 else minf(elapsed, clip.duration())]
	var after := elapsed - windup
	if active > 0.0:
		var loop: EnemyAnim.Clip = anim.clips.get(name + "_loop")
		if after < active:
			return [loop, after] if loop else [clip, minf(strike if strike > 0.0 else elapsed, clip.duration())]
		after -= active
		var end: EnemyAnim.Clip = anim.clips.get(name + "_end")
		if end:
			return [end, after] if after < end.duration() else []
		if loop:
			return []
	var t := (strike if strike > 0.0 else windup) + after
	return [clip, t] if t < clip.duration() else []
