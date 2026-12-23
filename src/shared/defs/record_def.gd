class_name RecordDef
extends RefCounted
## A record of the journal (ModApi.record): a few sentences of the story, found in the world or for a deed. Client only
## in what it does; the server only says which deeds happen (RunJournal).

var id := ""
var order := 0
## The deed that finds it (RunJournal). Of several records with one deed, each time it happens finds the next one.
var found_by := ""
var title_key := ""
var text_key := ""
## Content registry -> ids that must be there, else the record is not in the journal (as AchievementDef.needs).
var needs: Dictionary = {}
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	order = int(d.get("order", 0))
	found_by = str(d.get("found_by", ""))
	title_key = str(d.get("title_key", "RECORD_%s_TITLE" % id.to_upper()))
	text_key = str(d.get("text_key", "RECORD_%s_TEXT" % id.to_upper()))
	needs = d.get("needs", {})
	mod_id = p_mod_id
