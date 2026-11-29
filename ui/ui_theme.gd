class_name UiTheme
extends RefCounted
## Chunky, candy-colored UI theme built in code.

const INK := Color(0.12, 0.08, 0.2)
const CREAM := Color(1.0, 0.97, 0.9)
const ACCENT := Color("ff5c8a")
const ACCENT2 := Color("ffe14d")
const PANEL := Color(0.16, 0.11, 0.27, 0.92)

static var _theme: Theme


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Arial Rounded MT Bold", "Nunito", "Trebuchet MS", "Verdana", "DejaVu Sans"])
	f.font_weight = 800
	t.default_font = f
	t.default_font_size = 22

	t.set_stylebox("normal", "Button", _box(ACCENT, 14, INK))
	t.set_stylebox("hover", "Button", _box(ACCENT.lightened(0.15), 14, INK))
	t.set_stylebox("pressed", "Button", _box(ACCENT.darkened(0.15), 14, INK))
	t.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), 14, ACCENT2, 4))
	t.set_stylebox("disabled", "Button", _box(Color(0.5, 0.45, 0.55), 14, INK))
	t.set_color("font_color", "Button", CREAM)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", CREAM)
	t.set_constant("outline_size", "Button", 6)
	t.set_color("font_outline_color", "Button", INK)

	t.set_stylebox("panel", "PanelContainer", _box(PANEL, 22, INK, 4))
	t.set_stylebox("panel", "Panel", _box(PANEL, 22, INK, 4))
	t.set_stylebox("normal", "LineEdit", _box(CREAM, 10, INK))
	t.set_stylebox("focus", "LineEdit", _box(CREAM, 10, ACCENT2, 4))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", INK)
	t.set_stylebox("normal", "OptionButton", _box(Color("5aa9ff"), 12, INK))
	t.set_stylebox("hover", "OptionButton", _box(Color("5aa9ff").lightened(0.15), 12, INK))
	t.set_stylebox("pressed", "OptionButton", _box(Color("5aa9ff").darkened(0.15), 12, INK))
	t.set_color("font_color", "OptionButton", CREAM)
	t.set_color("font_color", "Label", CREAM)
	t.set_constant("outline_size", "Label", 6)
	t.set_color("font_outline_color", "Label", INK)

	var grab := _box(ACCENT2, 10, INK, 3)
	grab.content_margin_left = 10
	grab.content_margin_right = 10
	t.set_stylebox("slider", "HSlider", _box(Color(1, 1, 1, 0.25), 8, Color(0, 0, 0, 0), 0, 8))
	t.set_stylebox("grabber_area", "HSlider", _box(ACCENT, 8, Color(0, 0, 0, 0), 0, 8))
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(ACCENT.lightened(0.2), 8, Color(0, 0, 0, 0), 0, 8))
	_theme = t
	return t


static func _box(bg: Color, radius: int, border: Color, border_w := 3, pad := 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(border_w)
	s.content_margin_left = pad + 6
	s.content_margin_right = pad + 6
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	return s


static func title(text: String, size := 56) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("outline_size", clampi(size / 5, 6, 16))
	l.add_theme_color_override("font_color", ACCENT2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l
