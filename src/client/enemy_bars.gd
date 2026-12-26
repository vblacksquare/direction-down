class_name EnemyBars
extends Control
## HUD: a bar over every enemy in sight with its name, health and the harmful effects on it. Three or more ordinary
## ones standing together (EnemyCrowds) share one, which says how many they are and their health in all; an elite among
## them keeps its own. Every bar stays over its enemies and none is moved aside; where they would lie over one another,
## the less important say less (_declutter): its stroke alone, or nothing.
## In a horde (EnemyView.crowded) only the nearest HORDE_BARS in the picture, the elites, the allies, the one aimed at
## and those struck lately are looked at, who they are every LOOK_TIME; the bar of a crowd counts the others about it
## as well (_count_rest).
## Hook "enemy.bars": mods may change the bars before they are drawn.

## Metres: no bars further than this; they fade from FADE_FROM on.
const REACH := 50.0
const FADE_FROM := 40.0
## Seconds between two looks at who stands with whom and what is behind a wall.
const LOOK_TIME := 0.25
## In a horde, how many of the nearest have a bar.
const HORDE_BARS := 200
## How far round its enemy's feet a bar may still be in the picture, metres.
const BAR_REACH := 6.0
## Metres between a head and its bar.
const ABOVE := 0.35
## Pixels at full size: health of one enemy and of a crowd, how much the strokes lean, the sign of an effect.
const ONE := Vector2(62.0, 5.0)
const CROWD := Vector2(128.0, 9.0)
const LEAN := 0.35
const SIGN := 17.0
const CROWD_SIGN := 20.0
const SIGN_GAP := 4.0
## How much a bar says: nothing, its stroke of health, all of it (name, effects).
enum Says { NOTHING, STROKE, ALL }
## Bars that say all at once, and bars at all: more cover the fight and nobody reads them.
const MOST_NAMED := 8
const MOST_BARS := 22
## The enemy aimed at: its bar is this near above the crosshair, pixels.
const AIM_UNDER := 50.0
const AIM_NEAR := 90.0
## Full size up to NEAR metres, FAR_SCALE of it at REACH.
const NEAR := 12.0
const FAR_SCALE := 0.62
const FADE_RATE := 7.0
## How fast the bar of a crowd glides to its new middle when some come or go.
const GLIDE_RATE := 3.0
const TRACK_ALPHA := 0.72
const MIXED := -1
## The teammates' neon (TeammateInfo).
static var ALLY_COLOR := Palette.PLAYER_NEON.lightened(0.4)  # gdlint: ignore=class-variable-name

var world: World
## A part of the screen something else is written in (the planet's name): bars there say nothing for that long.
var keep_clear := Rect2()
var crowds := EnemyCrowds.new()
## What was drawn last, see the hook.
var bars: Array = []
var _look_in := 0.0
## In a horde, the slots the bars are of, as of the last look.
var _picked: Array = []
## Bar key -> {"alpha", "seen" (not behind a wall), "at", "slots" (of the frame before), "slide" (metres left to glide),
## "says" (Says), "words" and "stroke" (how much of the name and of the stroke shows, 0..1), "aimed"}
var _state: Dictionary = {}
## Bars ready to draw: [bar, screen position, scale, alpha, metres away, words, stroke, aimed].
var _placed: Array = []
var _widths: Dictionary = {}  # font size -> {text: width}
## type * 256 + elite -> the name over one enemy, MIXED -> over a crowd of several types; in the language _titles_locale.
var _titles: Dictionary = {}
var _titles_locale := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func update(p_world: World, delta: float) -> void:
	world = p_world
	var t := Perf.begin()
	_placed.clear()
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	# Allies keep their bars with enemy bars off, as teammates keep their tags.
	var things: bool = world.entities.targetable > 0
	var wanted: bool = world.enemy_view != null and (Settings.values.enemy_bars or things
		or not world.enemy_view.sides.is_empty())
	if camera and wanted and not world.run_over and not world.loading_level:
		_look_in -= delta
		var look := _look_in <= 0.0
		if look:
			_look_in = LOOK_TIME
		bars = build(camera.global_position, look, EnemyView.sides_of(camera))
		Hooks.emit("enemy.bars", {"world": world, "bars": bars})
		# After the hook: its bars are of enemies, with their slots.
		if things:
			bars.append_array(_entity_bars(camera.global_position))
		_place(camera, look, delta)
	else:
		bars = []
		_state.clear()
		crowds.clear()
		_look_in = 0.0
	queue_redraw()
	Perf.end("enemy_bars", t)


## Whether the enemy in `slot` has a bar of its own on the screen.
func names(slot: int) -> bool:
	return _placed.any(func(p: Array) -> bool: return p[0].slots.size() == 1 and p[0].slots[0] == slot and p[3] > 0.3)


## The bars for a camera at `from`. regroup: also look again at who stands with whom. sides: of the camera
## (EnemyView.sides_of): no bar is made for what is out of the picture.
func build(from: Vector3, regroup: bool, sides: Array[Plane] = []) -> Array:
	var view := world.enemy_view
	var locale := TranslationServer.get_locale()
	if locale != _titles_locale:
		_titles_locale = locale
		_titles.clear()
	var picked: Variant = null
	if view.crowded():
		if regroup or _picked.is_empty():
			_picked = view.notable(from, REACH, HORDE_BARS, sides)
			var aimed := _aimed()
			if aimed >= 0 and aimed not in _picked:
				_picked.append(aimed)
		picked = _picked
	var bodies := view.living(from, REACH, picked)
	if not Settings.values.enemy_bars:
		for slot: int in bodies.keys():
			if not view.is_ally(slot):
				bodies.erase(slot)
	# A boss has its bar at the top of the screen.
	if world.boss_view:
		for slot: int in world.boss_view.bar_slots():
			bodies.erase(slot)
	crowds.refresh(bodies, view.lives)
	if regroup:
		var alone := {}
		for slot: int in bodies:
			if bodies[slot][5] > 0 or view.is_ally(slot):
				alone[slot] = true  # an elite keeps its name, an ally is told apart
		crowds.regroup(bodies, alone)
	var out: Array = []
	var rest: Dictionary = _count_rest(bodies) if view.crowded() else {}  # crowd -> enemies about it not looked at
	for crowd in crowds.crowds:
		if EnemyView.in_sight(sides, crowd.centre, from.distance_squared_to(crowd.centre), BAR_REACH):
			out.append(_crowd_bar(crowd, bodies, rest.get(crowd, 0)))
	for slot: int in bodies:
		var at: Vector3 = bodies[slot][2]
		if not crowds.of_slot.has(slot) and EnemyView.in_sight(sides, at, from.distance_squared_to(at), BAR_REACH):
			out.append(_single_bar(slot, bodies[slot]))
	return out


## In a horde only some of a crowd are looked at: the others are counted by the squares of ground they stand in, each
## square for the nearest big crowd that reaches it.
func _count_rest(bodies: Dictionary) -> Dictionary:
	var view := world.enemy_view
	var big: Array = crowds.crowds.filter(func(c: EnemyCrowds.Crowd) -> bool:
		return c.members.size() >= EnemyCrowds.BIG_UNTIL)
	var out := {}
	if big.is_empty():
		return out
	var known := {}  # square -> how many of it are looked at
	for slot: int in bodies:
		var square := view.square_of(slot)
		known[square] = int(known.get(square, 0)) + 1
	var squares := view.squares()
	for square: Vector2i in squares:
		var more: int = (squares[square] as Dictionary).size() - int(known.get(square, 0))
		if more <= 0:
			continue
		var at := (Vector2(square) + Vector2(0.5, 0.5)) * EnemyCells.CELL
		var best: EnemyCrowds.Crowd = null
		var near := INF
		for crowd: EnemyCrowds.Crowd in big:
			var d := at.distance_to(Vector2(crowd.centre.x, crowd.centre.z))
			if d <= EnemyCrowds.LEAVE * crowd.reach and d < near:
				near = d
				best = crowd
		if best:
			out[best] = int(out.get(best, 0)) + more
	return out


## The slot of the enemy in the middle of the picture, -1 for none.
func _aimed() -> int:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return -1
	var from := camera.global_position
	return world.enemy_view.ray_hit(from, from - camera.global_basis.z * REACH)[1]


## A bar over every entity that can be hurt, as an ally has one; {"entity": id} instead of enemy slots. With enemy
## bars off only those of the players' side. Another team's is a foe's.
func _entity_bars(from: Vector3) -> Array:
	var out: Array = []
	for e: Dictionary in world.entities.list.values():
		var ally: bool = e.team == EnemySides.PLAYERS \
			and not Teams.apart(world.teams.team_of(multiplayer.get_unique_id()), world.teams.of_body(Entities.ref(e.id)))
		var at: Vector3 = e.position
		if e.max_health <= 0.0 or not (ally or Settings.values.enemy_bars) or from.distance_to(at) > REACH:
			continue
		var def := Entities.def_of(e)
		var title := Describe.label(def.name_key, def.id).to_upper()
		out.append({"key": "e%d" % e.id, "slots": [], "entity": e.id, "count": 1,
			"name": tr("HUD_ALLY_NAME") % title if ally else title, "color": ALLY_COLOR if ally else UiStyle.bone,
			"share": e.health / e.max_health, "text": "", "effects": [], "ally": ally,
			"position": at + Vector3(0.0, def.height + ABOVE, 0.0), "wide": false})
	return out


func _single_bar(slot: int, b: Array) -> Dictionary:
	var view := world.enemy_view
	# Kept: translating and uppercasing a name for every bar costs more than the rest of the bar.
	var kind: int = b[1] * 256 + b[5]
	var title: String = _titles.get(kind, "")
	var elite: EliteDef = view.elites()[b[5] - 1] if b[5] > 0 and b[5] <= view.elites().size() else null
	var color := Access.color(elite.color, elite.blind_colors) if elite else UiStyle.bone
	if title == "":
		title = Describe.enemy_name(view.types()[b[1]], elite).to_upper()
		_titles[kind] = title
	var ally := view.is_ally(slot)
	return {"key": "%d/%d" % [slot, b[0]], "slots": [slot], "count": 1, "mark": elite.mark if elite else "",
		"name": tr("HUD_ALLY_NAME") % title if ally else title, "color": ALLY_COLOR if ally else color,
		"share": b[3], "text": "", "effects": _sorted(view.debuffs_of(slot)), "ally": ally,
		"position": (b[2] as Vector3) + Vector3(0.0, view.height_of(b[1], b[5], b[6]) + ABOVE, 0.0), "wide": false}


## rest: enemies of the crowd not among `bodies` (_count_rest); health and effects are taken to be as those of the ones
## that are.
func _crowd_bar(crowd: EnemyCrowds.Crowd, bodies: Dictionary, rest: int = 0) -> Dictionary:
	var view := world.enemy_view
	var effects := {}  # effect index -> how many are under it
	var health := 0.0
	var full := crowd.fallen
	var tallest := 0.0
	var kind := MIXED  # of the names; that of all of them, if it is one
	var first := true
	for slot: int in crowd.members:
		var b: Array = bodies[slot]
		health += float(b[3]) * float(b[4])
		full += b[4]
		tallest = maxf(tallest, view.height_of(b[1], b[5], b[6]))
		if first:
			kind = b[1] * 256
			first = false
		elif kind != b[1] * 256:
			kind = MIXED
		if view.has_effects(slot):
			for e: int in view.debuffs_of(slot):
				effects[e] = int(effects.get(e, 0)) + 1
	var count := crowd.members.size() + rest
	if rest > 0:
		var share := float(count) / crowd.members.size()
		health *= share
		full *= share
		for e: int in effects:
			effects[e] = roundi(effects[e] * share)
	var title: String = _titles.get(kind, "")
	if title == "":
		title = tr("HUD_CROWD_NAME") if kind == MIXED else Describe.enemy_name(view.types()[kind / 256], null).to_upper()
		_titles[kind] = title
	return {"key": "c%d" % crowd.id, "slots": crowd.members.keys(), "count": count,
		"name": "×%d  %s" % [count, title], "color": UiStyle.bone, "share": health / maxf(full, 1.0),
		"text": "%d / %d" % [ceili(health), ceili(full)], "effects": _sorted(effects),
		"position": crowd.centre + Vector3(0.0, tallest + ABOVE, 0.0), "wide": true}


## [effect index, number] each, the most important effect first.
static func _sorted(effects: Dictionary) -> Array:
	if effects.is_empty():
		return []
	var defs := Effects.defs()
	var order := effects.keys()
	order.sort_custom(func(a: int, b: int) -> bool:
		return defs[a].priority > defs[b].priority or (defs[a].priority == defs[b].priority and a < b))
	return order.map(func(e: int) -> Array: return [e, effects[e]])


## The harmful effects of one enemy, for paint_effects().
static func effects_of(view: EnemyView, slot: int) -> Array:
	return _sorted(view.debuffs_of(slot))


## Puts the bars on the screen, each over its enemies.
func _place(camera: Camera3D, look: bool, delta: float) -> void:
	var from := camera.global_position
	var screen := get_viewport_rect().grow(80.0)
	var kept := {}
	for bar: Dictionary in bars:
		var at: Vector3 = bar.position
		var s: Dictionary = _state.get(bar.key, {})
		var fresh := s.is_empty()
		if fresh:
			s = {"alpha": 0.0, "seen": false, "at": at, "slots": bar.slots, "slide": Vector3.ZERO,
				"says": Says.STROKE, "words": 0.0, "stroke": 0.0, "aimed": false}
		kept[bar.key] = s
		if bar.wide:
			# The middle of a crowd jumps as they come and go: glide there. Else the bar goes exactly as they do.
			if bar.slots != s.slots:
				s.slide += (s.at as Vector3) - at
				s.slots = bar.slots
			s.slide *= exp(-delta * GLIDE_RATE)
			s.at = at
			at += s.slide
		var on_screen := not camera.is_position_behind(at)
		var point := camera.unproject_position(at) if on_screen else Vector2.ZERO
		on_screen = on_screen and screen.has_point(point)
		if (look or fresh) and on_screen:
			s.seen = _in_sight(from, bar)
		var far := from.distance_to(at)
		s.alpha = move_toward(s.alpha, 1.0 if s.seen else 0.0, delta * FADE_RATE)
		var alpha: float = s.alpha * (1.0 - smoothstep(FADE_FROM, REACH, far))
		if not on_screen or alpha <= 0.01:
			continue
		var scale := lerpf(1.0, FAR_SCALE, smoothstep(NEAR, REACH, far))
		_placed.append([bar, point.round(), scale, alpha, far])
	_state = kept
	# Those of one enemy over those of crowds, the nearest over the others.
	_placed.sort_custom(func(a: Array, b: Array) -> bool:
		return a[4] > b[4] if a[0].wide == b[0].wide else a[0].wide)
	# Who says what is settled a few times a second; it fades from one to the other.
	if look:
		_declutter(get_viewport_rect().size * 0.5)
	for p: Array in _placed:
		var s: Dictionary = _state[p[0].key]
		s.words = move_toward(s.words, 1.0 if s.says == Says.ALL else 0.0, delta * FADE_RATE)
		s.stroke = move_toward(s.stroke, 1.0 if s.says > Says.NOTHING else 0.0, delta * FADE_RATE)
		p.append_array([s.words, s.stroke, s.aimed])


## Gives out the screen: allies and the enemy aimed at first, then elites, then crowds by their number, then the
## nearest. Who would lie over one already placed says less.
func _declutter(middle: Vector2) -> void:
	var aimed := -1
	var near := AIM_NEAR
	for i in _placed.size():
		var away := ((_placed[i][1] as Vector2) - middle + Vector2(0.0, AIM_UNDER)).length()
		if away < near:
			near = away
			aimed = i
	var order: Array = []
	for i in _placed.size():
		var bar: Dictionary = _placed[i][0]
		var s: Dictionary = _state[bar.key]
		s.aimed = i == aimed
		var rank := 0.0
		if bar.get("ally", false):
			rank = 8000.0
		elif i == aimed:
			rank = 6000.0
		elif not bar.wide and bar.color != UiStyle.bone:
			rank = 4000.0
		elif bar.wide:
			rank = 2000.0 + minf(bar.count, 500.0)
		# What spoke a moment ago keeps its word, so the names don't swap back and forth.
		rank += 40.0 * s.says - 4.0 * float(_placed[i][4])
		order.append([-rank, i])
	order.sort()
	var taken: Array[Rect2] = []
	if keep_clear.has_area():
		taken.append(keep_clear)
	var named := 0
	var shown := 0
	for entry: Array in order:
		var p: Array = _placed[entry[1]]
		var bar: Dictionary = p[0]
		var s: Dictionary = _state[bar.key]
		var must: bool = bar.get("ally", false) or s.aimed
		var whole := _room_of(bar, p[1], p[2], true)
		if must or (named < MOST_NAMED and shown < MOST_BARS and _free(taken, whole)):
			s.says = Says.ALL
			named += 1
			shown += 1
			taken.append(whole)
			continue
		var stroke := _room_of(bar, p[1], p[2], false)
		if shown < MOST_BARS and _free(taken, stroke):
			s.says = Says.STROKE
			shown += 1
			taken.append(stroke)
		else:
			s.says = Says.NOTHING


static func _free(taken: Array[Rect2], r: Rect2) -> bool:
	for other in taken:
		if other.intersects(r):
			return false
	return true


## The room a bar takes on the screen, with its name or the stroke alone.
func _room_of(bar: Dictionary, at: Vector2, scale: float, words: bool) -> Rect2:
	var size := CROWD if bar.wide else ONE
	var wide := size.x
	var high := size.y + 2.0
	if words:
		var font_size := _font_size(bar.wide)
		wide = maxf(wide, _width(bar.name, font_size))
		high += font_size + 1.0
		if not bar.effects.is_empty():
			high += CROWD_SIGN if bar.wide else SIGN
	return Rect2(at.x - wide * 0.5 * scale, at.y - high * scale, wide * scale, high * scale)


## Whether nothing of the level hides the bar, or for a crowd some of its enemies.
func _in_sight(from: Vector3, bar: Dictionary) -> bool:
	var space := world.get_world_3d().direct_space_state
	var points: Array = [bar.position]
	if bar.wide:
		for slot: int in bar.slots.slice(0, 4):
			points.append(world.enemy_view.centre_of(slot))
	for p: Variant in points:
		if p != null and space.intersect_ray(PhysicsRayQueryParameters3D.create(from, p, 1)).is_empty():
			return true
	return false


static func _font_size(wide: bool) -> int:
	return TextScale.px(18 if wide else 15)


## Text widths are asked for every frame.
func _width(text: String, size: int) -> float:
	var of_size: Dictionary = _widths.get_or_add(size, {})
	var width: float = of_size.get(text, -1.0)
	if width < 0.0:
		if of_size.size() > 256:
			of_size.clear()
		width = HudStyle.display().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		of_size[text] = width
	return width


func _draw() -> void:
	# The strokes that are all a bar says go under, so that none crosses a name.
	for named: bool in [false, true]:
		for p: Array in _placed:
			var words: float = p[5] if p.size() > 5 else 1.0
			var stroke: float = p[6] if p.size() > 6 else 1.0
			if (words > 0.0) != named or stroke <= 0.01:
				continue
			draw_set_transform(p[1], 0.0, Vector2.ONE * float(p[2]))
			_draw_bar(p[0], p[3] * stroke, words, p[7] if p.size() > 7 else true)
	draw_set_transform(Vector2.ZERO)


## words: how much of the name and the effects shows; numbers: a crowd's health in figures, for the one aimed at.
func _draw_bar(bar: Dictionary, alpha: float, words: float, numbers: bool) -> void:
	var size := CROWD if bar.wide else ONE
	var share := clampf(bar.share, 0.0, 1.0)
	_stroke(Rect2(-size.x * 0.5 - 1.5, -size.y - 1.5, size.x + 3.0, size.y + 3.0), Color(UiStyle.ink, TRACK_ALPHA * alpha))
	var ally: bool = bar.get("ally", false)
	if share > 0.0:
		_stroke(Rect2(-size.x * 0.5, -size.y, maxf(size.x * share, 2.0), size.y),
			Color(ALLY_COLOR if ally else UiStyle.blood, alpha))
	var said := alpha * words
	if said <= 0.01:
		return
	if numbers and bar.text != "":
		_text(bar.text, 11.0, 13, UiStyle.bone, said)
	var font_size := _font_size(bar.wide)
	_text(bar.name, -size.y - 5.0, font_size, bar.color, said)
	if str(bar.get("mark", "")) != "" and not ally and Access.marks():
		Access.draw_mark(self, Vector2(-_width(bar.name, font_size) * 0.5 - SIGN * 0.6, -size.y - 5.0 - font_size * 0.35),
			SIGN * 0.3, bar.mark, Color(bar.color as Color, said))
	if ally:
		_ally_sign(Vector2(-_width(bar.name, font_size) * 0.5 - SIGN * 0.6, -size.y - 5.0 - font_size * 0.35), said)
	var side := CROWD_SIGN if bar.wide else SIGN
	paint_effects(self, Vector2(0.0, -size.y - font_size - 6.0 - side * 0.5), bar.effects, side, said)


## The sign before an ally's name, a shape no enemy has: a hollow diamond with a dot in it.
func _ally_sign(at: Vector2, alpha: float) -> void:
	var r := SIGN * 0.36
	var corners := PackedVector2Array([at + Vector2(0.0, -r), at + Vector2(r, 0.0), at + Vector2(0.0, r),
		at + Vector2(-r, 0.0), at + Vector2(0.0, -r)])
	draw_polyline(corners, Color(UiStyle.ink, alpha), 5.0, true)
	draw_polyline(corners, Color(ALLY_COLOR, alpha), 2.0, true)
	draw_circle(at, 2.0, Color(ALLY_COLOR, alpha))


## A quad leaning like the strokes of the HUD.
func _stroke(r: Rect2, color: Color) -> void:
	var lean := r.size.y * LEAN
	draw_colored_polygon(PackedVector2Array([r.position + Vector2(lean, 0.0), Vector2(r.end.x + lean, r.position.y),
		r.end, Vector2(r.position.x, r.end.y)]), color)


## A line of text in the middle, standing on `y`.
func _text(text: String, y: float, size: int, color: Color, alpha: float) -> void:
	var at := Vector2(-_width(text, size) * 0.5, y)
	draw_string_outline(HudStyle.display(), at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(UiStyle.ink, alpha))
	draw_string(HudStyle.display(), at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(color, alpha))


## A row of effect signs round `middle`, each in its colour (a picture in its own) with its number when that is more
## than one. Let `c` filter with mipmaps: pictures are scaled down a lot.
static func paint_effects(c: CanvasItem, middle: Vector2, effects: Array, side: float, alpha: float) -> void:
	var font := HudStyle.display()
	var x := middle.x - (effects.size() * (side + SIGN_GAP) - SIGN_GAP) * 0.5
	for entry: Array in effects:
		var def := Effects.defs()[entry[0]]
		var color := Color(def.color.lightened(0.25), alpha)
		var box := Rect2(x, middle.y - side * 0.5, side, side)
		c.draw_rect(box, Color(UiStyle.ink, TRACK_ALPHA * alpha))
		c.draw_rect(Rect2(x, box.end.y - 1.5, side, 1.5), color)
		var icon := HudStyle.icon(def.mod_id, "effect_" + def.id)
		if icon:
			c.draw_texture_rect(icon, box.grow(-1.5), false, Color(1.0, 1.0, 1.0, alpha) if HudStyle.is_picture(icon) else color)
		else:
			c.draw_string(font, Vector2(x, box.end.y - side * 0.25), HudStyle.monogram(Describe.label(def.name_key, def.id)),
				HORIZONTAL_ALIGNMENT_CENTER, side, int(side * 0.7), color)
		if int(entry[1]) > 1:
			var number := str(entry[1])
			var at := Vector2(box.end.x - 5.0, box.end.y + 2.0)
			c.draw_string_outline(font, at, number, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(UiStyle.ink, alpha))
			c.draw_string(font, at, number, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(UiStyle.bone, alpha))
		x += side + SIGN_GAP
