class_name Prop
extends Node2D
## Art for level pieces and effects. `kind` picks the drawing, `size` is its
## extent (for round kinds, size.x is the radius).
## Physical pieces use realistic sprites pre-rendered in Blender
## (art/blender/build_props.py); guides and effects (ring, arrows, track)
## stay vector so they read as UI.

const DIR := "res://assets/sprites/props/"
## Stretchable strips are rendered at 2x; nine-patch end caps in texture px.
const STRIP_SCALE := 2.0
const STRIP_CAPS := {"glass": 24, "plank": 16, "spike_base": 16}

static var _tex := {}
static var _strips := {}

var kind := ""
var size := Vector2.ZERO


func _init(k := "", s := Vector2.ZERO) -> void:
	kind = k
	size = s


static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		_tex[name] = load(DIR + name + ".png")
	return _tex[name]


static func _strip(name: String) -> StyleBoxTexture:
	if not _strips.has(name):
		var sb := StyleBoxTexture.new()
		sb.texture = tex(name)
		sb.texture_margin_left = STRIP_CAPS[name]
		sb.texture_margin_right = STRIP_CAPS[name]
		_strips[name] = sb
	return _strips[name]


func _draw() -> void:
	var rect := Rect2(-size / 2.0, size)
	match kind:
		"glass":
			_draw_strip("glass", rect, Color(1, 1, 1, 0.94))
		"plank":
			_draw_strip("plank", rect)
		"crate":
			draw_texture_rect(tex("crate"), rect, false)
		"boulder":
			_draw_round("boulder", size.x * 1.087)
		"stone":
			# bedrock demo: same rock, cooler and darker
			_draw_round("boulder", size.x * 1.087, Color(0.72, 0.75, 0.84))
		"spikes":
			var width := size.x
			var count := maxi(3, int(width / 24.0))
			var tw := (width - 8.0) / count
			var spike := tex("spike")
			for i in count:
				var x0 := -width / 2.0 + 4.0 + i * tw
				draw_texture_rect(spike, Rect2(x0, -33, tw, 28), false)
			_draw_strip("spike_base", Rect2(-width / 2.0, -7, width, 14))
		"pivot":
			# apex at the origin, base 42px below (matches the collision shape)
			draw_texture_rect(tex("pivot"), Rect2(-24, -2, 48, 44), false)
		"bolt":
			draw_texture_rect(tex("bolt"), Rect2(-8.5, -8.5, 17, 17), false)
		"saw":
			_draw_round("saw", size.x * 1.0175)
		"heart":
			_draw_round("heart", size.x * 0.567)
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
		"ring":
			draw_arc(Vector2.ZERO, size.x, 0, TAU, 48, Color(1, 1, 1, 0.55), 3.0, true)


func _draw_round(name: String, half: float, tint := Color.WHITE) -> void:
	draw_texture_rect(tex(name), Rect2(-half, -half, half * 2.0, half * 2.0), false, tint)


## Nine-patch strip: end caps keep their shape, the middle stretches.
func _draw_strip(name: String, rect: Rect2, tint := Color.WHITE) -> void:
	var sb := _strip(name)
	sb.modulate_color = tint
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE / STRIP_SCALE)
	draw_style_box(sb, Rect2(rect.position * STRIP_SCALE, rect.size * STRIP_SCALE))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
