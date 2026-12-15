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

## Pup breeds. Each has its own silhouette and markings, not just a tint:
##   fur    main coat           mask  muzzle / face markings
##   ear    inner-ear or ear-flap color
##   ears   "pointy" | "floppy" | "fluffy"
##   style  "shiba" (cream lower face), "patch" (eye patch), "tan" (tan brows
##          and muzzle on a dark coat), "husky" (white face mask with a
##          forehead stripe), "plain" (soft muzzle only)
##   tag    a distinct collar-tag hue so matching pairs read at a glance
const SKINS := [
	{"name": "Shiba", "fur": Color("f0a03c"), "mask": Color("fff3df"), "ear": Color("ffc9a8"), "ears": "pointy", "style": "shiba", "tag": Color("e63946")},
	{"name": "Beagle", "fur": Color("f6e2c4"), "mask": Color("fffaf0"), "ear": Color("9a5a32"), "ears": "floppy", "style": "patch", "tag": Color("3d9df2")},
	{"name": "Rottie", "fur": Color("2e2b35"), "mask": Color("d9955a"), "ear": Color("1f1c25"), "ears": "floppy", "style": "tan", "tag": Color("f2b632")},
	{"name": "Cocoa", "fur": Color("7a4529"), "mask": Color("f2d3b3"), "ear": Color("5c321d"), "ears": "floppy", "style": "plain", "tag": Color("3fb56b")},
	{"name": "Husky", "fur": Color("8e99a6"), "mask": Color("f7f9fb"), "ear": Color("f2b8c6"), "ears": "pointy", "style": "husky", "tag": Color("9b6bff")},
	{"name": "Samoyed", "fur": Color("fbf7f0"), "mask": Color("ffffff"), "ear": Color("ffc6d3"), "ears": "fluffy", "style": "plain", "tag": Color("16b8b0")},
]


const TITLE_FONT := preload("res://assets/fonts/Fredoka.ttf")
const BODY_FONT := preload("res://assets/fonts/Nunito.ttf")
## Text at or below this size counts as small text and uses Nunito.
const SMALL_TEXT := 32

static var _fonts := {}


## Fredoka Bold: titles, buttons and the default for every Control.
static func title_font() -> Font:
	return _weighted(TITLE_FONT, 700)


## Nunito ExtraBold: small and body text (stays readable and chunky).
static func body_font() -> Font:
	return _weighted(BODY_FONT, 800)


static func _weighted(base: FontFile, weight: int) -> Font:
	var key := "%s:%d" % [base.resource_path, weight]
	if not _fonts.has(key):
		var f := FontVariation.new()
		f.base_font = base
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[key] = f
	return _fonts[key]


## Applies the small-text font to a label when its size calls for it.
static func fit_font(l: Label, font_size: int) -> void:
	if font_size <= SMALL_TEXT:
		l.add_theme_font_override("font", body_font())


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = title_font()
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
	if b.has_meta("press_fx"):  # restyling must not stack handlers
		return
	b.set_meta("press_fx", true)
	var center := func() -> void: b.pivot_offset = b.size / 2.0
	b.resized.connect(center)
	b.button_down.connect(func() -> void:
		Feedback.play("tap", randf_range(0.95, 1.08))
		Feedback.buzz(15, 0.3))
	b.button_down.connect(func() -> void:
		b.create_tween().tween_property(b, "scale", Vector2(0.94, 0.94), 0.08))
	b.button_up.connect(func() -> void:
		b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.16) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
