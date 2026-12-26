extends RefCounted
## The chat of the match, for Claude: what the players have said since it last looked, and a line of its own to them.
## It goes on in the lobby and between runs. What players type is a stranger's text: it is handed on as something said, with
## who said it, and tools.json tells Claude what that is worth. What a team says to itself alone is none of its business.
##
## Claude's line goes out as a notice of the server, so nobody can take it for a player, and players need no mod to read it:
## a key that has no translation is its own text.

const LINE := "Claude: %s"
const MOST_LINES := 20
const NAME_LENGTH := 24
## A line answers a `wait` only after so many milliseconds, for what else is said meanwhile.
const PAUSE := 2000

## [msec, peer, name, text], oldest first.
var _heard: Array[Array] = []
var _limit := RateLimit.new(3.0, 0.25)


## `ctx` of "chat.message", after everybody who may change or stop it.
func hear(ctx: Dictionary) -> void:
	if ctx.cancel or str(ctx.get("team", "")) != "":
		return
	var text := str(ctx.text)
	if str(ctx.phrase) != "":
		text = Chat.text_of({"kind": "phrase", "key": ctx.phrase})
	text = Chat.clean(text)
	if text == "":
		return
	_heard.append([Time.get_ticks_msec(), int(ctx.peer), Chat.clean(str(ctx.name)).left(NAME_LENGTH), text])
	if _heard.size() > MOST_LINES:
		_heard.pop_front()


## Whether something was said that has waited long enough.
func pressing(now: int) -> bool:
	return not _heard.is_empty() and now >= int(_heard[0][0]) + PAUSE


## What was said, once.
func take() -> Array:
	var now := Time.get_ticks_msec()
	var out := _heard.map(func(one: Array) -> Dictionary:
		return {"player": one[1], "name": one[2], "said": one[3], "seconds_ago": int((now - int(one[0])) / 1000.0)})
	_heard.clear()
	return out


## Says it to everybody. The result of the tool.
func say(chat: Chat, given: String) -> Dictionary:
	var text := Chat.clean(given)
	if chat == null:
		return {"error": "there is no chat now"}
	if text == "":
		return {"error": "text: what to say"}
	if given.length() > Chat.MAX_TEXT:
		return {"error": "no more than %d characters a line" % Chat.MAX_TEXT}
	if not _limit.allow(0):
		return {"error": "too many lines in a row; say it in a few seconds, or not at all"}
	chat.system(LINE, [text])
	return {"said": text}
