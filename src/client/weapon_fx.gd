class_name WeaponFx
## Client: what an attack with a weapon of a class looks like (WeaponDef). Used for every ability with a `weapon` that
## has no `play` of its own. The owner sees it at once; what the others see of a shot comes with the server's events.


static func play(p: Player, def: AbilityDef) -> void:
	var w := def.weapon
	match w.kind:
		"throwing":
			var release := w.throw_time / p.attack_speed()
			p.play_throw(release)
			if p.is_local:
				# A tween of the player's own, not a timer: it goes with the player when the world is left.
				var tween := p.create_tween()
				tween.tween_interval(release)
				tween.tween_callback(func() -> void:
					if p.alive:
						p.world.fx_throw(p, w.projectile))
		"shotgun":
			if p.is_local:
				p.world.fx_pellets(p, w)
			p.kick_camera(Vector3(34.0, randf_range(-8.0, 8.0), randf_range(-6.0, 6.0)))
		"bow":
			p.kick_camera(Vector3(12.0, 0.0, 0.0) * float(p.drawn.get(def.id, 1.0)))
		"beam":
			if p.is_local and p.world.beam_view:
				p.world.beam_view.pulse(p, def, p.world.fx_beam_end(p, w.reach))
