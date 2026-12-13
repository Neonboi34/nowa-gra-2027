class_name PowerMeshes
extends RefCounted

enum { LV, WOOD, MV, HV, POLE_TRANSFORMER, TOWER, KIOSK, SUBSTATION, COUNT }

const CONCRETE := Color(0.52, 0.51, 0.46)
const TIMBER := Color(0.33, 0.23, 0.16)
const STEEL := Color(0.34, 0.37, 0.36)
const PORCELAIN := Color(0.32, 0.23, 0.17)
const BRICK := Color(0.50, 0.31, 0.24)
const PLASTER := Color(0.70, 0.64, 0.51)
const ROOF := Color(0.36, 0.22, 0.19)
const CABINET := Color(0.38, 0.44, 0.38)
const WIRE := Color(0.075, 0.076, 0.072)

static var _meshes: Dictionary = {}


static func material() -> Material:
	return PropMeshes.material(PropMeshes.BENCH)


static func sockets(kind: int) -> Array[Vector3]:
	match kind:
		LV, WOOD:
			return [Vector3(-0.75, 8.5, 0), Vector3(-0.25, 8.5, 0), Vector3(0.25, 8.5, 0), Vector3(0.75, 8.5, 0)]
		MV:
			return [Vector3(-1.6, 11.4, 0), Vector3(0, 12.2, 0), Vector3(1.6, 11.4, 0)]
		HV:
			return [Vector3(-4.2, 19.5, 0), Vector3(0, 24.0, 0), Vector3(4.2, 19.5, 0)]
		POLE_TRANSFORMER:
			return [Vector3(-1.05, 7.7, 0), Vector3(-0.35, 7.7, 0), Vector3(0.35, 7.7, 0), Vector3(1.05, 7.7, 0)]
		TOWER:
			return [Vector3(-1.55, 6.7, 0), Vector3(-1.55, 6.7, 0.35), Vector3(1.55, 6.7, 0.35), Vector3(1.55, 6.7, 0)]
	return []


static func mesh(kind: int) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		LV:
			_shaft(st, 0.0, 8.65)
			_crossarm(st, 8.18, 1.8)
		WOOD:
			PropMeshes._cyl(st, Vector3(0, -0.25, 0), 0.17, 0.11, 8.85, TIMBER, 8)
			_crossarm(st, 8.18, 1.8)
		MV:
			_shaft(st, 0.0, 12.0)
			_crossarm(st, 11.08, 3.55)
		HV:
			_lattice(st)
		POLE_TRANSFORMER:
			for x: float in [-0.95, 0.95]:
				_shaft(st, x, 8.1)
			_crossarm(st, 7.38, 2.55)
			_crossarm(st, 4.98, 2.55)
			_transformer(st, Vector3(0, 5.06, 0))
		TOWER:
			_tower(st)
		KIOSK:
			_kiosk(st, Vector3.ZERO)
		SUBSTATION:
			_substation(st)
	_insulators(st, kind)
	var arrays := st.commit_to_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in range(0, vertices.size(), 3):
		st.add_index(i)
		st.add_index(i + 2)
		st.add_index(i + 1)
	st.generate_normals()
	var result := st.commit()
	_meshes[kind] = result
	return result


static func _shaft(st: SurfaceTool, x: float, top: float) -> void:
	var a := Vector3(x, -0.3, 0)
	var b := Vector3(x, top, 0)
	for side: float in [-1.0, 1.0]:
		var lo := Vector3(0.17 * side, 0, 0)
		var hi := Vector3(0.09 * side, 0, 0)
		PropMeshes._strut(st, a + lo, b + hi, 0.15, CONCRETE)
	for y: float in [0.0, 1.15, 2.3, 3.45, 4.6, 5.75, 6.9, 8.05, 9.2, 10.35, 11.5]:
		if y < top:
			var width := lerpf(0.38, 0.21, y / top)
			PropMeshes._box(st, Vector3(x, y, 0), Vector3(width, 0.40, 0.14), CONCRETE)
	PropMeshes._box(st, Vector3(x, top - 0.09, 0), Vector3(0.39, 0.18, 0.22), CONCRETE)


static func _crossarm(st: SurfaceTool, y: float, width: float) -> void:
	PropMeshes._box(st, Vector3(0, y, 0), Vector3(width, 0.09, 0.14), STEEL)


static func _insulators(st: SurfaceTool, kind: int) -> void:
	for socket in sockets(kind):
		var length := 1.1 if kind == HV else 0.30
		var hanging := kind == HV
		var start := socket if hanging else socket - Vector3.UP * length
		var radius := 0.16 if hanging else 0.083
		PropMeshes._cyl(st, start, radius * 0.48, radius * 0.48, length, STEEL, 6)
		var discs := 6 if hanging else 3
		for i in discs:
			var base := start + Vector3.UP * (float(i + 1) * length / (discs + 1))
			PropMeshes._cyl(st, base, radius, radius * 0.70, radius * 0.45, PORCELAIN, 8)
		if kind == TOWER:
			var inner := Vector3(signf(socket.x) * 1.18, socket.y - length, socket.z)
			PropMeshes._strut(st, inner, start, 0.065, STEEL)


static func _lattice(st: SurfaceTool) -> void:
	var levels := [0.0, 4.5, 9.0, 13.5, 18.0, 22.0, 25.15]
	var widths := [2.05, 1.68, 1.3, 0.98, 0.78, 0.62, 0.46]
	var corners := [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]
	for corner: Vector3 in corners:
		PropMeshes._box(st, corner * 2.05, Vector3(0.65, 0.65, 0.65), CONCRETE)
	for level in range(levels.size() - 1):
		for i in 4:
			var j := (i + 1) % 4
			var a: Vector3 = corners[i] * widths[level] + Vector3.UP * levels[level]
			var b: Vector3 = corners[j] * widths[level] + Vector3.UP * levels[level]
			var c: Vector3 = corners[i] * widths[level + 1] + Vector3.UP * levels[level + 1]
			var d: Vector3 = corners[j] * widths[level + 1] + Vector3.UP * levels[level + 1]
			PropMeshes._strut(st, a, c, 0.22, STEEL)
			PropMeshes._strut(st, a, b, 0.13, STEEL)
			PropMeshes._strut(st, a, d, 0.12, STEEL)
			PropMeshes._strut(st, b, c, 0.12, STEEL)
	_crossarm(st, 25.1, 1.3)
	for side: float in [-1.0, 1.0]:
		var end := Vector3(side * 4.25, 20.60, 0)
		for z: float in [-0.7, 0.7]:
			PropMeshes._strut(st, Vector3(side * 0.7, 20.6, z), end, 0.18, STEEL)
			PropMeshes._strut(st, Vector3(side * 0.6, 23.2, z), end, 0.15, STEEL)


static func _transformer(st: SurfaceTool, base: Vector3) -> void:
	PropMeshes._box(st, base + Vector3.UP * 0.52, Vector3(1.1, 1.05, 0.82), CABINET)
	for i in 7:
		var x := (i - 3) * 0.14
		PropMeshes._box(st, base + Vector3(x, 0.5, 0), Vector3(0.055, 0.85, 1.04), CABINET.darkened(0.1))
	for x: float in [-0.34, 0.0, 0.34]:
		PropMeshes._cyl(st, base + Vector3(x, 1.0, 0.0), 0.10, 0.065, 0.38, PORCELAIN, 8)


static func _tower(st: SurfaceTool) -> void:
	PropMeshes._box(st, Vector3(0, 0.16, 0), Vector3(2.55, 0.64, 2.95), CONCRETE)
	PropMeshes._box(st, Vector3(0, 3.5, 0), Vector3(2.4, 6.8, 2.8), PLASTER)
	for y: float in [0.82, 6.10, 6.82]:
		PropMeshes._box(st, Vector3(0, y, 0), Vector3(2.49, 0.18, 2.89), BRICK)
	PropMeshes._box(st, Vector3(0, 1.42, 1.43), Vector3(1.02, 2.13, 0.10), STEEL.darkened(0.18))
	_vent(st, Vector3(0, 5.75, 1.43))
	PropMeshes._gable(st, Vector3(0, 6.9, 0), 2.88, 0.84, 3.23, ROOF)


static func _vent(st: SurfaceTool, center: Vector3) -> void:
	PropMeshes._box(st, center, Vector3(0.62, 0.51, 0.07), WIRE)
	for i in 4:
		PropMeshes._box(st, center + Vector3(0, (i - 1.5) * 0.12, 0.04), Vector3(0.58, 0.045, 0.045), STEEL)


static func _kiosk(st: SurfaceTool, base: Vector3) -> void:
	PropMeshes._box(st, base + Vector3(0, 1.14, 0), Vector3(4.15, 2.6, 3.25), PLASTER)
	PropMeshes._box(st, base + Vector3(0, 2.49, 0), Vector3(4.48, 0.22, 3.59), STEEL)
	PropMeshes._box(st, base + Vector3(-0.45, 1.12, 1.65), Vector3(1.85, 2.08, 0.09), CABINET)
	_vent(st, base + Vector3(1.17, 1.74, 1.67))


static func _substation(st: SurfaceTool) -> void:
	_kiosk(st, Vector3(-2.6, 0, -1.3))
	PropMeshes._box(st, Vector3(2.4, 0.05, 0.0), Vector3(3.3, 0.32, 3.7), CONCRETE)
	_transformer(st, Vector3(2.4, 0.2, 0))
	for x: float in [1.0, 3.8]:
		PropMeshes._strut(st, Vector3(x, 0, 1.3), Vector3(x, 4.2, 1.3), 0.15, STEEL)
	PropMeshes._strut(st, Vector3(0.8, 4.2, 1.3), Vector3(4.0, 4.2, 1.3), 0.14, STEEL)
	for x: float in [1.3, 2.4, 3.5]:
		PropMeshes._cyl(st, Vector3(x, 4.25, 1.3), 0.12, 0.08, 0.45, PORCELAIN, 8)
	var corners: Array[Vector3] = [Vector3(-6, 0, -5.5), Vector3(6, 0, -5.5), Vector3(6, 0, 5.5), Vector3(-6, 0, 5.5)]
	for side in 4:
		var a := corners[side]
		var b := corners[(side + 1) % 4]
		for y: float in [0.22, 1.95]:
			PropMeshes._strut(st, a + Vector3.UP * y, b + Vector3.UP * y, 0.055, STEEL)
		for i in 49:
			var point := a.lerp(b, float(i) / 49)
			var width := 0.09 if i % 8 == 0 else 0.025
			PropMeshes._strut(st, point, point + Vector3.UP * 2.03, width, STEEL)
