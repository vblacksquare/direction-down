class_name JoinFailedDialog
extends Modal
## Joining did not work: says why, in plain words, and offers to try again.

signal retry_requested

var reason := ""


func _ready() -> void:
	build("JOIN_FAILED_TITLE")
	add_text(reason)
	add_button("JOIN_FAILED_RETRY", func() -> void:
		retry_requested.emit()
		queue_free()).name = "Retry"
	add_button("JOIN_FAILED_CLOSE", queue_free).name = "Close"
