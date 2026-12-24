extends Node
## ModTags (the vocabulary mods are found by) and ModContents (what a mod's scripts say it brings). Exits with code 1 if
## a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_tags.gd

var _failed := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_vocabulary()
	_check_tags()
	_check_counting()
	_check_reading()
	_check_examples()
	print("[test] mod_tags: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_vocabulary() -> void:
	var bad: Array = []
	var seen := {}
	for group: Dictionary in ModTags.groups():
		for entry: Dictionary in group.tags:
			if not ModTags.well_formed(entry.id) or seen.has(entry.id) or str(entry.name.get("ru", "")) == "" \
					or str(entry.name.get("en", "")) == "" or (entry.get("words", []) as Array).is_empty():
				bad.append(entry.id)
			seen[entry.id] = group.id
	_check("every tag is well formed, once, named in both languages, with words", bad, [])
	_check("the groups", ModTags.groups().map(func(g: Dictionary) -> String: return g.id), ["kind", "mechanic", "effect"])
	_check("every kind ModContents counts is a tag of the kind group",
		ModContents.KINDS.values().filter(func(k: String) -> bool: return ModTags.group_of(k) != "kind"), [])
	var made: Array = ModContents.METHOD_TAGS.values() + ModContents.CALL_TAGS.values() + ModContents.HOOK_TAGS.values() \
		+ ModContents.KEY_TAGS.values() + ModContents.ORDER
	_check("every tag ModContents can give is known", made.filter(func(t: String) -> bool: return not ModTags.known(t)), [])


func _check_tags() -> void:
	_check("a name in Russian", ModTags.name_of("grapple", "ru"), "крюк")
	_check("a name by a full locale", ModTags.name_of("grapple", "en_US"), "grapple")
	_check("a language the file has not: English", ModTags.name_of("burn", "de"), "burn")
	_check("a free tag is its own name", ModTags.name_of("frogs", "ru"), "frogs")
	_check("... and of no group", ModTags.group_of("frogs"), "")
	_check("words of a tag", ["горение", "огонь", "fire", "burn"].all(
		func(w: String) -> bool: return w in ModTags.words_of("burn")), true)
	_check("well formed", ["a", "boss-rush", "2d", "a".repeat(35)].all(ModTags.well_formed), true)
	_check("ill formed", ["", "-a", "A", "a b", "a_b", "ё", "a\n", "a".repeat(36)].any(ModTags.well_formed), false)
	_check("clean keeps the good ones once", ModTags.clean(["item", "Item", 3, "item", "my-own"]), ["item", "my-own"])
	_check("clean stops at twelve", ModTags.clean(range(20).map(func(i: int) -> String: return "t%d" % i)).size(), 12)
	_check("clean of what is no list", ModTags.clean("item"), [])
	_check("nearest", ["items", "Modes", "grappel", "summons", "fire", "boss_rush", "frogs", "xyzzy"].map(ModTags.nearest),
		["item", "mode", "grapple", "summon", "burn", "boss-rush", "", ""])


func _scan(code: String) -> Dictionary:
	var sources: Dictionary[String, String] = {"main.gd": code}
	return ModContents.scan(sources)


func _check_counting() -> void:
	var out := _scan('''extends ModBase

const PACK := "p"
const KINDS := {"a": 1, "b": 2}

func _mod_init() -> void:
	# api.item({"id": "not_me"}) and api.boss in a comment
	var text := "api.enemy({\\"id\\": \\"nor_me\\"})"
	_card("one", {"crit_chance": 5.0})
	_card("two", {}, true)
	_card("three", {})
	for pair: Array in [["x", 1], ["y", 2]]:
		api.item({"id": pair[0], "pack": PACK})
	for kind: String in KINDS:
		api.enemy({
			"id": "enemy_" + kind,
			"effect": "burn",
		})
	for i in 3:
		api.ability({"id": "a%d" % i})
	api.item({"id": "carrier", "hidden": true})
	api.enemy({"id": "big", "boss": {"mini": true}})
	api.character({"id": "hero"})
	api.character({"id": "other form", "selectable": false})
	var attack := func(d: Dictionary) -> void:
		d.merge({"mark": ""})
		api.map_object(d)
	attack.call({"id": "m1"})
	attack.call({"id": "m2"})
	_quiet()


func _quiet() -> void:
	var own := {"hidden": true}
	var item := func(d: Dictionary) -> void:
		d.merge(own)
		api.item(d)
	item.call({"id": "unseen"})


func _card(id: String, stats: Dictionary, archived := false) -> void:
	api.item({"id": id, "pack": PACK, "stats": stats, "archived": archived})
''')
	_check("things are counted by kind, through helpers, lambdas and loops", out.adds,
		{"character": 1, "item": 4, "ability": 3, "enemy": 2, "boss": 1, "map": 2})
	_check("tags follow from them", out.tags, ["character", "item", "ability", "enemy", "boss", "map", "burn", "crit"])


func _check_reading() -> void:
	var out := _scan('''extends ModBase
const CHILL := "freeze"

func _mod_init() -> void:
	api.effect({"id": "my_glow", "duration": 1.0})
	api.on("damage.after", _hit)
	api.on("move.velocity", _move)
	api.mode({"id": "m", "hooks": {"run.started": _go, "camera.update": _see}})
	api.currency({"id": "c"})
	api.screen({"id": "s"})

func _hit(ctx: Dictionary) -> void:
	Effects.apply(ctx.world, ctx.attacker, ctx.target, CHILL)
	Barriers.add(ctx.world, ctx.attacker, 1.0, "any", 1.0)

func _patched(t) -> void:
	t.apply(t.target, "armor_break")
''')
	_check("effects, the mod's own too", out.effects, ["armor_break", "freeze", "my_glow"])
	_check("hooks, a mode's too", out.hooks, ["camera.update", "damage.after", "move.velocity", "run.started"])
	_check("a screen beside a mode is no tag, mechanics are", out.tags,
		["mode", "movement", "currency", "camera", "armor-break", "barrier", "freeze"])
	_check("it only adds", out.overrides, false)
	_check("patch changes what was there", _scan("func _mod_init():\n\tapi.patch(\"item\", \"*\", _f)\n").overrides, true)
	_check("so does a patch script", _scan("static func after_deal(self_, args, result):\n\treturn result\n").overrides,
		true)
	_check("only screens: an interface mod", _scan("func f():\n\tapi.screen({\"id\": \"s\"})\n").tags, ["interface"])
	_check("only hooks of its own: a library", _scan("func f():\n\tapi.declare(\"a.b\", \"x\")\n").tags, ["library"])
	_check("broken text is no trouble", _scan("func (((\napi.item({\"id\": \"a\"\n\"unclosed").adds.get("item", 0), 0)
	_check("nothing at all", _scan(""), {"adds": {}, "effects": [], "hooks": [], "overrides": false, "tags": []})


## Two of the example mods, as they are.
func _check_examples() -> void:
	_check("example_necromancer", _example("example_necromancer").adds, {"item": 2, "ability": 2})
	_check("example_shapeshifter: its second form is no second hero", _example("example_shapeshifter").adds,
		{"character": 1, "ability": 2})


func _example(id: String) -> Dictionary:
	return _scan(FileAccess.get_file_as_string("res://mods_src/%s/main.gd" % id))


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
