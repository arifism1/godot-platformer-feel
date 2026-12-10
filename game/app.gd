extends Node
## Autoload "App": settings and progress (saved to user://), scene changes with fades,
## input map, theme, synthesized sound effects. Owns nothing about gameplay rules.

const Sfx = preload("res://game/sfx.gd")

const SAVE_PATH := "user://save.cfg"
## Play order: each world opens with its intro level, then follows the measured
## difficulty curve (bot clear rate, bench/bench.gd experiment 3), easiest first.
const LEVELS := [
	{"id": "1-1", "name": "First Steps", "file": "res://levels/w1-1.txt", "world": 1},
	{"id": "1-2", "name": "Spring Loaded", "file": "res://levels/w1-2.txt", "world": 1},
	{"id": "1-3", "name": "Crumble Path", "file": "res://levels/w1-3.txt", "world": 1},
	{"id": "1-4", "name": "Mind the Gap", "file": "res://levels/w1-4.txt", "world": 1},
	{"id": "2-1", "name": "Sky Climb", "file": "res://levels/w2-1.txt", "world": 2},
	{"id": "2-2", "name": "Moving Day", "file": "res://levels/w2-2.txt", "world": 2},
	{"id": "2-3", "name": "Saw Mill", "file": "res://levels/w2-3.txt", "world": 2},
	{"id": "2-4", "name": "The Gauntlet", "file": "res://levels/w2-4.txt", "world": 2},
]
const WORLDS := {1: "MEADOW", 2: "DESERT"}
const MEDALS := ["gold", "silver", "bronze"]
const C_BG := Color("#1b1f2b")
const C_PANEL := Color("#262b3a")
const C_TEXT := Color("#f4f1e8")
const C_MUTED := Color("#9aa3b5")
const C_ACCENT := Color("#f6b73c")
const C_GOOD := Color("#7bd88f")

var settings := {"master": 0.8, "music": 0.6, "sfx": 0.8, "shake": true, "overlay": false, "fullscreen": false}
var progress := {}  # level id -> {best_ticks, medal, gems, deaths}
var current_level := 0
var frames := 0
var scene_name := ""
var level_complete := false
var attract := false  # trailer mode: plays every level with its solver plan, no menus
## Speedrun: all 8 levels back to back; in-game time is the sum of sim ticks (restarts count).
var speedrun := {"active": false, "splits": [], "deaths": 0, "gems": 0, "wasted": 0}
var ending_from_speedrun := false
## Trailer order: open on the desert saws, then the finale, then the rest.
const ATTRACT_ORDER := [6, 7, 1, 4, 5, 2, 3, 0]
var attract_step := 0
var qa := false  # --qa: play every level's solver plan back to back, print results, quit
var qa_results: Array = []
var font_ui: FontFile
var font_logo: FontFile
var theme := Theme.new()
var _fade: ColorRect
var _sfx_players: Array[AudioStreamPlayer] = []
var _sounds := {}
var _audio_started := false
var _music_players: Array[AudioStreamPlayer] = []
var _music_active := 0
var _music_name := ""
var _music_pending := ""
var _shot_path := ""  # dev: --shot <png> [--scene play --level 0 --frames 120 --complete]
var _shot_frames := 120
var _shot_scene_frames := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	_setup_audio()
	_load()
	_build_theme()
	get_tree().root.theme = theme
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.06, 0.07, 0.1, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade)
	apply_settings()
	var loc_hash := ""
	if OS.has_feature("web"):
		loc_hash = str(JavaScriptBridge.eval("window.location.hash || ''", true))
	var args := OS.get_cmdline_user_args()
	if args.has("--shot"):
		_shot_path = args[args.find("--shot") + 1]
		if args.has("--frames"):
			_shot_frames = int(args[args.find("--frames") + 1])
		if args.has("--level"):
			current_level = int(args[args.find("--level") + 1])
		if args.has("--complete"):
			set_meta("debug_complete", true)
		if args.has("--overlay"):
			settings.overlay = true
		if args.has("--scene"):
			call_deferred("goto", "res://game/%s.tscn" % args[args.find("--scene") + 1])
	if OS.get_cmdline_user_args().has("--speedrun-demo") or loc_hash == "#speedrun-demo":
		start_speedrun()
		speedrun["demo"] = true  # the solver plays all 8 levels; ends on the real speedrun ending
	elif OS.get_cmdline_user_args().has("--qa"):
		qa = true
		attract = true
		current_level = 0
		call_deferred("goto", "res://game/play.tscn")
	elif loc_hash == "#attract" or OS.get_cmdline_user_args().has("--attract"):
		attract = true
		current_level = ATTRACT_ORDER[0]
		call_deferred("goto", "res://game/play.tscn")
	elif loc_hash.begins_with("#demo="):  # review/trailer: autoplay one level's solver plan
		current_level = clampi(int(loc_hash.substr(6)), 0, LEVELS.size() - 1)
		set_meta("debug_complete", true)
		call_deferred("goto", "res://game/play.tscn")
	elif loc_hash == "#complete":
		current_level = 0
		set_meta("debug_complete", true)
		call_deferred("goto", "res://game/play.tscn")


func _process(_delta: float) -> void:
	frames += 1
	var uargs := OS.get_cmdline_user_args()
	if _shot_path != "" and uargs.has("--shot-scene"):
		if scene_name == uargs[uargs.find("--shot-scene") + 1]:
			_shot_scene_frames += 1
			if _shot_scene_frames == _shot_frames:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(_shot_path)
				get_tree().quit()
		return
	if _shot_path != "" and frames == _shot_frames - 30 and OS.get_cmdline_user_args().has("--press"):
		var ev := InputEventAction.new()
		ev.action = OS.get_cmdline_user_args()[OS.get_cmdline_user_args().find("--press") + 1]
		ev.pressed = true
		Input.parse_input_event(ev)
	if _shot_path != "" and frames == _shot_frames:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shot_path)
		get_tree().quit()
	if OS.has_feature("web") and frames % 10 == 0:
		JavaScriptBridge.eval("window.__game = {frames: %d, scene: '%s', complete: %s};" % [frames, scene_name, "true" if level_complete else "false"], true)


func _input(event: InputEvent) -> void:
	if not _audio_started and (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventScreenTouch):
		_audio_started = true  # web audio may only start after a user gesture
		if _music_pending != "":
			var m := _music_pending
			_music_pending = ""
			play_music(m)
	if event.is_action_pressed("mute"):
		settings.master = 0.0 if settings.master > 0.0 else 0.8
		apply_settings()
		save()
	if event.is_action_pressed("fullscreen"):
		settings.fullscreen = not settings.fullscreen
		apply_settings()
		save()


# ------------------------------------------------------------------ scenes

func goto(path: String) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.18)
	await tw.finished
	get_tree().paused = false
	get_tree().change_scene_to_file(path)
	var tw2 := create_tween()
	tw2.tween_interval(0.05)
	tw2.tween_property(_fade, "color:a", 0.0, 0.25)


func start_speedrun() -> void:
	speedrun = {"active": true, "splits": [], "deaths": 0, "gems": 0, "wasted": 0}
	current_level = 0
	goto("res://game/play.tscn")


func speedrun_unlocked() -> bool:
	return progress.has(LEVELS[LEVELS.size() - 1].id)


func speedrun_total() -> int:
	var tot: int = speedrun.wasted
	for v in speedrun.splits:
		tot += int(v)
	return tot


## Ends a speedrun; returns true if it beat the saved best. Stores best total and its splits.
func finish_speedrun() -> bool:
	speedrun.active = false
	var total := speedrun_total()
	var best: Dictionary = progress.get("speedrun", {})
	var is_best := not best.has("best_total") or total < int(best.best_total)
	if is_best:
		progress["speedrun"] = {"best_total": total, "best_splits": speedrun.splits.duplicate()}
		save()
	return is_best


func level_def(i: int) -> Dictionary:
	return LEVELS[clampi(i, 0, LEVELS.size() - 1)]


func is_unlocked(i: int) -> bool:
	return i == 0 or progress.has(LEVELS[i - 1].id)


## Totals over all levels from saved progress (best runs): ticks, deaths, gems, gems available.
func totals() -> Dictionary:
	var out := {"ticks": 0, "deaths": 0, "gems": 0, "cleared": 0}
	for d in LEVELS:
		var p: Dictionary = progress.get(d.id, {})
		if p.has("best_ticks"):
			out.ticks += int(p.best_ticks)
			out.deaths += int(p.get("deaths", 0))
			out.gems += int(p.get("gems", 0))
			out.cleared += 1
	return out


## Medal thresholds in ticks for a level, from its metadata line "; medals: gold,silver,bronze" (seconds).
func medal_for(ticks: int, meta: Dictionary) -> String:
	var parts: PackedStringArray = str(meta.get("medals", "20,30,45")).split(",")
	for i in MEDALS.size():
		if ticks <= int(float(parts[i]) * 60.0):
			return MEDALS[i]
	return ""


func record_result(i: int, ticks: int, deaths: int, gems: int, medal: String, tape: PackedInt32Array) -> bool:
	var id: String = LEVELS[i].id
	var prev: Dictionary = progress.get(id, {})
	var best := not prev.has("best_ticks") or ticks < int(prev.best_ticks)
	var rank := func(m: String) -> int: return 3 - MEDALS.find(m) if MEDALS.has(m) else 0
	progress[id] = {
		"best_ticks": ticks if best else int(prev.best_ticks),
		"medal": medal if rank.call(medal) >= rank.call(str(prev.get("medal", ""))) else str(prev.get("medal", "")),
		"gems": maxi(gems, int(prev.get("gems", 0))),
		"deaths": deaths if best else int(prev.get("deaths", 0)),
	}
	if best:
		var f := FileAccess.open("user://ghost_%s.bin" % id, FileAccess.WRITE)
		if f:
			f.store_var(tape)
	save()
	return best


func best_ghost(i: int) -> PackedInt32Array:
	var path := "user://ghost_%s.bin" % LEVELS[i].id
	if not FileAccess.file_exists(path):
		return PackedInt32Array()
	var f := FileAccess.open(path, FileAccess.READ)
	var v = f.get_var()
	return v if v is PackedInt32Array else PackedInt32Array()


static func fmt_time(ticks: int) -> String:
	var cs := int(round(ticks * 100.0 / 60.0))
	return "%d:%02d.%02d" % [cs / 6000, (cs / 100) % 60, cs % 100]


# ------------------------------------------------------------------ settings

func apply_settings() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(settings.master, 0.0001)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(settings.music, 0.0001)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(maxf(settings.sfx, 0.0001)))
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want and not (OS.has_feature("web") and not _audio_started):
		DisplayServer.window_set_mode(want)


func save() -> void:
	var cfg := ConfigFile.new()
	for k in settings:
		cfg.set_value("settings", k, settings[k])
	for id in progress:
		cfg.set_value("progress", id, progress[id])
	cfg.save(SAVE_PATH)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for k in settings:
		settings[k] = cfg.get_value("settings", k, settings[k])
	if cfg.has_section("progress"):
		for id in cfg.get_section_keys("progress"):
			progress[id] = cfg.get_value("progress", id)


# ------------------------------------------------------------------ input

func _setup_input() -> void:
	var map := {
		"left": [KEY_LEFT, KEY_A], "right": [KEY_RIGHT, KEY_D], "up": [KEY_UP, KEY_W], "down": [KEY_DOWN, KEY_S],
		"jump": [KEY_SPACE, KEY_Z, KEY_C, KEY_UP, KEY_W], "restart": [KEY_R], "pause": [KEY_ESCAPE, KEY_P],
		"overlay": [KEY_F1, KEY_QUOTELEFT], "ghost": [KEY_G], "mute": [KEY_M], "fullscreen": [KEY_F11],
		"confirm": [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE],
	}
	var pads := {"left": [JOY_BUTTON_DPAD_LEFT], "right": [JOY_BUTTON_DPAD_RIGHT], "jump": [JOY_BUTTON_A],
		"pause": [JOY_BUTTON_START], "restart": [JOY_BUTTON_Y], "confirm": [JOY_BUTTON_A], "overlay": [JOY_BUTTON_BACK]}
	for action in map:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.3)
		for key in map[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
		for b in pads.get(action, []):
			var jb := InputEventJoypadButton.new()
			jb.button_index = b
			InputMap.action_add_event(action, jb)
	for pair in [["left", -1.0], ["right", 1.0]]:
		var jm := InputEventJoypadMotion.new()
		jm.axis = JOY_AXIS_LEFT_X
		jm.axis_value = pair[1]
		InputMap.action_add_event(pair[0], jm)


# ------------------------------------------------------------------ audio

func _setup_audio() -> void:
	for bus in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	_sounds = Sfx.build_all()
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_sfx_players.append(p)
	for i in 2:
		var mp := AudioStreamPlayer.new()
		mp.bus = "Music"
		mp.volume_db = -40.0
		add_child(mp)
		_music_players.append(mp)


## Crossfades to a music loop ("title", "meadow", "desert"); waits for the first input on the web.
func play_music(song: String) -> void:
	if song == _music_name:
		return
	if not _audio_started:
		_music_pending = song
		return
	_music_name = song
	var old := _music_players[_music_active]
	_music_active = 1 - _music_active
	var nu := _music_players[_music_active]
	nu.stream = load("res://assets/music/%s.res" % song)
	nu.volume_db = -40.0
	nu.play()
	var tw := create_tween()
	tw.tween_property(nu, "volume_db", -6.0, 0.9)
	tw.parallel().tween_property(old, "volume_db", -40.0, 0.9)
	tw.tween_callback(old.stop)


func play(sound: String, pitch := 1.0) -> void:
	if not _audio_started or not _sounds.has(sound):
		return
	for p in _sfx_players:
		if not p.playing:
			p.stream = _sounds[sound]
			p.pitch_scale = pitch
			p.play()
			return


# ------------------------------------------------------------------ theme

func _build_theme() -> void:
	font_ui = load("res://assets/kenney_fonts/kenpixel.ttf")
	font_logo = load("res://assets/kenney_fonts/kenpixel_blocks.ttf")
	for f in [font_ui, font_logo]:
		f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		f.hinting = TextServer.HINTING_NONE
	theme.default_font = font_ui
	theme.default_font_size = 16
	var normal := _box(C_PANEL, Color("#3a4157"))
	var hover := _box(Color("#323a52"), C_ACCENT)
	var pressed := _box(Color("#20263a"), C_ACCENT)
	for st in [["normal", normal], ["hover", hover], ["pressed", pressed], ["focus", _box(Color(0, 0, 0, 0), C_ACCENT, 3)], ["disabled", _box(Color("#1f2330"), Color("#2a2f3f"))]]:
		theme.set_stylebox(st[0], "Button", st[1])
	theme.set_color("font_color", "Button", C_TEXT)
	theme.set_color("font_hover_color", "Button", C_ACCENT)
	theme.set_color("font_focus_color", "Button", C_ACCENT)
	theme.set_color("font_pressed_color", "Button", C_ACCENT)
	theme.set_color("font_disabled_color", "Button", Color("#5a6175"))
	theme.set_color("font_color", "Label", C_TEXT)
	theme.set_color("font_color", "CheckButton", C_TEXT)
	theme.set_color("font_hover_color", "CheckButton", C_ACCENT)
	theme.set_color("font_focus_color", "CheckButton", C_ACCENT)
	theme.set_stylebox("focus", "CheckButton", _box(Color(0, 0, 0, 0), C_ACCENT, 2))
	theme.set_stylebox("focus", "HSlider", _box(Color(0, 0, 0, 0), C_ACCENT, 2))
	theme.set_stylebox("panel", "PanelContainer", _box(Color(0.12, 0.14, 0.2, 0.96), Color("#3a4157"), 3, 18))


func _box(bg: Color, border: Color, bw := 3, pad := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = pad + 6
	sb.content_margin_right = pad + 6
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	return sb
