extends RefCounted
## How much of the drawn shore and stone of the Ashen Coast shows (tools/textures/ashen_coast.py).

const PlanetLook := preload("planet_look.gd")

const GROUND := {"detail": 0.9, "colourful": 0.5}
const STONES := {
	"native_stone": {"tint": Color(1.08, 1.08, 1.1), "detail": 0.85, "normal_strength": 0.5, "colourful": 0.8},
	"rock": {"detail": 0.8, "normal_strength": 0.35, "colourful": 0.8},
	"rock_brown": {"detail": 0.8, "normal_strength": 0.35, "colourful": 0.8},
}


static func register(api: ModApi) -> void:
	PlanetLook.register(api, "ashen_coast", GROUND, STONES)
