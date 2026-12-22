class_name MatchOver
extends Control
## End-of-match overlay: result title, standings table, Rematch / Main Menu.

signal rematch_requested
signal menu_requested

var _title: Label
var _subtitle: Label
var _grid: GridContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := AcUi.make_panel(Color(0.05, 0.065, 0.095, 0.97), 26)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_title = AcUi.make_label("VICTORY", 44, AcUi.COL_ACCENT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	_subtitle = AcUi.make_label("", 17, AcUi.COL_DIM)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_subtitle)
	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 30)
	_grid.add_theme_constant_override("v_separation", 4)
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_grid)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var b_rematch := AcUi.make_button("REMATCH", 220, true)
	b_rematch.pressed.connect(func(): rematch_requested.emit())
	row.add_child(b_rematch)
	var b_menu := AcUi.make_button("MAIN MENU", 220)
	b_menu.pressed.connect(func(): menu_requested.emit())
	row.add_child(b_menu)


func open(title_text: String, subtitle_text: String, entries: Array, title_color: Color = AcUi.COL_ACCENT) -> void:
	_title.text = title_text
	_title.add_theme_color_override("font_color", title_color)
	_subtitle.text = subtitle_text
	for ch in _grid.get_children():
		_grid.remove_child(ch)
		ch.queue_free()
	for h in ["PLAYER", "SCORE", "K", "D", "ACC"]:
		_grid.add_child(AcUi.make_label(h, 14, AcUi.COL_DIM))
	for e in entries:
		var col: Color = e.get("color", AcUi.COL_TEXT)
		var nm: String = str(e.get("name", ""))
		if bool(e.get("is_player", false)):
			nm += "  (you)"
			col = AcUi.COL_ACCENT
		var ln := AcUi.make_label(nm, 16, col)
		ln.custom_minimum_size = Vector2(240, 0)
		_grid.add_child(ln)
		for key in ["score", "frags", "deaths", "acc"]:
			var txt := str(e.get(key, ""))
			if key == "acc":
				txt += "%"
			_grid.add_child(AcUi.make_label(txt, 16, col))
	visible = true


func close() -> void:
	visible = false
