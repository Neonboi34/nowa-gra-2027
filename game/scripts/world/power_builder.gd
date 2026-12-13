class_name PowerBuilder
extends RefCounted

const SIDES := 4
const STEP := 4.0


static func build(data: Dictionary, origin: Array) -> Dictionary:
	var buffers := {}
	var faces := PackedVector3Array()
	var offset := Vector2(float(origin[0]), float(origin[1]))
	for group: String in ["poles", "sites"]:
		var records: Array = data.get(group, [])
		for record: Array in records:
			var kind := int(record[3])
			if kind < 0 or kind >= PowerMeshes.COUNT:
				continue
			var base := _base(record, offset)
			var yaw := float(record[2])
			var basis := Basis(Vector3.UP, yaw)
			var x := basis.x
			var z := basis.z
			var buf: PackedFloat32Array = buffers.get(kind, PackedFloat32Array())
			buf.append_array(PackedFloat32Array([
				x.x, 0, z.x, base.x,
				0, 1, 0, base.y,
				x.z, 0, z.z, base.z,
				1, 1, 1, 1,
			]))
			buffers[kind] = buf
			_colliders(faces, kind, base, basis)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ends: Array = data.get("ends", data.get("poles", []))
	for span: Array in data.get("spans", []):
		var a := int(span[0])
		var b := int(span[1])
		if a < 0 or b < 0 or a >= ends.size() or b >= ends.size() or a == b:
			continue
		var t0 := clampf(float(span[3]), 0.0, 1.0) if span.size() >= 5 else 0.0
		var t1 := clampf(float(span[4]), 0.0, 1.0) if span.size() >= 5 else 1.0
		if t1 > t0:
			_span(st, ends[a], ends[b], int(span[2]), offset, t0, t1)
	var arrays := st.commit_to_arrays()
	var cables: ArrayMesh
	if not arrays.is_empty() and arrays[Mesh.ARRAY_VERTEX] != null:
		cables = ArrayMesh.new()
		cables.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return {"instances": buffers, "cables": cables, "box_faces": faces}


static func _base(record: Array, origin: Vector2) -> Vector3:
	var x := float(record[0])
	var z := float(record[1])
	return Vector3(x, Terrain.height(origin.x + x, origin.y + z), z)


static func _colliders(faces: PackedVector3Array, kind: int, base: Vector3, basis: Basis) -> void:
	match kind:
		PowerMeshes.LV:
			_box(faces, base, basis, Vector2.ZERO, Vector3(0.56, 8.7, 0.27))
		PowerMeshes.WOOD:
			_box(faces, base, basis, Vector2.ZERO, Vector3(0.34, 8.6, 0.34))
		PowerMeshes.MV:
			_box(faces, base, basis, Vector2.ZERO, Vector3(0.56, 12.0, 0.27))
		PowerMeshes.HV:
			_box(faces, base, basis, Vector2.ZERO, Vector3(4.72, 4.5, 4.72))
		PowerMeshes.POLE_TRANSFORMER:
			for x: float in [-0.95, 0.95]:
				_box(faces, base, basis, Vector2(x, 0), Vector3(0.56, 8.1, 0.27))
		PowerMeshes.TOWER:
			_box(faces, base, basis, Vector2.ZERO, Vector3(2.55, 7.0, 2.95))
		PowerMeshes.KIOSK:
			_box(faces, base, basis, Vector2.ZERO, Vector3(4.2, 2.6, 3.35))
		PowerMeshes.SUBSTATION:
			_box(faces, base, basis, Vector2(-2.6, -1.3), Vector3(4.2, 2.6, 3.35))
			_box(faces, base, basis, Vector2(2.4, 0), Vector3(3.3, 1.4, 3.7))
			for z: float in [-5.5, 5.5]:
				_box(faces, base, basis, Vector2(0, z), Vector3(12.1, 2.05, 0.12))
			for x: float in [-6.0, 6.0]:
				_box(faces, base, basis, Vector2(x, 0), Vector3(0.12, 2.05, 11))


static func _box(faces: PackedVector3Array, base: Vector3, basis: Basis, center: Vector2, size: Vector3) -> void:
	var points := PackedVector3Array()
	for y: float in [-0.3, size.y]:
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				points.append(base + basis * Vector3(center.x + x * size.x, y, center.y + z * size.z))
	for i in [4, 5, 7, 4, 7, 6, 0, 1, 5, 0, 5, 4, 2, 3, 7, 2, 7, 6,
			0, 2, 6, 0, 6, 4, 1, 3, 7, 1, 7, 5]:
		faces.append(points[i])


static func _span(st: SurfaceTool, a: Array, b: Array, kind: int, origin: Vector2, t0: float, t1: float) -> void:
	var base_a := _base(a, origin)
	var base_b := _base(b, origin)
	var forward := base_b - base_a
	forward.y = 0.0
	if forward.length_squared() < 0.01:
		return
	var lateral := Vector3.UP.cross(forward).normalized()
	var basis_a := Basis(Vector3.UP, float(a[2]))
	var basis_b := Basis(Vector3.UP, float(b[2]))
	var sockets_a := PowerMeshes.sockets(int(a[3]))
	var sockets_b := PowerMeshes.sockets(int(b[3]))
	if basis_a.x.dot(lateral) < 0.0:
		sockets_a.reverse()
	if basis_b.x.dot(lateral) < 0.0:
		sockets_b.reverse()
	var count := mini(sockets_a.size(), sockets_b.size())
	var radius := 0.022 if kind == PowerMeshes.HV else 0.013
	for i in count:
		_wire(st, base_a + basis_a * sockets_a[i], base_b + basis_b * sockets_b[i], radius, t0, t1)


static func _wire(st: SurfaceTool, a: Vector3, b: Vector3, radius: float, t0: float, t1: float) -> void:
	var axis := Vector3(b.x - a.x, 0, b.z - a.z)
	var length := axis.length()
	if length < 0.1:
		return
	var forward := axis / length
	var side := Vector3.UP.cross(forward)
	var curve := maxf(length * 3.4, 20.0)
	var low := length * 0.5 - curve * asinh((b.y - a.y) / (2.0 * curve * sinh(length / (2.0 * curve))))
	var baseline := cosh(low / curve)
	var steps := maxi(2, ceili(length / STEP))
	var start := _ring(a, forward, side, t0 * length, low, curve, baseline, radius)
	var first := floori(t0 * steps) + 1
	var last := ceili(t1 * steps)
	for i in range(first, last + 1):
		var t := minf(float(i) / steps, t1)
		var end := _ring(a, forward, side, t * length, low, curve, baseline, radius)
		for j in SIDES:
			var k := (j + 1) % SIDES
			var n := (start[j + SIDES] + start[k + SIDES]).normalized()
			st.set_normal(n)
			st.set_color(PowerMeshes.WIRE)
			for vertex: Vector3 in [start[j], end[k], start[k], start[j], end[j], end[k]]:
				st.add_vertex(vertex)
		start = end


static func _ring(a: Vector3, forward: Vector3, side: Vector3, x: float, low: float,
		curve: float, baseline: float, radius: float) -> PackedVector3Array:
	var u := (x - low) / curve
	var center := a + forward * x + Vector3.UP * (curve * (cosh(u) - baseline))
	var up := (Vector3.UP - forward * sinh(u)).normalized()
	var normals := PackedVector3Array([side, up, -side, -up])
	var ring := PackedVector3Array()
	for n in normals:
		ring.append(center + n * radius)
	ring.append_array(normals)
	return ring
