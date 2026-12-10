extends RefCounted
## Fixed-timestep accumulator ("Fix Your Timestep"). The renderer asks how many
## sim ticks to run for a frame, then interpolates with alpha() between the
## previous and current sim states.

var tick_dt := 1.0 / 60.0
var max_ticks_per_frame := 8  # spiral-of-death guard
var accumulator := 0.0
var dropped_time := 0.0


func _init(hz := 60.0) -> void:
	tick_dt = 1.0 / hz


## Adds the frame time and returns how many fixed ticks to run now.
func advance(frame_dt: float) -> int:
	accumulator += frame_dt
	var n := 0
	while accumulator >= tick_dt and n < max_ticks_per_frame:
		accumulator -= tick_dt
		n += 1
	if n == max_ticks_per_frame and accumulator >= tick_dt:
		dropped_time += accumulator
		accumulator = fmod(accumulator, tick_dt)
	return n


## Interpolation factor in [0, 1): how far the wall clock is between the last two ticks.
func alpha() -> float:
	return clampf(accumulator / tick_dt, 0.0, 1.0)


func reset() -> void:
	accumulator = 0.0
	dropped_time = 0.0
