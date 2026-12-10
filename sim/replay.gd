extends RefCounted
## Per-tick input recording and playback under different render clocks.
##
## Three ways to drive the same sim from render frames:
##   "fixed_interp"  fixed 60 Hz ticks from an accumulator, drawn interpolated
##   "fixed"         fixed 60 Hz ticks, drawn at the latest tick (no interpolation)
##   "variable"      one sim step per render frame with dt = frame time

const PlayerSim = preload("res://sim/player_sim.gd")
const FixedStepper = preload("res://sim/fixed_stepper.gd")

const MODES := ["fixed_interp", "fixed", "variable"]
const MAX_VARIABLE_DT := 0.05  # the usual "max delta" clamp of variable-step loops

var start_cell := Vector2i.ZERO
var coyote_ticks := 4
var buffer_ticks := 4
var inputs := PackedInt32Array()


func record(input: int) -> void:
	inputs.append(input)


func clear() -> void:
	inputs.clear()


func duration() -> float:
	return inputs.size() * PlayerSim.TICK


func new_sim(map):
	var s = PlayerSim.new(map)
	s.coyote_ticks = coyote_ticks
	s.buffer_ticks = buffer_ticks
	s.place_at_cell(start_cell)
	return s


## Re-simulates the recording tick by tick and returns the final sim.
func play_ticks(map):
	var s = new_sim(map)
	for i in inputs:
		s.step(i, PlayerSim.TICK)
	return s


## Input of the recorded tick that covers sim time t (used to replay into variable-dt loops).
func input_at_time(t: float) -> int:
	if inputs.is_empty():
		return 0
	return inputs[clampi(int(floor(t / PlayerSim.TICK + 1e-9)), 0, inputs.size() - 1)]


## Plays the recording through a render loop with the given frame times.
## Fixed modes consume exactly one recorded input per tick; variable mode samples by time.
func play_frames(map, mode: String, frame_dts: PackedFloat64Array) -> Dictionary:
	var s = new_sim(map)
	var rec := self
	var input_for := func(_t: float, k: int, sim_time: float) -> int:
		return rec.inputs[k] if mode != "variable" else rec.input_at_time(sim_time)
	return drive(s, mode, frame_dts, input_for, duration())


## Runs a render loop. input_for(frame_time, tick_index, sim_time) -> input bitmask.
## Fixed modes poll input once per frame and apply it to every tick of that frame
## unless input_for uses the tick index (replays do).
## Returns per-frame displayed positions and the sim's highest point (lowest y).
static func drive(s, mode: String, frame_dts: PackedFloat64Array, input_for: Callable, end_time: float) -> Dictionary:
	var stepper := FixedStepper.new()
	var end_tick := int(round(end_time / PlayerSim.TICK))
	var prev_x: float = s.x
	var prev_y: float = s.y
	var t := 0.0
	var frame_t := PackedFloat64Array()
	var frame_dt := PackedFloat64Array()
	var disp_x := PackedFloat64Array()
	var disp_y := PackedFloat64Array()
	var grounded := PackedByteArray()
	var min_y: float = s.y
	var steps := 0
	for dt in frame_dts:
		t += dt
		if mode == "variable":
			if s.time >= end_time - 1e-9:
				break
			var step_dt := minf(minf(dt, MAX_VARIABLE_DT), end_time - s.time)
			s.step(input_for.call(t, s.tick, s.time), step_dt)
			steps += 1
			min_y = minf(min_y, s.y)
			disp_x.append(s.x)
			disp_y.append(s.y)
		else:
			if s.tick >= end_tick:
				break
			var n := stepper.advance(dt)
			for i in n:
				if s.tick >= end_tick:
					break
				prev_x = s.x
				prev_y = s.y
				s.step(input_for.call(t, s.tick, s.time), PlayerSim.TICK)
				steps += 1
				min_y = minf(min_y, s.y)
			if mode == "fixed_interp":
				var a := stepper.alpha()
				disp_x.append(lerpf(prev_x, s.x, a))
				disp_y.append(lerpf(prev_y, s.y, a))
			else:
				disp_x.append(s.x)
				disp_y.append(s.y)
		frame_t.append(t)
		frame_dt.append(dt)
		grounded.append(1 if s.on_floor else 0)
	return {"sim": s, "frame_t": frame_t, "frame_dt": frame_dt, "disp_x": disp_x, "disp_y": disp_y,
		"grounded": grounded, "min_y": min_y, "steps": steps}
