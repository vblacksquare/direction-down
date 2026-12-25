extends RefCounted
## The sums the Pawnbroker (boss.gd) sets: percentages, multiplication, division, debts. Whole numbers only, all of
## them for the head. A sum is `{"text": translation key, "values": [numbers for its {0}...], "answer": int,
## "wrong": [int, ...]}`, the wrong answers being the slips people make in it.

## How many answers a player chooses from.
const CHOICES := 4
## The hardest sums there are: 0 is the times table, 1 what takes a moment, 2 what takes two steps.
const HARDEST := 2


## A sum of this hardness.
static func make(rng: RandomNumberGenerator, hardness: int) -> Dictionary:
	var kinds: Array[Callable]
	match clampi(hardness, 0, HARDEST):
		0:
			kinds = [_times, _plain_percent, _plain_percent, _share]
		1:
			kinds = [_big_times, _percent, _percent, _big_share, _what_percent]
		_:
			kinds = [_dearer, _cheaper, _debt, _debt, _percent, _what_percent]
	return kinds[rng.randi() % kinds.size()].call(rng)


## What is offered for a sum, in rising order: CHOICES different whole numbers, the answer among them.
static func offered(rng: RandomNumberGenerator, sum: Dictionary) -> Array[int]:
	var answer := int(sum.answer)
	var out: Array[int] = [answer]
	var slips: Array = (sum.get("wrong", []) as Array).duplicate()
	while out.size() < CHOICES and not slips.is_empty():
		var at := rng.randi() % slips.size()
		var slip := int(slips[at])
		slips.remove_at(at)
		if slip > 0 and slip not in out:
			out.append(slip)
	# Too few slips: the neighbours, as far off as the answer is great.
	var step := 10 if answer >= 100 and answer % 10 == 0 else 5 if answer >= 50 and answer % 5 == 0 else 1
	var away := 1
	while out.size() < CHOICES:
		var near := answer + step * away * (1 if rng.randf() < 0.5 else -1)
		if near > 0 and near not in out:
			out.append(near)
		away += 1
	out.sort()
	return out


static func _pick(rng: RandomNumberGenerator, from: Array) -> int:
	return int(from[rng.randi() % from.size()])


static func _sum(text: String, values: Array, answer: int, wrong: Array) -> Dictionary:
	return {"text": text, "values": values, "answer": answer, "wrong": wrong}


static func _times(rng: RandomNumberGenerator) -> Dictionary:
	var a := rng.randi_range(3, 9)
	var b := rng.randi_range(6, 12)
	return _sum("PAWN_ASK_TIMES", [a, b], a * b, [a * (b + 1), a * (b - 1), (a + 1) * b, (a - 1) * b, a * b + 10])


static func _share(rng: RandomNumberGenerator) -> Dictionary:
	var by := rng.randi_range(3, 9)
	var each := rng.randi_range(6, 12)
	return _sum("PAWN_ASK_SHARE", [by * each, by], each, [each + 1, each - 1, each + 2, each - 2, each + 3])


static func _plain_percent(rng: RandomNumberGenerator) -> Dictionary:
	var p := _pick(rng, [10, 20, 25, 50])
	var whole := 20 * rng.randi_range(2, 20)
	return _percent_of(p, whole)


static func _percent(rng: RandomNumberGenerator) -> Dictionary:
	var p := _pick(rng, [5, 15, 30, 35, 40, 60, 75])
	var whole := 20 * rng.randi_range(4, 24)
	return _percent_of(p, whole)


## `whole` is a multiple of 20 and `p` of 5: a whole number comes out.
static func _percent_of(p: int, whole: int) -> Dictionary:
	@warning_ignore("integer_division")
	var answer := whole * p / 100
	@warning_ignore("integer_division")
	return _sum("PAWN_ASK_PERCENT", [p, whole], answer,
		[whole * (p + 5) / 100, whole * maxi(p - 5, 1) / 100, whole * (p + 10) / 100, answer * 2, whole - answer])


static func _big_times(rng: RandomNumberGenerator) -> Dictionary:
	var a := rng.randi_range(12, 29)
	var b := rng.randi_range(4, 9)
	return _sum("PAWN_ASK_TIMES", [a, b], a * b, [a * (b + 1), a * (b - 1), a * b + 10, a * b - 10, (a + 1) * b, (a - 1) * b])


static func _big_share(rng: RandomNumberGenerator) -> Dictionary:
	var by := rng.randi_range(4, 9)
	var each := rng.randi_range(13, 32)
	return _sum("PAWN_ASK_SHARE", [by * each, by], each, [each + 1, each - 1, each + 2, each + 10, each - 10])


static func _what_percent(rng: RandomNumberGenerator) -> Dictionary:
	var p := _pick(rng, [5, 10, 15, 20, 25, 30, 40, 60, 75])
	var whole := 20 * rng.randi_range(2, 15)
	@warning_ignore("integer_division")
	return _sum("PAWN_ASK_WHAT_PERCENT", [whole * p / 100, whole], p, [p + 5, p - 5, p + 10, p * 2, 100 - p])


static func _dearer(rng: RandomNumberGenerator) -> Dictionary:
	var p := _pick(rng, [10, 15, 20, 25, 30, 40])
	var price := 20 * rng.randi_range(3, 20)
	@warning_ignore("integer_division")
	var more := price * p / 100
	return _sum("PAWN_ASK_DEARER", [price, p], price + more, [price + p, price - more, more, price + 2 * more])


static func _cheaper(rng: RandomNumberGenerator) -> Dictionary:
	var p := _pick(rng, [10, 15, 20, 25, 30, 40])
	var price := 20 * rng.randi_range(3, 20)
	@warning_ignore("integer_division")
	var less := price * p / 100
	return _sum("PAWN_ASK_CHEAPER", [price, p], price - less, [price - p, price + less, less, price - 2 * less])


## Simple interest: what runs up on a debt in some months.
static func _debt(rng: RandomNumberGenerator) -> Dictionary:
	var owed := 100 * rng.randi_range(1, 9)
	var p := _pick(rng, [3, 4, 5, 6, 8, 10, 12])
	var months := rng.randi_range(2, 6)
	@warning_ignore("integer_division")
	var each := owed * p / 100
	return _sum("PAWN_ASK_DEBT", [owed, p, months], each * months,
		[each, each * (months + 1), each * (months - 1), owed + each * months, p * months])
