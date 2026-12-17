class_name CropBuilder
extends RefCounted

const SUB_LEN := 4.0
const LIFT := 0.035
const COLORS := [
	Color(0.62, 0.5, 0.24), Color(0.56, 0.5, 0.34), Color(0.64, 0.55, 0.28), Color(0.2, 0.36, 0.14),
	Color(0.24, 0.38, 0.16), Color(0.5, 0.46, 0.26), Color(0.34, 0.25, 0.17), Color(0.62, 0.55, 0.34),
	Color(0.28, 0.45, 0.18), Color(0.55, 0.55, 0.45), Color(0.18, 0.34, 0.14), Color(0.38, 0.46, 0.2),
]

const MAX_PLANTS := 9000
const ROW_SPACE := 0.85
const STRIDE := 16
const HEIGHTS := [0.76, 0.82, 0.73, 2.0, 0.4, 0.86, 0.0, 0.16, 0.38, 0.65, 0.42, 0.49]
const WIDTHS := [1.1, 1.12, 1.06, 0.78, 0.66, 0.95, 0.0, 0.19, 0.38, 0.32, 0.49, 0.35]
const PLANT_COLORS := [
	Color(0.65, 0.46, 0.14), Color(0.48, 0.47, 0.19), Color(0.70, 0.52, 0.21), Color(0.21, 0.42, 0.09),
	Color(0.20, 0.39, 0.10), Color(0.27, 0.46, 0.12), Color.BLACK, Color(0.55, 0.36, 0.15),
	Color(0.23, 0.44, 0.14), Color(0.33, 0.46, 0.16), Color(0.13, 0.37, 0.13), Color(0.36, 0.47, 0.16),
]

static var _mat: ShaderMaterial
static var _plant_mat: ShaderMaterial
static var _plant_mesh: ArrayMesh


static func build(data: Dictionary, origin: Array) -> Dictionary:
	var out := {"meshes": [], "faces": PackedVector3Array(), "rows": PackedFloat32Array()}
	var crops: Array = data.get("crops", [])
	if crops.is_empty():
		return out
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var cols := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	for strip: Array in crops:
		var id := clampi(int(strip[0]), 0, COLORS.size() - 1)
		var ang := float(strip[1])
		var hv := _hash(Vector2(float(id), ang * 1000.0))
		var col := _jitter(COLORS[id], hv)
		var tag := Vector2(float(id), float((hv >> 12) % 1000) / 1000.0)
		var arrays := ChunkBuilder._ground_arrays(strip.slice(2), LIFT, 1.0, origin, ang, SUB_LEN)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		verts.append_array(positions)
		normals.append_array(arrays[Mesh.ARRAY_NORMAL])
		uv.append_array(arrays[Mesh.ARRAY_TEX_UV])
		for i in positions.size():
			cols.append(col)
			uv2.append(tag)
	if verts.is_empty():
		return out
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	out["meshes"] = [{"arrays": arr, "mat": "crops", "shadow": false}]
	out["rows"] = _plant_rows(crops, Vector2(float(origin[0]), float(origin[1])))
	return out


static func _plant_rows(crops: Array, origin: Vector2) -> PackedFloat32Array:
	var buffer := PackedFloat32Array()
	var area := 0.0
	for strip: Array in crops:
		if int(strip[0]) == 6:
			continue
		for i in range(2, strip.size() - 5, 6):
			var a := Vector2(float(strip[i]), float(strip[i + 1]))
			var b := Vector2(float(strip[i + 2]), float(strip[i + 3]))
			var c := Vector2(float(strip[i + 4]), float(strip[i + 5]))
			area += absf((b - a).cross(c - a)) * 0.5 * (1.0 / 0.42 if int(strip[0]) <= 2 or int(strip[0]) == 5 else 1.0)
	var spacing := maxf(0.72, area / (ROW_SPACE * MAX_PLANTS))
	for strip: Array in crops:
		var id := clampi(int(strip[0]), 0, HEIGHTS.size() - 1)
		if id == 6:
			continue
		var angle := float(strip[1])
		var across_phase := fposmod(origin.rotated(-angle).y, ROW_SPACE)
		var rows := _row_spans(strip, angle, across_phase)
		var keys := rows.keys()
		keys.sort()
		for row: int in keys:
			var spans: Array = rows[row]
			spans.sort()
			var span: Vector2 = spans[0]
			for i in range(1, spans.size() + 1):
				if i < spans.size() and spans[i].x <= span.y + 0.0001:
					span.y = maxf(span.y, spans[i].y)
					continue
				var y := (float(row) + 0.5) * ROW_SPACE - across_phase
				_plant_span(buffer, span, y, angle, id, spacing, origin, row)
				if buffer.size() >= MAX_PLANTS * STRIDE:
					return buffer
				if i < spans.size():
					span = spans[i]
	return buffer


static func _row_spans(strip: Array, angle: float, phase: float) -> Dictionary:
	var rows := {}
	for i in range(2, strip.size() - 5, 6):
		var triangle := PackedVector2Array()
		for j in 3:
			var p := Vector2(float(strip[i + j * 2]), float(strip[i + j * 2 + 1])).rotated(-angle)
			triangle.append(p)
		var lo := minf(triangle[0].y, minf(triangle[1].y, triangle[2].y))
		var hi := maxf(triangle[0].y, maxf(triangle[1].y, triangle[2].y))
		var first := ceili((lo + phase) / ROW_SPACE - 0.5)
		var last := mini(first + 640, ceili((hi + phase) / ROW_SPACE - 0.5))
		for row in range(first, last):
			var y := (float(row) + 0.5) * ROW_SPACE - phase
			var ends := PackedFloat64Array()
			for j in 3:
				var a := triangle[j]
				var b := triangle[(j + 1) % 3]
				if y >= minf(a.y, b.y) and y < maxf(a.y, b.y):
					ends.append(lerpf(a.x, b.x, (y - a.y) / (b.y - a.y)))
			if ends.size() == 2:
				if not rows.has(row):
					rows[row] = []
				rows[row].append(Vector2(minf(ends[0], ends[1]), maxf(ends[0], ends[1])))
	return rows


static func _plant_span(buffer: PackedFloat32Array, span: Vector2, y: float, angle: float, id: int, spacing: float, origin: Vector2, row: int) -> void:
	var along := spacing * (1.55 if id == 7 else (0.42 if id <= 2 or id == 5 else (0.7 if id == 3 or id == 4 else 1.0)))
	var phase := fposmod(origin.rotated(-angle).x + float(row & 1) * along * 0.5, along)
	var first := ceili((span.x + phase) / along)
	var last := mini(first + 1024, floori((span.y + phase) / along) + 1)
	for col in range(first, last):
		if buffer.size() >= MAX_PLANTS * STRIDE:
			return
		var x := float(col) * along - phase
		var cell := Vector2(x, y).rotated(angle) + origin
		var h := hash(Vector2i(roundi(cell.x * 64.0), roundi(cell.y * 64.0))) & 0x7fffffff
		x += (float(h % 101) / 100.0 - 0.5) * 0.24
		var edge := minf(x - span.x, span.y - x)
		if edge < 0.16 or h % 23 < (6 if edge < 0.75 else 0):
			continue
		var p := Vector2(x, y).rotated(angle)
		var height: float = HEIGHTS[id] * lerpf(0.90, 1.10, float((h >> 8) % 91) / 90.0)
		var width: float = WIDTHS[id] * lerpf(0.82, 1.18, float((h >> 15) % 91) / 90.0)
		var yaw := float(h % 601) / 601.0 * TAU
		var c := cos(yaw) * width
		var s := sin(yaw) * width
		var ground := Terrain.height(origin.x + p.x, origin.y + p.y) + LIFT
		buffer.append_array(PackedFloat32Array([c, 0.0, s, p.x, 0.0, height, 0.0, ground,
			-s, 0.0, c, p.y, float(id), float(h % 97) / 96.0, 0.0, 0.0]))


static func multimesh(buffer: PackedFloat32Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = plant_mesh()
	mm.instance_count = buffer.size() / STRIDE
	mm.buffer = buffer
	return mm


static func plant_mesh() -> Mesh:
	if _plant_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for blade in 6:
			var a := TAU * blade / 6.0
			var dir := Vector3(cos(a), 0.0, sin(a))
			var side := dir.cross(Vector3.UP)
			var base := dir * 0.08
			var mid := dir * 0.38 + Vector3.UP * 0.6
			var tip := dir * 0.66 + Vector3.UP
			var points := [base, mid - side * 0.15, mid + side * 0.15, tip]
			for index: int in [0, 1, 2, 1, 3, 2]:
				var p: Vector3 = points[index]
				st.set_uv(Vector2(float(blade), float(index)))
				st.set_normal(Vector3.UP)
				st.add_vertex(p)
			for index: int in [0, 1, 2, 0, 2, 3]:
				var offset: Vector3 = [-side, dir, side, -dir][index]
				st.set_uv(Vector2(float(blade), float(index + 4)))
				st.add_vertex(tip + offset * 0.12)
		_plant_mesh = st.commit()
		_plant_mesh.custom_aabb = AABB(Vector3(-1.0, -0.05, -1.0), Vector3(2.0, 1.2, 2.0))
	return _plant_mesh


static func plant_material() -> Material:
	if _plant_mat == null:
		_plant_mat = material("crops").duplicate() as ShaderMaterial
		_plant_mat.set_shader_parameter("plants", true)
		_plant_mat.set_shader_parameter("plant_colors", PackedColorArray(PLANT_COLORS))
	return _plant_mat


static func _hash(p: Vector2) -> int:
	var h := (int(floorf(p.x * 3.0)) * 73856093) ^ (int(floorf(p.y * 3.0)) * 19349663)
	return absi(h)


static func _jitter(base: Color, hv: int) -> Color:
	var a := float(hv % 997) / 997.0 - 0.5
	var b := float((hv >> 5) % 991) / 991.0 - 0.5
	var c := float((hv >> 9) % 983) / 983.0 - 0.5
	return Color.from_hsv(fposmod(base.h + a * 0.04, 1.0), clampf(base.s + b * 0.14, 0.0, 1.0), clampf(base.v * (1.0 + c * 0.2), 0.0, 1.0))


static func material(_key: String) -> Material:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/crop.gdshader")
		_mat.set_shader_parameter("detail", ProcTex.noise_gray(41, 0.0, 1.0, 0.03))
	return _mat
