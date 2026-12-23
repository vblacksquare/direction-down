class_name TeamLook
## Client: how a team is told from another: its colour (with the palettes for colour blindness), the shape of its mark
## (Access.MARKS) on the minimap and the sign of that shape in texts, and an outline round its players.

## The shapes as characters, by Access.MARKS; a font without one falls back to the system's.
const SIGNS := {"circle": "●", "triangle": "▲", "diamond": "◆", "star": "★", "square": "■", "hexagon": "⬢",
	"cross": "✚"}
## The outline round a player of a team, pixels close up and far away.
const WIDTH := 3.0
const FAR_WIDTH := 1.6
const OUTLINE := preload("res://src/client/outline.gdshader")
## Marks a mesh that wears a team's outline, and what it wore before.
const WORN := &"team_outline"

static var _materials: Dictionary = {}


## The team of a player, null for none.
static func of(world: World, peer: int) -> TeamDef:
	return Content.teams.get(world.teams.team_of(peer)) if world.teams.active else null


## Its place among the teams registered: what a team without a mark or a colour of its own goes by.
static func _index(team: TeamDef) -> int:
	return maxi(Content.teams.keys().find(team.id), 0)


static func color_of(team: TeamDef) -> Color:
	if int(Settings.values.colorblind) == Access.NONE:
		return team.color
	var own: Variant = team.blind_colors.get(Access.KINDS[int(Settings.values.colorblind)])
	return own if own is Color else Access.player_color(_index(team))


static func mark_of(team: TeamDef) -> String:
	return team.mark if team.mark in Access.MARKS else Access.MARKS[_index(team) % Access.MARKS.size()]


static func sign_of(team: TeamDef) -> String:
	return SIGNS[mark_of(team)]


## The minimap's entry for a player of a team: its colour and its mark.
static func on_map(world: World, p: Player, entry: Dictionary) -> Dictionary:
	var team := of(world, p.peer_id)
	if team:
		entry["color"] = color_of(team)
		entry["team"] = team.id
		entry["team_mark"] = mark_of(team)
	return entry


## Puts the team's outline round the other players' bodies, and takes it off where there is no team any more.
static func dress(world: World) -> void:
	for p: Player in world.players.values():
		if p.visual == null or p.is_local:
			continue
		var team := of(world, p.peer_id)
		var key := "%s:%s" % [team.id, color_of(team).to_html()] if team else ""
		if key == "" and not p.visual.has_meta(WORN):
			continue
		for mi: MeshInstance3D in p.visual.find_children("*", "MeshInstance3D", true, false):
			if mi.get_meta(WORN, "") == key:
				continue
			# A look's overlay (LookView) is not to be painted over.
			if mi.material_overlay != null and not mi.has_meta(WORN):
				continue
			if key == "":
				mi.material_overlay = null
				mi.remove_meta(WORN)
			else:
				mi.material_overlay = _material(key, color_of(team))
				mi.set_meta(WORN, key)
		if key == "":
			p.visual.remove_meta(WORN)
		else:
			p.visual.set_meta(WORN, key)


static func _material(key: String, color: Color) -> ShaderMaterial:
	if not _materials.has(key):
		var out := ShaderMaterial.new()
		out.shader = OUTLINE
		out.set_shader_parameter("color", color)
		out.set_shader_parameter("width", WIDTH)
		out.set_shader_parameter("far_width", FAR_WIDTH)
		_materials[key] = out
	return _materials[key]
