class_name HudBar
extends Control
## Rounded bar with a trailing "ghost" that shows recent damage.

var color := Color.RED
var max_value := 100.0
var value := 100.0
var ghost := 100.0
var radius := 8.0
var border := 3.0


func _init(c: Color = Color.RED, min_size := Vector2(200, 20)) -> void:
	color = c
	custom_minimum_size = min_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_values(v: float, mx: float, dt: float) -> void:
	max_value = maxf(mx, 0.001)
	value = clampf(v, 0.0, max_value)
	ghost = value if ghost < value else lerpf(ghost, value, clampf(2.5 * dt, 0.0, 1.0))
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	_round(r, UiTheme.INK)
	var inner := r.grow(-border)
	_round(inner, Color(0.1, 0.07, 0.18, 0.85))
	var gw := inner.size.x * clampf(ghost / max_value, 0.0, 1.0)
	if gw > 0.5:
		_round(Rect2(inner.position, Vector2(gw, inner.size.y)), Color(1, 1, 1, 0.85))
	var w := inner.size.x * clampf(value / max_value, 0.0, 1.0)
	if w > 0.5:
		_round(Rect2(inner.position, Vector2(w, inner.size.y)), color)
		_round(Rect2(inner.position + Vector2(2, 2), Vector2(maxf(w - 4, 0), inner.size.y * 0.3)), color.lightened(0.35))


func _round(rect: Rect2, c: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(int(minf(radius, rect.size.y * 0.5)))
	draw_style_box(sb, rect)
