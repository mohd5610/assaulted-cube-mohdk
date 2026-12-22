class_name AcUi
extends RefCounted
## Shared UI palette and widget factories for menu, HUD and overlays.

const COL_BG := Color(0.04, 0.05, 0.08)
const COL_PANEL := Color(0.075, 0.09, 0.125, 0.92)
const COL_PANEL_LIGHT := Color(0.12, 0.145, 0.195, 0.95)
const COL_ACCENT := Color(0.96, 0.62, 0.12)
const COL_ACCENT_DIM := Color(0.55, 0.35, 0.08)
const COL_TEXT := Color(0.92, 0.94, 0.97)
const COL_DIM := Color(0.62, 0.67, 0.74)
const COL_GOOD := Color(0.32, 0.85, 0.45)
const COL_BAD := Color(0.95, 0.34, 0.3)
const COL_BORDER := Color(0.28, 0.33, 0.42)


static func stylebox(bg: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0, radius: int = 6, margin: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	return sb


static func make_button(text: String, min_width: float = 260.0, accent: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_width, 44)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", 19)
	b.add_theme_color_override("font_color", COL_TEXT)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(0.08, 0.06, 0.03))
	b.add_theme_color_override("font_focus_color", Color(1, 1, 1))
	var normal_bg := COL_PANEL_LIGHT
	var normal_border := COL_BORDER
	if accent:
		normal_bg = Color(0.42, 0.27, 0.06, 0.95)
		normal_border = COL_ACCENT
	b.add_theme_stylebox_override("normal", stylebox(normal_bg, normal_border, 1, 6, 8))
	b.add_theme_stylebox_override("hover", stylebox(Color(0.2, 0.24, 0.32, 0.98), COL_ACCENT, 2, 6, 8))
	b.add_theme_stylebox_override("pressed", stylebox(COL_ACCENT, COL_ACCENT, 2, 6, 8))
	b.add_theme_stylebox_override("focus", stylebox(Color(0.2, 0.24, 0.32, 0.0), COL_ACCENT, 2, 6, 8))
	b.add_theme_stylebox_override("disabled", stylebox(Color(0.1, 0.11, 0.13, 0.7), Color(0.2, 0.2, 0.22), 1, 6, 8))
	b.pressed.connect(func(): Sfx.play("misc/menu_click1", -10.0))
	return b


static func make_label(text: String, size: int = 18, color: Color = COL_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func make_panel(bg: Color = COL_PANEL, margin: int = 18, border: Color = COL_BORDER) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", stylebox(bg, border, 1, 10, margin))
	return p


static func style_option(o: OptionButton) -> void:
	o.custom_minimum_size = Vector2(240, 38)
	o.add_theme_font_size_override("font_size", 17)
	o.add_theme_color_override("font_color", COL_TEXT)
	o.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	o.add_theme_stylebox_override("normal", stylebox(Color(0.11, 0.13, 0.18, 0.95), COL_BORDER, 1, 5, 6))
	o.add_theme_stylebox_override("hover", stylebox(Color(0.18, 0.22, 0.3, 0.98), COL_ACCENT, 1, 5, 6))
	o.add_theme_stylebox_override("pressed", stylebox(Color(0.2, 0.24, 0.32, 0.98), COL_ACCENT, 1, 5, 6))
	o.add_theme_stylebox_override("focus", stylebox(Color(0, 0, 0, 0), COL_ACCENT, 1, 5, 6))


static func make_option(items: Array, selected: int = 0, min_width: float = 240.0) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(str(it))
	o.selected = clampi(selected, 0, maxi(0, items.size() - 1))
	style_option(o)
	o.custom_minimum_size = Vector2(min_width, 38)
	return o


static func make_slider(minv: float, maxv: float, stepv: float, value: float, min_width: float = 240.0) -> HSlider:
	var s := HSlider.new()
	s.min_value = minv
	s.max_value = maxv
	s.step = stepv
	s.value = value
	s.custom_minimum_size = Vector2(min_width, 28)
	return s


static func make_spin(minv: float, maxv: float, stepv: float, value: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = minv
	s.max_value = maxv
	s.step = stepv
	s.value = value
	s.custom_minimum_size = Vector2(130, 36)
	s.add_theme_font_size_override("font_size", 17)
	return s


static func make_check(text: String, on: bool) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = on
	c.add_theme_font_size_override("font_size", 17)
	c.add_theme_color_override("font_color", COL_TEXT)
	c.add_theme_color_override("font_pressed_color", COL_ACCENT)
	return c


static func make_text_edit(text: String, placeholder: String = "") -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.max_length = 16
	e.custom_minimum_size = Vector2(240, 38)
	e.add_theme_font_size_override("font_size", 17)
	e.add_theme_color_override("font_color", COL_TEXT)
	e.add_theme_stylebox_override("normal", stylebox(Color(0.08, 0.1, 0.14, 0.95), COL_BORDER, 1, 5, 8))
	e.add_theme_stylebox_override("focus", stylebox(Color(0.1, 0.13, 0.18, 0.98), COL_ACCENT, 1, 5, 8))
	return e
