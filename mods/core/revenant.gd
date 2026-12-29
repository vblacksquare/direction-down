extends RefCounted
## The revenant: a dead knight in a hooded robe with a two-handed sword. He has his body, his clips and his look
## (tools/blender/revenant.py), but no weapon or abilities of his own yet, so the character selection does not offer him. To
## bring him in give him "items" and drop "selectable".

const COLOR := Color(0.52, 0.55, 0.47)

## His cloth, bones and leather and his sword in the game's cel shading (CharacterDef.surfaces). The occlusion in the sword's
## picture is only where it is bare steel, for the glint: the wrapped handle has none.
const LOOK := {
	"revenant_cloth": {"albedo": Color(1.0, 0.975, 0.9), "brightness": 0.86, "occlusion": 0.6, "relief": 0.45},
	"revenant_bones": {"albedo": Color(1.0, 0.955, 0.9), "brightness": 0.74, "occlusion": 0.0, "relief": 0.0},
	"revenant_sword": {"brightness": 1.0, "occlusion": 0.0, "relief": 0.0, "shine": 0.3},
}
## The robe below the thighs (CharacterDef.swings). The clips lay it over his legs; the springs only let it lag behind.
const ROBE := {"chains": ["robe_f_1", "robe_fr_1", "robe_r_1", "robe_br_1", "robe_b_1", "robe_bl_1", "robe_l_1", "robe_fl_1"],
	"stiffness": 2.6, "drag": 0.35, "gravity": 0.5, "radius": 0.02, "tip": 0.06, "floor": 0.04, "fall": 3.0,
	"off": {"thigh.R": 0.09, "thigh.L": 0.09, "shin.R": 0.075, "shin.L": 0.075}}


static func register(api: ModApi) -> void:
	api.character({"id": "revenant", "selectable": false, "color": COLOR, "model": "models/revenant.glb",
		"surfaces": LOOK, "swings": [ROBE], "stance": {"clip": "stance"}})
