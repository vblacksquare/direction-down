class_name ShowClock
## The movie's clock: replaces the wall clock in the copy of the game that is recorded (prepare.sh), so
## interpolation follows the movie's frames however long each takes to draw.

static func msec() -> int:
	return int(Engine.get_process_frames() * 1000.0 / 60.0)
