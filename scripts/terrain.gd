class_name Terrain
extends Node2D
## Diggable dirt. Single source of truth is a corner density grid
## (1 = dirt, 0 = dug, surface at ISO). The same grid feeds:
##  - the shader mask (linear filtering reproduces the iso contour), and
##  - marching-squares collision segments, rebuilt per dirty chunk.

const W := 720
const H := 1280
const CELL := 8
const COLS := W / CELL
const ROWS := H / CELL
const CW := COLS + 1   # corners per row
const CH := ROWS + 1   # corner rows
const CHUNK := 16      # cells per collision chunk side
const ISO := 0.5

var _density := PackedFloat32Array()
var _hard := PackedByteArray()  # 1 = bedrock corner, never dug
var _img: Image
var _tex: ImageTexture
var _tex_dirty := false
var _chunks_x := 0
var _chunks_y := 0
var _chunk_shapes: Array[CollisionShape2D] = []
var _dirty_chunks := {}


func _ready() -> void:
	_density.resize(CW * CH)
	_density.fill(1.0)
	_hard.resize(CW * CH)
	_hard.fill(0)
	_img = Image.create(CW, CH, false, Image.FORMAT_RG8)
	_img.fill(Color(1, 0, 0))
	_tex = ImageTexture.create_from_image(_img)

	var view := ColorRect.new()
	view.size = Vector2(W, H)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/dirt.gdshader")
	mat.set_shader_parameter("mask", _tex)
	mat.set_shader_parameter("grid", Vector2(CW, CH))
	mat.set_shader_parameter("world", Vector2(W, H))
	mat.set_shader_parameter("cell", float(CELL))
	mat.set_shader_parameter("soil_tex", preload("res://assets/sprites/terrain/soil.png"))
	mat.set_shader_parameter("tunnel_tex", preload("res://assets/sprites/terrain/tunnel.png"))
	mat.set_shader_parameter("rock_tex", preload("res://assets/sprites/terrain/bedrock.png"))
	view.material = mat
	add_child(view)

	var body := StaticBody2D.new()
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	body.physics_material_override = pm
	add_child(body)
	_chunks_x = ceili(COLS / float(CHUNK))
	_chunks_y = ceili(ROWS / float(CHUNK))
	for i in _chunks_x * _chunks_y:
		var cs := CollisionShape2D.new()
		cs.shape = ConcavePolygonShape2D.new()
		cs.disabled = true
		body.add_child(cs)
		_chunk_shapes.append(cs)


## Marks a bedrock blob (union of circles) that can never be dug. Call before
## digging so pre-carved pockets leave it intact.
func add_bedrock(blobs: Array) -> void:
	for blob in blobs:
		var c: Vector2 = blob[0]
		var r: float = blob[1]
		for y in range(maxi(0, floori((c.y - r) / CELL)), mini(CH - 1, ceili((c.y + r) / CELL)) + 1):
			for x in range(maxi(0, floori((c.x - r) / CELL)), mini(CW - 1, ceili((c.x + r) / CELL)) + 1):
				if Vector2(x * CELL, y * CELL).distance_to(c) <= r:
					var i := y * CW + x
					_hard[i] = 1
					_density[i] = 1.0
					_img.set_pixel(x, y, Color(1, 1, 0))
	_tex_dirty = true


## Removes dirt in a circle. Returns true if anything changed.
func dig(p: Vector2, r: float) -> bool:
	var x0 := maxi(0, floori((p.x - r) / CELL) - 1)
	var x1 := mini(COLS, ceili((p.x + r) / CELL) + 1)
	var y0 := maxi(0, floori((p.y - r) / CELL) - 1)
	var y1 := mini(ROWS, ceili((p.y + r) / CELL) + 1)
	if x0 > x1 or y0 > y1:
		return false
	var changed := false
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var d := Vector2(x * CELL, y * CELL).distance_to(p)
			var v := clampf((d - r) / CELL + ISO, 0.0, 1.0)
			var i := y * CW + x
			if v < _density[i] and _hard[i] == 0:
				_density[i] = v
				_img.set_pixel(x, y, Color(v, 0, 0))
				changed = true
	if changed:
		_tex_dirty = true
		for cy in range(maxi(0, (y0 - 1) / CHUNK), mini(_chunks_y - 1, y1 / CHUNK) + 1):
			for cx in range(maxi(0, (x0 - 1) / CHUNK), mini(_chunks_x - 1, x1 / CHUNK) + 1):
				_dirty_chunks[cy * _chunks_x + cx] = true
	return changed


## Digs circles along a polyline (for pre-made tunnels).
func dig_path(points: Array, r: float) -> void:
	for i in range(1, points.size()):
		var a: Vector2 = points[i - 1]
		var b: Vector2 = points[i]
		var steps := maxi(1, ceili(a.distance_to(b) / (r * 0.4)))
		for s in steps + 1:
			dig(a.lerp(b, float(s) / steps), r)


## Applies pending texture and collision updates immediately.
func flush() -> void:
	if _tex_dirty:
		_tex.update(_img)
		_tex_dirty = false
	for key in _dirty_chunks:
		_rebuild_chunk(key)
	_dirty_chunks.clear()


func _physics_process(_delta: float) -> void:
	if _tex_dirty or not _dirty_chunks.is_empty():
		flush()


func _rebuild_chunk(index: int) -> void:
	var cx := index % _chunks_x
	var cy := index / _chunks_x
	var segs := PackedVector2Array()
	for y in range(cy * CHUNK, mini((cy + 1) * CHUNK, ROWS)):
		for x in range(cx * CHUNK, mini((cx + 1) * CHUNK, COLS)):
			var a := _density[y * CW + x]            # top-left
			var b := _density[y * CW + x + 1]        # top-right
			var c := _density[(y + 1) * CW + x + 1]  # bottom-right
			var d := _density[(y + 1) * CW + x]      # bottom-left
			var case_id := (8 if a >= ISO else 0) | (4 if b >= ISO else 0) \
				| (2 if c >= ISO else 0) | (1 if d >= ISO else 0)
			if case_id == 0 or case_id == 15:
				continue
			var o := Vector2(x * CELL, y * CELL)
			var top := o + Vector2(_t(a, b) * CELL, 0)
			var right := o + Vector2(CELL, _t(b, c) * CELL)
			var bottom := o + Vector2(_t(d, c) * CELL, CELL)
			var left := o + Vector2(0, _t(a, d) * CELL)
			var center_solid := (a + b + c + d) * 0.25 >= ISO
			match case_id:
				1, 14: segs.append_array(PackedVector2Array([left, bottom]))
				2, 13: segs.append_array(PackedVector2Array([bottom, right]))
				3, 12: segs.append_array(PackedVector2Array([left, right]))
				4, 11: segs.append_array(PackedVector2Array([top, right]))
				6, 9: segs.append_array(PackedVector2Array([top, bottom]))
				7, 8: segs.append_array(PackedVector2Array([left, top]))
				5:  # TR + BL solid
					if center_solid:
						segs.append_array(PackedVector2Array([left, top, bottom, right]))
					else:
						segs.append_array(PackedVector2Array([top, right, left, bottom]))
				10:  # TL + BR solid
					if center_solid:
						segs.append_array(PackedVector2Array([top, right, left, bottom]))
					else:
						segs.append_array(PackedVector2Array([left, top, bottom, right]))
	var cs := _chunk_shapes[index]
	(cs.shape as ConcavePolygonShape2D).segments = segs
	cs.disabled = segs.is_empty()


static func _t(p: float, q: float) -> float:
	if is_equal_approx(p, q):
		return 0.5
	return clampf((ISO - p) / (q - p), 0.0, 1.0)
