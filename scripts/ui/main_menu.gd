class_name MainMenu
extends Control
## Main menu: Play, Settings, Controls, Credits pages.

signal start_game(config: Dictionary)
signal quit_requested

var _pages: Dictionary = {}
var _current := "main"
var _loading := false

# play widgets
var _mode_opt: OptionButton
var _map_opt: OptionButton
var _primary_opt: OptionButton
var _bots_spin: SpinBox
var _skill_opt: OptionButton
var _score_spin: SpinBox
var _time_opt: OptionButton
var _mode_desc: Label

# settings widgets
var _name_edit: LineEdit
var _sens_slider: HSlider
var _sens_val: Label
var _fov_slider: HSlider
var _fov_val: Label
var _master_slider: HSlider
var _master_val: Label
var _sfx_slider: HSlider
var _sfx_val: Label
var _cross_opt: OptionButton
var _cross_preview: TextureRect
var _auto_check: CheckButton
var _fps_check: CheckButton
var _invert_check: CheckButton

const TIME_IDS := [300, 600, 900, 1200]
const TIME_NAMES := ["5 minutes", "10 minutes", "15 minutes", "20 minutes"]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	Game.settings_changed.connect(_sync_from_settings)
	_sync_from_settings()
	show_page("main")


func _bg() -> void:
	var bg := ColorRect.new()
	bg.color = AcUi.COL_BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var grad := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.12, 0.16, 0.24, 0.9))
	g.set_color(1, Color(0.03, 0.04, 0.07, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 64
	gt.height = 256
	gt.fill_from = Vector2(0.5, 0.0)
	gt.fill_to = Vector2(0.5, 1.0)
	grad.texture = gt
	grad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grad.stretch_mode = TextureRect.STRETCH_SCALE
	grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(grad)


func _make_page() -> Array:
	var page := CenterContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.visible = false
	add_child(page)
	var panel := AcUi.make_panel(AcUi.COL_PANEL, 26)
	page.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	return [page, box]


func _build() -> void:
	_bg()
	# ------------------------------------------------------------ main page
	var pm := _make_page()
	_pages["main"] = pm[0]
	var mbox: VBoxContainer = pm[1]
	mbox.alignment = BoxContainer.ALIGNMENT_CENTER
	var logo := TextureRect.new()
	var at := AtlasTexture.new()
	at.atlas = load("res://assets/misc/startscreen.png")
	at.region = Rect2(0, 95, 1024, 435)
	logo.texture = at
	logo.custom_minimum_size = Vector2(520, 221)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mbox.add_child(logo)
	var title := AcUi.make_label("ASSAULTCUBE — GODOT REMAKE", 28, AcUi.COL_ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mbox.add_child(title)
	var sub := AcUi.make_label("Single-player vs bots  ·  GDScript  ·  Godot 4", 16, AcUi.COL_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mbox.add_child(sub)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	mbox.add_child(spacer)
	var btn_col := VBoxContainer.new()
	btn_col.add_theme_constant_override("separation", 10)
	btn_col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mbox.add_child(btn_col)
	var b_play := AcUi.make_button("PLAY", 320, true)
	b_play.pressed.connect(func(): show_page("play"))
	btn_col.add_child(b_play)
	var b_set := AcUi.make_button("SETTINGS", 320)
	b_set.pressed.connect(func(): show_page("settings"))
	btn_col.add_child(b_set)
	var b_ctl := AcUi.make_button("CONTROLS", 320)
	b_ctl.pressed.connect(func(): show_page("controls"))
	btn_col.add_child(b_ctl)
	var b_cred := AcUi.make_button("CREDITS", 320)
	b_cred.pressed.connect(func(): show_page("credits"))
	btn_col.add_child(b_cred)
	var b_quit := AcUi.make_button("QUIT", 320)
	b_quit.pressed.connect(func(): quit_requested.emit())
	btn_col.add_child(b_quit)
	var foot := AcUi.make_label("Fan remake for offline play. AssaultCube and Cube engine credits are in CREDITS.md.", 13, AcUi.COL_DIM)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mbox.add_child(foot)

	# ------------------------------------------------------------ play page
	var pp := _make_page()
	_pages["play"] = pp[0]
	var pbox: VBoxContainer = pp[1]
	pbox.add_child(_page_title("PLAY — SINGLE-PLAYER VS BOTS"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 10)
	pbox.add_child(grid)
	grid.add_child(AcUi.make_label("Game mode", 17, AcUi.COL_DIM))
	_mode_opt = AcUi.make_option(Modes.mode_names(), 0)
	grid.add_child(_mode_opt)
	grid.add_child(AcUi.make_label("Map", 17, AcUi.COL_DIM))
	_map_opt = AcUi.make_option(Maps.map_names(), 0)
	grid.add_child(_map_opt)
	grid.add_child(AcUi.make_label("Primary weapon", 17, AcUi.COL_DIM))
	_primary_opt = AcUi.make_option(Weapons.primary_names(), 0)
	grid.add_child(_primary_opt)
	grid.add_child(AcUi.make_label("Bots", 17, AcUi.COL_DIM))
	_bots_spin = AcUi.make_spin(0, 10, 1, 5)
	grid.add_child(_bots_spin)
	grid.add_child(AcUi.make_label("Bot skill", 17, AcUi.COL_DIM))
	_skill_opt = AcUi.make_option(BotSkills.names(), 2)
	grid.add_child(_skill_opt)
	grid.add_child(AcUi.make_label("Score limit", 17, AcUi.COL_DIM))
	_score_spin = AcUi.make_spin(1, 50, 1, 20)
	grid.add_child(_score_spin)
	grid.add_child(AcUi.make_label("Time limit", 17, AcUi.COL_DIM))
	_time_opt = AcUi.make_option(TIME_NAMES, 1)
	grid.add_child(_time_opt)
	_mode_desc = AcUi.make_label("", 15, AcUi.COL_TEXT)
	_mode_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mode_desc.custom_minimum_size = Vector2(620, 70)
	pbox.add_child(_mode_desc)
	var prow := HBoxContainer.new()
	prow.alignment = BoxContainer.ALIGNMENT_CENTER
	prow.add_theme_constant_override("separation", 14)
	pbox.add_child(prow)
	var start_btn := AcUi.make_button("START MATCH", 260, true)
	start_btn.pressed.connect(_on_start_pressed)
	prow.add_child(start_btn)
	var back_play := AcUi.make_button("BACK", 160)
	back_play.pressed.connect(func(): show_page("main"))
	prow.add_child(back_play)
	_mode_opt.item_selected.connect(_on_mode_changed)
	_update_mode_desc()

	# ------------------------------------------------------------ settings page
	var sp := _make_page()
	_pages["settings"] = sp[0]
	var sbox: VBoxContainer = sp[1]
	sbox.add_child(_page_title("SETTINGS"))
	var sgrid := GridContainer.new()
	sgrid.columns = 2
	sgrid.add_theme_constant_override("h_separation", 18)
	sgrid.add_theme_constant_override("v_separation", 9)
	sbox.add_child(sgrid)

	sgrid.add_child(AcUi.make_label("Player name", 17, AcUi.COL_DIM))
	_name_edit = AcUi.make_text_edit(str(Game.settings.player_name), "Name")
	_name_edit.text_changed.connect(func(t): _apply_setting("player_name", t))
	sgrid.add_child(_name_edit)

	sgrid.add_child(AcUi.make_label("Mouse sensitivity", 17, AcUi.COL_DIM))
	var sens_row := _slider_row(0.3, 3.0, 0.05)
	_sens_slider = sens_row[0]
	_sens_val = sens_row[1]
	sgrid.add_child(sens_row[2])
	_sens_slider.value_changed.connect(func(v): _apply_setting("mouse_sens", snappedf(v, 0.05)))

	sgrid.add_child(AcUi.make_label("Field of view", 17, AcUi.COL_DIM))
	var fov_row := _slider_row(70.0, 120.0, 1.0)
	_fov_slider = fov_row[0]
	_fov_val = fov_row[1]
	sgrid.add_child(fov_row[2])
	_fov_slider.value_changed.connect(func(v): _apply_setting("fov", snappedf(v, 1.0)))

	sgrid.add_child(AcUi.make_label("Master volume", 17, AcUi.COL_DIM))
	var m_row := _slider_row(0.0, 100.0, 1.0)
	_master_slider = m_row[0]
	_master_val = m_row[1]
	sgrid.add_child(m_row[2])
	_master_slider.value_changed.connect(func(v): _apply_setting("master_vol", snappedf(v, 1.0) / 100.0))

	sgrid.add_child(AcUi.make_label("SFX volume", 17, AcUi.COL_DIM))
	var s_row := _slider_row(0.0, 100.0, 1.0)
	_sfx_slider = s_row[0]
	_sfx_val = s_row[1]
	sgrid.add_child(s_row[2])
	_sfx_slider.value_changed.connect(func(v): _apply_setting("sfx_vol", snappedf(v, 1.0) / 100.0))

	sgrid.add_child(AcUi.make_label("Crosshair", 17, AcUi.COL_DIM))
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 12)
	_cross_opt = AcUi.make_option(Game.CROSSHAIRS, 0, 200)
	_cross_opt.item_selected.connect(_on_crosshair_changed)
	crow.add_child(_cross_opt)
	_cross_preview = TextureRect.new()
	_cross_preview.custom_minimum_size = Vector2(72, 72)
	_cross_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cross_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_cross_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var prev_bg := AcUi.stylebox(Color(0.02, 0.025, 0.035, 1.0), AcUi.COL_BORDER, 1, 4, 4)
	var prev_panel := PanelContainer.new()
	prev_panel.add_theme_stylebox_override("panel", prev_bg)
	prev_panel.add_child(_cross_preview)
	crow.add_child(prev_panel)
	sgrid.add_child(crow)

	sgrid.add_child(AcUi.make_label("Options", 17, AcUi.COL_DIM))
	var opt_col := VBoxContainer.new()
	_auto_check = AcUi.make_check("Auto-reload when empty", true)
	_auto_check.toggled.connect(func(on): _apply_setting("auto_reload", on))
	opt_col.add_child(_auto_check)
	_fps_check = AcUi.make_check("Show FPS counter", false)
	_fps_check.toggled.connect(func(on): _apply_setting("show_fps", on))
	opt_col.add_child(_fps_check)
	_invert_check = AcUi.make_check("Invert mouse Y", false)
	_invert_check.toggled.connect(func(on): _apply_setting("invert_y", on))
	opt_col.add_child(_invert_check)
	sgrid.add_child(opt_col)
	var s_back_row := HBoxContainer.new()
	s_back_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var back_set := AcUi.make_button("BACK", 180)
	back_set.pressed.connect(func(): show_page("main"))
	s_back_row.add_child(back_set)
	sbox.add_child(s_back_row)

	# ------------------------------------------------------------ controls page
	var cp := _make_page()
	_pages["controls"] = cp[0]
	var cbox: VBoxContainer = cp[1]
	cbox.add_child(_page_title("CONTROLS"))
	var ctrl_text := "W A S D  —  move\nSpace  —  jump\nCtrl / C / Shift  —  crouch\nMouse  —  look\nLeft mouse  —  fire\nRight mouse  —  sniper scope\nR  —  reload\n1  —  primary weapon\n2  —  pistol / akimbo\n3  —  grenades\n4  —  knife\nQ  —  last weapon\nG  —  quick grenade\nMouse wheel  —  cycle weapons\nTab (hold)  —  scoreboard\nEsc  —  pause\n\nPickups: health +33, helmet +25 armour, armour +50 armour, clips +20 pistol ammo, ammo (primary), grenade, akimbo (25 s dual pistols)."
	var cl := AcUi.make_label(ctrl_text, 16, AcUi.COL_TEXT)
	cl.custom_minimum_size = Vector2(560, 0)
	cbox.add_child(cl)
	var c_back_row := HBoxContainer.new()
	c_back_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var back_ctl := AcUi.make_button("BACK", 180)
	back_ctl.pressed.connect(func(): show_page("main"))
	c_back_row.add_child(back_ctl)
	cbox.add_child(c_back_row)

	# ------------------------------------------------------------ credits page
	var crp := _make_page()
	_pages["credits"] = crp[0]
	var crbox: VBoxContainer = crp[1]
	crbox.add_child(_page_title("CREDITS & LICENSES"))
	var credits_text := "AssaultCube (AC 1.3) — free, open-source FPS by the AssaultCube team, based on the Cube engine by Wouter van Oortmerssen and the Cube 2 / Sauerbraten engine by Lee Salzman.\n\nCube Bot by Michel \"MitaMan\" Fleysher and contributors.\n\nThis Godot 4 remake recreates AC gameplay in GDScript. It reuses selected original audio, crosshairs, menu art and scope graphics under their original licenses, and two Creative Commons wall textures:\n· stonewall_4.jpg — openfootage.net (CC BY 3.0 AT)\n· new_bricks_3.jpg — jamz (CC BY-SA 3.0)\n· crosshairs — CC BY-SA 2.0\n· startscreen.png — CC BY-NC-SA 3.0\n\nAssaultCube weapon models (md2/md3) and most restricted textures were NOT copied; weapons, bots and arenas are built procedurally from primitives. Soundtracks were not copied.\n\nFull license texts are in the licenses/ folder and CREDITS.md. This is a non-commercial fan project."
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(640, 320)
	var rl := AcUi.make_label(credits_text, 15, AcUi.COL_TEXT)
	rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rl.custom_minimum_size = Vector2(610, 0)
	scroll.add_child(rl)
	crbox.add_child(scroll)
	var cr_back_row := HBoxContainer.new()
	cr_back_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var back_cr := AcUi.make_button("BACK", 180)
	back_cr.pressed.connect(func(): show_page("main"))
	cr_back_row.add_child(back_cr)
	crbox.add_child(cr_back_row)


func _page_title(text: String) -> Label:
	var l := AcUi.make_label(text, 26, AcUi.COL_ACCENT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _slider_row(minv: float, maxv: float, stepv: float) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var s := AcUi.make_slider(minv, maxv, stepv, minv, 210.0)
	row.add_child(s)
	var val := AcUi.make_label("", 15, AcUi.COL_DIM)
	val.custom_minimum_size = Vector2(48, 0)
	row.add_child(val)
	return [s, val, row]


func _apply_setting(key: String, value) -> void:
	if _loading:
		return
	Game.set_setting(key, value)


func _sync_from_settings() -> void:
	if _name_edit == null:
		return
	_loading = true
	var st := Game.settings
	_name_edit.text = str(st.player_name)
	_sens_slider.value = float(st.mouse_sens)
	_sens_val.text = "%.2f" % float(st.mouse_sens)
	_fov_slider.value = float(st.fov)
	_fov_val.text = "%d" % int(round(float(st.fov)))
	_master_slider.value = float(st.master_vol) * 100.0
	_master_val.text = "%d%%" % int(round(float(st.master_vol) * 100.0))
	_sfx_slider.value = float(st.sfx_vol) * 100.0
	_sfx_val.text = "%d%%" % int(round(float(st.sfx_vol) * 100.0))
	var ci := Game.CROSSHAIRS.find(str(st.crosshair))
	if ci >= 0:
		_cross_opt.selected = ci
	_cross_preview.texture = get_crosshair_texture(str(st.crosshair))
	_auto_check.button_pressed = bool(st.auto_reload)
	_fps_check.button_pressed = bool(st.show_fps)
	_invert_check.button_pressed = bool(st.invert_y)
	var pi := Weapons.PRIMARY_KEYS.find(str(st.primary))
	if pi >= 0 and _primary_opt != null:
		_primary_opt.selected = pi
	_loading = false


static var _ch_cache: Dictionary = {}


static func get_crosshair_texture(name: String) -> Texture2D:
	# AC crosshair PNGs are white-on-black RGB. Convert luminance to alpha once so the
	# HUD can draw a white additive crosshair with a dark outline on any background.
	if _ch_cache.has(name):
		return _ch_cache[name]
	var path := "res://assets/crosshairs/%s.png" % name
	if not ResourceLoader.exists(path):
		return null
	var r = load(path)
	if not (r is Texture2D):
		return null
	var src: Texture2D = r
	var img: Image = src.get_image()
	if img == null:
		return src
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c: Color = img.get_pixel(x, y)
			var lum: float = maxf(c.r, maxf(c.g, c.b))
			if lum < 0.03:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				img.set_pixel(x, y, Color(clampf(c.r / lum, 0.0, 1.0), clampf(c.g / lum, 0.0, 1.0), clampf(c.b / lum, 0.0, 1.0), clampf(lum, 0.0, 1.0)))
	var tex := ImageTexture.create_from_image(img)
	_ch_cache[name] = tex
	return tex


func _on_crosshair_changed(idx: int) -> void:
	var name: String = Game.CROSSHAIRS[clampi(idx, 0, Game.CROSSHAIRS.size() - 1)]
	_cross_preview.texture = get_crosshair_texture(name)
	_apply_setting("crosshair", name)


func _on_mode_changed(idx: int) -> void:
	var m: Dictionary = Modes.DATA[clampi(idx, 0, Modes.DATA.size() - 1)]
	_score_spin.value = float(m.score_limit)
	if _loading:
		return
	_update_mode_desc()


func _update_mode_desc() -> void:
	var idx := _mode_opt.selected if _mode_opt != null else 0
	var m: Dictionary = Modes.DATA[clampi(idx, 0, Modes.DATA.size() - 1)]
	if _mode_desc != null:
		_mode_desc.text = str(m.desc)


func show_page(name: String) -> void:
	_current = name
	for k in _pages.keys():
		_pages[k].visible = (k == name)
	if name == "settings":
		_sync_from_settings()


func current_page() -> String:
	return _current


func open() -> void:
	visible = true
	show_page("main")


func collect_config() -> Dictionary:
	var mode_idx := clampi(_mode_opt.selected, 0, Modes.DATA.size() - 1)
	var map_idx := clampi(_map_opt.selected, 0, Maps.DATA.size() - 1)
	var prim_idx := clampi(_primary_opt.selected, 0, Weapons.PRIMARY_KEYS.size() - 1)
	var time_idx := clampi(_time_opt.selected, 0, TIME_IDS.size() - 1)
	return {
		"mode_id": str(Modes.DATA[mode_idx].id),
		"map_id": str(Maps.DATA[map_idx].id),
		"primary_id": Weapons.primary_id_from_key(str(Weapons.PRIMARY_KEYS[prim_idx])),
		"primary_key": str(Weapons.PRIMARY_KEYS[prim_idx]),
		"bots": int(_bots_spin.value),
		"skill": clampi(_skill_opt.selected, 0, BotSkills.SKILLS.size() - 1),
		"score_limit": int(_score_spin.value),
		"time_limit": int(TIME_IDS[time_idx]),
	}


func _on_start_pressed() -> void:
	var cfg := collect_config()
	Sfx.play("misc/menu_click1", -6.0)
	start_game.emit(cfg)


func set_config_for_test(cfg: Dictionary) -> void:
	# used by the automated test runner
	for i in Modes.DATA.size():
		if str(Modes.DATA[i].id) == str(cfg.get("mode_id", "dm")):
			_mode_opt.selected = i
	for i in Maps.DATA.size():
		if str(Maps.DATA[i].id) == str(cfg.get("map_id", Maps.DEFAULT_MAP)):
			_map_opt.selected = i
	for i in Weapons.PRIMARY_KEYS.size():
		if str(Weapons.PRIMARY_KEYS[i]) == str(cfg.get("primary_key", "assault")):
			_primary_opt.selected = i
	_bots_spin.value = float(cfg.get("bots", 5))
	_skill_opt.selected = int(cfg.get("skill", 2))
	_score_spin.value = float(cfg.get("score_limit", 20))
	var ti := TIME_IDS.find(int(cfg.get("time_limit", 600)))
	if ti >= 0:
		_time_opt.selected = ti
	_update_mode_desc()
