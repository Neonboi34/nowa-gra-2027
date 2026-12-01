class_name WorldGate
extends Node3D

const HINGE := 1.5
const OPEN_ANGLE := 1.66
const OPEN_TIME := 0.5
const HOLD_TIME := 3.0

static var all: Array[WorldGate] = []
static var _mats: Dictionary = {}
static var _post_shape: BoxShape3D
static var _leaf_shape: BoxShape3D

var gpos := Vector2.ZERO
var open := 0.0
var target := 0.0
var swing := 1.0
var idle := 0.0

var _left: MeshInstance3D
var _right: MeshInstance3D
var _leaf_cs: CollisionShape3D


func setup(pos: Vector3, yaw: float, pitch: float, metal: bool, tint: Color) -> void:
	transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, pitch), pos)
	var mat := _material(tint)
	_left = _leaf(PropMeshes.GATE_METAL_L if metal else PropMeshes.GATE_WOOD_L, mat, -HINGE)
	_right = _leaf(PropMeshes.GATE_METAL_R if metal else PropMeshes.GATE_WOOD_R, mat, HINGE)
	if _post_shape == null:
		_post_shape = BoxShape3D.new()
		_post_shape.size = Vector3(0.45, 2.0, 0.45)
		_leaf_shape = BoxShape3D.new()
		_leaf_shape.size = Vector3(3.0, 1.5, 0.35)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	for sx in [-1.62, 1.62]:
		var ps := CollisionShape3D.new()
		ps.shape = _post_shape
		ps.position = Vector3(sx, 0.7, 0.0)
		body.add_child(ps)
	_leaf_cs = CollisionShape3D.new()
	_leaf_cs.shape = _leaf_shape
	_leaf_cs.position = Vector3(0.0, 0.45, 0.0)
	body.add_child(_leaf_cs)
	add_child(body)
	set_process(false)


func _leaf(id: int, mat: Material, x: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = PropMeshes.mesh(id)
	mi.material_override = mat
	mi.position = Vector3(x, 0.0, 0.0)
	add_child(mi)
	return mi


static func _material(tint: Color) -> Material:
	var key := tint.to_rgba32()
	if _mats.has(key):
		return _mats[key]
	var m := PropMeshes.material(PropMeshes.GATE_WOOD).duplicate() as StandardMaterial3D
	m.albedo_color = tint
	_mats[key] = m
	return m


func _enter_tree() -> void:
	all.append(self)
	gpos = Vector2(global_position.x, global_position.z)


func _exit_tree() -> void:
	all.erase(self)


func request(side: float) -> void:
	idle = 0.0
	if target < 0.5:
		target = 1.0
		if open < 0.02:
			swing = side
		set_process(true)


func hold() -> void:
	idle = 0.0


func relax(dt: float) -> void:
	if target < 0.5:
		return
	idle += dt
	if idle >= HOLD_TIME:
		target = 0.0
		set_process(true)


func snap_closed() -> void:
	target = 0.0
	idle = 0.0
	if open > 0.0:
		open = 0.0
		_apply()
	set_process(false)


func _process(delta: float) -> void:
	open = move_toward(open, target, delta / OPEN_TIME)
	_apply()
	if open == target:
		set_process(false)


func _apply() -> void:
	var a := OPEN_ANGLE * open * swing
	_left.rotation.y = a
	_right.rotation.y = -a
	_leaf_cs.disabled = open > 0.1
