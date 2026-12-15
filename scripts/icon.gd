class_name Icon
extends TextureRect
## Button icon from the Kenney Game Icons pack (assets/icons/, CC0), tinted.
## kind: "restart" | "home" | "gear" (or any file name in assets/icons/).

const FILES := {"restart": "return", "home": "home", "gear": "gear"}

var kind := ""
var color := Palette.GOLD:
	set(value):
		color = value
		modulate = value


func _init(k := "") -> void:
	kind = k
	texture = load("res://assets/icons/%s.png" % FILES.get(k, k))
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate = color
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Icon fills ~56% of the round button, centered.
	anchor_left = 0.22
	anchor_top = 0.22
	anchor_right = 0.78
	anchor_bottom = 0.78
