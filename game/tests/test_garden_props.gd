extends SceneTree

const NEW_IDS := [
	PropMeshes.VEG_BED, PropMeshes.VEG_PLANTS, PropMeshes.GREENHOUSE, PropMeshes.WASH_LINE, PropMeshes.WASH_CLOTHES_A,
	PropMeshes.WASH_CLOTHES_B, PropMeshes.DOGHOUSE, PropMeshes.GARDEN_TABLE, PropMeshes.GARDEN_CHAIR, PropMeshes.GARDEN_PARASOL,
	PropMeshes.BARREL, PropMeshes.COMPOST, PropMeshes.SWING, PropMeshes.SWING_CANOPY, PropMeshes.TRAMPOLINE,
	PropMeshes.TRAMPOLINE_PAD, PropMeshes.DECO_GNOME, PropMeshes.DECO_BIRDBATH, PropMeshes.DECO_POTS,
]

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("ok   ", what)
	else:
		print("FAIL ", what)
		_fails += 1


func _data(props: Array) -> Dictionary:
	return {"cx": 0, "cz": 0, "origin": [0.0, 0.0], "size": 256.0, "layers": {}, "buildings": [], "props": props, "trees": []}


func _instances(props: Dictionary, id: int) -> int:
	var arr: PackedFloat32Array = props.get(id, PackedFloat32Array())
	return arr.size() / 16


func _one(prop: Array) -> Dictionary:
	return ChunkBuilder.build(_data([prop]))


func _cols(built: Dictionary) -> int:
	var cols: PackedVector3Array = built["trees"]["cols"]
	var n := cols.size()
	for group: String in ["props", "trees"]:
		for entry: Dictionary in built[group].get("breakables", []):
			n += (entry["cols"] as PackedVector3Array).size()
	return n


func _faces(built: Dictionary) -> int:
	var faces: PackedVector3Array = built["faces"]
	var n := faces.size()
	for entry: Dictionary in built["props"].get("breakables", []):
		n += (entry["faces"] as PackedVector3Array).size()
	return n


func _init() -> void:
	for id: int in NEW_IDS:
		var m := PropMeshes.mesh(id)
		var faces := m.get_faces()
		var finite := true
		for v in faces:
			if not (is_finite(v.x) and is_finite(v.y) and is_finite(v.z)):
				finite = false
				break
		_check(m.get_surface_count() == 1 and faces.size() >= 36 and finite, "mesh %d builds with finite vertices" % id)
		_check(PropMeshes.material(id) != null, "material %d exists" % id)
	_check(PropMeshes.DECOR_SPRUCE == 98, "existing prop mesh ids stay stable through DECOR_SPRUCE")

	var gh := PropMeshes.mesh(PropMeshes.GREENHOUSE).get_aabb()
	_check(absf(gh.size.x - 6.0) < 0.2 and absf(gh.size.z - 3.0) < 0.2 and gh.size.y > 1.4 and gh.size.y < 2.0, "greenhouse is about 6 x 3 x 1.7 m")
	var bed := PropMeshes.mesh(PropMeshes.VEG_BED).get_aabb()
	_check(absf(bed.size.x - 5.0) < 0.1 and absf(bed.size.z - 3.0) < 0.1 and bed.size.y < 0.4, "vegetable bed is flat 5 x 3 m")
	var wl := PropMeshes.mesh(PropMeshes.WASH_LINE).get_aabb()
	_check(wl.size.x > 3.9 and wl.size.y > 2.0 and wl.size.y < 2.3, "washing line is 4 m wide and 2 m tall")
	var dh := PropMeshes.mesh(PropMeshes.DOGHOUSE).get_aabb()
	_check(dh.size.y > 0.7 and dh.size.y < 1.0, "doghouse is below 1 m")

	var base := ChunkBuilder.build(_data([]))
	var base_faces := _faces(base)
	var base_cols := _cols(base)

	var b40 := _one([10.0, 10.0, 0.0, 40])
	_check(_instances(b40["props"], PropMeshes.VEG_BED) == 1 and _instances(b40["props"], PropMeshes.VEG_PLANTS) == 1, "bed has soil and plants")
	_check(_cols(b40) == base_cols and _faces(b40) == base_faces, "vegetable bed has no collision, so it can be walked over")

	var b41 := _one([10.0, 10.0, 0.3, 41])
	_check(_instances(b41["props"], PropMeshes.GREENHOUSE) == 1, "greenhouse instance")
	_check(_faces(b41) - base_faces == 30, "greenhouse has one collision box")

	var b42 := _one([10.0, 10.0, 0.0, 42])
	_check(_instances(b42["props"], PropMeshes.WASH_LINE) == 1, "washing line instance")
	_check(_instances(b42["props"], PropMeshes.WASH_CLOTHES_A) + _instances(b42["props"], PropMeshes.WASH_CLOTHES_B) == 1, "washing line has clothes")
	_check(_cols(b42) - base_cols == 2, "washing line posts collide")

	var b43 := _one([10.0, 10.0, 0.0, 43])
	_check(_instances(b43["props"], PropMeshes.DOGHOUSE) == 1 and _cols(b43) - base_cols == 1, "doghouse instance and collider")

	for variant in 6:
		var b44 := _one([10.0, 10.0, 0.0, 44, variant])
		var chairs := _instances(b44["props"], PropMeshes.GARDEN_CHAIR)
		_check(chairs == 2 + variant % 3, "garden set variant %d has %d chairs" % [variant, 2 + variant % 3])
		_check(_instances(b44["props"], PropMeshes.GARDEN_TABLE) == 1, "garden set variant %d has a table" % variant)
		_check((_instances(b44["props"], PropMeshes.GARDEN_PARASOL) == 1) == (variant >= 3), "garden set variant %d parasol" % variant)

	var b45 := _one([10.0, 10.0, 0.0, 45])
	_check(_instances(b45["props"], PropMeshes.BARREL) == 1 and _cols(b45) - base_cols == 1, "rain barrel instance and collider")

	var b46 := _one([10.0, 10.0, 0.0, 46])
	_check(_instances(b46["props"], PropMeshes.COMPOST) == 1 and _cols(b46) - base_cols == 1, "compost box instance and collider")

	var b47 := _one([10.0, 10.0, 0.0, 47, 0])
	_check(_instances(b47["props"], PropMeshes.SWING) == 1 and _instances(b47["props"], PropMeshes.SWING_CANOPY) == 1, "swing and canopy")
	_check(_faces(b47) - base_faces == 30, "swing has one collision box")
	var b47t := _one([10.0, 10.0, 0.0, 47, 1])
	_check(_instances(b47t["props"], PropMeshes.TRAMPOLINE) == 1 and _instances(b47t["props"], PropMeshes.TRAMPOLINE_PAD) == 1, "trampoline and pad")
	_check(_cols(b47t) - base_cols == 7, "trampoline has seven colliders")

	for variant in 3:
		var b48 := _one([10.0, 10.0, 0.0, 48, variant])
		var id: int = [PropMeshes.DECO_GNOME, PropMeshes.DECO_BIRDBATH, PropMeshes.DECO_POTS][variant]
		_check(_instances(b48["props"], id) == 1, "deco variant %d instance" % variant)

	var all_props: Array = []
	for k in range(40, 49):
		all_props.append([20.0 + float(k - 40) * 8.0, 30.0, 0.5, k, 1])
	var mixed := ChunkBuilder.build(_data(all_props))
	var mp: Dictionary = mixed["props"]
	var kinds := 0
	for id: int in NEW_IDS:
		if _instances(mp, id) > 0:
			kinds += 1
	_check(kinds == 13, "a mixed chunk instances the expected 13 meshes (%d)" % kinds)
	for id: int in [PropMeshes.DOGHOUSE, PropMeshes.GREENHOUSE, PropMeshes.GARDEN_CHAIR, PropMeshes.FENCE_PICKET, PropMeshes.BLOCK]:
		var arrays: Array = (PropMeshes.mesh(id) as ArrayMesh).surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var centre := Vector3.ZERO
		for v in verts:
			centre += v
		centre /= float(verts.size())
		var outward := 0
		var tris := verts.size() / 3
		for t in tris:
			var a := verts[t * 3]
			var b := verts[t * 3 + 1]
			var c := verts[t * 3 + 2]
			var face := (c - a).cross(b - a)
			if face.dot((a + b + c) / 3.0 - centre) > 0.0 and face.dot(norms[t * 3]) > 0.0:
				outward += 1
		_check(float(outward) / float(tris) > 0.55, "mesh %d faces front-facing outward (%d of %d)" % [id, outward, tris])
	for id: int in [PropMeshes.GARDEN_TABLE, PropMeshes.BARREL]:
		var up_area := 0.0
		var verts2: PackedVector3Array = (PropMeshes.mesh(id) as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for t in verts2.size() / 3:
			var face2 := (verts2[t * 3 + 2] - verts2[t * 3]).cross(verts2[t * 3 + 1] - verts2[t * 3])
			if face2.y > 0.0 and absf(verts2[t * 3].y - verts2[t * 3 + 1].y) < 0.001 and absf(verts2[t * 3].y - verts2[t * 3 + 2].y) < 0.001 and verts2[t * 3].y > 0.6:
				up_area += face2.y * 0.5
		_check(up_area > 0.4, "mesh %d has a solid top (%.2f m2)" % [id, up_area])
	print("ALL OK" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)
