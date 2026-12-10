extends Node2D
## Gameplay scene. The deterministic sim (sim/player_sim.gd) runs at a fixed 60 Hz from an
## accumulator; this node only reads sim state and its per-tick events and turns them into
## sprites, particles, camera motion and sound. The best run is saved as an input tape and
## replayed as a ghost through a second sim.

const TilemapData = preload("res://sim/tilemap_data.gd")
const PlayerSim = preload("res://sim/player_sim.gd")
const FixedStepper = preload("res://sim/fixed_stepper.gd")
const Replay = preload("res://sim/replay.gd")
const Art = preload("res://game/art.gd")
const UI = preload("res://game/ui.gd")
const WorldBackdrop = preload("res://game/world_backdrop.gd")
const Overlay = preload("res://game/overlay.gd")

## Measured defaults (results/summary.json): coyote 6 ticks, buffer 8 ticks at 60 Hz.
const COYOTE_TICKS := 6
const BUFFER_TICKS := 8
const ZOOM := 2.0

var level_index := 0
var def: Dictionary
var map
var sim
var stepper := FixedStepper.new()
var recording: Replay
var ghost_rec: Replay
var ghost
var ghost_is_best := false
var show_ghost := true
var prev := Vector2.ZERO
var render_pos := Vector2.ZERO
var ghost_prev := Vector2.ZERO
var ghost_render := Vector2.ZERO
var paused := false
var complete_shown := false
var finish_timer := 0.0
var frame_ms := PackedFloat32Array()
var t := 0.0
var hitstop := 0
var shake := 0.0
var squash := Vector2.ONE
var look := 0.0
var run_phase := 0.0
var gems_seen := PackedByteArray()
var spring_anim := {}
var flag_pop := 0.0
var touch_buttons: Array[TouchScreenButton] = []
var flash := ColorRect.new()
var sparks := CPUParticles2D.new()
var gem_combo := 0
var last_gem_t := -10.0
var was_riding := -1
var crumble_prev := PackedInt32Array()
var speed_done := false
var finish_hash := ""
var qa_logged := false
var debug_autorun := false  # review screenshots only: walk right into the exit

var tiles := Node2D.new()
var ents := Node2D.new()
var player := Sprite2D.new()
var ghost_sprite := Sprite2D.new()
var camera := Camera2D.new()
var backdrop := WorldBackdrop.new()
var corpse := Sprite2D.new()
var lbl_target: Label
var dust := CPUParticles2D.new()
var burst := CPUParticles2D.new()
var sparkle := CPUParticles2D.new()
var hud_layer := CanvasLayer.new()
var hud := Control.new()  # themed root for everything on the HUD layer
var overlay := Overlay.new()
var lbl_level: Label
var lbl_time: Label
var lbl_gems: Label
var lbl_deaths: Label
var toast: Label
var menu_root: Control


func _ready() -> void:
	App.scene_name = "play"
	App.level_complete = false
	level_index = App.current_level
	def = App.level_def(level_index)
	map = TilemapData.load_file(def.file)
	var bg_layer := CanvasLayer.new()
	bg_layer.layer = -10
	add_child(bg_layer)
	bg_layer.add_child(backdrop)
	backdrop.theme_name = str(map.meta.get("theme", "meadow"))
	App.play_music(backdrop.theme_name)
	tiles.draw.connect(_draw_tiles)
	add_child(tiles)
	ents.draw.connect(_draw_entities)
	add_child(ents)
	for s in [ghost_sprite, player]:
		s.texture = Art.CHARS
		s.region_enabled = true
		s.offset = Vector2(0, -12)
		add_child(s)
	ghost_sprite.modulate = Color(1, 1, 1, 0.45)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://game/shaders/outline.gdshader")
	player.material = mat
	corpse.texture = Art.CHARS
	corpse.region_enabled = true
	corpse.region_rect = Art.char_rect(Art.PLAYER[1])
	corpse.visible = false
	corpse.material = mat
	add_child(corpse)
	ghost_sprite.region_rect = Art.char_rect(Art.GHOST[0])
	_setup_particles()
	camera.zoom = Vector2(ZOOM, ZOOM)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 7.0
	camera.limit_left = 0
	camera.limit_right = int(map.width_px())
	camera.limit_top = -int(Art.T * 4)
	camera.limit_bottom = int(map.height_px())
	add_child(camera)
	_build_hud()
	start_run()
	camera.reset_smoothing()
	if App.has_meta("debug_complete") or App.attract or App.speedrun.get("demo", false):  # review shots and trailer: play the solver plan
		App.remove_meta("debug_complete")
		debug_autorun = true
	_toast("%s  %s" % [def.id, str(def.name).to_upper()], 2.0)


func start_run() -> void:
	recording = Replay.new()
	recording.start_cell = map.spawn
	recording.coyote_ticks = COYOTE_TICKS
	recording.buffer_ticks = BUFFER_TICKS
	sim = recording.new_sim(map)
	sim.auto_respawn = true
	prev = Vector2(sim.x, sim.y)
	render_pos = prev
	gems_seen = sim.gem_taken.duplicate()
	var tape: PackedInt32Array = App.best_ghost(level_index)
	ghost_is_best = not tape.is_empty()
	if tape.is_empty() and ghost_rec != null:
		tape = ghost_rec.inputs
	ghost = null
	if not tape.is_empty():
		ghost_rec = Replay.new()
		ghost_rec.start_cell = map.spawn
		ghost_rec.coyote_ticks = COYOTE_TICKS
		ghost_rec.buffer_ticks = BUFFER_TICKS
		ghost_rec.inputs = tape
		ghost = ghost_rec.new_sim(map)
		ghost.auto_respawn = true
		ghost_prev = Vector2(ghost.x, ghost.y)
		ghost_render = ghost_prev
	stepper.reset()
	complete_shown = false
	finish_timer = 0.0
	squash = Vector2(1.4, 0.6)
	player.visible = true
	tiles.queue_redraw()


func ghost_label() -> String:
	if ghost == null:
		return "none yet (finish once)"
	return "%s, %s" % ["best run" if ghost_is_best else "last attempt", "on" if show_ghost else "hidden"]


## Input of the level's solver plan ("; demo: tick:hold,..."; negative hold = stand still).
func demo_input(tick: int) -> int:
	var inp := PlayerSim.RIGHT
	for part in str(map.meta.get("demo", "")).split(",", false):
		var pr := part.split(":")
		var n := absi(int(pr[1]))
		if tick >= int(pr[0]) and tick < int(pr[0]) + n:
			if int(pr[1]) > 0:
				inp |= PlayerSim.JUMP
			else:
				inp = 0
	return inp


func poll_input() -> int:
	if debug_autorun:  # replay the solver's plan from the level file (bench/solve_levels.gd)
		return demo_input(sim.tick)
	var inp := 0
	if Input.is_action_pressed("left"):
		inp |= PlayerSim.LEFT
	if Input.is_action_pressed("right"):
		inp |= PlayerSim.RIGHT
	if Input.is_action_pressed("jump"):
		inp |= PlayerSim.JUMP
	return inp


func _process(delta: float) -> void:
	t += delta
	frame_ms.append(delta * 1000.0)
	if frame_ms.size() > 120:
		frame_ms.remove_at(0)
	if not paused:
		_simulate(delta)
	_present(delta)


func _simulate(delta: float) -> void:
	if hitstop > 0:
		hitstop -= 1
		return
	var n := stepper.advance(delta)
	var inp := 0 if sim.finished else poll_input()
	for i in n:
		if debug_autorun and not sim.finished:
			inp = demo_input(sim.tick)  # tapes are per tick, not per frame
		prev = Vector2(sim.x, sim.y)
		sim.step(inp, PlayerSim.TICK)
		if not sim.finished or sim.finish_tick == sim.tick - 1:
			recording.record(inp)
		if ghost != null and ghost.tick < ghost_rec.inputs.size():
			ghost_prev = Vector2(ghost.x, ghost.y)
			ghost.step(ghost_rec.inputs[ghost.tick], PlayerSim.TICK)
		for e in sim.events:
			_on_event(e)
		if sim.riding >= 0 and was_riding < 0:
			App.play("whirr")
		was_riding = sim.riding
		crumble_prev = sim.crumble.duplicate()
		if hitstop > 0:
			break
	if sim.finished and not complete_shown:
		finish_timer += delta
		if App.speedrun.active and not App.attract:
			if finish_timer > 0.8 and not speed_done:
				speed_done = true
				complete_shown = true
				var medal: String = App.medal_for(sim.finish_tick, map.meta)
				App.record_result(level_index, sim.finish_tick, sim.deaths, sim.gems_collected, medal, recording.inputs.slice(0, sim.finish_tick + 1))
				App.speedrun.splits.append(sim.finish_tick)
				App.speedrun.deaths += sim.deaths
				App.speedrun.gems += sim.gems_collected
				if level_index + 1 >= App.LEVELS.size():
					App.finish_speedrun()
					App.ending_from_speedrun = true
					App.goto("res://game/ending.tscn")
				else:
					App.current_level = level_index + 1
					App.goto("res://game/play.tscn")
		elif App.attract:
			if App.qa and not qa_logged:
				qa_logged = true
				App.qa_results.append("%s finish_tick=%d deaths=%d gems=%d hash=%s" % [def.id, sim.finish_tick, sim.deaths, sim.gems_collected, finish_hash])
				if level_index + 1 >= App.LEVELS.size():
					for line in App.qa_results:
						print("QA ", line)
					get_tree().quit(0)
					return
			if finish_timer > 1.6:
				complete_shown = true
				if App.qa:
					App.current_level = (level_index + 1) % App.LEVELS.size()
				else:
					App.attract_step += 1
					App.current_level = App.ATTRACT_ORDER[App.attract_step % App.ATTRACT_ORDER.size()]
				App.goto("res://game/play.tscn")
		elif finish_timer > 0.7:
			_show_complete()


func _present(delta: float) -> void:
	var a := stepper.alpha()
	render_pos = prev.lerp(Vector2(sim.x, sim.y), a)
	var feet := render_pos + Vector2(sim.width * 0.5, sim.height)
	player.position = feet
	player.visible = not sim.dead
	player.flip_h = sim.facing < 0
	squash = squash.lerp(Vector2.ONE, minf(1.0, delta * 12.0))
	var breathe := Vector2.ONE
	var frame := 0
	if not sim.on_floor:
		frame = 1 if sim.vy < 0.0 else 0
	elif absf(sim.vx) > 10.0:
		run_phase += absf(sim.vx) * delta / 10.0
		frame = int(run_phase) % 2
	else:
		breathe = Vector2(1.0 + 0.03 * sin(t * 3.0), 1.0 - 0.03 * sin(t * 3.0))
	player.region_rect = Art.char_rect(Art.PLAYER[frame])
	player.scale = squash * breathe
	var bob := 0.0
	if sim.on_floor and absf(sim.vx) > 10.0:
		bob = -absf(sin(run_phase * PI)) * 2.0
	player.offset = Vector2(0, -12 + bob)
	var tilt := 0.0 if sim.on_floor else clampf(sim.vx / 160.0, -1.0, 1.0) * (0.18 if sim.vy < 0.0 else 0.1)
	player.rotation = lerp_angle(player.rotation, tilt, minf(1.0, delta * 14.0))
	if ghost != null:
		ghost_render = ghost_prev.lerp(Vector2(ghost.x, ghost.y), a)
		ghost_sprite.position = ghost_render + Vector2(ghost.width * 0.5, ghost.height)
		ghost_sprite.visible = show_ghost and not ghost.dead
		ghost_sprite.flip_h = ghost.facing < 0
		ghost_sprite.region_rect = Art.char_rect(Art.GHOST[0 if ghost.on_floor else 1])
	else:
		ghost_sprite.visible = false
	# Camera: smoothed follow with lookahead in the facing direction.
	look = lerpf(look, sim.facing * 42.0 + sim.vx * 0.12, minf(1.0, delta * 2.5))
	camera.position = feet + Vector2(look, -40.0)
	shake = maxf(0.0, shake - delta * 30.0)
	camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake if App.settings.shake else Vector2.ZERO
	backdrop.cam = camera.get_screen_center_position()
	overlay.visible = App.settings.overlay and not paused and not complete_shown
	flag_pop = maxf(0.0, flag_pop - delta * 3.0)
	# Sparks from the nearest saw that is on screen.
	var near_i := -1
	var near_d := 260.0
	for i in map.saws.size():
		var d: float = map.saw_center(i, sim.tick).distance_to(render_pos)
		if d < near_d:
			near_d = d
			near_i = i
	sparks.emitting = near_i >= 0
	if near_i >= 0:
		sparks.position = map.saw_center(near_i, sim.tick) + Vector2(0, 8)
	ents.queue_redraw()
	var ticks: int = sim.finish_tick if sim.finished else sim.tick
	if App.speedrun.active:
		ticks += App.speedrun_total()
	lbl_time.text = App.fmt_time(ticks)
	lbl_gems.text = "%d/%d" % [sim.gems_collected, map.gems.size()]
	lbl_deaths.text = "x%d" % sim.deaths
	lbl_target.text = _target_text()
	if not touch_buttons.is_empty():
		var vp := get_viewport_rect().size
		touch_buttons[0].position = Vector2(24, vp.y - 112)
		touch_buttons[1].position = Vector2(124, vp.y - 112)
		touch_buttons[2].position = Vector2(vp.x - 112, vp.y - 112)
		touch_buttons[3].position = Vector2(vp.x * 0.5 - 28, vp.y - 72)
		touch_buttons[3].scale = Vector2(0.6, 0.6)


func _on_event(e: String) -> void:
	var feet := Vector2(sim.x + sim.width * 0.5, sim.y + sim.height)
	match e:
		"jump":
			App.play("jump", randf_range(0.95, 1.05))
			squash = Vector2(0.7, 1.35)
			_emit(dust, feet)
		"land":
			var k := clampf(sim.land_speed / 600.0, 0.0, 1.0)
			squash = Vector2(1.0 + 0.45 * k, 1.0 - 0.35 * k)
			if k > 0.25:
				_emit(dust, feet)
				App.play("land", 0.9 + 0.2 * k)
		"spring":
			App.play("spring")
			squash = Vector2(0.6, 1.5)
			spring_anim[Vector2i(int(feet.x / Art.T), int((feet.y + 1.0) / Art.T))] = 12
			shake = maxf(shake, 2.0)
		"gem":
			for i in map.gems.size():
				if sim.gem_taken[i] == 1 and gems_seen[i] == 0:
					gems_seen[i] = 1
					var g: Vector2i = map.gems[i]
					_emit(sparkle, Vector2(g) * Art.T + Vector2(9, 9))
					_popup("+1", Vector2(g) * Art.T + Vector2(9, 0), Color("#7fe3ff"))
			gem_combo = gem_combo + 1 if t - last_gem_t < 1.5 else 0
			last_gem_t = t
			App.play("gem", 1.0 + 0.09 * mini(gem_combo, 8))
		"crumble_start":
			App.play("land", 0.6)
		"crumble":
			App.play("crumble")
			for ci in sim.crumble.size():
				if sim.crumble[ci] < 0 and (crumble_prev.size() <= ci or crumble_prev[ci] >= 0):
					_emit(dust, Vector2(map.crumbles[ci]) * Art.T + Vector2(9, 9))
		"checkpoint":
			App.play("checkpoint")
			var kc: Vector2i = map.checkpoints[sim.checkpoint]
			_emit(sparkle, Vector2(kc) * Art.T + Vector2(9, 4))
			flag_pop = 1.0
			_toast("Checkpoint", 1.2)
		"death":
			App.play("death")
			_corpse_anim(Vector2(sim.x + sim.width * 0.5, sim.y + sim.height))
			_emit(burst, Vector2(sim.x + sim.width * 0.5, sim.y + sim.height * 0.5))
			shake = 7.0
			hitstop = 6
			flash.color.a = 0.45
			create_tween().tween_property(flash, "color:a", 0.0, 0.3)
		"respawn":
			App.play("respawn")
			_emit(sparkle, Vector2(sim.x + sim.width * 0.5, sim.y + sim.height * 0.5))
			squash = Vector2(0.4, 1.6)
			camera.reset_smoothing()
		"finish":
			finish_hash = sim.state_hash()
			App.play("finish")
			squash = Vector2(1.3, 0.8)
			_emit(sparkle, feet)


func _unhandled_input(event: InputEvent) -> void:
	if App.attract:
		return
	if event.is_action_pressed("pause"):
		if complete_shown:
			return
		if paused:
			_resume()
		else:
			_pause()
	elif paused or complete_shown:
		if complete_shown and event.is_action_pressed("restart"):
			_retry()
		return
	elif event.is_action_pressed("restart"):
		if App.speedrun.active:
			App.speedrun.wasted += sim.tick  # restarts still cost time in a speedrun
		start_run()
		camera.reset_smoothing()
	elif event.is_action_pressed("overlay"):
		App.settings.overlay = not App.settings.overlay
		App.save()
	elif event.is_action_pressed("ghost"):
		show_ghost = not show_ghost


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if not paused and not complete_shown and not debug_autorun and is_inside_tree():
			_pause()


# ------------------------------------------------------------------ menus

func _pause() -> void:
	paused = true
	App.play("ui_back")
	_clear_menu()
	var box := UI.centered_panel(hud, "PAUSED")
	menu_root = box.get_parent().get_parent()
	box.add_child(UI.button("Resume", _resume))
	box.add_child(UI.button("Restart level", func() -> void:
		_resume()
		start_run()
		camera.reset_smoothing()))
	box.add_child(UI.button("Settings", func() -> void:
		menu_root.visible = false
		UI.settings_panel(hud, func() -> void:
			menu_root.visible = true
			box.get_child(3).grab_focus())))
	box.add_child(UI.button("World map", func() -> void:
		App.speedrun.active = false
		App.goto("res://game/level_select.tscn")))
	box.add_child(UI.button("Quit run" if App.speedrun.active else "Title screen", func() -> void:
		App.speedrun.active = false
		App.goto("res://game/title.tscn")))
	box.get_child(1).call_deferred("grab_focus")


func _resume() -> void:
	paused = false
	stepper.reset()
	_clear_menu()


func _clear_menu() -> void:
	if menu_root != null and is_instance_valid(menu_root):
		menu_root.queue_free()
	menu_root = null


func _show_complete() -> void:
	complete_shown = true
	App.level_complete = true
	var ticks: int = sim.finish_tick
	var medal: String = App.medal_for(ticks, map.meta)
	var tape := recording.inputs.slice(0, ticks + 1)
	var new_best: bool = false
	if not debug_autorun:
		new_best = App.record_result(level_index, ticks, sim.deaths, sim.gems_collected, medal, tape)
	var box := UI.centered_panel(hud, "LEVEL COMPLETE")
	menu_root = box.get_parent().get_parent()
	box.add_child(UI.label("%s  %s" % [def.id, def.name], 16, Color("#9aa3b5")))
	var medal_color := {"gold": Color("#f6c945"), "silver": Color("#c9d3e0"), "bronze": Color("#d08a4e")}
	box.add_child(UI.label(("%s MEDAL" % medal.to_upper()) if medal != "" else "NO MEDAL", 28, medal_color.get(medal, Color("#6b7388")), App.font_logo))
	box.add_child(UI.label("time  %s%s" % [App.fmt_time(ticks), "   NEW BEST!" if new_best else ""], 18, Color("#7bd88f") if new_best else Color("#f4f1e8")))
	box.add_child(UI.label("deaths  %d      gems  %d/%d" % [sim.deaths, sim.gems_collected, map.gems.size()], 16))
	var parts: PackedStringArray = str(map.meta.get("medals", "")).split(",")
	if parts.size() == 3:
		box.add_child(UI.label("gold %ss  ·  silver %ss  ·  bronze %ss" % [parts[0], parts[1], parts[2]], 12, Color("#9aa3b5")))
	var first: Button
	if level_index + 1 < App.LEVELS.size():
		first = UI.button("Next level", func() -> void:
			App.current_level = level_index + 1
			App.goto("res://game/play.tscn"))
		box.add_child(first)
	else:
		first = UI.button("Finish!", func() -> void:
			App.ending_from_speedrun = false
			App.goto("res://game/ending.tscn"))
		box.add_child(first)
	var retry := UI.button("Retry  (R)", _retry)
	box.add_child(retry)
	box.add_child(UI.button("World map", func() -> void: App.goto("res://game/level_select.tscn")))
	(first if first else retry).call_deferred("grab_focus")
	var panel: Control = box.get_parent()
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.6, 0.6)
	panel.modulate.a = 0.0
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.35)
	tw.parallel().tween_property(panel, "modulate:a", 1.0, 0.2)


func _retry() -> void:
	App.level_complete = false
	_clear_menu()
	start_run()
	camera.reset_smoothing()


# ------------------------------------------------------------------ HUD

func _build_hud() -> void:
	hud_layer.layer = 10
	add_child(hud_layer)
	hud.theme = App.theme
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 16
	bar.offset_right = -16
	bar.offset_top = 10
	bar.add_theme_constant_override("separation", 14)
	hud.add_child(bar)
	lbl_level = UI.label("%s  %s" % [def.id, str(def.name).to_upper()], 16)
	lbl_level.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lbl_level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(lbl_level)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 0)
	bar.add_child(mid)
	lbl_time = UI.label("0:00.00", 24, Color("#f6b73c"))
	mid.add_child(lbl_time)
	lbl_target = UI.label("", 12, Color("#ffffff"))
	var tc := CenterContainer.new()
	mid.add_child(tc)
	lbl_target.add_theme_stylebox_override("normal", UI.pill())
	tc.add_child(lbl_target)
	var right := HBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_END
	right.add_theme_constant_override("separation", 6)
	bar.add_child(right)
	right.add_child(_icon(Art.TILES, Art.tile_rect(Art.GEM)))
	lbl_gems = UI.label("0/0", 16)
	right.add_child(lbl_gems)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(10, 0)
	right.add_child(sp)
	right.add_child(_icon(Art.TILES, Art.tile_rect(Art.HEART)))
	lbl_deaths = UI.label("x0", 16)
	right.add_child(lbl_deaths)
	toast = UI.label("", 14)
	var tb := StyleBoxFlat.new()
	tb.bg_color = Color(0.08, 0.09, 0.13, 0.95)
	tb.border_color = Color("#f6b73c")
	tb.set_border_width_all(2)
	tb.content_margin_left = 14
	tb.content_margin_right = 14
	tb.content_margin_top = 6
	tb.content_margin_bottom = 6
	toast.add_theme_stylebox_override("normal", tb)
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast.offset_top = 64
	toast.modulate.a = 0.0
	hud.add_child(toast)
	flash.color = Color(1, 1, 1, 0)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(flash)
	if App.speedrun.active:
		lbl_level.text = "SPEEDRUN %d/%d  %s" % [level_index + 1, App.LEVELS.size(), str(def.name).to_upper()]
	overlay.game = self
	hud_layer.add_child(overlay)
	if DisplayServer.is_touchscreen_available() and not App.attract:
		for spec in [["left", "<"], ["right", ">"], ["jump", "^"], ["pause", "II"]]:
			var b := TouchScreenButton.new()
			b.action = spec[0]
			b.texture_normal = _touch_texture(spec[1], 0.35)
			b.texture_pressed = _touch_texture(spec[1], 0.6)
			b.visibility_mode = TouchScreenButton.VISIBILITY_TOUCHSCREEN_ONLY
			hud_layer.add_child(b)
			touch_buttons.append(b)


func _icon(tex: Texture2D, r: Rect2) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = Art.atlas(tex, r)
	tr.custom_minimum_size = Vector2(36, 36)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return tr


func _toast(text: String, seconds: float) -> void:
	if text == "":
		return
	toast.text = text
	var tw := create_tween()
	toast.scale = Vector2(0.8, 0.8)
	toast.pivot_offset = toast.size * 0.5
	tw.tween_property(toast, "modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(toast, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(seconds)
	tw.tween_property(toast, "modulate:a", 0.0, 0.25)


func _popup(text: String, world_pos: Vector2, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", App.font_ui)
	l.add_theme_font_size_override("font_size", 8)
	l.add_theme_color_override("font_color", color)
	l.position = world_pos - Vector2(6, 10)
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "position:y", l.position.y - 14.0, 0.6).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


# ------------------------------------------------------------------ drawing

func _draw_tiles() -> void:
	for r in map.rows:
		for c in map.cols:
			var k: int = map.kind_at(c, r)
			var pos := Vector2(c, r) * Art.T
			if k == TilemapData.SOLID:
				Art.draw_tile(tiles, Art.ground_tile(map, c, r), pos)
				if r > 0 and map.kind_at(c, r - 1) == TilemapData.EMPTY and (c * 31 + r * 17) % 5 == 0 and not _occupied(c, r - 1):
					var deco: Array = Art.DECOR_DESERT if map.meta.get("theme", "") == "desert" else Art.DECOR
					Art.draw_tile(tiles, deco[(c * 7 + r) % deco.size()], pos - Vector2(0, Art.T))
			elif k == TilemapData.SPIKE:
				Art.draw_tile(tiles, Art.SPIKES, pos)


func _occupied(c: int, r: int) -> bool:
	var cell := Vector2i(c, r)
	for sg in map.signs:
		if sg.cell == cell:
			return true
	for sw in map.saws:
		if sw.cell == cell:
			return true
	return map.gems.has(cell) or map.checkpoints.has(cell) or cell == map.spawn or cell == map.goal \
		or cell == map.goal + Vector2i(0, -1) or map.kind_at(c, r + 1) == TilemapData.SPRING


func _draw_entities() -> void:
	# drop shadow under the hero: fades with height above the floor below
	if not sim.dead:
		var fx: float = render_pos.x + sim.width * 0.5
		var fy: float = render_pos.y + sim.height
		var c := int(fx / Art.T)
		for rr in range(int(fy / Art.T), map.rows):
			if sim.solid_at(c, rr):
				var h: float = rr * Art.T - fy
				var a := clampf(1.0 - h / 90.0, 0.0, 1.0) * 0.35
				var w := 8.0 * (0.6 + 0.4 * a / 0.35)
				ents.draw_set_transform(Vector2(fx, rr * Art.T), 0.0, Vector2(1.0, 0.35))
				ents.draw_circle(Vector2.ZERO, w, Color(0, 0, 0, a))
				ents.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				break
	for i in map.crumbles.size():
		var cc: Vector2i = map.crumbles[i]
		var st: int = sim.crumble[i]
		if st >= 0:
			var jiggle := Vector2(randf_range(-1, 1), 0) if st > 0 else Vector2.ZERO
			Art.draw_tile(ents, Art.CRUMBLE, Vector2(cc) * Art.T + jiggle, Color(1, 0.85, 0.75) if st > 0 else Color.WHITE)
		else:
			ents.draw_rect(Rect2(Vector2(cc) * Art.T + Vector2(2, 2), Vector2(Art.T - 4, Art.T - 4)), Color(1, 1, 1, 0.12), false, 1.0)
	var tick_f: float = sim.tick + stepper.alpha() - 1.0
	for i in map.platforms.size():
		var p: Dictionary = map.platforms[i]
		var pa: Vector2 = map.platform_pos(i, int(floor(tick_f)))
		var pb: Vector2 = map.platform_pos(i, int(floor(tick_f)) + 1)
		var pos := pa.lerp(pb, tick_f - floor(tick_f))
		for k in p.width:
			var idx: int = Art.PLANK[1]
			if k == 0:
				idx = Art.PLANK[0]
			elif k == p.width - 1:
				idx = Art.PLANK[2]
			Art.draw_tile(ents, idx, pos + Vector2(k * Art.T, 0))
	for i in map.saws.size():
		var sc: Vector2 = map.saw_center(i, sim.tick)
		ents.draw_set_transform(sc, t * 9.0, Vector2.ONE)
		ents.draw_texture_rect_region(Art.CHARS, Rect2(-12, -12, 24, 24), Art.char_rect(Art.SAW_CHAR))
		ents.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var font: Font = App.font_ui
	for sg in map.signs:
		var spos := Vector2(sg.cell) * Art.T
		Art.draw_tile(ents, Art.SIGN, spos)
		var near: bool = absf(render_pos.x - spos.x) < Art.T * 3.0 and absf(render_pos.y - spos.y) < Art.T * 3.0
		if near and str(sg.text) != "":
			var fs := 8
			var size := font.get_string_size(sg.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var box := Rect2(spos + Vector2(Art.T * 0.5 - size.x * 0.5 - 5, -Art.T - size.y - 6), size + Vector2(10, 8))
			box.position.x = clampf(box.position.x, 2.0, map.width_px() - box.size.x - 2.0)
			ents.draw_rect(box, Color(0.1, 0.11, 0.16, 0.92))
			ents.draw_rect(box, Color("#f6b73c"), false, 1.0)
			ents.draw_colored_polygon(PackedVector2Array([spos + Vector2(6, -Art.T + 2), spos + Vector2(12, -Art.T + 2), spos + Vector2(9, -Art.T + 6)]), Color(0.1, 0.11, 0.16, 0.92))
			ents.draw_string(font, box.position + Vector2(5, 4 + size.y * 0.8), sg.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#f4f1e8"))
	for r in map.rows:
		for c in map.cols:
			if map.kind_at(c, r) == TilemapData.SPRING:
				var cell := Vector2i(c, r)
				var down: bool = spring_anim.get(cell, 0) > 0
				if down:
					spring_anim[cell] -= 1
				Art.draw_tile(ents, Art.SPRING_DOWN if down else Art.SPRING_UP, Vector2(c, r) * Art.T)
	for i in map.gems.size():
		if sim.gem_taken[i] == 0:
			var g: Vector2i = map.gems[i]
			Art.draw_tile(ents, Art.GEM, Vector2(g) * Art.T + Vector2(0, sin(t * 3.0 + g.x) * 2.0))
	for i in map.checkpoints.size():
		var k: Vector2i = map.checkpoints[i]
		var pos := Vector2(k) * Art.T
		if i == sim.checkpoint:
			var sc2 := 1.0 + flag_pop * 0.6
			ents.draw_set_transform(pos + Vector2(9, 18), 0.0, Vector2(sc2, sc2))
			Art.draw_tile(ents, Art.FLAG_A if int(t * 6.0) % 2 == 0 else Art.FLAG_B, Vector2(-9, -18))
			ents.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			Art.draw_tile(ents, Art.POLE, pos, Color(0.8, 0.8, 0.85, 0.9))
	if map.goal.x >= 0:
		Art.draw_tile(ents, Art.DOOR_BOTTOM, Vector2(map.goal) * Art.T)
		Art.draw_tile(ents, Art.DOOR_TOP, Vector2(map.goal + Vector2i(0, -1)) * Art.T)
	if App.settings.overlay:
		ents.draw_rect(Rect2(render_pos, Vector2(sim.width, sim.height)), Color(1, 1, 1, 0.9), false, 1.0)
		if ghost != null and show_ghost:
			ents.draw_rect(Rect2(ghost_render, Vector2(ghost.width, ghost.height)), Color(0.4, 0.8, 1, 0.7), false, 1.0)


## Round translucent touch button with a glyph, drawn into an image (no extra assets).
func _touch_texture(glyph: String, alpha: float) -> Texture2D:
	var size := 88
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x, y).distance_to(c)
			if d < size * 0.5 - 1:
				img.set_pixel(x, y, Color(0.1, 0.12, 0.18, alpha) if d < size * 0.5 - 4 else Color(1, 1, 1, alpha + 0.2))
	var pts: Array = []
	match glyph:
		"<":
			pts = [Vector2(28, 44), Vector2(56, 26), Vector2(56, 62)]
		">":
			pts = [Vector2(60, 44), Vector2(32, 26), Vector2(32, 62)]
		"^":
			pts = [Vector2(44, 24), Vector2(24, 58), Vector2(64, 58)]
	if pts.size() == 3:
		for y in size:
			for x in size:
				if Geometry2D.point_is_inside_triangle(Vector2(x, y), pts[0], pts[1], pts[2]):
					img.set_pixel(x, y, Color(1, 1, 1, 0.85))
	else:
		for y in range(28, 60):
			for x in [34, 35, 36, 37, 38, 50, 51, 52, 53, 54]:
				img.set_pixel(x, y, Color(1, 1, 1, 0.85))
	return ImageTexture.create_from_image(img)


func _target_text() -> String:
	if App.speedrun.active:
		var sb: Dictionary = App.progress.get("speedrun", {})
		return "best run %s" % App.fmt_time(int(sb.best_total)) if sb.has("best_total") else "first run"
	var p: Dictionary = App.progress.get(def.id, {})
	var parts: PackedStringArray = str(map.meta.get("medals", "")).split(",")
	var out := ""
	if parts.size() == 3:
		out = "gold %s" % App.fmt_time(int(float(parts[0]) * 60.0))
	if p.has("best_ticks"):
		out += "   ghost best %s" % App.fmt_time(int(p.best_ticks))
	return out


func _corpse_anim(at: Vector2) -> void:
	corpse.position = at
	corpse.offset = Vector2(0, -12)
	corpse.rotation = 0.0
	corpse.flip_h = sim.facing < 0
	corpse.modulate = Color(1, 0.6, 0.6, 1)
	corpse.visible = true
	var tw := create_tween()
	tw.tween_property(corpse, "position:y", at.y - 22.0, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(corpse, "rotation", PI * sim.facing, 0.55)
	tw.tween_property(corpse, "position:y", at.y + 70.0, 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(corpse, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func() -> void: corpse.visible = false)


func _setup_particles() -> void:
	for cfg in [[dust, 10, 0.45, Color("#e8d7b0"), 70.0, 25.0, 70.0], [burst, 28, 0.7, Color("#ffffff"), 180.0, 70.0, 190.0], [sparkle, 14, 0.5, Color("#9ff3ff"), 180.0, 30.0, 90.0]]:
		var p: CPUParticles2D = cfg[0]
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 1.0
		p.amount = cfg[1]
		p.lifetime = cfg[2]
		p.color = cfg[3]
		p.direction = Vector2(0, -1)
		p.spread = cfg[4]
		p.initial_velocity_min = cfg[5]
		p.initial_velocity_max = cfg[6]
		p.gravity = Vector2(0, 260)
		p.scale_amount_min = 1.0
		p.scale_amount_max = 2.5
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 1))
		ramp.set_color(1, Color(1, 1, 1, 0))
		p.color_ramp = ramp
		add_child(p)
	burst.color = Color("#ff5d5d")
	sparks.amount = 16
	sparks.lifetime = 0.35
	sparks.direction = Vector2(0, -1)
	sparks.spread = 70.0
	sparks.initial_velocity_min = 50.0
	sparks.initial_velocity_max = 110.0
	sparks.gravity = Vector2(0, 400)
	sparks.scale_amount_min = 1.0
	sparks.scale_amount_max = 1.5
	sparks.color = Color("#ffd27a")
	sparks.emitting = false
	add_child(sparks)


func _emit(p: CPUParticles2D, pos: Vector2) -> void:
	p.position = pos
	p.restart()
	p.emitting = true
