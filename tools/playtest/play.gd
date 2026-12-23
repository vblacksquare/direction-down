extends SceneTree
## Plays one run with playtest bots on a server of its own, with no window and no network, and writes what happened as
## one line of JSON. See docs/balance.md.
##
## Usage: godot --headless --fixed-fps 60 --path . --script res://tools/playtest/play.gd -- --out=run.jsonl
##   --seed=1 --team=spearman[,cyborg,...] --skill=weak|middling|good --difficulty=normal --modifiers=a,b
##   --planets=5 (stop after so many) --minutes=60 (stop after so long) --trace (say what the bots go for)
##   --give=card:count,... (every hero starts with these: for comparing cards)
##   --rules=id:value,... --dials=id:value,... --more=group:count,... (try other rules, dials, or numbers of chests)
##
## --fixed-fps 60 makes every frame one tick of the match and waits for no clock: the same run, only sooner.
## tools/playtest/matrix.py runs many of these, report.py reads what they wrote.


func _initialize() -> void:
	var driver: Node = load("res://tools/playtest/driver.gd").new()
	root.add_child.call_deferred(driver)
