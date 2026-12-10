extends Node2D
## Parallax backdrop drawn in screen space from the Kenney background tiles:
## sky, a far hill band and a near hill band scrolling at different rates.

const Art = preload("res://game/art.gd")

var scroll := 0.0  # world x of the camera (or an auto-scroll value on menus)
var theme_row := 3  # 3 = green meadow, 2 = desert, 0 = snow (column pair in the sheet)
var t := 0.0


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _draw() -> void:
	var vp := get_viewport_rect().size
	var col := theme_row * 2
	var scale := maxf(3.0, roundf(vp.y / 180.0))
	draw_texture_rect_region(Art.BACKS, Rect2(Vector2.ZERO, vp), Art.back_rect(col), Color.WHITE)
	var band_y := vp.y * 0.42
	_band(vp, col + 8, scroll * 0.25 + t * 6.0, band_y, scale, Color.WHITE)
	_fill(vp, col + 16, band_y + 24.0 * scale, scale, Color.WHITE)


func _band(vp: Vector2, idx: int, off: float, y: float, scale: float, mod: Color) -> void:
	var w := 24.0 * scale
	var start := -fposmod(off, w * 2.0)
	var x := start
	var k := 0
	while x < vp.x:
		var i := idx if k % 2 == 0 else idx + 1 - 2 * int(idx % 2 == 1)
		draw_texture_rect_region(Art.BACKS, Rect2(x, y, w, w), Art.back_rect(i), mod)
		x += w
		k += 1


func _fill(vp: Vector2, idx: int, y: float, scale: float, mod: Color) -> void:
	var w := 24.0 * scale
	var yy := y
	while yy < vp.y:
		var x := 0.0
		while x < vp.x:
			draw_texture_rect_region(Art.BACKS, Rect2(x, yy, w, w), Art.back_rect(idx), mod)
			x += w
		yy += w
