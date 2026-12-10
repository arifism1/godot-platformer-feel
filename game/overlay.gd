extends Node2D
## Engineering overlay (F1 or `): coyote and buffer timers, ground state, sim tick,
## FPS, frame-time sparkline and replay-ghost status. Reads the game; never writes it.

const C_PANEL := Color(0.07, 0.08, 0.11, 0.86)
const C_TEXT := Color("#e6edf3")
const C_MUTED := Color("#8b949e")
const C_COYOTE := Color("#f0883e")
const C_BUFFER := Color("#a371f7")
const C_GROUND := Color("#3fb950")
const C_AIR := Color("#58a6ff")

var game
var _y := 0.0
var _font: Font


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if game == null or game.sim == null:
		return
	_font = App.font_ui
	var s = game.sim
	var vp := get_viewport_rect().size
	var x0 := vp.x - 330.0
	_y = 64.0
	draw_rect(Rect2(x0 - 8, _y - 6, 322, 206), C_PANEL)
	_line(x0, "ENGINEERING OVERLAY  (F1)", C_TEXT)
	_line(x0, "tick %d   fps %d   sim 60 Hz fixed + interp" % [s.tick, Engine.get_frames_per_second()], C_MUTED)
	_line(x0, "state %s   vx %.0f  vy %.0f" % ["GROUND" if s.on_floor else ("DEAD" if s.dead else "AIR"), s.vx, s.vy], C_GROUND if s.on_floor else C_AIR)
	_y += 6.0
	_bar(x0, _y, "coyote %dt" % s.coyote_ticks, s.coyote_remaining(), C_COYOTE)
	_y += 18.0
	_bar(x0, _y, "buffer %dt" % s.buffer_ticks, s.buffer_remaining(), C_BUFFER)
	_y += 16.0
	_line(x0, "ghost: %s (G)" % game.ghost_label(), C_MUTED)
	_line(x0, "state hash %s" % s.state_hash(), C_MUTED)
	_sparkline(x0, _y + 8.0, 300.0, 34.0)


func _line(x: float, text: String, color: Color) -> void:
	_y += 18.0
	draw_string(_font, Vector2(x, _y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, color)


func _bar(x: float, y: float, label: String, frac: float, color: Color) -> void:
	draw_string(_font, Vector2(x, y + 11), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_MUTED)
	var bx := x + 100.0
	draw_rect(Rect2(bx, y + 1, 196, 12), Color(1, 1, 1, 0.08))
	draw_rect(Rect2(bx, y + 1, 196 * frac, 12), color)


func _sparkline(x: float, y: float, w: float, h: float) -> void:
	var ft: PackedFloat32Array = game.frame_ms
	if ft.size() < 2:
		return
	draw_rect(Rect2(x, y, w, h), Color(1, 1, 1, 0.05))
	var top := 50.0
	var pts := PackedVector2Array()
	for i in ft.size():
		pts.append(Vector2(x + w * i / 119.0, y + h - h * minf(ft[i], top) / top))
	draw_line(Vector2(x, y + h - h * 16.67 / top), Vector2(x + w, y + h - h * 16.67 / top), Color(1, 1, 1, 0.15), 1.0)
	draw_polyline(pts, C_AIR, 1.0)
	draw_string(_font, Vector2(x + w - 96, y + 12), "frame %.1f ms" % ft[ft.size() - 1], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_MUTED)
