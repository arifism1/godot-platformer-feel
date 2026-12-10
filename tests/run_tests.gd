extends SceneTree
## Headless tests. Run: godot --headless --path . -s res://tests/run_tests.gd
## Exit code 0 when every check passes, 1 otherwise.

const TilemapData = preload("res://sim/tilemap_data.gd")
const PlayerSim = preload("res://sim/player_sim.gd")
const Replay = preload("res://sim/replay.gd")
const FrameClock = preload("res://sim/frame_clock.gd")
const InputBot = preload("res://sim/input_bot.gd")

const LEVELS := ["res://levels/01_gaps.txt", "res://levels/02_pillars.txt", "res://levels/03_mixed.txt"]

var passed := 0
var failed := 0


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	test_levels_parse()
	test_replay_hash_matches_recording()
	test_fixed_step_replay_is_fps_independent()
	test_variable_dt_diverges()
	test_coyote_window_is_exact()
	test_buffer_window_is_exact()
	test_hard_jumps_solvable_with_perfect_timing()
	test_bot_is_seeded()
	test_crumble_blocks()
	test_moving_platform_carries_and_replays()
	test_saws_kill_and_move_deterministically()
	test_respawn_restores_crumbles()
	print("\n%d passed, %d failed (%d ms)" % [passed, failed, Time.get_ticks_msec() - t0])
	quit(0 if failed == 0 else 1)


func check(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("  ok   ", what)
	else:
		failed += 1
		print("  FAIL ", what)


func load_level(i: int):
	return TilemapData.load_file(LEVELS[i])


## A scripted, human-like input sequence on level 1: run, jump, stop, turn back, short hop.
func scripted_recording(map) -> Replay:
	var rec := Replay.new()
	rec.start_cell = map.spawn
	var edge := last_floor_tick(rec.new_sim(map))  # jump the first gap 2 ticks before its edge
	for t in 420:
		var inp := 0
		if t < 260 or t >= 330:
			inp |= PlayerSim.RIGHT
		elif t >= 290:
			inp |= PlayerSim.LEFT
		if (t >= edge - 2 and t < edge + 16) or (t >= 150 and t < 156) or (t >= 300 and t < 318):
			inp |= PlayerSim.JUMP
		rec.record(inp)
	return rec


func test_levels_parse() -> void:
	print("levels")
	for i in LEVELS.size():
		var m = load_level(i)
		check(m != null and m.cols > 40 and m.rows >= 10, "%s parses (%dx%d)" % [LEVELS[i].get_file(), m.cols, m.rows])
		check(m.trials.size() == 3, "%s has 3 hard-jump trials" % m.name)


func test_replay_hash_matches_recording() -> void:
	print("replay")
	var map = load_level(0)
	var rec := scripted_recording(map)
	# "Live" run: step while recording.
	var live = rec.new_sim(map)
	for inp in rec.inputs:
		live.step(inp, PlayerSim.TICK)
	var replayed = rec.play_ticks(map)
	check(live.state_hash() == replayed.state_hash(), "replay end-state hash equals recording (%s)" % live.state_hash())
	check(live.jump_count >= 2, "recording contains jumps (%d)" % live.jump_count)


func test_fixed_step_replay_is_fps_independent() -> void:
	print("fixed timestep")
	var map = load_level(0)
	var rec := scripted_recording(map)
	var ref: String = rec.play_ticks(map).state_hash()
	for mode in ["fixed_interp", "fixed"]:
		for fps in [30.0, 60.0, 144.0]:
			var frames := FrameClock.frame_times(fps, rec.duration() + 1.0, 7 + int(fps))
			var r := rec.play_frames(map, mode, frames)
			check(r.sim.state_hash() == ref, "%s replay at %d fps (jittered) gives the recorded hash" % [mode, fps])


func test_variable_dt_diverges() -> void:
	print("variable timestep")
	var map = load_level(0)
	var rec := scripted_recording(map)
	var ref = rec.play_ticks(map)
	for fps in [30.0, 60.0, 144.0]:
		var frames := FrameClock.frame_times(fps, rec.duration() + 1.0, 7 + int(fps))
		var r := rec.play_frames(map, "variable", frames)
		var px := Vector2(r.sim.x - ref.x, r.sim.y - ref.y).length()
		print("       variable dt at %d fps: final position differs by %.3f px" % [fps, px])
		check(r.sim.state_hash() != ref.state_hash() and px > 0.0, "variable dt at %d fps diverges from the recording" % fps)


## Finds the last tick that starts on the floor before the runner walks off the ledge.
func last_floor_tick(s) -> int:
	var probe = s.clone()
	var last := -1
	while probe.tick < 600:
		if probe.on_floor:
			last = probe.tick
		elif last >= 0:
			return last
		probe.step(PlayerSim.RIGHT, PlayerSim.TICK)
	return -1


func test_coyote_window_is_exact() -> void:
	print("coyote time")
	var map = load_level(0)
	var start: Vector2i = map.trials[0].start
	for k in [0, 2, 4, 6]:
		for extra in [0, 1]:
			var s = PlayerSim.new(map)
			s.coyote_ticks = k
			s.buffer_ticks = 0
			s.place_at_cell(start)
			var press: int = last_floor_tick(s) + k + extra
			while s.tick <= press + 2:
				s.step(PlayerSim.RIGHT | (PlayerSim.JUMP if s.tick >= press else 0), PlayerSim.TICK)
			var jumped: bool = s.jump_count == 1
			if extra == 0:
				check(jumped, "coyote %d: press %d ticks after leaving the ledge jumps" % [k, k])
			else:
				check(not jumped, "coyote %d: press %d ticks after leaving does not jump" % [k, k + 1])


func test_buffer_window_is_exact() -> void:
	print("jump buffer")
	var map = load_level(0)
	for k in [0, 2, 4, 6]:
		for extra in [0, 1]:
			var s = PlayerSim.new(map)
			s.coyote_ticks = 0
			s.buffer_ticks = k
			s.place_at_cell(Vector2i(map.spawn.x, 2))  # mid-air above the spawn
			s.on_floor = false
			var probe = s.clone()
			while not probe.on_floor and probe.tick < 600:
				probe.step(0, PlayerSim.TICK)
			var land: int = probe.tick  # first tick that starts on the floor
			var press: int = land - k - extra
			while s.tick <= land + 1:
				s.step(PlayerSim.JUMP if s.tick >= press and s.tick < press + 3 else 0, PlayerSim.TICK)
			var jumped: bool = s.jump_count == 1
			if extra == 0:
				check(jumped and s.last_jump_tick == land, "buffer %d: press %d ticks before landing jumps on landing" % [k, k])
			else:
				check(not jumped, "buffer %d: press %d ticks before landing is dropped" % [k, k + 1])


func test_hard_jumps_solvable_with_perfect_timing() -> void:
	print("hard jumps")
	var bot := InputBot.new(1)
	for i in LEVELS.size():
		var map = load_level(i)
		for trial in map.trials:
			var kinds := bot.plan(map, trial)
			var zeros := PackedInt32Array()
			zeros.resize(kinds.size())
			zeros.fill(0)
			var r := bot.run_trial(map, trial, kinds, zeros, 0, 0)
			check(kinds.size() > 0 and r.success, "%s solvable with perfect timing and no windows (%s)" % [trial.id, ",".join(kinds)])


func test_bot_is_seeded() -> void:
	print("input bot")
	var a := InputBot.new(101)
	var b := InputBot.new(101)
	var c := InputBot.new(102)
	var kinds := ["edge", "land", "land"]
	var same := true
	var differs := false
	for i in 50:
		var ea := a.sample_errors(kinds)
		var eb := b.sample_errors(kinds)
		var ec := c.sample_errors(kinds)
		same = same and ea == eb
		differs = differs or ea != ec
	check(same, "same seed gives the same timing errors")
	check(differs, "different seeds give different timing errors")


func run_inputs(map, cell: Vector2i, inputs: PackedInt32Array):
	var s = PlayerSim.new(map)
	s.coyote_ticks = 6
	s.buffer_ticks = 8
	s.place_at_cell(cell)
	for inp in inputs:
		s.step(inp, PlayerSim.TICK)
	return s


func const_inputs(v: int, n: int) -> PackedInt32Array:
	var a := PackedInt32Array()
	a.resize(n)
	a.fill(v)
	return a


func test_crumble_blocks() -> void:
	print("crumbling blocks")
	var map = TilemapData.from_text("\n".join(["      ", "      ", "  S   ", "######", "  %%  ", "      ", "      "]), "crumble")
	# Stand on the crumble row: a 2-wide crumble under solid? Build directly: spawn above crumbles.
	map = TilemapData.from_text("\n".join(["        ", "   S    ", "  %%%%  ", "        ", "        ", "        "]), "crumble")
	var s = run_inputs(map, map.spawn, const_inputs(0, PlayerSim.CRUMBLE_DELAY - 2))
	check(s.on_floor and not s.dead, "a crumbling block holds you at first")
	s = run_inputs(map, map.spawn, const_inputs(0, PlayerSim.CRUMBLE_DELAY + 40))
	check(s.dead or s.y > 3 * PlayerSim.TILE, "it breaks %d ticks after you stand on it and you fall" % PlayerSim.CRUMBLE_DELAY)
	var a = run_inputs(map, map.spawn, const_inputs(0, 90))
	var b = run_inputs(map, map.spawn, const_inputs(0, 90))
	check(a.state_hash() == b.state_hash() and a.crumble == b.crumble, "crumble state is deterministic")


func test_moving_platform_carries_and_replays() -> void:
	print("moving platforms")
	var map = TilemapData.from_text("\n".join(["; mover_range: 4", "          ", "  S       ", "  >>>     ", "          ", "          "]), "lift")
	var s = run_inputs(map, map.spawn, const_inputs(0, 40))
	check(s.riding == 0 and s.on_floor, "standing on a platform rides it")
	var expected: float = map.platform_pos(0, 40).x - map.platform_pos(0, 1).x
	var moved: float = s.x - ((map.spawn.x) * PlayerSim.TILE + (PlayerSim.TILE - s.width) * 0.5)
	check(absf(moved - expected) < 1.0, "the platform carries you (%.1f px vs %.1f px)" % [moved, expected])
	var rec := Replay.new()
	rec.start_cell = map.spawn
	for t in 300:
		rec.record(PlayerSim.RIGHT if t > 120 and t < 150 else (PlayerSim.JUMP if t > 200 and t < 210 else 0))
	var ref: String = rec.play_ticks(map).state_hash()
	var r := rec.play_frames(map, "fixed_interp", FrameClock.frame_times(144.0, rec.duration() + 1.0, 5))
	check(r.sim.state_hash() == ref, "platform replay hash is fps independent")


func test_saws_kill_and_move_deterministically() -> void:
	print("saws")
	var map = TilemapData.from_text("\n".join(["; saw_range: 3", "            ", "  S   O     ", "############", "            "]), "saw")
	var s = run_inputs(map, map.spawn, const_inputs(PlayerSim.RIGHT, 60))
	check(s.dead, "running into a saw kills")
	var m2 = TilemapData.from_text("\n".join(["; saw_range: 3", "            ", "  Q         ", "            "]), "saw2")
	check(m2.saw_center(0, 0) == m2.saw_center(0, 120) and m2.saw_center(0, 30) != m2.saw_center(0, 0), "moving saws follow a fixed ping-pong path")


func test_respawn_restores_crumbles() -> void:
	print("respawn")
	var map = TilemapData.from_text("\n".join(["          ", "  K       ", "  %%%     ", "          ", "          ", "          "]), "cp")
	var s = PlayerSim.new(map)
	s.auto_respawn = true
	s.place_at_cell(map.checkpoints[0])
	s.checkpoint = 0
	var died := false
	for t in 400:
		s.step(0, PlayerSim.TICK)
		if "death" in s.events:
			died = true
		if died and "respawn" in s.events:
			break
	check(died and not s.dead and s.crumble.count(0) == s.crumble.size(), "respawning on a crumbled checkpoint restores the blocks")
