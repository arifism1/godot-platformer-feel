extends SceneTree
## Level solver: proves every game level can be finished by holding RIGHT and pressing
## jump at well-chosen ticks (greedy search with one-jump lookahead, deterministic sim).
## Usage: godot --headless --path . -s res://bench/solve_levels.gd [-- --levels res://levels/w1-1.txt,...]
## Prints per level: solved, finish tick, jumps; exits 1 if any level is unsolved.

const TilemapData = preload("res://sim/tilemap_data.gd")
const PlayerSim = preload("res://sim/player_sim.gd")

const DEFAULT_LEVELS := ["res://levels/w1-1.txt", "res://levels/w1-2.txt", "res://levels/w1-3.txt"]
const HOLDS := [18, 8]
const LOOKBACK := 30
const BEAM := 4
const STUCK_TICKS := 45
const MAX_TICKS := 3600


func _initialize() -> void:
	var levels: Array = DEFAULT_LEVELS
	var args := OS.get_cmdline_user_args()
	if args.has("--levels"):
		levels = Array(args[args.find("--levels") + 1].split(","))
	var all_ok := true
	for path in levels:
		var map = TilemapData.load_file(path)
		var r := solve(map)
		all_ok = all_ok and r.finished
		print("%-16s solved=%s finish_tick=%d jumps=%d reached_x=%.0f/%.0f" % [map.name, r.finished, r.finish_tick, r.plan.size(), r.max_x, map.width_px()])
		if args.has("--write") and r.finished:
			_write_demo(path, r.plan)
	quit(0 if all_ok else 1)


## Stores the solution as "; demo: tick:hold,..." in the level file (used by the attract/demo mode).
static func _write_demo(path: String, plan: Array) -> void:
	var parts: PackedStringArray = []
	for p in plan:
		parts.append("%d:%d" % [p[0], p[1]])
	var f := FileAccess.open(path, FileAccess.READ)
	var lines := f.get_as_text().split("\n")
	f.close()
	var out: PackedStringArray = []
	var inserted := false
	for l in lines:
		if l.begins_with("; demo:"):
			continue
		if not inserted and not l.begins_with(";"):
			out.append("; demo: " + ",".join(parts))
			inserted = true
		out.append(l)
	var w := FileAccess.open(path, FileAccess.WRITE)
	w.store_string("\n".join(out))
	w.close()


static func simulate(map, plan: Array) -> Dictionary:
	var s := PlayerSim.new(map)
	s.coyote_ticks = 6
	s.buffer_ticks = 8
	s.place_at_cell(map.spawn)
	var best_x: float = s.x
	var best_tick := 0
	while s.tick < MAX_TICKS:
		var inp := PlayerSim.RIGHT
		for p in plan:
			if s.tick >= p[0] and s.tick < p[0] + p[1]:
				inp |= PlayerSim.JUMP
		s.step(inp, PlayerSim.TICK)
		if s.finished:
			return {"finished": true, "finish_tick": s.finish_tick, "end": s.tick, "max_x": s.x, "plan": plan}
		if s.dead:
			break
		if s.x > best_x + 0.5:
			best_x = s.x
			best_tick = s.tick
		elif s.tick - best_tick > STUCK_TICKS:
			break
	return {"finished": false, "finish_tick": -1, "end": mini(s.tick, best_tick + 1), "max_x": best_x, "plan": plan}


static func score(r: Dictionary) -> float:
	return 1e9 - r.finish_tick if r.finished else r.max_x


## Beam search over "press jump at tick p, hold h ticks", extending each plan just
## before the point where it died or got stuck.
static func solve(map) -> Dictionary:
	var beam: Array = [simulate(map, [])]
	var best: Dictionary = beam[0]
	var stale := 0
	for iter in 60:
		var cands: Array = []
		for res in beam:
			if res.finished:
				return res
			var plan: Array = res.plan
			var floor_tick := 0
			if plan.size() > 0:
				floor_tick = plan[plan.size() - 1][0] + plan[plan.size() - 1][1] + 1
			for p in range(res.end, maxi(floor_tick, res.end - LOOKBACK) - 1, -1):
				for h in HOLDS:
					var cand := plan.duplicate()
					cand.append([p, h])
					cands.append(simulate(map, cand))
		cands.sort_custom(func(a, b) -> bool: return score(a) > score(b) or (score(a) == score(b) and a.end > b.end))
		beam.clear()
		var seen := {}
		for r in cands:
			var key := "%d|%d" % [int(r.max_x), r.end]
			if seen.has(key):
				continue
			seen[key] = true
			beam.append(r)
			if beam.size() >= BEAM:
				break
		if beam.is_empty():
			return best
		if score(beam[0]) > score(best) + 0.5:
			best = beam[0]
			stale = 0
		else:
			stale += 1
			if stale >= 4:
				return best
		if beam[0].finished:
			return beam[0]
	return best
