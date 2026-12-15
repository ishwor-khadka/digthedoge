class_name Prop
extends Node2D
## Procedural art for level pieces and effects. `kind` picks the drawing,
## `size` is its extent (for round kinds, size.x is the radius).

const GLASS := Color("bfe3f5")
const GLASS_EDGE := Color("4f86a8")
const WOOD_LIGHT := Color("d39a5b")
const WOOD_DARK := Color("a8693a")
const STONE := Color("8e9b76")
const SPIKE := Color("ff9cba")
const SPIKE_EDGE := Color("b0305a")

var kind := ""
var size := Vector2.ZERO


func _init(k := "", s := Vector2.ZERO) -> void:
	kind = k
	size = s


func _draw() -> void:
	var rect := Rect2(-size / 2.0, size)
	match kind:
		"glass":
			draw_style_box(_sb(GLASS, GLASS_EDGE, 3, 7), rect)
			draw_line(Vector2(rect.position.x + 10, rect.position.y + 6),
				Vector2(rect.end.x - 10, rect.position.y + 6), Color(1, 1, 1, 0.85), 3.0, true)
			var x := rect.position.x + 24.0
			while x < rect.end.x - 20.0:
				draw_line(Vector2(x, rect.end.y - 5), Vector2(x + 10, rect.position.y + 9),
					Color(1, 1, 1, 0.45), 2.0, true)
				x += 70.0
		"crate":
			draw_style_box(_sb(WOOD_LIGHT, Palette.INK, 3, 5), rect)
			var inner := rect.grow(-7)
			draw_rect(inner, WOOD_DARK, false, 3.0)
			draw_line(inner.position, inner.end, WOOD_DARK, 6.0, true)
			draw_line(Vector2(inner.end.x, inner.position.y), Vector2(inner.position.x, inner.end.y),
				WOOD_DARK, 6.0, true)
		"boulder":
			var r := size.x
			draw_circle(Vector2.ZERO, r, Palette.INK)
			draw_circle(Vector2.ZERO, r - 3, STONE)
			draw_circle(Vector2(-0.3 * r, -0.35 * r), 0.22 * r, STONE.lightened(0.2))
			draw_circle(Vector2(0.35 * r, 0.1 * r), 0.16 * r, STONE.darkened(0.2))
			draw_circle(Vector2(-0.1 * r, 0.45 * r), 0.12 * r, STONE.darkened(0.2))
			draw_circle(Vector2(0.2 * r, -0.4 * r), 0.09 * r, STONE.darkened(0.15))
		"spikes":
			var width := size.x
			var count := maxi(3, int(width / 24.0))
			var tw := (width - 8.0) / count
			for i in count:
				var x0 := -width / 2.0 + 4.0 + i * tw
				var tri := PackedVector2Array([
					Vector2(x0, -6), Vector2(x0 + tw / 2.0, -32), Vector2(x0 + tw, -6),
				])
				draw_colored_polygon(tri, SPIKE)
				draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2]]), SPIKE_EDGE, 2.0, true)
			draw_style_box(_sb(GLASS, GLASS_EDGE, 3, 5), Rect2(-width / 2.0, -7, width, 14))
		"plank":
			draw_style_box(_sb(Color("c08550"), Palette.INK, 3, 6), rect)
			draw_line(Vector2(rect.position.x + 12, -1), Vector2(rect.end.x - 40, -1), WOOD_DARK, 2.0)
		"pivot":
			var tri := PackedVector2Array([Vector2(0, 0), Vector2(-24, 42), Vector2(24, 42)])
			draw_colored_polygon(tri, Color("7d8591"))
			draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Palette.INK, 3.0, true)
		"bolt":
			draw_circle(Vector2.ZERO, 8, Palette.INK)
			draw_circle(Vector2.ZERO, 5, Color("c9ced6"))
		"arrows":
			for side in [-1.0, 1.0]:
				var tip := Vector2((size.x / 2.0 - 14) * side, 0)
				draw_colored_polygon(PackedVector2Array([
					tip, tip - Vector2(12 * side, -7), tip - Vector2(12 * side, 7),
				]), Color(1, 1, 1, 0.8))
		"track":
			var half := size.x / 2.0
			draw_line(Vector2(-half, 0), Vector2(half, 0), Color(0, 0, 0, 0.35), 8.0, true)
			for side in [-1.0, 1.0]:
				draw_circle(Vector2(half * side, 0), 7, Color(0, 0, 0, 0.35))
		"saw":
			var r := size.x
			var teeth := PackedVector2Array()
			for i in 32:
				var a := TAU * i / 32.0
				teeth.append(Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.78))
			draw_colored_polygon(teeth, Color("cfd6df"))
			var ring := teeth.duplicate()
			ring.append(teeth[0])
			draw_polyline(ring, Palette.INK, 2.5, true)
			draw_circle(Vector2.ZERO, r * 0.55, Color("e2563b"))
			draw_arc(Vector2.ZERO, r * 0.55, 0, TAU, 24, Palette.INK, 2.5, true)
			draw_circle(Vector2.ZERO, r * 0.18, Palette.INK)
			draw_circle(Vector2(-r * 0.2, -r * 0.25), r * 0.1, Color(1, 1, 1, 0.5))
		"stone":
			var r := size.x
			draw_circle(Vector2.ZERO, r, Palette.INK)
			draw_circle(Vector2.ZERO, r - 4, Color("7a7a85"))
			draw_circle(Vector2(-0.3 * r, -0.3 * r), 0.3 * r, Color("8f8f9a"))
		"ring":
			draw_arc(Vector2.ZERO, size.x, 0, TAU, 48, Color(1, 1, 1, 0.55), 3.0, true)
		"heart":
			var h := DogeFace.heart_points(Vector2.ZERO, size.x)
			draw_colored_polygon(h, Palette.LOVE)
			var outline := h.duplicate()
			outline.append(h[0])
			draw_polyline(outline, Palette.INK, 2.5, true)


func _sb(fill: Color, edge: Color, border: int, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	return s
