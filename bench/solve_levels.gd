extends SceneTree
## Level solver: proves every game level can be finished by holding RIGHT and pressing
## jump at well-chosen ticks (greedy search with one-jump lookahead, deterministic sim).
## Usage: godot --headless --path . -s res://bench/solve_levels.gd [-- --levels res://levels/w1-1.txt,...]
## Prints per level: solved, finish tick, jumps; exits 1 if any level is unsolved.

const TilemapData = preload("res://sim/tilemap_data.gd")
const PlayerSim = preload("res://sim/player_sim.gd")

const DEFAULT_LEVELS := ["res://levels/w1-1.txt", "res://levels/w1-2.txt", "res://levels/w1-3.txt", "res://levels/w1-4.txt",
	"res://levels/w2-1.txt", "res://levels/w2-2.txt", "res://levels/w2-3.txt", "res://levels/w2-4.txt"]
## Actions tried before each failure point: jump with a hold of N ticks (N > 0) or stand still for -N ticks.
const HOLDS := [18, 8, -40]
const LOOKBACK := 30
const BEAM := 3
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
		if r.finished:
			r = center(map, r)
		all_ok = all_ok and r.finished
		print("%-16s solved=%s finish_tick=%d jumps=%d reached_x=%.0f/%.0f" % [map.name, r.finished, r.finish_tick, r.plan.size(), r.max_x, map.width_px()])
		if args.has("--write") and r.finished:
			_write_demo(path, r.plan, r.finish_tick)
	quit(0 if all_ok else 1)


## Stores the solution as "; demo: tick:hold,..." in the level file (used by the attract/demo mode).
## Medal rule: thresholds are the solver's frame-perfect time times these factors,
## rounded up to the next half second (gold, silver, bronze).
const MEDAL_FACTORS := [1.25, 1.6, 2.2]


static func medal_seconds(finish_tick: int) -> Array:
	var out: Array = []
	for f in MEDAL_FACTORS:
		out.append(ceilf(finish_tick / 60.0 * f * 2.0) / 2.0)
	return out


static func _write_demo(path: String, plan: Array, finish_tick: int) -> void:
	var parts: PackedStringArray = []
	for p in plan:
		parts.append("%d:%d" % [p[0], p[1]])
	var f := FileAccess.open(path, FileAccess.READ)
	var lines := f.get_as_text().split("\n")
	f.close()
	var out: PackedStringArray = []
	var inserted := false
	var m := medal_seconds(finish_tick)
	for l in lines:
		if l.begins_with("; demo:") or l.begins_with("; medals:") or l.begins_with("; par:"):
			continue
		if not inserted and not l.begins_with(";"):
			out.append("; par: %d" % finish_tick)
			out.append("; medals: %s,%s,%s" % [m[0], m[1], m[2]])
			out.append("; demo: " + ",".join(parts))
			inserted = true
		out.append(l)
	var w := FileAccess.open(path, FileAccess.WRITE)
	w.store_string("\n".join(out))
	w.close()


## Input of a plan at a tick: RIGHT, plus JUMP inside jump windows, nothing inside waits.
static func plan_input(plan: Array, tick: int) -> int:
	var inp := PlayerSim.RIGHT
	for p in plan:
		var n: int = absi(p[1])
		if tick >= p[0] and tick < p[0] + n:
			if p[1] > 0:
				inp |= PlayerSim.JUMP
			else:
				inp = 0
	return inp


static func simulate(map, plan: Array) -> Dictionary:
	var s := PlayerSim.new(map)
	s.coyote_ticks = 6
	s.buffer_ticks = 8
	s.place_at_cell(map.spawn)
	var best_x: float = s.x
	var best_y: float = s.y
	var best_tick := 0
	var last_floor := 0
	while s.tick < MAX_TICKS:
		s.step(plan_input(plan, s.tick), PlayerSim.TICK)
		if s.finished:
			return {"finished": true, "finish_tick": s.finish_tick, "end": s.tick, "max_x": s.x, "plan": plan}
		if s.dead:
			# Decisions that matter happen around the last ground contact, not mid-fall.
			return {"finished": false, "finish_tick": -1, "end": mini(s.tick, last_floor + 8), "max_x": best_x, "plan": plan}
		if s.on_floor:
			last_floor = s.tick
		if s.x > best_x + 0.5 or s.y < best_y - 0.5:
			best_x = maxf(best_x, s.x)
			best_y = minf(best_y, s.y)
			best_tick = s.tick
		elif s.tick - best_tick > STUCK_TICKS + _waiting(plan, s.tick):
			break
	return {"finished": false, "finish_tick": -1, "end": mini(s.tick, best_tick + 1), "max_x": best_x, "plan": plan}


static func _waiting(plan: Array, tick: int) -> int:
	for p in plan:
		if p[1] < 0 and tick >= p[0] and tick < p[0] - p[1] + STUCK_TICKS:
			return -p[1]
	return 0


static func score(r: Dictionary) -> float:
	return 1e9 - r.finish_tick if r.finished else r.max_x


## Robustness pass: slide each jump press to the middle of the range of ticks that still
## finishes the level (other presses fixed). Frame-perfect plans become forgiving ones,
## so the difficulty bot measures the level, not the luck of the search.
static func center(map, res: Dictionary) -> Dictionary:
	var plan: Array = res.plan.duplicate(true)
	for k in plan.size():
		if plan[k][1] <= 0:
			continue
		var lo_lim: int = plan[k - 1][0] + absi(plan[k - 1][1]) + 1 if k > 0 else 0
		var hi_lim: int = plan[k + 1][0] - plan[k][1] - 1 if k + 1 < plan.size() else 1 << 20
		var ok: Array = []
		for d in range(-10, 11):
			var t: int = plan[k][0] + d
			if t < lo_lim or t > hi_lim:
				continue
			var cand := plan.duplicate(true)
			cand[k][0] = t
			if simulate(map, cand).finished:
				ok.append(d)
		if ok.has(0):
			var a := 0
			var b := 0
			while ok.has(a - 1):
				a -= 1
			while ok.has(b + 1):
				b += 1
			plan[k][0] += (a + b) / 2
	var r := simulate(map, plan)
	return r if r.finished else res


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
				floor_tick = plan[plan.size() - 1][0] + absi(plan[plan.size() - 1][1]) + 1
			for p in range(res.end, maxi(floor_tick, res.end - LOOKBACK) - 1, -1):
				for h in HOLDS:
					var cand := plan.duplicate()
					cand.append([p, h])
					cands.append(simulate(map, cand))
		cands.sort_custom(func(a, b) -> bool: return score(a) > score(b) or (score(a) == score(b) and a.end < b.end))
		beam.clear()
		var seen := {}
		for r in cands:
			var key := "%d" % int(r.max_x / 4.0)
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
