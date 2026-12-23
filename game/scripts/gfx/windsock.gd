class_name Windsock
extends Node3D

const SEGMENTS := 5
const SEG_LEN := 0.5
const POLE_H := 5.0
const R_BASE := 0.3
const R_TIP := 0.14
const SEEN_SQ := 260.0 * 260.0

var _pivot: Node3D
var _segs: Array[MeshInstance3D] = []
var _nodes: Array[Node3D] = []
var _yaw := 0.0
var _droop := 1.4
var _inflate := 0.4
var _phase := 0.0


static func make_windsock() -> Node3D:
	var w := Windsock.new()
	w.name = "Windsock"
	w._build()
	return w


func _build() -> void:
	_phase = randf() * TAU
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.62, 0.64, 0.66)
	pole_mat.roughness = 0.6
	pole_mat.metallic = 0.4
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.045
	pm.bottom_radius = 0.07
	pm.height = POLE_H
	pm.radial_segments = 6
	pole.mesh = pm
	pole.material_override = pole_mat
	pole.position = Vector3(0, POLE_H * 0.5, 0)
	add_child(pole)
	_pivot = Node3D.new()
	_pivot.position = Vector3(0, POLE_H, 0)
	add_child(_pivot)
	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = R_BASE - 0.02
	rm.outer_radius = R_BASE + 0.02
	rm.rings = 12
	rm.ring_segments = 4
	ring.mesh = rm
	ring.material_override = pole_mat
	ring.rotation_degrees = Vector3(0, 0, 90)
	_pivot.add_child(ring)
	var parent: Node3D = _pivot
	for i in SEGMENTS:
		var node := Node3D.new()
		node.position = Vector3(0.0 if i == 0 else SEG_LEN, 0, 0)
		parent.add_child(node)
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		var r0 := lerpf(R_BASE, R_TIP, float(i) / SEGMENTS)
		var r1 := lerpf(R_BASE, R_TIP, float(i + 1) / SEGMENTS)
		cm.bottom_radius = r0
		cm.top_radius = r1
		cm.height = SEG_LEN
		cm.radial_segments = 10
		cm.cap_top = false
		cm.cap_bottom = false
		mi.mesh = cm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.92, 0.42, 0.1) if i % 2 == 0 else Color(0.94, 0.94, 0.92)
		mat.roughness = 0.9
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = mat
		mi.rotation_degrees = Vector3(0, 0, -90)
		mi.position = Vector3(SEG_LEN * 0.5, 0, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
		_segs.append(mi)
		_nodes.append(node)
		parent = node


func _process(delta: float) -> void:
	if _pivot == null or global_position.distance_squared_to(Vehicle.focus) > SEEN_SQ:
		return
	var v := WindField.velocity_at(global_position + Vector3(0, POLE_H, 0))
	var s := Vector2(v.x, v.z).length()
	var want_yaw := atan2(-v.z, v.x) if s > 0.05 else _yaw
	_yaw = lerp_angle(_yaw, want_yaw, 1.0 - exp(-delta * clampf(0.6 + s * 0.5, 0.6, 5.0)))
	var lift := clampf(s / 7.0, 0.0, 1.0)
	_droop = lerpf(_droop, lerpf(1.45, 0.04, pow(lift, 0.7)), 1.0 - exp(-delta * 2.5))
	_inflate = lerpf(_inflate, 0.3 + 0.7 * clampf(s / 4.0, 0.0, 1.0), 1.0 - exp(-delta * 3.0))
	_pivot.rotation = Vector3(0, _yaw, 0)
	var t := Time.get_ticks_msec() * 0.001
	var flap := clampf(s / 10.0, 0.0, 1.0)
	for i in SEGMENTS:
		var n := _nodes[i]
		var bend := _droop / SEGMENTS * (1.0 + 0.6 * float(i) / SEGMENTS * (1.0 - lift))
		var wob := sin(t * (4.0 + s * 0.8) + _phase + i * 0.9) * 0.05 * flap * (0.4 + i * 0.3)
		n.rotation = Vector3(wob * 0.6, wob, -bend)
		var k := lerpf(0.35, 1.0, _inflate)
		_segs[i].scale = Vector3(k, 1.0, k)
