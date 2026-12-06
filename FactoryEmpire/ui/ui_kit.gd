class_name UIKit
extends RefCounted
## Theme and widget helpers. Everything is built in code so the UI has no
## binary/third-party art dependencies.

const BG := Color("#1b2230")
const PANEL := Color("#242d3d")
const PANEL_LIGHT := Color("#2f3a4f")
const ACCENT := Color("#f39c12")
const GOOD := Color("#27ae60")
const BAD := Color("#e74c3c")
const WARN := Color("#f1c40f")
const TEXT := Color("#ecf0f1")
const MUTED := Color("#95a5a6")
const BLUE := Color("#3498db")


static func style(col: Color, radius: int = 22, border: Color = Color.TRANSPARENT, bw: int = 0, pad: int = 16) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	if bw > 0:
		s.border_color = border
		s.set_border_width_all(bw)
	s.anti_aliasing = true
	return s


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 34
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("panel", "PanelContainer", style(PANEL, 28))
	t.set_stylebox("panel", "Panel", style(PANEL, 28))
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var col := ACCENT
		match state:
			"hover": col = ACCENT.lightened(0.1)
			"pressed": col = ACCENT.darkened(0.15)
			"disabled": col = Color("#4a5568")
		var sb := style(col, 20, Color.TRANSPARENT, 0, 14)
		if state == "focus":
			sb = style(Color.TRANSPARENT, 20, Color(1, 1, 1, 0.0), 0, 14)
		t.set_stylebox(state, "Button", sb)
	t.set_color("font_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color("#a0aec0"))
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_stylebox("background", "ProgressBar", style(Color("#11161f"), 12, Color.TRANSPARENT, 0, 0))
	t.set_stylebox("fill", "ProgressBar", style(GOOD, 12, Color.TRANSPARENT, 0, 0))
	t.set_constant("separation", "VBoxContainer", 14)
	t.set_constant("separation", "HBoxContainer", 14)
	# grabber-free, wide touch scrollbars
	t.set_stylebox("scroll", "VScrollBar", style(Color(0, 0, 0, 0.15), 8, Color.TRANSPARENT, 0, 4))
	t.set_stylebox("grabber", "VScrollBar", style(Color(1, 1, 1, 0.25), 8, Color.TRANSPARENT, 0, 4))
	return t


static func label(text: String, size: int = 34, col: Color = TEXT, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func button(text: String, cb: Callable, col: Color = ACCENT, size: int = 34, min_h: int = 96) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_NONE
	tint(b, col)
	b.pressed.connect(cb)
	return b


static func tint(b: Button, col: Color) -> void:
	b.add_theme_stylebox_override("normal", style(col, 20, Color.TRANSPARENT, 0, 14))
	b.add_theme_stylebox_override("hover", style(col.lightened(0.1), 20, Color.TRANSPARENT, 0, 14))
	b.add_theme_stylebox_override("pressed", style(col.darkened(0.2), 20, Color.TRANSPARENT, 0, 14))


static func panel(col: Color = PANEL, radius: int = 28, pad: int = 24) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(col, radius, Color.TRANSPARENT, 0, pad))
	return p


static func progress(value: float, max_v: float, col: Color = GOOD, h: int = 22) -> ProgressBar:
	var p := ProgressBar.new()
	p.max_value = maxf(max_v, 0.0001)
	p.value = minf(value, max_v)
	p.show_percentage = false
	p.custom_minimum_size = Vector2(0, h)
	p.add_theme_stylebox_override("fill", style(col, 12, Color.TRANSPARENT, 0, 0))
	return p


## Small vector icon control (coin, bolt, gear, flask, gem, factory).
class Icon:
	extends Control
	var kind := "coin"
	var col := Color.WHITE

	func _init(k: String = "coin", c: Color = Color.WHITE, sz: float = 44.0) -> void:
		kind = k
		col = c
		custom_minimum_size = Vector2(sz, sz)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s := minf(size.x, size.y)
		var c := size * 0.5
		var r := s * 0.45
		match kind:
			"coin":
				draw_circle(c, r, Color("#f1c40f"))
				draw_circle(c, r * 0.75, Color("#f39c12"))
				draw_string(ThemeDB.fallback_font, c + Vector2(-r, r * 0.42), "$", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, int(r * 1.2), Color.WHITE)
			"bolt":
				var pts := PackedVector2Array([c + Vector2(r * 0.2, -r), c + Vector2(-r * 0.5, r * 0.1), c + Vector2(0, r * 0.1), c + Vector2(-r * 0.2, r), c + Vector2(r * 0.5, -r * 0.1), c + Vector2(0, -r * 0.1)])
				draw_colored_polygon(pts, Color("#f1c40f"))
			"gear":
				for k in 8:
					var ang := k * TAU / 8.0
					draw_line(c, c + Vector2(cos(ang), sin(ang)) * r, col, s * 0.18)
				draw_circle(c, r * 0.72, col)
				draw_circle(c, r * 0.3, Color("#242d3d"))
			"flask":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.25, -r), c + Vector2(r * 0.25, -r), c + Vector2(r * 0.25, -r * 0.2), c + Vector2(r * 0.85, r), c + Vector2(-r * 0.85, r), c + Vector2(-r * 0.25, -r * 0.2)]), Color("#5dade2"))
			"gem":
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, -r * 0.2), c + Vector2(0, r), c + Vector2(-r, -r * 0.2)]), Color("#af7ac5"))
				draw_line(c + Vector2(-r, -r * 0.2), c + Vector2(r, -r * 0.2), Color(1, 1, 1, 0.5), 2.0)
			"factory":
				draw_rect(Rect2(c + Vector2(-r, -r * 0.1), Vector2(r * 2.0, r * 1.1)), col)
				draw_colored_polygon(PackedVector2Array([c + Vector2(-r, -r * 0.1), c + Vector2(-r * 0.3, -r * 0.6), c + Vector2(-r * 0.3, -r * 0.1), c + Vector2(r * 0.3, -r * 0.6), c + Vector2(r * 0.3, -r * 0.1)]), col)
				draw_rect(Rect2(c + Vector2(r * 0.55, -r), Vector2(r * 0.3, r)), col)
			"up":
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(r * 0.35, 0), c + Vector2(r * 0.35, r), c + Vector2(-r * 0.35, r), c + Vector2(-r * 0.35, 0), c + Vector2(-r, 0)]), col)
			"list":
				for k in 3:
					var y := c.y - r * 0.6 + k * r * 0.6
					draw_circle(Vector2(c.x - r * 0.75, y), r * 0.13, col)
					draw_line(Vector2(c.x - r * 0.45, y), Vector2(c.x + r, y), col, s * 0.1)
