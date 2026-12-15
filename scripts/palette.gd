class_name Palette
extends RefCounted
## Design tokens and shared UI style helpers.
## Style: claymorphism (chunky 4px ink borders, hard drop "lip" shadows,
## 20-36px radii). Colors: warm earth base, pink for love/primary, gold reward.

const INK := Color("3b2214")      # outlines, text on light surfaces
const CREAM := Color("fff4e0")    # card surface, text on dark surfaces
const WOOD := Color("6e3f22")     # HUD pills and round buttons
const LOVE := Color("ec4899")     # primary / romance accent
const GOLD := Color("f59e0b")     # reward accent, icons, selection ring
const GO := Color("43b047")       # "continue" actions
const DANGER := Color("e2563b")   # failure ribbon
const DIM := Color(0.12, 0.06, 0.03, 0.62)

## Pup coat colors. `fur` = main coat, `mask` = muzzle/cheek/brow markings,
## `ear` = inner ear tint.
const SKINS := [
	{"name": "Shiba", "fur": Color("e8913a"), "mask": Color("fff1dc"), "ear": Color("ffb4a2")},
	{"name": "Snowy", "fur": Color("f4e6c8"), "mask": Color("ffffff"), "ear": Color("ffc2cf")},
	{"name": "Midnight", "fur": Color("2d2a33"), "mask": Color("f1d9b5"), "ear": Color("8a5a6a")},
	{"name": "Cocoa", "fur": Color("8a5537"), "mask": Color("f6dcc0"), "ear": Color("e9a58f")},
	{"name": "Ash", "fur": Color("9aa3ad"), "mask": Color("f4f6f8"), "ear": Color("f2b8c6")},
	{"name": "Honey", "fur": Color("f2c14e"), "mask": Color("fff6dd"), "ear": Color("ffb8a0")},
]


static func make_theme() -> Theme:
	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"Fredoka", "Fredoka One", "Baloo 2", "Arial Rounded MT Bold", "Nunito", "sans-serif",
	])
	font.font_weight = 700
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = 30
	t.set_color("font_color", "Label", CREAM)
	t.set_color("font_outline_color", "Label", INK)
	t.set_constant("outline_size", "Label", 10)
	return t


static func box(fill: Color, radius: int, border := 4, lip := 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = INK
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	if lip > 0.0:
		s.shadow_color = INK
		s.shadow_size = 1
		s.shadow_offset = Vector2(0, lip)
	return s


## Chunky game button: hard lip that shrinks on press, gold focus ring,
## white label with a dark outline for contrast on any fill.
static func style_button(b: Button, fill: Color, font_size := 36, radius := 28) -> void:
	for state in ["normal", "hover", "pressed", "disabled"]:
		var c := fill
		var lip := 7.0
		if state == "hover":
			c = fill.lightened(0.1)
		elif state == "pressed":
			c = fill.darkened(0.08)
			lip = 2.0
		var s := box(c, radius, 4, lip)
		s.content_margin_left = 28
		s.content_margin_right = 28
		s.content_margin_top = 12
		s.content_margin_bottom = 16
		b.add_theme_stylebox_override(state, s)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = GOLD
	focus.set_border_width_all(5)
	focus.set_corner_radius_all(radius + 6)
	focus.set_expand_margin_all(6)
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_font_size_override("font_size", font_size)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(key, Color.WHITE)
	b.add_theme_color_override("font_outline_color", INK)
	b.add_theme_constant_override("outline_size", 9)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_add_press_feedback(b)


## Soft scale-down on press (~100ms), spring back on release.
static func _add_press_feedback(b: Button) -> void:
	var center := func() -> void: b.pivot_offset = b.size / 2.0
	b.resized.connect(center)
	b.button_down.connect(func() -> void:
		b.create_tween().tween_property(b, "scale", Vector2(0.94, 0.94), 0.08))
	b.button_up.connect(func() -> void:
		b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.16) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
