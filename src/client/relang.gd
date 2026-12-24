class_name Relang
extends Node
## For whatever writes translated text itself (tr() with values in it, upper case, several keys joined): a change of
## language does not reach such text, so its owner is told to write it anew. Controls given a bare key need none of
## this, Godot retranslates them.
##
## Relang.watch(self, _retext) in _ready(). The helper is an internal child: get_children() does not show it, so a
## container that is cleared and filled anew keeps it. It goes with its owner.

var _redo: Callable
var _locale := TranslationServer.get_locale()


## `redo` is called once after each change of language, at the end of the frame: the change may come from a button
## that the redoing frees.
static func watch(owner: Node, redo: Callable) -> void:
	var node := Relang.new()
	node._redo = redo
	owner.add_child(node, false, Node.INTERNAL_MODE_BACK)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _locale != TranslationServer.get_locale():
		_locale = TranslationServer.get_locale()
		_call.call_deferred()


func _call() -> void:
	if _redo.is_valid():
		_redo.call()
