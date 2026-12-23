class_name ZoneAim
extends Node3D
## Owning client: choosing where an ability with a zone (AbilityDef.zone) goes off. Its key shows a circle on the ground
## under the crosshair, clear inside with a bright rim; CONFIRM uses it there, CANCEL or the key again puts it away.
## Only the choice: the server finds the place by itself from the aim of the frame that uses it (World.zone_point).

const CONFIRM := "zone_confirm"
const CANCEL := "zone_cancel"
## The circle is this deep, for slopes, metres.
const DEPTH := 18.0
const TEXTURE_SIZE := 512
const GLOW := 1.5

static var _circle: GradientTexture2D

## The ability a place is chosen for, "" for none.
var ability := ""
## Whichever of the two buttons was pressed for a zone does nothing else until it is let go.
var _taken: Array[String] = []
var _mark: Decal


func _init() -> void:
	top_level = true
	visible = false


func active() -> bool:
	return ability != ""


func begin(id: String) -> void:
	ability = id


func stop() -> void:
	ability = ""
	visible = false


## Every input frame, before the abilities are read. True: the place is chosen.
func read_buttons() -> bool:
	_taken = _taken.filter(func(a: String) -> bool: return Input.is_action_pressed(a))
	if not active():
		return false
	var chosen := false
	for a: String in [CONFIRM, CANCEL]:
		if Input.is_action_just_pressed(a):
			_taken.append(a)
			chosen = chosen or a == CONFIRM
			if a == CANCEL:
				stop()
	return chosen and active()


## Whether the ability's own button is busy with a zone.
func takes(id: String) -> bool:
	var own := Binds.event_of(AbilityBinds.action(id))
	return _taken.any(func(a: String) -> bool: return Binds.same(Binds.event_of(a), own))


## Every drawn frame: the circle lies where the ability would go off now. drawn_off: how far from its
## place in the last tick the player is drawn, so that the circle moves as smoothly as he does.
func follow(world: World, peer_id: int, drawn_off := Vector3.ZERO) -> void:
	visible = active()
	if not visible:
		return
	var def: AbilityDef = Content.abilities[ability]
	if _mark == null:
		_mark = Decal.new()
		_mark.texture_albedo = _texture()
		_mark.texture_emission = _mark.texture_albedo
		_mark.emission_energy = GLOW
		add_child(_mark)
	_mark.modulate = def.color
	_mark.size = Vector3(def.zone * 2.0, DEPTH, def.zone * 2.0)
	global_position = world.zone_point({"kind": "player", "id": peer_id}, def.reach) + drawn_off


## Nearly nothing inside, a thin bright rim.
static func _texture() -> GradientTexture2D:
	if _circle == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.95, 0.965, 0.985, 1.0])
		gradient.colors = PackedColorArray([Color(1, 1, 1, 0.08), Color(1, 1, 1, 0.12), Color.WHITE, Color.WHITE,
			Color(1, 1, 1, 0.0)])
		_circle = GradientTexture2D.new()
		_circle.width = TEXTURE_SIZE
		_circle.height = TEXTURE_SIZE
		_circle.gradient = gradient
		_circle.fill = GradientTexture2D.FILL_RADIAL
		_circle.fill_from = Vector2(0.5, 0.5)
		_circle.fill_to = Vector2(1.0, 0.5)
	return _circle
