class_name ModPatchRun
extends RefCounted
## Runs the chain of patches of one method: what the methods ModPatches writes into a patched script call. Every
## before_ in load order, then the around_ of the first mod around that of the next and so on around the game's own
## method, then every after_ in load order. Nothing here is reached by a method no mod patches.


class Chain:
	## The patched script: what a patch of a static method gets as `self_`.
	var owner_script: Script
	## [patch script path, method of it], in load order, until the first call.
	var found := {"before": [], "around": [], "after": []}
	var before: Array[Callable] = []
	var around: Array[Callable] = []
	var after: Array[Callable] = []
	var ready := false

	func bind() -> void:
		before.assign(found.before.map(_callable))
		around.assign(found.around.map(_callable))
		after.assign(found.after.map(_callable))
		ready = true

	static func _callable(entry: Array) -> Callable:
		return Callable(ModPatchRun.instance(entry[0]), entry[1])


static var chains: Array[Chain] = []
## Set while ModProfiler is on: told of every before_ and after_ patch and when it began (usec). This script is
## loaded before the game's own, so it may name none of them.
static var measure := Callable()
## Patch script path -> its one instance, so that its variables are shared by all its methods.
static var _instances: Dictionary = {}


static func clear() -> void:
	chains.clear()
	_instances.clear()


static func instance(path: String) -> Object:
	if not _instances.has(path):
		_instances[path] = (load(path) as GDScript).new()
	return _instances[path]


## Makes the instances of the patch scripts, once the game's autoloads are there for them to use.
static func bind_all() -> void:
	for chain in chains:
		if not chain.ready:
			chain.bind()


static func run(index: int, me: Variant, original: Callable, args: Array) -> Variant:
	var chain := chains[index]
	if not chain.ready:
		chain.bind()
	if me == null:
		me = chain.owner_script
	for patch in chain.before:
		var from := Time.get_ticks_usec() if measure.is_valid() else 0
		patch.call(me, args)
		if from > 0:
			measure.call(patch, from)
	var result: Variant = _around(args, chain, 0, me, original)
	for patch in chain.after:
		var from := Time.get_ticks_usec() if measure.is_valid() else 0
		var changed: Variant = patch.call(me, args, result)
		if from > 0:
			measure.call(patch, from)
		if changed != null:
			result = changed
	return result


## run() for a method that awaits: the patches may await too.
static func run_waiting(index: int, me: Variant, original: Callable, args: Array) -> Variant:
	var chain := chains[index]
	if not chain.ready:
		chain.bind()
	if me == null:
		me = chain.owner_script
	for patch in chain.before:
		await patch.call(me, args)
	var result: Variant = await _around_waiting(args, chain, 0, me, original)
	for patch in chain.after:
		var changed: Variant = await patch.call(me, args, result)
		if changed != null:
			result = changed
	return result


## The `next` of an around_: the rest of the chain from `at`, with these arguments.
static func _around(args: Array, chain: Chain, at: int, me: Variant, original: Callable) -> Variant:
	if at >= chain.around.size():
		return original.callv(args)
	return chain.around[at].call(_around.bind(chain, at + 1, me, original), me, args)


static func _around_waiting(args: Array, chain: Chain, at: int, me: Variant, original: Callable) -> Variant:
	if at >= chain.around.size():
		return await original.callv(args)
	return await chain.around[at].call(_around_waiting.bind(chain, at + 1, me, original), me, args)
