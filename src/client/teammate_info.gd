class_name TeammateInfo
## What the others are told about a player: the line in the team list and the tag over its head.

const DEAD_COLOR := Color(0.75, 0.72, 0.7)


## Whether this computer's player may see the health of `p`: not of another team's, unless the rule "team_health".
static func health_shown(p: Player) -> bool:
	var teams := p.world.teams
	var local := p.world.local_player
	return not teams.active or local == null or Dials.of("team_health") > 0.5 \
		or not Teams.apart(teams.team_of(local.peer_id), teams.team_of(p.peer_id))


## "78 / 100", or that it is dead, being revived or only watching.
static func status(p: Player) -> String:
	if p.alive and not health_shown(p):
		return ""
	if p.alive:
		return "%d / %d" % [ceili(p.hp), roundi(p.stats.get("max_health", 100.0))]
	if p.revive_progress > 0.0:
		return TranslationServer.translate("TEAM_REVIVING") % roundi(p.revive_progress * 100.0)
	return TranslationServer.translate("TEAM_WATCHING" if p.waiting else "TEAM_DEAD")


static func show_tag(label: Label3D, p: Player) -> void:
	# A run that is over has nobody to tell apart.
	label.transparency = 1.0 if p.world.run_over else 0.0
	var text := "%s\n%s" % [p.player_name.to_upper(), status(p).to_upper()]
	var color := Palette.PLAYER_NEON.lightened(0.4) if p.alive else DEAD_COLOR
	var team := TeamLook.of(p.world, p.peer_id)
	if team:
		# The mark and the name of the team say it without the colour.
		text = "%s %s\n%s" % [TeamLook.sign_of(team), TranslationServer.translate(team.name_key).to_upper(),
			text.strip_edges()]
		if p.alive:
			color = TeamLook.color_of(team).lightened(0.25)
	if Hooks.has_handlers("nameplate.show"):
		PlayerDress.nameplate(label, p, text, color)
	elif label.text != text:
		label.text = text
		label.modulate = color
