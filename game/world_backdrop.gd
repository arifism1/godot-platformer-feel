extends Node2D
## In-level parallax: gradient sky, drifting clouds, far ridge, mid hills with trees
## (or dunes with cacti in the desert). Procedural shapes plus Kenney decor sprites.

const Art = preload("res://game/art.gd")

const THEMES := {
	"meadow": {"sky_top": Color("#8fd8ff"), "sky_bottom": Color("#d9f6ff"), "far": Color("#a9dcc0"), "mid": Color("#6cc28f"), "decor": [126, 126, 124]},
	"desert": {"sky_top": Color("#ffb86b"), "sky_bottom": Color("#ffe6c2"), "far": Color("#f2c39a"), "mid": Color("#e29a62"), "decor": [127, 127, 129]},
}

var cam := Vector2.ZERO  # camera centre in world space
var theme_name := "meadow"
var t := 0.0


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _draw() -> void:
	var vp := get_viewport_rect().size
	var th: Dictionary = THEMES.get(theme_name, THEMES.meadow)
	var bands := 12
	for i in bands:
		var c: Color = th.sky_top.lerp(th.sky_bottom, float(i) / (bands - 1))
		draw_rect(Rect2(0, vp.y * i / bands, vp.x, vp.y / bands + 1), c)
	var vy := cam.y * 0.08  # slight vertical parallax so climbing feels like climbing
	# clouds
	for i in 7:
		var cx := fposmod(i * 211.0 - cam.x * 0.05 - t * (6.0 + i), vp.x + 200.0) - 100.0
		var cy := 40.0 + float((i * 53) % 140) - vy * 0.5
		_cloud(Vector2(cx, cy), 0.7 + float(i % 3) * 0.25)
	_ridge(vp, cam.x * 0.12, vp.y * 0.50 - vy, 42.0, 0.011, th.far, 3.0)
	var mid_y := vp.y * 0.64 - vy * 1.6
	_ridge(vp, cam.x * 0.28, mid_y, 26.0, 0.019, th.mid, 3.0)
	# trees / cacti on the mid hills
	var off := cam.x * 0.28
	var step := 70.0
	var k0 := int(floor(off / step))
	for k in range(k0, k0 + int(vp.x / step) + 3):
		var x := k * step - off
		if (k * 7919) % 5 == 0:
			continue
		var h := _ridge_y(k * step, mid_y, 26.0, 0.019)
		var idx: int = th.decor[absi(k) % th.decor.size()]
		draw_texture_rect_region(Art.TILES, Rect2(x - 18, h - 34, 36, 36), Art.tile_rect(idx), th.mid.darkened(0.15))


func _ridge_y(wx: float, base: float, amp: float, freq: float) -> float:
	return base - amp * (0.6 * sin(wx * freq) + 0.4 * sin(wx * freq * 2.3 + 1.7))


func _ridge(vp: Vector2, off: float, base: float, amp: float, freq: float, color: Color, px: float) -> void:
	var x := 0.0
	while x <= vp.x:
		var y := snappedf(_ridge_y(x + off, base, amp, freq), px)
		draw_rect(Rect2(x, y, px, vp.y - y), color)
		x += px


func _cloud(p: Vector2, s: float) -> void:
	var c := Color(1, 1, 1, 0.85)
	for b in [[0, 0, 14], [16, -6, 16], [34, 0, 13], [18, 6, 14]]:
		draw_circle(p + Vector2(b[0], b[1]) * s, b[2] * s, c)
