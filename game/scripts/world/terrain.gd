class_name Terrain
extends RefCounted

static var data := PackedFloat32Array()
static var ox := 0.0
static var oz := 0.0
static var cell := 4.0
static var w := 0
static var h := 0
static var min_h := 0.0
static var max_h := 0.0


static func load_region(dir: String, info: Dictionary) -> bool:
	data = PackedFloat32Array()
	w = 0
	h = 0
	if info.is_empty():
		return false
	var nw := int(info["w"])
	var nh := int(info["h"])
	var bytes := FileAccess.get_file_as_bytes(dir.path_join(str(info["file"])))
	if bytes.size() != nw * nh * 4:
		push_error("Terrain file size mismatch: %d" % bytes.size())
		return false
	data = bytes.to_float32_array()
	var o: Array = info["origin"]
	ox = float(o[0])
	oz = float(o[1])
	cell = float(info["cell"])
	w = nw
	h = nh
	min_h = float(info.get("min", 0.0))
	max_h = float(info.get("max", 0.0))
	return true


static func loaded() -> bool:
	return w > 1


static func height(x: float, z: float) -> float:
	if w < 2:
		return 0.0
	var fx := clampf((x - ox) / cell, 0.0, float(w) - 1.0001)
	var fz := clampf((z - oz) / cell, 0.0, float(h) - 1.0001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var i := iz * w + ix
	var h00 := data[i]
	var h10 := data[i + 1]
	var h01 := data[i + w]
	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	var h11 := data[i + w + 1]
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)


static func at(p: Vector3, lift := 0.0) -> Vector3:
	return Vector3(p.x, height(p.x, p.z) + lift, p.z)


static func at2(p: Vector2, lift := 0.0) -> Vector3:
	return Vector3(p.x, height(p.x, p.y) + lift, p.y)


static func slope(x: float, z: float, r := 2.0) -> Vector2:
	if w < 2:
		return Vector2.ZERO
	return Vector2(height(x + r, z) - height(x - r, z), height(x, z + r) - height(x, z - r)) / (2.0 * r)


static func normal(x: float, z: float, r := 2.0) -> Vector3:
	var s := slope(x, z, r)
	return Vector3(-s.x, 1.0, -s.y).normalized()


static func align(n: Vector3, yaw := 0.0) -> Basis:
	var b := Basis(Vector3.UP, yaw)
	var ax := Vector3.UP.cross(n)
	if ax.length_squared() > 1e-8:
		b = Basis(ax.normalized(), acos(clampf(n.y, -1.0, 1.0))) * b
	return b


static func place(node: Node3D, p: Vector2, lift := 0.0) -> void:
	node.global_transform = Transform3D(align(normal(p.x, p.y, 1.5)), at2(p, lift))


static func grid_height(ix: int, iz: int) -> float:
	if w < 2:
		return 0.0
	return data[clampi(iz, 0, h - 1) * w + clampi(ix, 0, w - 1)]
