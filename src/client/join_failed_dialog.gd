class_name JoinFailedDialog
extends Modal
## Joining did not work: says why, in plain words, and offers to try again.

signal retry_requested

var reason := ""
## The system does not let the game into the local network: a button opens the settings that do.
var refused := false


func _ready() -> void:
	build("JOIN_FAILED_TITLE", 600.0, true, true)
	add_text(reason)
	if refused:
		add_button("JOIN_FAILED_SETTINGS", OS.shell_open.bind(LocalNetwork.SETTINGS)).name = "Settings"
	var retry := add_button("JOIN_FAILED_RETRY", func() -> void:
		retry_requested.emit()
		queue_free())
	retry.name = "Retry"
	UiTheme.primary(retry)
	add_button("JOIN_FAILED_CLOSE", queue_free).name = "Close"
