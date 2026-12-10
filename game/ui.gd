extends RefCounted
## Small UI factory shared by the menus: labels, buttons, settings and credits panels.


static func app() -> Node:
	return Engine.get_main_loop().root.get_node("App")


static func label(text: String, size := 16, color := Color("#f4f1e8"), font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_color_override("font_outline_color", Color(0.06, 0.07, 0.11, 1))
	l.add_theme_constant_override("outline_size", 6 if size >= 20 else 4)
	l.add_theme_font_override("font", font if font else app().font_ui)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## Small dark pill behind HUD text so it reads over bright skies and clouds.
static func pill(alpha := 0.55) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.11, alpha)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	return sb


static func button(text: String, cb: Callable, min_w := 240) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 0)
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(func() -> void:
		app().play("ui_ok")
		cb.call())
	b.focus_entered.connect(func() -> void: app().play("ui_move"))
	b.mouse_entered.connect(func() -> void: b.grab_focus())
	return b


static func centered_panel(parent: Node, title: String) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.name = "Panel_" + title.replace(" ", "_")
	parent.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	if title != "":
		box.add_child(label(title, 24, Color("#f6b73c")))
	return box


## Settings: volumes, screen shake, engineering overlay, fullscreen. Saved on every change.
static func settings_panel(parent: Node, on_close: Callable) -> Control:
	var a := app()
	var box := centered_panel(parent, "SETTINGS")
	var root: Control = box.get_parent().get_parent()
	for pair in [["Master volume", "master"], ["Music volume", "music"], ["Effects volume", "sfx"]]:
		var row := HBoxContainer.new()
		var l := label(pair[0], 14)
		l.custom_minimum_size = Vector2(190, 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_child(l)
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.05
		s.value = a.settings[pair[1]]
		s.custom_minimum_size = Vector2(200, 24)
		var key: String = pair[1]
		s.value_changed.connect(func(v: float) -> void:
			a.settings[key] = v
			a.apply_settings()
			a.save()
			a.play("ui_move"))
		row.add_child(s)
		box.add_child(row)
	for pair in [["Screen shake", "shake"], ["Engineering overlay (F1)", "overlay"], ["Fullscreen (F11)", "fullscreen"]]:
		var c := CheckButton.new()
		c.text = pair[0]
		c.button_pressed = a.settings[pair[1]]
		c.add_theme_font_size_override("font_size", 14)
		var key: String = pair[1]
		c.toggled.connect(func(on: bool) -> void:
			a.settings[key] = on
			a.apply_settings()
			a.save()
			a.play("ui_ok"))
		box.add_child(c)
	var back := button("Back", func() -> void:
		root.queue_free()
		on_close.call())
	box.add_child(back)
	box.get_child(1).get_child(1).call_deferred("grab_focus")
	return root


static func credits_panel(parent: Node, on_close: Callable) -> Control:
	var box := centered_panel(parent, "CREDITS")
	var root: Control = box.get_parent().get_parent()
	for line in [
		"Design, code, sound and music: original (made for this project)",
		"Art: \"Pixel Platformer\" by Kenney (kenney.nl), CC0",
		"Fonts: \"Kenney Fonts\" by Kenney, CC0",
		"Engine: Godot 4.7.2 (MIT)",
	]:
		var l := label(line, 14)
		box.add_child(l)
	var back := button("Back", func() -> void:
		root.queue_free()
		on_close.call())
	box.add_child(back)
	back.call_deferred("grab_focus")
	return root


## How to play: controls and one line per mechanic, each with its sprite.
static func how_to_panel(parent: Node, on_close: Callable) -> Control:
	var art = load("res://game/art.gd")
	var box := centered_panel(parent, "HOW TO PLAY")
	var root: Control = box.get_parent().get_parent()
	for line in ["Move: arrows, A/D, left stick or the touch arrows", "Jump: Space, Z or W, gamepad A, touch jump (hold to go higher)",
			"Restart R   Pause Esc/P   Ghost G   Engineering overlay F1"]:
		var l := label(line, 13)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		box.add_child(l)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	box.add_child(grid)
	for item in [[art.GEM, "Gems: collect them all for a perfect run"], [art.SPIKES, "Spikes and saws: one touch and you respawn"],
			[art.FLAG_A, "Flags: checkpoints, you respawn at the last one"], [art.SPRING_UP, "Springs: land on them to launch high"],
			[art.CRUMBLE, "Cracked blocks: they fall soon after you step on them"], [art.PLANK[1], "Planks: moving platforms, wait for them"],
			[art.DOOR_BOTTOM, "Door: the exit. Beat the gold time for a medal"]]:
		var tr := TextureRect.new()
		tr.texture = art.atlas(art.TILES, art.tile_rect(item[0]))
		tr.custom_minimum_size = Vector2(28, 28)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		grid.add_child(tr)
		var l2 := label(item[1], 13)
		l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		grid.add_child(l2)
	var back := button("Back", func() -> void:
		root.queue_free()
		on_close.call())
	box.add_child(back)
	back.call_deferred("grab_focus")
	return root
