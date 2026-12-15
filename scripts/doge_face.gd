class_name DogeFace
extends Node2D
## Procedurally drawn pup face in a chunky cartoon-sticker style: thick warm
## outline, big glossy eyes, tiny nose, "w" mouth, pink blush. Breed look
## (ears, markings) comes from Palette.SKINS; `girl` adds a bow and lashes.
## Mood swaps the eyes (normal / heart eyes / dizzy).

enum Mood { NORMAL, LOVE, DIZZY }

const OUTLINE := Color("4a2616")
const IRIS := Color("1f2233")
const IRIS_RIM := Color("3b4270")
const NOSE := Color("2a1a14")
const BLUSH := Color(1.0, 0.45, 0.55, 0.42)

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
	for i in 48:
		var t := TAU * i / 48.0
		var x := 16.0 * pow(sin(t), 3)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		pts.append(center + Vector2(x, y) * size / 34.0)
	return pts


func _draw() -> void:
	var s: Dictionary = Palette.SKINS[skin]
	var R := radius
	var w := maxf(2.0, R * 0.11)  # outline width

	_draw_ears(s, R, w, true)

	# Head: outline, coat, soft lower shading, top highlight.
	draw_circle(Vector2.ZERO, R, OUTLINE)
	draw_circle(Vector2.ZERO, R - w, s["fur"])
	_draw_markings(s, R - w)
	draw_circle(Vector2(-0.38 * R, -0.5 * R), 0.16 * R, Color(1, 1, 1, 0.28))
	draw_circle(Vector2(-0.18 * R, -0.66 * R), 0.07 * R, Color(1, 1, 1, 0.28))

	_draw_ears(s, R, w, false)

	# Blush.
	for side in [-1.0, 1.0]:
		_ellipse(Vector2(0.56 * R * side, 0.3 * R), 0.15 * R, 0.09 * R, BLUSH)

	# Eyes: wide-set and low for a baby face.
	for side in [-1.0, 1.0]:
		var e := Vector2(0.34 * R * side, 0.02 * R)
		match mood:
			Mood.LOVE:
				var h := heart_points(e + Vector2(0, 0.02 * R), 0.42 * R)
				draw_colored_polygon(h, Palette.LOVE)
				draw_polyline(_closed(h), OUTLINE, w * 0.45, true)
				draw_circle(e + Vector2(-0.06 * R, -0.06 * R), 0.04 * R, Color(1, 1, 1, 0.9))
			Mood.DIZZY:
				var k := 0.1 * R
				draw_line(e - Vector2(k, k), e + Vector2(k, k), OUTLINE, w * 0.7, true)
				draw_line(e + Vector2(-k, k), e + Vector2(k, -k), OUTLINE, w * 0.7, true)
			_:
				if (s["fur"] as Color).get_luminance() < 0.3:
					_ellipse(e, 0.205 * R, 0.225 * R, (s["mask"] as Color).lightened(0.3))
				_ellipse(e, 0.17 * R, 0.19 * R, OUTLINE)
				_ellipse(e, 0.145 * R, 0.165 * R, IRIS_RIM)
				_ellipse(e + Vector2(0, 0.02 * R), 0.12 * R, 0.135 * R, IRIS)
				draw_circle(e + Vector2(-0.055 * R, -0.07 * R), 0.06 * R, Color.WHITE)
				draw_circle(e + Vector2(0.06 * R, 0.07 * R), 0.028 * R, Color(1, 1, 1, 0.85))
				if girl:
					var o := e + Vector2(0.15 * R * side, -0.1 * R)
					draw_line(o, o + Vector2(0.09 * R * side, -0.07 * R), OUTLINE, w * 0.45, true)
					draw_line(o + Vector2(-0.03 * R * side, -0.06 * R),
						o + Vector2(0.04 * R * side, -0.15 * R), OUTLINE, w * 0.45, true)

	# Nose: rounded triangle with shine.
	var n := Vector2(0, 0.24 * R)
	draw_colored_polygon(PackedVector2Array([
		n + Vector2(-0.1 * R, -0.05 * R), n + Vector2(0.1 * R, -0.05 * R), n + Vector2(0, 0.06 * R),
	]), NOSE)
	_ellipse(n + Vector2(0, -0.03 * R), 0.11 * R, 0.05 * R, NOSE)
	draw_circle(n + Vector2(-0.035 * R, -0.05 * R), 0.022 * R, Color(1, 1, 1, 0.7))

	# Mouth.
	var m := Vector2(0, 0.31 * R)
	match mood:
		Mood.DIZZY:
			_ellipse(m + Vector2(0, 0.08 * R), 0.06 * R, 0.08 * R, OUTLINE)
		Mood.LOVE:
			draw_colored_polygon(_half_disc(m + Vector2(0, 0.02 * R), 0.13 * R), OUTLINE)
			draw_colored_polygon(_half_disc(m + Vector2(0, 0.06 * R), 0.07 * R), Color("ff7a9c"))
		_:
			for side in [-1.0, 1.0]:
				draw_arc(m + Vector2(0.07 * R * side, 0), 0.07 * R, 0.1, PI - 0.1, 10, OUTLINE, w * 0.5, true)
			draw_line(n + Vector2(0, 0.05 * R), m, OUTLINE, w * 0.45, true)

	# Collar tag peeking under the chin: second matching cue besides the coat.
	var tag := Vector2(0, R - w * 0.6)
	draw_circle(tag, 0.13 * R, OUTLINE)
	draw_circle(tag, 0.13 * R - w * 0.45, s["tag"])
	draw_circle(tag + Vector2(-0.03 * R, -0.03 * R), 0.03 * R, Color(1, 1, 1, 0.6))

	if girl:
		_draw_bow(Vector2(0.52 * R, -0.78 * R), R, w)


func _draw_ears(s: Dictionary, R: float, w: float, behind: bool) -> void:
	match s["ears"]:
		"pointy", "fluffy":
			if not behind:
				return
			var round_tip: bool = s["ears"] == "fluffy"
			for side in [-1.0, 1.0]:
				var outer := PackedVector2Array([
					Vector2(0.95 * R * side, -0.2 * R),
					Vector2(0.78 * R * side, -1.12 * R) if not round_tip else Vector2(0.82 * R * side, -1.02 * R),
					Vector2(0.18 * R * side, -0.88 * R),
				])
				_fat_triangle(outer, OUTLINE, w)
				draw_colored_polygon(outer, s["fur"])
				var inner := PackedVector2Array([
					Vector2(0.76 * R * side, -0.42 * R),
					Vector2(0.72 * R * side, -0.94 * R),
					Vector2(0.36 * R * side, -0.78 * R),
				])
				draw_colored_polygon(inner, s["ear"])
		"floppy":
			# Drawn in front of the head: rounded flaps hanging at the sides.
			if behind:
				return
			for side in [-1.0, 1.0]:
				var c := Vector2(0.86 * R * side, -0.12 * R)
				var pts := _ellipse_points(c, 0.3 * R, 0.52 * R, -0.35 * side)
				draw_colored_polygon(pts, OUTLINE)
				draw_colored_polygon(_ellipse_points(c, 0.3 * R - w, 0.52 * R - w, -0.35 * side), s["ear"])
				_ellipse(c + Vector2(-0.06 * R * side, -0.2 * R), 0.06 * R, 0.1 * R, Color(1, 1, 1, 0.18))


func _draw_markings(s: Dictionary, r: float) -> void:
	var mask: Color = s["mask"]
	match s["style"]:
		"shiba":
			# Cream lower face and cheeks, cream brow dots.
			draw_colored_polygon(_lower_face(r, 0.0), mask)
			for side in [-1.0, 1.0]:
				draw_circle(Vector2(0.4 * r * side, 0.12 * r), 0.36 * r, mask)
				_ellipse(Vector2(0.3 * r * side, -0.36 * r), 0.09 * r, 0.06 * r, mask)
		"patch":
			# Beagle: brown patch over one eye and the crown, cream muzzle.
			var brown: Color = s["ear"]
			_ellipse(Vector2(0.36 * r, -0.02 * r), 0.3 * r, 0.3 * r, brown)
			draw_colored_polygon(_cap(r, 0.62), brown)
			_ellipse(Vector2(0, 0.3 * r), 0.36 * r, 0.26 * r, mask)
		"tan":
			# Rottie: tan brow dots and muzzle on a dark coat.
			for side in [-1.0, 1.0]:
				_ellipse(Vector2(0.32 * r * side, -0.26 * r), 0.11 * r, 0.07 * r, mask)
				draw_circle(Vector2(0.22 * r * side, 0.34 * r), 0.28 * r, mask)
		"husky":
			# White mask around the eyes and muzzle, dark forehead stripe.
			draw_colored_polygon(_lower_face(r, -0.15), mask)
			for side in [-1.0, 1.0]:
				draw_circle(Vector2(0.36 * r * side, 0.0), 0.28 * r, mask)
			draw_colored_polygon(PackedVector2Array([
				Vector2(-0.16 * r, -r * 0.98), Vector2(0.16 * r, -r * 0.98), Vector2(0.06 * r, -0.12 * r),
				Vector2(-0.06 * r, -0.12 * r),
			]), s["fur"])
		_:
			_ellipse(Vector2(0, 0.3 * r), 0.38 * r, 0.27 * r, mask)


func _draw_bow(c: Vector2, R: float, w: float) -> void:
	var pink := Color("ff4f8b")
	var dark := Color("c42a64")
	for side in [-1.0, 1.0]:
		var wing := PackedVector2Array([
			c, c + Vector2(0.42 * R * side, -0.3 * R), c + Vector2(0.48 * R * side, 0.02 * R),
			c + Vector2(0.38 * R * side, 0.26 * R),
		])
		draw_colored_polygon(wing, pink)
		draw_polyline(_closed(wing), OUTLINE, w * 0.6, true)
		draw_line(c + Vector2(0.1 * R * side, -0.04 * R), c + Vector2(0.32 * R * side, -0.12 * R), dark, w * 0.5, true)
		draw_circle(c + Vector2(0.3 * R * side, -0.08 * R), 0.05 * R, Color(1, 1, 1, 0.45))
	draw_circle(c, 0.14 * R, OUTLINE)
	draw_circle(c, 0.14 * R - w * 0.5, pink)
	draw_circle(c + Vector2(-0.04 * R, -0.04 * R), 0.04 * R, Color(1, 1, 1, 0.6))


# --- shape helpers ----------------------------------------------------------

func _ellipse(c: Vector2, rx: float, ry: float, color: Color) -> void:
	draw_colored_polygon(_ellipse_points(c, rx, ry, 0.0), color)


static func _ellipse_points(c: Vector2, rx: float, ry: float, rot: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 24:
		var t := TAU * i / 24.0
		pts.append(c + Vector2(cos(t) * rx, sin(t) * ry).rotated(rot))
	return pts


## Lower part of the head disc below height y (fraction of r).
static func _lower_face(r: float, y: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var a0 := asin(clampf(y, -1.0, 1.0))
	for i in 25:
		var t := lerpf(a0, PI - a0, i / 24.0)
		pts.append(Vector2(cos(t), sin(t)) * r)
	return pts


## Crown of the head above height -frac*r.
static func _cap(r: float, frac: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var a0 := asin(frac)
	for i in 25:
		var t := lerpf(PI + a0, TAU - a0, i / 24.0)
		pts.append(Vector2(cos(t), sin(t)) * r)
	return pts


static func _half_disc(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 13:
		var t := PI * i / 12.0
		pts.append(c + Vector2(cos(t), sin(t)) * r)
	return pts


func _fat_triangle(tri: PackedVector2Array, color: Color, w: float) -> void:
	draw_colored_polygon(tri, color)
	draw_polyline(_closed(tri), color, w * 2.0, true)
	for p in tri:
		draw_circle(p, w, color)


static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out
