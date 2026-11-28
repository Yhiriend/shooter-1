class_name BambooWall
extends StaticBody3D
## Muro de bambú de Tofu: bloquea movimiento, balas y visión; tiene vida y dura un tiempo.

const SEGMENT := 1.0
const HEIGHT := 1.8

var health := 300.0
var duration := 10.0

const STALK_COLOR := Color(0.55, 0.78, 0.38)
const NODE_COLOR := Color(0.4, 0.6, 0.28)
const LEAF_COLOR := Color(0.45, 0.72, 0.32)
const RISE_TIME := 0.25

var _time_left := 0.0
var _cells: Array[Vector2i] = []
var _segments: Array[Node3D] = []


## `center` y `along` (dirección del muro, normalizada); `length` en metros.
func build(center: Vector3, along: Vector3, length: float, hp: float, seconds: float) -> void:
	health = hp
	duration = seconds
	collision_layer = Layers.WORLD | Layers.VISION_BLOCKER
	collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(SEGMENT, HEIGHT, 0.5)
	var count := maxi(int(round(length / SEGMENT)), 1)
	var yaw := atan2(along.x, along.z) - PI * 0.5
	var map := HuertoLunar.current
	for i in count:
		var offset := (i - (count - 1) * 0.5) * SEGMENT
		var pos := center + along * offset
		if map and not map.is_point_free(pos):
			continue  # no se mete dentro de coberturas ni de la valla
		var xf := Transform3D(Basis(Vector3.UP, yaw), pos - center + Vector3.UP * HEIGHT * 0.5)
		var col := CollisionShape3D.new()
		col.shape = shape
		col.transform = xf
		add_child(col)
		var segment := _bamboo_segment()
		segment.transform = Transform3D(Basis(Vector3.UP, yaw), pos - center)
		add_child(segment)
		_segments.append(segment)
		if map:
			_cells.append(map.world_to_cell(pos))
	position = center
	if map:
		map.set_cells_blocked(_cells, true)


func _ready() -> void:
	_time_left = duration
	# Brota del suelo, tramo a tramo, levantando tierra.
	for i in _segments.size():
		var seg := _segments[i]
		seg.scale = Vector3(1.0, 0.01, 1.0)
		var tween := seg.create_tween()
		tween.tween_interval(i * 0.03)
		tween.tween_property(seg, "scale", Vector3.ONE, RISE_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		Fx.burst(seg.global_position, Fx.DIRT, {"amount": 8, "speed": Vector2(1.5, 3.0), "spread": 40.0,
			"gravity": Vector3(0, -12, 0)})


## Un tramo de 1 m: cañas de bambú con nudos más oscuros y hojitas arriba.
func _bamboo_segment() -> Node3D:
	var root := Node3D.new()
	var stalk_mat := Fx.solid_material(STALK_COLOR, 0.5)
	var node_mat := Fx.solid_material(NODE_COLOR, 0.6)
	var leaf_mat := Fx.solid_material(LEAF_COLOR, 0.9)
	var offsets := [Vector2(-0.36, 0.1), Vector2(-0.12, -0.12), Vector2(0.12, 0.12), Vector2(0.36, -0.1)]
	for o: Vector2 in offsets:
		var h := HEIGHT + randf_range(-0.12, 0.15)
		var stalk := MeshInstance3D.new()
		stalk.mesh = Fx.cylinder(0.12, h, 8)
		stalk.material_override = stalk_mat
		stalk.position = Vector3(o.x, h * 0.5, o.y)
		root.add_child(stalk)
		var y := 0.45
		while y < h - 0.1:
			var ring := MeshInstance3D.new()
			ring.mesh = Fx.cylinder(0.135, 0.05, 8)
			ring.material_override = node_mat
			ring.position = Vector3(o.x, y, o.y)
			root.add_child(ring)
			y += 0.5
		var leaf := MeshInstance3D.new()
		leaf.mesh = Fx.sphere(1.0, 6)
		leaf.material_override = leaf_mat
		leaf.position = Vector3(o.x + randf_range(-0.1, 0.1), h + 0.05, o.y)
		leaf.scale = Vector3(0.22, 0.08, 0.12)
		leaf.rotation.y = randf() * TAU
		root.add_child(leaf)
	return root


func take_damage(amount: float, _source: Pawtner) -> void:
	health -= amount
	if health <= 0.0:
		# Se rompe en una lluvia de hojas.
		for seg in _segments:
			Fx.burst(seg.global_position + Vector3.UP * 0.9, LEAF_COLOR, {"amount": 10, "radius": 0.5,
				"speed": Vector2(1.0, 3.0), "gravity": Vector3(0, -4, 0), "color2": STALK_COLOR})
		queue_free()


func _physics_process(delta: float) -> void:
	_time_left -= delta
	if _time_left <= 0.0:
		queue_free()


func _exit_tree() -> void:
	if HuertoLunar.current:
		HuertoLunar.current.set_cells_blocked(_cells, false)
