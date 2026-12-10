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
const Backdrop = preload("res://game/backdrop.gd")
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
var debug_autorun := false  # review screenshots only: walk right into the exit

var tiles := Node2D.new()
var ents := Node2D.new()
var player := Sprite2D.new()
var ghost_sprite := Sprite2D.new()
var camera := Camera2D.new()
var backdrop := Backdrop.new()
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
	if App.has_meta("debug_complete"):  # review screenshots: start next to the exit
		App.remove_meta("debug_complete")
		debug_autorun = true
	_toast(str(map.meta.get("hint", "")), 5.0)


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


func poll_input() -> int:
	if debug_autorun:  # replay the solver's plan from the level file (bench/solve_levels.gd)
		var inp := PlayerSim.RIGHT
		for part in str(map.meta.get("demo", "")).split(",", false):
			var pr := part.split(":")
			if sim.tick >= int(pr[0]) and sim.tick < int(pr[0]) + int(pr[1]):
				inp |= PlayerSim.JUMP
		return inp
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
		prev = Vector2(sim.x, sim.y)
		sim.step(inp, PlayerSim.TICK)
		if not sim.finished or sim.finish_tick == sim.tick - 1:
			recording.record(inp)
		if ghost != null and ghost.tick < ghost_rec.inputs.size():
			ghost_prev = Vector2(ghost.x, ghost.y)
			ghost.step(ghost_rec.inputs[ghost.tick], PlayerSim.TICK)
		for e in sim.events:
			_on_event(e)
		if hitstop > 0:
			break
	if sim.finished and not complete_shown:
		finish_timer += delta
		if finish_timer > 0.7:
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
	backdrop.scroll = camera.get_screen_center_position().x
	overlay.visible = App.settings.overlay and not paused and not complete_shown
	ents.queue_redraw()
	var ticks: int = sim.finish_tick if sim.finished else sim.tick
	lbl_time.text = App.fmt_time(ticks)
	lbl_gems.text = "%d/%d" % [sim.gems_collected, map.gems.size()]
	lbl_deaths.text = "x%d" % sim.deaths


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
			App.play("gem", 1.0 + 0.06 * sim.gems_collected)
		"checkpoint":
			App.play("checkpoint")
			_toast("Checkpoint", 1.2)
		"death":
			App.play("death")
			_emit(burst, Vector2(sim.x + sim.width * 0.5, sim.y + sim.height * 0.5))
			shake = 7.0
			hitstop = 5
		"respawn":
			App.play("respawn")
			squash = Vector2(0.4, 1.6)
			camera.reset_smoothing()
		"finish":
			App.play("finish")
			squash = Vector2(1.3, 0.8)
			_emit(sparkle, feet)


func _unhandled_input(event: InputEvent) -> void:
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
	box.add_child(UI.button("Level select", func() -> void: App.goto("res://game/level_select.tscn")))
	box.add_child(UI.button("Title screen", func() -> void: App.goto("res://game/title.tscn")))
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
	var retry := UI.button("Retry  (R)", _retry)
	box.add_child(retry)
	box.add_child(UI.button("Level select", func() -> void: App.goto("res://game/level_select.tscn")))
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
	lbl_time = UI.label("0:00.00", 24, Color("#f6b73c"))
	lbl_time.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(lbl_time)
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
	toast = UI.label("", 16)
	toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	toast.offset_top = -70
	toast.offset_bottom = -40
	toast.offset_left = -400
	toast.offset_right = 400
	toast.modulate.a = 0.0
	hud.add_child(toast)
	overlay.game = self
	hud_layer.add_child(overlay)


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
	tw.tween_property(toast, "modulate:a", 1.0, 0.2)
	tw.tween_interval(seconds)
	tw.tween_property(toast, "modulate:a", 0.0, 0.5)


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
				if r > 0 and map.kind_at(c, r - 1) == TilemapData.EMPTY and (c * 31 + r * 17) % 9 == 0 and not _occupied(c, r - 1):
					Art.draw_tile(tiles, Art.DECOR[(c * 7 + r) % Art.DECOR.size()], pos - Vector2(0, Art.T))
			elif k == TilemapData.SPIKE:
				Art.draw_tile(tiles, Art.SPIKES, pos)


func _occupied(c: int, r: int) -> bool:
	var cell := Vector2i(c, r)
	return map.gems.has(cell) or map.checkpoints.has(cell) or cell == map.spawn or cell == map.goal \
		or cell == map.goal + Vector2i(0, -1) or map.kind_at(c, r + 1) == TilemapData.SPRING


func _draw_entities() -> void:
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
			Art.draw_tile(ents, Art.FLAG_A if int(t * 6.0) % 2 == 0 else Art.FLAG_B, pos)
		else:
			Art.draw_tile(ents, Art.POLE, pos, Color(0.8, 0.8, 0.85, 0.9))
	if map.goal.x >= 0:
		Art.draw_tile(ents, Art.DOOR_BOTTOM, Vector2(map.goal) * Art.T)
		Art.draw_tile(ents, Art.DOOR_TOP, Vector2(map.goal + Vector2i(0, -1)) * Art.T)
	if App.settings.overlay:
		ents.draw_rect(Rect2(render_pos, Vector2(sim.width, sim.height)), Color(1, 1, 1, 0.9), false, 1.0)
		if ghost != null and show_ghost:
			ents.draw_rect(Rect2(ghost_render, Vector2(ghost.width, ghost.height)), Color(0.4, 0.8, 1, 0.7), false, 1.0)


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


func _emit(p: CPUParticles2D, pos: Vector2) -> void:
	p.position = pos
	p.restart()
	p.emitting = true
