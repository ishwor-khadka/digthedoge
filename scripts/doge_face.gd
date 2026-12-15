class_name DogeFace
extends Node2D
## Pup head drawn from realistic pre-rendered sprites (modelled, furred and
## lit in Blender, see art/blender/build_pups.py). Breed comes from
## Palette.SKINS; `girl` adds a bow. Mood picks the render: normal, love
## (happy closed eyes, tongue out) or dizzy (droopy, rolled eyes).

enum Mood { NORMAL, LOVE, DIZZY }

## Sprite frame: renders cover [-1.6, 1.6] head radii (ears, bow, tag).
const FRAME := 1.6
const SPRITE_DIR := "res://assets/sprites/pups/"
const MOOD_NAMES := ["normal", "love", "dizzy"]

static var _cache := {}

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


## Pre-rendered Blender sprite for a breed / variant / mood (see
## art/blender/build_pups.py).
static func sprite(skin_index: int, is_girl: bool, m: Mood) -> Texture2D:
	var key := "%s_%s_%s" % [String(Palette.SKINS[skin_index]["name"]).to_lower(),
		"girl" if is_girl else "boy", MOOD_NAMES[m]]
	if not _cache.has(key):
		_cache[key] = load(SPRITE_DIR + key + ".png")
	return _cache[key]


func _draw() -> void:
	var half := radius * FRAME
	draw_texture_rect(sprite(skin, girl, mood), Rect2(-half, -half, half * 2.0, half * 2.0), false)
