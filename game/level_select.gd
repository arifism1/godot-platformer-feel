extends Control
## Level select: one card per level with best time, medal and gems; levels unlock in order.

const UI = preload("res://game/ui.gd")
const Backdrop = preload("res://game/backdrop.gd")
const TilemapData = preload("res://sim/tilemap_data.gd")

const MEDAL_COLORS := {"gold": Color("#f6c945"), "silver": Color("#c9d3e0"), "bronze": Color("#d08a4e"), "": Color("#6b7388")}

var backdrop := Backdrop.new()
var t := 0.0


func _ready() -> void:
	App.scene_name = "level_select"
	App.play_music("title")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var shade := ColorRect.new()
	shade.color = Color(0.08, 0.1, 0.14, 0.45)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 10)
	add_child(col)
	col.add_child(UI.label("WORLD MAP", 32, Color("#f6b73c"), App.font_logo))
	var focus_card: Button = null
	var first_card: Button = null
	for w in App.WORLDS:
		var idx: Array = []
		for i in App.LEVELS.size():
			if App.LEVELS[i].world == w:
				idx.append(i)
		var golds := 0
		var medals := 0
		var gems := 0
		var gems_total := 0
		for i in idx:
			var p: Dictionary = App.progress.get(App.LEVELS[i].id, {})
			var m: String = str(p.get("medal", ""))
			medals += 1 if m != "" else 0
			golds += 1 if m == "gold" else 0
			gems += int(p.get("gems", 0))
			gems_total += TilemapData.load_file(App.LEVELS[i].file).gems.size()
		col.add_child(UI.label("WORLD %d · %s      medals %d/%d   gold %d/%d   gems %d/%d" % [w, App.WORLDS[w], medals, idx.size(), golds, idx.size(), gems, gems_total], 14, Color("#d9e2f2")))
		var center := CenterContainer.new()
		col.add_child(center)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		center.add_child(row)
		for i in idx:
			var card := _card(i)
			row.add_child(card)
			if first_card == null:
				first_card = card
			if not card.disabled and focus_card == null and not App.progress.has(App.LEVELS[i].id):
				focus_card = card
	var back_c := CenterContainer.new()
	col.add_child(back_c)
	back_c.add_child(UI.button("Back", func() -> void: App.goto("res://game/title.tscn"), 160))
	(focus_card if focus_card else first_card).call_deferred("grab_focus")


func _card(i: int) -> Button:
	var def: Dictionary = App.LEVELS[i]
	var unlocked: bool = App.is_unlocked(i)
	var p: Dictionary = App.progress.get(def.id, {})
	var map = TilemapData.load_file(def.file)
	var medal: String = str(p.get("medal", ""))
	var lines: Array[String] = ["%s  %s" % [def.id, str(def.name).to_upper()]]
	if not unlocked:
		lines.append("LOCKED")
		lines.append("")
	elif p.has("best_ticks"):
		lines.append("best %s" % App.fmt_time(int(p.best_ticks)))
		lines.append("%s  ·  gems %d/%d" % [medal.to_upper() if medal != "" else "no medal", int(p.get("gems", 0)), map.gems.size()])
	else:
		lines.append("not cleared")
		lines.append("gems 0/%d" % map.gems.size())
	var b := UI.button("\n".join(lines), func() -> void:
		App.current_level = i
		App.goto("res://game/play.tscn"), 196)
	b.custom_minimum_size = Vector2(196, 92)
	b.add_theme_font_size_override("font_size", 12)
	b.disabled = not unlocked
	b.add_theme_color_override("font_color", MEDAL_COLORS[medal] if medal != "" else Color("#f4f1e8"))
	return b


func _process(delta: float) -> void:
	t += delta
	backdrop.scroll = t * 30.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		App.goto("res://game/title.tscn")
