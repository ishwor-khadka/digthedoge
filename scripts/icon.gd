class_name Icon
extends Control
## Vector icons drawn in code. kind: "restart" | "home" | "gear".

var kind := ""
var color := Palette.GOLD


func _init(k := "") -> void:
	kind = k
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) * 0.24
	var w := r * 0.34
	match kind:
		"restart":
			var a := deg_to_rad(-60.0)
			draw_arc(c, r, a, deg_to_rad(250.0), 32, color, w, true)
			var tip := c + Vector2(cos(a), sin(a)) * r
			var radial := Vector2(cos(a), sin(a))
			var back := Vector2(sin(a), -cos(a))
			draw_colored_polygon(PackedVector2Array([
				tip + back * r * 0.55, tip + radial * r * 0.5, tip - radial * r * 0.5,
			]), color)
		"gear":
			var teeth := PackedVector2Array()
			for i in 32:
				var a := TAU * i / 32.0
				teeth.append(c + Vector2(cos(a), sin(a)) * r * (1.2 if (i / 2) % 2 == 0 else 0.92))
			draw_colored_polygon(teeth, color)
			draw_circle(c, r * 0.42, Palette.WOOD)
		"home":
			var roof := PackedVector2Array([
				c + Vector2(0, -r * 1.15), c + Vector2(r * 1.15, -r * 0.05), c + Vector2(-r * 1.15, -r * 0.05),
			])
			draw_colored_polygon(roof, color)
			draw_rect(Rect2(c + Vector2(-r * 0.8, -r * 0.1), Vector2(r * 1.6, r * 1.15)), color)
			draw_rect(Rect2(c + Vector2(-r * 0.25, r * 0.4), Vector2(r * 0.5, r * 0.65)), Palette.WOOD)
