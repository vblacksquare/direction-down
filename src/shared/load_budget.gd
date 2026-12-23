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


## True once this frame has been worked on long enough, with `limit` milliseconds of it (work_ms by default).
static func spent(limit: float = -1.0) -> bool:
	if not _watched:
		_watched = true
		_began = Time.get_ticks_usec()
		(Engine.get_main_loop() as SceneTree).process_frame.connect(func() -> void: _began = Time.get_ticks_usec())
	return Time.get_ticks_usec() - _began >= (work_ms if limit < 0.0 else limit) * 1000.0
