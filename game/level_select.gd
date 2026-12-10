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
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var shade := ColorRect.new()
	shade.color = Color(0.08, 0.1, 0.14, 0.35)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 18)
	add_child(col)
	col.add_child(UI.label("WORLD 1 · MEADOW", 32, Color("#f6b73c"), App.font_logo))
	var center := CenterContainer.new()
	col.add_child(center)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	center.add_child(row)
	var first: Button = null
	for i in App.LEVELS.size():
		var card := _card(i)
		row.add_child(card)
		if first == null and not card.disabled:
			first = card
		if not card.disabled and not App.progress.has(App.LEVELS[i].id):
			first = card  # focus the first level not yet cleared
	var back_c := CenterContainer.new()
	col.add_child(back_c)
	back_c.add_child(UI.button("Back", func() -> void: App.goto("res://game/title.tscn"), 160))
	if first:
		first.call_deferred("grab_focus")


func _card(i: int) -> Button:
	var def: Dictionary = App.LEVELS[i]
	var unlocked: bool = App.is_unlocked(i)
	var p: Dictionary = App.progress.get(def.id, {})
	var map = TilemapData.load_file(def.file)
	var lines: Array[String] = ["%s" % def.id, def.name, ""]
	if not unlocked:
		lines.append("LOCKED")
		lines.append("")
	elif p.has("best_ticks"):
		lines.append("best %s" % App.fmt_time(int(p.best_ticks)))
		lines.append("gems %d/%d" % [int(p.get("gems", 0)), map.gems.size()])
	else:
		lines.append("not cleared")
		lines.append("gems 0/%d" % map.gems.size())
	var medal: String = str(p.get("medal", ""))
	lines.append(medal.to_upper() if medal != "" else ("-" if unlocked else ""))
	var b := UI.button("\n".join(lines), func() -> void:
		App.current_level = i
		App.goto("res://game/play.tscn"), 200)
	b.custom_minimum_size = Vector2(200, 200)
	b.disabled = not unlocked
	b.add_theme_color_override("font_color", MEDAL_COLORS[medal] if medal != "" else Color("#f4f1e8"))
	return b


func _process(delta: float) -> void:
	t += delta
	backdrop.scroll = t * 30.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		App.goto("res://game/title.tscn")
