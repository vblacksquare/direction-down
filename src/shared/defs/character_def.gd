class_name CharacterDef
extends RefCounted
## A playable character. Everything it can do comes from items (spec section 8): its weapons and
## starting abilities are ordinary items it starts the run with, so a mod adds a character the same way
## it adds items.

var id := ""
var name_key := ""
var desc_key := ""
## item id -> copies the character starts every run with.
var items: Dictionary = {}
## Stat id -> what its body has instead of the stat's default, before any items.
var stats: Dictionary = {}
## An ordinary body: 100 health 4.0, 5 m/s 7.1, 1 health a second 1.
const BODY_POWER := 12.1
## What its body is worth before any items, in units of the balance ruler (docs/balance-units.md): health, pace and
## healing by itself. What its abilities are worth is theirs (ItemDef.power). Only shown.
var power := BODY_POWER
## How big its body is next to an ordinary one: drawn, collided with, hit and climbing at this size. Its strength stays:
## attacks reach as far as anyone's. The "size_pct" stat, World.set_body and the dial multiply on top (Player.growth).
var size := 1.0
## How far behind the shoulder its camera hangs, metres, while it is not grown; 0: as its size has it (Player.camera_back).
var camera := 0.0
## How much higher its camera hangs than its size has it, metres, while it is not grown. Where it aims from goes up
## with the camera (Player.eye): the shots stay on the crosshair.
var camera_height := 0.0
## Its colour in the character selection: the card, the pedestal and the light behind it.
var color := Color(0.2, 0.95, 1.0)
## .glb of its own, relative to the mod's folder; "" is the game's hero. Any figure will do, a skinned one with
## clips named like AnimStates' moves; one on the hero's skeleton with his clips also gets his combo, throws and
## casts (Models.HERO_BONES). In metres, standing on its origin, facing -Z.
var model := ""
## Animations of its own, state -> AnimationDef id; they stand before those registered for every character.
var animations: Dictionary = {}
## Effects of its own, the game's effect id -> the one drawn for this character: {"dash_trail": "my_trail"}. For
## what a player of it does: "tracer", "impact", "shockwave", "ghost_lightning", "dash_trail".
var vfx: Dictionary = {}
## Innate items (ItemDef.innate) it does not get: ["skill_slide"].
var without: Array = []
## Inborn items it is no use to raise for it, like the jump of one that flies: a new level never offers them
## (ItemDef.levels).
var no_growth: Array = []
## Moves a model without clips by its parts (WalkerRig): legs that find the ground by themselves and a turret on top.
## {"turrets": {ability id: .glb of the turret it fires, relative to the mod's folder}, "first": the ability whose turret is
## up when nothing is fired, "step_sound": id of a sound}. Empty: the model plays its clips.
var rig: Dictionary = {}
## False: a form that is not picked, only turned into (World.set_character). The character selection, the lobby and
## the command line do not offer it; a new run gives a player in it back the character they picked.
var selectable := true
## How it stands in the lobby once ready: {"clip": a clip of its model, "at": the second it is held at; without it the
## clip plays on, over and over. "then": with "at", the clip that takes over at that second and plays on instead of the
## held frame}. Empty: the crouch, if the model has one. A walker braces low instead.
var stance: Dictionary = {}
## Chains of bones of its model that hang and swing by themselves, a cloak or a braid: [{"chains": the first bone of each,
## "stiffness", "drag", "gravity", "radius": half the thickness in metres, "tip": length of the last bone, "centre": a bone
## whose own motion does not count, "off": {a bone they stay outside of: its radius}, "behind": {a bone they stay behind of:
## how far, metres}, "floor": metres over the ground under it at which they lie down on it, 0: they do not, "wind": how hard
## the air stirs them}] (Models.SWINGS has the defaults).
var swings: Array = []
## How a body that floats leans into the way it goes, in degrees: {"forward": 35.0, "back": 15.0, "side": 20.0, "bank": 14.0}
## and more (FlightLean.DEFAULTS). Empty: it does not lean. Not on the hero's skeleton.
var lean: Dictionary = {}
## How a body that floats answers what moves it, with poses its model brings as clips: {"speed": 6.0, "climb": 5.0} and
## more (SwayLayer.DEFAULTS). Empty: it does not. Not on the hero's skeleton.
var sway: Dictionary = {}
## Its textured surfaces in the game's cel shading instead of the material they came with, by the material's name:
## {"steel": {"shine": 1.0, "glow": 4.0, "pulse": 1.0}, "cloak": {"embers": 1.0}}. The keys are SURFACE_KEYS, uniforms of
## toon_textured.gdshader.
var surfaces: Dictionary = {}
## An effect (VfxDef) that stays with its figure in a match: played once as that is built, with the player as args.player.
var aura := ""
## True: the player of it does not hear the game's own steps, one every so many metres, because its figure says itself when
## a foot comes down (its aura, say). A walker's (rig) always does.
var own_steps := false
var mod_id := ""

const SURFACE_KEYS := ["albedo", "tone", "brightness", "occlusion", "relief", "shine", "glow", "pulse", "glow_from", "glow_low",
	"glow_mid", "glow_high", "embers", "embers_top", "hand", "half_band", "rim_strength", "rim_light"]


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = FormerIds.hero(str(d.get("id", "")))
	var key := "CHARACTER_" + id.to_upper()
	name_key = str(d.get("name_key", key + "_NAME"))
	desc_key = str(d.get("desc_key", key + "_DESC"))
	items = FormerIds.keys(d.get("items", {}))
	stats = d.get("stats", {})
	power = float(d.get("power", power))
	size = clampf(float(d.get("size", size)), 0.25, 4.0)
	camera = clampf(float(d.get("camera", camera)), 0.0, 30.0)
	camera_height = clampf(float(d.get("camera_height", camera_height)), 0.0, 5.0)
	color = d.get("color", color)
	model = str(d.get("model", model))
	animations = d.get("animations", animations)
	vfx = d.get("vfx", vfx)
	without = d.get("without", without)
	no_growth = d.get("no_growth", no_growth)
	rig = (d.get("rig", rig) as Dictionary).duplicate(true)
	selectable = bool(d.get("selectable", true))
	stance = d.get("stance", stance)
	swings = d.get("swings", swings)
	lean = d.get("lean", lean)
	sway = d.get("sway", sway)
	surfaces = FormerIds.keys(d.get("surfaces", surfaces))
	aura = str(d.get("aura", aura))
	own_steps = bool(d.get("own_steps", own_steps))
	mod_id = p_mod_id
