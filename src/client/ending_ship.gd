class_name EndingShip
extends Node3D
## Client, looks only: the way home after a won run (EndingScreen). The ship's hall of the flights between
## planets (ShipBayView), the living of the party sitting on the edge of its terrace, tired, and the planet they burned going
## dark and falling behind. It hangs where the ship of a flight does, over the level, which is hidden meanwhile.
## It may be built ahead of time, a part a frame (build_step), so that the ending starts without a hitch.

## Where heroes settle [x, z, turn] on the floor of the pit, by the shut hatch, by how many there are; turn 0 looks
## across it. More than the last row holds sit round them and on the edge of the terrace.
const SEATS := {
	1: [Vector3(-0.7, 2.9, -0.7)],
	2: [Vector3(-1.5, 2.9, -0.75), Vector3(1.05, 2.5, 0.3)],
	3: [Vector3(-2.2, 2.7, -0.8), Vector3(-0.15, 2.3, -0.4), Vector3(2.0, 2.8, 0.35)],
	4: [Vector3(-3.0, 2.3, -0.85), Vector3(-1.1, 2.1, -0.5), Vector3(0.95, 3.0, 0.1), Vector3(2.9, 2.2, 0.45)],
}
const BEHIND: Array[Vector3] = [Vector3(-4.4, 6.6, -0.6), Vector3(4.4, 6.6, 0.5), Vector3(-4.3, 1.4, -0.6),
	Vector3(4.3, 1.4, 0.4), Vector3(-5.9, 5.2, -0.9), Vector3(5.9, 5.2, 0.6), Vector3(-4.2, -1.2, -0.5),
	Vector3(4.1, -1.3, 0.3)]
const MOST := 12
## The camera: from where, to where, and what it looks at, in the compartment's own space; seconds it travels, and
## what it still creeps on by afterwards.
const EYE_FROM := Vector3(-0.9, 3.1, 12.0)
const EYE_TO := Vector3(-0.2, 2.7, 10.2)
const LOOK_FROM := Vector3(2.4, 3.0, -8.35)
const LOOK_TO := Vector3(3.0, 2.7, -8.35)
const FOV := 54.0
const TRAVEL := 17.0
const CREEP := 0.012
## Seconds after which the planet begins to go out and fall behind, and how long each takes.
const DARK_FROM := 2.0
const DARK_TIME := 13.0
const AWAY_TIME := 22.0
## The cold light that comes in at the window, as the fire's dies.
const WINDOW_COLOR := Color(0.46, 0.64, 1.0)

var bay: ShipBayView
var camera: Camera3D
## The models of the heroes in it, in the order of `party`.
var heroes: Array[Node3D] = []
## [{"peer", "character", "skin": SkinDef or null, "items": {}}], the local player's first.
var party: Array = []
## Seconds into it.
var time := 0.0
## Without "menu motion" nothing travels: the camera stands where it would end up.
var calm := false
var _level: Level
var _steps: Array[Callable] = []
var _rests: Array[HeroRest] = []
var _window: SpotLight3D
var _fill: OmniLight3D


func _init(level: Level, p_party: Array, planet: String) -> void:
	name = "EndingShip"
	_level = level
	party = p_party.slice(0, MOST)
	_steps.append(_put_bay.bind(planet))
	_steps.append(_put_lights)
	for i in party.size():
		_steps.append(_put_hero.bind(i))


## One part of it; true once all are there.
func build_step() -> bool:
	if not _steps.is_empty():
		(_steps.pop_front() as Callable).call()
	return _steps.is_empty()


func build_all() -> void:
	while not build_step():
		pass


## Who of the party is in it, as told by peer ids: whether what was built ahead still fits.
func peers() -> Array:
	return party.map(func(h: Dictionary) -> int: return int(h.get("peer", 0)))


## Looked at from now on.
func open() -> void:
	build_all()
	visible = true
	camera.make_current()
	advance(0.0, 0.0)


## Every frame once it is open.
func advance(delta: float, _ending_time: float) -> void:
	time += delta
	var along := 1.0 if calm else _ease(clampf(time / TRAVEL, 0.0, 1.0))
	var eye := EYE_FROM.lerp(EYE_TO, along)
	var at := LOOK_FROM.lerp(LOOK_TO, along)
	if not calm:
		eye.z -= maxf(time - TRAVEL * 0.8, 0.0) * CREEP
	camera.global_position = ShipBay.ORIGIN + eye
	camera.look_at(ShipBay.ORIGIN + at)
	var gone := smoothstep(0.0, 1.0, (time - DARK_FROM) / DARK_TIME)
	bay.advance(30.0 + time, -1.0, delta)
	bay.die_out(gone, 0.3 if calm else clampf(time / AWAY_TIME, 0.0, 1.0))
	_window.light_energy = lerpf(2.2, 4.2, gone)
	for rest in _rests:
		rest.advance(time, delta)


## Gentle at both ends, and never quite still in the middle.
static func _ease(x: float) -> float:
	return lerpf(x, smoothstep(0.0, 1.0, x), 0.7)


func _put_bay(planet: String) -> void:
	bay = ShipBayView.new()
	add_child(bay)
	bay.setup(_level, {"from": planet, "boards": []}, "")
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.1
	camera.far = 80.0
	camera.environment = bay.environment
	add_child(camera)


func _put_lights() -> void:
	_window = SpotLight3D.new()
	_window.light_color = WINDOW_COLOR
	_window.spot_range = 34.0
	_window.spot_angle = 40.0
	_window.spot_attenuation = 0.6
	add_child(_window)
	_window.position = ShipBay.ORIGIN + Vector3(6.2, 9.6, -5.5)
	_window.basis = Basis.looking_at(Vector3(-0.5, -0.62, 1.0))
	_window.shadow_enabled = Graphics.full_renderer()
	# Just enough on their backs that who they are can be told.
	_fill = OmniLight3D.new()
	_fill.light_color = WINDOW_COLOR
	_fill.light_energy = 0.55
	_fill.omni_range = 7.0
	add_child(_fill)
	_fill.position = ShipBay.ORIGIN + Vector3(2.2, 2.8, 6.4)


func _put_hero(i: int) -> void:
	var who: Dictionary = party[i]
	var id := str(who.get("character", ""))
	var path := Models.path_of(id)
	var skin: SkinDef = who.get("skin")
	var model := Models.player(Palette.solid(Palette.PLAYER_BODY), Skins.neon(skin), path)
	if model == null:
		return
	Skins.paint(model, skin)
	var place := Node3D.new()
	var seat := seat_of(i, party.size())
	add_child(place)
	place.position = ShipBay.ORIGIN + Vector3(seat.x, 0.0, seat.y)
	place.position.y += ShipBay.floor_at(place.position)
	place.rotation.y = seat.z
	place.add_child(model)
	Models.set_ghost_presence(model, 1.0)
	Models.set_ghost_hand(model, 0.0)
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		Accessories.attach(skeletons[0], path).show_items(who.get("items", {}))
	heroes.append(model)
	var def: CharacterDef = Content.characters.get(id)
	var alike := 0
	for k in i:
		if str(party[k].get("character", "")) == id:
			alike += 1
	_rests.append(HeroRest.new(model, def.rig if def else {}, alike))
	if def and def.size != 1.0 and def.rig.is_empty():
		model.scale = Vector3.ONE * def.size


## [x, z, turn] of the hero number `i` of `n`.
static func seat_of(i: int, n: int) -> Vector3:
	var front: Array = SEATS[clampi(n, 1, 4)]
	return front[i] if i < front.size() else BEHIND[(i - front.size()) % BEHIND.size()]
