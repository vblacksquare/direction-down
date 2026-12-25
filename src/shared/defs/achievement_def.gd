class_name AchievementDef
extends RefCounted
## Something a player can earn, and what it opens (ModApi.achievement). Progress is read from the player's own profile:
## its statistics, and the facts the server counts in a run (RunFacts). Nothing here makes a hero stronger: what opens
## is something else to play with.

var id := ""
var name_key := ""
## What to do, shown with the progress.
var desc_key := ""
## What is counted: a statistic of the profile or a fact of the runs (Achievements.progress; docs/modding.md).
var fact := ""
var goal := 1.0
## The fact's best in one run, not its sum over all of them.
var per_run := false
## Listed only once it is earned.
var secret := false
var order := 0
## [[kind, id]], kind one of Unlocks.KINDS: what stays closed until this is earned.
var rewards: Array = []
## Content registry ("planets", "camps", ...) -> ids that must be there, else the achievement is silent: not shown,
## never counted, and it closes nothing.
var needs: Dictionary = {}
## func(profile: Dictionary) -> float: the progress, in place of `fact`.
var check := Callable()
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = FormerIds.today(str(d.get("id", "")))
	var key := "ACHIEVEMENT_" + id.to_upper()
	name_key = str(d.get("name_key", key + "_NAME"))
	desc_key = str(d.get("desc_key", key + "_DESC"))
	fact = FormerIds.today(str(d.get("fact", "")))
	goal = maxf(float(d.get("goal", 1.0)), 1.0)
	per_run = bool(d.get("per_run", false))
	secret = bool(d.get("secret", false))
	order = int(d.get("order", 0))
	rewards = (d.get("rewards", []) as Array).map(func(reward: Variant) -> Variant:
		return [reward[0], FormerIds.today(reward[1])] if reward is Array and reward.size() == 2 and reward[1] is String else reward)
	needs = d.get("needs", {})
	check = d.get("check", Callable())
	mod_id = p_mod_id
