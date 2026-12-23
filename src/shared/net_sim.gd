class_name NetSim
extends RefCounted
## Test tool for the client: adds latency and loss to the unreliable traffic (incoming snapshots,
## outgoing input). --sim-lag=MS adds that much round-trip time, half in each direction;
## --sim-loss=PCT drops that share of packets. Reliable messages are not affected.

var lag := 0.0  # one way, seconds
var loss := 0.0  # 0..1
var active := false
var _queue: Array = []  # [deliver time, Callable], in send order


func _init() -> void:
	lag = float(Net.arg("sim-lag", "0")) / 2000.0
	loss = clampf(float(Net.arg("sim-loss", "0")) / 100.0, 0.0, 1.0)
	active = lag > 0.0 or loss > 0.0


## Runs `action` now, later, or never.
func send(action: Callable) -> void:
	if not active:
		action.call()
	elif randf() >= loss:
		_queue.append([Time.get_ticks_usec() / 1e6 + lag, action])


## Like send(), for what the real network never drops: it is only late, and stays in order with the rest.
func delay(action: Callable) -> void:
	if not active:
		action.call()
	else:
		_queue.append([Time.get_ticks_usec() / 1e6 + lag, action])


func pump() -> void:
	var now := Time.get_ticks_usec() / 1e6
	while not _queue.is_empty() and _queue[0][0] <= now:
		(_queue.pop_front()[1] as Callable).call()
