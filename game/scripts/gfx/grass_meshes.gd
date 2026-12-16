class_name GrassMeshes
extends RefCounted

const NEAR_BLADES := 7
const FAR_BLADES := 3
const CLUMP_RADIUS := 0.13

static var _near: ArrayMesh
static var _far: ArrayMesh
static var _mat: ShaderMaterial


static func prewarm() -> void:
	near()
	far()
	material()


static func near() -> ArrayMesh:
	if _near == null:
		_near = _clump(NEAR_BLADES, 0.036, 0.0, 7311)
	return _near


static func far() -> ArrayMesh:
	if _far == null:
		_far = _clump(FAR_BLADES, 0.07, 0.4, 7313)
	return _far


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/grass.gdshader")
		_mat.set_shader_parameter("detail", ProcTex.noise_gray(5, 0.0, 1.0, 0.03))
	return _mat


static func _clump(blades: int, half_width: float, spread: float, seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for b in blades:
		var a := TAU * float(b) / float(blades) + rng.randf() * 0.7
		var r := CLUMP_RADIUS * (0.25 + 0.75 * sqrt(rng.randf())) * (1.0 + spread)
		var root := Vector3(cos(a) * r, 0.0, sin(a) * r)
		var out := Vector3(cos(a), 0.0, sin(a))
		var face := rng.randf() * PI
		var side := Vector3(cos(face), 0.0, sin(face))
		var height := 0.72 + 0.28 * rng.randf()
		var lean := 0.12 + 0.34 * rng.randf() * (0.6 + r / CLUMP_RADIUS)
		var width := half_width * (0.8 + 0.4 * rng.randf())
		var tone := rng.randf()
		var base := verts.size()
		var rows := [[0.0, 1.0], [0.5, 0.78], [0.84, 0.42]]
		for row: Array in rows:
			var h: float = row[0]
			var wk: float = row[1]
			var c := root + out * (lean * h * h * height)
			c.y = h * height * (1.0 - 0.18 * lean * h)
			for sgn in [-1.0, 1.0]:
				verts.append(c + side * (width * wk * float(sgn)))
				norms.append(Vector3.UP)
				cols.append(Color.WHITE)
				uv.append(Vector2(0.5 + 0.5 * float(sgn), h * height))
				uv2.append(Vector2(tone, 1.0 - h))
		var tip := root + out * (lean * height)
		tip.y = height * (1.0 - 0.18 * lean)
		verts.append(tip)
		norms.append(Vector3.UP)
		cols.append(Color.WHITE)
		uv.append(Vector2(0.5, height))
		uv2.append(Vector2(tone, 0.0))
		idx.append_array(PackedInt32Array([
			base, base + 1, base + 2, base + 1, base + 3, base + 2,
			base + 2, base + 3, base + 4, base + 3, base + 5, base + 4,
			base + 4, base + 5, base + 6,
		]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
