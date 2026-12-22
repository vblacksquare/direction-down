class_name ProjectileHooks
## What the "projectile.*" hooks are told, the same for shots (ProjectileWorld) and thrown weapons (ThrownWeapons).
## The order of a flight: launch, then fly every tick and hit at each contact, then end, and back if it returned.


## The part every projectile hook has; the caller adds the rest. `id` is -1 for a thrown weapon.
static func context(world: World, id: int, def: ProjectileDef, shooter: Dictionary, by_player: bool,
		data: Dictionary) -> Dictionary:
	return {"world": world, "id": id, "projectile": def.id, "thrown": id < 0, "owner": shooter,
		"by_player": by_player, "data": data, "returning": false, "cancel": false}


## Which way the surface of a body faces where something flying along `velocity` touched it.
static func body_normal(world: World, body: Dictionary, at: Vector3, velocity: Vector3) -> Vector3:
	var out := at - world.ref_pos(body)
	if out.length_squared() < 0.0001:
		out = -velocity
	return out.normalized() if out.length_squared() > 0.0001 else Vector3.UP
