class_name PlayerAnimator
extends RefCounted
## Plays the hero's animations (built by tools/blender/hero_anim.py) from how the player moves: idle,
## walk, run, crouch and its walk, jump, fall, flight (takeoff, fly_up, fly_down, hover, fly), an ability's dash or slide,
## a jump in the air, worn out (weak) and stunned, death and getting up from it, and the light and heavy attacks
## on top when asked. A hit taken jolts the torso over all of it (FlinchLayer). It asks for states: a clip the model
## lacks is played by its nearest stand-in, idle at worst (AnimStates). A cast from the right hand is
## laid over the movement's upper body (CastLayer). Works the same for the local player and for others: it
## goes by where the model is drawn, not by input. A mod's clip can take an action's place (AnimationDef, see _own).

## A light blow's blade crosses the front (see attack()).
signal struck
## A cast lets its bolt go: from the middle of the right palm, in global space. The bolt itself is made by
## whoever asked for the cast.
signal cast_released(hand: Vector3)
## The polearm leaves the left hand (throw_weapon()). The one that flies is made by whoever asked for the throw.
signal thrown

## Ground speed (m/s) the walk and run cycles were made for (hero_anim.WALK_SPEED, RUN_SPEED): the cycles
## play faster or slower to match the real speed, so the feet don't slide.
const WALK_SPEED := 1.0
const RUN_SPEED := 5.0
## The same for the crouched walk (hero_anim.CROUCH_WALK_SPEED).
const CROUCH_WALK_SPEED := 2.5
## Seconds the light on the body takes to flare up for a spell, to die down after it, and to come back with the life
## (CharacterDef.surfaces). In death it goes out for as long as the death clip plays, and no quicker than it comes back.
const FLARE_UP := 0.1
const FLARE_DOWN := 0.45
const GLOW_OUT := 1.6
## As much of it is left at the least while a dead body still falls: the rest goes out on the ground.
const FALL_GLOW := 0.7
## Below this the hero stands; above RUN_FROM it runs.
const MOVE_FROM := 0.3
const RUN_FROM := 2.0
## How hard a floating body is jolted as a held cast ends (SwayLayer.strike).
const RELEASE_JOLT := 0.6
## Rising faster than this in the air plays the jump, otherwise the fall.
const RISE_FROM := 0.5
## How far below a body in the air the floor of what hangs on it is put, metres: out of its way.
const NO_FLOOR := -20.0
## Seconds from the clip that leads into a held stance to the one that plays on in it.
const POSE_BLEND := 0.4
## A body this far from where it was a frame ago (metres), and faster than this (m/s), was teleported.
const JUMPED := 3.0
const FASTEST := 60.0
const BLEND := 0.15
## A change of movement must hold this long (seconds) before the clip changes, so a stop does not flicker
## through the walk.
const DWELL := 0.06
## A fall this long (seconds) ends in the landing clip, if the hero stands still after it.
const LAND_FROM := 0.25
## How the polearm is held in each clip: both hands on it (the guard), carried by the left hand at the side
## with the blade behind (run, dash; crouched: "low", the hand out from the raised knee), or dragged by both
## hands with the blade in the ground behind (slide; the way in, slide_in, starts from the guard). PoseFade
## carries the polearm and the hands across a change of holds, so these changes take longer than the others.
const CARRY := ["run", "dash", "weak_walk", "weak_run", "takeoff", "fly_up", "fly_down", "hover", "fly"]
const DRAG := ["slide"]
const LOW := ["crouch", "crouch_walk"]
## Seconds a change of clip takes, by hold: "from>to" -> [the arms and the polearm, how far the polearm
## swings out to the left on the way (metres), the rest of the body]. Anything not listed takes BLEND.
const FADES := {
	"guard>guard": [0.18, 0.0, 0.18], "guard>carry": [0.36, 0.12, 0.2], "carry>guard": [0.36, 0.12, 0.2],
	"carry>carry": [0.2, 0.0, 0.15],
	# Going down into the crouch the left knee comes up where the polearm's butt passes on its way to the front:
	# the polearm goes over first, wide, and the legs bend after it.
	"guard>low": [0.3, 0.2, 0.42], "low>guard": [0.36, 0.12, 0.2], "low>low": [0.2, 0.0, 0.15],
	"carry>low": [0.24, 0.0, 0.15], "low>carry": [0.24, 0.0, 0.15],
	"drag>guard": [0.32, 0.15, 0.22], "drag>carry": [0.3, 0.0, 0.2], "drag>low": [0.3, 0.0, 0.2],
}
## Into these clips the body changes quickly: the clip itself is the blow, the leap.
const SNAP := {"dash": 0.07, "attack_heavy": 0.08, "jump": 0.15, "slide_in": 0.08, "air_jump": 0.06, "takeoff": 0.1,
	"stunned": 0.12, "death": 0.1}
## Seconds a body falling dead (death_fall) takes from its last pose alive, and from there into the blow of the ground.
const FALL_BLEND := 0.25
const FALL_ENDS := 0.12
## The ghost leg blazes in these clips, in the clip's own time: the push begins, then the leg lets go.
const SURGES := {"dash": Vector2(0.09, 0.3), "air_jump": Vector2(0.03, 0.18), "takeoff": Vector2(0.06, 0.24)}
## The last breath of the death clips, in the clip's own time: what is ghostly in him leaves as a gas from the first
## moment to the second. It blazes up before and is gone soon after.
const LAST_BREATH := {"death": Vector2(2.15, 3.1)}
const BLAZE_TIME := 0.45
const GO_OUT_TIME := 0.5
## The game's own death: his ghost arm turns on him, blazing up at once however little mana he has (from the first moment
## to the second), chokes him in the air, and the body comes apart there. Only the polearm is left, standing where it fell, and the ghost hand on it.
const ARM_WAKES := {"death": Vector2(0.08, 0.34)}
const DISSOLVES := {"death": Vector2(2.15, 3.5)}
## The hand itself outlives him. Once he has been taken apart so far it leaves his throat, takes so many seconds to the
## polearm, so far along it from its origin toward the blade (metres), and holds it until he is brought back.
const HAND_LEAVES := 0.62
const HAND_FLIES := 0.6
const HAND_HOLDS := -0.3
## So many times the size it had on him, to be seen from afar.
const HAND_GROWS := 2.0
## Coming into being, seconds: the cloud gathers alone until the first, the hero is whole at the second. "appear" opens
## up then (hero_anim.appear). Getting up from the dead he forms the same way, only quicker.
const FORMS := {"appear": Vector2(0.3, 1.25), "revive": Vector2(0.18, 0.75)}
## Whoever moves off before that is whole in this time.
const FORM_AT_ONCE := 0.2
## The dash's own time: the left foot is down again (hero_anim.DASH_LANDS), and how long he takes to sink into it. A hero
## who does not run on stands up from there; one who does goes on with the run from the middle of its cycle, where the
## clip ends.
const DASH_LANDS := 0.3
const DASH_SINKS := 0.07
## How fast the clips run during a hit stop: all but standing.
const STOPPED_PACE := 0.04
## The blade's point in the polearm bone's own space (hero_anim.BLADE_TIP).
const BLADE_TIP := Vector3(0.087, 1.537, 0.002)
## The light attack's three blows, one after the other: to the right, back to the left, then the ghost
## hand's chop (it takes the polearm out of the hero's hands and brings it back). If no next one comes
## after the first two, the polearm is thrown back to the carry: toss_a after swing_a, toss_b after swing_b.
const SWINGS := ["swing_a", "swing_b", "swing_c"]
const TOSSES := ["toss_a", "toss_b"]
const LOOPING := ["idle", "walk", "run", "fall", "slide", "slide_left", "slide_right", "crouch", "crouch_walk", "fly_up",
	"fly_down", "hover", "fly", "weak_idle", "weak_walk", "weak_run", "stunned", "death_fall"]
## What a clip was made to cover on the ground, m/s, so its pace can follow the real speed.
const PACE := {"walk": WALK_SPEED, "run": RUN_SPEED, "crouch_walk": CROUCH_WALK_SPEED,
	"weak_walk": WALK_SPEED, "weak_run": RUN_SPEED}
## What a nearly dead hero does differently (weak), as "weak_<state>".
const WEAK := ["idle", "walk", "run"]
## Getting up gives way to a move, but not in its first moments: the teleport to the reviver looks like one.
const GET_UP_HOLDS := 0.25
## The library of the model's animation player the mods' clips are put into.
const MOD_LIBRARY := "mod"
## The shoulders of whoever has none that are known, metres.
const STANDING_SHOULDERS := 1.45
## A jump in the air plays at least this long: the smoothed speed still says he is falling when it begins.
const AIR_JUMP_HOLDS := 0.2

var player: AnimationPlayer
## Nearly dead: he stands, walks and runs worn out. Set by whoever knows his health.
var weak := false
## Where he looks, radians up from level. Set by whoever knows.
var look := 0.0
var _cast: CastLayer
var _swing: SwingLayer
var _flinch: FlinchLayer
var _throw: ThrowLayer  # the throw, the empty hands, the next one drawn
var _over: ClipLayer  # a clip from the waist up, over the movement (AnimationDef.upper)
var _takes: Dictionary = {}  # action -> which of its clips it played last
var _pose := ""  # a clip stood in (hold_pose)
var _pose_at := -1.0
var _pose_then := ""  # the clip that takes over at _pose_at and plays on, "": that frame is held
var _painted := false  # the body has a light of its own (CharacterDef.surfaces)
var _flaring: AnimationDef  # the clip it flares up for (AnimationDef.flare)
var _flare_for := 0.0  # seconds left of it
var _stirred := Vector2.ZERO  # what flare_up() asks for: how far, seconds left of it
var _flare := 0.0
var _glow_left := 1.0
var _drift: FlightLean  # how a floating body leans (CharacterDef.lean)
var _sway: SwayLayer  # how it answers what moves it (CharacterDef.sway)
var _held_cast := false  # a held clip is playing over the movement
var _floors: Dictionary = {}  # the ground under what hangs on the model (CharacterDef.swings) -> its height
var _trails: Dictionary = {}  # what the chains that do not feel all of a fall are simulated round -> the fall they feel, m/s
var _trailed_from := Vector3.INF  # where the body was when they were last taken along
var _combo := 0  # which sweep comes next
var _last_pos := Vector3.INF
var _velocity := Vector3.ZERO
var _attack := ""
var _burst := ""  # the dash or slide being played
var _burst_state := ""  # what update() was told then: a stand-in's clip has another name
var _bursting := false
var _cut: BladeCut  # what the blade does to the ground in a slide
var _slick: GhostSlick  # the ghostly liquid under his sneakers in a slide
var _lean: SlideLean
var _fade: PoseFade
var _was_grounded := true
var _air_time := 0.0  # how long the hero has been in the air
var _landing := false  # taking a landing: the "land" clip is playing
var _dwell := 0.0  # how long the movement has asked for another clip
var _raw_speed := 0.0  # the ground speed this frame, unsmoothed
var _surge := 0.0  # how much the ghost leg blazes, 0 to 1
var _dead := false
var _falling_dead := false  # not on the ground yet (death_fall)
var _breathed := false  # the last breath has left him
var _undone := 0.0  # how far death has taken his body apart, 0 to 1
var _left_pole: Node3D  # the polearm that stays when the body is gone
var _left_hand: GhostHand  # the hand that holds it
var _hand_time := 0.0  # seconds since it left the body
var _blaze := 0.0  # how far the ghostly parts have flared up for it, 0 to 1
var _spirit := 1.0  # how much of them is left, 0 to 1
var _steam: FaceSteam
var _formed := 1.0  # how much of him is there, 0 to 1
var _forming := ""  # which of FORMS is under way
var _form_time := 0.0
var _gas: GhostGas
var _stunned := false
var _getting_up := false  # _attack is the "revive" clip: anything he does cuts it short
var _clips: Dictionary = {}  # state -> the clip that plays it (AnimStates.resolve), "" for none
var _crouching := false
var _air_jump_left := 0.0  # seconds the jump in the air plays whatever the speed says
var _strike_in := -1.0  # a model without the sweeps: seconds until its blow lands, below 0: none
var _strike_delay := 0.0  # of the last light blow, seconds
var _stopped := 0.0  # seconds a hit stop still holds him
var _running_at := -1.0  # the animation player's speed while he is held, < 0 while he is not
var _own: Dictionary = {}  # state -> the mod's clip that takes its place
var _own_state: Dictionary = {}  # that clip -> the state
var _defs: Dictionary = {}  # clip -> the AnimationDef whose speed and blending it takes
var _release_in := -1.0  # a mod's throw clip: seconds until the polearm leaves the hand, below 0: none
var _cast_in := -1.0  # the same for a mod's cast clip and its bolt


## character: whose animations it takes (CharacterDef.animations), besides those registered for everybody.
func _init(p_player: AnimationPlayer, character: String = "") -> void:
	player = p_player
	for state: String in LOOPING:
		for anim_name in AnimStates.variants(state, player.get_animation_list()):
			player.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	player.animation_finished.connect(_on_finished)
	_add_skeleton_layers()  # built from the model's own clips, before any of a mod's takes a place
	_add_mod_clips(character)
	_add_character_layers(character)
	player.play(_clip("idle"), -1.0, _speed(_clip("idle")))


## Plays a mod's animation (AnimationDef id) once, over the whole body and whatever the arms are doing, or from the waist
## up (AnimationDef.upper), `speed` times as fast as its definition says. False if there is none, or he is dead or stunned.
func play_action(id: String, speed: float = 1.0) -> bool:
	var def: AnimationDef = Content.animations.get(id)
	if def == null or _dead or _stunned:
		return false
	var clip := _install(def, "")
	if clip == "":
		return false
	if def.held > 0.0 and def.upper and _over and _hold_on(def, clip):
		return true
	if _swing and _swing.swinging():
		_strike_in = _strike_delay  # the blow it takes over from still lands
	_perform(def, clip, speed)
	return true


## Whether a clip that is held (AnimationDef.held) has nothing to begin: it is playing and goes on, or something done once
## has the body and it comes after that.
func _hold_on(def: AnimationDef, clip: String) -> bool:
	if _over.holds(player.get_animation(clip)):
		_over.keep(def.held)
		_flare_for = def.held
		return true
	return _over.playing() and not _over.holds() or _attack != ""


## Starts a definition's clip: from the waist up, over the movement (AnimationDef.upper), or over the whole body.
func _perform(def: AnimationDef, clip: String, speed: float = 1.0) -> void:
	clip = _another_take(def, clip)
	_flaring = def
	_flare_for = def.held if def.held > 0.0 else player.get_animation(clip).length / (def.speed * speed) - FLARE_DOWN
	if def.upper and _over:
		_stop_getting_up()
		_over.start(player.get_animation(clip), def.speed * speed, def.blend if def.blend >= 0.0 else BLEND, def.aim, def.held,
				def.legs)
	else:
		_take_body(clip, speed)


## The clip of an action, or one of its variants in the model, "<clip>_<n>": any but the one played last.
func _another_take(def: AnimationDef, clip: String) -> String:
	if def.file != "" or def.build.is_valid() or def.clip == "" or def.loop != null:
		return clip
	var takes := AnimStates.variants(def.clip, player.get_animation_list())
	if takes.size() < 2:
		return clip
	_takes[def.id] = AnimStates.another(takes.size(), _takes.get(def.id, -1))
	_defs[takes[_takes[def.id]]] = def
	return takes[_takes[def.id]]


## A clip that has the whole body to itself until it ends.
func _take_body(clip: String, speed: float) -> void:
	_stop_getting_up()
	if _cast:
		_cast.stop()
	if _swing:
		_swing.cancel()
	if _throw:
		_throw.cancel()
	if _over:
		_over.stop()
	_attack = clip
	player.speed_scale = speed
	_play(clip)
	player.seek(0.0, true)


## The clips that take the actions' places: the ones registered for a state (the last one wins), then the character's.
func _add_mod_clips(character: String) -> void:
	var by_state := {}
	for def: AnimationDef in Content.animations.values():
		if def.state != "":
			by_state[def.state] = def
	var own: CharacterDef = Content.characters.get(character)
	if own:
		for state: String in own.animations:
			var def: AnimationDef = Content.animations.get(str(own.animations[state]))
			if def:
				by_state[state] = def
	for state: String in by_state:
		var def: AnimationDef = by_state[state]
		if def.has_source():
			var clip := _install(def, state)
			if clip != "":
				_own[state] = clip
				_own_state[clip] = state
		else:  # only its speed and blending, for the model's own clip
			var clip := _clip(state)
			if clip != "":
				_defs[clip] = def
	_clips.clear()


## Puts the definition's clip into the model's animation player, under a name of its own, and returns that name; ""
## if there is no such clip. One without a source of its own is the model's clip of its state.
func _install(def: AnimationDef, state: String) -> String:
	if not def.has_source():
		return _clip(def.state) if def.state != "" else ""
	var clip := "%s/%s" % [MOD_LIBRARY, def.id]
	if not player.has_animation(clip):
		var source := _source(def)
		if source == null:
			push_warning("[anim] %s: animation %s has no clip \"%s\"" % [def.mod_id, def.id, def.clip])
			return ""
		var anim := source.duplicate() as Animation
		var looping: bool = def.loop if def.loop != null else (state if state != "" else def.state) in LOOPING
		anim.loop_mode = Animation.LOOP_LINEAR if looping else Animation.LOOP_NONE
		if not player.has_animation_library(MOD_LIBRARY):
			player.add_animation_library(MOD_LIBRARY, AnimationLibrary.new())
		player.get_animation_library(MOD_LIBRARY).add_animation(def.id, anim)
	_defs[clip] = def
	return clip


func _source(def: AnimationDef) -> Animation:
	if def.build.is_valid():
		return def.build.call(player.get_node_or_null(player.root_node)) as Animation
	if def.file == "":
		return player.get_animation(def.clip) if player.has_animation(def.clip) else null
	var scene := ModFiles.scene(def.file)
	var root := scene.instantiate() if scene else null
	if root == null:
		return null
	var found: Animation = null
	for other: AnimationPlayer in root.find_children("*", "AnimationPlayer", true, false):
		if other.has_animation(def.clip):
			found = other.get_animation(def.clip)
			break
	root.free()
	return found


## The state a mod's clip plays; a clip of the model is named after its own.
func _state_of(clip: String) -> String:
	return _own_state.get(clip, clip)


func _speed(clip: String) -> float:
	var def: AnimationDef = _defs.get(clip)
	return def.speed if def else 1.0


## One click, one sweep: the light attack lays a sweep over the movement (SwingLayer) and the next one
## goes back the other way, round and round whatever comes between them. step: which blow of the combo (0 to 2), or -1
## to count here; period: seconds between attacks at speed 1 (0: the sweep's own length); speed: attack speed.
## struck fires when the blade lands. The heavy one still takes the whole body and plays to its end.
func attack(heavy: bool, speed: float = 1.0, step: int = -1, period: float = 0.0) -> void:
	if _bursting or _dead or _crouching or _stunned:
		return  # the legs and both arms are busy; crouched, the hero does not attack
	_stop_getting_up()
	if _cast:
		_cast.stop()  # both arms swing the polearm
	var mod_clip: String = _own.get("attack_heavy" if heavy else "attack", "")
	if not heavy:
		_strike_delay = SwingLayer.hit_delay(step if step >= 0 else _combo, period, speed)
	if mod_clip != "":
		if not heavy:  # the blow still lands when the server deals it
			_strike_in = _strike_delay
			_combo = ((step if step >= 0 else _combo) + 1) % SWINGS.size()
		_perform(_defs[mod_clip], mod_clip, speed)
		return
	if not heavy and _swing:
		if step >= 0:
			_combo = step % SWINGS.size()
		_swing.start(_combo, period, speed)
		_combo = (_combo + 1) % SWINGS.size()
		return
	if not heavy:  # a model without the sweeps: its own clip, and the blow lands when the server deals it
		_combo = (step if step >= 0 else _combo) % SWINGS.size()
		_strike_in = SwingLayer.hit_delay(_combo, period, speed)
		_combo = (_combo + 1) % SWINGS.size()
	var own := AnimStates.pick("attack", player.get_animation_list())
	_attack = own if AnimStates.has_own("attack", player.get_animation_list()) and not heavy else "attack_heavy"
	if not player.has_animation(_attack):
		_attack = own if own != AnimStates.IDLE else ""
	if _attack == "":
		return
	player.speed_scale = 1.0
	_play(_attack)
	player.seek(0.0, true)


## The blow has met something: it bites for this many seconds.
func hold(seconds: float) -> void:
	if _swing:
		_swing.hold(seconds)


## Hit stop (CombatFeel): the body and the weapon stand still this long. A swing bites as with hold() and makes it
## up; anything else stops and goes on. Only the animation: where he goes is not its business.
func stop(seconds: float) -> void:
	if _swing and _swing.swinging():
		_swing.hold(seconds)
	else:
		_stopped = maxf(_stopped, seconds)


## Whether a hit stop holds the body now.
func stopped() -> bool:
	return _stopped > 0.0


## Throws the polearm with the left hand while the legs go on: thrown fires when it leaves the hand. After that
## set_empty() says whether the hands are empty. False if the body is busy. which: one of ThrowLayer.THROWS, -1 for
## any but the last. release: seconds until it leaves the hand.
func throw_weapon(which: int = -1, release: float = ThrowLayer.RELEASE) -> bool:
	if _throw == null or _bursting or _dead or _stunned:
		return false
	_stop_getting_up()
	if _cast:
		_cast.stop()  # the torso is the throw's
	if _swing:
		_swing.cancel()
	if _own.has("throw"):
		_release_in = release
		_take_body(_own.throw, ThrowLayer.RELEASE / maxf(release, 0.01))
		return true
	_throw.throw(which, release)
	return true


## The polearm is held back for a throw (ThrowLayer.wind_up): call it every frame while it is. throw_weapon() goes on
## from there. False if the body is busy.
func wind_up(release: float, strain: float) -> bool:
	if _throw == null or _bursting or _dead or _stunned:
		return false
	if not _throw.winding():
		_stop_getting_up()
		if _cast:
			_cast.stop()
		if _swing:
			_swing.cancel()
	_throw.wind_up(release, strain)
	return true


## What is held back is let down without a throw.
func let_down() -> void:
	if _throw:
		_throw.let_down()


## The next thing to throw is taken out of the bundle at the waist and is ready in the hand `seconds` from now. On a
## model without the hero's skeleton its own "draw" clip plays, if it has one.
func draw_weapon(seconds: float) -> void:
	if _bursting or _dead or _stunned:
		return
	if _throw and not _own.has("draw"):
		_throw.draw(seconds)
		return
	var clip := _clip("draw")
	if clip == "" or _attack != "":
		return
	_attack = clip
	_play(clip)
	player.seek(0.0, true)
	player.speed_scale = player.get_animation(clip).length / maxf(seconds, 0.05)


## How many things to throw are in the bundle at the waist (WeaponBundle); below 0: he throws none.
func set_stock(count: int) -> void:
	if _throw:
		_throw.set_stock(count)


## Where one goes that is put into the bundle after `ahead` more, in global space. The identity without the layers.
func stow_pose(ahead: int = 0) -> Transform3D:
	return _throw.get_skeleton().global_transform * _throw.stow_pose(ahead) if _throw else Transform3D.IDENTITY


## How high his shoulders are now, metres.
func shoulder_height() -> float:
	return _throw.shoulder_height() if _throw else STANDING_SHOULDERS


## Whether the polearm is out of the hands: it is not drawn, and the arms swing free.
func set_empty(on: bool) -> void:
	if _throw:
		_throw.set_empty(on)


## Where the polearm is in the left hand, or would be, in global space. The identity without the model's layers.
func weapon_pose() -> Transform3D:
	return _throw.get_skeleton().global_transform * _throw.weapon_pose() if _throw else Transform3D.IDENTITY


## Throws a bolt with the right hand while the legs go on: cast_released fires when it leaves the palm.
## False during an attack, or while the last cast has not let its bolt go yet. which: one of CastLayer.CASTS, -1 for
## any but the last.
func cast(which: int = -1) -> bool:
	_stop_getting_up()
	if _attack != "" or _bursting or _dead or _stunned or (_swing != null and _swing.swinging()):
		return false
	if _throw and _throw.winding():
		return false  # the torso is the throw's
	if _own.has("cast"):
		_perform(_defs[_own.cast], _own.cast)
		_cast_in = CastLayer.RELEASE
		return true
	if _cast == null or not _cast.start(which):
		return false
	if _swing:
		_swing.cancel()  # a toss in progress gives way to the bolt
	return true


## A hit. The hero's torso is jolted, whatever he is doing (FlinchLayer); strength: how hard, 1 for a heavy one.
## On another model its hurt clip plays over the whole body, if it has one, but not in a dash, a slide or an attack.
func hurt(strength: float = 1.0) -> void:
	if _sway and not _dead:
		_sway.strike(strength)
	if _flinch and (not _own.has("hurt") or (_defs[_own.hurt] as AnimationDef).upper):
		if not _dead:
			_flinch.start(strength)
		return
	var clip: String = _own.get("hurt", AnimStates.pick("hurt", player.get_animation_list()))
	if clip == "" or _dead or _bursting or _attack != "":
		return
	if _swing:
		_swing.cancel()
	_attack = clip  # plays to its end like a heavy attack, then the movement takes over
	player.speed_scale = 1.0
	_play(clip)
	player.seek(0.0, true)


## The hero dies: one of the death clips plays and holds its last pose (idle without one) until revive(). In the air a
## model with the clips for it (death_fall, death_land) falls first and does the rest on the ground (_fall_dead).
func die() -> void:
	if _dead:
		return
	_dead = true
	_breathed = false
	_attack = ""
	_getting_up = false
	_stunned = false
	_strike_in = -1.0
	_release_in = -1.0
	_cast_in = -1.0
	if _flinch:
		_flinch.stop()
	if _cast:
		_cast.stop()
	if _swing:
		_swing.cancel()
	if _throw:
		_throw.stop()
	if _over:
		_over.stop()
	player.speed_scale = 1.0
	var clips := player.get_animation_list()
	_falling_dead = not _was_grounded and not _own.has("death") and AnimStates.has_own("death_fall", clips) \
		and AnimStates.has_own("death_land", clips)
	if _falling_dead:
		player.play(_clip("death_fall"), FALL_BLEND)
		return
	_play(_own.get("death", AnimStates.pick("death", clips)))
	player.seek(0.0, true)


## Dead and not on the ground yet, with the rest of the death still to come (death_land).
func falling_dead() -> bool:
	return _falling_dead


## Dead in the air: the ground ends the fall.
func _fall_dead(grounded: bool) -> void:
	if not _falling_dead or not grounded:
		return
	_falling_dead = false
	player.play(_clip("death_land"), FALL_ENDS)
	player.seek(0.0, true)


## Alive again: he gets up (the "revive" clip, if the model has one) unless he moves off at once.
func revive() -> void:
	if not _dead:
		return
	_dead = false
	_falling_dead = false
	_blaze = 0.0
	_set_spirit(1.0)
	_undo(0.0)
	_last_pos = Vector3.INF  # he may be somewhere else now
	_velocity = Vector3.ZERO
	_raw_speed = 0.0
	_was_grounded = true
	var clip := _clip("revive")
	if clip == "":
		return
	_attack = clip
	_getting_up = true
	player.speed_scale = 1.0
	player.play(clip, 0.0, _speed(clip))  # no fade: he does not rise from where he lay
	player.seek(0.0, true)
	_form("revive")


## He comes into being: a cloud of ghostly gas gathers, he forms in it (the "appear" clip, if the model has one) and
## drops to the ground. Whatever he does cuts it short. small: the lesser cloud, where neighbours stand close (lobby).
func appear(small: bool = false) -> void:
	if _dead:
		return
	var clip := _clip("appear")
	if clip == "":
		return
	_attack = clip
	_getting_up = true
	_last_pos = Vector3.INF
	_velocity = Vector3.ZERO
	_raw_speed = 0.0
	player.speed_scale = 1.0
	player.play(clip, 0.0, _speed(clip))
	player.seek(0.0, true)
	_form("appear", small)


func _form(how: String, small: bool = false) -> void:
	if _fade == null:
		return
	var sk := _fade.get_skeleton()
	_forming = how
	_form_time = 0.0
	_set_formed(0.0)
	if is_instance_valid(_gas):
		_gas.burst()
	_gas = GhostGas.gather(sk, func() -> Variant: return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("spine")).origin,
		(FORMS[how] as Vector2).y, small or how == "revive")


func _advance_forming(delta: float) -> void:
	if _forming == "":
		return
	var span: Vector2 = FORMS[_forming]
	if _getting_up and not _dead:
		_form_time += delta
		_set_formed(clampf((_form_time - span.x) / (span.y - span.x), 0.0, 1.0))
	else:
		if is_instance_valid(_gas):
			_gas.burst()
		_set_formed(minf(_formed + delta / FORM_AT_ONCE, 1.0))
	# What is ghostly in him is at its brightest until he is whole, then settles.
	_blaze = move_toward(_blaze, 1.0 if _formed < 1.0 else 0.0, delta * (8.0 if _formed < 1.0 else 2.0))
	if _formed >= 1.0 and (_blaze == 0.0 or _dead):
		_forming = ""


func _set_formed(formed: float) -> void:
	_formed = formed
	var root := player.get_node_or_null(player.root_node)
	if root:
		Models.set_formed(root, formed, _undone)
	if _steam:
		_steam.strength = _spirit if formed >= 1.0 else 0.0


## Takes his body apart so far, 0 (whole) to 1 (gone).
func _undo(undone: float) -> void:
	if undone == _undone:
		return
	if _undone == 0.0:
		_leave_pole()
	_undone = undone
	_set_formed(1.0)
	if undone == 0.0:
		for left: Node3D in [_left_pole, _left_hand]:
			if is_instance_valid(left):
				left.queue_free()
		_left_pole = null
		_left_hand = null


## The ghost hand lets go of the throat that is no more, flies to the polearm and closes on it. Placed every frame: a body
## that died in the air comes down with all of this.
func _hold_left_pole(delta: float) -> void:
	if _undone < HAND_LEAVES or not is_instance_valid(_left_pole):
		return
	var sk := _fade.get_skeleton()
	if _left_hand == null:
		_left_hand = GhostHand.new()
		_left_hand.set_presence(1.0)
		sk.add_child(_left_hand)
		_hand_time = 0.0
	_hand_time += delta
	var share := smoothstep(0.0, HAND_FLIES, _hand_time)
	_left_hand.set_shown(smoothstep(0.0, 0.15, _hand_time))
	_left_hand.set_curl(lerpf(1.0, 0.1, smoothstep(0.0, 0.5, share)) if share < 0.5 else lerpf(0.1, 1.0, smoothstep(0.7, 1.0, share)))
	var hand := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand.R"))
	_left_hand.pass_over(hand, sk.global_transform * _left_pole.transform, HAND_HOLDS, HAND_GROWS, _chest(), share)


## The polearm stuck in the ground does not go with him: another one stands in its place, for whoever comes to bring him
## back.
func _leave_pole() -> void:
	var root := player.get_node_or_null(player.root_node)
	if root == null or (_throw and _throw.empty()) or Models.polearm_hidden(root):
		return
	_left_pole = Models.polearm(root)
	if _left_pole:
		var sk := _fade.get_skeleton()
		_left_pole.transform = sk.get_bone_global_pose(sk.find_bone("polearm"))
		sk.add_child(_left_pole)


func _stop_getting_up() -> void:
	if _getting_up:
		_getting_up = false
		_attack = ""


## Stands in this clip until told "": the lobby's ready stance. `at` >= 0: the clip is held at that second.
func hold_pose(clip: String, at: float = -1.0, then: String = "") -> void:
	var next := _clip(clip) if clip != "" else ""
	if next == "" and _pose != "":
		player.speed_scale = 1.0  # it may have been held still
	_pose = next
	_pose_at = at
	_pose_then = _clip(then) if next != "" and then != "" else ""
	var on := _pose_then if _pose_then != "" else next
	if on != "" and (_pose_then != "" or at < 0.0):
		player.get_animation(on).loop_mode = Animation.LOOP_LINEAR


## Keeps the held clip on; false with none.
func _posed() -> bool:
	if _pose == "":
		return false
	if _pose_then != "" and player.assigned_animation == _pose_then:
		return true
	if player.assigned_animation != _pose:
		player.speed_scale = 1.0
		_play(_pose)
	elif _pose_at >= 0.0 and player.current_animation_position >= _pose_at:
		if _pose_then != "":
			player.play(_pose_then, POSE_BLEND)
		else:
			player.speed_scale = 0.0
	return true


## A jump off nothing, in the air.
func air_jump() -> void:
	if _dead or _bursting or _stunned or _attack != "":
		return
	player.speed_scale = 1.0
	_play(_clip("air_jump"))
	player.seek(0.0, true)
	_air_jump_left = AIR_JUMP_HOLDS


## True when the model has a death clip of its own, so a dead hero is worth showing.
func shows_death() -> bool:
	return _own.has("death") or AnimStates.has_own("death", player.get_animation_list())


## Every frame: pos is where the model is drawn, facing its forward direction (-Z of its basis); burst
## is the ability moving the hero right now, "dash", "slide" or ""; crouching: the crouch button is held on the
## ground (PlayerMotor's "crouching"); stance is how the hero carries itself apart from that: "" (on its
## feet), "crouch", "fly" (in the air it flies instead of falling), or "stunned".
func update(delta: float, pos: Vector3, forward: Vector3, grounded: bool, burst: String = "",
		crouching: bool = false, stance: String = "") -> void:
	if not _trails.is_empty():
		_trail_cloth(delta, pos)
	if _stopped > 0.0 and not _dead:
		_stopped -= delta
		if _running_at < 0.0:
			_running_at = player.speed_scale
		player.speed_scale = _running_at * STOPPED_PACE
		_last_pos = pos
		return
	if _running_at >= 0.0:
		player.speed_scale = _running_at
		_running_at = -1.0
	_crouching = (crouching or stance == "crouch") and grounded
	if _last_pos != Vector3.INF and delta > 0.0:
		var moved := (pos - _last_pos) / delta
		_velocity = _velocity.lerp(moved, minf(1.0, delta * 15.0))
		_raw_speed = Vector2(moved.x, moved.z).length()
	_last_pos = pos
	var took_off := _was_grounded and not grounded
	var landed := grounded and not _was_grounded
	_was_grounded = grounded
	var air_for := _air_time
	_air_time = 0.0 if grounded else _air_time + delta
	if _cast:
		_cast.advance(delta)
	if _swing:
		_swing.plant(grounded and burst == "" and not _crouching and _raw_speed < MOVE_FROM)
		_swing.advance(delta)
	if _throw:
		_throw.give_way(_cast.share() if _cast else 0.0)
		_throw.advance(delta)
	if _strike_in >= 0.0:
		_strike_in -= delta
		if _strike_in < 0.0 and not _dead:
			struck.emit()
	if _release_in >= 0.0:
		_release_in -= delta
		if _release_in < 0.0 and not _dead:
			thrown.emit()
	if _cast_in >= 0.0:
		_cast_in -= delta
		if _cast_in < 0.0 and not _dead:
			cast_released.emit(_palm())
	if _flinch:
		_flinch.advance(delta)
	if _over:
		_over.aim = look
		_over.going = _velocity.length()
		_over.advance(delta)
		if _sway and _held_cast and not _over.holds() and not _dead:
			_sway.strike(RELEASE_JOLT)  # what she was holding goes out of her hands
		_held_cast = _over.holds()
	if _painted:
		_burn(delta)
	if _drift:
		# A body that no longer carries itself hangs as it falls.
		var way := Basis.looking_at(forward).inverse() * _velocity if not _dead and stance != "stunned" else Vector3.ZERO
		_drift.speed = way
		_drift.facing = atan2(-forward.x, -forward.z)
		_drift.look = look if not _dead and stance != "stunned" else 0.0
		_drift.grounded = grounded
		_drift.advance(delta)
	if _sway:
		_sway.speed = Basis.looking_at(forward).inverse() * _velocity
		_sway.facing = atan2(-forward.x, -forward.z)
		_sway.grounded = grounded
		_sway.free = not _dead and stance != "stunned" and _attack == ""
		_sway.advance(delta)
	for ground: Node3D in _floors:
		ground.position.y = _floors[ground] if grounded or _dead else NO_FLOOR
	_air_jump_left = 0.0 if grounded else maxf(_air_jump_left - delta, 0.0)
	_leg_surge(delta)
	_advance_forming(delta)
	_drag(delta, burst == "slide" and not _dead, pos, forward)
	if _dead:
		_fall_dead(grounded)
		_breathe_last()
		_hold_left_pole(delta)
		return
	_stun(stance == "stunned")
	var began := burst != "" and (not _bursting or burst != _burst_state)
	_bursting = burst != ""
	if began and _swing:
		_swing.cancel()
	if began and _throw:
		_throw.cancel()
	if began:
		_burst = _clip(burst)
		_burst_state = burst
		_attack = ""
		_getting_up = false
		player.speed_scale = 1.0
		# The way into a slide drives the blade into the ground and ends where the slide's own cycle begins.
		var way_in := _burst == "slide" and player.has_animation("slide_in")
		_play("slide_in" if way_in else _burst)
		player.seek(0.0, true)
		if way_in:
			player.queue(_burst)
	if _bursting:
		return
	if _burst == "dash" and grounded and not _crouching and _dash_goes_on(forward):
		return
	var dashed := _burst == "dash"
	_burst = ""
	if _getting_up and player.current_animation_position > GET_UP_HOLDS \
			and (_raw_speed >= MOVE_FROM or not grounded or _crouching):
		_stop_getting_up()
	if _attack != "" or _posed():
		return
	if not grounded:
		var state := "jump" if _velocity.y > RISE_FROM else "fall"
		if stance == "fly":
			state = "fly" if _raw_speed > RUN_FROM else "hover"
			if _velocity.y > RISE_FROM:
				state = "takeoff" if took_off else "fly_up"
			elif _velocity.y < -RISE_FROM:
				state = "fly_down"
		var anim_name := _clip(state)
		player.speed_scale = 1.0
		if took_off and state in ["jump", "takeoff"]:
			_play(anim_name)
			player.seek(0.0, true)
		elif stance != "fly" and player.assigned_animation == _clip("air_jump") and (state == "jump" or _air_jump_left > 0.0):
			pass  # it ends in the pose of a jump
		elif state == "fly_up" and player.current_animation == _clip("takeoff"):
			pass  # the takeoff plays to its end before the climb
		elif player.assigned_animation != anim_name:  # a finished jump holds its last pose
			_play(anim_name)
		_dwell = 0.0
		_landing = false
		return
	var flat := Vector3(_velocity.x, 0.0, _velocity.z)
	var speed := flat.length()
	# Backing off plays the cycle backwards.
	var direction := -1.0 if flat.dot(forward) < -0.3 * speed else 1.0
	# Which clip goes by the speed this frame, so a stop does not wait for the smoothed speed to fall
	# through the walk; the pace of a cycle goes by the smoothed one.
	var want := "idle"
	if _stunned:
		want = "stunned"
	elif _crouching:
		want = "crouch_walk" if _raw_speed >= MOVE_FROM else "crouch"
	elif _raw_speed >= RUN_FROM:
		want = "run"
	elif _raw_speed >= MOVE_FROM:
		want = "walk"
	if _landing:
		if player.current_animation == _clip("land") and want == "idle":
			return  # the knees give, the body comes up
		_landing = false
	if landed and want == "idle" and not _crouching and air_for >= LAND_FROM and _clip("land") != "":
		_landing = true
		player.speed_scale = 1.0
		_play(_clip("land"))
		player.seek(0.0, true)
		return
	var clip := _clip("weak_" + want if weak and want in WEAK else want)
	var now := String(player.assigned_animation)
	var cycles := [_clip("idle"), _clip("walk"), _clip("run"), _clip("crouch"), _clip("crouch_walk"),
		_clip("weak_idle"), _clip("weak_walk"), _clip("weak_run")]
	if clip != now and now in cycles and player.current_animation == now:
		_dwell += delta
		if _dwell < DWELL:
			clip = now
	else:
		_dwell = 0.0
	var pace: float = PACE.get(_state_of(clip), 0.0)
	if pace > 0.0:
		var fastest := 2.0 if pace == WALK_SPEED else (1.6 if pace == CROUCH_WALK_SPEED else 1.8)
		_go(clip, direction * clampf(speed / pace, 0.6, fastest))
		if dashed and clip == "run" and now == "dash" and _fade:  # the game's own dash into its own run
			player.seek(player.current_animation_length * 0.5, true)
	else:
		_go(clip, 1.0)


## How solid the ghostly parts are drawn: as solid as `presence` says while he lives; dying they flare up and go out.
func ghost_presence(presence: float) -> float:
	return lerpf(presence, 1.0, _blaze) * _spirit


## Dying: what is ghostly in him leaves the body, or takes it along (DISSOLVES).
func _breathe_last() -> void:
	var clip := String(player.assigned_animation)
	if _fade == null or not LAST_BREATH.has(_state_of(clip)):
		return
	var breath: Vector2 = LAST_BREATH[_state_of(clip)]
	if _own_state.has(clip):  # a mod's death may be shorter than the game's
		var length := player.get_animation(clip).length
		breath = Vector2(minf(breath.x, length * 0.6), minf(breath.y, length))
	var t := player.current_animation_position if player.is_playing() else player.get_animation(clip).length
	var wakes: Vector2 = ARM_WAKES.get(clip, Vector2(breath.x - BLAZE_TIME, breath.x))
	_blaze = smoothstep(wakes.x, wakes.y, t)
	if DISSOLVES.has(clip):
		var span: Vector2 = DISSOLVES[clip]
		_undo(clampf((t - span.x) / (span.y - span.x), 0.0, 1.0))
		_set_spirit(1.0 - smoothstep(span.y - GO_OUT_TIME, span.y, t))
	else:
		_set_spirit(1.0 - smoothstep(breath.x, breath.y + GO_OUT_TIME, t))
	if _breathed or t < breath.x:
		return
	_breathed = true
	var sk := _fade.get_skeleton()
	if t < breath.y and sk.is_inside_tree() and sk.is_visible_in_tree():
		GhostGas.leave(sk, _chest, breath.y - t, DISSOLVES.has(clip))


func _set_spirit(left: float) -> void:
	if left == _spirit:
		return
	_spirit = left
	var root := player.get_node_or_null(player.root_node)
	if root and _fade:
		Models.set_neon(root, left)
	if _steam:
		_steam.strength = left


## The middle of the right palm, in global space, for a cast played by a mod's clip. A model without a hand: its shoulder.
func _palm() -> Vector3:
	var root := player.get_node_or_null(player.root_node)
	var shoulder := _last_pos + Vector3.UP * STANDING_SHOULDERS
	for sk: Skeleton3D in root.find_children("*", "Skeleton3D", true, false) if root else []:
		if sk.find_bone("hand.R") >= 0:
			return CastLayer.palm_of(sk, shoulder)
	return shoulder


func _chest() -> Variant:
	var sk := _fade.get_skeleton()
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("chest")).origin if _dead else null


## Stunned, he lets go of whatever his arms were doing.
func _stun(on: bool) -> void:
	if on == _stunned:
		return
	_stunned = on
	if not on:
		return
	_attack = ""
	_getting_up = false
	if _cast:
		_cast.stop()
	if _swing:
		_swing.cancel()
	if _throw:
		_throw.cancel()
	if _over:
		_over.stop()


## Whether the dash's clip still has him once the push is over: he lands and runs on out of it. Not when he stops there,
## or runs back.
func _dash_goes_on(forward: Vector3) -> bool:
	if player.current_animation != "dash":
		return false
	var back := Vector2(_velocity.x, _velocity.z).dot(Vector2(forward.x, forward.z)) < 0.0
	return player.current_animation_position < DASH_LANDS + DASH_SINKS or (_raw_speed >= MOVE_FROM and not back)


## In a slide the hero leans into his turns, the blade cuts the ground where it is drawn, and a layer of ghostly
## liquid carries his sneakers.
func _drag(delta: float, sliding: bool, pos: Vector3, forward: Vector3) -> void:
	if _lean == null:
		return
	_lean.advance(delta, sliding, forward)
	var tip := pos + Vector3.UP * 2.0  # not known yet: in the air
	if sliding and _fade.ready():
		var sk := _fade.get_skeleton()
		tip = sk.global_transform * (_fade.pole_pose() * BLADE_TIP)
	_cut.advance(delta, sliding and not (_throw and _throw.empty()), pos, forward, tip)
	_slick.advance(delta, sliding, pos, forward)


## The ghost leg blazes from the push to the end of the leap (SURGES), and dies down after.
func _leg_surge(delta: float) -> void:
	var target := 0.0
	var span: Vector2 = SURGES.get(String(player.current_animation), Vector2.ZERO)
	if span != Vector2.ZERO and not _dead:
		var t := player.current_animation_position
		target = smoothstep(span.x, span.x + 0.05, t) * (1.0 - smoothstep(span.y, span.y + 0.12, t))
	if target == 0.0 and _surge == 0.0:
		return
	_surge = move_toward(_surge, target, delta * 14.0)
	var root := player.get_node_or_null(player.root_node)
	if root:
		Models.set_leg_surge(root, _surge)


func _add_skeleton_layers() -> void:
	var root := player.get_node_or_null(player.root_node)
	if root == null or not player.has_animation("cast"):
		return
	var skeletons := root.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var sk := skeletons[0] as Skeleton3D
	if not Models.is_hero(sk):
		return
	for steam: FaceSteam in sk.find_children("*", "FaceSteam", false, false):
		_steam = steam
	_cast = CastLayer.new()
	sk.add_child(_cast)
	sk.move_child(_cast, 0)  # before the hair and rags, which swing from the pose it makes
	_cast.setup(sk, player.get_animation("cast"))
	_cast.released.connect(func(hand: Vector3) -> void: cast_released.emit(hand))
	_fade = PoseFade.new()
	sk.add_child(_fade)
	sk.move_child(_fade, 1)
	if player.has_animation("slide_left") and player.has_animation("slide_right"):
		_cut = BladeCut.new()
		sk.add_child(_cut)
		_slick = GhostSlick.new()
		sk.add_child(_slick)
		_lean = SlideLean.new()
		sk.add_child(_lean)
		sk.move_child(_lean, 1)  # before the fade, which goes over to the pose it makes
		_lean.setup(sk, player)
	var swings := {}
	for swing_name: String in SWINGS + TOSSES:
		if player.has_animation(swing_name):
			swings[swing_name] = player.get_animation(swing_name)
	if swings.size() == SWINGS.size() + TOSSES.size():
		_swing = SwingLayer.new()
		sk.add_child(_swing)
		sk.move_child(_swing, _fade.get_index() + 1)
		_swing.setup(sk, swings)
		_swing.struck.connect(func() -> void: struck.emit())
	_add_throw_layer(sk)
	_add_flinch_layer(sk)


## The light on the body flares up so far (0 to 1) for so many seconds, whatever is played.
func flare_up(amount: float, seconds: float) -> void:
	_stirred = Vector2(amount, seconds)


## The light on the body flares up for a spell and goes out with the life.
func _burn(delta: float) -> void:
	_flare_for -= delta
	_stirred.y -= delta
	var goal := _flaring.flare if _flaring and _flare_for > 0.0 else 0.0
	if _stirred.y > 0.0:
		goal = maxf(goal, _stirred.x)
	if _dead:
		goal = 0.0
	var flare := move_toward(_flare, goal, delta / (FLARE_UP if goal > _flare else FLARE_DOWN))
	var left := move_toward(_glow_left, 1.0, delta / GLOW_OUT)
	if _dead:
		var least := minf(FALL_GLOW, _glow_left) if _falling_dead else 0.0
		left = move_toward(_glow_left, least, delta / maxf(player.current_animation_length if player.is_playing() else 0.0, GLOW_OUT))
	if flare == _flare and left == _glow_left:
		return
	_flare = flare
	_glow_left = left
	Models.set_flare(player.get_node_or_null(player.root_node), flare, left)


## What a character's own definitions ask for: clips from the waist up, a lean, a jolt laid over the pose. On the hero's
## skeleton his own layers do all that.
func _add_character_layers(character: String) -> void:
	var root := player.get_node_or_null(player.root_node)
	var skeletons := root.find_children("*", "Skeleton3D", true, false) if root else []
	if skeletons.is_empty():
		return
	var sk := skeletons[0] as Skeleton3D
	for ground: SpringBoneCollisionPlane3D in sk.find_children("*", "SpringBoneCollisionPlane3D", true, false):
		if ground.bone_name == "":  # the others go with a bone
			_floors[ground] = ground.position.y
	for centre: Node3D in sk.find_children("*", "Node3D", false, false):
		if centre.has_meta("fall"):
			_trails[centre] = float(centre.get_meta("fall"))
	if _fade:
		return
	var own: CharacterDef = Content.characters.get(character)
	_painted = own != null and not own.surfaces.is_empty()
	var layers: Array[SkeletonModifier3D] = []
	if own and not own.sway.is_empty() and SwayLayer.fits(sk, player, own.sway):
		_sway = SwayLayer.new()
		layers.append(_sway)
	if own and not own.lean.is_empty() and FlightLean.fits(sk):
		_drift = FlightLean.new()
		layers.append(_drift)
	if ClipLayer.fits(sk) and Content.animations.values().any(func(def: AnimationDef) -> bool: return def.upper):
		_over = ClipLayer.new()
		_over.pushes = _sway != null
		layers.append(_over)
	if _own.has("hurt") and (_defs[_own.hurt] as AnimationDef).upper:
		_flinch = FlinchLayer.new()
		layers.append(_flinch)
	for i in layers.size():
		sk.add_child(layers[i])
		sk.move_child(layers[i], i)  # before whatever swings from the pose they make
	if _sway:
		_sway.setup(sk, player, own.sway)
	if _drift:
		_drift.setup(sk, own.lean)
	if _over:
		_over.setup(sk)
	if _flinch:
		_flinch.setup(sk, [player.get_animation(_own.hurt)], true)


## The chains of CharacterDef.swings with a "fall" feel only that much of the speed the body drops with, and nothing of a
## teleport: their centre goes along with the rest.
func _trail_cloth(delta: float, pos: Vector3) -> void:
	var moved := pos - _trailed_from
	var known := _trailed_from != Vector3.INF
	_trailed_from = pos
	if not known:
		return
	var jumped := moved.length() > maxf(JUMPED, FASTEST * delta)
	for centre: Node3D in _trails:
		var felt := Vector3.ZERO if jumped else moved
		felt.y = maxf(felt.y, -float(_trails[centre]) * delta)
		centre.global_position += moved - felt


func _add_flinch_layer(sk: Skeleton3D) -> void:
	var anims: Array[Animation] = []
	for clip in AnimStates.variants("hurt", player.get_animation_list()):
		anims.append(player.get_animation(clip))
	if anims.is_empty():
		return
	_flinch = FlinchLayer.new()
	sk.add_child(_flinch)
	var last: Node = _throw if _throw else (_swing if _swing else _fade)
	sk.move_child(_flinch, last.get_index() + 1)  # over every pose, before the hair
	_flinch.setup(sk, anims)


func _add_throw_layer(sk: Skeleton3D) -> void:
	if sk.find_bone("polearm") < 0 or not player.has_animation("run"):
		return
	_throw = ThrowLayer.new()
	sk.add_child(_throw)
	sk.move_child(_throw, (_swing.get_index() if _swing else _fade.get_index()) + 1)
	_throw.setup(sk, player, func() -> Node3D: return Models.polearm(player.get_node(player.root_node)))
	_throw.released.connect(func() -> void: thrown.emit())


## The clip that plays a state on this model (AnimStates.resolve): its own, a stand-in, idle at worst;
## "" for a reaction (land, hurt, revive, appear) the model has nothing like.
func _clip(state: String) -> String:
	if _own.has(state):
		return _own[state]
	if not _clips.has(state):
		_clips[state] = AnimStates.resolve(state, player.get_animation_list())
	return _clips[state]


func _go(anim_name: String, speed_scale: float) -> void:
	player.speed_scale = speed_scale
	if player.current_animation != anim_name:
		_play(anim_name)


## Hold of the polearm a clip has: "guard", "carry", "low" or "drag".
static func hold_of(anim_name: String) -> String:
	if anim_name in CARRY:
		return "carry"
	if anim_name in LOW:
		return "low"
	return "drag" if anim_name in DRAG else "guard"


## Plays a clip. The animation player cuts at once and PoseFade carries the pose across (or, without it,
## the player's own cross-fade does).
func _play(anim_name: String) -> void:
	var from := String(player.assigned_animation)
	var def: AnimationDef = _defs.get(anim_name)
	var blend := def.blend if def else -1.0
	if _fade == null or not _fade.ready() or from == "":
		player.play(anim_name, blend if blend >= 0.0 else BLEND, _speed(anim_name))
		return
	var fade: Array = FADES.get("%s>%s" % [hold_of(from), hold_of(anim_name)], [BLEND, 0.0])
	if blend >= 0.0:
		_fade.start(blend, 0.0, blend)
	else:
		var rest: float = fade[2] if fade.size() > 2 else BLEND
		_fade.start(fade[0], fade[1], SNAP.get(anim_name, rest))
	player.play(anim_name, 0.0, _speed(anim_name))


func _on_finished(anim_name: StringName) -> void:
	if anim_name == _attack:
		_getting_up = false
		_attack = ""  # update() picks what comes next, so the fade goes straight there
