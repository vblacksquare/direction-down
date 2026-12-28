class_name WeaponFx
## Client: what an attack with a weapon of a class looks like (WeaponDef). Used for every ability with a `weapon` that
## has no `play` of its own. The owner sees it at once; what the others see of a shot comes with the server's events.


static func play(p: Player, def: AbilityDef) -> void:
	var w := def.weapon
	match w.kind:
		"throwing":
			var charge := float(p.drawn.get(def.id, 0.0)) if w.charge_time > 0.0 and p.is_local else 0.0
			var release := _release(p, def) / p.attack_speed()
			p.play_throw(release)
			if charge > 0.0:
				p.kick_camera(Vector3(-10.0, 0.0, -4.0) * charge)
			if p.is_local:
				# A tween of the player's own, not a timer: it goes with the player when the world is left.
				var tween := p.create_tween()
				tween.tween_interval(release)
				tween.tween_callback(func() -> void:
					if p.alive:
						p.world.fx_throw(p, w.projectile, w.speed_mult(charge), charge)
						# The recoil as it leaves the hand, harder the more it was charged.
						p.kick_camera(_kick(def, Vector3.ZERO) * (0.6 + 0.6 * charge)))
		"shotgun":
			if p.is_local:
				p.world.fx_pellets(p, w, def)
			var kick := _kick(def, Vector3(34.0, 8.0, 6.0))
			p.kick_camera(Vector3(kick.x, randf_range(-kick.y, kick.y), randf_range(-kick.z, kick.z)))
		"bow":
			p.kick_camera(_kick(def, Vector3(12.0, 0.0, 0.0)) * float(p.drawn.get(def.id, 1.0)))
		"beam":
			if p.is_local and p.world.beam_view:
				p.world.beam_view.pulse(p, def, p.world.fx_beam_end(p, def.weapon_reach(p.level_of(def.id, "reach"))))


## The camera's recoil of this weapon (AbilityDef.impact "kick"), or `usual`.
static func _kick(def: AbilityDef, usual: Vector3) -> Vector3:
	return def.impact.get("kick", usual)


## Seconds (at attack speed 1) until what is thrown leaves the hand. Of another player only the last snapshot is known:
## before the throw, or after it.
static func _release(p: Player, def: AbilityDef) -> float:
	var w := def.weapon
	var state: Array = p.ability_state.get(def.id, [])
	if w.charge_time <= 0.0 or state.is_empty():
		return w.throw_time
	var left := w.leaves_in(state)
	return left if left > 0.0 else w.let_go_time(float(state[WeaponDef.GAUGE]), def.charge_at(p.level_of(def.id, "charge_time")))
