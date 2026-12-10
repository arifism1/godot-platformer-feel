extends SceneTree
## Level calibration report: for each hard jump, which single-press timing errors
## (in ticks, other presses perfect) still succeed with no windows and with 10/10 windows.
## Usage: godot --headless --path . -s res://bench/calibrate.gd

const TilemapData = preload("res://sim/tilemap_data.gd")
const InputBot = preload("res://sim/input_bot.gd")
const LEVELS := ["res://levels/01_gaps.txt", "res://levels/02_pillars.txt", "res://levels/03_mixed.txt"]


func _initialize() -> void:
	var bot := InputBot.new(1)
	for path in LEVELS:
		var map = TilemapData.load_file(path)
		if map == null:
			continue
		for trial in map.trials:
			var kinds := bot.plan(map, trial)
			var ideal := bot.run_trial(map, trial, kinds, _zeros(kinds.size()), 0, 0)
			var line := "%-14s kinds=%s ideal=%s" % [trial.id, str(kinds), ideal.success]
			for j in kinds.size():
				for w in [0, 10]:
					var ok: Array = []
					for e in range(-15, 16):
						var errs := _zeros(kinds.size())
						errs[j] = e
						if bot.run_trial(map, trial, kinds, errs, w, w).success:
							ok.append(e)
					line += "  j%d/w%d:[%s..%s]n=%d" % [j, w, str(ok.min()) if ok.size() else "-", str(ok.max()) if ok.size() else "-", ok.size()]
			print(line)
	quit(0)


func _zeros(n: int) -> PackedInt32Array:
	var a := PackedInt32Array()
	a.resize(n)
	a.fill(0)
	return a
