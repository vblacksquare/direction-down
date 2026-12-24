class_name JoinModsDialog
extends Modal
## Shown when the server's mods differ: lists what will be downloaded and from where,
## and asks before doing anything.

signal confirmed
## Some mod can't be had: the player may have put it in place meanwhile.
signal retry_requested

## Result of Modpack.plan().
var plan: Dictionary


func _ready() -> void:
	build("JOIN_MODS_TITLE", 660.0, true, true)
	if not plan.missing.is_empty():
		add_text(tr("JOIN_MODS_MISSING") % ", ".join(plan.missing), UiStyle.blood)
		add_button("JOIN_FAILED_RETRY", func() -> void:
			retry_requested.emit()
			queue_free()).name = "Retry"
		add_button("JOIN_MODS_CLOSE", queue_free)
		return
	if not plan.download.is_empty():
		add_text(tr("JOIN_MODS_DOWNLOAD"))
		for entry: Dictionary in plan.download:
			add_text(tr("JOIN_MODS_ENTRY") % [entry.id, entry.version, entry.repo], UiStyle.spirit)
		add_text(tr("MODS_TRUST"), UiStyle.blood)
	if not plan.enable.is_empty():
		add_text(tr("JOIN_MODS_ENABLE") % ", ".join(plan.enable))
	if not plan.disable.is_empty():
		add_text(tr("JOIN_MODS_DISABLE") % ", ".join(plan.disable))
	add_text(tr("JOIN_MODS_RESTART_NOTE"))
	UiTheme.primary(add_button("JOIN_MODS_RESTART" if plan.download.is_empty() else "JOIN_MODS_CONFIRM", func() -> void:
		Modal.clear(buttons)
		confirmed.emit()))
	add_button("JOIN_MODS_CANCEL", queue_free)


func show_progress(text: String) -> void:
	add_text(text)


func show_failure(errors: PackedStringArray) -> void:
	Modal.clear(body)
	Modal.clear(buttons)
	add_text(tr("JOIN_MODS_FAILED"), UiStyle.blood)
	Sfx.play("ui_error")
	for line in errors:
		add_text(line)
	add_button("JOIN_MODS_CLOSE", queue_free)
