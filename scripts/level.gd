class_name Level
extends Node2D
## One playable puzzle: diggable terrain, obstacles and pairs of pups.
## Drag to dig. Hero pups roll under gravity. A hero touching the sweetheart
## with the same coat color reunites that pair; all pairs reunited wins.
## A wrong-color match, spikes, or leaving the dig site loses.
## Emits won/lost once.

signal won
signal lost(reason: String)
signal pair_reunited(done: int, total: int)

const PUP_R := 28.0
const DIG_R := 36.0
const OUT_MARGIN := 120.0

var data: Dictionary
var terrain: Terrain
var heroes: Array[RigidBody2D] = []
var reunited := 0
var finished := false

var _last_dig: Variant = null
var _last_dig_ms := 0
var _movers: Array = []  # [AnimatableBody2D, kind, params, phase]
var _time := 0.0
var _cursor: Prop
var _crumbs: CPUParticles2D
var _lose_reason := ""


func setup(level_data: Dictionary) -> Level:
	data = level_data
	return self


func total_pairs() -> int:
	return data["pairs"].size()


func _ready() -> void:
	terrain = Terrain.new()
	add_child(terrain)
	for blob in data.get("bedrock", []):
		terrain.add_bedrock(blob)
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
	for s in data.get("sliders", []):
		_add_slider(s[0], s[1], s[2], s[3])
	for s in data.get("spinners", []):
		_add_spinner(s[0], s[1], s[2])
	for s in data.get("saws", []):
		_add_saw(s[0], s[1], s[2])
	for pair in data["pairs"]:
		_add_girl(pair[1], pair[2])
		_add_hero(pair[0], pair[2])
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


func _physics_process(delta: float) -> void:
	_time += delta
	for m in _movers:
		var body: AnimatableBody2D = m[0]
		var p: Array = m[2]
		match m[1]:
			"slide":  # p = [center, travel, speed]
				body.position = p[0] + Vector2(sin(_time * p[2] + m[3]) * p[1], 0)
			"spin":   # p = [speed]
				body.rotation += p[0] * delta
			"saw":
				body.position = p[0] + Vector2(sin(_time * p[2] + m[3]) * p[1], 0)
				body.rotation += 9.0 * delta
	if finished:
		return
	for hero in heroes:
		var p := hero.global_position
		if p.y > Terrain.H + OUT_MARGIN or p.x < -OUT_MARGIN or p.x > Terrain.W + OUT_MARGIN:
			_lose(hero, "A pup rolled out of the dig site!")
			return


func _dig_to(p: Vector2) -> void:
	var removed := false
	var now := Time.get_ticks_msec()
	var speed := 0.0
	if _last_dig == null:
		removed = terrain.dig(p, DIG_R)
	else:
		var from: Vector2 = _last_dig
		speed = from.distance_to(p) / maxf(0.008, (now - _last_dig_ms) / 1000.0)
		var steps := maxi(1, ceili(from.distance_to(p) / (DIG_R * 0.35)))
		for i in range(1, steps + 1):
			removed = terrain.dig(from.lerp(p, float(i) / steps), DIG_R) or removed
	_last_dig = p
	_last_dig_ms = now
	# Sound/haptics only while actually cutting dirt; scraping through an open
	# tunnel stays quiet.
	if removed:
		Feedback.dig(maxf(speed, 300.0))
	_crumbs.emitting = removed
	_cursor.position = p
	_cursor.visible = true
	_crumbs.position = p


func _stop_dig() -> void:
	_last_dig = null
	_cursor.visible = false
	_crumbs.emitting = false
	Feedback.dig(0.0)


# --- pups -------------------------------------------------------------------

func _add_hero(pos: Vector2, skin: int) -> void:
	var hero := RigidBody2D.new()
	hero.set_meta("skin", skin)
	hero.position = pos
	hero.can_sleep = false
	hero.angular_damp = 1.0
	hero.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	hero.physics_material_override = _material(0.6, 0.2)
	_add_shape(hero, _circle(PUP_R))
	hero.set_meta("face", DogeFace.new().configure(skin, false, PUP_R))
	hero.add_child(hero.get_meta("face"))
	add_child(hero)
	heroes.append(hero)
	terrain.dig(pos, PUP_R + 5)


func _add_girl(pos: Vector2, skin: int) -> void:
	var body := StaticBody2D.new()
	body.position = pos
	_add_shape(body, _circle(PUP_R))
	var face := DogeFace.new().configure(skin, true, PUP_R)
	body.add_child(face)
	var area := Area2D.new()
	_add_shape(area, _circle(PUP_R + 8))
	area.body_entered.connect(_on_girl_touched.bind(skin, face))
	body.add_child(area)
	add_child(body)
	terrain.dig(pos, PUP_R + 6)


func _on_girl_touched(body: Node, skin: int, girl_face: DogeFace) -> void:
	if finished or not _is_hero(body) or body.freeze:
		return
	if body.get_meta("skin") != skin:
		Feedback.play("wrong")
		Feedback.buzz(220, 0.9)
		_lose(body, "Wrong match! Each pup needs the same-colored sweetheart.")
		return
	body.set_deferred("freeze", true)
	body.get_meta("face").mood = DogeFace.Mood.LOVE
	girl_face.mood = DogeFace.Mood.LOVE
	_burst_hearts((body.global_position + girl_face.global_position) / 2.0)
	reunited += 1
	# Rising pitch per pair: each reunion feels like progress.
	Feedback.play("meet", 1.0 + 0.08 * (reunited - 1))
	Feedback.buzz(60, 0.8)
	get_tree().create_timer(0.1).timeout.connect(Feedback.buzz.bind(40, 0.5))
	pair_reunited.emit(reunited, total_pairs())
	if reunited == total_pairs():
		finished = true
		_stop_dig()
		get_tree().create_timer(1.1).timeout.connect(_emit_won)


func _on_hazard(body: Node) -> void:
	if _is_hero(body):
		_lose(body, "Ouch! Steer clear of the spikes.")


func _is_hero(body: Node) -> bool:
	return body is RigidBody2D and body in heroes


func _lose(hero: RigidBody2D, reason: String) -> void:
	if finished:
		return
	finished = true
	_stop_dig()
	_lose_reason = reason
	hero.get_meta("face").mood = DogeFace.Mood.DIZZY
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


func _add_slider(center: Vector2, length: float, travel: float, speed: float) -> void:
	var body := _mover(center, "slide", [center, travel, speed])
	_add_shape(body, _rect(Vector2(length, 20)))
	body.add_child(Prop.new("glass", Vector2(length, 20)))
	body.add_child(Prop.new("arrows", Vector2(length, 20)))
	var k := -travel - length / 2.0
	while k <= travel + length / 2.0:
		terrain.dig(center + Vector2(k, 0), 26)
		k += 20.0
	var track := Prop.new("track", Vector2(travel * 2.0 + length, 0))
	track.position = center
	add_child(track)
	move_child(track, 1)


func _add_spinner(center: Vector2, length: float, speed: float) -> void:
	terrain.dig(center, length / 2.0 + 18.0)
	var body := _mover(center, "spin", [speed])
	_add_shape(body, _rect(Vector2(length, 18)))
	body.add_child(Prop.new("glass", Vector2(length, 18)))
	body.add_child(Prop.new("bolt"))


func _add_saw(center: Vector2, travel: float, speed: float) -> void:
	var k := -travel
	while k <= travel:
		terrain.dig(center + Vector2(k, 0), 34)
		k += 20.0
	var track := Prop.new("track", Vector2(travel * 2.0 + 60, 0))
	track.position = center
	add_child(track)
	var body := _mover(center, "saw", [center, travel, speed])
	_add_shape(body, _circle(26))
	body.add_child(Prop.new("saw", Vector2(28, 0)))
	var area := Area2D.new()
	_add_shape(area, _circle(30))
	area.body_entered.connect(_on_hazard)
	body.add_child(area)


func _mover(pos: Vector2, kind: String, params: Array) -> AnimatableBody2D:
	var body := AnimatableBody2D.new()
	body.position = pos
	body.sync_to_physics = true
	add_child(body)
	_movers.append([body, kind, params, randf() * TAU if kind != "spin" else 0.0])
	return body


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
