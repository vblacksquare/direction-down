class_name Rumble
## The gamepad shakes: hurt, a heavy blow, the boss's warnings. Only on the pad in use, with a switch and a
## strength in the settings. A mod changes `kinds`, adds its own, or changes and cancels one shake in the
## "pad.rumble" hook {kind, weak, strong, seconds, cancel}.

## Kind -> [weak motor, strong motor (both 0..1), seconds].
static var kinds: Dictionary = {
	"hurt": [0.35, 0.2, 0.16],
	"blow": [0.45, 0.65, 0.2],
	"quake": [0.2, 0.85, 0.35],
	"warning": [0.55, 0.0, 0.22],
	"roar": [0.35, 0.7, 0.7],
}
## The last shake played, [kind, weak, strong, seconds] (for tests).
static var last: Array = []


static func play(kind: String, scale: float = 1.0) -> void:
	if not Gamepad.active or not Settings.values.pad_rumble or not kinds.has(kind):
		return
	var k: Array = kinds[kind]
	var strength := float(Settings.values.pad_rumble_strength) * scale
	var weak := clampf(float(k[0]) * strength, 0.0, 1.0)
	var strong := clampf(float(k[1]) * strength, 0.0, 1.0)
	var seconds := float(k[2])
	if Hooks.has_handlers("pad.rumble"):
		var ctx := Hooks.emit("pad.rumble", {"kind": kind, "weak": weak, "strong": strong, "seconds": seconds,
			"cancel": false})
		if ctx.cancel:
			return
		weak = ctx.weak
		strong = ctx.strong
		seconds = ctx.seconds
	if weak <= 0.0 and strong <= 0.0:
		return
	last = [kind, weak, strong, seconds]
	Input.start_joy_vibration(Gamepad.device, weak, strong, seconds)
