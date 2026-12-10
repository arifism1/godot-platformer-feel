extends Node2D
## Screen-space debug overlay: coyote and buffer timers, ground state, tick, FPS,
## frame-time sparkline, controls. Reads the game state; never writes it.

const C_PANEL := Color(0.086, 0.106, 0.133, 0.88)
const C_TEXT := Color("#e6edf3")
const C_MUTED := Color("#8b949e")
const C_COYOTE := Color("#f0883e")
const C_BUFFER := Color("#a371f7")
const C_GROUND := Color("#3fb950")
const C_AIR := Color("#58a6ff")

var game
var _y := 0.0
var _font: Font


func _draw() -> void:
	if game == null or game.sim == null:
		return
	var font := ThemeDB.fallback_font
	var s = game.sim
	_font = font
	var x0 := 12.0
	_y = 12.0
	draw_rect(Rect2(x0 - 6, 6, 420, 196), C_PANEL)
	_line("%s  ·  level %d/3  ·  attempt %d" % [game.map.name, game.level_index + 1, game.attempt], C_TEXT)
	_line("tick %d   fps %d   sim 60 Hz fixed + interp" % [s.tick, Engine.get_frames_per_second()], C_MUTED)
	_line("state: %s" % ("GROUND" if s.on_floor else "AIR"), C_GROUND if s.on_floor else C_AIR)
	_y += 6.0
	_bar(font, x0, _y + 4.0, "coyote %dt" % s.coyote_ticks, s.coyote_remaining(), C_COYOTE)
	_y += 20.0
	_bar(font, x0, _y + 4.0, "buffer %dt" % s.buffer_ticks, s.buffer_remaining(), C_BUFFER)
	_y += 22.0
	_line("ghost: %s (G)" % ("last attempt" if game.ghost != null and game.show_ghost else "off"), C_MUTED)
	if game.bot_mode:
		_line("BOT DEMO (B): " + game.bot_info, C_COYOTE)
	elif game.cleared_tick >= 0:
		_line("CLEARED in %d ticks (%.2f s)" % [game.cleared_tick, game.cleared_tick / 60.0], C_GROUND)
	else:
		_line("reach the pink flag", C_MUTED)
	_sparkline(font, x0, _y + 14.0, 280.0, 30.0)
	var vp := get_viewport_rect().size
	draw_string(font, Vector2(x0, vp.y - 14), "Arrows or A/D move · Space/Z/W jump · R restart · G ghost · B bot demo · 1-3 level",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, C_MUTED)


func _line(text: String, color: Color) -> void:
	_y += 16.0
	draw_string(_font, Vector2(12.0, _y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)


func _bar(font: Font, x: float, y: float, label: String, frac: float, color: Color) -> void:
	draw_string(font, Vector2(x, y + 10), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_MUTED)
	var bx := x + 86.0
	draw_rect(Rect2(bx, y, 190, 12), Color(1, 1, 1, 0.08))
	draw_rect(Rect2(bx, y, 190 * frac, 12), color)


func _sparkline(font: Font, x: float, y: float, w: float, h: float) -> void:
	var ft: PackedFloat32Array = game.frame_ms
	if ft.size() < 2:
		return
	draw_rect(Rect2(x, y, w, h), Color(1, 1, 1, 0.04))
	var top := 50.0  # ms at the top of the plot
	var pts := PackedVector2Array()
	for i in ft.size():
		pts.append(Vector2(x + w * i / 119.0, y + h - h * minf(ft[i], top) / top))
	draw_line(Vector2(x, y + h - h * 16.67 / top), Vector2(x + w, y + h - h * 16.67 / top), Color(1, 1, 1, 0.15), 1.0)
	draw_polyline(pts, C_AIR, 1.0)
	draw_string(font, Vector2(x + w - 88, y + 10), "frame %.1f ms" % ft[ft.size() - 1], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_MUTED)
