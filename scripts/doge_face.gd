class_name DogeFace
extends Node2D
## Procedurally drawn pup face. Coat colors come from Palette.SKINS;
## `girl` adds a bow. Mood swaps the eyes (normal / heart eyes / dizzy).

enum Mood { NORMAL, LOVE, DIZZY }

var radius := 28.0
var skin := 0
var girl := false
var mood := Mood.NORMAL:
	set(value):
		mood = value
		queue_redraw()


func configure(skin_index: int, is_girl: bool, r: float) -> DogeFace:
	skin = skin_index
	girl = is_girl
	radius = r
	queue_redraw()
	return self


func set_skin(skin_index: int) -> void:
	skin = skin_index
	queue_redraw()


static func heart_points(center: Vector2, size: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 28:
		var t := TAU * i / 28.0
		var x := 16.0 * pow(sin(t), 3)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		pts.append(center + Vector2(x, y) * size / 32.0)
	return pts


func _draw() -> void:
	var s: Dictionary = Palette.SKINS[skin]
	var fur: Color = s["fur"]
	var mask: Color = s["mask"]
	var R := radius
	var ink := Palette.INK
	var w := maxf(2.0, R * 0.1)

	# Ears (behind the head).
	for side in [-1.0, 1.0]:
		var ear := PackedVector2Array([
			Vector2(0.92 * R * side, -0.25 * R),
			Vector2(0.74 * R * side, -1.14 * R),
			Vector2(0.16 * R * side, -0.86 * R),
		])
		draw_colored_polygon(ear, fur)
		draw_polyline(_closed(ear), ink, w, true)
		var c := (ear[0] + ear[1] + ear[2]) / 3.0
		var inner := PackedVector2Array()
		for p in ear:
			inner.append(c + (p - c) * 0.5 + Vector2(0, 0.04 * R))
		draw_colored_polygon(inner, s["ear"])

	# Head with ink outline and a soft top-left highlight.
	draw_circle(Vector2.ZERO, R, ink)
	draw_circle(Vector2.ZERO, R - w, fur)
	draw_circle(Vector2(-0.36 * R, -0.48 * R), 0.22 * R, Color(1, 1, 1, 0.18))

	# Markings: cheeks, muzzle, eye patches, brow dots.
	for side in [-1.0, 1.0]:
		draw_circle(Vector2(0.33 * R * side, 0.22 * R), 0.36 * R, mask)
		draw_circle(Vector2(0.33 * R * side, -0.1 * R), 0.2 * R, mask)
		_ellipse(Vector2(0.3 * R * side, -0.46 * R), 0.1 * R, 0.07 * R, mask)
	draw_circle(Vector2(0, 0.32 * R), 0.34 * R, mask)

	# Blush.
	for side in [-1.0, 1.0]:
		draw_circle(Vector2(0.58 * R * side, 0.28 * R), 0.12 * R, Color(Palette.LOVE, 0.35))

	# Eyes.
	for side in [-1.0, 1.0]:
		var e := Vector2(0.33 * R * side, -0.1 * R)
		match mood:
			Mood.LOVE:
				var h := heart_points(e, 0.34 * R)
				draw_colored_polygon(h, Palette.LOVE)
				draw_polyline(_closed(h), ink, w * 0.5, true)
			Mood.DIZZY:
				var k := 0.09 * R
				draw_line(e + Vector2(-k, -k), e + Vector2(k, k), ink, w * 0.7, true)
				draw_line(e + Vector2(-k, k), e + Vector2(k, -k), ink, w * 0.7, true)
			_:
				draw_circle(e, 0.12 * R, ink)
				draw_circle(e + Vector2(-0.035 * R, -0.045 * R), 0.045 * R, Color.WHITE)

	# Nose and mouth.
	_ellipse(Vector2(0, 0.16 * R), 0.13 * R, 0.09 * R, ink)
	draw_circle(Vector2(-0.04 * R, 0.13 * R), 0.03 * R, Color(1, 1, 1, 0.7))
	if mood == Mood.DIZZY:
		draw_arc(Vector2(0, 0.38 * R), 0.07 * R, 0, TAU, 16, ink, w * 0.55, true)
	else:
		if mood == Mood.LOVE:
			draw_circle(Vector2(0, 0.36 * R), 0.08 * R, Color("ff7a9c"))
		for side in [-1.0, 1.0]:
			draw_arc(Vector2(0.09 * R * side, 0.27 * R), 0.09 * R, 0, PI, 10, ink, w * 0.55, true)

	if girl:
		_draw_bow(Vector2(0.5 * R, -0.82 * R), R, w)


func _draw_bow(b: Vector2, R: float, w: float) -> void:
	for side in [-1.0, 1.0]:
		var loop := PackedVector2Array([
			b,
			b + Vector2(0.38 * R * side, -0.24 * R),
			b + Vector2(0.38 * R * side, 0.22 * R),
		])
		draw_colored_polygon(loop, Palette.LOVE)
		draw_polyline(_closed(loop), Palette.INK, w * 0.7, true)
	draw_circle(b, 0.11 * R, Palette.LOVE.lightened(0.25))
	draw_arc(b, 0.11 * R, 0, TAU, 16, Palette.INK, w * 0.6, true)


func _ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	draw_set_transform(c, 0.0, Vector2(1.0, ry / rx))
	draw_circle(Vector2.ZERO, rx, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out
