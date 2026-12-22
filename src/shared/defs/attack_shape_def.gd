class_name AttackShapeDef
extends RefCounted
## A shape of telegraphed attacks a mod adds to EnemyAttackDef.SHAPES. The server checks who stands in it and the
## clients draw it from the same `outline`, so what is shown is what is hit.
##
## Every function gets the telegraph, a dictionary with the attack's fields ("points", "yaw", "radius", "reach",
## "count", "length", "width", "windup"..., and "values": EnemyAttackDef.values).

var id := ""
## func(telegraph: Dictionary) -> Array: the area round each of the telegraph's points, as a PackedVector2Array or an
## array of them, in metres: x to the right of the way the enemy faces, y ahead. Runs on the server and the clients,
## so it may only read its argument.
var outline := Callable()
## func(world: World, telegraph: Dictionary) -> void. Server, before the telegraph is shown: may change it, for one
## its "points" (positions on the ground) or "yaw".
var aim := Callable()
## func(world: World, telegraph: Dictionary, enemy: int) -> void. Server, when it lands, after the players in it were
## hit; enemy is a slot, -1 for nobody's.
var strike := Callable()
## func(telegraph: Dictionary, node: Node3D) -> void. Clients, looks only: adds to what is drawn of the outline. The
## node stands at the world's origin and goes when the telegraph does.
var draw := Callable()
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	outline = d.get("outline", outline)
	aim = d.get("aim", aim)
	strike = d.get("strike", strike)
	draw = d.get("draw", draw)
	mod_id = p_mod_id


## The outline as a list of polygons.
func polygons(telegraph: Dictionary) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if not outline.is_valid():
		return out
	var made: Variant = outline.call(telegraph)
	for polygon: Variant in (made if made is Array else [made]):
		if polygon is PackedVector2Array and polygon.size() >= 3:
			out.append(polygon)
	return out


## Whether a body of this radius standing at `feet` touches the area round `point`. Heights are the caller's.
func touches(telegraph: Dictionary, point: Vector3, feet: Vector3, radius: float) -> bool:
	var d := Basis(Vector3.UP, float(telegraph.yaw)).inverse() * (feet - point)
	var at := Vector2(d.x, -d.z)
	for polygon in polygons(telegraph):
		if Geometry2D.is_point_in_polygon(at, polygon):
			return true
		for i in polygon.size():
			var near := Geometry2D.get_closest_point_to_segment(at, polygon[i], polygon[(i + 1) % polygon.size()])
			if near.distance_to(at) <= radius:
				return true
	return false
