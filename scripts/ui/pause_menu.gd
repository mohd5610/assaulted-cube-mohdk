class_name PauseMenu
extends Control
## Pause overlay: Resume, Restart Match, Quit to Menu.

signal resume_requested
signal restart_requested
signal quit_requested


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := AcUi.make_panel(AcUi.COL_PANEL, 28)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(box)
	var title := AcUi.make_label("PAUSED", 32, AcUi.COL_ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := AcUi.make_label("Match is frozen", 15, AcUi.COL_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var b_res := AcUi.make_button("RESUME", 300, true)
	b_res.pressed.connect(func(): resume_requested.emit())
	box.add_child(b_res)
	var b_restart := AcUi.make_button("RESTART MATCH", 300)
	b_restart.pressed.connect(func(): restart_requested.emit())
	box.add_child(b_restart)
	var b_quit := AcUi.make_button("QUIT TO MENU", 300)
	b_quit.pressed.connect(func(): quit_requested.emit())
	box.add_child(b_quit)


func open() -> void:
	visible = true


func close() -> void:
	visible = false
