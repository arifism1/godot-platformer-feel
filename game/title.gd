extends Control
## Title screen: wordmark, animated parallax backdrop with a running hero, main menu.

const Art = preload("res://game/art.gd")
const UI = preload("res://game/ui.gd")
const Backdrop = preload("res://game/backdrop.gd")

var backdrop := Backdrop.new()
var strip := Node2D.new()
var hero := Sprite2D.new()
var menu := VBoxContainer.new()
var logo: Label
var t := 0.0
var hero_y := 0.0
var hero_vy := 0.0


func _ready() -> void:
	App.scene_name = "title"
	App.play_music("title")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	strip.draw.connect(_draw_strip)
	add_child(strip)
	hero.texture = Art.CHARS
	hero.region_enabled = true
	hero.region_rect = Art.char_rect(0)
	hero.scale = Vector2(3, 3)
	hero.centered = true
	strip.add_child(hero)

	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 8)
	add_child(col)
	logo = UI.label("COYOTE TIME", 72, Color("#f6b73c"), App.font_logo)
	logo.add_theme_constant_override("shadow_offset_x", 5)
	logo.add_theme_constant_override("shadow_offset_y", 5)
	logo.add_theme_color_override("font_shadow_color", Color("#3a2a1a"))
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, 96)
	col.add_child(holder)
	holder.add_child(logo)
	logo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_child(UI.label("a tiny precision platformer", 18, Color("#2b3a2f")))
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 18)
	col.add_child(spacer)
	var center := CenterContainer.new()
	col.add_child(center)
	menu.add_theme_constant_override("separation", 8)
	center.add_child(menu)
	var has_progress: bool = not App.progress.is_empty()
	menu.add_child(UI.button("Continue" if has_progress else "Play", _play))
	if App.speedrun_unlocked():
		menu.add_child(UI.button("Speedrun", func() -> void: App.start_speedrun()))
	menu.add_child(UI.button("How to play", _how_to))
	menu.add_child(UI.button("Settings", _settings))
	menu.add_child(UI.button("Credits", _credits))
	var hint := UI.label("Enter to start  ·  F11 fullscreen  ·  M mute", 12, Color("#2b3a2f"))
	col.add_child(hint)
	menu.get_child(0).call_deferred("grab_focus")


func _process(delta: float) -> void:
	t += delta
	backdrop.scroll = t * 60.0
	logo.position.y = sin(t * 2.0) * 4.0
	# The hero runs in place and hops every so often.
	hero_vy += 1400.0 * delta
	hero_y = minf(hero_y + hero_vy * delta, 0.0)
	if hero_y >= 0.0 and fmod(t, 1.6) < delta:
		hero_vy = -520.0
	var ground := get_viewport_rect().size.y - 54.0
	hero.position = Vector2(get_viewport_rect().size.x * 0.22, ground - 48.0 + hero_y)
	hero.region_rect = Art.char_rect(Art.PLAYER[int(t * 10.0) % 2] if hero_y >= 0.0 else Art.PLAYER[1])
	strip.queue_redraw()


func _draw_strip() -> void:
	var vp := get_viewport_rect().size
	var s := 3.0
	var w := Art.T * s
	var off := fposmod(t * 160.0, w)
	var x := -off
	var i := 0
	while x < vp.x:
		strip.draw_texture_rect_region(Art.TILES, Rect2(x, vp.y - 54.0, w, w), Art.tile_rect(Art.GRASS_MID))
		x += w
		i += 1


func _play() -> void:
	App.goto("res://game/level_select.tscn")


func _settings() -> void:
	menu.visible = false
	UI.settings_panel(self, func() -> void:
		menu.visible = true
		menu.get_child(0).grab_focus())


func _credits() -> void:
	menu.visible = false
	UI.credits_panel(self, func() -> void:
		menu.visible = true
		menu.get_child(0).grab_focus())


func _how_to() -> void:
	menu.visible = false
	UI.how_to_panel(self, func() -> void:
		menu.visible = true
		menu.get_child(0).grab_focus())
