extends Control
## Overworld map: a winding path through both worlds (meadow fading into desert), one node
## per level with medal and gem badges, the hero walking between nodes, and a preview card.
## Keyboard / gamepad: left-right to move, Enter / A to play, Esc / B to go back.
## Mouse / touch: tap a node to walk there, tap it again (or Play) to start.

const UI = preload("res://game/ui.gd")
const Art = preload("res://game/art.gd")
const TilemapData = preload("res://sim/tilemap_data.gd")

const MEDAL_COLORS := {"gold": Color("#f6c945"), "silver": Color("#c9d3e0"), "bronze": Color("#d08a4e"), "": Color("#6b7388")}
## Node positions as fractions of the screen: a path that winds left to right.
const NODES := [Vector2(0.08, 0.62), Vector2(0.18, 0.44), Vector2(0.29, 0.6), Vector2(0.4, 0.42),
	Vector2(0.58, 0.58), Vector2(0.69, 0.4), Vector2(0.8, 0.57), Vector2(0.92, 0.4)]

var canvas := Node2D.new()
var hero := Sprite2D.new()
var selected := 0
var hero_pos := Vector2.ZERO
var walking := false
var t := 0.0
var card_title: Label
var card_info: Label
var card_play: Button
var header: Label
var gem_totals := {}
var maps := []


func _ready() -> void:
	App.scene_name = "level_select"
	App.play_music("title")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.draw.connect(_draw_map)
	add_child(canvas)
	hero.texture = Art.CHARS
	hero.region_enabled = true
	hero.region_rect = Art.char_rect(Art.PLAYER[0])
	hero.scale = Vector2(2.5, 2.5)
	hero.offset = Vector2(0, -12)
	hero.material = ShaderMaterial.new()
	hero.material.shader = load("res://game/shaders/outline.gdshader")
	canvas.add_child(hero)
	for d in App.LEVELS:
		maps.append(TilemapData.load_file(d.file))
	header = UI.label("", 20, Color("#f6b73c"))
	header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	header.offset_top = 14
	add_child(header)
	_build_card()
	# Start on the first unlocked level not yet cleared (or the last unlocked one).
	selected = 0
	for i in App.LEVELS.size():
		if App.is_unlocked(i):
			selected = i
			if not App.progress.has(App.LEVELS[i].id):
				break
	if App.has_meta("map_selected"):
		selected = int(App.get_meta("map_selected"))
	hero_pos = _node_pos(selected)
	_refresh()


func _node_pos(i: int) -> Vector2:
	var vp := get_viewport_rect().size
	return Vector2(NODES[i].x * vp.x, NODES[i].y * vp.y)


func _build_card() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_bottom = -12
	add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	panel.add_child(row)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(360, 0)
	row.add_child(col)
	card_title = UI.label("", 18, Color("#f6b73c"))
	card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	col.add_child(card_title)
	card_info = UI.label("", 13)
	card_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	col.add_child(card_info)
	var btns := VBoxContainer.new()
	row.add_child(btns)
	card_play = UI.button("Play", _play, 140)
	btns.add_child(card_play)
	btns.add_child(UI.button("Back", _back, 140))
	card_play.call_deferred("grab_focus")


func _refresh() -> void:
	var d: Dictionary = App.LEVELS[selected]
	var p: Dictionary = App.progress.get(d.id, {})
	var medal: String = str(p.get("medal", ""))
	var gems_total: int = maps[selected].gems.size()
	card_title.text = "%s  %s" % [d.id, str(d.name).to_upper()]
	var lines: Array[String] = []
	if not App.is_unlocked(selected):
		lines.append("Locked: clear the previous level first.")
	elif p.has("best_ticks"):
		lines.append("best %s   medal %s" % [App.fmt_time(int(p.best_ticks)), medal.to_upper() if medal != "" else "none"])
		lines.append("gems %d/%d   ghost of your best run: ready" % [int(p.get("gems", 0)), gems_total])
	else:
		lines.append("not cleared yet   gems 0/%d" % gems_total)
		var parts: PackedStringArray = str(maps[selected].meta.get("medals", "")).split(",")
		if parts.size() == 3:
			lines.append("gold under %ss  ·  silver %ss  ·  bronze %ss" % [parts[0], parts[1], parts[2]])
	card_info.text = "\n".join(lines)
	card_play.disabled = not App.is_unlocked(selected)
	var w: int = d.world
	var medals := 0
	var gems := 0
	var total := 0
	var count := 0
	for i in App.LEVELS.size():
		if App.LEVELS[i].world == w:
			count += 1
			var q: Dictionary = App.progress.get(App.LEVELS[i].id, {})
			medals += 1 if str(q.get("medal", "")) != "" else 0
			gems += int(q.get("gems", 0))
			total += maps[i].gems.size()
	header.text = "WORLD %d · %s     medals %d/%d   gems %d/%d" % [w, App.WORLDS[w], medals, count, gems, total]


func _move(dir: int) -> void:
	var nxt := clampi(selected + dir, 0, App.LEVELS.size() - 1)
	if nxt == selected or not App.is_unlocked(nxt):
		App.play("ui_back")
		return
	_walk_to(nxt)


func _walk_to(target: int) -> void:
	if walking or target == selected:
		return
	walking = true
	App.play("ui_move")
	var tw := create_tween()
	var step := 1 if target > selected else -1
	var i := selected
	while i != target:
		i += step
		tw.tween_property(self, "hero_pos", _node_pos(i), 0.22)
	selected = target
	App.set_meta("map_selected", selected)
	tw.tween_callback(func() -> void:
		walking = false
		App.play("land", 1.2))
	_refresh()


func _play() -> void:
	if walking or not App.is_unlocked(selected):
		return
	App.current_level = selected
	App.goto("res://game/play.tscn")


func _back() -> void:
	App.goto("res://game/title.tscn")


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_right") or event.is_action_pressed("right"):
		_move(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("left"):
		_move(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		_back()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in App.LEVELS.size():
			if _node_pos(i).distance_to(event.position) < 26.0 and App.is_unlocked(i):
				if i == selected:
					_play()
				else:
					_walk_to(i)
				return


func _process(delta: float) -> void:
	t += delta
	hero.position = hero_pos + Vector2(0, -24.0 - abs(sin(t * (12.0 if walking else 3.0))) * (4.0 if walking else 1.5))
	hero.region_rect = Art.char_rect(Art.PLAYER[int(t * 8.0) % 2] if walking else Art.PLAYER[0])
	canvas.queue_redraw()


func _draw_map() -> void:
	var vp := get_viewport_rect().size
	# Sky: meadow blue on the left blending into desert orange on the right.
	var cols := 48
	for k in cols:
		var f := float(k) / (cols - 1)
		var blend := smoothstep(0.42, 0.56, f)
		var top := Color("#8fd8ff").lerp(Color("#ffb86b"), blend)
		var bot := Color("#d9f6ff").lerp(Color("#ffe6c2"), blend)
		var x := vp.x * k / cols
		for b in 8:
			canvas.draw_rect(Rect2(x, vp.y * b / 8.0, vp.x / cols + 1, vp.y / 8.0 + 1), top.lerp(bot, b / 7.0))
	# Rolling land.
	var x2 := 0.0
	while x2 < vp.x:
		var f2 := x2 / vp.x
		var blend2 := smoothstep(0.42, 0.56, f2)
		var far := Color("#a9dcc0").lerp(Color("#f2c39a"), blend2)
		var near := Color("#6cc28f").lerp(Color("#e29a62"), blend2)
		var y1 := snappedf(vp.y * 0.36 - 22.0 * sin(x2 * 0.012) - 10.0 * sin(x2 * 0.031 + 1.0), 3.0)
		var y2 := snappedf(vp.y * 0.5 - 16.0 * sin(x2 * 0.02 + 2.0), 3.0)
		canvas.draw_rect(Rect2(x2, y1, 3, vp.y - y1), far)
		canvas.draw_rect(Rect2(x2, y2, 3, vp.y - y2), near)
		x2 += 3.0
	# Clouds.
	for i in 6:
		var cx := fposmod(i * 197.0 + t * (8.0 + i * 2.0), vp.x + 160.0) - 80.0
		var cy := 70.0 + (i * 37) % 70
		for blob in [[0, 0, 13], [15, -6, 15], [31, 0, 12]]:
			canvas.draw_circle(Vector2(cx + blob[0], cy + blob[1]), blob[2], Color(1, 1, 1, 0.85))
	# Decor: trees in the meadow, cacti in the desert.
	for i in 18:
		var dx := vp.x * (0.03 + i * 0.055)
		var dy := vp.y * (0.5 + 0.06 * sin(i * 2.1)) + 34.0
		var idx: int = Art.DECOR[i % 3] if dx < vp.x * 0.5 else Art.DECOR_DESERT[i % 2]
		if i % 3 != 1:
			canvas.draw_texture_rect_region(Art.TILES, Rect2(dx - 18, dy - 36, 36, 36), Art.tile_rect(idx))
	# Path: dotted curve between nodes.
	for i in App.LEVELS.size() - 1:
		var a := _node_pos(i)
		var b := _node_pos(i + 1)
		var ctrl := (a + b) * 0.5 + Vector2(0, 40.0 if i % 2 == 0 else -40.0)
		var open: bool = App.is_unlocked(i + 1)
		for s in 14:
			var u := (s + 0.5) / 14.0
			var p := a.lerp(ctrl, u).lerp(ctrl.lerp(b, u), u)
			canvas.draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color("#fff4d6") if open else Color(1, 1, 1, 0.35))
	# Nodes with badges.
	var font: Font = App.font_ui
	for i in App.LEVELS.size():
		var p2 := _node_pos(i)
		var d: Dictionary = App.LEVELS[i]
		var q: Dictionary = App.progress.get(d.id, {})
		var medal: String = str(q.get("medal", ""))
		var unlocked: bool = App.is_unlocked(i)
		var ring: Color = MEDAL_COLORS[medal] if medal != "" else (Color("#f4f1e8") if unlocked else Color("#6b7388"))
		if i == selected:
			canvas.draw_circle(p2, 27.0 + sin(t * 5.0) * 2.0, Color(1, 1, 1, 0.35))
		canvas.draw_circle(p2 + Vector2(2, 3), 20.0, Color(0, 0, 0, 0.3))
		canvas.draw_circle(p2, 20.0, ring)
		canvas.draw_circle(p2, 16.0, Color("#262b3a") if unlocked else Color("#3a3f4f"))
		var label: String = d.id if unlocked else "?"
		var sz := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		canvas.draw_string(font, p2 + Vector2(-sz.x * 0.5, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#f4f1e8"))
		if q.has("best_ticks"):
			var gtxt := "%d/%d" % [int(q.get("gems", 0)), maps[i].gems.size()]
			canvas.draw_texture_rect_region(Art.TILES, Rect2(p2 + Vector2(-22, 22), Vector2(16, 16)), Art.tile_rect(Art.GEM))
			canvas.draw_string(font, p2 + Vector2(-5, 35), gtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#ffffff"))
			if medal != "":
				canvas.draw_circle(p2 + Vector2(16, -16), 7.0, MEDAL_COLORS[medal])
				canvas.draw_circle(p2 + Vector2(16, -16), 7.0, Color(0, 0, 0, 0.5), false, 1.5)
	# World labels.
	canvas.draw_string(App.font_logo, Vector2(vp.x * 0.05, vp.y * 0.86), "MEADOW", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.55))
	canvas.draw_string(App.font_logo, Vector2(vp.x * 0.8, vp.y * 0.86), "DESERT", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.55))
