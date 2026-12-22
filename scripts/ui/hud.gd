class_name Hud
extends Control
## In-game HUD: crosshair, hit marker, scope, health/armour, ammo, scores, flags, kill feed, scoreboard.

var _crosshair: TextureRect
var _crosshair_bg: TextureRect
var _hit_marker: Control
var _hit_rects: Array[ColorRect] = []
var _hit_timer := 0.0
var _vignette: ColorRect
var _vignette_a := 0.0
var _scope: TextureRect

var _mode_label: Label
var _time_label: Label
var _score_label: Label
var _round_label: Label
var _fps_label: Label
var _flag_labels: Array[Label] = []

var _hp_num: Label
var _ar_num: Label
var _hp_bar: ProgressBar
var _ar_bar: ProgressBar
var _hp_fill: StyleBoxFlat
var _ar_fill: StyleBoxFlat

var _weapon_label: Label
var _ammo_label: Label
var _reload_bar: ProgressBar
var _nade_label: Label
var _akimbo_label: Label

var _ann_label: Label
var _ann_timer := 0.0
var _respawn_label: Label
var _killfeed: VBoxContainer
var _feed: Array = []

var _sb_panel: PanelContainer
var _sb_grid: GridContainer
var _sb_title: Label
var _sb_timer := 0.0
var _crosshair_name := ""
var _crosshair_tex: Texture2D = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func _build() -> void:
	# damage vignette
	_vignette = ColorRect.new()
	_vignette.color = Color(0.8, 0.05, 0.03, 0.0)
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vignette)

	# sniper scope overlay
	_scope = TextureRect.new()
	var st:= load("res://assets/misc/scope.png")
	_scope.texture = st
	_scope.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_scope.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_scope.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope.visible = false
	add_child(_scope)

	# crosshair dark outline (drawn first, behind the additive white crosshair)
	_crosshair_bg = TextureRect.new()
	_crosshair_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_crosshair_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_crosshair_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_crosshair_bg.modulate = Color(0.0, 0.0, 0.0, 0.8)
	_crosshair_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_bg.anchor_left = 0.5
	_crosshair_bg.anchor_right = 0.5
	_crosshair_bg.anchor_top = 0.5
	_crosshair_bg.anchor_bottom = 0.5
	_crosshair_bg.offset_left = -35
	_crosshair_bg.offset_right = 35
	_crosshair_bg.offset_top = -35
	_crosshair_bg.offset_bottom = 35
	add_child(_crosshair_bg)

	# crosshair
	_crosshair = TextureRect.new()
	_crosshair.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_crosshair.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_crosshair.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_crosshair.material = Materials.additive_2d()
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.anchor_left = 0.5
	_crosshair.anchor_right = 0.5
	_crosshair.anchor_top = 0.5
	_crosshair.anchor_bottom = 0.5
	_crosshair.offset_left = -32
	_crosshair.offset_right = 32
	_crosshair.offset_top = -32
	_crosshair.offset_bottom = 32
	add_child(_crosshair)

	# hit marker
	_hit_marker = Control.new()
	_hit_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_marker.anchor_left = 0.5
	_hit_marker.anchor_right = 0.5
	_hit_marker.anchor_top = 0.5
	_hit_marker.anchor_bottom = 0.5
	_hit_marker.visible = false
	add_child(_hit_marker)
	for i in 4:
		var r := ColorRect.new()
		r.color = Color(1, 1, 1, 0.95)
		r.size = Vector2(14, 3)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hit_marker.add_child(r)
		_hit_rects.append(r)
	# positions: 4 diagonal pieces around the center
	_hit_rects[0].position = Vector2(-22, -18)
	_hit_rects[0].rotation_degrees = -45
	_hit_rects[1].position = Vector2(8, -18)
	_hit_rects[1].rotation_degrees = 45
	_hit_rects[2].position = Vector2(-22, 15)
	_hit_rects[2].rotation_degrees = 45
	_hit_rects[3].position = Vector2(8, 15)
	_hit_rects[3].rotation_degrees = -45

	# ---------------- top-left panel
	var tl := AcUi.make_panel(AcUi.COL_PANEL, 12)
	tl.anchor_left = 0.0
	tl.anchor_top = 0.0
	tl.anchor_right = 0.0
	tl.anchor_bottom = 0.0
	tl.offset_left = 16
	tl.offset_top = 16
	tl.offset_right = 16
	tl.offset_bottom = 16
	tl.custom_minimum_size = Vector2(330, 0)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tl)
	var tlv := VBoxContainer.new()
	tlv.add_theme_constant_override("separation", 2)
	tl.add_child(tlv)
	_mode_label = AcUi.make_label("", 15, AcUi.COL_ACCENT)
	tlv.add_child(_mode_label)
	var time_row := HBoxContainer.new()
	time_row.add_theme_constant_override("separation", 12)
	tlv.add_child(time_row)
	_time_label = AcUi.make_label("10:00", 26, AcUi.COL_TEXT)
	time_row.add_child(_time_label)
	_fps_label = AcUi.make_label("", 14, AcUi.COL_DIM)
	_fps_label.size_flags_vertical = Control.SIZE_SHRINK_END
	time_row.add_child(_fps_label)
	_score_label = AcUi.make_label("", 19, AcUi.COL_TEXT)
	tlv.add_child(_score_label)
	_round_label = AcUi.make_label("", 14, AcUi.COL_DIM)
	tlv.add_child(_round_label)
	for i in 3:
		var fl := AcUi.make_label("", 13, AcUi.COL_TEXT)
		fl.visible = false
		tlv.add_child(fl)
		_flag_labels.append(fl)

	# ---------------- top-right kill feed
	_killfeed = VBoxContainer.new()
	_killfeed.anchor_left = 1.0
	_killfeed.anchor_top = 0.0
	_killfeed.anchor_right = 1.0
	_killfeed.anchor_bottom = 0.0
	_killfeed.offset_left = -516
	_killfeed.offset_top = 16
	_killfeed.offset_right = -16
	_killfeed.offset_bottom = 16
	_killfeed.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_killfeed.add_theme_constant_override("separation", 3)
	_killfeed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_killfeed)

	# ---------------- announcement + respawn
	_ann_label = AcUi.make_label("", 26, AcUi.COL_ACCENT)
	_ann_label.anchor_left = 0.5
	_ann_label.anchor_right = 0.5
	_ann_label.anchor_top = 0.0
	_ann_label.anchor_bottom = 0.0
	_ann_label.offset_left = -480
	_ann_label.offset_right = 480
	_ann_label.offset_top = 96
	_ann_label.offset_bottom = 136
	_ann_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ann_label.add_theme_constant_override("outline_size", 6)
	_ann_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_ann_label.modulate.a = 0.0
	_ann_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ann_label)

	_respawn_label = AcUi.make_label("", 22, Color(1.0, 0.86, 0.55))
	_respawn_label.anchor_left = 0.5
	_respawn_label.anchor_right = 0.5
	_respawn_label.anchor_top = 0.5
	_respawn_label.anchor_bottom = 0.5
	_respawn_label.offset_left = -320
	_respawn_label.offset_right = 320
	_respawn_label.offset_top = 80
	_respawn_label.offset_bottom = 116
	_respawn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_respawn_label.add_theme_constant_override("outline_size", 6)
	_respawn_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_respawn_label.visible = false
	_respawn_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_respawn_label)

	# ---------------- bottom-left status
	var bl := AcUi.make_panel(AcUi.COL_PANEL, 12)
	bl.anchor_left = 0.0
	bl.anchor_right = 0.0
	bl.anchor_top = 1.0
	bl.anchor_bottom = 1.0
	bl.offset_left = 16
	bl.offset_right = 16
	bl.offset_top = -16
	bl.offset_bottom = -16
	bl.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bl.custom_minimum_size = Vector2(300, 0)
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bl)
	var blv := VBoxContainer.new()
	blv.add_theme_constant_override("separation", 3)
	bl.add_child(blv)
	var hp_row := HBoxContainer.new()
	blv.add_child(hp_row)
	hp_row.add_child(AcUi.make_label("HEALTH", 14, AcUi.COL_DIM))
	var sp1 := Control.new()
	sp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_row.add_child(sp1)
	_hp_num = AcUi.make_label("100", 20, AcUi.COL_GOOD)
	hp_row.add_child(_hp_num)
	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(270, 12)
	_hp_bar.max_value = 100
	_hp_bar.show_percentage = false
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_fill = AcUi.stylebox(AcUi.COL_GOOD, Color(0, 0, 0, 0), 0, 3, 0)
	_hp_bar.add_theme_stylebox_override("background", AcUi.stylebox(Color(0.05, 0.06, 0.08, 0.9), Color(0, 0, 0, 0), 0, 3, 0))
	_hp_bar.add_theme_stylebox_override("fill", _hp_fill)
	blv.add_child(_hp_bar)
	var ar_row := HBoxContainer.new()
	blv.add_child(ar_row)
	ar_row.add_child(AcUi.make_label("ARMOUR", 14, AcUi.COL_DIM))
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ar_row.add_child(sp2)
	_ar_num = AcUi.make_label("0", 20, Color(0.45, 0.7, 1.0))
	ar_row.add_child(_ar_num)
	_ar_bar = ProgressBar.new()
	_ar_bar.custom_minimum_size = Vector2(270, 10)
	_ar_bar.max_value = 100
	_ar_bar.show_percentage = false
	_ar_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ar_fill = AcUi.stylebox(Color(0.35, 0.62, 1.0), Color(0, 0, 0, 0), 0, 3, 0)
	_ar_bar.add_theme_stylebox_override("background", AcUi.stylebox(Color(0.05, 0.06, 0.08, 0.9), Color(0, 0, 0, 0), 0, 3, 0))
	_ar_bar.add_theme_stylebox_override("fill", _ar_fill)
	blv.add_child(_ar_bar)

	# ---------------- bottom-right weapon panel
	var br := AcUi.make_panel(AcUi.COL_PANEL, 12)
	br.anchor_left = 1.0
	br.anchor_right = 1.0
	br.anchor_top = 1.0
	br.anchor_bottom = 1.0
	br.offset_left = -16
	br.offset_right = -16
	br.offset_top = -16
	br.offset_bottom = -16
	br.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	br.grow_vertical = Control.GROW_DIRECTION_BEGIN
	br.custom_minimum_size = Vector2(280, 0)
	br.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(br)
	var brv := VBoxContainer.new()
	brv.add_theme_constant_override("separation", 2)
	br.add_child(brv)
	_weapon_label = AcUi.make_label("", 17, AcUi.COL_ACCENT)
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	brv.add_child(_weapon_label)
	_ammo_label = AcUi.make_label("", 38, AcUi.COL_TEXT)
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	brv.add_child(_ammo_label)
	_reload_bar = ProgressBar.new()
	_reload_bar.custom_minimum_size = Vector2(250, 8)
	_reload_bar.max_value = 100
	_reload_bar.show_percentage = false
	_reload_bar.visible = false
	_reload_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reload_bar.add_theme_stylebox_override("background", AcUi.stylebox(Color(0.05, 0.06, 0.08, 0.9), Color(0, 0, 0, 0), 0, 3, 0))
	_reload_bar.add_theme_stylebox_override("fill", AcUi.stylebox(AcUi.COL_ACCENT, Color(0, 0, 0, 0), 0, 3, 0))
	brv.add_child(_reload_bar)
	_nade_label = AcUi.make_label("GRENADES 0", 14, AcUi.COL_DIM)
	_nade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	brv.add_child(_nade_label)
	_akimbo_label = AcUi.make_label("", 14, Color(0.8, 0.55, 1.0))
	_akimbo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_akimbo_label.visible = false
	brv.add_child(_akimbo_label)

	# ---------------- scoreboard
	_sb_panel = AcUi.make_panel(Color(0.04, 0.055, 0.085, 0.95), 18)
	_sb_panel.anchor_left = 0.5
	_sb_panel.anchor_right = 0.5
	_sb_panel.anchor_top = 0.5
	_sb_panel.anchor_bottom = 0.5
	_sb_panel.offset_left = -400
	_sb_panel.offset_right = 400
	_sb_panel.offset_top = -270
	_sb_panel.offset_bottom = 270
	_sb_panel.visible = false
	_sb_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sb_panel)
	var sbv := VBoxContainer.new()
	sbv.add_theme_constant_override("separation", 8)
	_sb_panel.add_child(sbv)
	_sb_title = AcUi.make_label("SCOREBOARD", 22, AcUi.COL_ACCENT)
	_sb_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sbv.add_child(_sb_title)
	_sb_grid = GridContainer.new()
	_sb_grid.columns = 5
	_sb_grid.add_theme_constant_override("h_separation", 26)
	_sb_grid.add_theme_constant_override("v_separation", 3)
	sbv.add_child(_sb_grid)


# ------------------------------------------------------------------ public API

func announce(text: String, color: Color = Color(1, 1, 1)) -> void:
	_ann_label.text = text
	_ann_label.add_theme_color_override("font_color", color)
	_ann_label.modulate.a = 1.0
	_ann_timer = 2.8


func add_kill_feed(text: String, color: Color = Color(1, 1, 1)) -> void:
	var l := AcUi.make_label(text, 15, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_constant_override("outline_size", 4)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_killfeed.add_child(l)
	_killfeed.move_child(l, 0)
	_feed.append({"label": l, "t": 5.0})
	while _feed.size() > 6:
		var old: Dictionary = _feed.pop_front()
		if is_instance_valid(old.label):
			old.label.queue_free()


func on_hit_confirm(headshot: bool, killed: bool) -> void:
	var col := Color(1, 1, 1, 0.95)
	if killed:
		col = Color(1.0, 0.25, 0.2, 1.0)
	elif headshot:
		col = Color(1.0, 0.85, 0.2, 1.0)
	for r in _hit_rects:
		r.color = col
	_hit_marker.visible = true
	_hit_timer = 0.16
	if headshot:
		Sfx.play("misc/headshot", -5.0)


func on_player_damaged(amount: int) -> void:
	_vignette_a = clampf(maxf(_vignette_a, 0.2) + float(amount) * 0.011, 0.15, 0.6)


func clear_feed() -> void:
	for entry in _feed:
		if is_instance_valid(entry.label):
			entry.label.queue_free()
	_feed.clear()


# ------------------------------------------------------------------ per-frame

func _process(delta: float) -> void:
	# hit marker / announcement / feed run even when not playing
	if _hit_timer > 0.0:
		_hit_timer -= delta
		if _hit_timer <= 0.0:
			_hit_marker.visible = false
	if _ann_timer > 0.0:
		_ann_timer -= delta
		_ann_label.modulate.a = clampf(_ann_timer / 0.4, 0.0, 1.0)
	if _vignette_a > 0.0:
		_vignette_a = maxf(0.0, _vignette_a - delta * 0.9)
	_vignette.color.a = _vignette_a
	var i := 0
	while i < _feed.size():
		var e: Dictionary = _feed[i]
		e.t -= delta
		if e.t <= 0.0:
			if is_instance_valid(e.label):
				e.label.queue_free()
			_feed.remove_at(i)
		else:
			if is_instance_valid(e.label):
				e.label.modulate.a = clampf(e.t / 0.8, 0.0, 1.0)
			i += 1
	if Game.state != Game.State.PLAYING and Game.state != Game.State.PAUSED:
		return
	var p = Game.player
	if p == null or not is_instance_valid(p):
		return
	var main = Game.main
	var m: Dictionary = Game.mode
	var w: int = p.current_weapon
	var def: Dictionary = Weapons.get_def(w)

	# crosshair + scope
	_update_crosshair(str(Game.settings.get("crosshair", "default")))
	var scoped: bool = p.alive and p.scoped
	_scope.visible = scoped
	_crosshair.visible = p.alive and not scoped
	_crosshair_bg.visible = _crosshair.visible
	_hit_marker.visible = _hit_marker.visible and p.alive

	# mode / time / score
	var map_name := str(Game.map_def.get("name", ""))
	_mode_label.text = "%s  ·  %s" % [str(m.get("name", "")).to_upper(), map_name.to_upper()]
	var tl := maxf(main.time_left if main != null else 0.0, 0.0)
	_time_label.text = "%d:%02d" % [int(tl) / 60, int(tl) % 60]
	_fps_label.text = ("FPS %d" % Engine.get_frames_per_second()) if bool(Game.settings.get("show_fps", false)) else ""
	var limit := int(m.get("score_limit", 20))
	if bool(m.get("team", false)):
		var ts: Array = Game.team_scores
		_score_label.text = "%s %d  :  %d %s" % [Modes.TEAM_NAMES[0], int(ts[0]), int(ts[1]), Modes.TEAM_NAMES[1]]
		_score_label.add_theme_color_override("font_color", AcUi.COL_TEXT)
	elif bool(m.get("rounds", false)):
		_score_label.text = "ROUND WINS  %d / %d" % [p.score, limit]
	elif str(m.get("flags", "")) != "":
		_score_label.text = "SCORE  %d / %d" % [p.score, limit]
	else:
		_score_label.text = "SCORE  %d / %d" % [p.score, limit]
	if bool(m.get("rounds", false)) and main != null:
		var alive_n := 0
		for c in Game.combatants:
			if is_instance_valid(c) and c.alive:
				alive_n += 1
		if main.round_active:
			_round_label.text = "ROUND %d  ·  %d:%02d  ·  ALIVE %d/%d" % [main.round_num, int(maxf(main.round_time, 0.0)) / 60, int(maxf(main.round_time, 0.0)) % 60, alive_n, Game.combatants.size()]
		else:
			_round_label.text = "ROUND %d OVER  ·  NEXT IN %.1fs" % [main.round_num, maxf(main.intermission, 0.0)]
	else:
		_round_label.text = ""

	# flags
	var flines: Array = []
	if str(m.get("flags", "")) != "" and Game.flags != null:
		flines = Game.flags.status_lines()
	for fi in _flag_labels.size():
		var lbl := _flag_labels[fi]
		if fi < flines.size():
			lbl.visible = true
			lbl.text = str(flines[fi][0])
			lbl.add_theme_color_override("font_color", flines[fi][1])
		else:
			lbl.visible = false

	# health / armour
	_hp_num.text = str(p.health)
	_ar_num.text = str(p.armour)
	_hp_bar.value = float(p.health)
	_ar_bar.value = float(p.armour)
	var hfrac := clampf(float(p.health) / 100.0, 0.0, 1.0)
	_hp_fill.bg_color = Color(0.3 + (1.0 - hfrac) * 0.65, 0.3 + hfrac * 0.55, 0.3)
	_hp_num.add_theme_color_override("font_color", AcUi.COL_GOOD if hfrac > 0.5 else (Color(1.0, 0.75, 0.25) if hfrac > 0.25 else AcUi.COL_BAD))

	# weapon / ammo
	_weapon_label.text = str(def.name).to_upper()
	if w == Weapons.KNIFE:
		_ammo_label.text = "—"
	elif w == Weapons.GRENADE:
		_ammo_label.text = "x%d" % p.ammo[Weapons.GRENADE]
	else:
		_ammo_label.text = "%d / %d" % [p.mag[w], p.ammo[w]]
	if p.reload_time_left > 0.0 and p.reload_total > 0.0:
		_reload_bar.visible = true
		_reload_bar.value = (1.0 - p.reload_time_left / p.reload_total) * 100.0
	else:
		_reload_bar.visible = false
	_nade_label.text = "GRENADES %d" % p.ammo[Weapons.GRENADE]
	_akimbo_label.visible = p.akimbo
	if p.akimbo:
		_akimbo_label.text = "AKIMBO %ds" % int(ceil(p.akimbo_time))

	# respawn / dead message
	if not p.alive and main != null:
		if bool(m.get("rounds", false)):
			if main.round_active:
				_respawn_label.visible = true
				_respawn_label.text = "You are down — waiting for the round to end"
			else:
				_respawn_label.visible = true
				_respawn_label.text = "Next round in %.1f s" % maxf(main.intermission, 0.0)
		else:
			_respawn_label.visible = true
			_respawn_label.text = "Respawning in %.1f s" % main.get_respawn_time(p)
	else:
		_respawn_label.visible = false

	# scoreboard
	var show_sb := Input.is_action_pressed("scoreboard") and Game.state == Game.State.PLAYING
	_sb_panel.visible = show_sb
	if show_sb:
		_sb_timer -= delta
		if _sb_timer <= 0.0:
			_sb_timer = 0.25
			_refresh_scoreboard()


func _update_crosshair(name: String) -> void:
	if name == _crosshair_name and _crosshair_tex != null:
		return
	_crosshair_name = name
	var tex := MainMenu.get_crosshair_texture(name)
	if tex == null:
		tex = MainMenu.get_crosshair_texture("default")
	_crosshair_tex = tex
	_crosshair.texture = tex
	_crosshair_bg.texture = tex


func _refresh_scoreboard() -> void:
	for ch in _sb_grid.get_children():
		_sb_grid.remove_child(ch)
		ch.queue_free()
	var m: Dictionary = Game.mode
	_sb_title.text = "%s  —  %s" % [str(m.get("name", "")).to_upper(), str(Game.map_def.get("name", "")).to_upper()]
	var headers := ["PLAYER", "SCORE", "K", "D", "ACC"]
	for h in headers:
		_sb_grid.add_child(AcUi.make_label(h, 14, AcUi.COL_DIM))
	var arr: Array = []
	for c in Game.combatants:
		if is_instance_valid(c):
			arr.append(c)
	var team_mode := bool(m.get("team", false))
	arr.sort_custom(func(a, b):
		if team_mode and int(a.team) != int(b.team):
			return int(a.team) < int(b.team)
		if int(a.score) != int(b.score):
			return int(a.score) > int(b.score)
		if int(a.frags) != int(b.frags):
			return int(a.frags) > int(b.frags)
		return int(a.deaths) < int(b.deaths)
	)
	for c in arr:
		var col := AcUi.COL_TEXT
		var nm: String = c.display_name
		if c.is_player:
			col = AcUi.COL_ACCENT
		elif team_mode:
			col = Modes.TEAM_COLORS[int(c.team) % 2].lightened(0.2)
		if team_mode:
			nm = "[%s] %s" % [Modes.TEAM_NAMES[int(c.team) % 2], nm]
		var lname := AcUi.make_label(nm, 15, col)
		lname.custom_minimum_size = Vector2(230, 0)
		_sb_grid.add_child(lname)
		_sb_grid.add_child(AcUi.make_label(str(c.score), 15, col))
		_sb_grid.add_child(AcUi.make_label(str(c.frags), 15, col))
		_sb_grid.add_child(AcUi.make_label(str(c.deaths), 15, col))
		_sb_grid.add_child(AcUi.make_label("%d%%" % int(round(c.get_accuracy())), 15, col))
