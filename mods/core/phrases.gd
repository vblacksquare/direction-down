extends RefCounted
## The game's own quick phrases (PhraseDef), in the order they stand on the wheel.

const PHRASES: Array[String] = ["come", "help", "wait", "go", "boss", "back", "thanks", "yes", "no", "nice"]


static func register(api: ModApi) -> void:
	for i in PHRASES.size():
		api.phrase({"id": PHRASES[i], "order": 10 * (i + 1)})
