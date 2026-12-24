class_name UIStyle
extends RefCounted
## Shared menu / HUD styling.

const ORANGE := Color(0.93, 0.47, 0.16)
const BG := Color(0.075, 0.09, 0.11)
const BG_PANEL := Color(0.11, 0.13, 0.16, 0.94)
const TEXT := Color(0.95, 0.94, 0.9)
const TEXT_DIM := Color(0.72, 0.74, 0.78)


static func flat_box(bg: Color, border: Color, border_w := 2, radius := 6, margin := 12.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin * 0.65
	sb.content_margin_bottom = margin * 0.65
	return sb


static func style_button(b: Button, accent := false, min_size := Vector2(320, 48)) -> void:
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", 22)
	var base_bg := ORANGE if accent else Color(0.16, 0.19, 0.23)
	var base_fg := Color(0.06, 0.06, 0.07) if accent else TEXT
	b.add_theme_color_override("font_color", base_fg)
	b.add_theme_color_override("font_hover_color", Color(0.05, 0.05, 0.06) if not accent else Color(1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(0.05, 0.05, 0.06))
	b.add_theme_color_override("font_focus_color", base_fg)
	b.add_theme_stylebox_override("normal", flat_box(base_bg, ORANGE if accent else Color(0.28, 0.32, 0.38), 2, 6, 12))
	b.add_theme_stylebox_override("hover", flat_box(Color(0.98, 0.56, 0.22) if accent else Color(0.24, 0.28, 0.33), ORANGE, 2, 6, 12))
	b.add_theme_stylebox_override("pressed", flat_box(Color(0.76, 0.36, 0.1), ORANGE, 2, 6, 12))
	b.add_theme_stylebox_override("focus", flat_box(Color(0, 0, 0, 0), Color(1.0, 0.8, 0.5), 2, 6, 12))
	wire_hover_scale(b, 1.035)


static func style_option(o: OptionButton, min_size := Vector2(320, 44)) -> void:
	o.custom_minimum_size = min_size
	o.add_theme_font_size_override("font_size", 20)
	o.add_theme_color_override("font_color", TEXT)
	o.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	o.add_theme_stylebox_override("normal", flat_box(Color(0.13, 0.15, 0.19), Color(0.3, 0.34, 0.4), 2, 6, 11))
	o.add_theme_stylebox_override("hover", flat_box(Color(0.19, 0.22, 0.27), ORANGE, 2, 6, 11))
	o.add_theme_stylebox_override("pressed", flat_box(Color(0.16, 0.18, 0.22), ORANGE, 2, 6, 11))
	o.add_theme_stylebox_override("focus", flat_box(Color(0, 0, 0, 0), ORANGE, 2, 6, 11))
	wire_hover_scale(o, 1.012)


## Small hover / press animation for buttons and option rows (not AC): the control grows
## a little under the mouse and dips when pressed. Scale tweens never move the layout.
static func wire_hover_scale(c: Control, hover := 1.035) -> void:
	c.mouse_entered.connect(func(): _scale_to(c, Vector2.ONE * hover, 0.09))
	c.mouse_exited.connect(func(): _scale_to(c, Vector2.ONE, 0.12))
	if c is BaseButton:
		var bb: BaseButton = c as BaseButton
		bb.button_down.connect(func(): _scale_to(bb, Vector2.ONE * (hover * 0.965), 0.05))
		bb.button_up.connect(func(): _scale_to(bb, Vector2.ONE * hover if bb.is_hovered() else Vector2.ONE, 0.12))


static func _scale_to(c: Control, target: Vector2, dur: float) -> void:
	if not is_instance_valid(c) or c.is_queued_for_deletion():
		return
	var prev: Variant = c.get_meta("ui_scale_tween") if c.has_meta("ui_scale_tween") else null
	if prev is Tween and (prev as Tween).is_valid():
		(prev as Tween).kill()
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	tw.tween_property(c, "scale", target, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	c.set_meta("ui_scale_tween", tw)


static func make_label(text: String, size: int, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l
