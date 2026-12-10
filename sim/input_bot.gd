extends RefCounted
## Seeded input bot for hard-jump trials.
##
## The bot holds RIGHT and presses JUMP once per planned jump at
##   ideal tick + round(N(bias, sigma) in ticks)
## "edge" jumps: ideal = last tick on the ledge (late presses need coyote time).
## "land" jumps: hop again on landing on a narrow pillar; ideal = landing tick.
##   Players anticipate landings, so these carry an early bias (early presses need the buffer).
## The bot reacts to what actually happened: each press is scheduled from a
## prediction made when the previous jump takes off, like a player watching the arc.

const PlayerSim = preload("res://sim/player_sim.gd")

const SIGMA_MS := 50.0
const EDGE_BIAS_MS := 0.0
const LAND_BIAS_MS := -33.0
const HOLD_TICKS := 18  # how long each press is held (full jump needs about 15)
const MAX_ERR_TICKS := 15
const LAND_KIND_MAX_GROUND_TICKS := 14  # platforms crossed faster than this are hopped on landing
const MAX_TRIAL_TICKS := 900
const MAX_JUMPS := 8

var rng := RandomNumberGenerator.new()
var sim_ticks := 0  # deterministic work counter


func _init(seed := 1) -> void:
	rng.seed = seed


static func params() -> Dictionary:
	return {"sigma_ms": SIGMA_MS, "edge_bias_ms": EDGE_BIAS_MS, "land_bias_ms": LAND_BIAS_MS,
		"hold_ticks": HOLD_TICKS, "max_err_ticks": MAX_ERR_TICKS, "tick_hz": 60}


## Timing errors in ticks for one attempt of a trial with the given jump kinds.
func sample_errors(kinds: Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k in kinds:
		var bias := LAND_BIAS_MS if k == "land" else EDGE_BIAS_MS
		var ms := rng.randfn(bias, SIGMA_MS)
		out.append(clampi(int(round(ms * 60.0 / 1000.0)), -MAX_ERR_TICKS, MAX_ERR_TICKS))
	return out


## Ideal play (zero error, no windows) to find how many jumps a trial needs and of which kind.
func plan(map, trial: Dictionary) -> Array:
	var r := run_trial(map, trial, [], PackedInt32Array(), 0, 0, true)
	return r.kinds


## Runs one attempt. kinds/errors come from plan()/sample_errors(); planning=true discovers kinds.
## record=true also returns the per-tick input tape (the demo replays it in the game).
func run_trial(map, trial: Dictionary, kinds: Array, errors: PackedInt32Array, coyote: int, buffer: int, planning := false, record := false) -> Dictionary:
	var s = PlayerSim.new(map)
	s.coyote_ticks = coyote
	s.buffer_ticks = buffer
	s.place_at_cell(trial.start)
	var goal_x: float = trial.goal_col * PlayerSim.TILE
	var presses: Array = []  # [[press_tick, release_tick], ...]
	var found_kinds: Array = []
	var jumps_done := 0
	var next := 0
	var schedule := func(j: int) -> bool:
		var kind: String
		if planning:
			kind = _classify(s, presses, goal_x, j)
			if kind == "":
				return false
			found_kinds.append(kind)
		else:
			if j >= kinds.size():
				return false
			kind = kinds[j]
		var ideal := _predict(s, presses, kind)
		if ideal < 0:
			return false
		var err := 0 if planning else errors[j]
		var p := maxi(ideal + err, s.tick + 1)
		if presses.size() > 0:
			presses[presses.size() - 1][1] = mini(presses[presses.size() - 1][1], p - 1)
		presses.append([p, p + HOLD_TICKS])
		return true
	var more: bool = schedule.call(next)
	next += 1
	var ok := false
	var tape := PackedInt32Array()
	while s.tick < MAX_TRIAL_TICKS:
		var inp := _input(presses, s.tick)
		if record:
			tape.append(inp)
		s.step(inp, PlayerSim.TICK)
		sim_ticks += 1
		if s.on_floor and s.center_x() >= goal_x:
			ok = true
			break
		if s.dead:
			break
		if s.jump_count > jumps_done:
			jumps_done = s.jump_count
			if more and next < MAX_JUMPS:
				more = schedule.call(next)
				next += 1
	return {"success": ok, "ticks": s.tick, "jumps": s.jump_count, "kinds": found_kinds, "inputs": tape}


static func _input(presses: Array, tick: int) -> int:
	var inp := PlayerSim.RIGHT
	for pr in presses:
		if tick >= pr[0] and tick < pr[1]:
			inp |= PlayerSim.JUMP
	return inp


## Predicts the ideal press tick from the current state without new presses.
## edge: last tick that starts on the floor before walking off. land: first tick that starts on the floor.
func _predict(s, presses: Array, kind: String) -> int:
	var probe = s.clone()
	var seen_floor := false
	var last := -1
	for i in 600:
		if probe.on_floor:
			if kind == "land":
				return probe.tick
			seen_floor = true
			last = probe.tick
		elif seen_floor:
			return last
		probe.step(_input(presses, probe.tick), PlayerSim.TICK)
		sim_ticks += 1
		if probe.dead:
			return -1
	return -1


## Planning only: decides whether another jump is needed and which kind.
func _classify(s, presses: Array, goal_x: float, j: int) -> String:
	if j == 0:
		return "edge"
	var probe = s.clone()
	var land := -1
	for i in 600:
		if probe.on_floor:
			if probe.center_x() >= goal_x:
				return ""
			if land < 0:
				land = probe.tick
		elif land >= 0:
			return "land" if probe.tick - land <= LAND_KIND_MAX_GROUND_TICKS + 1 else "edge"
		probe.step(_input(presses, probe.tick), PlayerSim.TICK)
		sim_ticks += 1
		if probe.dead:
			return ""
	return ""
