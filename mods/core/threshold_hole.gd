extends RefCounted
## Client, looks only: the black hole over the Threshold. The Holder and the finale move it by the calls below; they do
## nothing where it is not drawn.


static func register(_api: ModApi) -> void:
	pass


## For `seconds` the hole draws harder, up to `amount` (0 to 1): the Holder lets the chains run out.
static func pull(_amount: float, _seconds: float) -> void:
	pass


## The end of the station: how far the hole has swallowed it, 0 to 1.
static func swallow(_share: float) -> void:
	pass
