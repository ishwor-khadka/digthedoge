class_name Level
extends Node2D
## One playable puzzle: diggable terrain, obstacles and the two pups.
## Drag to dig. The hero pup rolls under gravity; touching the girl pup wins,
## touching spikes or leaving the dig site loses. Emits won/lost once.

signal won
signal lost(reason: String)

const PUP_R := 28.0
const DIG_R := 36.0
const OUT_MARGIN := 120.0

var data: Dictionary
var hero_skin := 0
var terrain: Terrain
var hero: RigidBody2D
var hero_face: DogeFace
var girl_face: DogeFace
var finished := false

var _last_dig: Variant = null
var _cursor: Prop
var _crumbs: CPUParticles2D
var _lose_reason := ""


func setup(level_data: Dictionary, skin: int) -> Level:
	data = level_data
	hero_skin = skin
	return self


func _ready() -> void:
	terrain = Terrain.new()
	add_child(terrain)
	for b in data.get("bars", []):
		_add_bar(b[0], b[1], b[2])
	for c in data.get("crates", []):
		_add_crate(c)
	for r in data.get("boulders", []):
		_add_boulder(r)
	for s in data.get("spikes", []):
		_add_spikes(s[0], s[1])
	for w in data.get("seesaws", []):
		_add_seesaw(w[0], w[1])
	var girl_skin: int = data.get("girl_skin", 1)
	if girl_skin == hero_skin:
		girl_skin = (girl_skin + 1) % Palette.SKINS.size()
	_add_girl(data["girl"], girl_skin)
	_add_hero(data["hero"])
	terrain.flush()

	_cursor = Prop.new("ring", Vector2(DIG_R, 0))
	_cursor.visible = false
	add_child(_cursor)
	_crumbs = _make_crumbs()
	add_child(_crumbs)


func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dig_to(make_input_local(event).position)
		else:
			_stop_dig()
	elif event is InputEventMouseMotion and _last_dig != null \
			and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_dig_to(make_input_local(event).position)


func _physics_process(_delta: float) -> void:
	if finished:
		return
	var p := hero.global_position
	if p.y > Terrain.H + OUT_MARGIN or p.x < -OUT_MARGIN or p.x > Terrain.W + OUT_MARGIN:
		_lose("Your pup rolled out of the dig site!")


func _dig_to(p: Vector2) -> void:
	if _last_dig == null:
		terrain.dig(p, DIG_R)
	else:
		var from: Vector2 = _last_dig
		var steps := maxi(1, ceili(from.distance_to(p) / (DIG_R * 0.35)))
		for i in range(1, steps + 1):
			terrain.dig(from.lerp(p, float(i) / steps), DIG_R)
	_last_dig = p
	_cursor.position = p
	_cursor.visible = true
	_crumbs.position = p
	_crumbs.emitting = true


func _stop_dig() -> void:
	_last_dig = null
	_cursor.visible = false
	_crumbs.emitting = false


# --- pups -------------------------------------------------------------------

func _add_hero(pos: Vector2) -> void:
	hero = RigidBody2D.new()
	hero.position = pos
	hero.can_sleep = false
	hero.angular_damp = 1.0
	hero.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	hero.physics_material_override = _material(0.6, 0.2)
	_add_shape(hero, _circle(PUP_R))
	hero_face = DogeFace.new().configure(hero_skin, false, PUP_R)
	hero.add_child(hero_face)
	add_child(hero)
	terrain.dig(pos, PUP_R + 5)


func _add_girl(pos: Vector2, skin: int) -> void:
	var body := StaticBody2D.new()
	body.position = pos
	_add_shape(body, _circle(PUP_R))
	girl_face = DogeFace.new().configure(skin, true, PUP_R)
	body.add_child(girl_face)
	var area := Area2D.new()
	_add_shape(area, _circle(PUP_R + 8))
	area.body_entered.connect(_on_girl_touched)
	body.add_child(area)
	add_child(body)
	terrain.dig(pos, PUP_R + 6)


func _on_girl_touched(body: Node) -> void:
	if body != hero or finished:
		return
	finished = true
	_stop_dig()
	hero.set_deferred("freeze", true)
	hero_face.mood = DogeFace.Mood.LOVE
	girl_face.mood = DogeFace.Mood.LOVE
	_burst_hearts((hero.global_position + girl_face.global_position) / 2.0)
	get_tree().create_timer(1.1).timeout.connect(_emit_won)


func _on_hazard(body: Node) -> void:
	if body == hero:
		_lose("Ouch! Steer clear of the spikes.")


func _lose(reason: String) -> void:
	if finished:
		return
	finished = true
	_stop_dig()
	_lose_reason = reason
	hero_face.mood = DogeFace.Mood.DIZZY
	get_tree().create_timer(0.9).timeout.connect(_emit_lost)


func _emit_won() -> void:
	won.emit()


func _emit_lost() -> void:
	lost.emit(_lose_reason)


# --- obstacles --------------------------------------------------------------

func _add_bar(center: Vector2, length: float, angle: float) -> void:
	var body := StaticBody2D.new()
	body.position = center
	body.rotation_degrees = angle
	_add_shape(body, _rect(Vector2(length, 20)))
	body.add_child(Prop.new("glass", Vector2(length, 20)))
	add_child(body)


func _add_crate(pos: Vector2) -> void:
	var body := _dynamic_body(pos, 1.5, _material(0.9, 0.0))
	_add_shape(body, _rect(Vector2(52, 52)))
	body.add_child(Prop.new("crate", Vector2(52, 52)))
	add_child(body)
	terrain.dig(pos, 40)


func _add_boulder(pos: Vector2) -> void:
	var body := _dynamic_body(pos, 3.0, _material(0.5, 0.1))
	_add_shape(body, _circle(24))
	body.add_child(Prop.new("boulder", Vector2(24, 0)))
	add_child(body)
	terrain.dig(pos, 30)


func _add_spikes(base: Vector2, width: float) -> void:
	var body := StaticBody2D.new()
	body.position = base
	_add_shape(body, _rect(Vector2(width, 14)))
	body.add_child(Prop.new("spikes", Vector2(width, 0)))
	var area := Area2D.new()
	area.position = Vector2(0, -19)
	_add_shape(area, _rect(Vector2(width - 8, 24)))
	area.body_entered.connect(_on_hazard)
	body.add_child(area)
	add_child(body)


func _add_seesaw(pivot: Vector2, length: float) -> void:
	terrain.dig(pivot, length / 2.0 + 16.0)
	var anchor := StaticBody2D.new()
	anchor.position = pivot
	_add_shape(anchor, _poly([Vector2(0, 8), Vector2(-24, 42), Vector2(24, 42)]))
	anchor.add_child(Prop.new("pivot"))
	add_child(anchor)

	var plank := _dynamic_body(pivot, 2.0, _material(0.8, 0.0))
	_add_shape(plank, _rect(Vector2(length, 16)))
	plank.add_child(Prop.new("plank", Vector2(length, 16)))
	plank.add_child(Prop.new("bolt"))
	add_child(plank)

	var joint := PinJoint2D.new()
	joint.position = pivot
	add_child(joint)
	joint.node_a = joint.get_path_to(anchor)
	joint.node_b = joint.get_path_to(plank)


# --- effects ----------------------------------------------------------------

func _make_crumbs() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.emitting = false
	p.amount = 28
	p.lifetime = 0.55
	p.local_coords = false
	p.direction = Vector2(0, -1)
	p.spread = 70.0
	p.initial_velocity_min = 90.0
	p.initial_velocity_max = 200.0
	p.gravity = Vector2(0, 900)
	p.scale_amount_min = 3.0
	p.scale_amount_max = 7.0
	p.color = Color("8a5a35")
	return p


func _burst_hearts(at: Vector2) -> void:
	for i in 8:
		var h := Prop.new("heart", Vector2(randf_range(16, 30), 0))
		h.position = at + Vector2(randf_range(-50, 50), randf_range(-10, 10))
		h.scale = Vector2.ZERO
		add_child(h)
		var tw := h.create_tween().set_parallel()
		tw.tween_property(h, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK) \
			.set_ease(Tween.EASE_OUT).set_delay(i * 0.05)
		tw.tween_property(h, "position:y", h.position.y - randf_range(130, 230), 1.3) \
			.set_ease(Tween.EASE_OUT).set_delay(i * 0.05)
		tw.tween_property(h, "modulate:a", 0.0, 0.5).set_delay(0.85 + i * 0.05)


# --- helpers ----------------------------------------------------------------

func _dynamic_body(pos: Vector2, mass: float, mat: PhysicsMaterial) -> RigidBody2D:
	var body := RigidBody2D.new()
	body.position = pos
	body.mass = mass
	body.can_sleep = false
	body.physics_material_override = mat
	return body


static func _add_shape(owner_node: CollisionObject2D, shape: Shape2D) -> void:
	var cs := CollisionShape2D.new()
	cs.shape = shape
	owner_node.add_child(cs)


static func _circle(r: float) -> CircleShape2D:
	var s := CircleShape2D.new()
	s.radius = r
	return s


static func _rect(size: Vector2) -> RectangleShape2D:
	var s := RectangleShape2D.new()
	s.size = size
	return s


static func _poly(points: Array) -> ConvexPolygonShape2D:
	var s := ConvexPolygonShape2D.new()
	s.points = PackedVector2Array(points)
	return s


static func _material(friction: float, bounce: float) -> PhysicsMaterial:
	var m := PhysicsMaterial.new()
	m.friction = friction
	m.bounce = bounce
	return m
