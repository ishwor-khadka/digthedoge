extends Node
## App flow: title screen (pup color picker), levels, HUD and result overlays.
## Owns save data (unlocked level, chosen pup color).

const SAVE_PATH := "user://save.cfg"
const VIEW := Vector2(720, 1280)

var current := 0
var unlocked := 0
var skin := 0

var _level: Level
var _title_bg: Terrain
var _ui: Control
var _screen: Control
var _overlay: Control


func _ready() -> void:
	_load()
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.theme = Palette.make_theme()
	layer.add_child(_ui)
	_show_title()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_R and _level:
		_start_level(current)
	elif event.keycode == KEY_ESCAPE and _level:
		_show_title()


func _clear() -> void:
	for n in [_level, _title_bg, _screen, _overlay]:
		if is_instance_valid(n):
			n.queue_free()
	_level = null
	_title_bg = null
	_screen = null
	_overlay = null


# --- title ------------------------------------------------------------------

func _show_title() -> void:
	_clear()
	_title_bg = Terrain.new()
	add_child(_title_bg)
	var heart := DogeFace.heart_points(Vector2(360, 560), 360.0)
	var loop := Array(heart)
	loop.append(heart[0])
	_title_bg.dig_path(loop, 26)
	_title_bg.dig(Vector2(360, 575), 120)

	_screen = _full_rect(Control.MOUSE_FILTER_IGNORE)
	_ui.add_child(_screen)
	_label(_screen, "DIG DOGE", Rect2(0, 100, 720, 140), 108, 20)
	_label(_screen, "Dig a path. Reunite the pups.", Rect2(0, 236, 720, 50), 32)

	var hero_face := DogeFace.new().configure(skin, false, 62)
	hero_face.position = Vector2(292, 585)
	_screen.add_child(hero_face)
	var girl_face := DogeFace.new().configure((skin + 1) % Palette.SKINS.size(), true, 62)
	girl_face.position = Vector2(432, 585)
	girl_face.mood = DogeFace.Mood.LOVE
	_screen.add_child(girl_face)

	_label(_screen, "Choose your pup", Rect2(0, 790, 720, 46), 32)
	var name_label := _label(_screen, Palette.SKINS[skin]["name"], Rect2(0, 834, 720, 40), 28)
	name_label.add_theme_color_override("font_color", Palette.GOLD)

	var group := ButtonGroup.new()
	for i in Palette.SKINS.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == skin
		b.tooltip_text = Palette.SKINS[i]["name"]
		b.position = Vector2(44 + i * 108, 892)
		b.size = Vector2(92, 92)
		_style_skin_button(b)
		var face := DogeFace.new().configure(i, false, 30)
		face.position = Vector2(46, 50)
		b.add_child(face)
		b.pressed.connect(func() -> void:
			skin = i
			hero_face.set_skin(i)
			girl_face.set_skin((i + 1) % Palette.SKINS.size())
			name_label.text = Palette.SKINS[i]["name"]
			_save())
		_screen.add_child(b)

	var play := Button.new()
	play.text = "Play  ·  Level %d" % (unlocked + 1)
	play.position = Vector2(150, 1050)
	play.size = Vector2(420, 116)
	Palette.style_button(play, Palette.GO, 42)
	play.pressed.connect(func() -> void: _start_level(unlocked))
	_screen.add_child(play)
	play.grab_focus.call_deferred()


func _style_skin_button(b: Button) -> void:
	var normal := Palette.box(Palette.WOOD, 24, 4, 6.0)
	var selected := Palette.box(Palette.WOOD.lightened(0.15), 24, 6, 2.0)
	selected.border_color = Palette.GOLD
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", Palette.box(Palette.WOOD.lightened(0.08), 24, 4, 6.0))
	b.add_theme_stylebox_override("pressed", selected)
	b.add_theme_stylebox_override("hover_pressed", selected)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Palette.CREAM
	focus.set_border_width_all(3)
	focus.set_corner_radius_all(30)
	focus.set_expand_margin_all(5)
	b.add_theme_stylebox_override("focus", focus)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


# --- play -------------------------------------------------------------------

func _start_level(index: int) -> void:
	_clear()
	current = index
	_level = Level.new().setup(Levels.ALL[index], skin)
	add_child(_level)
	_level.won.connect(_on_won)
	_level.lost.connect(_on_lost)
	_build_hud(_level.data.get("hint", ""))


func _build_hud(hint: String) -> void:
	_screen = _full_rect(Control.MOUSE_FILTER_IGNORE)
	_ui.add_child(_screen)

	var pill := PanelContainer.new()
	var pill_box := Palette.box(Palette.WOOD, 24, 4, 5.0)
	pill_box.content_margin_left = 32
	pill_box.content_margin_right = 32
	pill_box.content_margin_top = 6
	pill_box.content_margin_bottom = 10
	pill.add_theme_stylebox_override("panel", pill_box)
	var title := Label.new()
	title.text = "Level %d" % (current + 1)
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_constant_override("outline_size", 6)
	pill.add_child(title)
	_screen.add_child(pill)
	pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 26)

	if hint != "":
		var h := _label(_screen, hint, Rect2(40, 112, 640, 90), 28)
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var tw := h.create_tween()
		tw.tween_interval(5.0)
		tw.tween_property(h, "modulate:a", 0.0, 0.6)

	_round_button("restart", "Restart level (R)", Vector2(600, 1160), func() -> void: _start_level(current))
	_round_button("home", "Back to title (Esc)", Vector2(24, 1160), _show_title)


func _round_button(kind: String, tip: String, pos: Vector2, action: Callable) -> void:
	var b := Button.new()
	b.tooltip_text = tip
	b.position = pos
	b.size = Vector2(96, 96)
	Palette.style_button(b, Palette.WOOD, 30, 48)
	b.add_child(Icon.new(kind))
	b.pressed.connect(action)
	_screen.add_child(b)


func _on_won() -> void:
	unlocked = maxi(unlocked, mini(current + 1, Levels.ALL.size() - 1))
	_save()
	var last := current == Levels.ALL.size() - 1
	var card := _open_overlay("Together again!", Palette.LOVE)

	var faces := Control.new()
	faces.custom_minimum_size = Vector2(320, 150)
	for i in 2:
		var f := DogeFace.new().configure(skin if i == 0 else (skin + 1) % Palette.SKINS.size(), i == 1, 58)
		f.position = Vector2(100 + i * 120, 82)
		f.mood = DogeFace.Mood.LOVE
		faces.add_child(f)
	var heart := Prop.new("heart", Vector2(30, 0))
	heart.position = Vector2(160, 10)
	faces.add_child(heart)
	card.add_child(faces)
	card.move_child(faces, 0)

	_card_text(card, "Every pup is home! You cleared all levels." if last
		else "Level %d of %d cleared" % [current + 1, Levels.ALL.size()])
	if not last:
		_card_button(card, "Next level", Palette.GO, func() -> void: _start_level(current + 1))
	_card_button(card, "Replay", Palette.GOLD, func() -> void: _start_level(current))
	_card_button(card, "Menu", Palette.WOOD, _show_title)


func _on_lost(reason: String) -> void:
	var card := _open_overlay("Oh no!", Palette.DANGER)
	var face := DogeFace.new().configure(skin, false, 60)
	face.mood = DogeFace.Mood.DIZZY
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(160, 140)
	face.position = Vector2(80, 76)
	holder.add_child(face)
	card.add_child(holder)
	card.move_child(holder, 0)
	_card_text(card, reason)
	_card_button(card, "Try again", Palette.LOVE, func() -> void: _start_level(current))
	_card_button(card, "Menu", Palette.WOOD, _show_title)


# --- overlay building -------------------------------------------------------

## Dimmed modal with a cream card and a colored title ribbon. Returns the
## card's content column.
func _open_overlay(title: String, ribbon_color: Color) -> VBoxContainer:
	_overlay = _full_rect(Control.MOUSE_FILTER_STOP)
	_ui.add_child(_overlay)
	var dim := ColorRect.new()
	dim.color = Palette.DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.pivot_offset = VIEW / 2.0
	_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(580, 0)
	var card_box := Palette.box(Palette.CREAM, 36, 5, 10.0)
	card_box.set_content_margin_all(32)
	card.add_theme_stylebox_override("panel", card_box)
	center.add_child(card)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 18)
	card.add_child(col)

	var ribbon := PanelContainer.new()
	ribbon.add_theme_stylebox_override("panel", Palette.box(ribbon_color, 20, 4, 6.0))
	ribbon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 54)
	label.custom_minimum_size = Vector2(440, 0)
	ribbon.add_child(label)
	col.add_child(ribbon)

	dim.modulate.a = 0.0
	center.scale = Vector2(0.85, 0.85)
	center.modulate.a = 0.0
	var tw := _overlay.create_tween().set_parallel()
	tw.tween_property(dim, "modulate:a", 1.0, 0.2)
	tw.tween_property(center, "modulate:a", 1.0, 0.18)
	tw.tween_property(center, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return col


func _card_text(col: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(500, 0)
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", Palette.INK)
	l.add_theme_constant_override("outline_size", 0)
	col.add_child(l)


func _card_button(col: VBoxContainer, text: String, fill: Color, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(420, 92)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	Palette.style_button(b, fill, 38)
	b.pressed.connect(action)
	col.add_child(b)
	if not _overlay.has_meta("focused"):
		_overlay.set_meta("focused", true)
		b.grab_focus.call_deferred()


# --- small helpers ----------------------------------------------------------

func _full_rect(filter: Control.MouseFilter) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = filter
	return c


func _label(parent: Control, text: String, rect: Rect2, font_size: int, outline := 10) -> Label:
	var l := Label.new()
	l.text = text
	l.position = rect.position
	l.size = rect.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_constant_override("outline_size", outline)
	parent.add_child(l)
	return l


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		unlocked = clampi(cfg.get_value("progress", "unlocked", 0), 0, Levels.ALL.size() - 1)
		skin = clampi(cfg.get_value("progress", "skin", 0), 0, Palette.SKINS.size() - 1)


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "unlocked", unlocked)
	cfg.set_value("progress", "skin", skin)
	cfg.save(SAVE_PATH)
