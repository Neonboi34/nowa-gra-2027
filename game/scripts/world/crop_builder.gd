class_name CropBuilder
extends RefCounted

const SUB_LEN := 4.0
const LIFT := 0.035
const COLORS := [
	Color(0.62, 0.5, 0.24), Color(0.56, 0.5, 0.34), Color(0.64, 0.55, 0.28), Color(0.2, 0.36, 0.14),
	Color(0.24, 0.38, 0.16), Color(0.5, 0.46, 0.26), Color(0.34, 0.25, 0.17), Color(0.62, 0.55, 0.34),
	Color(0.28, 0.45, 0.18), Color(0.55, 0.55, 0.45), Color(0.18, 0.34, 0.14), Color(0.38, 0.46, 0.2),
]

static var _mat: ShaderMaterial


static func build(data: Dictionary, origin: Array) -> Dictionary:
	var out := {"meshes": [], "faces": PackedVector3Array()}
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
	return out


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
