extends Control
## Ending: celebration (confetti, hopping hero) and a credits roll with run totals.

const UI = preload("res://game/ui.gd")
const Art = preload("res://game/art.gd")
const WorldBackdrop = preload("res://game/world_backdrop.gd")
const TilemapData = preload("res://sim/tilemap_data.gd")

var backdrop := WorldBackdrop.new()
var hero := Sprite2D.new()
var roll := VBoxContainer.new()
var confetti := CPUParticles2D.new()
var t := 0.0
var hero_vy := 0.0
var hero_y := 0.0


func _ready() -> void:
	App.scene_name = "ending"
	App.play_music("meadow")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.theme_name = "desert"
	add_child(backdrop)
	var vp := get_viewport_rect().size
	confetti.position = Vector2(vp.x * 0.5, -10)
	confetti.amount = 120
	confetti.lifetime = 4.0
	confetti.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	confetti.emission_rect_extents = Vector2(vp.x * 0.5, 4)
	confetti.direction = Vector2(0, 1)
	confetti.spread = 25.0
	confetti.initial_velocity_min = 40.0
	confetti.initial_velocity_max = 120.0
	confetti.gravity = Vector2(0, 60)
	confetti.angular_velocity_min = -300.0
	confetti.angular_velocity_max = 300.0
	confetti.scale_amount_min = 3.0
	confetti.scale_amount_max = 6.0
	var g := Gradient.new()
	g.set_color(0, Color("#f6b73c"))
	g.set_color(1, Color("#7fe3ff"))
	g.add_point(0.5, Color("#ff6b8b"))
	confetti.color_initial_ramp = g
	add_child(confetti)
	hero.texture = Art.CHARS
	hero.region_enabled = true
	hero.region_rect = Art.char_rect(Art.PLAYER[0])
	hero.scale = Vector2(4, 4)
	hero.material = ShaderMaterial.new()
	hero.material.shader = load("res://game/shaders/outline.gdshader")
	add_child(hero)
	App.play("finish")

	roll.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	roll.add_theme_constant_override("separation", 10)
	add_child(roll)
	roll.add_child(UI.label("THE END", 64, Color("#f6b73c"), App.font_logo))
	roll.add_child(UI.label("You crossed the meadow and the desert.", 18))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 20)
	roll.add_child(sp)
	var gem_total := 0
	for d in App.LEVELS:
		gem_total += TilemapData.load_file(d.file).gems.size()
	if App.ending_from_speedrun:
		var best: Dictionary = App.progress.get("speedrun", {})
		roll.add_child(UI.label("SPEEDRUN  %s" % App.fmt_time(App.speedrun_total()), 28, Color("#7bd88f")))
		roll.add_child(UI.label("deaths %d   gems %d/%d   best %s" % [App.speedrun.deaths, App.speedrun.gems, gem_total, App.fmt_time(int(best.get("best_total", 0)))], 16))
		for i in App.speedrun.splits.size():
			roll.add_child(UI.label("%s  %s  %s" % [App.LEVELS[i].id, str(App.LEVELS[i].name).to_upper(), App.fmt_time(int(App.speedrun.splits[i]))], 13, Color("#d9e2f2")))
	else:
		var tot := App.totals()
		roll.add_child(UI.label("total of best times  %s" % App.fmt_time(tot.ticks), 24, Color("#7bd88f")))
		roll.add_child(UI.label("deaths on best runs %d   gems %d/%d   levels %d/%d" % [tot.deaths, tot.gems, gem_total, tot.cleared, App.LEVELS.size()], 16))
		roll.add_child(UI.label("SPEEDRUN MODE UNLOCKED: all 8 levels, one timer, splits.", 16, Color("#f6b73c")))
	var sp2 := Control.new()
	sp2.custom_minimum_size = Vector2(0, 30)
	roll.add_child(sp2)
	for line in ["CREDITS", "Design, code, sound and music: original, made for this project",
			"Music rendered in code by tools/make_music.gd", "Art: \"Pixel Platformer\" by Kenney (CC0)",
			"Fonts: \"Kenney Fonts\" by Kenney (CC0)", "Engine: Godot 4.7.2", "", "Thanks for playing!", "", "Press Enter"]:
		roll.add_child(UI.label(line, 22 if line == "CREDITS" else 15, Color("#f6b73c") if line == "CREDITS" else Color("#f4f1e8")))
	roll.position.y = vp.y * 0.18
	var tw := create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(roll, "position:y", -roll.get_combined_minimum_size().y + vp.y * 0.75, 14.0)


func _process(delta: float) -> void:
	t += delta
	backdrop.cam = Vector2(t * 40.0, 0)
	var vp := get_viewport_rect().size
	hero_vy += 1500.0 * delta
	hero_y = minf(hero_y + hero_vy * delta, 0.0)
	if hero_y >= 0.0:
		hero_vy = -560.0
	hero.position = Vector2(vp.x * 0.86, vp.y - 70.0 + hero_y)
	hero.region_rect = Art.char_rect(Art.PLAYER[1 if hero_y < 0.0 else 0])
	hero.scale = Vector2(4, 4) * (Vector2(0.85, 1.15) if hero_vy < 0.0 else Vector2(1.1, 0.9))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("confirm") or event.is_action_pressed("pause") or (event is InputEventMouseButton and event.pressed):
		App.goto("res://game/title.tscn")
