extends Node2D
## Playable demo. The sim runs at a fixed 60 Hz from an accumulator; this node only
## reads sim state and draws it, interpolated between the last two ticks.
## Controls: arrows / A-D move, Space / Z / W jump, R restart, G ghost, B bot demo, 1-3 level.
## Starts in bot-demo mode: the seeded benchmark bot attempts each hard jump; its input
## tape is computed headlessly by the sim, then replayed here tick by tick.

const TilemapData = preload("res://sim/tilemap_data.gd")
const PlayerSim = preload("res://sim/player_sim.gd")
const FixedStepper = preload("res://sim/fixed_stepper.gd")
const Replay = preload("res://sim/replay.gd")
const Hud = preload("res://game/hud.gd")
const InputBot = preload("res://sim/input_bot.gd")

const LEVELS := ["res://levels/01_gaps.txt", "res://levels/02_pillars.txt", "res://levels/03_mixed.txt"]
## Demo defaults for the jump windows, in 60 Hz ticks (see results/summary.json).
const COYOTE_TICKS := 6
const BUFFER_TICKS := 6

const C_TILE := Color("#21262d")
const C_TILE_TOP := Color("#3fb950")
const C_PLAYER := Color("#58a6ff")
const C_GHOST := Color(0.94, 0.53, 0.24, 0.35)
const C_MARK := Color("#d29922")
const C_GOAL := Color("#f778ba")

var level_index := 0
var map
var sim
var stepper := FixedStepper.new()
var prev := Vector2.ZERO
var render_pos := Vector2.ZERO
var recording := Replay.new()
var ghost_rec: Replay = null
var ghost
var ghost_prev := Vector2.ZERO
var ghost_render := Vector2.ZERO
var show_ghost := true
var attempt := 1
var cleared_tick := -1
var frame_ms := PackedFloat32Array()
var trail := PackedVector2Array()
var frames := 0
var camera := Camera2D.new()
var hud := Hud.new()
var bot_mode := true
var bot := InputBot.new(1)
var bot_trial := 0
var bot_tape := PackedInt32Array()
var bot_info := ""
var bot_hold := 0
var screenshot_path := ""  # --screenshot <png>: save one frame after ~2 s and quit (README capture)


func _ready() -> void:
	add_child(camera)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud.game = self
	layer.add_child(hud)
	var args := OS.get_cmdline_user_args()
	if args.has("--screenshot"):
		screenshot_path = args[args.find("--screenshot") + 1]
	load_level(0)


func load_level(i: int) -> void:
	level_index = i
	map = TilemapData.load_file(LEVELS[i])
	ghost_rec = null
	ghost = null
	attempt = 1
	bot_trial = 0
	if bot_mode:
		start_bot_attempt(false)
	else:
		restart(false)


## Bot demo: pick the next hard jump, sample timing errors, let the sim play the attempt
## headlessly to get its input tape, then replay that tape live from the same start.
func start_bot_attempt(keep_ghost := true) -> void:
	var trial: Dictionary = map.trials[(bot_trial / 2) % map.trials.size()]  # two tries per jump, so the ghost overlaps
	bot_trial += 1
	var kinds := bot.plan(map, trial)
	var errors := bot.sample_errors(kinds)
	var r := bot.run_trial(map, trial, kinds, errors, COYOTE_TICKS, BUFFER_TICKS, false, true)
	bot_tape = r.inputs
	bot_hold = 0
	var errs: Array = []
	for e in errors:
		errs.append("%+d" % e)
	bot_info = "%s  press error %s ticks  ->  %s" % [trial.id, "/".join(errs), "clears" if r.success else "misses"]
	restart(keep_ghost, trial.start)


func restart(keep_ghost := true, start := Vector2i(-1, -1)) -> void:
	if keep_ghost and recording.inputs.size() > 30:
		ghost_rec = recording
	recording = Replay.new()
	recording.start_cell = start if start.x >= 0 else map.spawn
	recording.coyote_ticks = COYOTE_TICKS
	recording.buffer_ticks = BUFFER_TICKS
	sim = recording.new_sim(map)
	prev = Vector2(sim.x, sim.y)
	render_pos = prev
	if ghost_rec != null:
		ghost = ghost_rec.new_sim(map)
		ghost_prev = Vector2(ghost.x, ghost.y)
		ghost_render = ghost_prev
	stepper.reset()
	trail.clear()
	cleared_tick = -1


func poll_input() -> int:
	var inp := 0
	if Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A):
		inp |= PlayerSim.LEFT
	if Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D):
		inp |= PlayerSim.RIGHT
	if Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_Z) \
			or Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		inp |= PlayerSim.JUMP
	return inp


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if bot_mode and k.physical_keycode in [KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D, KEY_SPACE, KEY_Z, KEY_W, KEY_UP]:
		bot_mode = false  # any movement key hands control to the player
		ghost_rec = null
		ghost = null
		restart(false)
		return
	match k.physical_keycode:
		KEY_B:
			bot_mode = not bot_mode
			if bot_mode:
				start_bot_attempt()
			else:
				restart()
		KEY_R:
			attempt += 1
			if bot_mode:
				start_bot_attempt()
			else:
				restart()
		KEY_G:
			show_ghost = not show_ghost
		KEY_1, KEY_2, KEY_3:
			load_level(k.physical_keycode - KEY_1)


func _process(delta: float) -> void:
	frame_ms.append(delta * 1000.0)
	if frame_ms.size() > 120:
		frame_ms.remove_at(0)
	frames += 1
	var n := stepper.advance(delta)
	var polled := poll_input()
	for i in n:
		var inp := polled
		if bot_mode:
			if sim.tick >= bot_tape.size():
				bot_hold += 1
				if bot_hold > 40:
					attempt += 1
					start_bot_attempt()
					break
			inp = bot_tape[sim.tick] if sim.tick < bot_tape.size() else 0
		prev = Vector2(sim.x, sim.y)
		sim.step(inp, PlayerSim.TICK)
		recording.record(inp)
		if ghost != null and ghost.tick < ghost_rec.inputs.size():
			ghost_prev = Vector2(ghost.x, ghost.y)
			ghost.step(ghost_rec.inputs[ghost.tick], PlayerSim.TICK)
		if cleared_tick < 0 and map.goal.x >= 0 and sim.on_floor and sim.center_x() >= map.goal.x * PlayerSim.TILE:
			cleared_tick = sim.tick
		if sim.dead:
			attempt += 1
			if bot_mode:
				start_bot_attempt()
			else:
				restart()
			break
	var a := stepper.alpha()
	render_pos = prev.lerp(Vector2(sim.x, sim.y), a)
	trail.append(render_pos + Vector2(sim.width * 0.5, sim.height))
	if trail.size() > 90:
		trail.remove_at(0)
	if ghost != null:
		ghost_render = ghost_prev.lerp(Vector2(ghost.x, ghost.y), a)
	_update_camera()
	queue_redraw()
	hud.queue_redraw()
	if screenshot_path != "" and frames > 200 and ghost != null and not sim.on_floor and sim.vy > 0.0:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(screenshot_path)
		get_tree().quit()
	if OS.has_feature("web") and frames % 10 == 0:
		JavaScriptBridge.eval("window.__game = {frames: %d, tick: %d, level: %d};" % [frames, sim.tick, level_index + 1], true)


func _update_camera() -> void:
	var vp := get_viewport_rect().size
	var z: float = vp.y / (map.height_px() + 48.0)
	camera.zoom = Vector2(z, z)
	var half_w: float = vp.x * 0.5 / z
	var cx: float = render_pos.x + sim.width * 0.5
	cx = clampf(cx, half_w, maxf(half_w, map.width_px() - half_w))
	camera.position = Vector2(cx, map.height_px() * 0.5 - 8.0)


func _draw() -> void:
	var t := PlayerSim.TILE
	for r in map.rows:
		for c in map.cols:
			if map.is_solid(c, r):
				draw_rect(Rect2(c * t, r * t, t, t), C_TILE)
				if not map.is_solid(c, r - 1):
					draw_rect(Rect2(c * t, r * t, t, 2), C_TILE_TOP)
	# Hard-jump markers: start and goal columns of each benchmark trial.
	var font := ThemeDB.fallback_font
	for tr in map.trials:
		var sx: float = tr.start.x * t + t * 0.5
		var sy: float = (tr.start.y + 1) * t
		draw_line(Vector2(sx, sy - 10), Vector2(sx, sy), C_MARK, 1.0)
		draw_string(font, Vector2(sx - 3, sy - 12), str(tr.id).get_slice("/", 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, C_MARK)
		var gx: float = tr.goal_col * t
		draw_line(Vector2(gx, sy - 40), Vector2(gx, map.height_px()), Color(C_MARK, 0.25), 1.0)
	if map.goal.x >= 0:
		var g := Vector2(map.goal.x * t + t * 0.5, (map.goal.y + 1) * t)
		draw_line(g, g - Vector2(0, 28), C_GOAL, 1.5)
		draw_rect(Rect2(g + Vector2(0, -28), Vector2(10, 7)), C_GOAL)
	if trail.size() > 1:
		draw_polyline(trail, Color(C_PLAYER, 0.35), 1.0)
	if show_ghost and ghost != null:
		draw_rect(Rect2(ghost_render, Vector2(sim.width, sim.height)), C_GHOST)
	var body := Rect2(render_pos, Vector2(sim.width, sim.height))
	draw_rect(body, C_PLAYER)
	draw_rect(body, Color.WHITE, false, 1.0)  # hitbox
	var centre := body.get_center()
	draw_line(centre, centre + Vector2(sim.vx, sim.vy) * 0.05, Color(1, 1, 1, 0.6), 1.0)
