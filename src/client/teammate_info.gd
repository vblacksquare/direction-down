class_name TeammateInfo
## What the others are told about a player: the line in the team list and the tag over its head.

const DEAD_COLOR := Color(0.75, 0.72, 0.7)


## "78 / 100", or that it is dead, being revived or only watching.
static func status(p: Player) -> String:
	if p.alive:
		return "%d / %d" % [ceili(p.hp), roundi(p.stats.get("max_health", 100.0))]
	if p.revive_progress > 0.0:
		return TranslationServer.translate("TEAM_REVIVING") % roundi(p.revive_progress * 100.0)
	return TranslationServer.translate("TEAM_WATCHING" if p.waiting else "TEAM_DEAD")


static func show_tag(label: Label3D, p: Player) -> void:
	var text := "%s\n%s" % [p.player_name.to_upper(), status(p).to_upper()]
	var color := Palette.PLAYER_NEON.lightened(0.4) if p.alive else DEAD_COLOR
	if Hooks.has_handlers("nameplate.show"):
		PlayerDress.nameplate(label, p, text, color)
	elif label.text != text:
		label.text = text
		label.modulate = color
