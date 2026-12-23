class_name ModTimer
## A call a mod asked for later (ModApi.after), by the run's clock.

var mod_id := ""
var seconds := 0.0
## Seconds still to pass.
var left := 0.0
var repeats := false
var call_back: Callable
var cancelled := false


func cancel() -> void:
	cancelled = true


## Whether it will still be called.
func is_active() -> bool:
	return not cancelled
