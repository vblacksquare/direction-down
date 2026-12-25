extends SceneTree
## Writes <model>.mounts.json for the three heroes: the mount points and, for the spearman, the areas particles rise from
## (src/shared/mount_points.gd), and player.armor.res, the placeholder of each armour slot; all found on the models
## themselves, so run it again after rebuilding one or changing the tables below. Ruda's points are the spearman's carried
## over to her bones, but for the ones of her own (RUDA_PLATES); the machine's are its own (HEX_PLATES), on its nodes.
##
## Usage: godot --headless --path . --script res://tools/gen_mounts.gd [-- --only=spearman|ruda|hex]

const MODEL := "res://mods/core/models/player.glb"
const RUDA := "res://mods/core/models/ruda.glb"
const HEX := "res://mods/core/models/spider_robot.glb"
const SKIP_SURFACES := ["ghost_hand"]
const TORSO := ["hips", "spine", "chest", "neck", "shoulder.L", "shoulder.R"]
const HEAD := ["head", "neck"]
const LEGS := ["hips", "spine", "thigh.L", "thigh.R"]
const WEAPON_BONE := "polearm"
## How far out a ray toward the surface starts, metres, and how far its neighbours are, for a smoother normal.
const REACH := 0.4
const HEX_REACH := 1.2
const SPREAD := 0.015
## Godot takes a triangle of a few square millimetres for an edge-on one and misses it: rays are cast this much bigger.
const ZOOM := 100.0
## Part of a plate's thickness that is under the surface.
const SUNK := 0.3

## Plates: id, bone, a point inside (or metres along the bone), the way out (model space: the hero faces -Z, his
## left is -X), size (width, thickness, height), bones whose skin counts, and what may differ: "up" (which way the
## point's Z looks), "normal" (instead of the surface's), "lift" (metres farther out), "scale". Points with a side are written for
## the left.
const PLATES := [
	["chest", "chest", Vector3(0, 1.33, 0), Vector3(0, 0, -1), Vector3(0.12, 0.03, 0.09), TORSO],
	["collar", "chest", Vector3(0, 1.42, 0), Vector3(0, 0.3, -1), Vector3(0.05, 0.02, 0.03), TORSO],
	["collarbone.L", "chest", Vector3(-0.1, 1.41, 0.01), Vector3(0, 0.4, -1), Vector3(0.08, 0.02, 0.03), TORSO],
	["pec.L", "chest", Vector3(-0.085, 1.34, 0), Vector3(-0.2, 0, -1), Vector3(0.07, 0.025, 0.06), TORSO],
	["ribs.L", "chest", Vector3(-0.07, 1.24, 0.01), Vector3(-0.6, 0, -0.8), Vector3(0.06, 0.02, 0.07), TORSO],
	["flank.L", "spine", Vector3(-0.05, 1.14, 0.01), Vector3(-1, 0, 0), Vector3(0.07, 0.025, 0.09), TORSO],
	["pendant", "chest", Vector3(0, 1.375, 0), Vector3(0, 0.1, -1), Vector3(0.04, 0.02, 0.05), TORSO],
	["solar_plexus", "chest", Vector3(0, 1.24, 0), Vector3(0, 0, -1), Vector3(0.06, 0.02, 0.05), TORSO],
	["belly", "spine", Vector3(0, 1.12, 0), Vector3(0, 0, -1), Vector3(0.09, 0.025, 0.06), TORSO],
	["belly_low", "hips", Vector3(0, 1.045, 0), Vector3(0, 0, -1), Vector3(0.07, 0.02, 0.035), TORSO],
	["upper_back", "chest", Vector3(0, 1.36, 0), Vector3(0, 0, 1), Vector3(0.05, 0.035, 0.13), TORSO],
	["back_slant.L", "chest", Vector3(-0.02, 1.27, 0), Vector3(0, 0, 1), Vector3(0.05, 0.03, 0.2), TORSO, {"up": Vector3(-0.55, 0.83, 0), "lift": 0.02}],
	["shoulder_blade.L", "chest", Vector3(-0.11, 1.34, 0), Vector3(0, 0, 1), Vector3(0.07, 0.03, 0.09), TORSO],
	["mid_back", "chest", Vector3(0, 1.23, 0), Vector3(0, 0, 1), Vector3(0.05, 0.03, 0.08), TORSO],
	["lat.L", "chest", Vector3(-0.1, 1.23, 0.02), Vector3(-0.5, 0, 1), Vector3(0.07, 0.025, 0.08), TORSO],
	["lower_back", "spine", Vector3(0, 1.1, 0), Vector3(0, 0, 1), Vector3(0.14, 0.035, 0.07), TORSO],
	["kidney.L", "spine", Vector3(-0.09, 1.1, 0.01), Vector3(-0.6, 0, 1), Vector3(0.05, 0.03, 0.07), TORSO],
	["tailbone", "hips", Vector3(0, 0.97, 0.01), Vector3(0, 0, 1), Vector3(0.05, 0.025, 0.05), LEGS],
	["belt_hang_01", "hips", Vector3(0.05, 0.985, 0.02), Vector3(0.75, 0, 1), Vector3(0.05, 0.03, 0.05), LEGS],
	["belt_hang_02", "hips", Vector3(-0.05, 0.985, 0.02), Vector3(-0.75, 0, 1), Vector3(0.05, 0.03, 0.05), LEGS],
	["belt_hang_03", "hips", Vector3(0.05, 0.985, 0.0), Vector3(1, 0, 0.05), Vector3(0.05, 0.03, 0.05), LEGS],
	["belt_hang_04", "hips", Vector3(-0.05, 0.985, 0.0), Vector3(-1, 0, 0.05), Vector3(0.05, 0.03, 0.05), LEGS],
	["belt_hang_05", "hips", Vector3(0.03, 0.985, 0.0), Vector3(0.12, 0, 1), Vector3(0.05, 0.03, 0.05), LEGS],
	["belt_hang_06", "hips", Vector3(-0.03, 0.985, 0.0), Vector3(-0.12, 0, 1), Vector3(0.05, 0.03, 0.05), LEGS],
	["belt_hang_07", "hips", Vector3(0.05, 0.985, 0.0), Vector3(0.7, 0, -1), Vector3(0.05, 0.03, 0.05), LEGS],
	["belt_hang_08", "hips", Vector3(-0.05, 0.985, 0.0), Vector3(-0.7, 0, -1), Vector3(0.05, 0.03, 0.05), LEGS],
	["belt_front", "hips", Vector3(0, 0.975, 0), Vector3(0, 0, -1), Vector3(0.06, 0.02, 0.04), LEGS],
	["belt_side.L", "hips", Vector3(-0.05, 0.99, 0.01), Vector3(-1, 0, 0), Vector3(0.06, 0.03, 0.045), LEGS],
	["belt_back.L", "hips", Vector3(-0.08, 0.985, 0.01), Vector3(-0.3, 0, 1), Vector3(0.06, 0.035, 0.05), LEGS],
	["pocket.L", "hips", Vector3(-0.085, 0.93, 0), Vector3(-0.35, 0, -1), Vector3(0.06, 0.02, 0.07), LEGS],
	["buttock.L", "hips", Vector3(-0.085, 0.89, 0.02), Vector3(0, 0, 1), Vector3(0.07, 0.025, 0.07), LEGS],
	["hip.L", "hips", Vector3(-0.09, 0.93, 0.01), Vector3(-1, 0, 0), Vector3(0.07, 0.03, 0.09), ["hips", "thigh.L"]],
	["nape", "neck", Vector3(0, 1.475, 0.02), Vector3(0, 0, 1), Vector3(0.045, 0.025, 0.045), TORSO],
	["throat", "neck", Vector3(0, 1.48, 0.01), Vector3(0, 0, -1), Vector3(0.03, 0.015, 0.03), HEAD],
	["neck_side.L", "neck", Vector3(0, 1.485, 0.015), Vector3(-1, 0, 0), Vector3(0.03, 0.015, 0.035), TORSO + HEAD],
	["back_of_head", "head", Vector3(0, 1.66, 0.02), Vector3(0, 0, 1), Vector3(0.07, 0.03, 0.05), HEAD + ["hair"]],
	["back_of_head_low", "head", Vector3(0, 1.58, 0.02), Vector3(0, 0, 1), Vector3(0.06, 0.03, 0.045), HEAD + ["hair"]],
	["crown", "head", Vector3(0, 1.65, 0.02), Vector3(0, 1, 0), Vector3(0.06, 0.03, 0.08), HEAD + ["hair"]],
	["horn.L", "head", Vector3(-0.03, 1.66, 0.01), Vector3(-0.6, 1, -0.2), Vector3(0.03, 0.05, 0.03), HEAD + ["hair"]],
	["forehead", "head", Vector3(0, 1.68, 0.01), Vector3(0, 0.2, -1), Vector3(0.06, 0.02, 0.03), HEAD + ["hair"]],
	["face", "head", Vector3(0, 1.6, 0.01), Vector3(0, 0, -1), Vector3(0.09, 0.012, 0.11), HEAD],
	["eye.L", "head", Vector3(-0.036, 1.62, 0.01), Vector3(0, 0, -1), Vector3(0.03, 0.015, 0.02), HEAD],
	["cheek.L", "head", Vector3(-0.03, 1.575, 0.01), Vector3(-0.7, 0, -1), Vector3(0.03, 0.012, 0.03), HEAD],
	["chin", "head", Vector3(0, 1.525, -0.02), Vector3(0, -0.4, -1), Vector3(0.035, 0.018, 0.025), HEAD],
	["temple.L", "head", Vector3(0, 1.62, 0.0), Vector3(-1, 0, 0), Vector3(0.035, 0.02, 0.025), HEAD + ["hair"]],
	["ear.L", "head", Vector3(0, 1.6, 0.025), Vector3(-1, 0, 0), Vector3(0.025, 0.015, 0.035), HEAD],
	["trapezius.L", "shoulder.L", Vector3(-0.13, 1.4, 0.02), Vector3(0, 1, 0.1), Vector3(0.08, 0.025, 0.06), TORSO],
	["shoulder.L", "upper_arm.L", Vector3(-0.25, 1.36, 0.05), Vector3(-0.75, 0.65, 0), Vector3(0.09, 0.03, 0.08), ["shoulder.L", "upper_arm.L"]],
	["shoulder_front.L", "upper_arm.L", 0.03, Vector3(-0.3, 0, -1), Vector3(0.06, 0.025, 0.07), ["shoulder.L", "upper_arm.L"]],
	["shoulder_back.L", "upper_arm.L", 0.03, Vector3(-0.3, 0, 1), Vector3(0.06, 0.025, 0.07), ["shoulder.L", "upper_arm.L"]],
	["biceps_front.L", "upper_arm.L", 0.13, Vector3(0, 0, -1), Vector3(0.05, 0.02, 0.06), ["upper_arm.L"]],
	["biceps_outer.L", "upper_arm.L", 0.13, Vector3(-1, 0, 0), Vector3(0.05, 0.02, 0.07), ["upper_arm.L"]],
	["triceps.L", "upper_arm.L", 0.13, Vector3(0, 0, 1), Vector3(0.05, 0.02, 0.07), ["upper_arm.L"]],
	["elbow.L", "forearm.L", Vector3(-0.355, 1.13, 0.07), Vector3(0, 0, 1), Vector3(0.05, 0.025, 0.06), ["upper_arm.L", "forearm.L"]],
	["elbow_inner.L", "forearm.L", 0.015, Vector3(0, 0, -1), Vector3(0.04, 0.015, 0.04), ["upper_arm.L", "forearm.L"]],
	["forearm_outer.L", "forearm.L", 0.1, Vector3(-1, 0, 0), Vector3(0.05, 0.02, 0.11), ["forearm.L"]],
	["forearm_inner.L", "forearm.L", 0.1, Vector3(1, 0, 0), Vector3(0.04, 0.02, 0.1), ["forearm.L"]],
	["wrist_top.L", "forearm.L", 0.165, Vector3(-1, 0, 0), Vector3(0.04, 0.02, 0.035), ["forearm.L", "hand.L"]],
	["hand_back.L", "hand.L", Vector3(-0.434, 0.9, 0.04), Vector3(-1, 0, 0), Vector3(0.05, 0.015, 0.045), ["hand.L"]],
	["palm.L", "hand.L", Vector3(-0.434, 0.9, 0.04), Vector3(1, 0, 0), Vector3(0.03, 0.008, 0.03), ["hand.L"]],
	["knuckle_index.L", "index.01.L", 0.004, Vector3(-1, 0, 0), Vector3(0.014, 0.01, 0.014), ["hand.L", "index.01.L"]],
	["nail_index.L", "index.03.L", 0.0107, Vector3(-1, 0.03, 0.05), Vector3(0.01, 0.005, 0.014), ["index.03.L"]],
	["knuckle_middle.L", "middle.01.L", 0.004, Vector3(-1, 0, 0), Vector3(0.014, 0.01, 0.014), ["hand.L", "middle.01.L"]],
	["nail_middle.L", "middle.03.L", 0.0107, Vector3(-1, 0.03, 0.05), Vector3(0.01, 0.005, 0.014), ["middle.03.L"]],
	["knuckle_ring.L", "ring.01.L", 0.004, Vector3(-1, 0, 0), Vector3(0.014, 0.01, 0.014), ["hand.L", "ring.01.L"]],
	["nail_ring.L", "ring.03.L", 0.0107, Vector3(-1, 0.03, 0.05), Vector3(0.01, 0.005, 0.014), ["ring.03.L"]],
	["knuckle_pinky.L", "pinky.01.L", 0.004, Vector3(-1, 0, 0), Vector3(0.014, 0.01, 0.014), ["hand.L", "pinky.01.L"]],
	["nail_pinky.L", "pinky.03.L", 0.0107, Vector3(-1, 0.03, 0.05), Vector3(0.01, 0.005, 0.014), ["pinky.03.L"]],
	["nail_thumb.L", "thumb.03.L", 0.0111, Vector3(-1, 0.05, -0.3), Vector3(0.012, 0.005, 0.015), ["thumb.02.L", "thumb.03.L"]],
	["thigh_front.L", "thigh.L", 0.17, Vector3(0, 0, -1), Vector3(0.08, 0.025, 0.12), ["thigh.L"]],
	["thigh_outer.L", "thigh.L", 0.16, Vector3(-1, 0, 0), Vector3(0.07, 0.03, 0.12), ["thigh.L"]],
	["thigh_back.L", "thigh.L", 0.17, Vector3(0, 0, 1), Vector3(0.08, 0.025, 0.12), ["thigh.L"]],
	["thigh_low.L", "thigh.L", 0.32, Vector3(0, 0, -1), Vector3(0.07, 0.02, 0.06), ["thigh.L"]],
	["knee.L", "shin.L", Vector3(-0.086, 0.48, 0.02), Vector3(0, 0, -1), Vector3(0.08, 0.03, 0.09), ["thigh.L", "shin.L"]],
	["knee_side.L", "shin.L", Vector3(-0.086, 0.485, 0.02), Vector3(-1, 0, 0), Vector3(0.05, 0.025, 0.06), ["thigh.L", "shin.L"]],
	["knee_back.L", "shin.L", 0.01, Vector3(0, 0, 1), Vector3(0.05, 0.015, 0.05), ["thigh.L", "shin.L"]],
	["shin.L", "shin.L", Vector3(-0.09, 0.32, 0.03), Vector3(0, 0, -1), Vector3(0.055, 0.025, 0.13), ["shin.L"]],
	["shin_outer.L", "shin.L", 0.15, Vector3(-1, 0, 0), Vector3(0.05, 0.025, 0.12), ["shin.L"]],
	["calf.L", "shin.L", 0.13, Vector3(0, 0, 1), Vector3(0.06, 0.025, 0.11), ["shin.L"]],
	["ankle_outer.L", "foot.L", Vector3(-0.098, 0.1, 0.05), Vector3(-1, 0, 0), Vector3(0.035, 0.02, 0.035), ["shin.L", "foot.L"]],
	["ankle_inner.L", "foot.L", Vector3(-0.098, 0.1, 0.05), Vector3(1, 0, 0), Vector3(0.03, 0.015, 0.03), ["shin.L", "foot.L"]],
	["foot.L", "foot.L", Vector3(-0.1, 0.05, -0.03), Vector3(0, 1, -0.4), Vector3(0.05, 0.02, 0.05), ["foot.L", "toe.L"]],
	["foot_outer.L", "foot.L", Vector3(-0.1, 0.04, -0.03), Vector3(-1, 0, 0), Vector3(0.06, 0.015, 0.03), ["foot.L", "toe.L"]],
	["toes.L", "toe.L", Vector3(-0.107, 0.03, -0.11), Vector3(0, 1, -0.5), Vector3(0.05, 0.018, 0.04), ["foot.L", "toe.L"]],
	["heel.L", "foot.L", Vector3(-0.098, 0.07, 0.05), Vector3(0, 0, 1), Vector3(0.04, 0.025, 0.05), ["foot.L", "shin.L"]],
	["sole.L", "foot.L", Vector3(-0.1, 0.04, -0.01), Vector3(0, -1, 0), Vector3(0.05, 0.012, 0.09), ["foot.L", "toe.L"]],
]
## Bands: id, bone, metres along the bone, bones whose skin counts.
const BANDS := [
	["neck", "neck", 0.045, ["neck", "head", "chest"]],
	["neck_low", "neck", 0.02, ["neck", "chest"]],
	["chest_band", "chest", 0.06, ["chest", "spine"]],
	["waist", "hips", 0.05, ["hips", "spine"]],
	["waist_high", "spine", 0.05, ["spine", "hips", "chest"]],
	["arm_top.L", "upper_arm.L", 0.07, ["upper_arm.L"]],
	["biceps.L", "upper_arm.L", 0.12, ["upper_arm.L"]],
	["biceps_low.L", "upper_arm.L", 0.17, ["upper_arm.L"]],
	["forearm.L", "forearm.L", 0.08, ["forearm.L"]],
	["forearm_low.L", "forearm.L", 0.13, ["forearm.L"]],
	["wrist.L", "forearm.L", 0.185, ["forearm.L", "hand.L"]],
	["hand.L", "hand.L", 0.045, ["hand.L"]],
	["thigh_top.L", "thigh.L", 0.13, ["thigh.L"]],
	["thigh.L", "thigh.L", 0.2, ["thigh.L"]],
	["thigh_band_low.L", "thigh.L", 0.3, ["thigh.L"]],
	["shin_top.L", "shin.L", 0.08, ["shin.L"]],
	["shin_band.L", "shin.L", 0.17, ["shin.L"]],
	["ankle.L", "shin.L", 0.3, ["shin.L", "foot.L"]],
	["foot_band.L", "foot.L", 0.07, ["foot.L", "toe.L"]],
	["finger_thumb.L", "thumb.02.L", 0.012, ["thumb.02.L"]],
	["finger_thumb_tip.L", "thumb.03.L", 0.012, ["thumb.03.L"]],
	["finger_index.L", "index.01.L", 0.018, ["index.01.L"]],
	["finger_index_mid.L", "index.02.L", 0.01, ["index.02.L"]],
	["finger_index_tip.L", "index.03.L", 0.008, ["index.03.L"]],
	["finger_middle.L", "middle.01.L", 0.02, ["middle.01.L"]],
	["finger_middle_mid.L", "middle.02.L", 0.011, ["middle.02.L"]],
	["finger_middle_tip.L", "middle.03.L", 0.009, ["middle.03.L"]],
	["finger_ring.L", "ring.01.L", 0.019, ["ring.01.L"]],
	["finger_ring_mid.L", "ring.02.L", 0.01, ["ring.02.L"]],
	["finger_ring_tip.L", "ring.03.L", 0.008, ["ring.03.L"]],
	["finger_pinky.L", "pinky.01.L", 0.015, ["pinky.01.L"]],
	["finger_pinky_mid.L", "pinky.02.L", 0.008, ["pinky.02.L"]],
	["finger_pinky_tip.L", "pinky.03.L", 0.007, ["pinky.03.L"]],
]
## Bands of a size of their own, level: id, bone, the middle, half sizes across and ahead. The hair is no solid thing to
## measure one on.
const HOOPS := [
	["crown_band", "head", Vector3(0, 1.745, 0.03), Vector2(0.145, 0.15)],
	["brow_band", "head", Vector3(0, 1.685, 0.025), Vector2(0.176, 0.184)],
]
## Places beside the body for what floats there: id, bone, the place. The player looks past the right shoulder, so nothing
## is there: it would hang on the crosshair.
const ORBITS := [
	["orbit_01", "chest", Vector3(-0.55, 1.7, 0.15)],
	["orbit_02", "chest", Vector3(-0.62, 1.15, 0.2)],
	["orbit_03", "chest", Vector3(0.62, 1.0, 0.15)],
]
## Ruda's own: where she is no human to be measured by, or wears her cloak and hood.
const CLOAK_BACK := ["chest", "spine", "neck", "cloak_in_0.L", "cloak_in_0.R", "cloak_out_0.L", "cloak_out_0.R", "drape.L", "drape.R"]
## She is slighter than the man things are made for.
const RUDA_SCALE := 0.85
const RUDA_HIPS := ["hips", "spine", "thigh.L", "thigh.R"]
const RUDA_PLATES := [
	["chest", "chest", Vector3(0, 1.31, 0), Vector3(0, 0, -1), Vector3(0.1, 0.03, 0.08), ["chest"]],
	["pendant", "chest", Vector3(0, 1.36, 0), Vector3(0, 0, -1), Vector3(0.04, 0.02, 0.05), CLOAK_BACK],
	["upper_back", "chest", Vector3(0, 1.4, 0), Vector3(0, 0, 1), Vector3(0.05, 0.03, 0.1), CLOAK_BACK, {"normal": Vector3(0, 0, 1)}],
	["mid_back", "chest", Vector3(0, 1.27, 0), Vector3(0, 0, 1), Vector3(0.05, 0.03, 0.08), CLOAK_BACK, {"normal": Vector3(0, 0, 1), "lift": 0.04}],
	["lower_back", "spine", Vector3(0, 1.1, 0), Vector3(0, 0, 1), Vector3(0.1, 0.03, 0.07), RUDA_HIPS, {"lift": 0.02}],
	["back_slant.L", "chest", Vector3(-0.02, 1.3, 0), Vector3(0, 0, 1), Vector3(0.05, 0.03, 0.2), CLOAK_BACK,
		{"up": Vector3(-0.5, 0.86, 0), "normal": Vector3(0, 0, 1), "lift": 0.05}],
	["shoulder_blade.L", "chest", Vector3(-0.08, 1.37, 0), Vector3(0, 0, 1), Vector3(0.06, 0.03, 0.08), CLOAK_BACK, {"normal": Vector3(-0.2, 0, 1)}],
	["trapezius.L", "shoulder.L", Vector3(-0.115, 1.4, 0.03), Vector3(0, 1, 0), Vector3(0.07, 0.025, 0.05), CLOAK_BACK, {"normal": Vector3(-0.15, 1, 0)}],
	["shoulder.L", "drape.L", Vector3(-0.12, 1.41, 0.04), Vector3(-0.75, 0.6, 0), Vector3(0.07, 0.03, 0.06), CLOAK_BACK],
	["back_of_head", "head", Vector3(0, 1.65, 0), Vector3(0, 0, 1), Vector3(0.06, 0.03, 0.05), ["head"]],
	["crown", "head", Vector3(0, 1.62, 0.02), Vector3(0, 1, 0), Vector3(0.05, 0.03, 0.06), ["head"]],
	["face", "head", Vector3(0, 1.585, -0.02), Vector3(0, 0, -1), Vector3(0.09, 0.012, 0.11), ["head"], {"normal": Vector3(0, 0.05, -1), "lift": -0.012, "scale": 0.7}],
	["temple.L", "head", Vector3(0, 1.63, -0.02), Vector3(-1, 0, 0), Vector3(0.035, 0.02, 0.025), ["head"]],
	["hip.L", "hips", Vector3(-0.06, 0.985, 0.0), Vector3(-1, 0, 0), Vector3(0.06, 0.03, 0.08), ["hips", "thigh.L"]],
	["belt_hang_01", "hips", Vector3(0.03, 0.99, 0), Vector3(0.6, 0, 1), Vector3(0.05, 0.03, 0.05), RUDA_HIPS, {"normal": Vector3(0.6, 0, 1), "lift": 0.012}],
	["belt_hang_02", "hips", Vector3(-0.03, 0.99, 0), Vector3(-0.6, 0, 1), Vector3(0.05, 0.03, 0.05), RUDA_HIPS, {"normal": Vector3(-0.6, 0, 1), "lift": 0.012}],
	["belt_hang_03", "hips", Vector3(0.03, 0.99, 0), Vector3(1, 0, 0), Vector3(0.05, 0.03, 0.05), RUDA_HIPS, {"normal": Vector3(1, 0, 0), "lift": 0.012}],
	["belt_hang_04", "hips", Vector3(-0.03, 0.99, 0), Vector3(-1, 0, 0), Vector3(0.05, 0.03, 0.05), RUDA_HIPS, {"normal": Vector3(-1, 0, 0), "lift": 0.012}],
	["belt_hang_05", "hips", Vector3(0.03, 0.99, 0), Vector3(0.7, 0, -1), Vector3(0.05, 0.03, 0.05), RUDA_HIPS, {"normal": Vector3(0.7, 0, -1), "lift": 0.012}],
	["belt_hang_06", "hips", Vector3(-0.03, 0.99, 0), Vector3(-0.7, 0, -1), Vector3(0.05, 0.03, 0.05), RUDA_HIPS, {"normal": Vector3(-0.7, 0, -1), "lift": 0.012}],
	["belt_hang_07", "hips", Vector3(0.02, 0.99, 0), Vector3(0.1, 0, 1), Vector3(0.05, 0.03, 0.05), RUDA_HIPS, {"normal": Vector3(0.1, 0, 1), "lift": 0.012}],
	["belt_hang_08", "hips", Vector3(-0.02, 0.99, 0), Vector3(-0.1, 0, 1), Vector3(0.05, 0.03, 0.05), RUDA_HIPS, {"normal": Vector3(-0.1, 0, 1), "lift": 0.012}],
	["toes.L", "foot.L", Vector3(-0.045, 0.15, -0.01), Vector3(0, 0.25, -1), Vector3(0.04, 0.018, 0.04), ["foot.L", "ankle.L"], {"up": Vector3(0, -1, 0)}],
]
const RUDA_BANDS := [
	["crown_band", "head", 0.152, ["head"]],
	["brow_band", "head", 0.12, ["head"]],
	["waist", "hips", 0.045, ["hips", "spine"]],
	["wrist.L", "forearm.L", 0.235, ["forearm.L", "wrist.L"]],
	["hand.L", "hand.L", 0.035, ["hand.L"]],
	["ankle.L", "shin.L", 0.33, ["shin.L"]],
]
## The spearman's points she has no place for.
const RUDA_LACKS := ["finger_", "nail_", "knuckle_", "palm", "belt_front", "belt_side", "belt_back", "belt_hang", "foot", "heel", "sole",
	"neck_side", "ear", "back_of_head_low", "horn", "forehead", "lat"]
## The machine: the hull is its trunk, the headlight its face, the front legs its arms, the middle ones its legs. A leg's
## part runs from its joint to the next one's. Things made for a man are drawn bigger on it.
const HEX_SCALE := 1.5
const HEX_CORNERS := 1.22
const HULL := ["Body"]
const HEX_PLATES := [
	["face", "Body", Vector3(0, 0.88, 0), Vector3(0, 0, -1), Vector3(0.18, 0.03, 0.2), HULL, {"normal": Vector3(0, 0.1, -1)}],
	["chest", "Body", Vector3(0, 1.04, 0), Vector3(0, 0.1, -1), Vector3(0.2, 0.03, 0.15), HULL],
	["pendant", "Body", Vector3(0.24, 0.95, 0), Vector3(0.1, 0.1, -1), Vector3(0.08, 0.03, 0.08), HULL],
	["temple.L", "Body", Vector3(-0.1, 1.12, -0.05), Vector3(-0.8, 0.3, -1), Vector3(0.08, 0.03, 0.06), HULL, {"normal": Vector3(-1, 0.4, -0.3)}],
	["trapezius.L", "Body", Vector3(-0.38, 0.9, -0.2), Vector3(0, 1, 0), Vector3(0.12, 0.03, 0.1), HULL, {"normal": Vector3(0, 1, 0)}],
	["shoulder.L", "Leg_L1_Shin", Vector3(-0.796, 1.13, -0.899), Vector3(-0.5, 0.75, -0.5), Vector3(0.16, 0.04, 0.16), ["Leg_L1_Shin"]],
	["back_of_head", "Body", Vector3(0, 1.12, 0), Vector3(0, 0, 1), Vector3(0.1, 0.03, 0.06), HULL],
	["upper_back", "Body", Vector3(0.0, 1.13, 0), Vector3(0, 0, 1), Vector3(0.08, 0.03, 0.1), HULL, {"normal": Vector3(0, 0, 1)}],
	["mid_back", "Body", Vector3(0, 1.03, 0), Vector3(0, 0, 1), Vector3(0.12, 0.03, 0.12), HULL],
	["lower_back", "Body", Vector3(0, 0.88, 0), Vector3(0, 0, 1), Vector3(0.2, 0.03, 0.12), HULL, {"normal": Vector3(0, 0, 1)}],
	["back_slant.L", "Body", Vector3(-0.12, 1.05, 0), Vector3(-0.3, 0, 1), Vector3(0.08, 0.03, 0.3), HULL,
		{"up": Vector3(-0.5, 0.86, 0), "normal": Vector3(-0.15, 0.35, 1)}],
	["shoulder_blade.L", "Body", Vector3(-0.1, 1.03, 0), Vector3(-1, 0, 0.42), Vector3(0.12, 0.03, 0.14), HULL],
	["hip.L", "Body", Vector3(-0.05, 1.03, 0), Vector3(-0.45, 0, -1), Vector3(0.1, 0.03, 0.12), HULL],
	["belt_hang_01", "Body", Vector3(0.2, 0.86, 0), Vector3(0.08, 0, 1), Vector3(0.08, 0.04, 0.08), HULL, {"normal": Vector3(0.1, 0, 1)}],
	["belt_hang_02", "Body", Vector3(-0.2, 0.86, 0), Vector3(-0.08, 0, 1), Vector3(0.08, 0.04, 0.08), HULL, {"normal": Vector3(-0.1, 0, 1)}],
	["belt_hang_03", "Body", Vector3(0, 0.86, 0), Vector3(1, 0, 0.42), Vector3(0.08, 0.04, 0.08), HULL, {"normal": Vector3(1, 0, 0.42)}],
	["belt_hang_04", "Body", Vector3(0, 0.86, 0), Vector3(-1, 0, 0.42), Vector3(0.08, 0.04, 0.08), HULL, {"normal": Vector3(-1, 0, 0.42)}],
	["belt_hang_05", "Body", Vector3(0, 0.86, 0), Vector3(1, 0, -0.42), Vector3(0.08, 0.04, 0.08), HULL, {"normal": Vector3(1, 0, -0.42)}],
	["belt_hang_06", "Body", Vector3(0, 0.86, 0), Vector3(-1, 0, -0.42), Vector3(0.08, 0.04, 0.08), HULL, {"normal": Vector3(-1, 0, -0.42)}],
	["belt_hang_07", "Body", Vector3(0.24, 0.86, 0), Vector3(0.1, 0, -1), Vector3(0.08, 0.04, 0.08), HULL, {"normal": Vector3(0.1, 0, -1)}],
	["belt_hang_08", "Body", Vector3(-0.24, 0.86, 0), Vector3(-0.1, 0, -1), Vector3(0.08, 0.04, 0.08), HULL, {"normal": Vector3(-0.1, 0, -1)}],
	["forearm_outer.L", "Leg_L1_Shin", 0.3, Vector3(-0.66, 0.3, -0.75), Vector3(0.1, 0.03, 0.2), ["Leg_L1_Shin"]],
	["thigh_outer.L", "Leg_L2_Thigh", 0.3, Vector3(-0.5, 1, 0), Vector3(0.1, 0.03, 0.2), ["Leg_L2_Thigh"]],
	["knee.L", "Leg_L2_Shin", Vector3(-1.19, 1.13, 0), Vector3(-0.7, 0.7, 0), Vector3(0.14, 0.03, 0.14), ["Leg_L2_Shin"]],
	["shin.L", "Leg_L2_Shin", 0.3, Vector3(-1, 0.3, 0), Vector3(0.1, 0.03, 0.2), ["Leg_L2_Shin"]],
	["toes.L", "Leg_L1_Foot", 0.25, Vector3(-0.66, 0.1, -0.75), Vector3(0.1, 0.03, 0.1), ["Leg_L1_Foot"], {"up": Vector3(0, -1, 0)}],
]
const HEX_BANDS := [
	["crown_band", "Body", 1.21, HULL],
	["brow_band", "Body", 1.13, HULL],
	["waist", "Body", 1.15, HULL],
	["biceps.L", "Leg_L1_Thigh", 0.3, ["Leg_L1_Thigh"]],
	["forearm.L", "Leg_L1_Shin", 0.3, ["Leg_L1_Shin"]],
	["wrist.L", "Leg_L1_Shin", 0.46, ["Leg_L1_Shin"]],
	["hand.L", "Leg_L1_Foot", 0.2, ["Leg_L1_Foot"]],
	["thigh.L", "Leg_L2_Thigh", 0.3, ["Leg_L2_Thigh"]],
	["shin_top.L", "Leg_L2_Shin", 0.24, ["Leg_L2_Shin"]],
	["shin_band.L", "Leg_L2_Shin", 0.4, ["Leg_L2_Shin"]],
	["ankle.L", "Leg_L2_Foot", 0.15, ["Leg_L2_Foot"]],
]
const HEX_ORBITS := [
	["orbit_01", "Body", Vector3(-1.0, 1.75, 0.35)],
	["orbit_02", "Body", Vector3(-1.5, 1.45, 0.5)],
	["orbit_03", "Body", Vector3(1.5, 1.3, 0.5)],
]
## The weapon, in its bone's space: the shaft along Y toward the blade, the edge at -X, the back at +X.
const WEAPON_PLATES := [
	["blade_flat_low.L", Vector3(-0.02, 0.8, 0), Vector3(0, 0, -1), Vector3(0.035, 0.008, 0.1)],
	["blade_flat_low.R", Vector3(-0.02, 0.8, 0), Vector3(0, 0, 1), Vector3(0.035, 0.008, 0.1)],
	["blade_flat.L", Vector3(-0.02, 0.95, 0), Vector3(0, 0, -1), Vector3(0.035, 0.008, 0.1)],
	["blade_flat.R", Vector3(-0.02, 0.95, 0), Vector3(0, 0, 1), Vector3(0.035, 0.008, 0.1)],
	["blade_flat_high.L", Vector3(0.0, 1.25, 0), Vector3(0, 0, -1), Vector3(0.035, 0.008, 0.1)],
	["blade_flat_high.R", Vector3(0.0, 1.25, 0), Vector3(0, 0, 1), Vector3(0.035, 0.008, 0.1)],
	["blade_edge_low", Vector3(0.0, 0.88, 0), Vector3(-1, 0, 0), Vector3(0.012, 0.012, 0.14)],
	["blade_edge", Vector3(0.0, 1.15, 0), Vector3(-1, 0, 0), Vector3(0.012, 0.012, 0.14)],
	["blade_edge_high", Vector3(0.0, 1.36, 0), Vector3(-1, 0, 0), Vector3(0.012, 0.012, 0.14)],
	["blade_back_low", Vector3(0.0, 0.85, 0), Vector3(1, 0, 0), Vector3(0.016, 0.014, 0.12)],
	["blade_back", Vector3(0.0, 1.05, 0), Vector3(1, 0, 0), Vector3(0.016, 0.014, 0.12)],
	["blade_back_high", Vector3(0.02, 1.3, 0), Vector3(1, 0, 0), Vector3(0.016, 0.014, 0.12)],
	["blade_tip", Vector3(0.06, 1.48, 0), Vector3(-0.3, 1, 0), Vector3(0.03, 0.02, 0.014)],
	["guard", Vector3(-0.02, 0.656, 0), Vector3(1, 0, 0), Vector3(0.04, 0.025, 0.02)],
	["guard_front", Vector3(-0.02, 0.656, 0), Vector3(-1, 0, 0), Vector3(0.04, 0.025, 0.02)],
	["guard_side.L", Vector3(-0.02, 0.656, 0), Vector3(0, 0, -1), Vector3(0.05, 0.02, 0.018)],
	["guard_side.R", Vector3(-0.02, 0.656, 0), Vector3(0, 0, 1), Vector3(0.05, 0.02, 0.018)],
	["socket_side.L", Vector3(0, 0.57, 0), Vector3(0, 0, -1), Vector3(0.025, 0.015, 0.05)],
	["socket_side.R", Vector3(0, 0.57, 0), Vector3(0, 0, 1), Vector3(0.025, 0.015, 0.05)],
	["pennant", Vector3(0, 0.48, 0), Vector3(1, 0, 0), Vector3(0.012, 0.06, 0.1)],
	["pennant_low", Vector3(0, 0.2, 0), Vector3(1, 0, 0), Vector3(0.012, 0.04, 0.08)],
	["shaft_side.L", Vector3(0, 0.36, 0), Vector3(0, 0, -1), Vector3(0.018, 0.012, 0.07)],
	["shaft_side.R", Vector3(0, 0.36, 0), Vector3(0, 0, 1), Vector3(0.018, 0.012, 0.07)],
	["butt", Vector3(0.0, -0.85, 0), Vector3(0, -1, 0), Vector3(0.022, 0.03, 0.022)],
	["butt_side.L", Vector3(0, -0.8, 0), Vector3(0, 0, -1), Vector3(0.025, 0.015, 0.04)],
	["butt_side.R", Vector3(0, -0.8, 0), Vector3(0, 0, 1), Vector3(0.025, 0.015, 0.04)],
]
## id, metres along the shaft from the left hand.
const WEAPON_BANDS := [
	["blade_base", 0.725],
	["blade_band", 0.85],
	["blade_band_high", 1.1],
	["socket", 0.6],
	["shaft_top", 0.5],
	["shaft_upper", 0.3],
	["shaft_mid", 0.16],
	["shaft_lower", -0.6],
	["shaft_bottom", -0.72],
	["butt_band", -0.8],
]
## Areas particles rise from: id, part, bones whose skin it is, surfaces ([]: any but the hair), and for the
## weapon the stretch of the shaft, metres from the left hand. "hair" as a bone means all its chains, "rag" the jeans'.
const ZONES := [
	["face", "body", ["head"], ["face_liquid"]],
	["head", "body", ["head"], []],
	["hair", "body", ["head", "hair"], ["hair"]],
	["neck", "body", ["neck"], []],
	["shoulders", "body", ["shoulder.L", "shoulder.R"], []],
	["chest", "body", ["chest"], []],
	["belly", "body", ["spine"], []],
	["hips", "body", ["hips"], []],
	["upper_arm.L", "body", ["upper_arm.L"], []],
	["forearm.L", "body", ["forearm.L"], []],
	["hand.L", "body", ["hand.L", "index.01.L", "index.02.L", "index.03.L", "middle.01.L", "middle.02.L", "middle.03.L",
		"ring.01.L", "ring.02.L", "ring.03.L", "pinky.01.L", "pinky.02.L", "pinky.03.L", "thumb.01.L", "thumb.02.L",
		"thumb.03.L"], []],
	["thigh.L", "body", ["thigh.L"], []],
	["shin.L", "body", ["shin.L", "rag"], []],
	["foot.L", "body", ["foot.L", "toe.L"], []],
	["blade", "weapon", ["polearm"], ["blade"]],
	["guard", "weapon", ["polearm"], ["steel", "gold", "neon"], [0.56, 0.78]],
	["shaft", "weapon", ["polearm"], ["grip", "belt", "steel", "neon"], [-0.72, 0.56]],
	["butt", "weapon", ["polearm"], ["steel", "neon"], [-1.0, -0.72]],
]
## Lines along the blade, by its UV: v is 0 on the edge and 1 on the back.
const LINES := [["blade_edge", 0.0, Vector3(-1, 0, 0)], ["blade_back", 1.0, Vector3(1, 0, 0)]]
## The blade's last part, and the metres of surface a metre of a line counts for.
const TIP_FROM := 1.38
const LINE_WIDTH := 0.1
## Armour: slot, metres it stands off the body, and its pieces: bones whose skin it covers, the bone it is measured
## along with the stretch of it, metres, and the way that skin faces (ZERO: any). A slot's placeholder is that skin
## itself, blown up, so it bends with the body. The helmet and the cloak have shapes of their own (_helmet, _cloak).
const ARMOR := [
	["mask", 0.012, [[["head"], "head", -0.04, 0.14, Vector3(0, 0, -1)]]],
	["gorget", 0.014, [[["neck", "chest"], "neck", -0.02, 0.06, Vector3.ZERO]]],
	["cuirass", 0.02, [[["chest", "spine", "shoulder.L", "shoulder.R"], "chest", -0.12, 0.19, Vector3.ZERO]]],
	["belt", 0.022, [[["hips", "spine"], "hips", 0.0, 0.07, Vector3.ZERO]]],
	["trousers", 0.012, [[["hips"], "hips", -0.3, 0.04, Vector3.ZERO], [["thigh.L"], "thigh.L", -0.2, 0.6, Vector3.ZERO],
		[["thigh.R"], "thigh.R", -0.2, 0.6, Vector3.ZERO], [["shin.L"], "shin.L", -0.2, 0.22, Vector3.ZERO],
		[["shin.R"], "shin.R", -0.2, 0.22, Vector3.ZERO]]],
	["pauldron.L", 0.03, [[["upper_arm.L", "shoulder.L"], "upper_arm.L", -0.06, 0.09, Vector3(-0.6, 0.6, 0)]]],
	["rerebrace.L", 0.016, [[["upper_arm.L"], "upper_arm.L", 0.1, 0.19, Vector3.ZERO]]],
	["elbow_pad.L", 0.022, [[["upper_arm.L", "forearm.L"], "forearm.L", -0.05, 0.05, Vector3(0, 0, 1)]]],
	["bracer.L", 0.016, [[["forearm.L"], "forearm.L", 0.055, 0.18, Vector3.ZERO]]],
	["glove.L", 0.005, [[["hand.L", "index.01.L", "index.02.L", "index.03.L", "middle.01.L", "middle.02.L", "middle.03.L",
		"ring.01.L", "ring.02.L", "ring.03.L", "pinky.01.L", "pinky.02.L", "pinky.03.L", "thumb.01.L", "thumb.02.L",
		"thumb.03.L"], "hand.L", -0.1, 0.4, Vector3.ZERO]]],
	["thigh_guard.L", 0.024, [[["thigh.L"], "thigh.L", 0.08, 0.3, Vector3(-0.7, 0, -0.7)]]],
	["knee_pad.L", 0.03, [[["thigh.L", "shin.L"], "shin.L", -0.07, 0.07, Vector3(0, 0, -1)]]],
	["greave.L", 0.02, [[["shin.L"], "shin.L", 0.09, 0.3, Vector3(0, 0, -1)]]],
	["boot.L", 0.012, [[["foot.L", "toe.L"], "foot.L", -1.0, 1.0, Vector3.ZERO], [["shin.L"], "shin.L", 0.2, 0.6, Vector3.ZERO]]],
]
## Skin faces a piece's way from this cosine on.
const FACING := 0.25
const HELMET_AT := Vector3(0.0, 1.63, 0.03)
const HELMET_SIZE := Vector3(0.18, 0.185, 0.19)
## Locks nearer to the middle of the head than this lie under others.
const HAIR_OUTSIDE := 0.13
## The cloak hangs from the shoulders to the shins: height, half width and how far behind the back's middle, metres.
const CLOAK := [[1.44, 0.15, 0.13], [1.38, 0.2, 0.19], [1.2, 0.23, 0.2], [1.0, 0.27, 0.23], [0.8, 0.31, 0.27],
	[0.6, 0.35, 0.31], [0.4, 0.38, 0.35]]
const CLOAK_BONES := ["chest", "chest", "chest", "hips", "hips", "hips", "hips"]
## Limbs and trunk, whose clothes have an inner side, facing the bone: nothing sits or rises there.
const HOLLOW := ["hips", "spine", "chest", "neck", "upper_arm", "forearm", "thigh", "shin"]
## Areas made of others.
const GROUPS := [
	["torso", "body", ["shoulders", "chest", "belly", "hips"]],
	["arm.L", "body", ["upper_arm.L", "forearm.L", "hand.L"]],
	["leg.L", "body", ["thigh.L", "shin.L", "foot.L"]],
	["upper_body", "body", ["head", "hair", "neck", "shoulders", "chest", "belly", "arm.L", "arm.R"]],
	["lower_body", "body", ["hips", "leg.L", "leg.R"]],
	["body", "body", ["upper_body", "lower_body"]],
	["weapon", "weapon", ["blade", "guard", "shaft", "butt"]],
]
## The hair counts for this part of its surface, or it would take most of a group's particles.
const HAIR_SHARE := 0.05
const SAMPLES := 160
const LINE_SAMPLES := 90
## Rows of thin bands side by side, "thigh_ring_01.L" and on: id, part, bone, the stretch of it, metres, how many, bones
## whose skin counts.
const ROWS := [
	["thigh_ring.L", "body", "thigh.L", 0.07, 0.36, 15, ["thigh.L"]],
	["shin_ring.L", "body", "shin.L", 0.05, 0.32, 15, ["shin.L"]],
	["upper_arm_ring.L", "body", "upper_arm.L", 0.06, 0.205, 10, ["upper_arm.L"]],
	["forearm_ring.L", "body", "forearm.L", 0.03, 0.195, 12, ["forearm.L"]],
	["belly_ring", "body", "spine", 0.0, 0.15, 8, ["hips", "spine", "chest"]],
	["chest_ring", "body", "chest", 0.0, 0.1, 5, ["spine", "chest"]],
	["neck_ring", "body", "neck", 0.015, 0.075, 5, ["neck", "head", "chest"]],
	["shaft_ring", "weapon", WEAPON_BONE, 0.12, 0.6, 20, [WEAPON_BONE]],
	["shaft_low_ring", "weapon", WEAPON_BONE, -0.72, -0.5, 8, [WEAPON_BONE]],
	["blade_ring", "weapon", WEAPON_BONE, 0.76, 1.42, 15, [WEAPON_BONE]],
]
## Part of the room between two bands of a row that a band fills.
const FILLED := 0.6
## Which points an item without a place of its own takes first: the ones best seen. The rest follow as written.
const FIRST := ["upper_back", "lower_back", "shoulder.L", "shoulder.R", "biceps.L", "biceps.R", "hip.R", "hip.L",
	"wrist.L", "wrist.R", "shin.L", "shin.R", "waist", "neck", "back_of_head"]

var _sk: Skeleton3D
var _tris: Array = []  # [a, b, c, the bone it follows, surface]
var _blade: Array = []  # [vertex, uv]
var _surfaces: Array = []  # {arrays, main: the bone each vertex follows, name}
var _binds: Dictionary = {}  # bone -> its bind in the hero's skin
var _failed := false
var _reach := REACH
## A model without a skeleton: its nodes, name -> where they rest.
var _nodes: Dictionary = {}
## Points that need not be found: the model may lack the place.
var _lenient := false


func _init() -> void:
	var made := {"spearman": _spearman, "ruda": _ruda, "hex": _hex}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			made = {"": made[arg.trim_prefix("--only=")]}
	for one: Callable in made.values():
		one.call()
	quit(1 if _failed else 0)


## The model's skeleton and skin, or its nodes and their meshes, instead of the last one's.
func _open(path: String) -> Node:
	var hero := (load(path) as PackedScene).instantiate()
	var skeletons := hero.find_children("*", "Skeleton3D", true, false)
	_sk = skeletons[0] if not skeletons.is_empty() else null
	for held: Variant in [_tris, _blade, _surfaces, _binds, _nodes]:
		held.clear()
	if _sk == null:
		for node: Node3D in hero.find_children("*", "Node3D", true, false):
			var rest := Transform3D()
			var at: Node = node
			while at != hero:
				rest = (at as Node3D).transform * rest
				at = at.get_parent()
			_nodes[String(node.name)] = rest
	for mi: MeshInstance3D in hero.find_children("*", "MeshInstance3D", true, false):
		if _sk:
			_collect(mi)
		else:
			_collect_node(mi)
	return hero


func _plates(points: Dictionary, table: Array) -> void:
	for row: Array in table:
		for side in _sides(row[0]):
			var m := Vector3(-1, 1, 1) if side == "R" else Vector3.ONE
			var extra: Dictionary = (row[6] as Dictionary).duplicate() if row.size() > 6 else {}
			for key: String in ["up", "normal"]:
				if extra.has(key):
					extra[key] = extra[key] * m
			var up := Vector3.UP if absf((row[3] as Vector3).normalized().y) < 0.8 else Vector3.FORWARD
			var bone := _on(row[1], side)
			var inside: Vector3 = row[2] * m if row[2] is Vector3 else _limb(bone) * Vector3(0, row[2], 0)
			_plate(points, _on(row[0], side), "body", bone, inside, row[3] * m, extra.get("up", up), row[4],
				row[5].map(_on.bind(side)), extra)


func _bands(points: Dictionary, table: Array) -> void:
	for row: Array in table:
		for side in _sides(row[0]):
			_ring(points, _on(row[0], side), "body", _on(row[1], side), row[2], row[3].map(_on.bind(side)))


func _free_places(points: Dictionary, table: Array) -> void:
	for row: Array in table:
		_add(points, row[0], "body", "free", row[1], _rest(row[1]).affine_inverse() * Transform3D(Basis(Vector3.UP, PI), row[2]),
			Vector3.ONE * 0.2)


func _write(path: String, list: Array, areas: Array) -> void:
	path = path.get_basename() + ".mounts.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{\"version\": 1, \"points\": [\n\t%s\n], \"areas\": [%s]}\n" % [",\n\t".join(list),
		"\n\t%s\n" % ",\n\t".join(areas) if not areas.is_empty() else ""])
	file.close()
	print("[mounts] %d points, %d areas -> %s" % [list.size(), areas.size(), path])


func _ruda() -> void:
	# The spearman's bones, to carry his places over: bone -> [rest, length].
	var hero := _open(MODEL)
	var his := {}
	for bone in _sk.get_bone_count():
		his[_sk.get_bone_name(bone)] = [_sk.get_bone_global_rest(bone), _length(_sk.get_bone_name(bone))]
	hero.free()
	hero = _open(RUDA)
	var points := {}
	_plates(points, RUDA_PLATES)
	_bands(points, RUDA_BANDS)
	_lenient = true
	var carried: Array = []
	for row: Array in PLATES:
		if _hers(row, points):
			var to: Array = row.duplicate()
			var bone: Array = his[row[1]]
			if row[2] is Vector3 and row[1].get_basename() in LIMBS:
				to[2] = (bone[0] as Transform3D).affine_inverse() * (row[2] as Vector3)
				to[2] = to[2].y
			if to[2] is Vector3:
				to[2] = _rest(row[1]).origin + ((row[2] as Vector3) - bone[0].origin) * Vector3(0.75, 1.0, 0.75)
			else:
				to[2] *= _length(row[1]) / bone[1]
			to[5] = row[5] + JOINTS.filter(func(joint: String) -> bool: return row[1].get_extension() == "L")
			carried.append(to)
	_plates(points, carried)
	carried = []
	for row: Array in BANDS:
		if _hers(row, points):
			var to: Array = row.duplicate()
			to[2] *= _length(row[1]) / float(his[row[1]][1])
			carried.append(to)
	_bands(points, carried)
	_lenient = false
	_free_places(points, ORBITS)
	for p: Dictionary in points.values():
		if p.kind == "surface" and not p.has("scale"):
			p.scale = RUDA_SCALE
	hero.free()
	_write(RUDA, points.values().map(func(p: Dictionary) -> String: return JSON.stringify(p, "", false)), [])


## Her joints are parts of their own.
const JOINTS := ["elbow.L", "wrist.L", "knee.L", "ankle.L"]
const LIMBS := ["upper_arm", "forearm", "hand", "thigh", "shin"]


func _hers(row: Array, points: Dictionary) -> bool:
	var id: String = row[0]
	return not points.has(id) and _sk.find_bone(row[1]) >= 0 \
		and not RUDA_LACKS.any(func(lack: String) -> bool: return id.begins_with(lack))


## To the next bone along the limb, metres; 1 for the others: what is on them keeps its distance.
func _length(bone: String) -> float:
	var next: String = {"upper_arm": "forearm", "forearm": "hand", "thigh": "shin", "shin": "foot"}.get(bone.get_basename(), "")
	return _rest(bone).origin.distance_to(_rest(next + "." + bone.get_extension()).origin) if next != "" else 1.0


func _hex() -> void:
	var hero := _open(HEX)
	_reach = HEX_REACH
	var points := {}
	_plates(points, HEX_PLATES)
	_bands(points, HEX_BANDS)
	_free_places(points, HEX_ORBITS)
	for p: Dictionary in points.values():
		if p.kind != "ring":
			p.scale = HEX_SCALE
		elif p.bone != "Body":  # the legs are square: a band goes round their corners
			p.size = _short([p.size[0] * HEX_CORNERS, p.size[1], p.size[2] * HEX_CORNERS])
	hero.free()
	_write(HEX, points.values().map(func(p: Dictionary) -> String: return JSON.stringify(p, "", false)), [])


func _spearman() -> void:
	var hero := _open(MODEL)
	var points := {}
	_plates(points, PLATES)
	_bands(points, BANDS)
	for row: Array in HOOPS:
		_add(points, row[0], "body", "ring", row[1], _rest(row[1]).affine_inverse() * Transform3D(Basis(Vector3.UP, PI), row[2]),
			Vector3(row[3].x, 0.0, row[3].y))
	_free_places(points, ORBITS)
	var pole := _rest(WEAPON_BONE)
	for row: Array in WEAPON_PLATES:
		var dir: Vector3 = row[2]
		var up := Vector3.UP if absf(dir.normalized().y) < 0.8 else Vector3.RIGHT
		_plate(points, row[0], "weapon", WEAPON_BONE, pole * row[1], pole.basis * dir, pole.basis * up, row[3], [WEAPON_BONE], {})
	for row: Array in WEAPON_BANDS:
		_ring(points, row[0], "weapon", WEAPON_BONE, row[1], [WEAPON_BONE])
	var list: Array = []
	for row: Array in ROWS:
		var step: float = (row[4] - row[3]) / (row[5] - 1)
		for i: int in row[5]:
			for side in _sides(row[0]):
				var id := "%s_%02d%s" % [(row[0] as String).trim_suffix(".L"), i + 1, "." + side if side != "" else ""]
				_ring(points, id, row[1], _on(row[2], side), row[3] + step * i, row[6].map(_on.bind(side)), step * FILLED)
	var armor := _armor(points)
	for id: String in FIRST + points.keys():
		if points.has(id):
			list.append(JSON.stringify(points[id], "", false))
			points.erase(id)
	var areas := _areas()
	hero.free()
	if _failed:
		return
	_write(MODEL, list, areas)
	var saved := ResourceSaver.save(armor, MODEL.get_basename() + ".armor.res", ResourceSaver.FLAG_COMPRESS)
	if saved != OK:
		printerr("[mounts] armour not saved: %s" % error_string(saved))
		_failed = true


func _areas() -> Array:
	seed(1)
	var out: Array = []
	var pole := _rest(WEAPON_BONE).affine_inverse()
	for row: Array in ZONES:
		for side in _sides(row[0]):
			var bones: Array = row[2].map(_on.bind(side))
			var tris := _tris.filter(func(t: Array) -> bool:
				if (row[3].is_empty() and t[4] == "hair") or (not row[3].is_empty() and t[4] not in row[3]):
					return false
				if row.size() > 4:
					var y: float = (pole * ((t[0] + t[1] + t[2]) / 3.0)).y
					if y < row[4][0] or y > row[4][1]:
						return false
				var middle: Vector3 = (t[0] + t[1] + t[2]) / 3.0
				if t[4] == "hair":
					var out_of_head := middle - HELMET_AT
					if out_of_head.length() < HAIR_OUTSIDE or -(t[1] - t[0]).cross(t[2] - t[0]).normalized().dot(out_of_head.normalized()) < 0.3:
						return false
				if _inner(t[3], (t[0] + t[1] + t[2]) / 3.0, -(t[1] - t[0]).cross(t[2] - t[0])):
					return false
				return _rides(t[3]) in bones or t[3] in bones)
			out.append(_zone(_on(row[0], side), row[1], tris))
	out.append(_zone("blade_tip", "weapon", _tris.filter(func(t: Array) -> bool:
		return t[4] == "blade" and (pole * ((t[0] + t[1] + t[2]) / 3.0)).y > TIP_FROM)))
	for row: Array in LINES:
		out.append(_line(row[0], row[1], row[2], pole))
	for row: Array in GROUPS:
		for side in _sides(row[0]):
			out.append(JSON.stringify({"id": _on(row[0], side), "part": row[1], "of": row[2].map(_on.bind(side))}, "", false))
	return out


## The hair and the rags swing on bones of their own: particles take the bone those hang on.
func _rides(bone: String) -> String:
	if bone.begins_with("hair_"):
		return "head"
	return "shin.R" if bone.begins_with("rag_") else bone


## Points spread evenly over the triangles, with their normals, by bone: [x, y, z, nx, ny, nz]..., in 0.1 mm and 0.01.
func _zone(id: String, part: String, tris: Array) -> String:
	var sums := PackedFloat32Array()
	var total := 0.0
	for t: Array in tris:
		total += (t[1] - t[0]).cross(t[2] - t[0]).length() * 0.5
		sums.append(total)
	if tris.is_empty():
		_fail(id)
		return ""
	var points := {}
	for i in SAMPLES:
		var t: Array = tris[mini(sums.bsearch((i + randf()) / SAMPLES * total), tris.size() - 1)]
		var u := sqrt(randf())
		var v := randf()
		var at: Vector3 = t[0] * (1.0 - u) + t[1] * (u * (1.0 - v)) + t[2] * (u * v)
		_sample(points, _rides(t[3]), at, -(t[1] - t[0]).cross(t[2] - t[0]).normalized())  # Godot winds clockwise
	return JSON.stringify({"id": id, "part": part, "area": snappedf(total * (HAIR_SHARE if id == "hair" else 1.0), 0.0001),
		"points": points}, "", false)


## The side of the clothes that faces the bone.
func _inner(bone: String, at: Vector3, normal: Vector3) -> bool:
	if bone.get_basename() not in HOLLOW and bone not in HOLLOW:
		return false
	var to_bone := _rest(bone).affine_inverse()
	return ((to_bone * at) * Vector3(1, 0, 1)).dot(to_bone.basis * normal) <= 0.0


## The placeholder of every armour slot, by name; adds the slots to the points.
func _armor(points: Dictionary) -> MeshLibrary:
	var out := MeshLibrary.new()
	_slot(out, points, "helmet", _helmet())
	for row: Array in ARMOR:
		for side in _sides(row[0]):
			_slot(out, points, _on(row[0], side), _shell(row[2], row[1], side))
	_slot(out, points, "cloak", _cloak())
	return out


func _slot(out: MeshLibrary, points: Dictionary, id: String, mesh: ArrayMesh) -> void:
	if mesh == null:
		_fail(id)
		return
	var n := out.get_last_unused_item_id()
	out.create_item(n)
	out.set_item_name(n, id)
	out.set_item_mesh(n, mesh)
	points[id] = {"id": id, "part": "armor", "kind": "shell"}


func _shell(pieces: Array, off: float, side: String) -> ArrayMesh:
	var st := {"verts": PackedVector3Array(), "bones": PackedInt32Array(), "weights": PackedFloat32Array(),
		"normals": PackedVector3Array(), "index": PackedInt32Array()}
	var sums := {}  # place -> the normals of all the vertices there: the shell stays closed at seams
	var used: Array = []  # [surface, vertex, place]
	var known := {}
	for piece: Array in pieces:
		var bones: Array = piece[0].map(_on.bind(side))
		var to_bone := _rest(_on(piece[1], side)).affine_inverse()
		var way: Vector3 = piece[4] * (Vector3(-1, 1, 1) if side == "R" else Vector3.ONE)
		for s in _surfaces.size():
			var surface: Dictionary = _surfaces[s]
			if surface.name == "hair":
				continue
			var verts: PackedVector3Array = surface.arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = surface.arrays[Mesh.ARRAY_INDEX]
			for i in range(0, index.size(), 3):
				if surface.main[index[i]] not in bones:
					continue
				var a := verts[index[i]]
				var b := verts[index[i + 1]]
				var c := verts[index[i + 2]]
				var mid := (a + b + c) / 3.0
				var normal := -(b - a).cross(c - a)
				var y := (to_bone * mid).y
				if y < piece[2] or y > piece[3] or way != Vector3.ZERO and normal.normalized().dot(way.normalized()) < FACING \
						or _inner(surface.main[index[i]], mid, normal):
					continue
				for k in 3:
					var v := index[i + k]
					var key := Vector2i(s, v)
					var place := verts[v].snapped(Vector3.ONE * 0.0005)
					sums[place] = sums.get(place, Vector3.ZERO) + normal.normalized()
					if not known.has(key):
						known[key] = used.size()
						used.append([s, v, place])
					st.index.append(known[key])
	if used.is_empty():
		return null
	for u: Array in used:
		var arrays: Array = _surfaces[u[0]].arrays
		var normal: Vector3 = (sums[u[2]] as Vector3).normalized()
		st.verts.append((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)[u[1]] + normal * off)
		st.normals.append(normal)
		var per: int = arrays[Mesh.ARRAY_BONES].size() / arrays[Mesh.ARRAY_VERTEX].size()
		for k in 4:  # glTF gives four a vertex, the heaviest first
			st.bones.append(arrays[Mesh.ARRAY_BONES][u[1] * per + k])
			st.weights.append(arrays[Mesh.ARRAY_WEIGHTS][u[1] * per + k])
	return _mesh(st)


## A dome over the hair, open at the face.
func _helmet() -> ArrayMesh:
	return _grid(12, 24, func(row: float, column: float) -> Array:
		var around := column * TAU
		# The rim is high over the face (-Z) and low at the back.
		var down := row * lerpf(0.42, 0.68, 0.5 + 0.5 * cos(around)) * PI
		var n := Vector3(sin(down) * sin(around), cos(down), sin(down) * cos(around))
		return [HELMET_AT + n * HELMET_SIZE, "head"])


## A sheet round the back: its sides come forward.
func _cloak() -> ArrayMesh:
	return _grid(CLOAK.size() - 1, 12, func(row: float, column: float) -> Array:
		var i := roundi(row * (CLOAK.size() - 1))
		var side := column * 2.0 - 1.0
		var at: Array = CLOAK[i]
		return [Vector3(-side * at[1], at[0], at[2] - 0.1 * side * side), CLOAK_BONES[i]])


## A sheet seen from both sides: at(row, column), both 0 to 1, gives [place, bone].
func _grid(rows: int, columns: int, at: Callable) -> ArrayMesh:
	var st := {"verts": PackedVector3Array(), "bones": PackedInt32Array(), "weights": PackedFloat32Array(),
		"normals": PackedVector3Array(), "index": PackedInt32Array()}
	for face in [1, -1]:
		var first: int = st.verts.size()
		for r in rows + 1:
			for c in columns + 1:
				var here: Array = at.call(float(r) / rows, float(c) / columns)
				var e := 0.01
				var across: Vector3 = at.call(float(r) / rows, float(c) / columns + e)[0] - at.call(float(r) / rows, float(c) / columns - e)[0]
				var r0 := maxi(r - 1, 0)
				var r1 := mini(r + 1, rows)
				var down: Vector3 = at.call(float(r1) / rows, float(c) / columns)[0] - at.call(float(r0) / rows, float(c) / columns)[0]
				var normal: Vector3 = down.cross(across).normalized() * face
				st.verts.append(here[0])
				st.normals.append(normal if normal != Vector3.ZERO else Vector3.UP * face)
				st.bones.append_array([_binds[here[1]], 0, 0, 0])
				st.weights.append_array([1.0, 0.0, 0.0, 0.0])
		for r in rows:
			for c in columns:
				var a := first + r * (columns + 1) + c
				var b := a + 1
				var d := a + columns + 1
				var quad := [a, d, b, b, d, d + 1]
				var n: Vector3 = (st.verts[d] - st.verts[b]).cross(st.verts[d + 1] - st.verts[b])
				if n.dot(st.normals[d]) < 0.0:  # Godot's front is clockwise: the cross product looks away from it
					st.index.append_array(quad)
				else:
					quad.reverse()
					st.index.append_array(quad)
	return _mesh(st)


func _mesh(st: Dictionary) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = st.verts
	arrays[Mesh.ARRAY_NORMAL] = st.normals
	arrays[Mesh.ARRAY_BONES] = st.bones
	arrays[Mesh.ARRAY_WEIGHTS] = st.weights
	arrays[Mesh.ARRAY_INDEX] = st.index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _line(id: String, v: float, out: Vector3, pole: Transform3D) -> String:
	var line: Array = _blade.filter(func(b: Array) -> bool: return absf(b[1].y - v) < 0.01).map(
		func(b: Array) -> Vector3: return (pole * b[0]) * Vector3(1, 1, 0))
	line.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y < b.y)
	if line.size() < 2:
		_fail(id)
		return ""
	var points := {}
	var length: float = line[-1].y - line[0].y
	for i in LINE_SAMPLES:
		var y: float = line[0].y + length * (i + randf()) / LINE_SAMPLES
		var k := 1
		while k < line.size() - 1 and line[k].y < y:
			k += 1
		var a: Vector3 = line[k - 1]
		var b: Vector3 = line[k]
		var at := a.lerp(b, inverse_lerp(a.y, b.y, y) if b.y > a.y else 0.0)
		_sample(points, WEAPON_BONE, pole.affine_inverse() * at, pole.basis.inverse() * out)
	return JSON.stringify({"id": id, "part": "weapon", "area": snappedf(length * LINE_WIDTH, 0.0001), "points": points}, "", false)


func _sample(points: Dictionary, bone: String, at: Vector3, normal: Vector3) -> void:
	var to_bone := _rest(bone).affine_inverse()
	var p := to_bone * at * 10000.0
	var n := to_bone.basis * normal * 100.0
	points.get_or_add(bone, []).append_array([roundi(p.x), roundi(p.y), roundi(p.z), roundi(n.x), roundi(n.y), roundi(n.z)])


func _sides(id: String) -> Array:
	return ["L", "R"] if id.ends_with(".L") else [""]


func _on(name: String, side: String) -> String:
	if side != "R":
		return name
	return name.trim_suffix(".L") + ".R" if name.ends_with(".L") else name.replace("Leg_L", "Leg_R")


func _rest(bone: String) -> Transform3D:
	return _sk.get_bone_global_rest(_sk.find_bone(bone)) if _sk else _nodes[bone]


## The bone with its Y along the limb: a skeleton's have it, a machine's leg part gets one from joint to joint (its foot
## goes on as the shin does).
func _limb(bone: String) -> Transform3D:
	var rest := _rest(bone)
	if _sk or not bone.begins_with("Leg_"):
		return rest
	var id := bone.get_slice("_", 1)
	var from: Vector3 = _nodes["Leg_%s_Thigh" % id if bone.ends_with("Thigh") else "Leg_%s_Shin" % id].origin
	var to: Vector3 = _nodes["Leg_%s_Shin" % id if bone.ends_with("Thigh") else "Leg_%s_Foot" % id].origin
	var y := (to - from).normalized()
	var x := y.cross(rest.basis.z).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), rest.origin)


## A part that is a rigid mesh.
func _collect_node(mi: MeshInstance3D) -> void:
	var rest: Transform3D = _nodes[String(mi.name)]
	for s in mi.mesh.get_surface_count():
		var arrays := mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, index.size(), 3):
			_tris.append([rest * verts[index[i]], rest * verts[index[i + 1]], rest * verts[index[i + 2]], String(mi.name), ""])


## The mesh is modelled in the skeleton's rest pose, so its vertices are where the rest pose has them.
func _collect(mi: MeshInstance3D) -> void:
	for i in mi.skin.get_bind_count():
		var name := String(mi.skin.get_bind_name(i))
		_binds[name if name != "" else _sk.get_bone_name(mi.skin.get_bind_bone(i))] = i
	for s in mi.mesh.get_surface_count():
		var surface := mi.mesh.surface_get_material(s).resource_name
		if surface in SKIP_SURFACES:
			continue
		var arrays := mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / verts.size()
		var main: Array[String] = []
		for v in verts.size():
			var best := 0
			for k in per:
				if weights[v * per + k] > weights[v * per + best]:
					best = k
			var bind := bones[v * per + best]
			var bone := String(mi.skin.get_bind_name(bind))
			main.append(bone if bone != "" else _sk.get_bone_name(mi.skin.get_bind_bone(bind)))
		_surfaces.append({"arrays": arrays, "main": main, "name": surface})
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, index.size(), 3):
			var a := index[i]
			var b := index[i + 1]
			var c := index[i + 2]
			_tris.append([verts[a], verts[b], verts[c], main[a], surface])
		if surface == "blade":
			for v in verts.size():
				_blade.append([verts[v], (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[v]])


func _of(bones: Array) -> Array:
	return _tris.filter(func(t: Array) -> bool:
		return t[3] in bones or "hair" in bones and (t[3] as String).begins_with("hair"))


## The outermost surface met on the way out: [position, normal], or [].
func _hit(tris: Array, inside: Vector3, out: Vector3) -> Array:
	var from := inside + out * _reach
	var best := _reach
	var found: Array = []
	for t: Array in tris:
		var at: Variant = Geometry3D.ray_intersects_triangle(from * ZOOM, -out, t[0] * ZOOM, t[1] * ZOOM, t[2] * ZOOM)
		if at == null:
			continue
		at /= ZOOM
		if from.distance_to(at) < best:
			best = from.distance_to(at)
			var n := ((t[1] - t[0]) as Vector3).cross(t[2] - t[0]).normalized()
			found = [at, n if n.dot(out) > 0.0 else -n]
	return found


func _plate(points: Dictionary, id: String, part: String, bone: String, inside: Vector3, out: Vector3, up: Vector3,
		size: Vector3, bones: Array, extra: Dictionary) -> void:
	out = out.normalized()
	var tris := _of(bones)
	var hit: Array = []
	for aside: Vector3 in [Vector3.ZERO, Vector3(0.003, 0.004, 0.002), Vector3(-0.004, -0.003, 0.003)]:  # past a seam
		if hit.is_empty():
			hit = _hit(tris, inside + aside, out)
	if hit.is_empty():
		_fail(id)
		return
	var side := up.cross(out).normalized()
	var over := out.cross(side)
	var normal := out  # leans to the way out: single triangles are noisy
	for d: Vector3 in [Vector3.ZERO, side, -side, over, -over]:
		var near := _hit(tris, inside + d * SPREAD, out)
		if not near.is_empty():
			normal += near[1]
	normal = (extra.get("normal", normal) as Vector3).normalized()
	var x := normal.cross(up).normalized()
	var frame := Transform3D(Basis(x, normal, x.cross(normal)), hit[0] + normal * (size.y * (0.5 - SUNK) + float(extra.get("lift", 0.0))))
	_add(points, id, part, "surface", bone, _rest(bone).affine_inverse() * frame, size)
	if extra.has("scale"):
		points[id].scale = extra.scale


## A band fits the slice of the limb: its middle and its half sizes across. Its Z looks away from the body, on the trunk
## and the head ahead, as near as the bone's own axes come to that, for the half sizes are along them.
func _ring(points: Dictionary, id: String, part: String, bone: String, along: float, bones: Array,
		height := 0.0) -> void:
	var limb := _limb(bone)
	var to_bone := limb.affine_inverse()
	var box := Rect2()
	var any := false
	for t: Array in _of(bones):
		for k in 3:
			var a: Vector3 = to_bone * t[k]
			var b: Vector3 = to_bone * t[(k + 1) % 3]
			if (a.y - along) * (b.y - along) > 0.0 or a.y == b.y:
				continue
			var p := a.lerp(b, (along - a.y) / (b.y - a.y))
			var flat := Vector2(p.x, p.z)
			box = box.expand(flat) if any else Rect2(flat, Vector2.ZERO)
			any = true
	if not any:
		_fail(id)
		return
	var mid := box.get_center()
	var out := Vector3.FORWARD
	if part == "body" and id.right(2) in [".L", ".R"]:
		out = Vector3.LEFT if id.ends_with(".L") else Vector3.RIGHT
	out = to_bone.basis * out
	var turned := absf(out.x) > absf(out.z)
	var z := Vector3(signf(out.x), 0, 0) if turned else Vector3(0, 0, signf(out.z))
	var size := Vector3(box.size.x, 0.0, box.size.y) * 0.5
	if turned:
		size = Vector3(size.z, 0.0, size.x)
	size.y = height
	_add(points, id, part, "ring", bone, _rest(bone).affine_inverse() * limb
		* Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), Vector3(mid.x, along, mid.y)), size)


func _add(points: Dictionary, id: String, part: String, kind: String, bone: String, t: Transform3D, size: Vector3) -> void:
	var q := t.basis.get_rotation_quaternion()
	points[id] = {"id": id, "part": part, "kind": kind, "bone": bone,
		"position": _short([t.origin.x, t.origin.y, t.origin.z]), "rotation": _short([q.x, q.y, q.z, q.w]),
		"size": _short([size.x, size.y, size.z])}


func _short(a: Array) -> Array:
	return a.map(func(x: float) -> float: return snappedf(x, 0.0001))


func _fail(id: String) -> void:
	if _lenient:
		print("[mounts] left out: %s" % id)
		return
	printerr("[mounts] no surface for %s" % id)
	_failed = true
