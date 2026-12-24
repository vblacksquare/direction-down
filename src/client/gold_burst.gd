class_name GoldBurst
extends Node3D
## What was just paid, seen where it came from (Fx "gain"): coins of light burst out, hang for a moment and fly to
## the player, and a "+$25" stands over the spot. Another payment close by while the number is still up adds to it,
## so a row of barrels makes one number and not a pile.

const COINS_MIN := 6
const COINS_MAX := 16
## A coin is thrown out for about this long before it turns to the player, seconds.
const THROW := 0.42
## ... and then takes this long to reach them.
const FLIGHT := 0.45
## The number stays this long after the last payment into it, then fades.
const HOLD := 1.6
const FADE := 0.4
## A payment this near to a standing number (metres) joins it.
const MERGE_RANGE := 4.0
const GRAVITY := 11.0
## The number stands this high over the spot.
const LABEL_HEIGHT := 1.6

static var _coin: CylinderMesh

## CurrencyDef id, "" for gold.
var currency := ""
var total := 0.0
var _label: Label3D
## {node, from, vel, age, throw, turn}
var _coins: Array[Dictionary] = []
var _target: Node3D
var _duration := 1.0
var _size := 1.0
var _left := 0.0
var _pop := 0.0
var _quiet := false
var _arrived := false


## Shows `amount` paid at `at`, under `parent`. target: who it flies to (null: the coins only fall). A burst of the
## same currency standing near takes the payment instead of a new one.
static func pay(parent: Node3D, at: Vector3, amount: float, p_currency: String, color: Color, target: Node3D,
		size: float = 1.0, duration: float = 1.0, shine: float = 1.0, quiet: bool = false) -> GoldBurst:
	var burst: GoldBurst = null
	for child: Node in parent.get_children():
		if child is GoldBurst and child.currency == p_currency and child._left > FADE and not child.is_queued_for_deletion() \
				and child.position.distance_to(at) < MERGE_RANGE:
			burst = child
	if burst == null:
		burst = GoldBurst.new()
		burst.name = "Gain"
		burst.currency = p_currency
		burst._size = size
		burst._duration = duration
		burst._label = _make_label(color, size)
		burst.add_child(burst._label)
		parent.add_child(burst, true)
		burst.position = at
	burst._target = target
	burst._quiet = quiet
	burst._add(amount, at, EffectLoad.dim(color, shine))
	return burst


## "+$25" for gold, "+3 Echo" for a mod's currency.
static func text_of(amount: float, p_currency: String) -> String:
	var whole := maxi(roundi(amount), 1)
	if p_currency == "":
		return "+" + str(TranslationServer.translate("HUD_GOLD")) % whole
	var def: CurrencyDef = Content.currencies.get(p_currency)
	return "+%d %s" % [whole, str(TranslationServer.translate(def.name_key)) if def else p_currency]


static func _make_label(color: Color, size: float) -> Label3D:
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0012 * size
	label.font = HudStyle.display()
	label.font_size = 56
	label.outline_size = 9
	label.outline_modulate = Color(Ink.INK, 0.9)
	label.modulate = color
	label.position.y = LABEL_HEIGHT
	return label


func _add(amount: float, at: Vector3, color: Color) -> void:
	total += amount
	_label.text = text_of(total, currency)
	_label.modulate.a = 1.0
	_label.outline_modulate.a = 0.9
	_left = (HOLD + FADE) * _duration
	_pop = 1.0
	_arrived = false
	var count := Graphics.particles(clampi(COINS_MIN + int(sqrt(amount)), COINS_MIN, COINS_MAX))
	var mesh := _coin_mesh()
	for i in count:
		var coin := MeshInstance3D.new()
		coin.mesh = mesh
		coin.material_override = Palette.glow(color, 2.2)
		coin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		coin.scale = Vector3.ONE * _size
		add_child(coin)
		var from := at - position + Vector3(0.0, 0.5, 0.0)
		coin.position = from
		var turn := randf() * TAU
		var out := randf_range(1.0, 2.6)
		_coins.append({"node": coin, "from": from, "age": 0.0, "turn": randf_range(-14.0, 14.0),
			"vel": Vector3(cos(turn) * out, randf_range(3.2, 5.4), sin(turn) * out),
			"throw": THROW * randf_range(0.8, 1.35)})


static func _coin_mesh() -> Mesh:
	if _coin == null:
		_coin = CylinderMesh.new()
		_coin.top_radius = 0.075
		_coin.bottom_radius = 0.075
		_coin.height = 0.022
		_coin.radial_segments = 8
		_coin.rings = 1
	return _coin


func _process(delta: float) -> void:
	_left -= delta
	_pop = maxf(_pop - delta * 5.0, 0.0)
	_label.scale = Vector3.ONE * (1.0 + 0.35 * _pop)
	_label.position.y += delta * 0.18 / maxf(_duration, 0.01) * (1.0 - _pop)
	var alpha := clampf(_left / (FADE * _duration), 0.0, 1.0)
	_label.modulate.a = alpha
	_label.outline_modulate.a = 0.9 * alpha
	var goal := Vector3.INF
	if is_instance_valid(_target) and _target.is_inside_tree():
		var size := (_target as Player).size_scale() if _target is Player else 1.0
		goal = to_local(_target.global_position + Vector3(0.0, 1.1 * size, 0.0))
	for i in range(_coins.size() - 1, -1, -1):
		var c: Dictionary = _coins[i]
		var node: MeshInstance3D = c.node
		c.age += delta / maxf(_duration, 0.01)
		var t := minf(c.age, c.throw)
		var pos: Vector3 = c.from + c.vel * t + Vector3(0.0, -0.5 * GRAVITY * t * t, 0.0)
		var done := false
		if c.age > c.throw:
			var u := clampf((c.age - c.throw) / FLIGHT, 0.0, 1.0)
			if goal.is_finite():
				pos = pos.lerp(goal, u * u)
			done = u >= 1.0
		node.position = pos
		node.rotation = Vector3(c.age * c.turn, c.age * c.turn * 0.6, 0.0)
		if done:
			if not _arrived and not _quiet:
				_arrived = true
				Sfx.play("gold")
			node.queue_free()
			_coins.remove_at(i)
	if _left <= 0.0 and _coins.is_empty():
		queue_free()
