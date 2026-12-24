class_name Hud
extends CanvasLayer
## AssaultCube HUD (renderhud.cpp):
##   virtual screen 1800 high (VIRTH = 1800), VIRTW = 1800 * aspect; HUD scaled by screen height.
##   bottom-left: health icon + digits, armour icon + digits (alive only)
##   bottom-centre: weapon icon + magazine digits + half-size reserve digits, grenade icon + count
##   white crosshair (red <= 25 health, orange <= 50), hidden while reloading or scoped
##   top-right: radar (map texture in circle + compass border/rose + player/teammate arrows)
##   team badge clipped by the top/right edge (video measurement), FPS counter bottom-right
##   team score icons bottom-right (ctficons.png), visible after the first team frag
##   top-left: AC console kill log (5 lines, 20 s fade), big centre AC hudmsgs (3 lines, 3 s)
##   TAB / automatic while dead: AC scoreboard
##   damage: AC damageblend() with packages/misc/damage.png, premultiplied blend, fade 0.45
## Pause menu and round-over panel are kept from the project.

signal pause_requested
signal resume_requested

const VIRT_H := 1800.0
const ITEMS_TEX := "res://assets/misc/items.png"
const DIGITS_TEX := "res://assets/misc/huddigits.png"
const CROSS_TEX := "res://assets/crosshairs/default.png"
const SCOPE_TEX := "res://assets/misc/scope.png"
const COMPASS_BASE := "res://assets/misc/compass-base.png"
const COMPASS_ROSE := "res://assets/misc/compass-rose.png"
const RADAR_ICONS := "res://assets/misc/radaricons.png"
const TEAM_ICONS := "res://assets/misc/teamicons.png"
const CTF_ICONS := "res://assets/misc/ctficons.png"
const DAMAGE_TEX := "res://assets/misc/damage.png"
const RADAR_TEX_SCALE := 2
const HUD_BG := 20.0
const HUD_HEALTH := 10.0
const HUD_ARMOUR := 245.0
const HUD_WEAPON := 480.0
const HUD_GRENADE := 715.0
const HUD_NUMSPACE := 70.0
const HUD_ICON_Y := 1650.0
const HUD_NUM_Y := 1646.0
const RADAR_SIZE := 360.0
const RADAR_HEIGHT := 150.0
## Radar centre measured in the 1.3.0.2 recording: (VIRTW - 241, 196).
## AC source: (VIRTW - half(180) - 72, half(180) + 64) = (VIRTW - 252, 244).
const RADAR_RIGHT_OFFSET := 61.0
const RADAR_TOP_OFFSET := 16.0
const RADAR_RANGE := 75.0
## Team badge: recording shows it clipped by the top/right screen edges (y = -38 virtual).
const TEAM_BADGE_Y := -38.0
const TEAM_BADGE_SIZE := 150.0
const TEAM_BADGE_MARGIN := 10.0
## Team score icons (ctficons.png row 1 col 0 red fist, col 1 blue fist).
const TEAM_SCORE_ICON := 120.0
const TEAM_SCORE_Y := 1650.0
const TEAM_SCORE_FONT := 62
## FPS counter (renderhud.cpp: "fps %d", bottom-right, white with outline).
const FPS_FONT := 32
const FPS_RIGHT_MARGIN := 18.0
const FPS_BASELINE := 1792.0
## Console kill log (console.cpp): consize 6 lines, confade 20 s, newest at the bottom.
const CONSOLE_MAX_DRAW := 5
const CONSOLE_TTL_MS := 20000.0
const CONSOLE_FONT := 42
const CONSOLE_LINE_H := 34.0
const CONSOLE_X := 5.0
const CONSOLE_BASELINE0 := 20.0
## Big centre hudmsgs (renderhud.cpp hudmessages::render with full VIRTH):
##   y = VIRTH*3/4 + FONTH*i + pow(age/3000, 4) * VIRTH/4, newest on top.
const HUDMSG_LINES := 3
const HUDMSG_TTL_MS := 3000.0
const HUDMSG_FONT := 90
const HUDMSG_BASE_Y := 1350.0
const HUDMSG_LINE_H := 80.0
const HUDMSG_SLIDE := 450.0
const HUDMSG_BASELINE_OFFSET := 68.0
## AC damageblend() (renderhud.cpp 708-796).
const DAMAGE_FACTOR := 7.0
const DAMAGE_MAX_MS := 3999.0
const DAMAGE_ALPHA := 0.45
const DAMAGE_FADE_MS := 125.0
## Aim feedback (not AC): a short crosshair pulse on each shot, and a hit marker (four
## diagonal ticks) that fades out quickly after an enemy hit. All sizes are virtual pixels.
const CROSS_KICK_TIME := 0.085
const CROSS_KICK_SCALE := 0.22
const HITMARK_TIME := 0.16
const HITMARK_R0 := 26.0
const HITMARK_LEN := 13.0
## Scoreboard (scoreboard.cpp, measured from the recording).
const SB_FONT := 34
const SB_TITLE_FONT := 42
const SB_WIDTH := 828.0
const SB_TOP := 540.0
## Phase 12 (not AC): the scoreboard slides up and fades in when it opens.
const SB_ANIM_TIME := 0.14
const SB_SLIDE := 26.0
## End-of-round leaderboard table (built from scoreboard_rows()).
const END_COL_NAME := 300.0
const END_COL_FRAGS := 90.0
const END_COL_DEATHS := 90.0
const DAMAGE_SHADER := """
shader_type canvas_item;
uniform float fade = 0.0;
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float a = max(t.a, 0.001);
	// AC: glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA); glColor4f(fade, fade, fade, fade)
	// -> out = t.rgb * fade + dst * (1 - t.a * fade). Blended as rgb_s * a_s with a_s = t.a * fade.
	COLOR = vec4(t.rgb * fade / a, t.a * fade);
}
"""
const COL_CODE := {
	"0": Color(2.0 / 255.0, 1.0, 128.0 / 255.0),    # green: player talk
	"1": Color(96.0 / 255.0, 160.0 / 255.0, 1.0),   # blue: team chat
	"2": Color(1.0, 192.0 / 255.0, 64.0 / 255.0),   # yellow: gameplay action messages
	"3": Color(1.0, 64.0 / 255.0, 64.0 / 255.0),    # red: errors and notes
	"4": Color(128.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0),  # gray
	"5": Color(1.0, 1.0, 1.0),                      # white
	"6": Color(96.0 / 255.0, 48.0 / 255.0, 0.0),    # dark brown
	"7": Color(153.0 / 255.0, 51.0 / 255.0, 51.0 / 255.0),  # dark red
	"8": Color(192.0 / 255.0, 64.0 / 255.0, 192.0 / 255.0), # magenta
	"9": Color(1.0, 102.0 / 255.0, 0.0),            # orange
}


class HudCanvas extends Control:
	var hud
	func _draw() -> void:
		if hud != null:
			hud._paint(self)


class RadarMask extends Control:
	func _draw() -> void:
		draw_circle(size * 0.5, minf(size.x, size.y) * 0.5, Color(1, 1, 1, 1))


class RadarMap extends Control:
	var hud
	func _draw() -> void:
		if hud != null:
			hud._paint_radar_map(self)


class DamageLayer extends Control:
	func _draw() -> void:
		if texture != null:
			draw_texture_rect(texture, Rect2(Vector2.ZERO, size), false)
	var texture: Texture2D


var game
var player
var canvas: HudCanvas
var radar_mask: RadarMask
var radar_map: RadarMap
var _font: Font

var _items_tex: Texture2D
var _digits_tex: Texture2D
var _cross_tex: Texture2D
var _scope_tex: Texture2D
var _compass_base: Texture2D
var _compass_rose: Texture2D
var _radar_icons: Texture2D
var _team_icons: Texture2D
var _ctf_icons: Texture2D
var _damage_tex: Texture2D
var _damage_layer: DamageLayer
var _damage_material: ShaderMaterial
var _radar_tex: ImageTexture

var _damage_until_ms := 0.0
var _damage_owner := 0
## AC console kill log: entries {runs, plain, ms} in arrival order (newest last).
var _console_lines: Array[Dictionary] = []
## AC hudmsgs: entries {text, color, runs, time, ttl}. Newest is last. `time` counts down.
var _messages: Array[Dictionary] = []
## Aim feedback timers in seconds: `_cross_kick` after a shot, `_hitmark_left` after a hit
## (`_hitmark_kill` picks the kill colour). They count down in `_process`.
var _cross_kick := 0.0
var _hitmark_left := 0.0
var _hitmark_kill := false

var _pause_panel: Control
var _pause_visible := false
var _end_panel: Control
var _end_title: Label
var _end_sub: Label
var _end_visible := false
## Phase 12: panel tween state, the end-screen leaderboard rows and the scoreboard slide-in.
var _pause_box: Control
var _end_box: Control
var _end_you: Label
var _end_board: VBoxContainer
var _pause_tween: Tween
var _end_tween: Tween
var _pause_anim_id := 0
var _end_anim_id := 0
var _end_rows: Array = []
var _end_team_scores: Array = [0, 0]
var _sb_anim := 0.0


func setup(p_game, p_player) -> void:
	game = p_game
	player = p_player
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = ThemeDB.fallback_font
	_items_tex = _load_tex(ITEMS_TEX)
	_digits_tex = _load_tex(DIGITS_TEX)
	_cross_tex = _prepare_crosshair(_load_tex(CROSS_TEX))
	_scope_tex = _load_tex(SCOPE_TEX)
	_compass_base = _load_tex(COMPASS_BASE)
	_compass_rose = _load_tex(COMPASS_ROSE)
	_radar_icons = _load_tex(RADAR_ICONS)
	_team_icons = _load_tex(TEAM_ICONS)
	_ctf_icons = _load_tex(CTF_ICONS)
	_damage_tex = _load_tex(DAMAGE_TEX)
	_radar_tex = _build_radar_texture()

	# AC gl_drawhud draws the damage blend before the radar and HUD elements.
	_damage_layer = DamageLayer.new()
	_damage_layer.texture = _damage_tex
	_damage_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_layer.visible = false
	_damage_material = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = DAMAGE_SHADER
	_damage_material.shader = sh
	_damage_layer.material = _damage_material
	add_child(_damage_layer)
	_damage_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	radar_mask = RadarMask.new()
	radar_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radar_mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	add_child(radar_mask)
	radar_map = RadarMap.new()
	radar_map.hud = self
	radar_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radar_mask.add_child(radar_map)

	canvas = HudCanvas.new()
	canvas.hud = self
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_pause_menu()
	_build_end_menu()


func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _prepare_crosshair(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	# AC renderhud.cpp drawcrosshair(): bpp 24 crosshairs use additive blend (GL_ONE, GL_ONE),
	# so the black background of default.png is invisible and white arms add light.
	# Godot draws the RGB PNG as an opaque black square; convert luminance to alpha.
	var im: Image = tex.get_image()
	if im == null:
		return tex
	if im.is_compressed():
		im.decompress()
	im = im.duplicate()
	im.convert(Image.FORMAT_RGBA8)
	for y in im.get_height():
		for x in im.get_width():
			var c: Color = im.get_pixel(x, y)
			var a: float = maxf(c.r, maxf(c.g, c.b))
			im.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(im)


func _tex_avg(tex: Texture2D) -> Color:
	var fallback := Color(0.62, 0.5, 0.38)
	if tex == null:
		return fallback
	var im: Image = tex.get_image()
	if im == null:
		return fallback
	if im.is_compressed():
		im.decompress()
	var w: int = im.get_width()
	var h: int = im.get_height()
	if w <= 0 or h <= 0:
		return fallback
	var r := 0.0
	var g := 0.0
	var b := 0.0
	var cnt := 0
	var step: int = maxi(1, w / 16)
	var y := 0
	while y < h:
		var x := 0
		while x < w:
			var c: Color = im.get_pixel(x, y)
			r += c.r
			g += c.g
			b += c.b
			cnt += 1
			x += step
		y += step
	if cnt == 0:
		return fallback
	return Color(r / float(cnt), g / float(cnt), b / float(cnt))


## AC builds its minimap by rendering the world top-down with the real textures and cube
## light (rendergl.cpp drawminimap, render_flat: min(1, 2 * texture * light)). Build the same
## image here: open cells use the floor texture, solid cells use the ceiling/wall texture.
func _build_radar_texture() -> ImageTexture:
	if game == null or game.map == null:
		return null
	var m: ACMap = game.map
	var n: int = m.ssize
	if n <= 0:
		return null
	var sc: int = RADAR_TEX_SCALE
	var img := Image.create(n * sc, n * sc, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 1.0))
	var avg := {}
	var timgs := {}
	for cy in n:
		for cx in n:
			var i: int = cy * n + cx
			var t: int = m.types[i]
			# AC drawminimap() renders the world from above: only open cells draw a floor
			# face (SPACE, FHF, CHF); solid cells draw nothing and stay black. Ceilings are
			# skipped in minimap mode (worldrender.cpp `if(!minimap) // ceils`).
			if t == ACMap.TYPE_SOLID or t == ACMap.TYPE_SEMISOLID or t == ACMap.TYPE_CORNER:
				continue
			var slot: int = int(m.ftex[i]) if i < m.ftex.size() else 0
			if slot <= 0 or m.texture_paths.size() <= slot or m.texture_paths[slot] == "":
				continue
			var lc: Color = m.cell_light(cx, cy)
			var lum := Color(minf(lc.r * 2.0, 1.0), minf(lc.g * 2.0, 1.0), minf(lc.b * 2.0, 1.0))
			if not timgs.has(slot):
				var tex: Texture2D = m.get_texture(slot)
				var fimg: Image = null
				if tex != null:
					fimg = tex.get_image()
					if fimg != null and fimg.is_compressed():
						fimg.decompress()
					if fimg != null:
						fimg.convert(Image.FORMAT_RGB8)
				timgs[slot] = fimg
				avg[slot] = _tex_avg(tex)
			var fimage: Image = timgs.get(slot)
			if fimage == null:
				var base: Color = avg[slot]
				var c2 := Color(clampf(base.r * lum.r, 0.0, 1.0), clampf(base.g * lum.g, 0.0, 1.0), clampf(base.b * lum.b, 0.0, 1.0))
				for sy in sc:
					for sx in sc:
						img.set_pixel(cx * sc + sx, cy * sc + sy, c2)
				continue
			var tw: int = fimage.get_width()
			var th: int = fimage.get_height()
			if tw <= 0 or th <= 0:
				continue
			for sy in sc:
				for sx in sc:
					var wx: float = float(cx) + (float(sx) + 0.5) / float(sc)
					var wy: float = float(cy) + (float(sy) + 0.5) / float(sc)
					var tx: int = posmod(int(wx * 32.0), tw)
					var ty: int = posmod(int(wy * 32.0), th)
					var tc: Color = fimage.get_pixel(tx, ty)
					var cc := Color(minf(1.0, tc.r * lum.r), minf(1.0, tc.g * lum.g), minf(1.0, tc.b * lum.b))
					img.set_pixel(cx * sc + sx, cy * sc + sy, cc)
	return ImageTexture.create_from_image(img)


func _short_title() -> String:
	var t: String = str(game.map.title)
	var cut := t.find(" by ")
	if cut > 0:
		t = t.substr(0, cut)
	t = t.strip_edges()
	if t.length() > 38:
		t = t.substr(0, 37) + "…"
	return t


func _build_pause_menu() -> void:
	_pause_panel = Control.new()
	_pause_panel.visible = false
	_pause_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_pause_panel)
	_pause_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.04, 0.72)
	_pause_panel.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_pause_panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.flat_box(UIStyle.BG_PANEL, Color(0.3, 0.34, 0.4), 2, 10, 26))
	center.add_child(panel)
	_pause_box = panel
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)
	var title := UIStyle.make_label("PAUSED", 42, UIStyle.ORANGE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var sub := UIStyle.make_label(_short_title(), 17, UIStyle.TEXT_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.custom_minimum_size = Vector2(360, 0)
	vb.add_child(sub)
	vb.add_child(_spacer(8))
	var resume_btn := Button.new()
	resume_btn.text = "Resume"
	UIStyle.style_button(resume_btn, true)
	resume_btn.pressed.connect(func(): resume_requested.emit())
	vb.add_child(resume_btn)
	var restart_btn := Button.new()
	restart_btn.text = "Restart Match"
	UIStyle.style_button(restart_btn)
	restart_btn.pressed.connect(_on_restart_pressed)
	vb.add_child(restart_btn)
	var menu_btn := Button.new()
	menu_btn.text = "Main Menu"
	UIStyle.style_button(menu_btn)
	menu_btn.pressed.connect(_on_menu_pressed)
	vb.add_child(menu_btn)
	var quit_btn := Button.new()
	quit_btn.text = "Quit to Desktop"
	UIStyle.style_button(quit_btn)
	quit_btn.pressed.connect(_on_quit_pressed)
	vb.add_child(quit_btn)
	var hint := UIStyle.make_label("Esc: resume", 15, UIStyle.TEXT_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hint)


func _build_end_menu() -> void:
	_end_panel = Control.new()
	_end_panel.visible = false
	_end_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_end_panel)
	_end_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.04, 0.78)
	_end_panel.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_end_panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.flat_box(UIStyle.BG_PANEL, Color(0.3, 0.34, 0.4), 2, 10, 30))
	center.add_child(panel)
	_end_box = panel
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)
	_end_title = UIStyle.make_label("VICTORY", 56, UIStyle.ORANGE)
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_end_title)
	_end_sub = UIStyle.make_label("", 24, UIStyle.TEXT)
	_end_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_end_sub)
	_end_you = UIStyle.make_label("", 18, UIStyle.TEXT_DIM)
	_end_you.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_end_you)
	_end_board = VBoxContainer.new()
	_end_board.add_theme_constant_override("separation", 3)
	vb.add_child(_end_board)
	var map_lbl := UIStyle.make_label(_short_title(), 17, UIStyle.TEXT_DIM)
	map_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(map_lbl)
	vb.add_child(_spacer(8))
	var again_btn := Button.new()
	again_btn.text = "Play Again"
	UIStyle.style_button(again_btn, true, Vector2(360, 50))
	again_btn.pressed.connect(_on_restart_pressed)
	vb.add_child(again_btn)
	var menu_btn := Button.new()
	menu_btn.text = "Main Menu"
	UIStyle.style_button(menu_btn, false, Vector2(360, 50))
	menu_btn.pressed.connect(_on_menu_pressed)
	vb.add_child(menu_btn)


func _spacer(h: int) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(1, h)
	return s


func _on_restart_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_menu_pressed() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if game == null or game.round_over:
			return
		if _pause_visible:
			resume_requested.emit()
		else:
			pause_requested.emit()
		get_viewport().set_input_as_handled()


func show_pause(p: bool) -> void:
	_pause_visible = p
	_pause_anim_id += 1
	if _pause_tween != null and _pause_tween.is_valid():
		_pause_tween.kill()
	if _pause_panel == null:
		return
	if not p:
		_pause_panel.visible = false
		_pause_panel.modulate.a = 1.0
		if _pause_box != null:
			_pause_box.scale = Vector2.ONE
		return
	_pause_panel.visible = true
	_pause_panel.modulate.a = 0.0
	_animate_in(_pause_panel, _pause_box, _pause_anim_id, true)


## Round-over screen with the final leaderboard: team scores, then every player sorted by
## frags, the local player highlighted. The winner is the team with more team frags.
func show_end(victory: bool) -> void:
	_end_visible = true
	_end_title.text = "VICTORY" if victory else "DEFEAT"
	_end_title.add_theme_color_override("font_color", UIStyle.ORANGE if victory else Color(0.9, 0.28, 0.24))
	var tf: Array = [0, 0]
	if game != null:
		tf = game.team_frags()
	_end_team_scores = [int(tf[0]), int(tf[1])]
	var pt: int = (int(player.team) & 1) if player != null else 0
	_end_sub.text = "CLA  %d   —   %d  RVSF" % [int(tf[0]), int(tf[1])]
	var ps: int = int(game.player_score) if game != null else 0
	var pd: int = int(game.player_deaths) if game != null else 0
	_end_you.text = "Your team: %s   •   You: %d frags, %d deaths" % [("CLA" if pt == 0 else "RVSF"), ps, pd]
	_build_end_leaderboard()
	if _end_panel != null:
		_end_panel.visible = true
	if _messages.size() > 0:
		_messages.clear()
	_end_anim_id += 1
	if _end_tween != null and _end_tween.is_valid():
		_end_tween.kill()
	_animate_in(_end_panel, _end_box, _end_anim_id, false)


## Fill the end-screen table from scoreboard_rows(): header, one coloured band per team
## (winner first) and one row per player.
func _build_end_leaderboard() -> void:
	_end_rows.clear()
	if _end_board == null:
		return
	for c in _end_board.get_children():
		_end_board.remove_child(c)
		c.queue_free()
	if game == null:
		return
	var data: Dictionary = scoreboard_rows()
	_end_board.add_child(_board_row("NAME", "FRAGS", "DEATHS", Color(0.72, 0.74, 0.78), 17))
	for t in data["teams"]:
		var team: Dictionary = t
		var tcol: Color = Color(1.0, 0.55, 0.5) if int(team["team"]) == 0 else Color(0.55, 0.72, 1.0)
		var band_text: String = "%s   —   %d frags, %d deaths" % [str(team["name"]), int(team["frags"]), int(team["deaths"])]
		_end_board.add_child(_board_row(band_text, "", "", tcol, 21))
		for pl in team["players"]:
			var row: Dictionary = pl
			var is_local: bool = bool(row["local"])
			var rcol: Color = UIStyle.ORANGE if is_local else UIStyle.TEXT
			var rname: String = str(row["name"]) + ("  (you)" if is_local else "")
			_end_board.add_child(_board_row(rname, str(int(row["frags"])), str(int(row["deaths"])), rcol, 19))
			_end_rows.append({"name": str(row["name"]), "frags": int(row["frags"]), "deaths": int(row["deaths"]), "team": int(row["team"]), "local": is_local, "team_name": str(team["name"])})
	for c in _end_board.get_children():
		var rowc: Control = c as Control
		if rowc != null:
			rowc.modulate.a = 0.0


func _board_row(a: String, b: String, c: String, col: Color, fsize: int) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var l1 := UIStyle.make_label(a, fsize, col)
	l1.custom_minimum_size = Vector2(END_COL_NAME, 0)
	h.add_child(l1)
	var l2 := UIStyle.make_label(b, fsize, col)
	l2.custom_minimum_size = Vector2(END_COL_FRAGS, 0)
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(l2)
	var l3 := UIStyle.make_label(c, fsize, col)
	l3.custom_minimum_size = Vector2(END_COL_DEATHS, 0)
	l3.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(l3)
	return h


## Leaderboard rows of the current end screen: {name, frags, deaths, team, local, team_name}.
func end_board_rows() -> Array:
	return _end_rows.duplicate(true)


## Final team frags shown on the end screen: [CLA, RVSF].
func end_team_scores() -> Array:
	return _end_team_scores.duplicate()


## Fade the panel in and scale it up from 94 % to 100 %, one frame after it is shown so the
## container has laid it out (pivot at the centre). End-screen rows fade in one by one.
func _animate_in(panel: Control, box: Control, token: int, is_pause: bool) -> void:
	if panel == null:
		return
	await get_tree().process_frame
	if is_pause:
		if token != _pause_anim_id or not _pause_visible:
			return
	else:
		if token != _end_anim_id or not _end_visible:
			return
	panel.modulate.a = 0.0
	if box != null:
		box.pivot_offset = box.size * 0.5
		box.scale = Vector2(0.94, 0.94)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(panel, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if box != null:
		tw.tween_property(box, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if not is_pause and _end_board != null:
		var idx := 0
		for c in _end_board.get_children():
			var row: Control = c as Control
			if row == null:
				continue
			row.modulate.a = 0.0
			tw.tween_property(row, "modulate:a", 1.0, 0.16).set_delay(0.08 + 0.035 * float(idx))
			idx += 1
	if is_pause:
		_pause_tween = tw
	else:
		_end_tween = tw


func _process(delta: float) -> void:
	_layout_radar()
	# Scoreboard slides in while it is open and closes at once.
	if is_scoreboard_open():
		_sb_anim = minf(1.0, _sb_anim + delta / SB_ANIM_TIME)
	else:
		_sb_anim = 0.0
	if get_tree().paused:
		return
	if _cross_kick > 0.0:
		_cross_kick = maxf(0.0, _cross_kick - delta)
	if _hitmark_left > 0.0:
		_hitmark_left = maxf(0.0, _hitmark_left - delta)
	for m in _messages:
		m["time"] = float(m["time"]) - delta
	_messages = _messages.filter(func(m): return float(m["time"]) > 0.0)
	# Prune console lines that are long expired (AC keeps 200 lines in its buffer).
	if game != null and game.sim_ms > 0.0 and (_console_lines.size() > 0 or _messages.size() > 0):
		var now: float = float(game.sim_ms)
		if _console_lines.size() > 60:
			_console_lines = _console_lines.filter(func(l): return now - float(l["ms"]) < 60000.0)
	_update_damage_layer()
	if radar_map != null:
		radar_map.queue_redraw()
	if canvas != null:
		canvas.queue_redraw()


func _update_damage_layer() -> void:
	var fade: float = damage_fade()
	if _damage_layer != null:
		_damage_layer.visible = fade > 0.0
		if _damage_layer.visible:
			_damage_layer.modulate = Color(1, 1, 1, 1)
			_damage_material.set_shader_parameter("fade", fade)
			_damage_layer.queue_redraw()


func _layout_radar() -> void:
	if canvas == null or radar_mask == null:
		return
	var w: float = canvas.size.x
	var h: float = canvas.size.y
	if w < 10.0 or h < 10.0:
		return
	var s: float = h / VIRT_H
	var vw: float = w / s
	var half: float = RADAR_SIZE * 0.5
	var rc := Vector2(vw - half - RADAR_RIGHT_OFFSET, half + RADAR_TOP_OFFSET)
	radar_mask.position = Vector2((rc.x - half) * s, (rc.y - half) * s)
	radar_mask.size = Vector2(RADAR_SIZE, RADAR_SIZE) * s
	if radar_map != null:
		radar_map.position = Vector2.ZERO
		radar_map.size = radar_mask.size
	var show_radar: bool = game != null and not game.round_over and not _end_visible and not _pause_visible
	radar_mask.visible = show_radar


# ---- Events --------------------------------------------------------------

func on_player_shot(hit: bool, killed: bool, gib: bool) -> void:
	# Aim feedback (not AC): every shot pulses the crosshair; an enemy hit shows the hit
	# marker and plays AC's own short "hit sound" (impact_t, AC hitsound cvar), a kill
	# switches the marker to red-orange.
	_cross_kick = CROSS_KICK_TIME
	if hit:
		_hitmark_left = HITMARK_TIME
		_hitmark_kill = killed
		Sfx.play(self, "res://assets/audio/misc/impact_t.ogg", -11.0, randf_range(0.97, 1.05))
	# AC plays headshot sound only for a sniper gib kill (dokill).
	if killed and gib and player != null and player.current_gun == WeaponDB.SNIPER:
		Sfx.play(self, "res://assets/audio/misc/headshot.ogg", -6.0)


## AC damageblend(n, player1): damageblendmillis = min(damageblendmillis + n * 7, now + 3999),
## reset to now when expired or when the damaged player changes. Local player only.
func on_player_damaged(amount: int, _attacker: String) -> void:
	if game == null or amount <= 0:
		return
	var now: float = float(game.sim_ms)
	if now > _damage_until_ms or _damage_owner != 1:
		_damage_until_ms = now
	_damage_until_ms = minf(_damage_until_ms + float(amount) * DAMAGE_FACTOR, now + DAMAGE_MAX_MS)
	_damage_owner = 1
	_update_damage_layer()


## AC renderhud.cpp: fade = damagescreenalpha/100 = 0.45, fading to 0 over the last 125 ms.
func damage_fade() -> float:
	if game == null:
		return 0.0
	var now: float = float(game.sim_ms)
	if now >= _damage_until_ms:
		return 0.0
	var fade: float = DAMAGE_ALPHA
	var rem: float = _damage_until_ms - now
	if rem < DAMAGE_FADE_MS:
		fade *= rem / DAMAGE_FADE_MS
	return fade


func show_message(text: String, color := Color(1.0, 1.0, 1.0), time := 3.5) -> void:
	var parsed: Dictionary = _parse_ac_text(text)
	if not text.contains("\f"):
		parsed["runs"] = [{"text": text, "color": color}]
		parsed["plain"] = text
	_add_hudmsg(parsed, time)


## AC dokill(): player-involved kills go to the console AND the big centre messages
## (hudoutf); other kills go to the console only (conoutf).
func on_kill_event(ac_text: String, player_involved: bool) -> void:
	var parsed: Dictionary = _parse_ac_text(ac_text)
	_console_lines.append({"runs": parsed["runs"], "plain": parsed["plain"], "ms": float(game.sim_ms) if game != null else 0.0})
	if _console_lines.size() > 200:
		_console_lines.pop_front()
	if player_involved:
		_add_hudmsg(parsed, 3.0)


func _add_hudmsg(parsed: Dictionary, ttl: float) -> void:
	var runs: Array = parsed["runs"]
	var first := Color(1.0, 1.0, 1.0)
	if runs.size() > 0:
		first = runs[0]["color"]
	_messages.append({"text": str(parsed["plain"]), "color": first, "runs": runs, "time": ttl, "ttl": ttl})
	if _messages.size() > 20:
		_messages.remove_at(0)


## Parse AC colour codes: \f0..\f9, \fr resets to white. Returns {runs:[{text,color}], plain}.
func _parse_ac_text(text: String) -> Dictionary:
	var runs: Array = []
	var plain := ""
	var col := Color(1.0, 1.0, 1.0)
	var buf := ""
	var i := 0
	var n := text.length()
	while i < n:
		var ch: String = text[i]
		if ch == "\\" and i + 1 < n and text[i + 1] == "f" and i + 2 < n:
			var code: String = text[i + 2]
			if buf != "":
				runs.append({"text": buf, "color": col})
				buf = ""
			if COL_CODE.has(code):
				col = COL_CODE[code]
			else:
				col = Color(1.0, 1.0, 1.0)
			i += 3
			continue
		buf += ch
		plain += ch
		i += 1
	if buf != "" or runs.is_empty():
		runs.append({"text": buf, "color": col})
	return {"runs": runs, "plain": plain}


## Console lines still visible (newest last).
func visible_console_lines() -> Array:
	var out: Array = []
	if game == null:
		return out
	var now: float = float(game.sim_ms)
	for l in _console_lines:
		if now - float(l["ms"]) < CONSOLE_TTL_MS:
			out.append(l)
	if out.size() > CONSOLE_MAX_DRAW:
		out = out.slice(out.size() - CONSOLE_MAX_DRAW)
	return out


# ---- Radar drawing -------------------------------------------------------

func _paint_radar_map(ci: Control) -> void:
	if _radar_tex == null or player == null:
		return
	var yaw_rad: float = deg_to_rad(player.get_yaw())
	var scale_px: float = ci.size.y / RADAR_HEIGHT
	var center: Vector2 = ci.size * 0.5
	var pos: Vector3 = player.global_position
	# renderhud.cpp drawradar_vicinity(): glRotatef(-camera1->yaw); map pixel = AC cell.
	# Godot pos = (-AC x, z, -AC y) -> texture offset = -AC pos = (pos.x, pos.z).
	var ts: float = float(RADAR_TEX_SCALE)
	# 150 cubes across the radar diameter: RADAR_SIZE virtual = 360 = 150 * radarentsize(2.4).
	ci.draw_set_transform(center, -yaw_rad, Vector2(scale_px / ts, scale_px / ts))
	ci.draw_texture(_radar_tex, Vector2(pos.x, pos.z) * ts)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Radar overlay icons (drawradar_vicinity): local player + same-team players within
## RADAR_RANGE cubes. Enemies never appear. Dead players use the X icon (col 1).
func radar_markers() -> Array:
	var out: Array = []
	if player == null or game == null:
		return out
	var now: float = float(game.sim_ms)
	var pteam: int = int(player.team) & 1
	var p_att: bool = player.alive and (now - player._lastaction < 500.0) and player.current_gun != WeaponDB.KNIFE
	out.append({
		"kind": "self", "name": player.player_name, "team": pteam, "dead": not player.alive,
		"rel": Vector2.ZERO, "yaw": player.get_yaw(),
		"col": (2 if p_att else 0) if player.alive else 1, "row": 2,
		"alpha": _radar_pulse_alpha(p_att, now),
	})
	var px: float = player.motion.o.x
	var py: float = player.motion.o.y
	for b in game.bots:
		if not (b is Bot):
			continue
		var bt: int = int(b.team) & 1
		if bt != pteam:
			continue
		var dx: float = b.motion.o.x - px
		var dy: float = b.motion.o.y - py
		if dx * dx + dy * dy >= RADAR_RANGE * RADAR_RANGE:
			continue
		var b_att: bool = b.alive and (now - b._lastaction_ms < 500.0)
		out.append({
			"kind": "mate", "name": b.bot_name, "team": bt, "dead": not b.alive,
			"rel": Vector2(dx, dy) * 2.4, "yaw": b._yaw,
			"col": (2 if b_att else 0) if b.alive else 1, "row": bt,
			"alpha": _radar_pulse_alpha(b_att, now),
		})
	return out


func _radar_pulse_alpha(attacking: bool, now: float) -> float:
	if attacking:
		return 0.2 + (sin(now / 30.0) + 1.0) * 0.5
	return 1.0


# ---- Main HUD drawing (virtual 1800-pixel-high coordinates) --------------

func _paint(c: CanvasItem) -> void:
	if game == null or player == null:
		return
	var w: float = c.size.x
	var h: float = c.size.y
	if w < 10.0 or h < 10.0:
		return
	var s: float = h / VIRT_H
	var vw: float = w / s
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))

	var in_game: bool = not _end_visible and not _pause_visible
	if in_game:
		_draw_radar_overlay(c, vw, s)
		_draw_team_icon(c, vw)
		if player.alive:
			_draw_equip(c, vw)
			if not player.is_reloading() and not player.is_scoped():
				_draw_crosshair(c, vw)
		_draw_team_scores(c, vw)
		_draw_fps(c, vw)
		if is_scoreboard_open():
			_draw_scoreboard(c, vw)
		_draw_console(c)
		_draw_hudmsgs(c, vw)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Scope overlay + scoped crosshair (sniperrifle::renderaimhelp draws crosshair size 24
	# on top of the scope, renderhud.cpp).
	if player.is_scoped() and player.alive and _scope_tex != null and not _end_visible and not _pause_visible:
		var side: float = minf(w, h)
		c.draw_texture_rect(_scope_tex, Rect2((w - side) * 0.5, (h - side) * 0.5, side, side), false)
		if not player.is_reloading() and _cross_tex != null:
			var csize: float = 24.0 * s
			c.draw_texture_rect(_cross_tex, Rect2(w * 0.5 - csize, h * 0.5 - csize, csize * 2.0, csize * 2.0), false, _crosshair_color())
			# Hit marker while scoped: same drawing in real pixels (scale s, centre w/2, h/2).
			if _hitmark_left > 0.0:
				var sa: float = clampf(_hitmark_left / (HITMARK_TIME * 0.45), 0.0, 1.0)
				var scol: Color = Color(1.0, 0.28, 0.2, sa) if _hitmark_kill else Color(1.0, 1.0, 1.0, sa)
				for i in 4:
					var ang: float = PI * 0.25 + float(i) * PI * 0.5
					var dir := Vector2(cos(ang), sin(ang)) * s
					var a0: Vector2 = Vector2(w * 0.5, h * 0.5) + dir * HITMARK_R0
					var a1: Vector2 = Vector2(w * 0.5, h * 0.5) + dir * (HITMARK_R0 + HITMARK_LEN)
					c.draw_line(a0, a1, Color(0.0, 0.0, 0.0, 0.45 * sa), 7.0 * s, true)
					c.draw_line(a0, a1, scol, 4.0 * s, true)


func _draw_cell(c: CanvasItem, tex: Texture2D, col: int, row: int, rect: Rect2, mod: Color) -> void:
	if tex == null:
		return
	c.draw_texture_rect_region(tex, rect, Rect2(float(col) * 64.0, float(row) * 64.0, 64.0, 64.0), mod)


## AC font.cfg huddigits (game/config/font.cfg): fontskip 47, glyphs 40x64.
## fontchar x = 4 + 48*d for digits 0..9, '/' at x=476 w=24; advance = w + 1
## (rendertext.cpp draw_text / text_bounds); space = defaultw 40.
func _draw_number(c: CanvasItem, x: float, y: float, text: String, sc: float) -> void:
	if _digits_tex == null:
		return
	var dx: float = x
	for i in text.length():
		var code: int = text.unicode_at(i)
		if code >= 48 and code <= 57:
			var d: int = code - 48
			c.draw_texture_rect_region(_digits_tex, Rect2(dx, y, 40.0 * sc, 64.0 * sc), Rect2(4.0 + 48.0 * float(d), 0.0, 40.0, 64.0))
			dx += 41.0 * sc
		elif code == 47:
			c.draw_texture_rect_region(_digits_tex, Rect2(dx, y, 24.0 * sc, 64.0 * sc), Rect2(476.0, 0.0, 24.0, 64.0))
			dx += 25.0 * sc
		else:
			dx += 40.0 * sc


func _draw_equip(c: CanvasItem, _vw: float) -> void:
	var t: float = float(game.sim_ms)
	var blink: float = 0.2 + (sin(t / 100.0) + 1.0) * 0.5
	var icol := Color(1.0, 1.0, 1.0, blink)
	# Health.
	_draw_cell(c, _items_tex, 2, 3, Rect2(HUD_HEALTH * 2.0, HUD_ICON_Y, 120.0, 120.0), icol)
	_draw_number(c, (HUD_HEALTH + HUD_NUMSPACE) * 2.0, HUD_NUM_Y, str(player.health), 2.0)
	# Armour.
	if player.armour > 0:
		var acol: int = clampi(int((player.armour - 1) / 25), 0, 3)
		_draw_cell(c, _items_tex, acol, 2, Rect2(HUD_ARMOUR * 2.0, HUD_ICON_Y, 120.0, 120.0), icol)
		_draw_number(c, (HUD_ARMOUR + HUD_NUMSPACE) * 2.0, HUD_NUM_Y, str(player.armour), 2.0)
	# Weapon.
	var gun: int = player.current_gun
	var stat_gun: int = gun
	if gun == WeaponDB.GRENADE:
		# AC: grenade in hand shows the previous weapon (primary) stats.
		var p_id: int = player.primary
		if int(player.mag.get(p_id, 0)) + int(player.reserve.get(p_id, 0)) > 0:
			stat_gun = p_id
		else:
			stat_gun = WeaponDB.KNIFE
	var icon_gun: int = stat_gun
	if icon_gun == WeaponDB.AKIMBO:
		icon_gun = WeaponDB.PISTOL
	var col: int = icon_gun
	var row: int = 0
	if col > 3:
		col -= 4
		row = 1
	_draw_cell(c, _items_tex, col, row, Rect2(HUD_WEAPON * 2.0, HUD_ICON_Y, 120.0, 120.0), icol)
	if stat_gun != WeaponDB.KNIFE and stat_gun != WeaponDB.GRENADE:
		var mg: int = int(player.mag.get(stat_gun, 0))
		var rs: int = int(player.reserve.get(stat_gun, 0))
		var ms: String = str(mg)
		_draw_number(c, (HUD_WEAPON + HUD_NUMSPACE) * 2.0, HUD_NUM_Y, ms, 2.0)
		# weapon.cpp renderstats: x = (HUDPOS_WEAPON + HUDPOS_NUMBERSPACING + text_width(mag))*2*
		# 0.5, i.e. 41 AC units per digit = 82 here; y = 826*2*0.5 = HUD_NUM_Y + 6, scale 0.5.
		_draw_number(c, (HUD_WEAPON + HUD_NUMSPACE) * 2.0 + 82.0 * float(ms.length()), HUD_NUM_Y + 6.0, str(rs), 1.0)
	# Grenades.
	var nades: int = int(player.mag.get(WeaponDB.GRENADE, 0))
	if nades > 0:
		_draw_cell(c, _items_tex, 3, 1, Rect2(HUD_GRENADE * 2.0, HUD_ICON_Y, 120.0, 120.0), icol)
		_draw_number(c, (HUD_GRENADE + HUD_NUMSPACE) * 2.0, HUD_NUM_Y, str(nades), 2.0)


func _crosshair_color() -> Color:
	if player.health <= 25:
		return Color(1.0, 0.0, 0.0, 1.0)
	if player.health <= 50:
		return Color(1.0, 128.0 / 255.0, 0.0, 1.0)
	return Color(1.0, 1.0, 1.0, 1.0)


func _draw_crosshair(c: CanvasItem, vw: float) -> void:
	if _cross_tex == null:
		return
	var col: Color = _crosshair_color()
	# renderhud.cpp: chsize = crosshairsize * (1.4 when assault has fired > 3 shots and
	# crosshairfx is 1 or 3); sniper scope uses crosshair size 24.
	var size: float = Settings.crosshairsize
	if player.current_gun == WeaponDB.ASSAULT and (Settings.crosshairfx == 1 or Settings.crosshairfx == 3) and int(player._shots) > 3:
		size *= 1.4
	# Aim feedback: a short pulse on each shot (size grows then eases back).
	size *= 1.0 + CROSS_KICK_SCALE * clampf(_cross_kick / CROSS_KICK_TIME, 0.0, 1.0)
	var cx := vw * 0.5
	var cy := VIRT_H * 0.5
	c.draw_texture_rect(_cross_tex, Rect2(cx - size, cy - size, size * 2.0, size * 2.0), false, col)
	_draw_hitmarker(c, vw)


## Aim feedback (not AC): four diagonal ticks around the crosshair after an enemy hit.
func _draw_hitmarker(c: CanvasItem, vw: float) -> void:
	if _hitmark_left <= 0.0:
		return
	var a: float = clampf(_hitmark_left / (HITMARK_TIME * 0.45), 0.0, 1.0)
	var col: Color = Color(1.0, 0.28, 0.2, a) if _hitmark_kill else Color(1.0, 1.0, 1.0, a)
	var center := Vector2(vw * 0.5, VIRT_H * 0.5)
	for i in 4:
		var ang: float = PI * 0.25 + float(i) * PI * 0.5
		var dir := Vector2(cos(ang), sin(ang))
		var a0: Vector2 = center + dir * HITMARK_R0
		var a1: Vector2 = center + dir * (HITMARK_R0 + HITMARK_LEN)
		c.draw_line(a0, a1, Color(0.0, 0.0, 0.0, 0.45 * a), 7.0, true)
		c.draw_line(a0, a1, col, 4.0, true)


func _draw_radar_overlay(c: CanvasItem, vw: float, s: float) -> void:
	var half: float = RADAR_SIZE * 0.5
	var rc := Vector2(vw - half - RADAR_RIGHT_OFFSET, half + RADAR_TOP_OFFSET)
	if _compass_base != null:
		c.draw_texture_rect(_compass_base, Rect2(rc.x - half - 16.0, rc.y - half - 16.0, RADAR_SIZE + 32.0, RADAR_SIZE + 32.0), false)
	if _compass_rose != null:
		# Keep the HUD virtual scale while rotating the compass rose about the radar centre.
		c.draw_set_transform(rc * s, -deg_to_rad(player.get_yaw()), Vector2(s, s))
		c.draw_texture_rect(_compass_rose, Rect2(-half - 8.0, -half - 8.0, RADAR_SIZE + 16.0, RADAR_SIZE + 16.0), false)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
	if _radar_icons != null:
		var yaw_rad: float = deg_to_rad(player.get_yaw())
		var isz := 30.0
		for mk in radar_markers():
			var rel: Vector2 = mk["rel"]
			var rp: Vector2 = rc * s + (rel * s).rotated(-yaw_rad)
			var rot: float = -yaw_rad + deg_to_rad(float(mk["yaw"]))
			c.draw_set_transform(rp, rot, Vector2(s, s))
			_draw_cell(c, _radar_icons, int(mk["col"]), int(mk["row"]), Rect2(-isz * 0.5, -isz * 0.5, isz, isz), Color(1.0, 1.0, 1.0, float(mk["alpha"])))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))


func _draw_team_icon(c: CanvasItem, vw: float) -> void:
	# renderhud.cpp drawteamicons(): team badge at (VIRTW - VIRTH/12 - 10, 10), size VIRTH/12.
	# The 1.3.0.2 recording shows the badge clipped by the top/right edges: y = -38 virtual.
	if _team_icons == null:
		return
	var sz: float = TEAM_BADGE_SIZE
	var x: float = vw - sz - TEAM_BADGE_MARGIN
	var y: float = TEAM_BADGE_Y
	var tw: float = float(_team_icons.get_width())
	var th: float = float(_team_icons.get_height())
	if tw <= 0.0 or th <= 0.0:
		return
	var team_base: int = int(player.team) & 1
	var sx: float = 0.0 if team_base == 0 else tw * 0.5
	var reg := Rect2(sx, 0.0, tw * 0.49, th)
	c.draw_texture_rect_region(_team_icons, Rect2(x, y, sz, sz), reg)


## renderhud.cpp drawteamicons team score: ctficons row 1 (CLA red fist, RVSF blue fist),
## 120 virtual square at x = VIRTW*3/4 + i*120, y = 1650, count centred above.
## Drawn when either team has a frag, alive or dead.
func _draw_team_scores(c: CanvasItem, vw: float) -> void:
	if _ctf_icons == null or game == null:
		return
	var tf: Array = game.team_frags()
	if int(tf[0]) == 0 and int(tf[1]) == 0:
		return
	for i in 2:
		var x: float = vw * 0.75 + float(i) * TEAM_SCORE_ICON
		_draw_cell(c, _ctf_icons, i, 1, Rect2(x, TEAM_SCORE_Y, TEAM_SCORE_ICON, TEAM_SCORE_ICON), Color(1, 1, 1, 1))
		var txt: String = str(int(tf[i]))
		var tw: float = _text_w(txt, TEAM_SCORE_FONT)
		_text(c, Vector2(x + 60.0 + 6.0 - tw * 0.5, TEAM_SCORE_Y), txt, TEAM_SCORE_FONT, Color(1, 1, 1, 1), 4, true)


func fps_text() -> String:
	return "fps %d" % int(Engine.get_frames_per_second())


func _draw_fps(c: CanvasItem, vw: float) -> void:
	var txt: String = fps_text()
	var tw: float = _text_w(txt, FPS_FONT)
	_text(c, Vector2(vw - tw - FPS_RIGHT_MARGIN, FPS_BASELINE), txt, FPS_FONT, Color(1, 1, 1, 1), 3, true)


func _text(c: CanvasItem, pos: Vector2, text: String, size: int, color: Color, outline := 5, bold := false) -> void:
	if outline > 0:
		c.draw_string_outline(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(0, 0, 0, 0.85 * color.a))
	c.draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	if bold:
		c.draw_string(_font, pos + Vector2(maxf(float(size) * 0.04, 1.0), 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _text_w(text: String, size: int) -> float:
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _text_centered(c: CanvasItem, cx: float, y: float, text: String, size: int, color: Color, outline := 5, bold := false) -> void:
	_text(c, Vector2(cx - _text_w(text, size) * 0.5, y), text, size, color, outline, bold)


func _runs_width(runs: Array, size: int) -> float:
	var w := 0.0
	for r in runs:
		w += _text_w(str(r["text"]), size)
	return w


func _draw_runs(c: CanvasItem, pos: Vector2, runs: Array, size: int, bold: bool, outline: int) -> void:
	var x: float = pos.x
	for r in runs:
		var t: String = str(r["text"])
		if t != "":
			_text(c, Vector2(x, pos.y), t, size, r["color"], outline, bold)
			x += _text_w(t, size)


## AC console (console.cpp): newest lines at the bottom, up to 5 visible lines drawn from
## the top edge, 20 s fade (confade 20). Colours parsed from \f codes.
func _draw_console(c: CanvasItem) -> void:
	var vis: Array = visible_console_lines()
	for j in vis.size():
		var by: float = CONSOLE_BASELINE0 + float(j) * CONSOLE_LINE_H
		_draw_runs(c, Vector2(CONSOLE_X, by), vis[j]["runs"], CONSOLE_FONT, true, 4)


## AC hudmessages::render(): up to 3 lines, newest first at the top, 3000 ms lifetime,
## y = VIRTH*3/4 + FONTH*i + pow(age/3000, 4) * VIRTH/4. Always visible, also while dead.
func _draw_hudmsgs(c: CanvasItem, vw: float) -> void:
	if _messages.is_empty():
		return
	var shown := 0
	for idx in range(_messages.size() - 1, -1, -1):
		var m: Dictionary = _messages[idx]
		var ttl: float = float(m.get("ttl", 3.0))
		var age: float = maxf(ttl - float(m["time"]), 0.0)
		var slide: float = pow(clampf(age / (HUDMSG_TTL_MS * 0.001), 0.0, 1.0), 4.0) * HUDMSG_SLIDE
		var y: float = HUDMSG_BASE_Y + HUDMSG_LINE_H * float(shown) + slide + HUDMSG_BASELINE_OFFSET
		var runs: Array = m.get("runs", [{"text": str(m["text"]), "color": m["color"]}])
		var tw: float = _runs_width(runs, HUDMSG_FONT)
		var x: float = (vw - tw) * 0.5
		_draw_runs(c, Vector2(x, y), runs, HUDMSG_FONT, true, 6)
		shown += 1
		if shown >= HUDMSG_LINES:
			break


# ---- Scoreboard (clientgame.cpp showscoreboard / scoreboard.cpp) ---------

func is_scoreboard_open() -> bool:
	if game == null or player == null:
		return false
	if _end_visible or _pause_visible or game.round_over:
		return false
	# AC showscoresondeath (default 1): the scoreboard opens automatically while dead.
	if not player.alive:
		return true
	return Input.is_physical_key_pressed(KEY_TAB)


func _scoreboard_title() -> String:
	var mapname: String = str(game.map.map_name) if game.map != null else ""
	var tl: int = int(ceil(maxf(game.time_left(), 0.0)))
	return "\"BTDM\" on map %s, %02d:%02d remaining" % [mapname, tl / 60, tl % 60]


## Scoreboard data: two team bands sorted by team frags (desc), then team deaths (asc).
## Player rows sorted frags (desc), deaths (asc), cn (asc). cn 0 = local player.
func scoreboard_rows() -> Dictionary:
	var players: Array = []
	for b in game.bots:
		if b is Bot:
			players.append({
				"name": b.bot_name, "frags": int(b.score), "deaths": int(b.deaths), "cn": int(b.clientnum),
				"team": int(b.team) & 1, "alive": b.alive, "local": false,
			})
	if game.player != null:
		players.append({
			"name": game.player.player_name, "frags": int(game.player_score), "deaths": int(game.player_deaths), "cn": 0,
			"team": int(game.player.team) & 1, "alive": game.player.alive, "local": true,
		})
	var teams: Array = []
	for t in 2:
		var members: Array = players.filter(func(p): return int(p["team"]) == t)
		members.sort_custom(func(a, b):
			if int(a["frags"]) != int(b["frags"]):
				return int(a["frags"]) > int(b["frags"])
			if int(a["deaths"]) != int(b["deaths"]):
				return int(a["deaths"]) < int(b["deaths"])
			return int(a["cn"]) < int(b["cn"])
		)
		var tf := 0
		var td := 0
		for p in members:
			tf += int(p["frags"])
			td += int(p["deaths"])
		teams.append({"team": t, "name": "CLA" if t == 0 else "RVSF", "frags": tf, "deaths": td, "count": members.size(), "players": members})
	teams.sort_custom(func(a, b):
		if int(a["frags"]) != int(b["frags"]):
			return int(a["frags"]) > int(b["frags"])
		if int(a["deaths"]) != int(b["deaths"]):
			return int(a["deaths"]) < int(b["deaths"])
		return int(a["team"]) < int(b["team"])
	)
	return {"title": _scoreboard_title(), "columns": ["frags", "deaths", "cn", "name"], "teams": teams}


## Draw the AC scoreboard: title with map and remaining time, header row, two team bands
## (blue RVSF / red CLA tint), rows with local player highlight (grey) and dead names grey.
func _draw_scoreboard(c: CanvasItem, vw: float) -> void:
	var anim: float = 1.0 if _sb_anim >= 1.0 else clampf(_sb_anim, 0.0, 1.0)
	if anim <= 0.0:
		return
	var ease_out: float = 1.0 - pow(1.0 - anim, 3.0)
	var data: Dictionary = scoreboard_rows()
	var teams: Array = data["teams"]
	var pw: float = SB_WIDTH
	var x0: float = vw * 0.5 - pw * 0.5
	var y0: float = SB_TOP + (1.0 - ease_out) * SB_SLIDE
	var total: float = 191.0
	for ti in teams.size():
		total += 30.0 + float(int(teams[ti]["count"])) * 42.5 + (53.0 if ti < teams.size() - 1 else 24.0)
	c.draw_rect(Rect2(x0, y0, pw, total), Color(0.0, 0.0, 0.0, 0.5 * ease_out))
	var col1: float = x0 + 12.0
	var col2: float = col1 + 168.0
	var col3: float = col1 + 336.0
	var col4: float = col1 + 505.0
	var white := Color(1.0, 1.0, 1.0, ease_out)
	_text(c, Vector2(col1, y0 + 55.0), str(data["title"]), SB_TITLE_FONT, white, 4)
	_text(c, Vector2(col1, y0 + 139.0), "frags", SB_FONT, white, 3)
	_text(c, Vector2(col2, y0 + 139.0), "deaths", SB_FONT, white, 3)
	_text(c, Vector2(col3, y0 + 139.0), "cn", SB_FONT, white, 3)
	_text(c, Vector2(col4, y0 + 139.0), "name", SB_FONT, white, 3)
	var by: float = y0 + 191.0
	for ti in teams.size():
		var t: Dictionary = teams[ti]
		var bar_col := Color(1.0, 0.0, 0.0, 0.2 * ease_out) if int(t["team"]) == 0 else Color(0.0, 0.0, 1.0, 0.2 * ease_out)
		c.draw_rect(Rect2(x0 + 14.0, by, pw - 28.0, 30.0), bar_col)
		_text(c, Vector2(col1, by + 24.0), str(int(t["frags"])), SB_FONT, white, 3)
		_text(c, Vector2(col2, by + 24.0), str(int(t["deaths"])), SB_FONT, white, 3)
		_text(c, Vector2(col3, by + 24.0), "%s (%d players)" % [str(t["name"]), int(t["count"])], SB_FONT, white, 3)
		by += 30.0
		for p in t["players"]:
			var row_top: float = by
			if bool(p["local"]):
				c.draw_rect(Rect2(x0, row_top + 1.0, pw, 41.0), Color(1.0, 1.0, 1.0, 0.09 * ease_out))
			var rowcol: Color = white if bool(p["alive"]) else Color(128.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0, ease_out)
			var base: float = row_top + 37.0
			_text(c, Vector2(col1, base), str(int(p["frags"])), SB_FONT, rowcol, 3)
			_text(c, Vector2(col2, base), str(int(p["deaths"])), SB_FONT, rowcol, 3)
			_text(c, Vector2(col3, base), str(int(p["cn"])), SB_FONT, rowcol, 3)
			_text(c, Vector2(col4, base), str(p["name"]), SB_FONT, rowcol, 3)
			by += 42.5
		by += 53.0 if ti < teams.size() - 1 else 24.0
