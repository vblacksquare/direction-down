# gdlint: disable=max-file-lines, max-public-methods
class_name EnemyWorld
extends RefCounted
## Server-side enemy simulation. Enemies are rows in packed arrays, not scene nodes:
## one loop per tick updates all of them, and the network sends them as one compact byte buffer.
## The hot loop is kept inside this class so it can move to Rust (gdext) later
## without touching the rest of the game.
##
## Movement uses the level height map instead of physics rays: low ledges are climbed,
## walls block and the enemy slides along them. Enemies far from every player think less often
## (further in while the server is over its tick budget, LoadControl).
## Ranged enemies keep their distance and fire projectiles (ProjectileWorld); flyers hold a height
## above the ground and rise over walls; climbers walk up and down walls of any height.
## Bodies are ground too: in a pressing crowd a climber scrambles up the enemy in its way (a spider, a golem)
## and walks on over its back, so a horde piles up in layers; a jumper leaps onto that back instead and
## runs on over the crowd. Whoever stands on (or clings to) another enemy moves along with it.
## An attack lands when its animation strikes: an animated model's socket says when, and where a
## projectile leaves from (EnemyAnim.attack_socket).
## Living bodies on one level do not sink into each other past the "enemy_overlap" rule: whoever moves is set back out of
## those it would end up in, its share by weight (a heavy one shoves the small aside, a boss and what is rooted give no
## way). Where an enemy wants to go is decided first, for one after another; how its body gets there and past others is
## apart from it (EnemyMover), and done for many at once on as many cores as the server has taken (ServerCores).
## Before that, moods and swarms (EnemyTactics) may turn it off the straight way, or hold its attack back for a while;
## enemies of a swarming kind near each other are steered by one mind instead (SwarmMind).
## While the straight way to its target is blocked, a ground enemy follows the swarm's shared path field
## (SwarmNav) instead, and an enemy with no shot closes in; checked every LOOK_EVERY steps.
##
## A horde: with very many enemies after one player (EnemyTactics.horde, the rule "enemy_horde_from"), the plain ones
## among them (an ordinary melee walker or climber with nothing happening to it) have no tactics, and the further back in the crowd one is, the less it is simulated: by its
## rank in distance it takes the full step every step, the full step every few steps, or a cheap one (_horde_step) that
## follows the path field over plain ground and keeps off cells that are full. How many steps of each kind a tick takes is
## bounded (horde_full, horde_near, horde_deep), and with no more than horde_live enemies in all everyone takes the full
## step every step, so a crowd of thousands costs little more than one of hundreds. (A member of a swarm with one mind,
## SwarmMind, takes the cheap step too beyond a few metres of its player, however few there are.) Whatever
## happens to one (hit, pushed, set on fire, held) wakes it at once, and it takes the full step from then on.

## Neighbour grid cell, metres.
const CELL := 1.0
## Highest ledge a ground enemy steps onto.
const STEP_UP := 0.7
const GRAVITY := 20.0
## Beyond this distance from the nearest player an enemy updates every LOD_EVERY ticks.
const FAR := 45.0
const LOD_EVERY := 3
## Enemy steps between looks at whether the straight way to the target is still blocked.
const LOOK_EVERY := 9
## A melee enemy that has not got HEADWAY metres closer to its target for the "enemy_stall_time" rule tries another
## way. A target LOST metres further off than it has been is a new chase.
const HEADWAY := 0.6
const LOST := 6.0
## Separation looks at no more than this many touching neighbours (keeps dense crowds linear).
const MAX_NEIGHBORS := 8
## Nearer than this to a player (metres, squared) a jostled body looks for its neighbours every step.
const CLOSE_SQ := 100.0
## ... and a member of a swarm (SwarmMind) only when it is at its player.
const MEMBER_CLOSE_SQ := 6.0
## Round giants neighbours are looked for this many grid cells away at most.
const MAX_SPAN := 5
## A body wider than this may be touching one that does not see it in its one-cell search: it searches as far as it
## reaches itself and hands each smaller one its share (_due). BIG_REACH: the widest it looks for that way.
const BIG_RADIUS := 0.65
const BIG_REACH := 0.9
## The farthest a body is set back out of others in one step, metres.
const SET_BACK := 0.25
## A jammed body does not move less than this in a step, metres.
const SHUFFLE := 0.04
## The share of the tolerance bodies are moved apart to.
const AIM := 0.5
## How much more than its share of an overlap a body is set back by.
const OVERSHOOT := 1.4
## One this many times as heavy as what holds it up walks on into it instead of stepping round.
const SHOVES := 1.5
## One in the way counts as got to its target within its reach and this much more, metres.
const NEARLY := 0.3
## A spire is climbed however high while the prey is within this of its face (metres): hanging on it.
const SPIRE_HANG := 3.0
## A climber is right over its prey within this (metres, squared).
const OVER_IT := 0.36
## The weight of a body that gives way to nobody (a boss, the rooted, what cannot be moved).
const UNMOVABLE := 1e9
## Ranged enemies: how far off their preferred range they may drift, metres; how hard they circle
## the target; how often they switch the circling direction; and how soon they look for a shot
## again when they had none.
const RANGE_SLACK := 1.5
const STRAFE := 0.5
const STRAFE_SWITCH_TICKS := 90
const NO_SHOT_RETRY := 0.4
## Flyers look this far ahead for walls, keep this clear of what is under them, and climb/sink
## towards their height at these rates.
const FLY_LOOKAHEAD := 1.5
const FLY_CLEARANCE := 0.2
const FLY_CLIMB_RATE := 3.0
const FLY_MAX_CLIMB := 6.0
const FLY_MAX_SINK := 4.0
## A melee hit still lands if the target has stepped this much past the attack range while it swung.
const MELEE_SLACK := 0.5
## A melee enemy reaches a target no more than this far above or below its feet.
const MELEE_REACH_Y := 2.0
## How far round a player backs are gathered for him, metres past their radius: his step, and how far an enemy may
## have come since he saw it. Wider than BACK_WIDE, they are kept in a list of their own.
const BACK_MARGIN := 3.0
const BACK_WIDE := 1.5
## A target this far under the top of an enemy, or higher, and over it, stands on its back.
const BACK_UNDER := 0.35
## Bodies as ground (climbers and jumpers). An enemy's back higher than BODY_STEP above the feet is climbed
## or leapt onto, not stepped on. Only enemies within AHEAD_COS of where it heads stand in its way, and only
## while the crowd presses it back (its separation push against where it heads exceeds PRESSED), and only
## if they hold it up: they go its way at less than HOLDING_UP of its speed. Feet on a pile stay within
## PILE_MAX of the ground. Scans look BODY_CELLS grid cells round the enemy, at no more than BODY_NEIGHBORS
## enemies.
const BODY_STEP := 0.25
const AHEAD_COS := 0.5
const PRESSED := 0.05
const HOLDING_UP := 0.6
const PILE_MAX := 2.6
const BODY_CELLS := 2
const BODY_NEIGHBORS := 16
## The full step every step for the front of a horde reaches this far at least, and no further than HORDE_NEAR (metres,
## flat): there bodies are kept apart and climb over what is in the way; beyond it a horde takes the cheap step.
const HORDE_FRONT := 4.0
const HORDE_NEAR := 15.0
## The most steps between two of one's own in the near part of a horde, and in the deep part (clients move an enemy over
## the time between two updates, up to EnemyView.MAX_STEP_TIME).
const HORDE_NEAR_EVERY := 3
const HORDE_DEEP_EVERY := 6
## Cheap step: bodies a square metre takes before it is full (every other one takes one fewer: on average about as
## tightly as bodies that push each other one by one), how hard a crowded one pushes to a freer side, how much the
## ground may rise or fall under it before it is not plain, and the longest a full step moves a body in one go.
const HORDE_CELL_CAP := 2
const HORDE_SPREAD := 0.3
const HORDE_FLAT := 0.35
const HORDE_STRIDE := 0.45
## Feet under this much of the tide stand in water (EnemyDef.water), metres.
const WET_DEPTH := 0.12
## Jumpers clear the top they leap for by this much, rest this long between leaps, and leap at no more
## than this many times their running speed.
const JUMP_CLEAR := 0.4
const JUMP_COOLDOWN := 0.8
const JUMP_SPEED := 2.5
## An enemy up to this radius takes a shove in full (knock()).
const KNOCK_RADIUS := 0.55
const SHOVED_TIME := 0.3
## `tossed`: flung by a blow, a wall stops it; or thrown at a place, which it reaches whatever is in the way.
const TOSSED := 1
const THROWN := 2
## Lifted by a weapon's blow (EnemyShoves): like TOSSED, but up again sooner, and it may hurt to come down.
const BLOWN := 3
## A body this wide flies as far as the blow sends it; a wider one less.
const TOSS_RADIUS := 0.8
## Seconds a flung enemy takes to get up, and how much of its speed it slides on with.
const TOSS_STAGGER := 0.5
const TOSS_SLIDE := 0.35
## Most bytes of records in one "efx" or "ehp" event, the size of an "efx" record without its effects, and the slot
## no enemy reaches (slots are 15 bits).
const EFFECT_EVENT_BYTES := 960
const EFFECT_HEADER := 5
const MAX_SLOT := 0x8000
## Flag in the effect byte of those records (effect indices stay below 64, see Effects.build_table).
const EFFECT_FLAMES := 0x80
## Bytes of an "ehp" record, and in how many calls of health_events() everybody has been told again.
const HEALTH_RECORD := 7
const HEALTH_ROUND := 20
## In how many calls of effect_changes() everybody's effects have been told again.
const EFFECT_ROUND := 20

var world: World
var defs: Array[EnemyDef] = []
var type_of: Dictionary = {}  # def id -> type index (same order on server and clients)
var size := 0
var alive_count := 0
var alive := PackedByteArray()
var gen := PackedByteArray()
var etype := PackedInt32Array()
var pos := PackedVector3Array()
var vel := PackedVector3Array()
var yaw := PackedFloat32Array()
var hp := PackedFloat32Array()
var max_hp := PackedFloat32Array()
## The full health clients were last told (health_events), 0 for a new enemy.
var _told_health := PackedFloat32Array()
## Per slot: hash of the effect record effect_changes() told of last, 0 for no effects.
var _told_effects := PackedInt64Array()
var _effect_turn := 0
var _health_turn := 0
var attack_cd := PackedFloat32Array()
## Counts attacks as they start, so clients know when to play the animation (EnemyCodec sends it mod 4).
var attack_count := PackedByteArray()
## Seconds until the attack under way strikes (< 0: none), whom it is aimed at and where they last were.
var strike_wait := PackedFloat32Array()
var strike_peer := PackedInt32Array()
var strike_at := PackedVector3Array()
## Cached from stats at spawn so the hot loop doesn't read dictionaries.
var speed := PackedFloat32Array()
var regen := PackedFloat32Array()
## Time skipped by level-of-detail, applied on the next update.
var lod_dt := PackedFloat32Array()
## The enemy whose back each enemy stands on, or whose side it climbs (-1: none), and how far each one
## moved in its last update: riders move along with their carrier.
var carrier := PackedInt32Array()
## 1 while the straight way to the target is blocked, and the enemy step to look again at.
var follow := PackedByteArray()
var look_at := PackedInt32Array()
## Level of detail: an enemy this far from every player thinks every lod_every steps (LoadControl lowers
## the one and raises the other while the server is over its tick budget).
var far := FAR
var lod_every := LOD_EVERY
## How many plain enemies of a horde take the full step every step, how many full steps a step those behind them share,
## and how many cheap steps a step the deepest share. Smaller is cheaper and coarser (LoadControl halves them at its worst).
var horde_full := 600
## Enemies alive up to which nobody is simulated coarsely, in a horde or not. As horde_full: below that all take the full
## step anyway, and ranking them would cost for nothing.
var horde_live := 600
var horde_near := 600
var horde_deep := 500
## Per slot: the step a member of a horde is looked at again, and the metres to its target it is counted at in _ranks
## (255: not counted).
var _next_step := PackedInt32Array()
var _rank := PackedByteArray()
## Per metre of distance, the horde members that far from their target.
var _ranks := PackedInt32Array()
## Bodies per grid cell (those in nobody's way left out), for the cheap step.
var _crowd := PackedInt32Array()
## Whether this step has enough enemies for hordes to be simulated coarsely.
var _coarse := false
## Per type: whether it may be a plain member of a horde, read anew each step (a mod may change it).
var _plain := PackedByteArray()
## This step's shape of a horde: nearer than these (squared) it takes the full step every step, the full step every
## _near_every steps, and beyond the cheap one every _deep_every.
var _front_sq := 0.0
var _near_sq := 0.0
var _near_every := 1
var _deep_every := 1
var nav: SwarmNav
var moved := PackedVector3Array()
## Seconds until a jumper may leap again.
var jump_cd := PackedFloat32Array()
## Seconds an enemy still slides from a shove (knock()): it keeps facing the way it did.
var shoved := PackedFloat32Array()
## Seconds left until each one has come into the world (EnemyAppear): till then it stands where it is, moves,
## attacks and touches nobody, and can be hurt and killed. 0 once it is there.
var appearing := PackedFloat32Array()
## Per type: how long that takes.
var _type_appear := PackedFloat32Array()
## Seconds an enemy stands still and starts no basic attack (a telegraphed attack of its own, EnemyAttacks).
var rooted := PackedFloat32Array()
## Seconds an enemy is still held in the air (hold()), where its feet are to be, and seconds until they are.
var hold_time := PackedFloat32Array()
var hold_at := PackedVector3Array()
var hold_pull := PackedFloat32Array()
## An enemy flung through the air (toss(), throw_at(), a blow): 0 for none, or TOSSED, THROWN, BLOWN. Of one thrown hold_at is where its
## feet come down and hold_pull the seconds until then.
var tossed := PackedByteArray()
## Multipliers of each one's size and of how fast its own time runs, set by World.set_body, on top of its stats
## ("size_pct", "time_pct"); what the two add up to as clients get it (EnemyCodec.code); and that with the dials.
var own_size := PackedFloat32Array()
var own_time := PackedFloat32Array()
var size_code := PackedByteArray()
var time_code := PackedByteArray()
var body_scale := PackedFloat32Array()
var body_time := PackedFloat32Array()
## Per type: whether it leaves the ground to get past things (leaps or hops), read anew each step (a mod may change it).
var _leaps := PackedByteArray()
## The health multiplier each was spawned with, to recompute its stats when it gains items.
var hp_mults := PackedFloat32Array()
## Elite modifiers (EliteDef.table()) and, per enemy, its index in that list + 1 (0: an ordinary enemy).
var elite_defs: Array[EliteDef] = []
var elite := PackedByteArray()
## slot -> where a guard that may not fight now goes and stands (Camps). It neither picks a target nor attacks.
var posts: Dictionary = {}
## What blows do to them besides damage: pushes, lifts, interrupted attacks.
var shoves: EnemyShoves
## How climbers get at a player they cannot walk to.
var hunt: EnemyHunt
## Moods and swarms: how they come at a player (EnemyDef.tactics).
var tactics: EnemyTactics
## Server: one mind for the swarming kinds near each other.
var mind: SwarmMind
## Who each one fights for, and whom it goes for.
var sides: EnemySides
var stats: Array[Dictionary] = []
## Slot -> source -> {stat id: value}: what mods set on top of the items (World.set_modifier).
var modifiers: Dictionary = {}
var items: Array[Dictionary] = []
## Status effects. fx_mask has bit e set while effect e is active on the enemy; the per-effect
## arrays are indexed by i * _fx_n + e. The other fx_* arrays cache what the mask adds up to.
var fx_mask := PackedInt64Array()
var fx_time := PackedFloat32Array()
var fx_power := PackedFloat32Array()
var fx_stacks := PackedByteArray()
var fx_source := PackedInt64Array()
var fx_speed := PackedFloat32Array()
var fx_attack := PackedFloat32Array()
var fx_armor := PackedFloat32Array()
var fx_resist := PackedFloat32Array()
var fx_magic_resist := PackedFloat32Array()
var fx_stun := PackedByteArray()
var fx_dot_timer := PackedFloat32Array()
var _fx_n := 0
## Barriers (see Barriers): amount and seconds left per pool, at i * 3 + Barriers.TYPES index.
## has_barrier[i] is 1 while any pool of enemy i holds something, so the hot loop skips the rest.
var barrier := PackedFloat32Array()
var barrier_time := PackedFloat32Array()
var has_barrier := PackedByteArray()
var _free: Array[int] = []
var _grid_w := 0
## Half the side of the world the grid covers (the map and the ring round it), metres.
var _half := 0.0
## Neighbour grid as linked lists: _head[cell] -> first enemy, _next[enemy] -> next in that cell.
var _head := PackedInt32Array()
var _next := PackedInt32Array()
## Per slot, read by the neighbour search and refreshed with the grid: radius, height, how hard it is to move
## (UNMOVABLE: not at all) and whether it stands in others' way at all (not flung or held in the air).
var _radius := PackedFloat64Array()
var _height := PackedFloat64Array()
var _weight := PackedFloat64Array()
## Per slot, kept by _refresh_body: the weight from its mass alone.
var _mass := PackedFloat64Array()
## Per slot: whether something held it up at its last update, and the side it steps round things (0: none chosen yet).
var _stuck := PackedByteArray()
var _side := PackedByteArray()
## Per slot: its last look for neighbours found it sinking into none. Most of a horde is like that most of the time:
## it looks only every other step until it does, going in between by what it found (_sep, the push; _held, who held it up).
var _calm := PackedByteArray()
var _sep := PackedVector3Array()
var _held := PackedInt32Array()
## Per slot: the closest it has got to its target, when it last got closer, and the ways it has tried since:
## 0 its own, 1 the other one (straight or round by the path), 2 sidelong.
var _best := PackedFloat64Array()
var _since := PackedFloat64Array()
var _tries := PackedByteArray()
## Per slot: the wider body that set it back (-1: none), and how far that found it has to go (x, z), not yet done.
var _due_by := PackedInt32Array()
var _due_x := PackedFloat64Array()
var _due_z := PackedFloat64Array()
## Share of the two radii bodies may sink into each other ("enemy_overlap"), read once a step.
var _overlap := 0.1
## Seconds without getting closer before another way is tried ("enemy_stall_time"), read with it; 0: never.
var _stall_time := 2.0
var _spire_over := 16.0
## Where each wants to go in this step, what their types say about how they move, and who moves them there.
var orders := EnemyMover.Orders.new()
var kinds := EnemyMover.Kinds.new()
var _movers: Array[EnemyMover] = []
## What is found out about all of them before that, and by whom.
var findings := EnemyScout.Findings.new()
var _scouts: Array[EnemyScout] = []
var _aims := PackedVector3Array()
## Whether this round's enemies pick whom to go for (EnemySides.begin_step).
var _picking := false
var _step_count := 0
## Radius of the widest body grown past its type's, 0 for none: neighbours are looked for as far as it reaches.
var _widest := 0.0
## No living enemy's radius is above this: what a search by distance may skip without looking at the body.
## Exact after a step, raised at once by a new or grown one.
var max_radius := 0.0
## Counts every spawn: whoever keeps an index of where the enemies are (ProjectileWorld) knows when it is out of date.
var born := 0
## Per type: how long after its start an attack strikes, and the attack socket in the enemy's own space
## (scaled; facing -Z), or a NAN x for none: then a projectile leaves from the enemy's centre.
var _strike_delay := PackedFloat32Array()
var _strike_offset := PackedVector3Array()
## Backs as a floor for players, rebuilt at most once a step, when first asked for (backs()).
var _backs := BackField.new()
## The same round one player (backs_near), and the enemies too wide to be found in the grid near him.
var _near := BackField.new()
var _giants := PackedInt32Array()
var _backs_step := -1
## For behaviours of mods (EnemyDef.behavior): each enemy's notes, and when it may use an attack or ability again (id ->
## _clock).
var memories: Array[Dictionary] = []
var _ready_at: Array[Dictionary] = []
var _clock := 0.0
var _turn := EnemyTurn.new()


func _init(p_world: World) -> void:
	world = p_world
	defs = EnemyWorld.type_table()
	for i in defs.size():
		type_of[defs[i].id] = i
	elite_defs = EliteDef.table()
	shoves = EnemyShoves.new(self)
	hunt = EnemyHunt.new(p_world, self)
	tactics = EnemyTactics.new(p_world, self)
	mind = SwarmMind.new(p_world, self)
	sides = EnemySides.new(self)
	for i in defs.size():
		var delay := 0.0
		var offset := Vector3(NAN, 0.0, 0.0)
		var anim := EnemyAnim.of(defs[i].model)
		var socket := anim.attack_socket() if anim else {}
		if not socket.is_empty():
			delay = socket.time
			if anim.height > 0.0:
				offset = socket.position * (defs[i].height / anim.height)
		_strike_delay.append(delay)
		_strike_offset.append(offset)
		_type_appear.append(EnemyAppear.time_of(defs[i], anim))
	_fx_n = Effects.defs().size()
	_leaps.resize(defs.size())
	_plain.resize(defs.size())
	_ranks.resize(64)
	level_changed()


## Fits the grid and the paths to the world's level. No enemy may be alive when it is another one.
func level_changed() -> void:
	_half = world.level.outer_half
	_grid_w = int(_half * 2.0 / CELL) + 1
	_head.resize(_grid_w * _grid_w)
	_head.fill(-1)
	_crowd.resize(_grid_w * _grid_w)
	nav = SwarmNav.new(world.level, defs)
	world.level.heights_changed.connect(_on_heights_changed)


## A wall was put up or taken down (LevelStamps): the paths round that square are searched anew, and everybody looks again
## at the straight way.
func _on_heights_changed(area: Rect2) -> void:
	nav.invalidate(area)
	look_at.fill(0)
	if world.projectiles:
		world.projectiles.ahead.drop()


## Enemy types in a stable order, identical wherever the same mods are loaded.
static func type_table() -> Array[EnemyDef]:
	var out: Array[EnemyDef] = []
	for def: EnemyDef in Content.enemies.values():
		out.append(def)
	return out


## What stands in a slot: the definition of the enemy there.
func def_of(slot: int) -> EnemyDef:
	return defs[etype[slot]]


## elite_id: an elite modifier (EliteDef) on top; bosses are never elite.
func spawn(def_id: String, at: Vector3, item_stacks: Dictionary = {}, hp_mult: float = 1.0,
		elite_id: String = "") -> int:
	var t: int = type_of.get(def_id, -1)
	if t < 0:
		push_error("[enemies] unknown enemy '%s'" % def_id)
		return -1
	var def := defs[t]
	var i: int
	if _free.is_empty():
		i = size
		size += 1
		alive.append(0)
		gen.append(0)
		etype.append(0)
		pos.append(Vector3.ZERO)
		vel.append(Vector3.ZERO)
		yaw.append(0.0)
		hp.append(0.0)
		max_hp.append(0.0)
		_told_health.append(0.0)
		attack_cd.append(0.0)
		attack_count.append(0)
		strike_wait.append(-1.0)
		strike_peer.append(0)
		strike_at.append(Vector3.ZERO)
		speed.append(0.0)
		regen.append(0.0)
		lod_dt.append(0.0)
		carrier.append(-1)
		_next_step.append(0)
		_rank.append(255)
		_radius.append(0.0)
		_height.append(0.0)
		_weight.append(1.0)
		_mass.append(1.0)
		_stuck.append(0)
		_side.append(0)
		_calm.append(0)
		_sep.append(Vector3.ZERO)
		_held.append(-1)
		_best.append(INF)
		_since.append(0.0)
		_tries.append(0)
		_due_by.append(-1)
		_due_x.append(0.0)
		hunt.add_slot()
		tactics.add_slot()
		mind.add_slot()
		_due_z.append(0.0)
		follow.append(0)
		look_at.append(0)
		moved.append(Vector3.ZERO)
		jump_cd.append(0.0)
		shoved.append(0.0)
		rooted.append(0.0)
		appearing.append(0.0)
		hold_time.append(0.0)
		hold_at.append(Vector3.ZERO)
		hold_pull.append(0.0)
		tossed.append(0)
		hp_mults.append(1.0)
		own_size.append(1.0)
		own_time.append(1.0)
		size_code.append(EnemyCodec.CODE_ONE)
		time_code.append(EnemyCodec.CODE_ONE)
		body_scale.append(1.0)
		body_time.append(1.0)
		elite.append(0)
		stats.append({})
		items.append({})
		memories.append({})
		_ready_at.append({})
		fx_mask.append(0)
		fx_speed.append(1.0)
		fx_attack.append(1.0)
		fx_armor.append(0.0)
		fx_resist.append(0.0)
		fx_magic_resist.append(0.0)
		fx_stun.append(0)
		fx_dot_timer.append(0.0)
		has_barrier.append(0)
		barrier.resize(size * 3)
		barrier_time.resize(size * 3)
		fx_time.resize(size * _fx_n)
		fx_power.resize(size * _fx_n)
		fx_stacks.resize(size * _fx_n)
		fx_source.resize(size * _fx_n)
	else:
		i = _free.pop_back()
	alive[i] = 1
	gen[i] = (gen[i] + 1) % 256
	etype[i] = t
	at.y = world.level.height_at(at.x, at.z) + def.fly_height
	at = world.level.under_roof(at, def.height)
	pos[i] = at
	vel[i] = Vector3.ZERO
	yaw[i] = 0.0
	_clear_effects(i)
	_clear_barriers(i)
	attack_cd[i] = def.attack_cooldown
	strike_wait[i] = -1.0
	elite[i] = 0
	var mod := _elite_index(elite_id) if def.boss.is_empty() else 0
	if mod > 0:
		elite[i] = mod
		var m := elite_defs[mod - 1]
		hp_mult *= m.health_mult
		# The elite's own items first: lists cut to size (the end screen) keep them.
		var all := m.items.duplicate()
		for id: String in item_stacks:
			all[id] = int(all.get(id, 0)) + int(item_stacks[id])
		item_stacks = all
	hp_mults[i] = hp_mult
	own_size[i] = 1.0
	own_time[i] = 1.0
	memories[i] = {}
	_ready_at[i] = {}
	rooted[i] = 0.0
	appearing[i] = _type_appear[t]
	hold_time[i] = 0.0
	tossed[i] = 0
	shoves.forget(i)
	_set_items(i, item_stacks)
	hp[i] = max_hp[i]
	_told_health[i] = 0.0
	lod_dt[i] = 0.0
	carrier[i] = -1
	_next_step[i] = 0
	follow[i] = 0
	look_at[i] = 0
	moved[i] = Vector3.ZERO
	jump_cd[i] = 0.0
	shoved[i] = 0.0
	_stuck[i] = 0
	_side[i] = 0
	_calm[i] = 0
	_best[i] = INF
	_since[i] = _clock
	_tries[i] = 0
	_due_by[i] = -1
	_due_x[i] = 0.0
	_due_z[i] = 0.0
	hunt.reset(i)
	tactics.reset(i)
	mind.reset(i)
	alive_count += 1
	sides.reset(i, def)
	world.enemy_attacks.watch(i)
	world.enemy_roles.watch(i)
	# Asked before the hook: a mini-boss that a handler spawns meanwhile begins a fight of its own.
	var called := world.boss_fight != null and world.boss_fight.take_spawn()
	Hooks.emit("enemy.spawned", {"world": world, "enemy": i, "def_id": def_id, "items": item_stacks,
		"elite": elite_id if mod > 0 else ""})
	if def.is_mini() and not called and alive[i] == 1 and world.boss_fight:
		world.boss_fight.adopt(i)
	return i


## The modifier of the enemy in slot i, null for an ordinary one.
func elite_of(i: int) -> EliteDef:
	return elite_defs[elite[i] - 1] if elite[i] > 0 else null


func _elite_index(id: String) -> int:
	if id == "":
		return 0
	for k in elite_defs.size():
		if elite_defs[k].id == id:
			return k + 1
	push_error("[enemies] unknown elite '%s'" % id)
	return 0


## A living enemy gains items (a boss entering a phase); it keeps its share of health.
func add_items(i: int, extra: Dictionary) -> void:
	var share := hp[i] / maxf(max_hp[i], 0.001)
	var all := items[i].duplicate()
	for id: String in extra:
		all[id] = int(all.get(id, 0)) + int(extra[id])
	_set_items(i, all)
	hp[i] = max_hp[i] * share
	world.enemy_attacks.watch(i)


func _set_items(i: int, item_stacks: Dictionary) -> void:
	var def := defs[etype[i]]
	items[i] = item_stacks
	var extra := {}
	for source: String in modifiers.get(i, {}):
		StatBlock.add(extra, modifiers[i][source])
	if Effects.any_stats:
		for e in _fx_n:
			if fx_mask[i] & (1 << e) != 0:
				StatBlock.add(extra, Effects.defs()[e].stats, fx_stacks[i * _fx_n + e])
	var s := StatBlock.compute(StatBlock.with_own({
		"max_health": def.health * hp_mults[i],
		"move_speed": def.speed,
		"health_regen": 0.0,
		"max_mana": 0.0,
		"mana_regen": 0.0,
		"control_resist": def.control_resist + (elite_defs[elite[i] - 1].control_resist if elite[i] > 0 else 0.0),
	}, def.stats), item_stacks, true, extra, {"kind": "enemy", "id": i}, world)
	stats[i] = s
	_refresh_effects(i)
	regen[i] = float(s["health_regen"])
	_refresh_body(i)


## Computes the stats anew after an effect or a modifier changed them; the enemy keeps its share of health.
func restat(i: int) -> void:
	var share := hp[i] / maxf(max_hp[i], 0.001)
	_set_items(i, items[i])
	hp[i] = max_hp[i] * share


## What the stats, World.set_body and the dials make of the body.
func _refresh_body(i: int) -> void:
	var s := stats[i]
	max_hp[i] = float(s["max_health"]) * Dials.of("enemy_health")
	speed[i] = float(s["move_speed"]) * (1.0 + float(s["move_speed_pct"]) / 100.0) * Dials.of("enemy_speed")
	size_code[i] = EnemyCodec.code(maxf(1.0 + float(s.get("size_pct", 0.0)) / 100.0, 0.0) * own_size[i])
	time_code[i] = EnemyCodec.code(maxf(1.0 + float(s.get("time_pct", 0.0)) / 100.0, 0.0) * own_time[i])
	body_scale[i] = EnemyCodec.decode_code(size_code[i]) * Dials.of("enemy_size")
	body_time[i] = EnemyCodec.decode_code(time_code[i]) * Dials.of("enemy_time")
	max_radius = maxf(max_radius, radius_of(i))
	_radius[i] = radius_of(i)
	_height[i] = height_of(i)
	_mass[i] = shoves.mass_of(i) if defs[etype[i]].boss.is_empty() else UNMOVABLE
	if float(s["control_resist"]) >= 100.0:
		_mass[i] = UNMOVABLE
	_weight[i] = _mass[i]
	born += 1
	wake(i)


## Enemy i is looked at again at the next step, however deep in a horde it is: something has happened to it. What it
## slept through is let go, or the step that wakes it would take it all at once and walk the shove or the flight away.
func wake(i: int) -> void:
	if _next_step[i] > _step_count:
		lod_dt[i] = 0.0
	_next_step[i] = 0


## Whether there is a horde after `peer`.
func horde_after(peer: int) -> bool:
	return tactics.horde.has(peer)


## Counts enemy i, a member of a horde, at `metres` from its target (255: not one).
func _rerank(i: int, metres: int) -> void:
	var was := _rank[i]
	if was != 255:
		_ranks[was] -= 1
	if metres != 255:
		_ranks[metres] += 1
	_rank[i] = metres


## Sets one enemy's own multipliers (World.set_body).
func set_body(i: int, p_size: float, p_time: float) -> void:
	own_size[i] = p_size
	own_time[i] = p_time
	_refresh_body(i)


## The dials turned: everybody keeps their share of health.
func dials_changed() -> void:
	for i in size:
		if alive[i] == 1:
			var share := hp[i] / maxf(max_hp[i], 0.001)
			_refresh_body(i)
			hp[i] = max_hp[i] * share


## How many times as big as its type enemy i is, and how fast its time runs next to the match's.
func scale_of(i: int) -> float:
	return body_scale[i]


func time_of(i: int) -> float:
	return body_time[i]


func radius_of(i: int) -> float:
	return defs[etype[i]].radius * body_scale[i]


func height_of(i: int) -> float:
	return defs[etype[i]].height * body_scale[i]


## How far enemy i's basic attack reaches, and a melee one up and down: a blow grows with the body.
func attack_range_of(i: int) -> float:
	var def := defs[etype[i]]
	return def.attack_range * (body_scale[i] if def.projectile == "" else 1.0)


func _reach_y(i: int) -> float:
	return MELEE_REACH_Y * maxf(body_scale[i], 1.0)


func kill(i: int) -> void:
	if alive[i] == 0:
		return
	alive[i] = 0
	appearing[i] = 0.0
	_rerank(i, 255)
	modifiers.erase(i)
	posts.erase(i)
	_clear_effects(i)
	_clear_barriers(i)
	alive_count -= 1
	sides.forget(i)
	_free.append(i)


## It has been there all along (a camp's garrison): no appearance.
func settle(i: int) -> void:
	appearing[i] = 0.0


## One step of an enemy that is coming into the world: it only turns to whoever is nearest (not a guard, which looks
## the way it was put). False while something carries it (the vines that pull it out of the ground).
func _emerge(i: int, dt: float, target_peer: int, target_pos: Vector3) -> bool:
	appearing[i] = maxf(appearing[i] - dt, 0.0)
	moved[i] = Vector3.ZERO
	carrier[i] = -1
	if hold_time[i] > 0.0:
		return false
	vel[i] = Vector3.ZERO
	if target_peer >= 0 and not posts.has(i):
		var to := target_pos - pos[i]
		if Vector2(to.x, to.z).length_squared() > 0.01:
			yaw[i] = atan2(-to.x, -to.z)
	return true


func clear() -> void:
	for i in size:
		if alive[i] == 1:
			kill(i)


## One step of the enemies: `dt` seconds for each. share: -1 all of them; else one of NetConst.ENEMY_TICK_EVERY shares
## (by slot), which the world takes a tick apart so that no tick steps them all. Every enemy still has one step of `dt`
## a round; what is done once a round goes with the first share, the path fields with the last.
func step(dt: float, share: int = -1) -> void:
	var first := share <= 0
	var shares := NetConst.ENEMY_TICK_EVERY
	if first:
		_step_count += 1
		_clock += dt
	_backs_step = -1  # some move now: the floor of their backs is built anew
	orders.fit(size)
	if first or kinds.rise.size() != defs.size():
		kinds.read(defs)
	_overlap = Dials.of("enemy_overlap")
	_stall_time = Dials.of("enemy_stall_time")
	_spire_over = Dials.of("enemy_spire_over")
	if first:
		_coarse = alive_count > horde_live
		_rebuild_grid()
		if _coarse:
			_shape_horde()
	var targets := [] if world.enemies_frozen else world.alive_player_targets()
	if share < 0 or share == shares - 1:
		nav.step(targets)
	var regen_heard := Hooks.has_handlers("heal.before")
	if first:
		hunt.look(targets)
		# Sides, hidden players or a hook: each one asks whom to go for, else it is the nearest player.
		_picking = sides.begin_step(targets, dt)
		tactics.step(targets, dt)
		mind.step(targets)
	var picking := _picking
	var level := world.level
	# With no tide nothing slows an enemy that water does not matter to: not worth two calls for each of them.
	var dry := level.tide == null
	var far2 := far * far
	_scout(maxi(share, 0), 1 if share < 0 else shares, targets)
	var known := findings.known
	var near_target := findings.target
	var near_sq := findings.far_sq
	# Those whose effects do nothing but grow older are left to the scouts too.
	var quiet := findings.quiet
	var older := findings.older
	var ageing := PackedInt32Array()
	var by_call := world.cores.changed
	# What is written for each of them, held here: through `orders` every write would be a call.
	var o := orders
	var o_gen := o.gen
	var o_flags := o.flags
	var o_every := o.every
	var o_peer := o.peer
	var o_dt := o.dt
	var o_desired := o.desired
	var o_facing := o.facing
	var o_at := o.at
	var o_max_top := o.max_top
	var o_pace := o.pace
	for i: int in range(maxi(share, 0), size, 1 if share < 0 else shares):
		if alive[i] == 0:
			continue
		if _step_count < _next_step[i]:  # deep in a horde: not its turn
			lod_dt[i] += dt
			moved[i] = Vector3.ZERO
			continue
		var p := pos[i]

		var best_peer := 0
		var best_d2 := INF
		var target_pos := Vector3.ZERO
		var scouted := known[i] == gen[i] + 1
		if scouted:
			var nearest_one := near_target[i]
			if nearest_one >= 0:
				best_d2 = near_sq[i]
				best_peer = targets[nearest_one][0]
				target_pos = targets[nearest_one][1]
		else:  # it has come, or been woken, since
			findings.way[i] = 0
			for t: Array in targets:
				var d2 := p.distance_squared_to(t[1])
				if d2 < best_d2:
					best_d2 = d2
					best_peer = t[0]
					target_pos = t[1]

		# A plain member of a horde goes by its rank in the crowd (_shape_horde). Whom it is after is the nearest
		# player, unless enemies pick their targets (EnemySides): only one that picked a player is of its horde.
		var goal := best_peer
		var goal_pos := target_pos
		var flat_sq := INF
		var member := false
		var every := 1
		if _coarse:
			if picking and not tactics.horde.is_empty() and not posts.has(i):
				goal = sides.target_of(i) if sides.side[i] == EnemySides.HOSTILE else 0
				if goal > 0:
					goal_pos = sides.target_position
			if goal > 0:
				flat_sq = Vector2(goal_pos.x - p.x, goal_pos.z - p.z).length_squared()
				member = tactics.horde.has(goal) and _plain[etype[i]] == 1 and sides.owner[i] == 0 and fx_mask[i] == 0 and elite[i] == 0 \
						and has_barrier[i] == 0 and tossed[i] == 0 and hold_time[i] <= 0.0 and shoved[i] <= 0.0 \
						and rooted[i] <= 0.0 and appearing[i] <= 0.0 and strike_wait[i] < 0.0 and hunt.flight[i] <= 0.0 \
						and (posts.is_empty() or not posts.has(i)) and not world.enemy_attacks.carriers.has(i) \
						and not world.enemy_roles.auras.has(i)
			var metres := mini(int(sqrt(flat_sq)), 63) if member else 255
			if metres != _rank[i]:
				_rerank(i, metres)
			if member and flat_sq >= _front_sq and flat_sq >= 4.0 * attack_range_of(i) * attack_range_of(i):
				every = _near_every if flat_sq < _near_sq else _deep_every
				if every > 1:
					_next_step[i] = _step_count + 1 + posmod(-(_step_count + 1 + i), every)  # each its own phase
		# One of a swarm with one mind (SwarmMind): beyond arm's reach of its player, the cheap step while nothing is
		# happening to it, and further off not every time.
		var swarm: SwarmMind.Swarm = null
		var cheap := false
		if not member and mind.of[i] >= 0:
			swarm = mind.swarms.get(mind.of[i])
		if swarm != null:
			if picking:
				goal = sides.target_of(i)
				if goal > 0:
					goal_pos = sides.target_position
			flat_sq = (goal_pos.x - p.x) * (goal_pos.x - p.x) + (goal_pos.z - p.z) * (goal_pos.z - p.z)
			cheap = goal > 0 and flat_sq >= mind.front_sq and fx_stun[i] == 0 and carrier[i] < 0 \
					and tossed[i] == 0 and hold_time[i] <= 0.0 and shoved[i] <= 0.0 and rooted[i] <= 0.0 and appearing[i] <= 0.0 \
					and strike_wait[i] < 0.0 and hunt.flight[i] <= 0.0 and not hunt.off_ground.has(goal)
			if cheap and flat_sq >= mind.tail_sq:
				every = mind.tail_every
				# By pairs of slots: the two shares of a step (odd and even slots) both thin out evenly.
				_next_step[i] = _step_count + 1 + posmod(-(_step_count + 1 + (i >> 1)), every)
		# Level of detail: far enemies update every LOD_EVERY ticks with the accumulated time
		# (riders every tick, so they keep up with what carries them).
		if not member and not cheap and best_d2 > far2 and carrier[i] < 0 and tossed[i] == 0 and (i + _step_count) % lod_every != 0:
			lod_dt[i] += dt
			moved[i] = Vector3.ZERO
			continue
		var start := p
		var edt := (dt + lod_dt[i]) * body_time[i]
		lod_dt[i] = 0.0
		if edt <= 0.0:
			moved[i] = Vector3.ZERO
			continue  # its time stands still
		var aged := false  # its effects and barriers have had this step
		if cheap:
			aged = true
			# What lies on it wears off on the way all the same.
			if fx_mask[i] != 0:
				if scouted and quiet[i] > edt and not by_call:
					ageing.append(i)
					older[i] = edt
				else:
					_step_effects(i, edt)
					if alive[i] == 0:
						continue
			if has_barrier[i] == 1:
				_step_barriers(i, edt)
			if _horde_step(i, defs[etype[i]], p, edt, goal, goal_pos, swarm):
				continue
		elif every > 1 and flat_sq >= _near_sq and _horde_step(i, defs[etype[i]], p, edt, goal, goal_pos):
			continue

		if fx_mask[i] != 0 and not aged:
			if scouted and quiet[i] > edt and not by_call:
				ageing.append(i)
				older[i] = edt
			else:
				_step_effects(i, edt)
				if alive[i] == 0:
					continue
		if has_barrier[i] == 1 and not aged:
			_step_barriers(i, edt)
		var stunned := fx_stun[i] == 1

		var def := defs[etype[i]]
		if regen[i] != 0.0:
			if regen_heard:
				var me := {"kind": "enemy", "id": i}
				world.ref_heal(me, regen[i] * edt, me, "regen")
			else:
				hp[i] = minf(hp[i] + regen[i] * edt, max_hp[i])
		if appearing[i] > 0.0 and _emerge(i, edt, best_peer, target_pos):
			continue

		if hold_time[i] > 0.0:
			_hang(i, edt)
			moved[i] = Vector3.ZERO  # nobody rides along
			continue
		if tossed[i] != 0:
			if tossed[i] == BLOWN:
				attack_cd[i] -= edt * fx_attack[i]  # it may strike as soon as it is up again
			_sail(i, def, edt)
			moved[i] = Vector3.ZERO
			continue
		var still := rooted[i] > 0.0
		if still:
			rooted[i] -= edt
		var desired := Vector3.ZERO
		var facing := Vector3.ZERO
		# Highest back a melee enemy near its target may climb (still in reach of it), and whether it is
		# right over its target out of reach: then it lets go of the pile and drops onto it.
		var max_top := INF
		var drop := false
		var way_up := EnemyHunt.Way.GO  # a climber after one up high: clinging beside it, or waiting below
		attack_cd[i] -= edt * fx_attack[i] * (1.0 if member else tactics.haste[i])
		# The attack under way strikes when its animation does; a stun interrupts it.
		if strike_wait[i] >= 0.0:
			if stunned:
				strike_wait[i] = -1.0
			else:
				strike_wait[i] -= edt
				if strike_wait[i] < 0.0:
					_strike(i, def, targets)
					if alive[i] == 0:
						continue
		var post: Variant = posts.get(i) if not posts.is_empty() else null
		if picking and post == null:
			best_peer = sides.target_of(i)
			if best_peer != 0:
				target_pos = sides.target_position
			elif not stunned and not still and sides.side[i] == EnemySides.PLAYERS:
				desired = sides.follow(i, def, p)
		if post != null:
			best_peer = 0
			if not stunned and not still:
				var home: Vector3 = post - p
				home.y = 0.0
				if home.length_squared() > 1.0:
					desired = home.normalized()

		if best_peer != 0 and not stunned and not still:
			var to := target_pos - p
			to.y = 0.0
			var dist := to.length()
			# An enemy as the target is reached at its skin, not at a player's width from its middle.
			if best_peer < 0:
				var short := maxf(dist - sides.extra_reach(best_peer), 0.0)
				to *= short / maxf(dist, 0.001)
				dist = short
			var own := false
			if def.behavior.is_valid():
				var life := gen[i]
				own = _behave(i, def, edt, best_peer, target_pos, dist, targets)
				if alive[i] == 0 or gen[i] != life:
					continue  # it did away with itself; its slot may be another's by now
			if own:
				if rooted[i] <= 0.0:
					desired = Vector3(_turn.direction.x, 0.0, _turn.direction.z).limit_length(1.0)
					facing = Vector3(_turn.facing.x, 0.0, _turn.facing.z)
			elif def.projectile != "":
				desired = _ranged(i, def, to, dist, best_peer, target_pos)
				facing = to
			else:
				var reach := attack_range_of(i)
				var reach_y := _reach_y(i)
				# Closing in also while out of reach above or below (on a pile): it walks off the edge.
				if dist > reach * 0.7 or absf(target_pos.y - p.y) >= reach_y:
					desired = to / maxf(dist, 0.001)
				if dist <= reach * 2.0:
					max_top = target_pos.y + reach_y
					drop = dist <= reach and p.y - target_pos.y >= reach_y
				if dist <= reach and absf(target_pos.y - p.y) < reach_y and attack_cd[i] <= 0.0 \
						and strike_wait[i] < 0.0 and (member or tactics.quiet[i] <= _clock):
					attack_cd[i] = def.attack_cooldown
					_begin_attack(i, def, best_peer, target_pos, targets)
					facing = to
			if alive[i] == 0:
				continue
			# Something in the way: round it with the swarm (flyers just close in and rise over it).
			# (_look, not called in the steps between two looks)
			if not own and (follow[i] == 1 if _step_count < look_at[i] else _look(i, def, p, target_pos, best_peer)):
				var way := to / maxf(dist, 0.001)
				if def.fly_height <= 0.0:
					way = nav.direction(etype[i], p, best_peer)
				if way != Vector3.ZERO:
					desired = way
					if strike_wait[i] < 0.0:
						facing = Vector3.ZERO
			# One of a swarm goes as its mind says; its bite, once ready and near enough, is its own.
			if swarm != null and not own:
				if follow[i] == 1:
					desired = mind.lane(i, desired)
				elif swarm.decision < SwarmMind.CIRCLE and attack_cd[i] > 0.0 and dist <= attack_range_of(i) * 1.3:
					# Between bites it gives way and sidles, as one that presses on its own does (EnemyTactics).
					desired = mind.bide(swarm, to, dist)
				elif _tries[i] != 2 and (attack_cd[i] > 0.0 or dist >= tactics.lunge[i]) \
						and (dist > attack_range_of(i) * 1.2 or swarm.decision >= SwarmMind.CIRCLE):
					desired = mind.way_of(swarm, i, p, to, dist)
					if SwarmMind.faces(swarm) and strike_wait[i] < 0.0:
						facing = to
					# Not getting closer because it was told to: that is not being lost (_stalled).
					if desired.dot(to) < 0.7 * dist:
						_since[i] = _clock
			# How it comes at them (EnemyTactics), unless it is finding its way round something.
			elif not own and not member and tactics.on[i] == 1 and follow[i] == 0 and _tries[i] != 2:
				if _step_count >= tactics.think_at[i]:
					var life := gen[i]
					tactics.think(i, def, p, best_peer, target_pos, dist, desired)
					if alive[i] == 0 or gen[i] != life:
						continue
				# With its bite ready and its prey this near, it goes straight in, whatever it was doing.
				if tactics.use[i] != 0 and (attack_cd[i] > 0.0 or dist >= tactics.lunge[i]):
					var m := tactics.mix[i]
					if m.x > 0.0 and dist < tactics.near[i]:
						m.x = 0.0
					var d := maxf(dist, 0.001)
					desired = Vector3((to.x * m.x - to.z * m.y) / d, 0.0, (to.z * m.x + to.x * m.y) / d)
					if tactics.use[i] == 2 and strike_wait[i] < 0.0:
						facing = to
			if not own and _tries[i] == 2 and desired != Vector3.ZERO:
				var aside := 1.0 if (i & 1) == 0 else -1.0
				desired = Vector3(-desired.z * aside, 0.0, desired.x * aside)
			# A climber after one it cannot walk to (EnemyHunt).
			if not own and def.climbs and def.projectile == "" \
					and (hunt.off_ground.has(best_peer) or p.y - target_pos.y >= MELEE_REACH_Y):
				way_up = hunt.plan(i, def, p, best_peer, target_pos, _reach_y(i))
				if way_up == EnemyHunt.Way.STRAIGHT:
					desired = to / maxf(dist, 0.001)
				elif way_up == EnemyHunt.Way.WAIT:
					_since[i] = _clock  # not lost: waiting
					max_top = -INF  # nor over the others
					if hunt.stays(p, desired, dist):
						desired = Vector3.ZERO
			# It does not walk after one that stands on its own back.
			if not own and target_pos.y > p.y + BACK_UNDER and dist < radius_of(i) + BackField.MERGE \
					and absf(target_pos.y - p.y - height_of(i)) < BACK_UNDER and _on_a_back(best_peer):
				desired = Vector3.ZERO

		if hunt.flight[i] > 0.0:  # in the air on its own way
			carrier[i] = -1
			hunt.fly(i, p, edt)
			moved[i] = pos[i] - start
			continue

		# The rest is done for all at once (EnemyMover).
		o.add(i)
		o_gen[i] = gen[i]
		o_flags[i] = (EnemyMover.STUNNED if stunned else 0) | (EnemyMover.STILL if stunned or still else 0) \
			| (EnemyMover.DROP if drop else 0) \
			| (EnemyMover.CLOSE if best_d2 < (CLOSE_SQ if swarm == null else MEMBER_CLOSE_SQ) else 0) \
			| (EnemyMover.CLING if way_up == EnemyHunt.Way.CLING else 0)
		o_every[i] = every
		o_peer[i] = best_peer
		o_dt[i] = edt
		o_desired[i] = desired
		o_facing[i] = facing
		o_at[i] = target_pos
		o_max_top[i] = max_top
		o_pace[i] = 1.0 if dry and def.water.is_empty() else pace_at(def, p)
		if way_up == EnemyHunt.Way.CLING:
			o.wall[i] = hunt.wall
	if not ageing.is_empty():
		ServerCores.detach(EnemyScout.written(self))
		for k in world.cores.hands():
			_scouts[k].take_ageing(ageing)
		world.cores.split(ageing.size(), func(from: int, to: int, hand: int) -> void: _scouts[hand].age(from, to))
	_move()


## Looks at the slots first, first + stride and so on before the step decides for them (findings).
func _scout(first: int, stride: int, targets: Array) -> void:
	findings.fit(size)
	_aims.clear()
	for t: Array in targets:
		_aims.append(t[1])
	var hands := world.cores.hands()
	while _scouts.size() < hands:
		_scouts.append(EnemyScout.new())
	for k in hands:
		_scouts[k].take(self, first, stride, _aims)
	world.cores.split(ceili((size - first) / float(stride)),
		func(from: int, to: int, hand: int) -> void: _scouts[hand].run(from, to))


## Moves all that were told where to go in this step (orders), on as many cores as the server has taken. They go in TURNS
## groups: those of a group all at once, by where the others were before, the next group by where that one got to. In a
## single group, everybody would step into the same gap.
func _move() -> void:
	var hands := world.cores.hands()
	while _movers.size() < hands:
		_movers.append(EnemyMover.new())
	ServerCores.detach(EnemyMover.written(self))
	for k in hands:
		_movers[k].take(self)
	for turn in orders.turns.size():
		var slots := orders.turns[turn]
		if slots.is_empty():
			continue
		var was := [pos.duplicate(), vel.duplicate(), carrier.duplicate(), moved.duplicate(), _stuck.duplicate(),
			pos.duplicate()]
		ServerCores.detach(was)
		for k in hands:
			_movers[k].take_turn(slots, turn + 1, was)
		world.cores.split(slots.size(), func(from: int, to: int, hand: int) -> void: _movers[hand].look_ahead(from, to))
		world.cores.split(slots.size(), func(from: int, to: int, hand: int) -> void: _movers[hand].run(from, to))
		for k in hands:
			for due: Array in _movers[k].dues:
				var j: int = due[0]
				_due_by[j] = due[1]
				_due_x[j] -= due[2]
				_due_z[j] -= due[3]
			for ask: Array in _movers[k].asked:
				nav.ask(ask[0], ask[1])
	orders.done()


## The shape of the hordes this step, from how far their members stood from their targets: the nearest horde_full take
## the full step every step, those behind them out to HORDE_NEAR share horde_near full steps a step, and the rest share
## horde_deep cheap ones. A small crowd is all front: it steps as any.
func _shape_horde() -> void:
	# LoadControl lowers the detail while the server is over its budget.
	var share := float(LOD_EVERY) / maxf(lod_every, LOD_EVERY)
	var full := maxi(int(horde_full * share), 1)
	var near := maxi(int(horde_near * share), 1)
	var deep := maxi(int(horde_deep * share), 1)
	var total := 0
	for n in _ranks:
		total += n
	var front := 0
	var in_front := 0
	while front < int(HORDE_NEAR) and (front < int(HORDE_FRONT) or in_front + _ranks[front] <= full):
		in_front += _ranks[front]
		front += 1
	var edge := front
	var between := 0
	while edge < int(HORDE_NEAR) and between + _ranks[edge] <= near * HORDE_NEAR_EVERY:
		between += _ranks[edge]
		edge += 1
	_front_sq = float(front * front)
	_near_sq = float(edge * edge)
	_near_every = clampi(ceili(between / float(near)), 1, HORDE_NEAR_EVERY)
	_deep_every = clampi(ceili((total - in_front - between) / float(deep)), 1, HORDE_DEEP_EVERY)


## The step of one deep in a horde: it presses straight on, or along the path field while the straight way is blocked,
## leans towards the freer side of the crowd and waits rather than walk into a full square metre. No bodies are looked at
## one by one. False, with nothing changed, where the ground under or ahead of it is not plain (a wall, a step, a box, or
## it is up on something): then it takes the full step.
func _horde_step(i: int, def: EnemyDef, p: Vector3, edt: float, peer: int, target_pos: Vector3,
		swarm: SwarmMind.Swarm = null) -> bool:
	var level := world.level
	if carrier[i] >= 0 or absf(p.y - level.height_at(p.x, p.z)) > 0.05:
		return false
	var to := Vector2(target_pos.x - p.x, target_pos.z - p.z)
	var dist := maxf(to.length(), 0.001)
	var way := to / dist
	if _step_count >= look_at[i]:
		look_at[i] = _step_count + (LOOK_EVERY if swarm != null and swarm.blocked else LOOK_EVERY * 3)
		follow[i] = 1 if nav.blocked(def, p, target_pos) else 0
	if follow[i] == 1:
		var round_it := nav.direction(etype[i], p, peer)
		if round_it != Vector3.ZERO:
			if swarm != null:
				round_it = mind.lane(i, round_it)
			way = Vector2(round_it.x, round_it.z)
	elif swarm != null:
		var own := mind.way_of(swarm, i, p, Vector3(to.x, 0.0, to.y), dist)
		way = Vector2(own.x, own.z)
	var w := _grid_w
	var cx := clampi(floori((p.x + _half) / CELL), 1, w - 2)
	var cz := clampi(floori((p.z + _half) / CELL), 1, w - 2)
	var c := cz * w + cx
	var here := _crowd[c]
	var lean := Vector2(_crowd[c - 1] - _crowd[c + 1], _crowd[c - w] - _crowd[c + w]) * HORDE_SPREAD
	if here > HORDE_CELL_CAP + 1:
		lean += Vector2.from_angle(i * 2.4)  # packed in: each its own way out
	var v := vel[i]
	var blend := clampf(edt * 8.0, 0.0, 1.0)
	var ground_pace := 1.0 if level.tide == null and def.water.is_empty() else pace_at(def, p)
	var steer := (way + lean).limit_length(1.0) * speed[i] * fx_speed[i] * ground_pace
	var hv := Vector2(v.x, v.z).lerp(steer, blend)
	var np := Vector3(p.x + hv.x * edt, p.y, p.z + hv.y * edt)
	var to_cell := clampi(floori((np.z + _half) / CELL), 1, w - 2) * w + clampi(floori((np.x + _half) / CELL), 1, w - 2)
	if to_cell != c and _crowd[to_cell] >= 1 + (to_cell & 1) and _crowd[to_cell] >= here - 1:
		# Full ahead: along the one axis that is not, else it waits its turn.
		var cell_x := c + (to_cell % w - cx)
		var cell_z := c + (to_cell / w - cz) * w
		if cell_x != c and _crowd[cell_x] < 1 + (cell_x & 1):
			np.z = p.z
			hv.y = 0.0
			to_cell = cell_x
		elif cell_z != c and _crowd[cell_z] < 1 + (cell_z & 1):
			np.x = p.x
			hv.x = 0.0
			to_cell = cell_z
		else:
			np = p
			hv = Vector2.ZERO
			to_cell = c
	# Out of the bodies it would sink into: not all of them are looked at, only the first two of the square it goes to (four
	# where that one is packed) and the first of the two beside it that it is nearest.
	var fx := np.x + _half
	var fz := np.z + _half
	var beside_x := to_cell + (1 if fx - floorf(fx) > 0.5 else -1)
	var beside_z := to_cell + (w if fz - floorf(fz) > 0.5 else -w)
	for square in 3:
		var j := _head[to_cell if square == 0 else (beside_x if square == 1 else beside_z)]
		var looks := 1 if square > 0 else (4 if _crowd[to_cell] > HORDE_CELL_CAP else 2)
		while j >= 0 and looks > 0:
			if j != i:
				looks -= 1
				var q := pos[j]
				var dx := np.x - q.x
				var dz := np.z - q.z
				var min_d := (_radius[i] + _radius[j]) * (1.0 - _overlap)
				var l2 := dx * dx + dz * dz
				if l2 < min_d * min_d:
					if l2 < 0.0001:  # on the very same spot: each its own way out
						dx = cos(i * 2.4) * 0.01
						dz = sin(i * 2.4) * 0.01
						l2 = 0.0001
					var l := sqrt(l2)
					var deep := minf((min_d - l) * 0.5, SET_BACK) / l
					np.x += dx * deep
					np.z += dz * deep
			j = _next[j]
	to_cell = clampi(floori((np.z + _half) / CELL), 1, w - 2) * w + clampi(floori((np.x + _half) / CELL), 1, w - 2)
	var h := level.height_at(np.x, np.z)
	if absf(h - p.y) > HORDE_FLAT or absf(level.height_at((p.x + np.x) * 0.5, (p.z + np.z) * 0.5) - p.y) > HORDE_FLAT:
		return false
	if to_cell != c:
		_crowd[c] -= 1
		_crowd[to_cell] += 1
	np.y = h
	pos[i] = np
	vel[i] = Vector3(hv.x, 0.0, hv.y)
	moved[i] = np - p
	attack_cd[i] -= edt * fx_attack[i] * tactics.haste[i]
	if regen[i] != 0.0:
		if Hooks.has_handlers("heal.before"):
			var me := {"kind": "enemy", "id": i}
			world.ref_heal(me, regen[i] * edt, me, "regen")
		else:
			hp[i] = minf(hp[i] + regen[i] * edt, max_hp[i])
	if swarm != null and SwarmMind.faces(swarm):
		yaw[i] = atan2(-to.x, -to.y)
	elif hv.length_squared() > 0.01:
		yaw[i] = atan2(-hv.x, -hv.y)
	return true


## Whether the player stands on an enemy's back, not on a ledge that happens to be as high.
func _on_a_back(peer: int) -> bool:
	var rider: Player = world.players.get(peer)
	return rider != null and bool(rider.motor.get("on_back", false))


## Whether feet at `p` are in water: the tide over them, or a pool or river.
func wet_at(p: Vector3) -> bool:
	var level := world.level
	return (level.tide != null and level.tide.depth_at(p) > WET_DEPTH) \
		or (level.is_water(p.x, p.z) and p.y < level.layout.water_at(p.x, p.z) - WET_DEPTH)


## Share of its speed an enemy of `def` keeps with its feet at `p`: what the tide leaves everyone, unless water matters
## to it (EnemyDef.water).
func pace_at(def: EnemyDef, p: Vector3) -> float:
	if def.water.is_empty():
		return 1.0 if def.tide_proof else world.level.ground_mult(p)
	return float(def.water.get("speed", 1.0)) if wet_at(p) else float(def.water.get("dry", 1.0))


## The mod's behaviour takes its turn (_turn holds what it decided). False: the game's own acts.
func _behave(i: int, def: EnemyDef, edt: float, peer: int, target_pos: Vector3, dist: float, targets: Array) -> bool:
	_turn.world = world
	_turn.enemy = i
	_turn.delta = edt
	_turn.target = peer
	_turn.target_position = target_pos
	_turn.distance = dist
	_turn.memory = memories[i]
	_turn.direction = Vector3.ZERO
	_turn.facing = Vector3.ZERO
	_turn._targets = targets
	var decided: Variant = def.behavior.call(_turn)
	return decided is bool and decided


## The way for enemy i to a player: straight, or round what is in the way (flyers rise over it).
func way_to(i: int, peer: int, target_pos: Vector3) -> Vector3:
	var def := defs[etype[i]]
	if def.fly_height <= 0.0 and _look(i, def, pos[i], target_pos, peer):
		var round_it := nav.direction(etype[i], pos[i], peer)
		if round_it != Vector3.ZERO:
			return round_it
	var to := target_pos - pos[i]
	return Vector3(to.x, 0.0, to.z).normalized()


## Starts the basic attack of enemy i on a player `dist` metres away if it is ready and in reach.
func try_attack(i: int, peer: int, target_pos: Vector3, dist: float, targets: Array) -> bool:
	var def := defs[etype[i]]
	if attack_cd[i] > 0.0 or strike_wait[i] >= 0.0 or rooted[i] > 0.0 or dist > attack_range_of(i):
		return false
	if def.projectile == "":
		if absf(target_pos.y - pos[i].y) >= _reach_y(i):
			return false
	else:
		var t: int = world.projectiles.type_of.get(def.projectile, -1)
		if t < 0:
			return false
		if _shot(center_of(i), target_pos, world.projectiles.defs[t], sides.size_of(peer)) == Vector3.ZERO:
			attack_cd[i] = NO_SHOT_RETRY
			return false
	attack_cd[i] = def.attack_cooldown
	_begin_attack(i, def, peer, target_pos, targets)
	return true


func ready_for(i: int, what: String) -> bool:
	return rooted[i] <= 0.0 and float(_ready_at[i].get(what, 0.0)) <= _clock


func cool_down(i: int, what: String, seconds: float) -> void:
	_ready_at[i][what] = _clock + seconds / maxf(fx_attack[i] * body_time[i], 0.01)


## Whether the straight way to the target is blocked, looked at anew every LOOK_EVERY steps.
func _look(i: int, def: EnemyDef, p: Vector3, target_pos: Vector3, peer: int) -> bool:
	if _step_count >= look_at[i]:
		# One of a swarm looks a third as often while none of it has found anything in the way.
		var swarm: SwarmMind.Swarm = mind.swarms.get(mind.of[i]) if mind.of[i] >= 0 else null
		look_at[i] = _step_count + (LOOK_EVERY * 3 if swarm != null and not swarm.blocked else LOOK_EVERY)
		# A climber on a wall keeps the way that took it there until it is off it: what is in the way of one at the foot
		# is not in the way of one half up, and going by each in turn it would climb up and down for ever.
		if not def.climbs or carrier[i] >= 0 or p.y <= world.level.height_at(p.x, p.z) + STEP_UP:
			var round_it := _in_the_way(i, def, p, target_pos, peer)
			if _stalled(i, def, p, target_pos):
				round_it = not round_it
			follow[i] = 1 if round_it else 0
	return follow[i] == 1


## Looked at with _look: whether enemy i, after a target it has not got closer to for a while, is to go the other way
## this time. One held up by another is waiting its turn, not lost.
func _stalled(i: int, def: EnemyDef, p: Vector3, target_pos: Vector3) -> bool:
	if def.projectile != "" or _stall_time <= 0.0:
		return false
	var d := p.distance_to(target_pos)
	if _stuck[i] == 1 or d < _best[i] - HEADWAY or d > _best[i] + LOST or d <= attack_range_of(i) + 1.0:
		_best[i] = d
		_since[i] = _clock
		_tries[i] = 0
	elif _clock - _since[i] >= _stall_time:
		_best[i] = d
		_since[i] = _clock
		_tries[i] = (_tries[i] + 1) % 3
	return _tries[i] == 1


## True if heading straight for the target would not do: an enemy in range has no line to shoot along, or a
## ground enemy cannot walk the straight way there.
func _in_the_way(i: int, def: EnemyDef, p: Vector3, target_pos: Vector3, peer: int) -> bool:
	if def.projectile != "" and Vector2(target_pos.x - p.x, target_pos.z - p.z).length() <= def.attack_range:
		return not _line_clear(center_of(i), target_pos + Vector3(0.0, 1.1 * sides.size_of(peer), 0.0))
	if def.fly_height > 0.0:
		return false
	# A scout has looked already, at the way to the nearest player.
	var found := findings.way[i] if i < findings.way.size() and not world.cores.changed else 0
	if found != 0 and _aims[findings.target[i]] == target_pos:
		return found == 2
	return nav.blocked(def, p, target_pos)


## Ranged AI: keeps its distance, circles the target and starts an attack when it has a shot; the
## projectile leaves when the attack strikes (_strike). Returns the wanted move direction (length up to ~1).
func _ranged(i: int, def: EnemyDef, to: Vector3, dist: float, peer: int, target_pos: Vector3) -> Vector3:
	var keep := def.preferred_range if def.preferred_range > 0.0 else def.attack_range * 0.7
	var dir := to / maxf(dist, 0.001)
	var desired := Vector3.ZERO
	if dist > keep + RANGE_SLACK:
		desired = dir
	elif dist < keep - RANGE_SLACK:
		desired = -dir
	# Circle the target; each enemy switches direction every few seconds.
	var side := 1.0 if (i + _step_count / STRAFE_SWITCH_TICKS) % 2 == 0 else -1.0
	desired += Vector3(-dir.z, 0.0, dir.x) * side * STRAFE
	if attack_cd[i] > 0.0 or dist > def.attack_range or strike_wait[i] >= 0.0 or tactics.quiet[i] > _clock:
		return desired
	var t: int = world.projectiles.type_of.get(def.projectile, -1)
	if t < 0:
		return desired
	# Checked from the centre: where the shot will leave from is only known once the enemy faces the target.
	if _shot(center_of(i), target_pos, world.projectiles.defs[t], sides.size_of(peer)) == Vector3.ZERO:
		# No shot from here: look again soon and close in.
		attack_cd[i] = NO_SHOT_RETRY
		return dir + desired * 0.5
	attack_cd[i] = def.attack_cooldown
	_begin_attack(i, def, peer, target_pos, [])
	return desired


## Launch velocity of a shot from `from` at a body standing at `target_pos`, Vector3.ZERO if there is none.
## Lobbed shots splash at the feet; straight ones go for the chest and need a clear line. size: the target's.
func _shot(from: Vector3, target_pos: Vector3, pdef: ProjectileDef, size: float) -> Vector3:
	var aim_at := target_pos + (Vector3(0.0, 0.1, 0.0) if pdef.gravity > 0.0 else Vector3(0.0, 1.1 * size, 0.0))
	var v := ProjectileMotion.aim(from, aim_at, pdef.speed, pdef.gravity * Dials.of("gravity"))
	if v == Vector3.ZERO or (pdef.gravity <= 0.0 and not _line_clear(from, aim_at)):
		return Vector3.ZERO
	return v


## Starts an attack: clients play it from now on, and it strikes after the type's delay
## (at once for a model without an attack socket).
func _begin_attack(i: int, def: EnemyDef, peer: int, target_pos: Vector3, targets: Array) -> void:
	attack_count[i] = (attack_count[i] + 1) % 256
	strike_peer[i] = peer
	strike_at[i] = target_pos
	strike_wait[i] = _strike_delay[etype[i]]
	if strike_wait[i] <= 0.0:
		strike_wait[i] = -1.0
		_strike(i, def, targets)


## The moment an attack lands: a melee hit on its target if still in reach, or the projectile leaving the
## socket towards where the target is now (where it was last seen if it is gone).
func _strike(i: int, def: EnemyDef, targets: Array) -> void:
	var peer := strike_peer[i]
	var target_pos := strike_at[i]
	var found := false
	for t: Array in targets:
		if t[0] == peer:
			target_pos = t[1]
			found = true
			break
	var p := pos[i]
	var me := {"kind": "enemy", "id": i}
	# A target that is an enemy or an entity is not among the players' places.
	if peer < 0 and sides.body(peer).kind != "none":
		target_pos = world.entities.info(Entities.id_of(peer)).position if peer <= -Entities.REF_BASE \
			else pos[sides.slot_of(peer)]
		found = true
	if def.projectile == "":
		var flat := Vector2(target_pos.x - p.x, target_pos.z - p.z)
		if found and flat.length() <= attack_range_of(i) + MELEE_SLACK + sides.extra_reach(peer) \
				and absf(target_pos.y - p.y) < _reach_y(i):
			Combat.deal(world, me, sides.body(peer), def.damage, "physical")
		return
	var t: int = world.projectiles.type_of.get(def.projectile, -1)
	if t < 0:
		return
	var offset := _strike_offset[etype[i]]
	var muzzle := center_of(i) if is_nan(offset.x) else p + Basis(Vector3.UP, yaw[i]) * offset * body_scale[i]
	var v := _shot(muzzle, target_pos, world.projectiles.defs[t], sides.size_of(peer))
	if v == Vector3.ZERO:
		return
	if def.spread > 0.0:
		var rng := world.rng
		var s := deg_to_rad(def.spread)
		var side := Vector3(v.z, 0.0, -v.x).normalized()
		v = v.rotated(Vector3.UP, rng.randf_range(-s, s))
		if side != Vector3.ZERO:
			v = v.rotated(side, rng.randf_range(-s, s) * 0.5)
	world.projectiles.spawn(def.projectile, me, muzzle, v, def.damage)


## Nothing of the level between the two points (sampled every metre).
func _line_clear(a: Vector3, b: Vector3) -> bool:
	var n := ceili(a.distance_to(b))
	var level := world.level
	for k in range(1, n):
		var q := a.lerp(b, float(k) / n)
		if level.height_at(q.x, q.z) > q.y or (not level.roofs.is_empty() and level.in_roof(q)):
			return false
	return true


func add_effect(i: int, e: int, time: float, stacks: int, power: float, source: int) -> void:
	wake(i)
	var def := Effects.defs()[e]
	var k := i * _fx_n + e
	var bit := 1 << e
	if fx_mask[i] & bit == 0:
		if def.hurts() and fx_dot_timer[i] <= 0.0:
			fx_dot_timer[i] = Effects.TICK
		fx_mask[i] |= bit
		fx_stacks[k] = 0
		fx_power[k] = 0.0
		fx_time[k] = 0.0
	var added := mini(stacks, def.max_stacks - fx_stacks[k])
	fx_stacks[k] += added
	# Power is the sum over stacks; at the cap a stronger application still counts.
	fx_power[k] += power * added
	fx_power[k] = maxf(fx_power[k], power * fx_stacks[k])
	fx_time[k] = maxf(fx_time[k], time)
	fx_source[k] = source
	_refresh_effects(i)
	if added > 0 and not def.stats.is_empty():
		restat(i)


func effect_stacks(i: int, e: int) -> int:
	return fx_stacks[i * _fx_n + e] if fx_mask[i] & (1 << e) != 0 else 0


func _clear_effects(i: int) -> void:
	fx_mask[i] = 0
	fx_speed[i] = 1.0
	fx_attack[i] = 1.0
	fx_armor[i] = 0.0
	fx_resist[i] = 0.0
	fx_magic_resist[i] = 0.0
	fx_stun[i] = 0
	fx_dot_timer[i] = 0.0


func _step_effects(i: int, dt: float) -> void:
	fx_dot_timer[i] -= dt
	var tick := fx_dot_timer[i] <= 0.0
	if tick:
		fx_dot_timer[i] += Effects.TICK
	var effect_defs := Effects.defs()
	var changed := false
	var stale := false
	var mask := fx_mask[i]
	var generation := gen[i]
	for e in _fx_n:
		if mask & (1 << e) == 0:
			continue
		var k := i * _fx_n + e
		if tick and effect_defs[e].hurts():
			Effects.tick_damage(world, fx_source[k], {"kind": "enemy", "id": i}, e, fx_stacks[k], fx_power[k], Effects.TICK)
			if alive[i] == 0 or gen[i] != generation:
				return
		fx_time[k] -= dt
		if fx_time[k] <= 0.0:
			fx_mask[i] &= ~(1 << e)
			changed = true
			stale = stale or not effect_defs[e].stats.is_empty()
			Effects.expired(world, {"kind": "enemy", "id": i}, e)
	if changed:
		_refresh_effects(i)
	if stale and alive[i] == 1 and gen[i] == generation:
		restat(i)


func _refresh_effects(i: int) -> void:
	var effect_defs := Effects.defs()
	var move := 0.0
	var attack := 0.0
	var armor := 0.0
	var resist := 0.0
	var magic_resist := 0.0
	var stun := 0
	for e in _fx_n:
		if fx_mask[i] & (1 << e) == 0:
			continue
		var def := effect_defs[e]
		var n := fx_stacks[i * _fx_n + e]
		move += def.move_speed_pct * n
		attack += def.attack_speed_pct * n
		armor += def.armor * n
		resist += def.physical_resist * fx_power[i * _fx_n + e]
		magic_resist += def.magic_resist * fx_power[i * _fx_n + e]
		if def.stuns:
			stun = 1
	fx_speed[i] = clampf(1.0 + move / 100.0, 0.1, 3.0)
	# The attack speed stat (items) and effects add up, as for players.
	attack += float(stats[i].get("attack_speed_pct", 0.0))
	fx_attack[i] = 0.0 if stun == 1 else clampf(1.0 + attack / 100.0, 0.1, Player.MAX_ATTACK_SPEED)
	fx_armor[i] = armor
	fx_resist[i] = resist
	fx_magic_resist[i] = magic_resist
	fx_stun[i] = stun


func add_barrier(i: int, k: int, amount: float, duration: float) -> void:
	barrier[i * 3 + k] += amount
	barrier_time[i * 3 + k] = maxf(barrier_time[i * 3 + k], duration)
	has_barrier[i] = 1
	wake(i)


## Takes `amount` out of enemy i's pools in `order`; returns how much they soaked up.
func absorb_barrier(i: int, order: Array[int], amount: float) -> float:
	if has_barrier[i] == 0:
		return 0.0
	var left := amount
	for k in order:
		var take := minf(barrier[i * 3 + k], left)
		barrier[i * 3 + k] -= take
		left -= take
	return amount - left


func barriers_of(i: int) -> Array[float]:
	return [barrier[i * 3], barrier[i * 3 + 1], barrier[i * 3 + 2]]


func _clear_barriers(i: int) -> void:
	has_barrier[i] = 0
	for k in 3:
		barrier[i * 3 + k] = 0.0
		barrier_time[i * 3 + k] = 0.0


func _step_barriers(i: int, dt: float) -> void:
	var left := 0
	for k in 3:
		var j := i * 3 + k
		if barrier[j] <= 0.0:
			continue
		barrier_time[j] -= dt
		if barrier_time[j] <= 0.0:
			barrier[j] = 0.0
		else:
			left = 1
	has_barrier[i] = left


## Status effects of the enemies for clients, by slot: u16 slot, u8 generation, u8 index of the effect that
## tints (EFFECT_FLAMES is added when any of the enemy's effects burns), u8 how many effects it is under and
## for each u8 effect index, u8 stacks.
func encode_effects() -> PackedByteArray:
	var b := PackedByteArray()
	for r in _effect_records():
		b.append_array(r)
	return b


func _effect_records() -> Array[PackedByteArray]:
	var out: Array[PackedByteArray] = []
	var effect_defs := Effects.defs()
	var burning := 0
	for e in effect_defs.size():
		if effect_defs[e].flames:
			burning |= 1 << e
	for i in size:
		var mask := fx_mask[i]
		if mask == 0 or alive[i] == 0:
			continue
		var best := -1
		var r := PackedByteArray([0, 0, gen[i], 0, 0])
		r.encode_u16(0, i)
		for e in _fx_n:
			if mask & (1 << e) == 0:
				continue
			r.append(e)
			r.append(fx_stacks[i * _fx_n + e])
			if best < 0 or effect_defs[e].priority > effect_defs[best].priority:
				best = e
		r[3] = best | (EFFECT_FLAMES if mask & burning else 0)
		r[4] = (r.size() - EFFECT_HEADER) >> 1
		out.append(r)
	return out


## encode_effects() as events small enough for a packet each: ["efx", records, from slot, to slot]; a client
## replaces the effects of the slots in that range, so one lost packet keeps only its own range stale.
func effect_events() -> Array:
	var out: Array = []
	var from := 0
	var b := PackedByteArray()
	for r in _effect_records():
		if b.size() + r.size() > EFFECT_EVENT_BYTES:
			var to := r.decode_u16(0)
			out.append(["efx", b, from, to])
			from = to
			b = PackedByteArray()
		b.append_array(r)
	out.append(["efx", b, from, MAX_SLOT])
	return out


## What effect_events() would tell that is news: ["efx", records, 0, 0] events, which replace the slots of their records
## only; a record without effects clears its slot. Told: whoever's effects changed since the last call and, every call, a
## further part of all the others, for lost packets and newcomers.
func effect_changes() -> Array:
	var out: Array = []
	var b := PackedByteArray()
	var now := {}  # slot -> record
	for r in _effect_records():
		now[r.decode_u16(0)] = r
	_effect_turn = (_effect_turn + 1) % EFFECT_ROUND
	if _told_effects.size() < size:
		_told_effects.resize(size)
	for i in size:
		if alive[i] == 0:
			_told_effects[i] = 0
			continue
		var r: Variant = now.get(i)
		var key := 0 if r == null else hash(r)
		if _told_effects[i] == key and i % EFFECT_ROUND != _effect_turn:
			continue
		_told_effects[i] = key
		if r == null:
			r = PackedByteArray([0, 0, gen[i], 0, 0])
			r.encode_u16(0, i)
		if b.size() + r.size() > EFFECT_EVENT_BYTES:
			out.append(["efx", b, 0, 0])
			b = PackedByteArray()
		b.append_array(r)
	if not b.is_empty():
		out.append(["efx", b, 0, 0])
	return out


## The full health of enemies for clients, whose snapshots carry only the share left: ["ehp", records] with
## u16 slot, u8 generation, u32 health each. Whoever is new or changed, and every call a further part of the rest,
## for lost packets and newcomers.
func health_events() -> Array:
	var out: Array = []
	var b := PackedByteArray()
	_health_turn = (_health_turn + 1) % HEALTH_ROUND
	for i in size:
		if alive[i] == 0 or (_told_health[i] == max_hp[i] and i % HEALTH_ROUND != _health_turn):
			continue
		_told_health[i] = max_hp[i]
		var o := b.size()
		b.resize(o + HEALTH_RECORD)
		b.encode_u16(o, i)
		b[o + 2] = gen[i]
		b.encode_u32(o + 3, clampi(roundi(max_hp[i]), 1, 0xFFFFFFFF))
		if b.size() + HEALTH_RECORD > EFFECT_EVENT_BYTES:
			out.append(["ehp", b])
			b = PackedByteArray()
	if not b.is_empty():
		out.append(["ehp", b])
	return out


## Enemies' backs as one floor (BackField), where the enemies are now: built once a step when first asked for.
## Players stand on backs_near.
func backs() -> BackField:
	if _backs_step != _step_count:
		_backs_step = _step_count
		_backs.clear()
		for i in size:
			if alive[i] == 1 and appearing[i] <= 0.0:
				_backs.add(pos[i], radius_of(i), height_of(i), vel[i])
	return _backs


## The backs round a player at `at`, each where `peer`'s player sees it and moving as he sees it move, so that what
## he lands on in his own picture is there. Gathered anew at each call, from the grid: only what is near.
func backs_near(at: Vector3, peer: int) -> BackField:
	_near.clear()
	var seen: bool = world.lag_comp != null and world.lag_comp.look(peer)
	var span := ceili((BACK_MARGIN + BACK_WIDE) / CELL)
	var cx := clampi(floori((at.x + _half) / CELL), 0, _grid_w - 1)
	var cz := clampi(floori((at.z + _half) / CELL), 0, _grid_w - 1)
	for z in range(maxi(cz - span, 0), mini(cz + span + 1, _grid_w)):
		for x in range(maxi(cx - span, 0), mini(cx + span + 1, _grid_w)):
			var j := _head[z * _grid_w + x]
			while j >= 0:  # as of this step's start: one gone since is passed over in _add_near
				if _radius[j] <= BACK_WIDE:
					_add_near(j, at, seen)
				j = _next[j]
	for j in _giants:
		_add_near(j, at, seen)
	return _near


func _add_near(j: int, at: Vector3, seen: bool) -> void:
	if alive[j] == 0:
		return
	var reach := _radius[j] + BACK_MARGIN
	var p := pos[j]
	if Vector2(p.x - at.x, p.z - at.z).length_squared() > reach * reach:
		return
	var v := vel[j]
	if seen:
		p = world.lag_comp.seen_at(j)
		if p == LagCompensation.UNSEEN:
			return
		v = world.lag_comp.seen_velocity(j)
	_near.add(p, radius_of(j), height_of(j), v)


func center_of(i: int) -> Vector3:
	return pos[i] + Vector3(0.0, height_of(i) * 0.5, 0.0)


## Where a blow or a shot at the height `y` meets the body of enemy i: the point of its axis nearest to it (EnemyBody).
func core_at(i: int, y: float) -> Vector3:
	return EnemyBody.core(pos[i], height_of(i), radius_of(i), y)


## Nearest enemy hit by a ray: [index, distance] or [].
## seen: where a player sees each slot (LagCompensation.seen_by), empty for where the enemies are.
## wide: with nobody right on the ray, one it passes this close to (metres from the body) is hit too.
## Like in_cone() and nearest(), it passes over the allies of the players unless friendly fire is on; with teams, over
## those of the team whose player's ability runs.
func raycast(origin: Vector3, dir: Vector3, max_dist: float, seen := PackedVector3Array(), wide := 0.0) -> Array:
	var direct := _raycast(origin, dir, max_dist, seen, 0.0)
	return direct if wide <= 0.0 or not direct.is_empty() else _raycast(origin, dir, max_dist, seen, wide)


func _raycast(origin: Vector3, dir: Vector3, max_dist: float, seen: PackedVector3Array, wide: float) -> Array:
	var best := -1
	var best_t := max_dist
	var spare := sides.sparing()
	for i in size:
		if alive[i] == 0 or (spare and sides.side[i] == EnemySides.PLAYERS and sides.spared(i)):
			continue
		if not seen.is_empty() and seen[i] == LagCompensation.UNSEEN:
			continue
		var t := EnemyBody.along(origin, dir, best_t, pos[i] if seen.is_empty() else seen[i], height_of(i), radius_of(i), wide)
		if t >= 0.0:
			best = i
			best_t = t
	return [] if best < 0 else [best, best_t]


## Who enemy i fights for: "" against the players, "players" with them, anything else a faction of its own that is
## hostile to all the rest. owner_ref: the body it belongs to, {} for none; an ally with an owner follows it, and its
## kills count for the owner. False: no such enemy, a boss, or no room for one more ally (rule "ally_max").
func set_side(i: int, side: String, owner_ref: Dictionary = {}) -> bool:
	return sides.set_side(i, side, owner_ref)


func side_of(i: int) -> String:
	return sides.side_of(i)


## The body enemy i belongs to, {"kind": "none"} for none.
func owner_of(i: int) -> Dictionary:
	return sides.owner_of(i)


## Whether the players' attacks pass over enemy i: an ally, with friendly fire off.
func spared(i: int) -> bool:
	return sides.spared(i)


## Living enemies that are not allies of the players: what the director's limit counts.
func hostile_count() -> int:
	return alive_count - sides.allies


## Shoves an enemy (m/s): it slides about an eighth of that in metres before its own steering has it back.
## Heavy bodies hardly budge (EnemyShoves.mass_of), bosses not at all, and what resists control resists this too.
func knock(i: int, push: Vector3) -> void:
	if alive[i] == 0 or appearing[i] > 0.0:
		return
	var share := shoves.give(i)
	if share <= 0.0:
		return
	shoved[i] = SHOVED_TIME
	vel[i] += Vector3(push.x, 0.0, push.z) * share
	wake(i)


## EnemyShoves': a blow lifts enemy i off its feet with this velocity.
func launch_blown(i: int, v: Vector3) -> void:
	_launch(i, v, BLOWN)


## Whether enemy i can be carried off at all: a boss is too big, and what nothing controls (a nest, a beacon) stands
## where it was built.
func movable(i: int) -> bool:
	return defs[etype[i]].boss.is_empty() and float(stats[i]["control_resist"]) < 100.0


## The clock of the enemies' cooldowns, seconds.
func clock() -> float:
	return _clock


## Lifts an enemy off the ground and holds it there for so many seconds: its feet are drawn to `at` within the first
## `pull` of them. It neither moves nor attacks until it is let go and falls. Not for what cannot be moved: false.
func hold(i: int, at: Vector3, seconds: float, pull: float = 0.0) -> bool:
	return appearing[i] <= 0.0 and pull_out(i, at, seconds, pull)


## hold() for what is still coming into the world too: the vines that pull it out of the ground.
func pull_out(i: int, at: Vector3, seconds: float, pull: float = 0.0) -> bool:
	if alive[i] == 0 or not movable(i):
		return false
	hold_time[i] = seconds
	hold_at[i] = at
	hold_pull[i] = pull
	tossed[i] = 0
	hunt.flight[i] = 0.0  # caught out of its leap
	strike_wait[i] = -1.0
	carrier[i] = -1
	shoved[i] = 0.0
	vel[i] = Vector3.ZERO
	wake(i)
	return true


func _hang(i: int, dt: float) -> void:
	pos[i] = pos[i].lerp(hold_at[i], minf(1.0, dt / maxf(hold_pull[i], dt)))
	hold_pull[i] = maxf(hold_pull[i] - dt, 0.0)
	hold_time[i] -= dt


## Flings an enemy off its feet (m/s) without hurting it: it flies, falls, and takes a moment to get up. Wide bodies and
## those that resist control fly less far. Not for bosses, nor one held in the air: false.
func toss(i: int, push: Vector3) -> bool:
	if alive[i] == 0 or appearing[i] > 0.0 or hold_time[i] > 0.0 or tossed[i] == THROWN or not defs[etype[i]].boss.is_empty():
		return false
	push *= Dials.of("knockback") * minf(1.0, TOSS_RADIUS / maxf(radius_of(i), 0.1)) \
		* (1.0 - clampf(float(stats[i]["control_resist"]) / 100.0, 0.0, 1.0))
	if push.length_squared() < 1.0:
		return false
	_launch(i, push, TOSSED)
	return true


## Throws an enemy, whatever its weight, so that its feet come down at `at` in so many seconds. Lets go of one that was
## held. Not for what cannot be moved: false.
func throw_at(i: int, at: Vector3, seconds: float) -> bool:
	if alive[i] == 0 or appearing[i] > 0.0 or seconds <= 0.0 or not movable(i):
		return false
	at.y += defs[etype[i]].fly_height
	var way := at - pos[i]
	hold_time[i] = 0.0
	hold_at[i] = at
	hold_pull[i] = seconds
	_launch(i, way / seconds + Vector3(0.0, 0.5 * GRAVITY * Dials.of("gravity") * seconds, 0.0), THROWN)
	yaw[i] = atan2(-way.x, -way.z)
	return true


func _launch(i: int, v: Vector3, how: int) -> void:
	wake(i)
	tossed[i] = how
	hunt.flight[i] = 0.0
	vel[i] = v
	strike_wait[i] = -1.0
	carrier[i] = -1
	shoved[i] = 0.0


## One step of a flight begun by _launch().
func _sail(i: int, def: EnemyDef, dt: float) -> void:
	var level := world.level
	var p := pos[i]
	var v := vel[i]
	var pull := GRAVITY * Dials.of("gravity")
	var np := p + v * dt - Vector3(0.0, 0.5 * pull * dt * dt, 0.0)
	v.y -= pull * dt
	np.x = clampf(np.x, -_half + 1.0, _half - 1.0)
	np.z = clampf(np.z, -_half + 1.0, _half - 1.0)
	var ground := level.height_at(np.x, np.z)
	if tossed[i] != THROWN and ground > maxf(np.y, p.y) + STEP_UP:
		if tossed[i] == BLOWN:
			shoves.walled(i, Vector2(v.x, v.z).length())
			if alive[i] == 0:
				return
		np.x = p.x
		np.z = p.z
		v.x = 0.0
		v.z = 0.0
		ground = level.height_at(p.x, p.z)
	var landed := v.y <= 0.0 and np.y <= ground + def.fly_height
	if tossed[i] == THROWN:
		hold_pull[i] -= dt
		landed = hold_pull[i] <= 0.001
		if landed:
			np = hold_at[i]
	elif landed:
		np.y = ground + def.fly_height
	var blown := tossed[i] == BLOWN
	if landed:
		v = Vector3(v.x, 0.0, v.z) * TOSS_SLIDE
		tossed[i] = 0
		shoved[i] = SHOVED_TIME
		rooted[i] = maxf(rooted[i], EnemyShoves.LAND_STAGGER if blown else TOSS_STAGGER)
	pos[i] = np
	vel[i] = v
	if blown:
		shoves.flying(i, np)
		if landed:
			shoves.landed(i, np)


## Living enemies whose slot stood within `radius` of `p` (flat) when the step began, by the grid: a cheap way to
## the few near a point in a crowd. Those spawned since are not among them.
func near_slots(p: Vector3, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var span := ceili(radius / CELL)
	var cx := clampi(floori((p.x + _half) / CELL), 0, _grid_w - 1)
	var cz := clampi(floori((p.z + _half) / CELL), 0, _grid_w - 1)
	var r2 := radius * radius
	for z in range(maxi(cz - span, 0), mini(cz + span + 1, _grid_w)):
		for x in range(maxi(cx - span, 0), mini(cx + span + 1, _grid_w)):
			var j := _head[z * _grid_w + x]
			while j >= 0:
				if alive[j] == 1 and pos[j].distance_squared_to(p) <= r2:
					out.append(j)
				j = _next[j]
	return out


## seen: as in raycast().
func in_cone(origin: Vector3, forward: Vector3, reach: float, cos_half_angle: float,
		seen := PackedVector3Array()) -> Array[int]:
	var out: Array[int] = []
	var flat := Vector3(forward.x, 0.0, forward.z).normalized()
	var spare := sides.sparing()
	for i in size:
		if alive[i] == 0 or (spare and sides.side[i] == EnemySides.PLAYERS and sides.spared(i)):
			continue
		if not seen.is_empty() and seen[i] == LagCompensation.UNSEEN:
			continue
		var d := EnemyBody.core(pos[i] if seen.is_empty() else seen[i], height_of(i), radius_of(i), origin.y) - origin
		var dist := d.length()
		if dist > reach + radius_of(i):
			continue
		var df := Vector3(d.x, 0.0, d.z)
		if dist < 0.8 or df.normalized().dot(flat) >= cos_half_angle:
			out.append(i)
	return out


## Up to `count` living enemies nearest to `p` within `radius`, excluding `exclude`. The allies of the players are
## left out unless friendly fire is on or `with_allies` asks for them.
func nearest(p: Vector3, radius: float, count: int, exclude: Array = [], with_allies := false) -> Array[int]:
	var found: Array = []
	var spare := not with_allies and sides.sparing()
	for i in size:
		if alive[i] == 0 or i in exclude or (spare and sides.side[i] == EnemySides.PLAYERS and sides.spared(i)):
			continue
		var d2 := pos[i].distance_squared_to(p)
		if d2 <= radius * radius:
			found.append([d2, i])
	found.sort()  # by distance, then by slot: no script call for every pair, which a horde paid for
	var out: Array[int] = []
	for k in mini(count, found.size()):
		out.append(found[k][1])
	return out


func _rebuild_grid() -> void:
	_head.fill(-1)
	# The cheap step (hordes, swarms) goes by how full each square is.
	var crowds := _coarse or not mind.swarms.is_empty()
	if crowds:
		_crowd.fill(0)
	if _next.size() < size:
		_next.resize(size)
	_widest = 0.0
	max_radius = 0.0
	_giants.clear()
	for t in defs.size():
		var def := defs[t]
		_leaps[t] = 1 if def.jump_height > 0.0 or def.hop > 0.0 else 0
		_plain[t] = 1 if def.projectile == "" and def.fly_height <= 0.0 and def.boss.is_empty() and not def.behavior.is_valid() \
				else 0
	var side := _grid_w
	for i in size:
		if alive[i] == 0:
			continue
		var radius := _radius[i]
		if tossed[i] != 0 or hold_time[i] > 0.0 or hunt.flight[i] > 0.0 or (_leaps[etype[i]] == 1 and vel[i].y != 0.0):
			_weight[i] = -1.0  # in the air on its own way: in nobody's
		else:
			_weight[i] = UNMOVABLE if rooted[i] > 0.0 or appearing[i] > 0.0 else _mass[i]
		max_radius = maxf(max_radius, radius)
		if radius > BACK_WIDE:
			_giants.append(i)
		if body_scale[i] > 1.0:
			_widest = maxf(_widest, radius)
		var p := pos[i]  # _cell, written out: a call for every enemy every step adds up
		var c := clampi(floori((p.z + _half) / CELL), 0, side - 1) * side + clampi(floori((p.x + _half) / CELL), 0, side - 1)
		_next[i] = _head[c]
		_head[c] = i
		if crowds and _weight[i] >= 0.0:
			_crowd[c] += 1


func _cell(p: Vector3) -> int:
	var cx := clampi(floori((p.x + _half) / CELL), 0, _grid_w - 1)
	var cz := clampi(floori((p.z + _half) / CELL), 0, _grid_w - 1)
	return cz * _grid_w + cx


