class_name WorkProps
extends RefCounted

const WOOD := Color(0.5, 0.36, 0.2)
const BRISTLE := Color(0.72, 0.6, 0.25)
const STEEL := Color(0.62, 0.64, 0.68)
const BAG := Color(0.12, 0.34, 0.16)

static var _mats: Dictionary = {}


static func _mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.9
		_mats[key] = m
	return _mats[key]


static func _part(root: Node3D, mesh: Mesh, c: Color, pos: Vector3, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c)
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


static func _cyl(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 6
	m.rings = 1
	return m


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(x, y, z)
	return m


static func broom() -> Node3D:
	var root := Node3D.new()
	_part(root, _cyl(0.018, 1.5), WOOD, Vector3(0, -0.4, 0))
	_part(root, _box(0.42, 0.1, 0.09), WOOD, Vector3(0, -1.17, 0))
	_part(root, _box(0.42, 0.14, 0.07), BRISTLE, Vector3(0, -1.28, 0))
	root.scale = Vector3.ONE * CharLook.VIS
	root.rotation = Vector3(-0.45, 0, 0)
	return root


static func grabber() -> Node3D:
	var root := Node3D.new()
	_part(root, _cyl(0.014, 1.0), STEEL, Vector3(0, -0.3, 0))
	_part(root, _box(0.05, 0.14, 0.02), Color(0.85, 0.2, 0.1), Vector3(0, -0.84, 0))
	_part(root, _box(0.03, 0.1, 0.1), STEEL, Vector3(0, -0.9, 0))
	root.scale = Vector3.ONE * CharLook.VIS
	root.rotation = Vector3(-0.45, 0, 0)
	return root


static func bag() -> Node3D:
	var root := Node3D.new()
	_part(root, _box(0.2, 0.3, 0.16), BAG, Vector3(0, -0.26, 0))
	_part(root, _box(0.1, 0.05, 0.08), BAG, Vector3(0, -0.08, 0))
	root.scale = Vector3.ONE * CharLook.VIS
	return root
