class_name LoadBudget
extends RefCounted
## How long the main thread may work on a loading in one frame, so that the loading screen goes on moving. Everybody
## who spreads work over frames on a client asks here (Level.build, LevelTextures, MatchPrep, EffectWarmup, World), so
## that together they keep to it. None of them waits for it for ever: whatever else a frame holds, each gets on.

## Milliseconds of a frame a client may spend on a loading. A mod may change it (client.loading: `work_ms`).
const DEFAULT_MS := 6.0

static var work_ms := DEFAULT_MS
static var _began := 0
static var _watched := false


## How many worker threads one piece of a level's arithmetic may take (WorkerThreadPool's tasks_needed; -1: all).
## A client and the server the game started for it build the same level at the same moment, and each has a main
## thread that must not wait for a core: the plan on the loading screen stands still when it does. GDScript on many
## threads mostly waits for its own locks, so half of them is no slower. A dedicated server takes them all.
static func workers() -> int:
	if Net.has_arg("server") and not Net.has_arg("local"):
		return -1
	return maxi(1, OS.get_processor_count() / 2 - 1)


## True once this frame has been worked on long enough, with `limit` milliseconds of it (work_ms by default).
static func spent(limit: float = -1.0) -> bool:
	if not _watched:
		_watched = true
		_began = Time.get_ticks_usec()
		(Engine.get_main_loop() as SceneTree).process_frame.connect(func() -> void: _began = Time.get_ticks_usec())
	return Time.get_ticks_usec() - _began >= (work_ms if limit < 0.0 else limit) * 1000.0
