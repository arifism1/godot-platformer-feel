extends SceneTree
## Benchmarks. Run:
##   godot --headless --path . -s res://bench/bench.gd -- --out results/raw --seeds 1,2,3 [--exp coyote|timestep|all] [--quick]
## Writes one raw JSON file per experiment per seed.
##
## Experiment 1 (coyote x buffer): a seeded bot attempts every hard jump with Gaussian
##   timing error; success rate per window pair, plus what large windows cost.
## Experiment 2 (timestep): render fps 30/60/144 with jittered frame times, three loop
##   modes; on-screen speed jitter, jump apex spread and replay determinism.

const TilemapData = preload("res://sim/tilemap_data.gd")
const PlayerSim = preload("res://sim/player_sim.gd")
const Replay = preload("res://sim/replay.gd")
const FrameClock = preload("res://sim/frame_clock.gd")
const InputBot = preload("res://sim/input_bot.gd")
const Solver = preload("res://bench/solve_levels.gd")

const LEVELS := ["res://levels/01_gaps.txt", "res://levels/02_pillars.txt", "res://levels/03_mixed.txt"]
const WINDOWS := [0, 2, 4, 6, 8, 10]
const FPS_LIST := [30.0, 60.0, 144.0]
const SCENARIO_SECONDS := 2.6
const STEADY_RUN := Vector2(0.25, 0.58)  # seconds: grounded, at full run speed
const JUMPS := [Vector2(0.60, 0.90), Vector2(1.70, 1.82)]  # held intervals: full jump, short hop

var out_dir := "results/raw"
var seeds: Array[int] = [1]
var quick := false
var experiment := "all"


func _initialize() -> void:
	_parse_args(OS.get_cmdline_user_args())
	var abs_out := out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(out_dir)
	DirAccess.make_dir_recursive_absolute(abs_out)
	for seed in seeds:
		if experiment == "all" or experiment == "coyote":
			_write(abs_out.path_join("exp1_coyote_buffer_seed%d.json" % seed), run_coyote_buffer(seed))
		if experiment == "all" or experiment == "timestep":
			_write(abs_out.path_join("exp2_timestep_seed%d.json" % seed), run_timestep(seed))
		if experiment == "all" or experiment == "levels":
			_write(abs_out.path_join("exp3_levels_seed%d.json" % seed), run_levels(seed))
	quit(0)


func _parse_args(args: PackedStringArray) -> void:
	var i := 0
	while i < args.size():
		match args[i]:
			"--out":
				i += 1
				out_dir = args[i]
			"--seeds":
				i += 1
				seeds.clear()
				for s in args[i].split(","):
					seeds.append(int(s))
			"--exp":
				i += 1
				experiment = args[i]
			"--quick":
				quick = true
		i += 1


func _write(path: String, data: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "  ", false))
	f.close()
	print("wrote ", path)


func _meta(experiment: String, seed: int, elapsed_ms: int) -> Dictionary:
	var sha := []
	OS.execute("git", ["rev-parse", "--short", "HEAD"], sha)
	return {
		"experiment": experiment, "seed": seed, "quick": quick,
		"godot": Engine.get_version_info().string, "os": OS.get_name(),
		"cpu": OS.get_processor_name(), "cpu_count": OS.get_processor_count(),
		"git_sha": (sha[0] as String).strip_edges() if sha.size() > 0 else "",
		"generated_at": Time.get_datetime_string_from_system(true), "elapsed_ms": elapsed_ms,
	}


# ---------------------------------------------------------------- experiment 1

func run_coyote_buffer(seed: int) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var attempts := 20 if quick else 200
	var bot := InputBot.new(seed)
	var memo := {}
	var memo_hits := 0
	var trial_runs := 0
	var jumps: Array = []
	# success[ci][bi] = Array of per-jump success counts
	var counts := {}
	for c in WINDOWS:
		for b in WINDOWS:
			counts["%d_%d" % [c, b]] = []
	for li in LEVELS.size():
		var map = TilemapData.load_file(LEVELS[li])
		for trial in map.trials:
			var kinds := bot.plan(map, trial)
			jumps.append({"id": trial.id, "level": map.name, "kinds": kinds})
			var ok := {}
			for key in counts:
				ok[key] = 0
			var early_presses := 0
			var late_presses := 0
			for a in attempts:
				# Common random numbers: one error vector per attempt, shared by every window pair.
				var errors := bot.sample_errors(kinds)
				for e in errors:
					if e < 0:
						early_presses += 1
					elif e > 0:
						late_presses += 1
				for c in WINDOWS:
					for b in WINDOWS:
						var mk := "%s|%d|%d|%s" % [trial.id, c, b, str(errors)]
						var success: bool
						if memo.has(mk):
							success = memo[mk]
							memo_hits += 1
						else:
							success = bot.run_trial(map, trial, kinds, errors, c, b).success
							memo[mk] = success
							trial_runs += 1
						if success:
							ok["%d_%d" % [c, b]] += 1
			jumps[jumps.size() - 1]["early_presses"] = early_presses
			jumps[jumps.size() - 1]["late_presses"] = late_presses
			for key in counts:
				counts[key].append(ok[key])
	var cells: Array = []
	for c in WINDOWS:
		for b in WINDOWS:
			var per: Array = counts["%d_%d" % [c, b]]
			var rates: Array = []
			for n in per:
				rates.append(float(n) / attempts)
			var mean := 0.0
			for r in rates:
				mean += r
			cells.append({"coyote": c, "buffer": b, "success": mean / rates.size(), "per_jump": rates})
	var out := _meta("coyote_buffer", seed, Time.get_ticks_msec() - t0)
	out.merge({
		"attempts_per_jump": attempts, "windows": WINDOWS, "bot": InputBot.params(), "physics": _physics(),
		"hard_jumps": jumps, "cells": cells,
		"reach": coyote_reach_table(), "buffer_cost": buffer_cost_table(),
		"counters": {"trial_runs": trial_runs, "memo_hits": memo_hits, "sim_ticks": bot.sim_ticks},
	})
	return out


func _physics() -> Dictionary:
	var s := PlayerSim.new()
	return {"tick_hz": 60, "run_speed": s.run_speed, "gravity": s.gravity, "jump_speed": s.jump_speed,
		"release_gravity_mult": s.release_gravity_mult, "width": s.width, "height": s.height, "tile": PlayerSim.TILE}


func _flat_map(ground_cols: int, void_cols: int):
	var lines: Array[String] = []
	for r in 13:
		lines.append(("#".repeat(ground_cols) if r >= 9 else " ".repeat(ground_cols)) + " ".repeat(void_cols) + ("#" if r >= 9 else " "))
	return TilemapData.from_text("\n".join(lines), "flat")


## How far past a ledge the player's leading edge is when its feet come back down to
## ledge height, for a press at the last allowed coyote tick. Deterministic.
func coyote_reach_table() -> Array:
	var map = _flat_map(20, 60)
	var edge_x := 20 * PlayerSim.TILE
	var top := 9 * PlayerSim.TILE
	var rows: Array = []
	var base := 0.0
	for c in WINDOWS:
		var s := PlayerSim.new(map)
		s.coyote_ticks = c
		s.buffer_ticks = 0
		s.place_at_cell(Vector2i(2, 8))
		var probe = s.clone()
		var last := -1
		while probe.tick < 600:
			if probe.on_floor:
				last = probe.tick
			elif last >= 0:
				break
			probe.step(PlayerSim.RIGHT, PlayerSim.TICK)
		var press: int = last + c
		var reach := NAN
		while s.tick < 600 and not s.dead:
			var feet_before := s.feet_y()
			var x_before := s.x
			s.step(PlayerSim.RIGHT | (PlayerSim.JUMP if s.tick >= press and s.tick < press + InputBot.HOLD_TICKS else 0), PlayerSim.TICK)
			if s.jump_count > 0 and s.vy > 0.0 and feet_before <= top and s.feet_y() > top:
				var f := (top - feet_before) / (s.feet_y() - feet_before)
				reach = lerpf(x_before, s.x, f) + s.width - edge_x
				break
		if c == 0:
			base = reach
		rows.append({"coyote": c, "reach_px": reach, "extra_reach_px": reach - base, "jumped": s.jump_count > 0})
	return rows


## A press made b ticks before landing is held for HOLD_TICKS, so by the time the
## buffered jump fires part of the hold is already spent: the jump comes out lower.
func buffer_cost_table() -> Array:
	var map = _flat_map(40, 0)
	var top := 9 * PlayerSim.TILE
	var rows: Array = []
	var base := 0.0
	for b in WINDOWS:
		var s := PlayerSim.new(map)
		s.coyote_ticks = 0
		s.buffer_ticks = b
		s.place_at_cell(Vector2i(10, 3))
		s.on_floor = false
		var probe = s.clone()
		while not probe.on_floor and probe.tick < 600:
			probe.step(0, PlayerSim.TICK)
		var press: int = probe.tick - b
		var min_feet := INF
		while s.tick < press + 120:
			s.step(PlayerSim.JUMP if s.tick >= press and s.tick < press + InputBot.HOLD_TICKS else 0, PlayerSim.TICK)
			if s.jump_count > 0:
				min_feet = minf(min_feet, s.feet_y())
		var apex := top - min_feet
		if b == 0:
			base = apex
		rows.append({"buffer": b, "apex_px": apex, "apex_loss_px": base - apex})
	return rows


# ---------------------------------------------------------------- experiment 3

## Per-level difficulty: the seeded bot replays each level's solver plan with Gaussian
## timing error on every jump press (no deaths allowed, no checkpoints). Clear rate per
## level and per jump; medal thresholds come from the solver's time (see solve_levels.gd).
func run_levels(seed: int) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var attempts := 20 if quick else 200
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var levels: Array = []
	var ticks := 0
	for li in Solver.DEFAULT_LEVELS.size():
		var map = TilemapData.load_file(Solver.DEFAULT_LEVELS[li])
		var plan: Array = []
		for part in str(map.meta.get("demo", "")).split(",", false):
			var pr := part.split(":")
			plan.append([int(pr[0]), int(pr[1])])
		var jump_idx: Array = []
		for k in plan.size():
			if plan[k][1] > 0:
				jump_idx.append(k)
		var reach := PackedInt32Array()
		var clear := PackedInt32Array()
		reach.resize(jump_idx.size())
		clear.resize(jump_idx.size())
		reach.fill(0)
		clear.fill(0)
		var finished := 0
		var memo := {}
		for a in attempts:
			var p2: Array = []
			var errs: Array = []
			for k in plan.size():
				var e := 0
				if plan[k][1] > 0:
					e = clampi(int(round(rng.randfn(0.0, InputBot.SIGMA_MS) * 60.0 / 1000.0)), -InputBot.MAX_ERR_TICKS, InputBot.MAX_ERR_TICKS)
				errs.append(e)
				p2.append([plan[k][0] + e, plan[k][1]])
			var key := str(errs)
			var r: Dictionary
			if memo.has(key):
				r = memo[key]
			else:
				r = _attempt_level(map, p2)
				ticks += r.ticks
				memo[key] = r
			if r.finished:
				finished += 1
			for j in jump_idx.size():
				var pt: int = p2[jump_idx[j]][0]
				var next_t: int = p2[jump_idx[j + 1]][0] if j + 1 < jump_idx.size() else 1 << 30
				if r.finished or r.end_tick > pt:
					reach[j] += 1
					if r.finished or r.end_tick > next_t:
						clear[j] += 1
		var jumps: Array = []
		for j in jump_idx.size():
			jumps.append({"tick": plan[jump_idx[j]][0], "reached": reach[j], "cleared": clear[j],
				"clear_rate": float(clear[j]) / reach[j] if reach[j] > 0 else NAN})
		var par: int = int(map.meta.get("par", "-1"))
		levels.append({"file": Solver.DEFAULT_LEVELS[li].get_file(), "name": map.name, "theme": str(map.meta.get("theme", "")),
			"order": li, "attempts": attempts, "clear_rate": float(finished) / attempts, "jumps": jumps,
			"par_ticks": par, "medal_seconds": Solver.medal_seconds(par) if par > 0 else [], "medal_factors": Solver.MEDAL_FACTORS})
	var out := _meta("levels", seed, Time.get_ticks_msec() - t0)
	out.merge({"bot": InputBot.params(), "physics": _physics(), "levels": levels, "counters": {"sim_ticks": ticks}})
	return out


func _attempt_level(map, plan: Array) -> Dictionary:
	var s := PlayerSim.new(map)
	s.coyote_ticks = 6
	s.buffer_ticks = 8
	s.place_at_cell(map.spawn)
	while s.tick < 3600 and not s.dead and not s.finished:
		s.step(Solver.plan_input(plan, s.tick), PlayerSim.TICK)
	return {"finished": s.finished, "end_tick": s.tick, "ticks": s.tick}


# ---------------------------------------------------------------- experiment 2

static func scenario_input(t: float) -> int:
	var inp := PlayerSim.RIGHT
	for j in JUMPS:
		if t >= j.x and t < j.y:
			inp |= PlayerSim.JUMP
	return inp


func run_timestep(seed: int) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var reps := 2 if quick else 20
	var map = _flat_map(220, 0)
	var ground_y := 9 * PlayerSim.TILE
	var runs: Array = []
	var steps := 0
	# Live play: input is polled once per render frame from a timeline in seconds.
	for mode in Replay.MODES:
		for fps in FPS_LIST:
			var vel_sd: Array = []
			var vel_mean: Array = []
			var apex: Array = []
			for k in reps:
				var frames := FrameClock.frame_times(fps, SCENARIO_SECONDS + 0.5, seed * 1000 + k * 7 + int(fps))
				var s := PlayerSim.new(map)
				s.place_at_cell(Vector2i(2, 8))
				var r := Replay.drive(s, mode, frames, func(t: float, _k: int, _st: float) -> int: return scenario_input(t), SCENARIO_SECONDS)
				steps += r.steps
				var speeds: Array = []
				for i in range(1, r.frame_t.size()):
					if r.frame_t[i - 1] >= STEADY_RUN.x and r.frame_t[i] <= STEADY_RUN.y:
						speeds.append((r.disp_x[i] - r.disp_x[i - 1]) / r.frame_dt[i])
				vel_sd.append(_sd(speeds))
				vel_mean.append(_mean(speeds))
				apex.append(ground_y - (r.min_y + s.height))
			runs.append({"mode": mode, "fps": fps, "reps": reps,
				"vel_sd": _mean(vel_sd), "vel_mean": _mean(vel_mean),
				"apex_mean": _mean(apex), "apex_sd": _sd(apex), "apex_min": apex.min(), "apex_max": apex.max()})

	# Replay: record per-tick inputs from one fixed-step session at 60 fps, then play it back.
	var rec := Replay.new()
	rec.start_cell = Vector2i(2, 8)
	var rs = rec.new_sim(map)
	var ref_frames := FrameClock.frame_times(60.0, SCENARIO_SECONDS + 0.5, seed * 1000 + 999)
	var recorder := func(t: float, _k: int, _st: float) -> int:
		var inp := scenario_input(t)
		rec.record(inp)
		return inp
	Replay.drive(rs, "fixed_interp", ref_frames, recorder, SCENARIO_SECONDS)
	var ref_hash: String = rs.state_hash()
	var replays: Array = []
	for mode in Replay.MODES:
		for fps in FPS_LIST:
			var matches := 0
			var div: Array = []
			var hashes: Array = []
			for k in reps:
				var frames := FrameClock.frame_times(fps, SCENARIO_SECONDS + 1.0, seed * 1000 + 500 + k * 7 + int(fps))
				var r := rec.play_frames(map, mode, frames)
				steps += r.steps
				var h: String = r.sim.state_hash()
				hashes.append(h)
				if h == ref_hash:
					matches += 1
				div.append(Vector2(r.sim.x - rs.x, r.sim.y - rs.y).length())
			replays.append({"mode": mode, "fps": fps, "reps": reps, "hash_match_rate": float(matches) / reps,
				"divergence_px_mean": _mean(div), "divergence_px_max": div.max(), "first_hash": hashes[0]})
	var out := _meta("timestep", seed, Time.get_ticks_msec() - t0)
	out.merge({
		"fps": FPS_LIST, "modes": Replay.MODES, "frame_jitter_sd": FrameClock.JITTER_SD,
		"scenario_seconds": SCENARIO_SECONDS, "steady_run_window_s": [STEADY_RUN.x, STEADY_RUN.y],
		"physics": _physics(), "runs": runs,
		"replay": {"reference": "fixed_interp at 60 fps", "ticks": rec.inputs.size(), "reference_hash": ref_hash, "runs": replays},
		"counters": {"sim_steps": steps},
	})
	return out


static func _mean(xs: Array) -> float:
	if xs.is_empty():
		return NAN
	var s := 0.0
	for v in xs:
		s += v
	return s / xs.size()


static func _sd(xs: Array) -> float:
	if xs.size() < 2:
		return 0.0
	var m := _mean(xs)
	var s := 0.0
	for v in xs:
		s += (v - m) * (v - m)
	return sqrt(s / (xs.size() - 1))
