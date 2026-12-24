extends Control
## Main menu: map, bot count and difficulty selection.

const BOT_COUNTS := [2, 3, 4, 6, 8]

var _map_names: Array[String] = []
var _map_option: OptionButton
var _bots_option: OptionButton
var _diff_option: OptionButton
var _sens_slider: HSlider
var _sens_label: Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _build_ui() -> void:
	# Background: dark concrete texture with a dark gradient overlay.
	var base := ColorRect.new()
	base.color = Color(0.035, 0.04, 0.05)
	add_child(base)
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg_path := "res://assets/misc/menu.jpg"
	if ResourceLoader.exists(bg_path):
		var bg := TextureRect.new()
		bg.texture = load(bg_path) as Texture2D
		bg.stretch_mode = TextureRect.STRETCH_TILE
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.modulate = Color(0.9, 0.95, 1.05, 1.0)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bg)
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.025, 0.035, 0.68)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Orange accent strip on the left.
	var strip := ColorRect.new()
	strip.color = UIStyle.ORANGE
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip)
	strip.anchor_left = 0.0
	strip.anchor_top = 0.0
	strip.anchor_right = 0.0
	strip.anchor_bottom = 1.0
	strip.offset_left = 0.0
	strip.offset_right = 8.0
	strip.offset_top = 0.0
	strip.offset_bottom = 0.0

	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 10)
	var outer := VBoxContainer.new()
	outer.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(outer)

	# Logo.
	var logo := TextureRect.new()
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(0, 186)
	if ResourceLoader.exists("res://assets/misc/menu_logo.png"):
		logo.texture = load("res://assets/misc/menu_logo.png") as Texture2D
	outer.add_child(logo)
	var tag := UIStyle.make_label("GODOT EDITION  •  SINGLE-PLAYER TEAM DEATHMATCH", 17, Color(0.86, 0.85, 0.8))
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(tag)
	outer.add_child(_spacer(6))

	var center := CenterContainer.new()
	outer.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.flat_box(Color(0.075, 0.09, 0.115, 0.9), Color(0.28, 0.32, 0.38), 2, 10, 20))
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 7)
	panel.add_child(col)

	# Map selector.
	var map_row := HBoxContainer.new()
	map_row.add_theme_constant_override("separation", 14)
	col.add_child(map_row)
	var map_lbl := UIStyle.make_label("MAP", 16, UIStyle.TEXT_DIM)
	map_lbl.custom_minimum_size = Vector2(118, 0)
	map_row.add_child(map_lbl)
	_map_option = OptionButton.new()
	UIStyle.style_option(_map_option, Vector2(520, 38))
	map_row.add_child(_map_option)
	_populate_maps()

	# Bot count.
	var bot_row := HBoxContainer.new()
	bot_row.add_theme_constant_override("separation", 14)
	col.add_child(bot_row)
	var bot_lbl := UIStyle.make_label("BOTS", 16, UIStyle.TEXT_DIM)
	bot_lbl.custom_minimum_size = Vector2(118, 0)
	bot_row.add_child(bot_lbl)
	_bots_option = OptionButton.new()
	UIStyle.style_option(_bots_option, Vector2(520, 38))
	bot_row.add_child(_bots_option)
	for n in BOT_COUNTS:
		_bots_option.add_item("%d bots" % n)
	var bi := BOT_COUNTS.find(Settings.bot_count)
	_bots_option.select(bi if bi >= 0 else 2)

	# Difficulty.
	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 14)
	col.add_child(diff_row)
	var diff_lbl := UIStyle.make_label("DIFFICULTY", 16, UIStyle.TEXT_DIM)
	diff_lbl.custom_minimum_size = Vector2(118, 0)
	diff_row.add_child(diff_lbl)
	_diff_option = OptionButton.new()
	UIStyle.style_option(_diff_option, Vector2(520, 38))
	diff_row.add_child(_diff_option)
	for dl in ["Easy", "Normal", "Hard"]:
		_diff_option.add_item(dl)
	_diff_option.select(clampi(Settings.difficulty, 0, 2))

	# Mouse sensitivity.
	var sens_row := HBoxContainer.new()
	sens_row.add_theme_constant_override("separation", 14)
	col.add_child(sens_row)
	var sens_lbl := UIStyle.make_label("MOUSE", 16, UIStyle.TEXT_DIM)
	sens_lbl.custom_minimum_size = Vector2(118, 0)
	sens_row.add_child(sens_lbl)
	_sens_slider = HSlider.new()
	_sens_slider.min_value = 0.3
	_sens_slider.max_value = 10.0
	_sens_slider.step = 0.05
	_sens_slider.value = clampf(Settings.mouse_sensitivity, 0.3, 10.0)
	_sens_slider.custom_minimum_size = Vector2(400, 28)
	_sens_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sens_slider.value_changed.connect(_on_sens_changed)
	sens_row.add_child(_sens_slider)
	_sens_label = UIStyle.make_label("%.2fx" % _sens_slider.value, 17, UIStyle.TEXT)
	_sens_label.custom_minimum_size = Vector2(76, 0)
	sens_row.add_child(_sens_label)

	col.add_child(_spacer(4))
	var play_btn := Button.new()
	play_btn.text = "PLAY"
	UIStyle.style_button(play_btn, true, Vector2(0, 54))
	play_btn.add_theme_font_size_override("font_size", 28)
	play_btn.pressed.connect(_on_play)
	col.add_child(play_btn)
	var quit_btn := Button.new()
	quit_btn.text = "Quit"
	UIStyle.style_button(quit_btn, false, Vector2(0, 38))
	quit_btn.add_theme_font_size_override("font_size", 19)
	quit_btn.pressed.connect(func(): get_tree().quit())
	col.add_child(quit_btn)

	# Footer.
	outer.add_child(_spacer(2))
	var footer := UIStyle.make_label(
		"WASD move  •  Space/Ctrl jump  •  Shift/C crouch  •  LMB fire  •  RMB scope  •  R reload\n" +
		"1 primary  •  2 pistol  •  3 grenades  •  4 melee  •  G quick grenade  •  MOUSE3 quick knife\n" +
		"Q/E or wheel switch  •  Tab scoreboard  •  Esc pause\n" +
		"Maps, textures, sounds and weapon models are from AssaultCube.",
		13, Color(0.72, 0.75, 0.8))
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(footer)
	_play_intro([logo, tag, center, footer])


## Menu intro (not AC): the logo, tagline, menu panel and footer fade in one after another.
## Only the alpha changes, so the layout and the buttons work right away.
func _play_intro(nodes: Array) -> void:
	var i := 0
	for n in nodes:
		var ctl: Control = n as Control
		if ctl != null:
			ctl.modulate.a = 0.0
		var tw := create_tween()
		if ctl != null:
			tw.tween_property(ctl, "modulate:a", 1.0, 0.32).set_delay(0.04 + 0.07 * float(i)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		i += 1


func _spacer(h: int) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(1, h)
	return s


func _populate_maps() -> void:
	var entries: Array[Dictionary] = []
	if Settings.DEV_MAP_ONLY:
		# Development: only the simple dev map is offered. Set Settings.DEV_MAP_ONLY = false
		# in settings.gd to restore the full original map list below.
		var dev_info := ACMap.read_header_info("res://assets/maps/" + str(Settings.DEV_MAP) + ".acmap")
		if not dev_info.is_empty():
			entries.append(dev_info)
	if entries.is_empty():
		var dir := DirAccess.open("res://assets/maps")
		if dir != null:
			dir.list_dir_begin()
			var f := dir.get_next()
			while f != "":
				if f.ends_with(".acmap"):
					var info := ACMap.read_header_info("res://assets/maps/" + f)
					if not info.is_empty():
						entries.append(info)
				f = dir.get_next()
			dir.list_dir_end()
	# Prefer ac_douze at the top for the first run, then alphabetical by title.
	entries.sort_custom(func(a, b):
		var an: String = a["name"]
		var bn: String = b["name"]
		if an == "ac_douze" and bn != "ac_douze":
			return true
		if bn == "ac_douze" and an != "ac_douze":
			return false
		return str(a["title"]).naturalnocasecmp_to(str(b["title"])) < 0)
	_map_names.clear()
	var selected := 0
	for e in entries:
		_map_names.append(str(e["name"]))
		var t: String = str(e["title"])
		if t.length() > 42:
			t = t.substr(0, 41) + "…"
		var sf: int = int(e["sfactor"])
		_map_option.add_item("%s  (%s, %d)" % [t, str(e["name"]), 1 << sf])
		if str(e["name"]) == Settings.map_name:
			selected = _map_names.size() - 1
	if _map_option.item_count > 0:
		_map_option.select(selected)
	else:
		_map_names.append("ac_douze")
		_map_option.add_item("Douze (ac_douze, 128)")
		_map_option.select(0)


func _on_sens_changed(v: float) -> void:
	if _sens_label != null:
		_sens_label.text = "%.2fx" % v


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ENTER or event.physical_keycode == KEY_KP_ENTER:
			get_viewport().set_input_as_handled()
			_on_play()


func _on_play() -> void:
	if _map_option != null and _map_option.item_count > 0:
		var idx := _map_option.selected
		if idx >= 0 and idx < _map_names.size():
			Settings.map_name = _map_names[idx]
	if Settings.DEV_MAP_ONLY:
		Settings.map_name = str(Settings.DEV_MAP)
	if _bots_option != null:
		Settings.bot_count = BOT_COUNTS[clampi(_bots_option.selected, 0, BOT_COUNTS.size() - 1)]
	if _diff_option != null:
		Settings.difficulty = clampi(_diff_option.selected, 0, 2)
	if _sens_slider != null:
		Settings.mouse_sensitivity = snappedf(float(_sens_slider.value), 0.05)
	Sfx.play(self, "res://assets/audio/misc/menu_click1.ogg", -8.0)
	get_tree().change_scene_to_file("res://scenes/game.tscn")
