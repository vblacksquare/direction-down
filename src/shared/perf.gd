class_name Perf
## Lightweight section timer for benchmarks. Enabled with --perf; prints a summary every few seconds.
##
##   var t := Perf.begin()
##   ...work...
##   Perf.end("enemies.step", t)

const REPORT_EVERY := 5.0

static var enabled := false
## name -> [total_usec, max_usec, count]
static var _sections: Dictionary = {}
## name -> [sum, max, count] for arbitrary values (bytes, counts)
static var _values: Dictionary = {}
static var _last_report := 0.0
## A test measures the loading (tools/tests/loading_gaps.gd): the steps of it are noted down.
static var tracing := false
## [usec, the work that begins then; "" when the main thread lets a frame go]
static var steps: Array = []
## While tracing: the files read since take_reads, [path, whether on the main thread].
static var _reads: Array = []
static var _reads_lock := Mutex.new()


static func step(name: String = "") -> void:
	if tracing:
		steps.append([Time.get_ticks_usec(), name])


## A mesh is about to be read back from the graphics card, which on the main thread is a long frame if it is a big one
## (tools/tests/perf/journey.gd counts them). The step under way goes on after it.
static func read_back(what: String) -> void:
	if tracing and OS.get_thread_caller_id() == OS.get_main_thread_id():
		var going: String = steps[-1][1] if not steps.is_empty() else ""
		var now := Time.get_ticks_usec()
		steps.append([now, "read back: " + what])
		steps.append([now, going])


## A file is about to be read from disk: said by who reads one that load() does not, and by tools/tests/lib/load_spy.gd.
static func read(path: String) -> void:
	if not tracing:
		return
	_reads_lock.lock()
	_reads.append([path, OS.get_thread_caller_id() == OS.get_main_thread_id()])
	_reads_lock.unlock()


static func take_reads() -> Array:
	_reads_lock.lock()
	var out := _reads
	_reads = []
	_reads_lock.unlock()
	return out


static func begin() -> int:
	return Time.get_ticks_usec() if enabled else 0


static func end(section: String, started: int) -> void:
	if not enabled:
		return
	var dt := Time.get_ticks_usec() - started
	var s: Array = _sections.get(section, [0, 0, 0])
	s[0] += dt
	s[1] = maxi(s[1], dt)
	s[2] += 1
	_sections[section] = s


static func value(name: String, v: float) -> void:
	if not enabled:
		return
	var s: Array = _values.get(name, [0.0, 0.0, 0])
	s[0] += v
	s[1] = maxf(s[1], v)
	s[2] += 1
	_values[name] = s


## Prints and resets once per REPORT_EVERY seconds.
static func maybe_report(prefix: String, extra: String = "") -> void:
	if not enabled:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_report < REPORT_EVERY:
		return
	_last_report = now
	var parts: Array[String] = []
	var names := _sections.keys()
	names.sort()
	for n in names:
		var s: Array = _sections[n]
		parts.append("%s avg %.2fms max %.2fms" % [n, s[0] / 1000.0 / maxi(s[2], 1), s[1] / 1000.0])
	names = _values.keys()
	names.sort()
	for n in names:
		var s: Array = _values[n]
		parts.append("%s avg %.0f max %.0f" % [n, s[0] / maxi(s[2], 1), s[1]])
	print("[perf %s] %s%s" % [prefix, extra, " | ".join(parts)])
	_sections.clear()
	_values.clear()
